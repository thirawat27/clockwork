'===============================================================================
' clockwork ('$IMPORT:'clockwork')
'===============================================================================
' Jobs that run on a schedule, as plain BASIC statements:
'
'   '$IMPORT:'clockwork'
'   Job "ping", "every 10s"
'   Job "report", "daily 09:00"
'   Job "standup", "mon-fri 08:30"
'   Job "backup", "cron 0 */6 * * *"
'   DO WHILE ClockWait
'       IF Due("ping") THEN PRINT "still here"
'       IF Due("report") THEN SendReport
'   LOOP
'
' ClockWait sleeps until the next job is due and gives -1; the loop runs once
' for every job that is due, and Due says which one it is. Times are the
' local time of the computer. There are no callbacks, no threads and nothing
' to set up.
'
' More, when a program needs it:
'   rules          monthly last 18:00, yearly 12-31 23:59, workdays 09:00,
'                  every 15m on mon-fri between 09:00 and 17:00 except 12:00-13:00
'   JobDone, JobFail, JobRetry, JobResult, JobHistory    how the runs went
'   JobAfter, JobMissed, JobPriority, JobLimit, JobTag   how the jobs are run
'   JobAdd, JobText                                      jobs that users make
'   JobRuleNext                                          the times of a rule
'   ClockHoliday, ClockZone                              holidays, time zones
'   ClockAdd, ClockDiff, ClockPart, ClockSpan            dates and lengths of time
'   ClockWatch, ClockCountdown                           stopwatch and countdown
' and two modules of their own, which bring this one with them:
'   clockwork_files    JobSave, JobLoad     the jobs over a restart
'                      ClockHolidayLoad     holidays from a file
'   clockwork_words    JobRuleText          a rule in words
' docs/reference.md has every name.
'
' Names that start with cw are the module's own and may change.
'===============================================================================

'$IMPORT:'siamtext_kit' ' Thai dates and the names of days and months

CONST cwgMaxJobs = 4096, cwgMaxPast = 200, cwgMaxHolidays = 1000, cwgMaxWatches = 64

' A rule that was read. kind: 0 manual, 1 every, 2 days and times (cron too),
' 3 once, 4 in. Sets are strings of 0 and 1, one for each value.
TYPE cwRule
    kind AS LONG
    text AS STRING ' the rule, tidied
    span AS DOUBLE ' every, in: seconds
    onceAt AS DOUBLE ' once: the time; below a day with clockOnly
    clockOnly AS LONG ' once 18:30: the next time the clock says so
    times AS STRING ' "09:00:00 18:30:00 ", or the three sets below
    secs AS STRING
    mins AS STRING
    hours AS STRING
    anyHour AS LONG ' cron: the hour is *
    doms AS STRING
    domMore AS STRING ' "L0 " last day, "L3 " 3 days before it, "W15 ", "LW ", "F " and "E " first and last working day
    domAny AS LONG
    mons AS STRING
    dows AS STRING
    dowMore AS STRING ' "2#1 " first Tuesday, "5L " last Friday
    dowAny AS LONG
    yearDays AS STRING ' yearly: "12-31 "
    onDays AS STRING
    onWork AS LONG
    noDays AS STRING
    noDates AS STRING ' "2026-12-25 12-31 "
    noHolidays AS LONG
    noTimes AS STRING ' "12:00:00 13:00:00 "
    hasBetween AS LONG
    openAt AS LONG
    closeAt AS LONG
    hasFrom AS LONG
    fromAt AS DOUBLE
    hasUntil AS LONG
    untilAt AS DOUBLE
    maxRuns AS LONG
    later AS DOUBLE ' random: seconds
    hasZone AS LONG
    zone AS LONG ' seconds ahead of UTC
END TYPE

' The rest of what is known of a job.
TYPE cwMore
    count AS LONG ' runs of the rule, for max
    planned AS DOUBLE ' the next run without its random delay
    utc AS DOUBLE ' the next run of a rule with a zone, in UTC
    extra AS DOUBLE ' a run besides the rule (try again, after another job); -1 none
    again AS LONG ' extra is another try
    tries AS LONG
    result AS STRING
    remark AS STRING
    text AS STRING ' the text the program gave with the job
    fails AS LONG
    took AS DOUBLE
    late AS DOUBLE
    tags AS STRING ' ",mail,night,"
    rank AS LONG
    missed AS STRING
    missedMax AS DOUBLE ' seconds; -1 no limit
    retries AS LONG
    retryWait AS DOUBLE
    retryTimes AS DOUBLE
    after AS STRING
    afterWhen AS STRING
    lateMax AS DOUBLE
    tookMax AS DOUBLE
END TYPE

TYPE cwPast
    at AS DOUBLE
    job AS STRING
    result AS STRING
    took AS DOUBLE
    late AS DOUBLE
    remark AS STRING
END TYPE

TYPE cwWatch
    title AS STRING
    since AS DOUBLE ' steady time when it was started
    lap AS DOUBLE ' what it showed at the last lap
    held AS LONG
    shown AS DOUBLE ' what it shows while it is held
    span AS DOUBLE ' countdown: seconds
END TYPE

' the time zone of the computer, from QBNex itself (as in its datetime module);
' only asked for when a rule or a call has a time zone
DECLARE LIBRARY
    FUNCTION cwSysOffset& ALIAS qb_ext_dt_offset (BYVAL ms AS DOUBLE)
    FUNCTION cwSysNow# ALIAS qb_ext_dt_now ()
END DECLARE

' the jobs: name, whether it is an "in" job, next run (seconds since
' 2000-01-01, local time), and when it is due by that or before (cwMark)
' The arrays grow when there are more than cwgRoom jobs (cwAdd). A job stays in
' its place in them; cwgAt has the places in the order the jobs were added, and
' after the first cwgN the places that are free.
DIM SHARED cwgN AS LONG, cwgRoom AS LONG, cwgFound AS LONG
REDIM SHARED cwgAt(1 TO 64) AS LONG, cwgWhen(1 TO 64) AS DOUBLE
REDIM SHARED cwgName(1 TO 64) AS STRING, cwgIn(1 TO 64) AS LONG
REDIM SHARED cwgRule(1 TO 64) AS cwRule, cwgMore(1 TO 64) AS cwMore
REDIM SHARED cwgNext(1 TO 64) AS DOUBLE, cwgLast(1 TO 64) AS DOUBLE, cwgRuns(1 TO 64) AS LONG
REDIM SHARED cwgPaused(1 TO 64) AS LONG, cwgOnce(1 TO 64) AS LONG
cwgRoom = 64
FOR cwgN = 1 TO cwgRoom: cwgAt(cwgN) = cwgN: NEXT
cwgN = 0
' the soonest of cwgWhen: cwgNever when none, -cwgNever when it has to be looked up
CONST cwgNever = 1D300
DIM SHARED cwgSoon AS DOUBLE
cwgSoon = cwgNever

' the clock: the job due in this turn, stop, a clock of the program's own
DIM SHARED cwgDue AS LONG, cwgStop AS LONG, cwgFake AS LONG, cwgFakeNow AS DOUBLE, cwgError AS STRING
' what to add to TIMER for the time now, and the time cwNow gave last
DIM SHARED cwgShift AS DOUBLE, cwgSeen AS DOUBLE
' the run of this turn: not reported yet, when it began (steady time); whether
' any job waits for another
DIM SHARED cwgOpen AS LONG, cwgBegan AS DOUBLE, cwgChained AS LONG
' the runs there were (a ring), warnings
DIM SHARED cwgPast(1 TO cwgMaxPast) AS cwPast, cwgPastN AS LONG, cwgPastTop AS LONG
DIM SHARED cwgWarn(1 TO 50) AS STRING, cwgWarnN AS LONG
' holidays: "|2026-12-25|12-31|" to look in, and their names
DIM SHARED cwgHolidays AS STRING, cwgHolidayN AS LONG
DIM SHARED cwgHolidayDay(1 TO cwgMaxHolidays) AS STRING, cwgHolidayTitle(1 TO cwgMaxHolidays) AS STRING
' the zone ClockZone set, whether any rule has a zone and how far ahead of UTC
' their next runs were counted (cwNow), numbers by chance
DIM SHARED cwgZoneSet AS LONG, cwgZone AS LONG, cwgZoned AS LONG, cwgAhead AS DOUBLE, cwgChance AS _INTEGER64
' stopwatches, and a time that only goes on (cwSteady)
DIM SHARED cwgWatch(1 TO cwgMaxWatches) AS cwWatch, cwgWatchN AS LONG
DIM SHARED cwgSteadyAdd AS DOUBLE, cwgSteadySum AS DOUBLE, cwgSteadyTimer AS DOUBLE, cwgSteadyClock AS DOUBLE, cwgSteadyOn AS LONG

'-------------------------------------------------------------------------------
' Jobs
'-------------------------------------------------------------------------------

' Adds a job, or changes the rule of a job with that name. rule:
'   "every 30s"  "every 5m"  "every 2h"  "every 1h30m" from now, again and again
'   "daily 09:00"   "daily 09:00,18:30"              every day at those times
'   "mon-fri 08:30"   "sat,sun 10:00"   "mon 07:00"   on those days
'   "workdays 08:30"                                 Monday to Friday, not on
'                                                    a ClockHoliday
'   "monthly 1,15 09:00"   "monthly last 18:00"      days of the month
'   "monthly first mon 09:00"   "monthly last workday 17:00"
'   "yearly 12-31 23:59"                             a day of the year
'   "cron 0 */6 * * *"   "@hourly"                   a cron line: minute hour
'                                                    day month weekday (with
'                                                    seconds first when six)
'   "once 2026-12-31 23:59"   "once 18:30"   "in 90s"   one time only ("at" is
'                                                    the same as "once")
'   "manual"                                         only JobRunNow, JobAfter
' and after a rule that repeats: on DAYS, between 09:00 and 17:00,
' except 12:00-13:00,sun,12-25,holidays, from DATE, until DATE, max 10,
' random 5m, zone +07:00.
' text is anything the program wants to find again in JobText (whom to remind
' of what); without it the job keeps the text it had.
' A rule that is not right stops the program with a message.
SUB Job (title AS STRING, rule AS STRING, OPTIONAL text AS STRING = "")
    DIM i AS LONG
    i = cwFind(title)
    IF i = 0 THEN i = cwAdd(title)
    IF NOT cwSetRule(i, rule) THEN PRINT "clockwork: job " + title + ": " + cwgError: SYSTEM 1
    IF text <> "" THEN cwgMore(i).text = text
END SUB

' Job for rules and names that users type: -1, or 0 when the rule is not right
' or there are too many jobs. JobRuleError says why; nothing is changed then.
FUNCTION JobAdd% (title AS STRING, rule AS STRING, OPTIONAL text AS STRING = "")
    JobAdd% = 0
    IF NOT JobRuleValid(rule) THEN EXIT FUNCTION
    IF cwFind(title) = 0 AND cwgN >= cwgMaxJobs THEN cwgError = "more than" + STR$(cwgMaxJobs) + " jobs": EXIT FUNCTION
    Job title, rule, text
    JobAdd% = -1
END FUNCTION

' The text that was given with the job.
FUNCTION JobText$ (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobText$ = cwgMore(i).text ELSE JobText$ = ""
END FUNCTION

' -1 when rule is a rule that Job takes. JobRuleError says what is wrong.
FUNCTION JobRuleValid% (rule AS STRING)
    DIM r AS cwRule
    JobRuleValid% = cwParse(rule, r)
END FUNCTION

' Why the last rule was not right ("" when it was).
FUNCTION JobRuleError$
    JobRuleError$ = cwgError
END FUNCTION

' Removes a job.
SUB JobRemove (title AS STRING)
    DIM i AS LONG, k AS LONG
    i = cwFind(title)
    IF i = 0 THEN EXIT SUB
    FOR k = cwgFound TO cwgN - 1: cwgAt(k) = cwgAt(k + 1): NEXT
    cwgAt(cwgN) = i: cwgN = cwgN - 1
    cwgSoon = -cwgNever
    IF cwgDue = i THEN cwgDue = 0: cwgOpen = 0
END SUB

' The job is not due until JobResume.
SUB JobPause (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN cwgPaused(i) = -1: cwMark i
END SUB

' The job is due again, from now on (runs it missed are not made up).
SUB JobResume (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i = 0 THEN EXIT SUB
    IF NOT cwgPaused(i) THEN EXIT SUB
    cwgPaused(i) = 0
    ' (a one-time job that is done stays done)
    IF cwgNext(i) >= 0 OR NOT cwgOnce(i) THEN cwSchedule i, cwNow
    cwMark i
END SUB

' Makes the job due at once, in the next turn of the loop. A one-time job is
' done after that; a paused job stays paused.
SUB JobRunNow (title AS STRING)
    DIM i AS LONG, now AS DOUBLE
    i = cwFind(title)
    IF i = 0 THEN EXIT SUB
    now = cwNow
    cwgNext(i) = now: cwgMore(i).planned = now
    IF cwgRule(i).hasZone THEN cwgMore(i).utc = now - cwOffsetNow
    cwMark i
END SUB

' -1 when there is a job with that name.
FUNCTION JobExists% (title AS STRING)
    JobExists% = (cwFind(title) > 0)
END FUNCTION

' How many times the job was due.
FUNCTION JobRuns& (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobRuns& = cwgRuns(i) ELSE JobRuns& = 0
END FUNCTION

' When the job is due next: "2026-12-14 09:00:00"; "" when never (paused,
' done, or no such job). n: the run after that (2), the one after it (3), ...
' up to 1000, as the rule has them.
FUNCTION NextRun$ (title AS STRING, OPTIONAL n AS LONG = 1)
    DIM i AS LONG, now AS DOUBLE, t AS DOUBLE, utc AS DOUBLE, k AS LONG, more AS LONG
    i = cwFind(title)
    NextRun$ = ""
    IF i = 0 THEN EXIT FUNCTION
    now = cwNow
    t = cwgWhen(i)
    IF t = cwgNever OR n < 1 OR n > 1000 THEN EXIT FUNCTION
    k = n
    IF t <> cwgNext(i) THEN ' a run besides the rule comes first
        IF k = 1 THEN NextRun$ = ClockText$(t): EXIT FUNCTION
        k = k - 1: t = cwgNext(i)
        IF t < 0 THEN EXIT FUNCTION
    END IF
    IF cwgRule(i).hasZone THEN t = cwgMore(i).utc + cwOffset(cwgMore(i).utc)
    IF k > 1 THEN
        IF cwgOnce(i) THEN EXIT FUNCTION
        more = cwgRule(i).maxRuns - cwgMore(i).count
        IF cwgRule(i).maxRuns > 0 AND k > more THEN EXIT FUNCTION
        t = cwgMore(i).planned
        IF t < now AND cwgMore(i).missed <> "all" THEN t = now
        FOR k = k TO 2 STEP -1
            t = cwRuleNext(cwgRule(i), t, utc)
            IF t < 0 THEN EXIT FUNCTION
        NEXT
    END IF
    NextRun$ = ClockText$(t)
END FUNCTION

' Seconds until the job is due (0 when it is due now); -1 when never.
FUNCTION SecondsToRun# (title AS STRING)
    DIM i AS LONG, t AS DOUBLE, now AS DOUBLE
    i = cwFind(title)
    SecondsToRun# = -1
    IF i = 0 THEN EXIT FUNCTION
    now = cwNow
    IF cwgWhen(i) = cwgNever THEN EXIT FUNCTION
    t = cwgWhen(i) - now
    IF t < 0 THEN t = 0
    SecondsToRun# = t
END FUNCTION

' When the job was last due: "2026-12-14 09:00:00"; "" when not yet.
FUNCTION LastRun$ (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    LastRun$ = ""
    IF i = 0 THEN EXIT FUNCTION
    IF cwgLast(i) >= 0 THEN LastRun$ = ClockText$(cwgLast(i))
END FUNCTION

' How many jobs there are.
FUNCTION JobCount&
    JobCount& = cwgN
END FUNCTION

' The name of job n (1 to JobCount).
FUNCTION JobName$ (n AS LONG)
    IF n >= 1 AND n <= cwgN THEN JobName$ = cwgName(cwgAt(n)) ELSE JobName$ = ""
END FUNCTION

' The rule of the job as it was given ("" when there is no such job).
FUNCTION JobRule$ (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobRule$ = cwgRule(i).text ELSE JobRule$ = ""
END FUNCTION

' -1 when the job is paused.
FUNCTION JobPaused% (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    JobPaused% = 0
    IF i THEN IF cwgPaused(i) THEN JobPaused% = -1
END FUNCTION

'-------------------------------------------------------------------------------
' How the jobs are run
'-------------------------------------------------------------------------------

' When several jobs are due, the one with the highest n comes first (0 at
' the start, below 0 is after the others).
SUB JobPriority (title AS STRING, n AS LONG)
    cwgMore(cwNeed("JobPriority", title)).rank = n
END SUB

' Gives the job tags, such as "mail,night", in place of those it had.
SUB JobTag (title AS STRING, tags AS STRING)
    DIM i AS LONG, p AS LONG, q AS LONG, t AS STRING, part AS STRING, all AS STRING
    i = cwNeed("JobTag", title)
    t = tags + ",": p = 1: all = ","
    DO WHILE p <= LEN(t)
        q = INSTR(p, t, ",")
        part = LTRIM$(RTRIM$(MID$(t, p, q - p)))
        IF part <> "" THEN IF INSTR(all, "," + part + ",") = 0 THEN all = all + part + ","
        p = q + 1
    LOOP
    IF all = "," THEN all = ""
    cwgMore(i).tags = all
END SUB

' The tags of the job: "mail,night".
FUNCTION JobTags$ (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    JobTags$ = ""
    IF i THEN IF LEN(cwgMore(i).tags) > 2 THEN JobTags$ = MID$(cwgMore(i).tags, 2, LEN(cwgMore(i).tags) - 2)
END FUNCTION

' -1 when the job has the tag.
FUNCTION JobHasTag% (title AS STRING, tag AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    JobHasTag% = 0
    IF i = 0 OR INSTR(tag, ",") > 0 OR LTRIM$(tag) = "" THEN EXIT FUNCTION
    IF INSTR(cwgMore(i).tags, "," + LTRIM$(RTRIM$(tag)) + ",") THEN JobHasTag% = -1
END FUNCTION

' JobPause and JobResume for every job with the tag.
SUB JobPauseTag (tag AS STRING)
    DIM k AS LONG
    FOR k = 1 TO cwgN
        IF JobHasTag(JobName$(k), tag) THEN JobPause JobName$(k)
    NEXT
END SUB

SUB JobResumeTag (tag AS STRING)
    DIM k AS LONG
    FOR k = 1 TO cwgN
        IF JobHasTag(JobName$(k), tag) THEN JobResume JobName$(k)
    NEXT
END SUB

' What happens to runs that were missed because the computer slept or the
' program was busy or not running (JobLoad): "once" makes them up with one run
' (as every job does at the start), "skip" leaves them out, "all" makes up each
' one. A run that is later than limit ("10m") is left out: 1 minute for
' "skip" and no limit for the others when it is not given.
SUB JobMissed (title AS STRING, policy AS STRING, OPTIONAL limit AS STRING = "")
    DIM i AS LONG, p AS STRING, s AS DOUBLE
    i = cwNeed("JobMissed", title)
    p = LCASE$(LTRIM$(RTRIM$(policy)))
    IF p <> "once" AND p <> "skip" AND p <> "all" THEN PRINT "clockwork: JobMissed " + title + ": " + policy + " is not once, skip or all": SYSTEM 1
    s = -1: IF p = "skip" THEN s = 60
    IF limit <> "" THEN s = cwNeedSpan("JobMissed", title, limit)
    cwgMore(i).missed = p: cwgMore(i).missedMax = s
END SUB

' After JobFail the job is tried again, up to times times: after wait ("30s"),
' then after factor times as long each time (2 when it is left out; at most a
' day). When the next run of the rule comes sooner, that is the next try.
SUB JobRetry (title AS STRING, times AS LONG, wait AS STRING, OPTIONAL factor AS DOUBLE = 2)
    DIM i AS LONG
    i = cwNeed("JobRetry", title)
    IF times < 0 OR times > 1000 THEN PRINT "clockwork: JobRetry " + title + ": from 0 to 1000 times": SYSTEM 1
    IF NOT (factor >= 1 AND factor <= 100) THEN PRINT "clockwork: JobRetry " + title + ": the factor is from 1 to 100": SYSTEM 1
    cwgMore(i).retryWait = cwNeedSpan("JobRetry", title, wait)
    cwgMore(i).retries = times: cwgMore(i).retryTimes = factor
END SUB

' The job is due each time the job first is done: when$ "ok" (when it is left
' out), "failed" (after the last try) or "any". A job that is not there yet
' is added with the rule "manual"; one that is there keeps its rule too.
' first = "" ends it.
SUB JobAfter (title AS STRING, first AS STRING, OPTIONAL whenDone AS STRING = "ok")
    DIM i AS LONG, w AS STRING
    w = LCASE$(LTRIM$(RTRIM$(whenDone)))
    IF w <> "ok" AND w <> "failed" AND w <> "any" THEN PRINT "clockwork: JobAfter " + title + ": " + whenDone + " is not ok, failed or any": SYSTEM 1
    IF first <> "" AND cwCircle(title, first) THEN PRINT "clockwork: JobAfter " + title + ": " + first + " already waits for it": SYSTEM 1
    i = cwFind(title)
    IF i = 0 THEN
        IF first = "" THEN EXIT SUB
        Job title, "manual"
        i = cwFind(title)
    END IF
    cwgMore(i).after = first: cwgMore(i).afterWhen = w: cwgChained = -1
END SUB

' Gives a JobWarning when the job starts later than late ("1m"), takes longer
' than took, or is still busy when its next run is due. "" is no limit.
SUB JobLimit (title AS STRING, late AS STRING, OPTIONAL took AS STRING = "")
    DIM i AS LONG
    i = cwNeed("JobLimit", title)
    cwgMore(i).lateMax = -1: cwgMore(i).tookMax = -1
    IF late <> "" THEN cwgMore(i).lateMax = cwNeedSpan("JobLimit", title, late)
    IF took <> "" THEN cwgMore(i).tookMax = cwNeedSpan("JobLimit", title, took)
END SUB

' The oldest warning that was not read yet; "" when none.
FUNCTION JobWarning$
    DIM k AS LONG
    JobWarning$ = ""
    IF cwgWarnN = 0 THEN EXIT FUNCTION
    JobWarning$ = cwgWarn(1)
    FOR k = 1 TO cwgWarnN - 1: cwgWarn(k) = cwgWarn(k + 1): NEXT
    cwgWarnN = cwgWarnN - 1
END FUNCTION

'-------------------------------------------------------------------------------
' How the runs went
'-------------------------------------------------------------------------------

' Says that the job of this turn is done, with a note for the history. A turn
' that ends without JobDone or JobFail counts as done.
SUB JobDone (OPTIONAL remark AS STRING = "")
    IF cwgOpen THEN cwFinish "ok", remark
END SUB

' Says that the job of this turn failed. JobRetry has it tried again.
SUB JobFail (OPTIONAL remark AS STRING = "")
    IF cwgOpen THEN cwFinish "failed", remark
END SUB

' How the last run went: "ok", "failed", "missed", "running" (in its turn), ""
' when there was none.
FUNCTION JobResult$ (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobResult$ = cwgMore(i).result ELSE JobResult$ = ""
END FUNCTION

' The note of the last run.
FUNCTION JobNote$ (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobNote$ = cwgMore(i).remark ELSE JobNote$ = ""
END FUNCTION

' How many runs failed.
FUNCTION JobFails& (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobFails& = cwgMore(i).fails ELSE JobFails& = 0
END FUNCTION

' Which try this is: 1, and 2 or more when it is tried again; 0 before the
' first run.
FUNCTION JobTry& (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobTry& = cwgMore(i).tries ELSE JobTry& = 0
END FUNCTION

' How many seconds the last run took.
FUNCTION JobTook# (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobTook# = cwgMore(i).took ELSE JobTook# = 0
END FUNCTION

' How many seconds after its time the last run began.
FUNCTION JobLate# (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN JobLate# = cwgMore(i).late ELSE JobLate# = 0
END FUNCTION

' How many runs the history has: the last 200 of all jobs, or those of one.
FUNCTION JobHistoryCount& (OPTIONAL title AS STRING = "")
    DIM k AS LONG, n AS LONG
    IF title = "" THEN JobHistoryCount& = cwgPastN: EXIT FUNCTION
    FOR k = 1 TO cwgPastN
        IF cwgPast(cwPastAt(k)).job = title THEN n = n + 1
    NEXT
    JobHistoryCount& = n
END FUNCTION

' Run n of the history, 1 is the newest: "2026-12-14 09:00:00  report  ok".
' With title only the runs of that job. part: "time", "job", "result", "took",
' "late" (seconds) or "note" for one part.
FUNCTION JobHistory$ (n AS LONG, OPTIONAL title AS STRING = "", OPTIONAL part AS STRING = "")
    DIM k AS LONG, seen AS LONG, p AS LONG, t AS STRING
    JobHistory$ = ""
    IF n < 1 THEN EXIT FUNCTION
    FOR k = 1 TO cwgPastN
        p = cwPastAt(k)
        IF title = "" OR cwgPast(p).job = title THEN
            seen = seen + 1
            IF seen = n THEN
                SELECT CASE LCASE$(part)
                    CASE "time": t = ClockText$(cwgPast(p).at)
                    CASE "job": t = cwgPast(p).job
                    CASE "result": t = cwgPast(p).result
                    CASE "took": t = cwNumber$(cwgPast(p).took)
                    CASE "late": t = cwNumber$(cwgPast(p).late)
                    CASE "note": t = cwgPast(p).remark
                    CASE ELSE
                        t = ClockText$(cwgPast(p).at) + "  " + cwgPast(p).job + "  " + cwgPast(p).result
                        IF cwgPast(p).remark <> "" THEN t = t + "  " + cwgPast(p).remark
                END SELECT
                JobHistory$ = t: EXIT FUNCTION
            END IF
        END IF
    NEXT
END FUNCTION

'-------------------------------------------------------------------------------
' The times of a rule
'-------------------------------------------------------------------------------

' When a rule that is not a job would be due: the first time after when
' ("2026-12-14 08:00"; now when it is left out), or the one after it (n = 2), up
' to 1000. "" when never, or when the rule is not right.
FUNCTION JobRuleNext$ (rule AS STRING, OPTIONAL n AS LONG = 1, OPTIONAL when AS STRING = "")
    DIM r AS cwRule, t AS DOUBLE, utc AS DOUBLE, k AS LONG
    JobRuleNext$ = ""
    IF NOT cwParse(rule, r) THEN EXIT FUNCTION
    IF n < 1 OR n > 1000 THEN EXIT FUNCTION
    IF n > 1 AND r.kind >= 3 THEN EXIT FUNCTION
    IF r.maxRuns > 0 AND n > r.maxRuns THEN EXIT FUNCTION
    IF when = "" THEN t = cwNow ELSE t = cwNeedTime("JobRuleNext", when)
    FOR k = 1 TO n
        t = cwRuleNext(r, t, utc)
        IF t < 0 THEN EXIT FUNCTION
    NEXT
    JobRuleNext$ = ClockText$(t)
END FUNCTION

'-------------------------------------------------------------------------------
' Holidays
'-------------------------------------------------------------------------------

' A day that "workdays" and "except holidays" leave out: "2026-04-13", or
' "12-31" for every year. A day that is there gets the new name.
SUB ClockHoliday (day AS STRING, OPTIONAL title AS STRING = "")
    IF NOT cwAddHoliday(LTRIM$(RTRIM$(day)), title) THEN PRINT "clockwork: ClockHoliday " + day + ": " + cwgError: SYSTEM 1
    cwAgain
END SUB

' Forgets every holiday.
SUB ClockHolidayClear
    cwgHolidays = "": cwgHolidayN = 0
    cwAgain
END SUB

' The name of the holiday at a time (now when it is left out); "" when it is
' none or has no name.
FUNCTION ClockHolidayName$ (OPTIONAL seconds AS DOUBLE = -1D300)
    DIM t AS DOUBLE, k AS LONG, full AS STRING
    ClockHolidayName$ = ""
    t = seconds: IF t = -1D300 THEN t = cwNow
    full = ClockText$(t, "date")
    FOR k = 1 TO cwgHolidayN
        IF cwgHolidayDay(k) = full THEN ClockHolidayName$ = cwgHolidayTitle(k): EXIT FUNCTION
    NEXT
    FOR k = 1 TO cwgHolidayN
        IF cwgHolidayDay(k) = RIGHT$(full, 5) THEN ClockHolidayName$ = cwgHolidayTitle(k): EXIT FUNCTION
    NEXT
END FUNCTION

' -1 when the day of a time (now when it is left out) is a holiday.
FUNCTION ClockIsHoliday% (OPTIONAL seconds AS DOUBLE = -1D300)
    DIM t AS DOUBLE
    t = seconds: IF t = -1D300 THEN t = cwNow
    ClockIsHoliday% = cwHoliday(INT(t / 86400#))
END FUNCTION

' -1 when the day is a working day: Monday to Friday and not a holiday.
FUNCTION ClockIsWorkday% (OPTIONAL seconds AS DOUBLE = -1D300)
    DIM t AS DOUBLE
    t = seconds: IF t = -1D300 THEN t = cwNow
    ClockIsWorkday% = cwWorkday(INT(t / 86400#))
END FUNCTION

'-------------------------------------------------------------------------------
' The loop
'-------------------------------------------------------------------------------

' Sleeps until a job is due and gives -1; 0 after ClockStop, or when no job
' will ever be due again. The loop of a program of jobs:
'   DO WHILE ClockWait ... LOOP
FUNCTION ClockWait%
    DIM t AS DOUBLE
    DO
        IF ClockPoll THEN ClockWait% = -1: EXIT FUNCTION
        IF cwgStop THEN ClockWait% = 0: EXIT FUNCTION
        IF cwgSoon = cwgNever THEN ClockWait% = 0: EXIT FUNCTION
        t = cwgSoon - ClockNow
        IF cwgFake THEN
            IF t > 0 THEN cwgFakeNow = cwgFakeNow + t
        ELSE
            IF t > 1 THEN t = 1
            IF t < 0.005 THEN t = 0.005
            _DELAY t
        END IF
    LOOP
END FUNCTION

' Like ClockWait but never waits: -1 when a job is due now, else 0. For a
' program that does something else too, such as a formkit window or a webnest
' server:
'   DO WHILE FormOpen
'       IF ClockPoll THEN IF Due("save") THEN SaveAll
'       ...
'   LOOP
FUNCTION ClockPoll%
    DIM i AS LONG, k AS LONG, now AS DOUBLE, best AS LONG, t AS DOUBLE, bestT AS DOUBLE, soon AS DOUBLE, byRule AS LONG
    ClockPoll% = 0
    IF cwgOpen THEN cwFinish "ok", ""
    cwgDue = 0
    IF cwgStop THEN EXIT FUNCTION
    now = cwNow
    DO
        IF cwgSoon > now + 0.0005 THEN EXIT FUNCTION
        ' the job that comes first, and the soonest time of the others
        best = 0: soon = cwgNever
        FOR k = 1 TO cwgN
            i = cwgAt(k): t = cwgWhen(i)
            IF t <= now + 0.0005 THEN
                IF best THEN
                    IF cwgMore(i).rank > cwgMore(best).rank OR (cwgMore(i).rank = cwgMore(best).rank AND t < bestT) THEN SWAP i, best: SWAP t, bestT
                ELSE
                    best = i: bestT = t: t = cwgNever
                END IF
            END IF
            IF t < soon THEN soon = t
        NEXT
        cwgSoon = soon
        IF best = 0 THEN EXIT FUNCTION
        byRule = (cwgNext(best) >= 0 AND cwgNext(best) <= now + 0.0005)
        IF byRule THEN bestT = cwgNext(best)
        IF NOT byRule OR cwgMore(best).missedMax < 0 OR now - bestT <= cwgMore(best).missedMax THEN EXIT DO
        ' too late for this run: it is missed, with those after it that are too late too
        cwAddPast bestT, cwgName(best), "missed", 0, now - bestT, ""
        cwgMore(best).result = "missed": cwgMore(best).remark = ""
        IF cwgOnce(best) THEN
            cwgNext(best) = -1: cwMark best
        ELSE
            ' on to the first run that is not too late, or the next one
            t = now - cwgMore(best).missedMax - 0.001
            IF t < cwgMore(best).planned THEN t = cwgMore(best).planned
            IF cwgRule(best).kind = 1 THEN t = cwgMore(best).planned + INT((t - cwgMore(best).planned) / cwgRule(best).span) * cwgRule(best).span
            cwSchedule best, t
        END IF
    LOOP
    cwgDue = best: cwgOpen = -1: cwgBegan = cwSteady
    cwgRuns(best) = cwgRuns(best) + 1
    cwgLast(best) = bestT
    cwgMore(best).late = now - bestT: IF now < bestT THEN cwgMore(best).late = 0
    cwgMore(best).took = 0: cwgMore(best).result = "running": cwgMore(best).remark = ""
    IF NOT byRule AND cwgMore(best).again THEN cwgMore(best).tries = cwgMore(best).tries + 1 ELSE cwgMore(best).tries = 1
    IF byRule OR cwgMore(best).extra <= now + 0.0005 THEN cwgMore(best).extra = -1: cwgMore(best).again = 0
    IF byRule THEN
        cwgMore(best).count = cwgMore(best).count + 1
        IF cwgOnce(best) THEN
            cwgNext(best) = -1
        ELSEIF cwgMore(best).missed = "all" THEN
            cwSchedule best, cwgMore(best).planned
        ELSE
            ' (a clock that is a hair before the run must not give it again)
            IF bestT > now THEN cwSchedule best, bestT ELSE cwSchedule best, now
        END IF
    END IF
    cwMark best
    IF cwgMore(best).lateMax >= 0 AND cwgMore(best).late > cwgMore(best).lateMax THEN cwWarn cwgName(best) + " started " + cwSpanWords$(cwgMore(best).late, 0) + " late"
    ClockPoll% = -1
END FUNCTION

' -1 when title is the job that is due in this turn of the loop.
FUNCTION Due% (title AS STRING)
    Due% = 0
    IF cwgDue = 0 THEN EXIT FUNCTION
    IF cwgName(cwgDue) = title THEN Due% = -1
END FUNCTION

' The name of the job that is due in this turn ("" when none).
FUNCTION DueJob$
    IF cwgDue THEN DueJob$ = cwgName(cwgDue) ELSE DueJob$ = ""
END FUNCTION

' ClockWait gives 0 from now on.
SUB ClockStop
    cwgStop = -1
END SUB

'-------------------------------------------------------------------------------
' Time
'-------------------------------------------------------------------------------

' The time now, as seconds since 2000-01-01 00:00 local time (with
' milliseconds). ClockSetTime gives the program a clock of its own.
FUNCTION ClockNow#
    DIM d1 AS STRING, d2 AS STRING, h AS STRING, t AS DOUBLE, whole AS DOUBLE, n AS DOUBLE
    IF cwgFake THEN ClockNow# = cwgFakeNow: EXIT FUNCTION
    DO
        d1 = DATE$: t = TIMER(.001): h = TIME$: d2 = DATE$
    LOOP UNTIL d1 = d2
    ' DATE$ and TIME$ follow the clock of the computer (midnight, summer time,
    ' a clock that is set) but only have seconds; TIMER has the part of a
    ' second, but counts on from when the program started and does not follow.
    whole = cwDays(VAL(RIGHT$(d1, 4)), VAL(LEFT$(d1, 2)), VAL(MID$(d1, 4, 2))) * 86400#
    whole = whole + VAL(LEFT$(h, 2)) * 3600# + VAL(MID$(h, 4, 2)) * 60# + VAL(RIGHT$(h, 2))
    n = t + cwgShift
    SELECT CASE INT(n) - whole
        CASE 0
        CASE -1: n = whole ' the two change seconds a moment apart
        CASE 1: n = whole + 0.999999
        CASE ELSE: n = whole + (n - INT(n))
    END SELECT
    cwgShift = n - t
    ClockNow# = n
END FUNCTION

' Seconds since 2000-01-01 as "2026-12-14 09:00:00" (local time); now when they are
' left out. part: "date" for 2026-12-14, "time" for 09:00, "long" for
' Monday 14 December 2026, "thai" for ThaiDate(date, "full") of siamtext,
' "week" for 2026-W51-1 (ISO week and weekday).
FUNCTION ClockText$ (OPTIONAL seconds AS DOUBLE = -1D300, OPTIONAL part AS STRING = "")
    DIM d AS LONG, s AS LONG, y AS LONG, m AS LONG, dd AS LONG, t AS STRING, wy AS LONG, wk AS LONG
    IF seconds = -1D300 THEN seconds = cwNow
    d = INT(seconds / 86400#)
    s = INT(seconds - d * 86400#)
    cwCivil d, y, m, dd
    t = cw4$(y) + "-" + cw2$(m) + "-" + cw2$(dd) + " " + cwClockText$(s)
    SELECT CASE LCASE$(part)
        CASE "date": t = LEFT$(t, LEN(t) - 9)
        CASE "time": t = MID$(t, LEN(t) - 7, 5)
        CASE "long": t = cwDayName$(cwWeekday(d), 0) + STR$(dd) + " " + cwMonthName$(m, 0) + STR$(y)
        CASE "thai": t = stDate$(LEFT$(t, LEN(t) - 9), "full")
        CASE "week"
            cwIsoWeek d, wy, wk
            t = cw4$(wy) + "-W" + cw2$(wk) + "-" + LTRIM$(STR$((cwWeekday(d) + 6) MOD 7 + 1))
    END SELECT
    ClockText$ = t
END FUNCTION

' "2026-12-14 09:00" or "2026-12-14 09:00:30" or "2026-12-14" as seconds
' since 2000-01-01 (below 0 before that); -1 when it is not a date.
FUNCTION ClockSeconds# (text AS STRING)
    DIM t AS STRING, y AS LONG, m AS LONG, d AS LONG, hh AS LONG, mm AS LONG, ss AS LONG
    t = LTRIM$(RTRIM$(text))
    ClockSeconds# = -1
    IF LEN(t) <> 10 AND LEN(t) <> 16 AND LEN(t) <> 19 THEN EXIT FUNCTION
    IF NOT cwReadDate(LEFT$(t, 10), y, m, d) THEN EXIT FUNCTION
    IF LEN(t) >= 16 THEN
        IF MID$(t, 11, 1) <> " " AND UCASE$(MID$(t, 11, 1)) <> "T" THEN EXIT FUNCTION
        IF NOT cwClock(MID$(t, 12), hh, mm, ss) THEN EXIT FUNCTION
    END IF
    ClockSeconds# = cwDays(y, m, d) * 86400# + hh * 3600# + mm * 60# + ss
END FUNCTION

' Gives the program a clock of its own that starts at when ("2026-12-14
' 08:59"), for tests and demos: ClockWait then jumps to the next job at once
' instead of sleeping. ClockSetTime "" goes back to the real clock.
SUB ClockSetTime (when AS STRING)
    DIM s AS DOUBLE, was AS DOUBLE, i AS LONG, k AS LONG, steady AS DOUBLE
    was = cwNow
    IF when = "" THEN
        IF NOT cwgFake THEN EXIT SUB
        steady = cwSteady
        cwgFake = 0: s = ClockNow
    ELSE
        s = ClockSeconds#(when)
        IF s < 0 THEN PRINT "clockwork: ClockSetTime " + when + " is not a date": SYSTEM 1
        steady = cwSteady
        cwgFake = -1: cwgFakeNow = s
    END IF
    cwgSteadyAdd = cwgSteadyAdd + steady - cwSteady ' stopwatches go on from where they were
    cwgSeen = s
    cwgAhead = cwgNever
    FOR k = 1 TO cwgN
        i = cwgAt(k)
        IF NOT cwgOnce(i) THEN
            cwSchedule i, s
        ELSEIF cwgIn(i) AND cwgNext(i) >= 0 THEN
            cwgNext(i) = cwgNext(i) - was + s ' it still has as long to wait
        END IF
        IF cwgMore(i).extra >= 0 THEN cwgMore(i).extra = cwgMore(i).extra - was + s
        cwMark i
    NEXT
END SUB

' Moves the program's own clock (ClockSetTime) on by seconds.
SUB ClockAdvance (seconds AS DOUBLE)
    IF NOT cwgFake THEN EXIT SUB
    cwgFakeNow = cwgFakeNow + seconds
    IF seconds < 0 THEN cwgSteadyAdd = cwgSteadyAdd - seconds ' a clock that is set back
END SUB

' How far the local time is ahead of UTC, such as "+07:00", for rules and
' calls with a zone. "" goes back to the zone of the computer.
SUB ClockZone (zone AS STRING)
    DIM z AS LONG
    IF LTRIM$(zone) = "" THEN cwgZoneSet = 0: EXIT SUB
    z = cwNeedZone("ClockZone", zone)
    cwgZone = z: cwgZoneSet = -1
END SUB

' A local time as the time in a zone: "utc", "+07:00", "-3:30".
FUNCTION ClockToZone# (seconds AS DOUBLE, zone AS STRING)
    ClockToZone# = cwUtc(seconds) + cwNeedZone("ClockToZone", zone)
END FUNCTION

' A time in a zone as local time.
FUNCTION ClockFromZone# (seconds AS DOUBLE, zone AS STRING)
    DIM u AS DOUBLE
    u = seconds - cwNeedZone("ClockFromZone", zone)
    ClockFromZone# = u + cwOffset(u)
END FUNCTION

'-------------------------------------------------------------------------------
' Dates and lengths of time
'-------------------------------------------------------------------------------

' A time with n units added (n below 0 goes back). unit: seconds, minutes,
' hours, days, weeks, months, years, weekdays (Monday to Friday) or workdays
' (not on holidays either). A month later than January 31 is the last day of
' February.
FUNCTION ClockAdd# (seconds AS DOUBLE, n AS LONG, unit AS STRING)
    DIM u AS STRING, t AS DOUBLE, d AS LONG, y AS LONG, m AS LONG, dd AS LONG, k AS LONG, stp AS LONG, idle AS LONG
    u = cwUnit$("ClockAdd", unit)
    SELECT CASE u
        CASE "second": t = seconds + n
        CASE "minute": t = seconds + n * 60#
        CASE "hour": t = seconds + n * 3600#
        CASE "day": t = seconds + n * 86400#
        CASE "week": t = seconds + n * 604800#
        CASE "month", "year"
            IF ABS(n) > 120000 THEN cwTooFar "ClockAdd"
            d = INT(seconds / 86400#)
            cwCivil d, y, m, dd
            k = n: IF u = "year" THEN k = n * 12
            k = y * 12 + m - 1 + k
            IF k < 12 OR k > 119999 THEN cwTooFar "ClockAdd"
            y = k \ 12: m = k MOD 12 + 1
            IF dd > cwMonthDays(y, m) THEN dd = cwMonthDays(y, m)
            t = cwDays(y, m, dd) * 86400# + (seconds - d * 86400#)
        CASE ELSE
            IF ABS(n) > 1000000 THEN cwTooFar "ClockAdd"
            d = INT(seconds / 86400#): t = seconds - d * 86400#
            stp = SGN(n)
            DO WHILE k < ABS(n)
                d = d + stp
                IF cwCounts(d, u) THEN k = k + 1: idle = 0 ELSE idle = idle + 1
                IF idle > 3700 THEN PRINT "clockwork: ClockAdd: there are no working days between the holidays": SYSTEM 1
            LOOP
            t = d * 86400# + t
    END SELECT
    ' (years 1 to 9999)
    IF t < -63082281600# OR t >= 252455616000# THEN cwTooFar "ClockAdd"
    ClockAdd# = t
END FUNCTION

' How many whole units there are from one time to another (below 0 when the
' second is earlier). The units of ClockAdd; weekdays and workdays count the
' days after the first up to the second.
FUNCTION ClockDiff# (first AS DOUBLE, second AS DOUBLE, unit AS STRING)
    DIM u AS STRING, n AS DOUBLE, a AS LONG, b AS LONG, y1 AS LONG, m1 AS LONG, y2 AS LONG, m2 AS LONG, dd AS LONG, k AS LONG
    u = cwUnit$("ClockDiff", unit)
    IF second < first THEN ClockDiff# = -ClockDiff#(second, first, unit): EXIT FUNCTION
    SELECT CASE u
        CASE "second": n = INT(second - first)
        CASE "minute": n = INT((second - first) / 60)
        CASE "hour": n = INT((second - first) / 3600)
        CASE "day": n = INT((second - first) / 86400#)
        CASE "week": n = INT((second - first) / 604800#)
        CASE "month", "year"
            cwCivil INT(first / 86400#), y1, m1, dd
            cwCivil INT(second / 86400#), y2, m2, dd
            k = (y2 - y1) * 12 + m2 - m1
            IF k > 0 THEN IF ClockAdd#(first, k, "months") > second THEN k = k - 1
            IF u = "year" THEN k = k \ 12
            n = k
        CASE ELSE
            a = INT(first / 86400#): b = INT(second / 86400#)
            IF u = "weekday" THEN ' whole weeks have five; look at the rest
                n = ((b - a) \ 7) * 5#
                a = b - (b - a) MOD 7
            END IF
            FOR k = a + 1 TO b
                IF cwCounts(k, u) THEN n = n + 1
            NEXT
    END SELECT
    ClockDiff# = n
END FUNCTION

' One part of a time as a number. part: year, month, day, hour, minute, second,
' weekday (1 is Monday, 7 is Sunday), yearday, week (ISO, 1 to 53), weekyear (the
' year that week belongs to), quarter, monthdays (days in the month), leap (-1
' in a leap year).
FUNCTION ClockPart& (seconds AS DOUBLE, part AS STRING)
    DIM d AS LONG, s AS LONG, y AS LONG, m AS LONG, dd AS LONG, wy AS LONG, wk AS LONG, n AS LONG
    d = INT(seconds / 86400#)
    s = INT(seconds - d * 86400#)
    cwCivil d, y, m, dd
    cwIsoWeek d, wy, wk
    SELECT CASE LCASE$(part)
        CASE "year": n = y
        CASE "month": n = m
        CASE "day": n = dd
        CASE "hour": n = s \ 3600
        CASE "minute": n = (s \ 60) MOD 60
        CASE "second": n = s MOD 60
        CASE "weekday": n = (cwWeekday(d) + 6) MOD 7 + 1
        CASE "yearday": n = d - cwDays(y, 1, 1) + 1
        CASE "week": n = wk
        CASE "weekyear": n = wy
        CASE "quarter": n = (m + 2) \ 3
        CASE "monthdays": n = cwMonthDays(y, m)
        CASE "leap": n = (cwMonthDays(y, 2) = 29)
        CASE ELSE: PRINT "clockwork: ClockPart: " + part + " is not a part of a time": SYSTEM 1
    END SELECT
    ClockPart& = n
END FUNCTION

' "1h30m", "90s" or "2d" as seconds; -1 when it is not a length of time.
FUNCTION ClockSpan# (text AS STRING)
    DIM s AS DOUBLE
    IF cwSpan(LCASE$(LTRIM$(RTRIM$(text))), s) = 0 THEN ClockSpan# = s ELSE ClockSpan# = -1
END FUNCTION

' Seconds in words: "1 hour 30 minutes". lang "th" for Thai.
FUNCTION ClockSpanText$ (seconds AS DOUBLE, OPTIONAL lang AS STRING = "en")
    IF seconds < 0 THEN ClockSpanText$ = "-" + cwSpanWords$(-seconds, cwThai(lang)) ELSE ClockSpanText$ = cwSpanWords$(seconds, cwThai(lang))
END FUNCTION

'-------------------------------------------------------------------------------
' Stopwatch and countdown
'-------------------------------------------------------------------------------

' Starts a stopwatch with that name, from 0 (again). Up to 64 names.
SUB ClockWatch (title AS STRING)
    DIM k AS LONG
    k = cwFindWatch(title)
    IF k = 0 THEN
        IF cwgWatchN >= cwgMaxWatches THEN PRINT "clockwork: more than"; cwgMaxWatches; "stopwatches": SYSTEM 1
        cwgWatchN = cwgWatchN + 1: k = cwgWatchN
        cwgWatch(k).title = title
    END IF
    cwgWatch(k).since = cwSteady: cwgWatch(k).lap = 0: cwgWatch(k).held = 0: cwgWatch(k).shown = 0: cwgWatch(k).span = 0
END SUB

' Starts a countdown of that length ("5m", "1h30m"). ClockLeft says what is
' left; the stopwatch statements work on it too.
SUB ClockCountdown (title AS STRING, length AS STRING)
    DIM s AS DOUBLE
    s = cwNeedSpan("ClockCountdown", title, length)
    ClockWatch title
    cwgWatch(cwFindWatch(title)).span = s
END SUB

' Seconds on the stopwatch, without the time it was paused; 0 when there is
' none with that name.
FUNCTION ClockElapsed# (title AS STRING)
    DIM k AS LONG
    k = cwFindWatch(title)
    ClockElapsed# = 0
    IF k = 0 THEN EXIT FUNCTION
    IF cwgWatch(k).held THEN ClockElapsed# = cwgWatch(k).shown ELSE ClockElapsed# = cwSteady - cwgWatch(k).since
END FUNCTION

' Seconds since the last ClockLap (or the start), and begins the next lap.
FUNCTION ClockLap# (title AS STRING)
    DIM k AS LONG, t AS DOUBLE
    k = cwFindWatch(title)
    ClockLap# = 0
    IF k = 0 THEN EXIT FUNCTION
    t = ClockElapsed#(title)
    ClockLap# = t - cwgWatch(k).lap
    cwgWatch(k).lap = t
END FUNCTION

' Stops the stopwatch or countdown until ClockWatchResume.
SUB ClockWatchPause (title AS STRING)
    DIM k AS LONG
    k = cwFindWatch(title)
    IF k = 0 THEN EXIT SUB
    cwgWatch(k).shown = ClockElapsed#(title): cwgWatch(k).held = -1
END SUB

SUB ClockWatchResume (title AS STRING)
    DIM k AS LONG
    k = cwFindWatch(title)
    IF k = 0 THEN EXIT SUB
    IF cwgWatch(k).held THEN cwgWatch(k).since = cwSteady - cwgWatch(k).shown: cwgWatch(k).held = 0
END SUB

' Seconds left on the countdown; 0 when it is over or there is none.
FUNCTION ClockLeft# (title AS STRING)
    DIM k AS LONG, t AS DOUBLE
    k = cwFindWatch(title)
    ClockLeft# = 0
    IF k = 0 THEN EXIT FUNCTION
    t = cwgWatch(k).span - ClockElapsed#(title)
    IF t > 0 THEN ClockLeft# = t
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' The time now, for the jobs. When the clock went back (the end of summer
' time, a clock that was set), what counts from a moment (every, in) goes back
' with it, and a cron line is looked up again. But a job at fixed hours does not
' run twice in the hour that comes twice: up to 3 hours it keeps its time. A
' rule with a zone goes by UTC, so nothing changes for it.
FUNCTION cwNow#
    DIM now AS DOUBLE, back AS DOUBLE, i AS LONG, k AS LONG, hourly AS LONG, ahead AS DOUBLE
    now = ClockNow
    back = cwgSeen - now
    cwgSeen = now
    IF back > 1.5 THEN
        FOR k = 1 TO cwgN
            i = cwgAt(k)
            IF cwgMore(i).extra >= 0 THEN
                cwgMore(i).extra = cwgMore(i).extra - back
                IF cwgMore(i).extra < now THEN cwgMore(i).extra = now
            END IF
            IF cwgNext(i) >= 0 AND NOT cwgRule(i).hasZone THEN
                IF cwgRule(i).kind = 2 OR (cwgRule(i).kind = 1 AND cwgRule(i).hasFrom) THEN
                    hourly = cwgRule(i).anyHour OR (cwgRule(i).kind = 1 AND cwgRule(i).span < 86400)
                    IF hourly OR back > 10800 THEN cwSchedule i, now
                ELSEIF cwgIn(i) OR NOT cwgOnce(i) THEN
                    cwgNext(i) = cwgNext(i) - back
                    IF cwgNext(i) < now THEN cwgNext(i) = now
                    cwgMore(i).planned = cwgNext(i)
                END IF
            END IF
            cwMark i
        NEXT
    END IF
    IF cwgZoned THEN
        ahead = cwOffsetNow
        IF ahead <> cwgAhead THEN
            FOR k = 1 TO cwgN
                i = cwgAt(k)
                IF cwgRule(i).hasZone AND cwgNext(i) >= 0 THEN
                    cwgMore(i).planned = cwgMore(i).planned + cwgMore(i).utc + ahead - cwgNext(i)
                    cwgNext(i) = cwgMore(i).utc + ahead
                    cwMark i
                END IF
            NEXT
            cwgAhead = ahead
        END IF
    END IF
    cwNow# = now
END FUNCTION

' Where the job is in the arrays; 0 when there is none. The search begins with
' the job that was found last, so asking for the same one again, or for one
' after the other, takes no time.
FUNCTION cwFind& (title AS STRING)
    DIM n AS LONG, k AS LONG
    k = cwgFound
    FOR n = 1 TO cwgN
        IF k < 1 OR k > cwgN THEN k = 1
        IF cwgName(cwgAt(k)) = title THEN cwgFound = k: cwFind& = cwgAt(k): EXIT FUNCTION
        k = k + 1
    NEXT
    cwFind& = 0
END FUNCTION

' A new job without a rule.
FUNCTION cwAdd& (title AS STRING)
    DIM blank AS cwMore, i AS LONG
    IF cwgN >= cwgMaxJobs THEN PRINT "clockwork: more than"; cwgMaxJobs; "jobs": SYSTEM 1
    IF cwgN = cwgRoom THEN
        cwgRoom = cwgRoom * 2
        REDIM _PRESERVE cwgAt(1 TO cwgRoom) AS LONG, cwgWhen(1 TO cwgRoom) AS DOUBLE
        FOR i = cwgN + 1 TO cwgRoom: cwgAt(i) = i: NEXT
        REDIM _PRESERVE cwgName(1 TO cwgRoom) AS STRING, cwgIn(1 TO cwgRoom) AS LONG
        REDIM _PRESERVE cwgRule(1 TO cwgRoom) AS cwRule, cwgMore(1 TO cwgRoom) AS cwMore
        REDIM _PRESERVE cwgNext(1 TO cwgRoom) AS DOUBLE, cwgLast(1 TO cwgRoom) AS DOUBLE, cwgRuns(1 TO cwgRoom) AS LONG
        REDIM _PRESERVE cwgPaused(1 TO cwgRoom) AS LONG, cwgOnce(1 TO cwgRoom) AS LONG
    END IF
    cwgN = cwgN + 1: i = cwgAt(cwgN)
    cwgName(i) = title: cwgRuns(i) = 0: cwgLast(i) = -1: cwgWhen(i) = cwgNever
    blank.extra = -1: blank.missedMax = -1: blank.lateMax = -1: blank.tookMax = -1: blank.retryTimes = 2
    cwgMore(i) = blank
    cwAdd& = i
END FUNCTION

' The job that a statement is about; stops when there is none.
FUNCTION cwNeed& (who AS STRING, title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i = 0 THEN PRINT "clockwork: " + who + ": there is no job " + title: SYSTEM 1
    cwNeed& = i
END FUNCTION

' Works out when job i is due: by its rule or before that (another try, after a
' job), cwgNever when it is not. Every change of its times ends with this.
SUB cwMark (i AS LONG)
    DIM t AS DOUBLE
    t = cwgNext(i)
    IF cwgMore(i).extra >= 0 THEN IF t < 0 OR cwgMore(i).extra < t THEN t = cwgMore(i).extra
    IF t < 0 OR cwgPaused(i) THEN t = cwgNever
    IF t < cwgSoon THEN
        cwgSoon = t
    ELSEIF cwgWhen(i) = cwgSoon AND t > cwgSoon THEN
        cwgSoon = -cwgNever
    END IF
    cwgWhen(i) = t
END SUB

' The run of this turn is over: result "ok" or "failed". Tries it again later,
' or makes the jobs due that wait for it.
SUB cwFinish (result AS STRING, remark AS STRING)
    DIM i AS LONG, k AS LONG, n AS LONG, now AS DOUBLE, wait AS DOUBLE, limited AS LONG
    cwgOpen = 0
    now = cwNow
    i = cwgDue
    cwgMore(i).took = cwSteady - cwgBegan
    cwgMore(i).result = result: cwgMore(i).remark = cwLine$(remark)
    cwAddPast cwgLast(i), cwgName(i), result, cwgMore(i).took, cwgMore(i).late, cwgMore(i).remark
    limited = (cwgMore(i).lateMax >= 0 OR cwgMore(i).tookMax >= 0)
    IF cwgMore(i).tookMax >= 0 AND cwgMore(i).took > cwgMore(i).tookMax THEN
        cwWarn cwgName(i) + " took " + cwSpanWords$(cwgMore(i).took, 0) + ", more than " + cwSpanWords$(cwgMore(i).tookMax, 0)
    END IF
    IF limited AND cwgNext(i) >= 0 AND cwgNext(i) < now AND cwgNext(i) > cwgLast(i) THEN cwWarn cwgName(i) + " was still busy when its next run was due"
    IF result = "failed" THEN
        cwgMore(i).fails = cwgMore(i).fails + 1
        IF cwgMore(i).tries <= cwgMore(i).retries THEN
            wait = cwgMore(i).retryWait
            FOR k = 2 TO cwgMore(i).tries
                IF wait < 86400 THEN wait = wait * cwgMore(i).retryTimes
            NEXT
            IF wait > 86400 THEN wait = 86400
            IF cwgNext(i) < 0 OR now + wait < cwgNext(i) THEN
                cwgMore(i).extra = now + wait: cwgMore(i).again = -1: cwMark i
                EXIT SUB
            END IF
        END IF
    END IF
    IF NOT cwgChained THEN EXIT SUB
    FOR n = 1 TO cwgN
        k = cwgAt(n)
        IF cwgMore(k).after = cwgName(i) AND k <> i AND NOT cwgPaused(k) THEN
            IF cwgMore(k).afterWhen = "any" OR cwgMore(k).afterWhen = result THEN cwgMore(k).extra = now: cwgMore(k).again = 0: cwMark k
        END IF
    NEXT
END SUB

' -1 when title may not wait for first: first is title or waits for it already.
FUNCTION cwCircle% (title AS STRING, first AS STRING)
    DIM t AS STRING, k AS LONG, i AS LONG
    t = first
    cwCircle% = 0
    FOR k = 0 TO cwgN
        IF t = title THEN cwCircle% = -1: EXIT FUNCTION
        i = cwFind(t)
        IF i = 0 THEN EXIT FUNCTION
        t = cwgMore(i).after
        IF t = "" THEN EXIT FUNCTION
    NEXT
END FUNCTION

SUB cwAddPast (at AS DOUBLE, title AS STRING, result AS STRING, took AS DOUBLE, late AS DOUBLE, remark AS STRING)
    cwgPastTop = cwgPastTop MOD cwgMaxPast + 1
    IF cwgPastN < cwgMaxPast THEN cwgPastN = cwgPastN + 1
    cwgPast(cwgPastTop).at = at: cwgPast(cwgPastTop).job = title: cwgPast(cwgPastTop).result = result
    cwgPast(cwgPastTop).took = took: cwgPast(cwgPastTop).late = late: cwgPast(cwgPastTop).remark = remark
END SUB

' Where run k of the history is, 1 is the newest.
FUNCTION cwPastAt& (k AS LONG)
    DIM p AS LONG
    p = cwgPastTop - k + 1
    IF p < 1 THEN p = p + cwgMaxPast
    cwPastAt& = p
END FUNCTION

' Keeps a warning for JobWarning (the last 50).
SUB cwWarn (text AS STRING)
    DIM k AS LONG
    IF cwgWarnN = 50 THEN
        FOR k = 1 TO 49: cwgWarn(k) = cwgWarn(k + 1): NEXT
        cwgWarnN = 49
    END IF
    cwgWarnN = cwgWarnN + 1
    cwgWarn(cwgWarnN) = text
END SUB

'-------------------------------------------------------------------------------
' Reading rules
'-------------------------------------------------------------------------------

' Reads rule into job i and sets its next run; 0 (with cwgError) when the
' rule is not right.
FUNCTION cwSetRule% (i AS LONG, rule AS STRING)
    DIM r AS cwRule, now AS DOUBLE, utc AS DOUBLE, later AS DOUBLE
    cwSetRule% = 0
    IF NOT cwParse(rule, r) THEN EXIT FUNCTION
    cwgRule(i) = r
    cwgIn(i) = (r.kind = 4): cwgOnce(i) = (r.kind >= 3)
    cwgPaused(i) = 0
    cwgMore(i).count = 0: cwgMore(i).extra = -1: cwgMore(i).again = 0
    IF r.hasZone THEN cwgZoned = -1
    now = cwNow
    IF cwgOnce(i) THEN
        cwgNext(i) = cwRuleNext(r, now, utc)
        cwgMore(i).planned = cwgNext(i)
        IF r.later > 0 THEN later = cwRandom * r.later
        cwgNext(i) = cwgNext(i) + later: cwgMore(i).utc = utc + later: cwgAhead = cwgNever
        cwMark i
    ELSE
        cwSchedule i, now
    END IF
    cwSetRule% = -1
END FUNCTION

' Reads a rule; 0 (with cwgError) when it is not right.
FUNCTION cwParse% (rule AS STRING, r AS cwRule)
    DIM blank AS cwRule, t AS STRING, w AS STRING, rest AS STRING, more AS STRING, one AS STRING
    DIM p AS LONG, q AS LONG, s AS DOUBLE, hh AS LONG, mm AS LONG, ss AS LONG
    cwParse% = 0: cwgError = ""
    r = blank
    IF LEN(rule) > 4000 THEN cwgError = "a rule has at most 4000 letters": EXIT FUNCTION
    t = cwTidy$(rule)
    r.text = t
    p = INSTR(t, " ")
    IF p = 0 THEN
        IF t = "manual" THEN cwParse% = -1: EXIT FUNCTION
        IF LEFT$(t, 1) <> "@" THEN cwgError = "a rule has two parts or more, such as " + CHR$(34) + "every 5m" + CHR$(34): EXIT FUNCTION
        w = t
    ELSE
        w = LEFT$(t, p - 1): rest = MID$(t, p + 1)
    END IF
    ' from the first of these words on, it is what the rule is limited by
    p = 1
    DO WHILE p <= LEN(rest)
        q = INSTR(p, rest + " ", " ")
        one = MID$(rest, p, q - p)
        IF INSTR(" on between except from until max random zone ", " " + one + " ") THEN
            more = MID$(rest, p): rest = RTRIM$(LEFT$(rest, p - 1)): EXIT DO
        END IF
        p = q + 1
    LOOP
    IF LEFT$(w, 1) = "@" THEN
        IF rest <> "" THEN cwgError = w + " takes no time": EXIT FUNCTION
        rest = w: w = "cron"
    END IF
    SELECT CASE w
        CASE "every", "in"
            SELECT CASE cwSpan(rest, s)
                CASE 1: cwgError = "the time after " + w + " is like 30s, 5m, 2h or 1d": EXIT FUNCTION
                CASE 2: cwgError = "the time after " + w + " ends with s, m, h or d": EXIT FUNCTION
                CASE 3: cwgError = "the time after " + w + " is more than 100 years": EXIT FUNCTION
            END SELECT
            r.span = s
            IF w = "in" THEN r.kind = 4 ELSE r.kind = 1
        CASE "once", "at"
            r.kind = 3
            IF cwClock(rest, hh, mm, ss) THEN
                r.clockOnly = -1: r.onceAt = hh * 3600# + mm * 60# + ss
            ELSE
                s = ClockSeconds#(rest)
                IF s < 0 THEN cwgError = "the time after " + w + " is like 2026-12-31 23:59": EXIT FUNCTION
                r.onceAt = s
            END IF
        CASE "manual"
            cwgError = "manual stands alone": EXIT FUNCTION
        CASE ELSE
            r.kind = 2
            IF NOT cwCalendar(w, rest, r) THEN EXIT FUNCTION
    END SELECT
    IF more <> "" THEN IF NOT cwLimits(more, r) THEN EXIT FUNCTION
    cwParse% = -1
END FUNCTION

' Reads the rules for days and times: daily, workdays, mon-fri, monthly, yearly
' and cron.
FUNCTION cwCalendar% (w AS STRING, rest AS STRING, r AS cwRule)
    DIM days AS STRING, times AS STRING, p AS LONG, q AS LONG, one AS STRING, n AS LONG, like AS STRING
    cwCalendar% = 0
    IF w = "cron" THEN cwCalendar% = cwCron(rest, r): EXIT FUNCTION
    r.domAny = -1: r.dowAny = -1
    r.doms = STRING$(31, "0"): r.dows = STRING$(8, "0"): r.mons = STRING$(12, "1")
    times = rest
    IF w = "monthly" OR w = "yearly" THEN
        IF w = "yearly" THEN like = "yearly is like yearly 12-31 23:59" ELSE like = "monthly is like monthly 1,15 09:00, monthly last 18:00 or monthly first mon 09:00"
        p = _INSTRREV(rest, " ")
        IF p = 0 THEN cwgError = like: EXIT FUNCTION
        days = LEFT$(rest, p - 1): times = MID$(rest, p + 1)
    END IF
    IF NOT cwTimes(times, r.times) THEN cwgError = "the time is like 09:00 (hours and minutes)": EXIT FUNCTION
    SELECT CASE w
        CASE "daily"
        CASE "workdays": r.onWork = -1
        CASE "yearly"
            r.mons = STRING$(12, "0")
            days = days + ",": p = 1
            DO WHILE p <= LEN(days)
                q = INSTR(p, days, ",")
                one = MID$(days, p, q - p)
                IF LEN(one) <> 5 OR NOT cwIsDay(one) THEN cwgError = like: EXIT FUNCTION
                r.yearDays = r.yearDays + one + " "
                MID$(r.mons, VAL(LEFT$(one, 2)), 1) = "1"
                p = q + 1
            LOOP
        CASE "monthly"
            p = INSTR(days, " ")
            IF p THEN ' first mon, last workday
                one = MID$(days, p + 1)
                p = INSTR("first  1st    second 2nd    third  3rd    fourth 4th    fifth  5th    last   ", LEFT$(days, p - 1) + " ")
                IF p = 0 OR (p - 1) MOD 7 <> 0 THEN cwgError = like: EXIT FUNCTION
                n = (p - 1) \ 14 + 1
                IF one = "workday" AND (n = 1 OR n = 6) THEN
                    r.domAny = 0
                    IF n = 1 THEN r.domMore = "F " ELSE r.domMore = "E "
                ELSE
                    p = cwValue(one, 5)
                    IF LEN(one) <> 3 OR p < 0 THEN cwgError = like: EXIT FUNCTION
                    r.dowAny = 0
                    IF n = 6 THEN r.dowMore = LTRIM$(STR$(p)) + "L " ELSE r.dowMore = LTRIM$(STR$(p)) + "#" + LTRIM$(STR$(n)) + " "
                END IF
            ELSE
                r.domAny = 0
                days = days + ",": p = 1
                DO WHILE p <= LEN(days)
                    q = INSTR(p, days, ",")
                    one = MID$(days, p, q - p)
                    IF one = "last" THEN
                        r.domMore = r.domMore + "L0 "
                    ELSE
                        IF NOT cwIsDigits(one) OR LEN(one) > 2 THEN cwgError = like: EXIT FUNCTION
                        n = VAL(one)
                        IF n < 1 OR n > 31 THEN cwgError = like: EXIT FUNCTION
                        MID$(r.doms, n, 1) = "1"
                    END IF
                    p = q + 1
                LOOP
            END IF
        CASE ELSE
            r.dowAny = 0
            r.dows = cwSet$(w, 0, 7, 5)
            IF r.dows = "" THEN cwgError = "the days are like mon-fri, sat,sun or daily": EXIT FUNCTION
    END SELECT
    cwCalendar% = -1
END FUNCTION

' Reads "09:00,18:30" into "09:00:00 18:30:00 ", in order.
FUNCTION cwTimes% (text AS STRING, times AS STRING)
    DIM t AS STRING, p AS LONG, q AS LONG, k AS LONG, hh AS LONG, mm AS LONG, ss AS LONG, one AS STRING
    cwTimes% = 0
    times = "": t = text + ",": p = 1
    DO WHILE p <= LEN(t)
        q = INSTR(p, t, ",")
        IF NOT cwClock(MID$(t, p, q - p), hh, mm, ss) THEN EXIT FUNCTION
        one = cwClockText$(hh * 3600& + mm * 60& + ss) + " "
        k = 1
        DO WHILE k <= LEN(times)
            IF MID$(times, k, 9) >= one THEN EXIT DO
            k = k + 9
        LOOP
        IF MID$(times, k, 9) <> one THEN times = LEFT$(times, k - 1) + one + MID$(times, k)
        p = q + 1
    LOOP
    cwTimes% = -1
END FUNCTION

' Reads a cron line: five fields, six with the seconds first, or a name.
FUNCTION cwCron% (cronLine AS STRING, r AS cwRule)
    DIM t AS STRING, f(0 TO 5) AS STRING, n AS LONG, k AS LONG, p AS LONG, part AS STRING, ok AS LONG
    cwCron% = 0
    t = cronLine
    SELECT CASE t ' (crontab(5))
        CASE "@yearly", "@annually": t = "0 0 1 1 *"
        CASE "@monthly": t = "0 0 1 * *"
        CASE "@weekly": t = "0 0 * * 0"
        CASE "@daily", "@midnight": t = "0 0 * * *"
        CASE "@hourly": t = "0 * * * *"
        CASE ELSE
            IF LEFT$(t, 1) = "@" THEN cwgError = "the names are @hourly, @daily, @weekly, @monthly and @yearly": EXIT FUNCTION
    END SELECT
    t = t + " ": n = 0: p = INSTR(t, " ")
    DO WHILE p > 1
        IF n > 5 THEN n = 7: EXIT DO
        f(n) = LEFT$(t, p - 1): t = MID$(t, p + 1): n = n + 1
        p = INSTR(t, " ")
    LOOP
    IF n <> 5 AND n <> 6 THEN cwgError = "a cron line has five parts: minute hour day month weekday": EXIT FUNCTION
    IF n = 5 THEN
        FOR k = 5 TO 1 STEP -1: f(k) = f(k - 1): NEXT
        f(0) = "0"
    END IF
    r.domAny = (f(3) = "*" OR f(3) = "?"): r.dowAny = (f(5) = "*" OR f(5) = "?"): r.anyHour = (f(2) = "*")
    FOR k = 0 TO 5
        part = f(k)
        IF k = 3 AND r.domAny THEN part = "*"
        IF k = 5 AND r.dowAny THEN part = "*"
        SELECT CASE k
            CASE 0: r.secs = cwSet$(part, 0, 59, 0): ok = (r.secs <> "")
            CASE 1: r.mins = cwSet$(part, 0, 59, 1): ok = (r.mins <> "")
            CASE 2: r.hours = cwSet$(part, 0, 23, 2): ok = (r.hours <> "")
            CASE 3: ok = cwMoreDays(part, 3, r.domMore, r.doms)
            CASE 4: r.mons = cwSet$(part, 1, 12, 4): ok = (r.mons <> "")
            CASE 5: ok = cwMoreDays(part, 5, r.dowMore, r.dows)
        END SELECT
        IF NOT ok THEN cwgError = "part" + STR$(k + n - 5) + " of the cron line (" + f(k) + ") is not right": EXIT FUNCTION
    NEXT
    cwCron% = -1
END FUNCTION

' Reads a day (kind 3) or weekday (kind 5) field of a cron line: L, L-3, LW, 15W,
' friL and fri#2 go to more, the rest to the set.
FUNCTION cwMoreDays% (spec AS STRING, kind AS LONG, more AS STRING, set AS STRING)
    DIM t AS STRING, p AS LONG, q AS LONG, one AS STRING, plain AS STRING, v AS LONG, n AS STRING
    cwMoreDays% = 0
    t = spec + ",": p = 1
    DO WHILE p <= LEN(t)
        q = INSTR(p, t, ",")
        one = MID$(t, p, q - p): p = q + 1
        IF one = "" THEN EXIT FUNCTION
        v = INSTR(one, "#")
        IF kind = 3 AND one = "l" THEN
            more = more + "L0 "
        ELSEIF kind = 3 AND one = "lw" THEN
            more = more + "LW "
        ELSEIF kind = 3 AND LEFT$(one, 2) = "l-" THEN
            n = MID$(one, 3)
            IF NOT cwIsDigits(n) OR LEN(n) > 2 THEN EXIT FUNCTION
            IF VAL(n) > 30 THEN EXIT FUNCTION
            more = more + "L" + LTRIM$(STR$(VAL(n))) + " "
        ELSEIF kind = 3 AND RIGHT$(one, 1) = "w" THEN
            n = LEFT$(one, LEN(one) - 1)
            IF NOT cwIsDigits(n) OR LEN(n) > 2 THEN EXIT FUNCTION
            IF VAL(n) < 1 OR VAL(n) > 31 THEN EXIT FUNCTION
            more = more + "W" + LTRIM$(STR$(VAL(n))) + " "
        ELSEIF kind = 5 AND (v > 0 OR (RIGHT$(one, 1) = "l" AND LEN(one) > 1)) THEN
            IF v THEN n = MID$(one, v + 1): v = cwValue(LEFT$(one, v - 1), 5) ELSE n = "L": v = cwValue(LEFT$(one, LEN(one) - 1), 5)
            IF v < 0 OR v > 7 THEN EXIT FUNCTION
            IF n <> "L" AND (LEN(n) <> 1 OR INSTR("12345", n) = 0) THEN EXIT FUNCTION
            IF n <> "L" THEN n = "#" + n
            more = more + LTRIM$(STR$(v MOD 7)) + n + " "
        ELSE
            plain = plain + "," + one
        END IF
    LOOP
    IF kind = 3 THEN set = STRING$(31, "0") ELSE set = STRING$(8, "0")
    IF plain <> "" THEN
        IF kind = 3 THEN set = cwSet$(MID$(plain, 2), 1, 31, 3) ELSE set = cwSet$(MID$(plain, 2), 0, 7, 5)
        IF set = "" THEN EXIT FUNCTION
    END IF
    cwMoreDays% = -1
END FUNCTION

' Reads what a rule is limited by: "on mon-fri between 09:00 and 17:00 ...".
FUNCTION cwLimits% (text AS STRING, r AS cwRule)
    DIM t AS STRING, p AS LONG, q AS LONG, w AS STRING, args AS STRING, one AS STRING, had AS STRING
    DIM s AS DOUBLE, a AS LONG, b AS LONG, keys AS STRING
    keys = " on between except from until max random zone "
    cwLimits% = 0
    t = text + " ": p = 1
    DO WHILE p <= LEN(t)
        q = INSTR(p, t, " "): w = MID$(t, p, q - p): p = q + 1
        args = ""
        DO WHILE p <= LEN(t)
            q = INSTR(p, t, " "): one = MID$(t, p, q - p)
            IF INSTR(keys, " " + one + " ") THEN EXIT DO
            args = args + " " + one: p = q + 1
        LOOP
        args = MID$(args, 2)
        IF r.kind >= 3 AND w <> "random" AND w <> "zone" THEN cwgError = w + " is for rules that repeat": EXIT FUNCTION
        IF r.kind = 4 AND w = "zone" THEN cwgError = "zone is for rules with a time of day": EXIT FUNCTION
        IF INSTR(had, " " + w + " ") THEN cwgError = w + " is there twice": EXIT FUNCTION
        had = had + " " + w + " "
        SELECT CASE w
            CASE "on"
                IF args = "workdays" THEN
                    r.onWork = -1
                ELSE
                    r.onDays = cwSet$(args, 0, 7, 5)
                    IF r.onDays = "" THEN cwgError = "the days after on are like mon-fri, sat,sun or workdays": EXIT FUNCTION
                END IF
            CASE "between"
                q = INSTR(args, " and ")
                IF q THEN args = LEFT$(args, q - 1) + "-" + MID$(args, q + 5)
                IF NOT cwTimeRange(args, a, b) THEN cwgError = "between is like between 09:00 and 17:00": EXIT FUNCTION
                r.hasBetween = -1: r.openAt = a: r.closeAt = b
            CASE "except"
                args = args + ",": q = 1
                DO WHILE q <= LEN(args)
                    one = MID$(args, q, INSTR(q, args, ",") - q): q = q + LEN(one) + 1
                    IF one = "holidays" THEN
                        r.noHolidays = -1
                    ELSEIF INSTR(one, ":") THEN
                        IF NOT cwTimeRange(one, a, b) THEN cwgError = "the times after except are like 12:00-13:00": EXIT FUNCTION
                        r.noTimes = r.noTimes + cwClockText$(a) + " " + cwClockText$(b) + " "
                    ELSEIF cwIsDay(one) THEN
                        r.noDates = r.noDates + one + " "
                    ELSE
                        IF cwSet$(one, 0, 7, 5) = "" THEN cwgError = "except is like except 12:00-13:00, sun, 2026-12-25, 12-31 or holidays": EXIT FUNCTION
                        r.noDays = r.noDays + "," + one
                    END IF
                LOOP
                IF r.noDays <> "" THEN r.noDays = cwSet$(MID$(r.noDays, 2), 0, 7, 5)
            CASE "from", "until"
                s = ClockSeconds#(args)
                IF s < 0 THEN cwgError = "the date after " + w + " is like 2026-12-31 or 2026-12-31 18:00": EXIT FUNCTION
                IF w = "from" THEN
                    r.hasFrom = -1: r.fromAt = s
                ELSE
                    IF LEN(args) = 10 THEN s = s + 86399 ' the whole day
                    r.hasUntil = -1: r.untilAt = s
                END IF
            CASE "max"
                IF NOT cwIsDigits(args) OR LEN(args) > 9 OR VAL(args) < 1 THEN cwgError = "max is like max 10": EXIT FUNCTION
                r.maxRuns = VAL(args)
            CASE "random"
                IF cwSpan(args, s) THEN cwgError = "random is like random 5m": EXIT FUNCTION
                r.later = s
            CASE "zone"
                IF NOT cwReadZone(args, a) THEN cwgError = "the zone is like +07:00 or utc": EXIT FUNCTION
                r.hasZone = -1: r.zone = a
        END SELECT
    LOOP
    cwLimits% = -1
END FUNCTION

' Reads "09:00-17:00" as two seconds of the day that are not the same.
FUNCTION cwTimeRange% (text AS STRING, a AS LONG, b AS LONG)
    DIM p AS LONG, hh AS LONG, mm AS LONG, ss AS LONG
    cwTimeRange% = 0
    p = INSTR(text, "-")
    IF p = 0 THEN EXIT FUNCTION
    IF NOT cwClock(LEFT$(text, p - 1), hh, mm, ss) THEN EXIT FUNCTION
    a = hh * 3600& + mm * 60& + ss
    IF NOT cwClock(MID$(text, p + 1), hh, mm, ss) THEN EXIT FUNCTION
    b = hh * 3600& + mm * 60& + ss
    cwTimeRange% = (a <> b)
END FUNCTION

' Reads "1h30m" or "90 s" as seconds: 0 when it is right, 1 no number, 2 no unit,
' 3 more than 100 years.
FUNCTION cwSpan& (text AS STRING, seconds AS DOUBLE)
    DIM p AS LONG, q AS LONG, n AS DOUBLE, t AS STRING, c AS STRING
    seconds = 0
    cwSpan& = 1
    IF text = "" THEN EXIT FUNCTION
    p = 1
    DO WHILE p <= LEN(text)
        q = p
        DO WHILE q <= LEN(text)
            IF INSTR("0123456789.", MID$(text, q, 1)) = 0 THEN EXIT DO
            q = q + 1
        LOOP
        t = MID$(text, p, q - p)
        IF NOT cwIsNumber(t) THEN EXIT FUNCTION
        n = VAL(t)
        IF MID$(text, q, 1) = " " THEN q = q + 1
        c = MID$(text, q, 1)
        SELECT CASE c
            CASE "s"
            CASE "m": n = n * 60
            CASE "h": n = n * 3600
            CASE "d": n = n * 86400#
            CASE ELSE: cwSpan& = 2: EXIT FUNCTION
        END SELECT
        IF n > 3155760000# THEN cwSpan& = 3: EXIT FUNCTION
        seconds = seconds + n
        p = q + 1
        IF MID$(text, p, 1) = " " THEN p = p + 1
    LOOP
    IF seconds <= 0 THEN EXIT FUNCTION
    IF seconds > 3155760000# THEN cwSpan& = 3 ELSE cwSpan& = 0
END FUNCTION

' Reads "utc", "+07:00", "-3:30" or "+7" as seconds ahead of UTC.
FUNCTION cwReadZone% (text AS STRING, seconds AS LONG)
    DIM t AS STRING, hh AS LONG, mm AS LONG, ss AS LONG
    cwReadZone% = 0: seconds = 0
    t = LCASE$(LTRIM$(RTRIM$(text)))
    IF t = "utc" THEN cwReadZone% = -1: EXIT FUNCTION
    IF INSTR("+-", LEFT$(t, 1)) = 0 OR LEN(t) < 2 THEN EXIT FUNCTION
    ss = 1: IF LEFT$(t, 1) = "-" THEN ss = -1
    t = MID$(t, 2)
    IF LEN(t) <= 2 THEN t = t + ":00"
    IF LEN(t) > 5 OR NOT cwClock(t, hh, mm, 0) THEN EXIT FUNCTION
    seconds = hh * 3600& + mm * 60&
    IF seconds > 50400 THEN EXIT FUNCTION ' +14:00 is the farthest there is
    seconds = seconds * ss
    cwReadZone% = -1
END FUNCTION

' Small letters, one space between words and none beside a comma.
FUNCTION cwTidy$ (text AS STRING)
    DIM i AS LONG, c AS STRING, t AS STRING
    FOR i = 1 TO LEN(text)
        c = MID$(text, i, 1)
        IF c = " " THEN
            IF t <> "" AND RIGHT$(t, 1) <> " " AND RIGHT$(t, 1) <> "," THEN t = t + c
        ELSEIF c = "," THEN
            t = RTRIM$(t) + c
        ELSE
            t = t + c
        END IF
    NEXT
    cwTidy$ = LCASE$(RTRIM$(t))
END FUNCTION

'-------------------------------------------------------------------------------
' The next run of a rule
'-------------------------------------------------------------------------------

' The next run of job i after the time now, with its random delay.
SUB cwSchedule (i AS LONG, now AS DOUBLE)
    DIM t AS DOUBLE, utc AS DOUBLE, later AS DOUBLE
    IF cwgRule(i).kind = 3 THEN EXIT SUB
    t = -1
    IF cwgRule(i).kind > 0 AND (cwgRule(i).maxRuns = 0 OR cwgMore(i).count < cwgRule(i).maxRuns) THEN t = cwRuleNext(cwgRule(i), now, utc)
    cwgMore(i).planned = t
    IF t >= 0 AND cwgRule(i).later > 0 THEN later = cwRandom * cwgRule(i).later: t = t + later
    cwgMore(i).utc = utc + later: cwgNext(i) = t
    IF cwgRule(i).hasZone THEN cwgAhead = cwgNever
    cwMark i
END SUB

' The first time after now that the rule has, in local time; -1 when none. utc is
' the same moment in UTC when the rule has a zone.
FUNCTION cwRuleNext# (r AS cwRule, now AS DOUBLE, utc AS DOUBLE)
    DIM t AS DOUBLE
    IF NOT r.hasZone THEN cwRuleNext# = cwNextIn(r, now): EXIT FUNCTION
    t = cwNextIn(r, cwUtc(now) + r.zone)
    IF t < 0 THEN cwRuleNext# = -1: EXIT FUNCTION
    utc = t - r.zone
    cwRuleNext# = utc + cwOffset(utc)
END FUNCTION

' The same on the clock of the rule.
FUNCTION cwNextIn# (r AS cwRule, now AS DOUBLE)
    DIM t AS DOUBLE, a AS DOUBLE, turn AS LONG
    cwNextIn# = -1
    SELECT CASE r.kind
        CASE 0: EXIT FUNCTION
        CASE 3
            t = r.onceAt
            IF r.clockOnly THEN
                t = INT(now / 86400#) * 86400# + t
                IF t <= now THEN t = t + 86400#
            END IF
            cwNextIn# = t: EXIT FUNCTION
        CASE 4: cwNextIn# = now + r.span: EXIT FUNCTION
        CASE 1
            IF NOT r.hasFrom THEN
                t = now + r.span
            ELSEIF now < r.fromAt THEN
                t = r.fromAt
            ELSE
                t = r.fromAt + (INT((now - r.fromAt) / r.span) + 1) * r.span
                IF t <= now + 0.0005 THEN t = t + r.span
            END IF
        CASE 2
            t = now
            IF r.hasFrom THEN IF t < r.fromAt THEN t = r.fromAt - 0.5
            t = cwDayNext(r, t)
    END SELECT
    FOR turn = 1 TO 20000
        IF t < 0 THEN EXIT FUNCTION
        IF r.hasUntil THEN IF INT(t) > r.untilAt THEN EXIT FUNCTION
        IF r.kind = 2 THEN cwNextIn# = t: EXIT FUNCTION
        a = cwAllowed(r, t)
        IF a < 0 THEN EXIT FUNCTION
        IF a = t THEN cwNextIn# = t: EXIT FUNCTION
        t = a ' not allowed: from there on, or the first time after it that counts from a date
        IF r.hasFrom THEN
            t = r.fromAt + INT((a - r.fromAt) / r.span) * r.span
            IF t < a THEN t = t + r.span
        END IF
    NEXT
END FUNCTION

' t, or the first time after it that on, between and except allow; -1 when
' there is none in 30 years.
FUNCTION cwAllowed# (r AS cwRule, start AS DOUBLE)
    DIM d AS LONG, s AS LONG, free AS LONG, last AS LONG
    d = INT(start / 86400#)
    s = INT(start - d * 86400#)
    last = d + 10980
    cwAllowed# = -1
    IF cwClockFree(r, 0) < 0 THEN EXIT FUNCTION ' no time of the day at all
    DO WHILE d <= last
        IF cwDayAllowed(r, d) THEN
            free = cwClockFree(r, s)
            IF free >= 0 THEN
                IF d * 86400# + free > start THEN cwAllowed# = d * 86400# + free ELSE cwAllowed# = start
                EXIT FUNCTION
            END IF
        END IF
        d = d + 1: s = 0
    LOOP
END FUNCTION

' The first second of a day from s on that between and except allow; -1 when
' there is none.
FUNCTION cwClockFree& (r AS cwRule, start AS LONG)
    DIM s AS LONG, was AS LONG, p AS LONG, a AS LONG, b AS LONG
    s = start
    cwClockFree& = -1
    DO
        was = s
        IF r.hasBetween THEN
            a = r.openAt: b = r.closeAt
            IF a < b AND s > b THEN EXIT FUNCTION
            IF s < a AND (a < b OR s > b) THEN s = a
        END IF
        FOR p = 1 TO LEN(r.noTimes) STEP 18
            a = cwClockValue(MID$(r.noTimes, p, 8)): b = cwClockValue(MID$(r.noTimes, p + 9, 8))
            IF a > b AND s >= a THEN EXIT FUNCTION
            IF s < b AND (s >= a OR a > b) THEN s = b
        NEXT
    LOOP UNTIL s = was
    cwClockFree& = s
END FUNCTION

' -1 when the rule may run on day d (days since 2000-01-01).
FUNCTION cwDayAllowed% (r AS cwRule, d AS LONG)
    DIM wd AS LONG, y AS LONG, m AS LONG, dd AS LONG, t AS STRING
    cwDayAllowed% = 0
    wd = cwWeekday(d)
    IF r.onDays <> "" THEN IF MID$(r.onDays, wd + 1, 1) = "0" THEN EXIT FUNCTION
    IF r.noDays <> "" THEN IF MID$(r.noDays, wd + 1, 1) = "1" THEN EXIT FUNCTION
    IF r.onWork THEN IF NOT cwWorkday(d) THEN EXIT FUNCTION
    IF r.noHolidays THEN IF cwHoliday(d) THEN EXIT FUNCTION
    IF r.noDates <> "" THEN
        cwCivil d, y, m, dd
        t = cw2$(m) + "-" + cw2$(dd)
        IF INSTR(" " + r.noDates, " " + t + " ") > 0 OR INSTR(r.noDates, cw4$(y) + "-" + t + " ") > 0 THEN EXIT FUNCTION
    END IF
    cwDayAllowed% = -1
END FUNCTION

' The first whole second after now on the days and at the times of the rule; -1
' when none in the next 30 years.
FUNCTION cwDayNext# (r AS cwRule, now AS DOUBLE)
    DIM t AS DOUBLE, d AS LONG, s AS LONG, last AS LONG, y AS LONG, mo AS LONG, dd AS LONG
    cwDayNext# = -1
    t = INT(now) + 1
    d = INT(t / 86400#)
    s = t - d * 86400#
    last = d + 10980
    IF cwTimeNext(r, 0) < 0 THEN EXIT FUNCTION ' no time of the day at all
    DO WHILE d <= last
        cwCivil d, y, mo, dd
        IF MID$(r.mons, mo, 1) = "0" THEN
            d = d + cwMonthDays(y, mo) - dd ' on to the next month
        ELSEIF cwDayOk(r, d, y, mo, dd) THEN
            IF cwDayAllowed(r, d) THEN
                s = cwTimeNext(r, s)
                IF s >= 0 THEN cwDayNext# = d * 86400# + s: EXIT FUNCTION
            END IF
        END IF
        d = d + 1: s = 0
    LOOP
END FUNCTION

' -1 when the rule has day d, which is y-mo-dd.
FUNCTION cwDayOk% (r AS cwRule, d AS LONG, y AS LONG, mo AS LONG, dd AS LONG)
    DIM wd AS LONG, domOk AS LONG, dowOk AS LONG, p AS LONG, q AS LONG, one AS STRING, n AS LONG, days AS LONG
    IF r.yearDays <> "" THEN cwDayOk% = (INSTR(r.yearDays, cw2$(mo) + "-" + cw2$(dd) + " ") > 0): EXIT FUNCTION
    IF r.domAny AND r.dowAny THEN cwDayOk% = -1: EXIT FUNCTION
    wd = cwWeekday(d)
    IF NOT r.domAny THEN
        domOk = (MID$(r.doms, dd, 1) = "1")
        p = 1
        DO WHILE p <= LEN(r.domMore) AND NOT domOk
            q = INSTR(p, r.domMore, " "): one = MID$(r.domMore, p, q - p): p = q + 1
            days = cwMonthDays(y, mo)
            SELECT CASE one
                CASE "F", "E" ' the first or last working day of the month
                    n = d: q = -1: IF one = "E" THEN q = 1
                    IF cwWorkday(d) THEN
                        domOk = -1
                        DO
                            n = n + q
                            IF n < d - dd + 1 OR n > d - dd + days THEN EXIT DO
                            IF cwWorkday(n) THEN domOk = 0: EXIT DO
                        LOOP
                    END IF
                CASE "LW": domOk = (dd = cwNearest(d - dd + days, days, days))
                CASE ELSE
                    n = VAL(MID$(one, 2))
                    IF LEFT$(one, 1) = "L" THEN
                        domOk = (dd = days - n)
                    ELSEIF n <= days THEN
                        domOk = (dd = cwNearest(d - dd + n, n, days))
                    END IF
            END SELECT
        LOOP
    END IF
    IF NOT r.dowAny THEN
        dowOk = (MID$(r.dows, wd + 1, 1) = "1")
        p = 1
        DO WHILE p <= LEN(r.dowMore) AND NOT dowOk
            q = INSTR(p, r.dowMore, " "): one = MID$(r.dowMore, p, q - p): p = q + 1
            IF VAL(LEFT$(one, 1)) = wd THEN
                IF RIGHT$(one, 1) = "L" THEN dowOk = (dd + 7 > cwMonthDays(y, mo)) ELSE dowOk = ((dd - 1) \ 7 + 1 = VAL(MID$(one, 3)))
            END IF
        LOOP
    END IF
    cwDayOk% = domOk OR dowOk ' both given: either one (as cron does)
END FUNCTION

' The day from Monday to Friday nearest to day n of a month (day d since
' 2000-01-01), in the same month.
FUNCTION cwNearest& (d AS LONG, n AS LONG, days AS LONG)
    cwNearest& = n
    SELECT CASE cwWeekday(d)
        CASE 6: IF n > 1 THEN cwNearest& = n - 1 ELSE cwNearest& = n + 2
        CASE 0: IF n < days THEN cwNearest& = n + 1 ELSE cwNearest& = n - 2
    END SELECT
END FUNCTION

' The first second of the day from s on that the rule has and that between and
' except allow; -1 when none.
FUNCTION cwTimeNext& (r AS cwRule, start AS LONG)
    DIM s AS LONG, v AS LONG
    s = start
    DO
        v = cwTimeOf(r, s)
        IF v < 0 THEN cwTimeNext& = -1: EXIT FUNCTION
        s = cwClockFree(r, v)
        IF s = v OR s < 0 THEN cwTimeNext& = s: EXIT FUNCTION
    LOOP
END FUNCTION

' The same without between and except.
FUNCTION cwTimeOf& (r AS cwRule, s AS LONG)
    DIM p AS LONG, h AS LONG, m AS LONG, k AS LONG, v AS LONG
    IF r.times <> "" THEN
        FOR p = 1 TO LEN(r.times) STEP 9
            v = cwClockValue(MID$(r.times, p, 8))
            IF v >= s THEN cwTimeOf& = v: EXIT FUNCTION
        NEXT
    ELSE
        ' the first second, minute and hour from s on; when one goes on, those
        ' below it start again
        h = s \ 3600 + 1: m = (s \ 60) MOD 60 + 1
        k = INSTR(s MOD 60 + 1, r.secs, "1")
        v = INSTR(m - (k = 0), r.mins, "1")
        IF v <> m THEN k = INSTR(r.secs, "1")
        m = v
        v = INSTR(h - (m = 0), r.hours, "1")
        IF v <> h THEN m = INSTR(r.mins, "1"): k = INSTR(r.secs, "1")
        IF v THEN cwTimeOf& = (v - 1) * 3600 + (m - 1) * 60 + k - 1: EXIT FUNCTION
    END IF
    cwTimeOf& = -1
END FUNCTION

' The values a cron field takes, as a string of 0 and 1 from lo (or 0) to hi;
' "" when the field is not right. Fields: * 5 1-5 1,3,5 */15 0-30/10 and the
' names of months (jan) and weekdays (mon). Weekdays go round: fri-mon.
FUNCTION cwSet$ (spec AS STRING, lo AS LONG, hi AS LONG, kind AS LONG)
    DIM r AS STRING, part AS STRING, p AS LONG, q AS LONG, stp AS LONG, a AS LONG, b AS LONG, v AS LONG, dash AS LONG, sl AS LONG
    r = STRING$(hi + 1, "0")
    IF lo = 1 THEN r = STRING$(hi, "0")
    p = 1
    cwSet$ = ""
    IF spec = "" THEN EXIT FUNCTION
    DO WHILE p <= LEN(spec)
        q = INSTR(p, spec, ","): IF q = 0 THEN q = LEN(spec) + 1
        part = MID$(spec, p, q - p)
        IF part = "" THEN EXIT FUNCTION
        stp = 1
        sl = INSTR(part, "/")
        IF sl THEN
            IF NOT cwIsDigits(MID$(part, sl + 1)) OR LEN(part) - sl > 4 THEN EXIT FUNCTION
            stp = VAL(MID$(part, sl + 1)): part = LEFT$(part, sl - 1)
            IF stp < 1 THEN EXIT FUNCTION
        END IF
        IF part = "*" THEN
            a = lo: b = hi
            IF kind = 5 THEN b = 6
        ELSE
            dash = INSTR(part, "-")
            IF dash THEN
                a = cwValue(LEFT$(part, dash - 1), kind): b = cwValue(MID$(part, dash + 1), kind)
            ELSE
                a = cwValue(part, kind): b = a
                IF sl THEN b = hi
            END IF
            IF a < lo OR b < lo OR a > hi OR b > hi THEN EXIT FUNCTION
            IF a > b THEN IF kind = 5 THEN b = b + 7 ELSE EXIT FUNCTION
        END IF
        FOR v = a TO b STEP stp
            IF kind = 5 THEN MID$(r, v MOD 7 + 1, 1) = "1" ELSE MID$(r, v - lo + 1, 1) = "1"
        NEXT
        p = q + 1
    LOOP
    cwSet$ = r
END FUNCTION

' A number or a name (jan, mon) of a cron field; -1 when it is neither.
FUNCTION cwValue& (text AS STRING, kind AS LONG)
    DIM p AS LONG
    cwValue& = -1
    IF cwIsDigits(text) AND LEN(text) <= 4 THEN cwValue& = VAL(text): EXIT FUNCTION
    IF LEN(text) <> 3 THEN EXIT FUNCTION
    IF kind = 4 THEN
        p = INSTR("janfebmaraprmayjunjulaugsepoctnovdec", text)
        IF p > 0 AND (p - 1) MOD 3 = 0 THEN cwValue& = (p - 1) \ 3 + 1
    ELSEIF kind = 5 THEN
        p = INSTR("sunmontuewedthufrisat", text)
        IF p > 0 AND (p - 1) MOD 3 = 0 THEN cwValue& = (p - 1) \ 3
    END IF
END FUNCTION

' Digits with at most one point.
FUNCTION cwIsNumber% (text AS STRING)
    DIM p AS LONG
    p = INSTR(text, ".")
    IF p THEN cwIsNumber% = cwIsDigits(LEFT$(text, p - 1) + MID$(text, p + 1)) ELSE cwIsNumber% = cwIsDigits(text)
END FUNCTION

FUNCTION cwIsDigits% (text AS STRING)
    DIM i AS LONG
    cwIsDigits% = 0
    IF text = "" THEN EXIT FUNCTION
    FOR i = 1 TO LEN(text)
        IF INSTR("0123456789", MID$(text, i, 1)) = 0 THEN EXIT FUNCTION
    NEXT
    cwIsDigits% = -1
END FUNCTION

' Reads HH:MM or HH:MM:SS.
FUNCTION cwClock% (text AS STRING, hh AS LONG, mm AS LONG, ss AS LONG)
    DIM t AS STRING
    cwClock% = 0
    t = LTRIM$(RTRIM$(text))
    IF LEN(t) = 4 THEN t = "0" + t
    IF LEN(t) = 5 THEN t = t + ":00"
    IF LEN(t) <> 8 THEN EXIT FUNCTION
    IF MID$(t, 3, 1) <> ":" OR MID$(t, 6, 1) <> ":" THEN EXIT FUNCTION
    IF NOT cwIsDigits(LEFT$(t, 2) + MID$(t, 4, 2) + RIGHT$(t, 2)) THEN EXIT FUNCTION
    hh = VAL(LEFT$(t, 2)): mm = VAL(MID$(t, 4, 2)): ss = VAL(RIGHT$(t, 2))
    IF hh > 23 OR mm > 59 OR ss > 59 THEN EXIT FUNCTION
    cwClock% = -1
END FUNCTION

' Days from 2000-01-01 to y-m-d (Howard Hinnant's days_from_civil).
FUNCTION cwDays& (y AS LONG, m AS LONG, d AS LONG)
    DIM yy AS LONG, era AS LONG, yoe AS LONG, doy AS LONG, doe AS LONG, mp AS LONG
    yy = y: IF m <= 2 THEN yy = yy - 1
    era = yy \ 400: IF yy < 0 AND yy MOD 400 <> 0 THEN era = era - 1
    yoe = yy - era * 400
    IF m > 2 THEN mp = m - 3 ELSE mp = m + 9
    doy = (153 * mp + 2) \ 5 + d - 1
    doe = yoe * 365 + yoe \ 4 - yoe \ 100 + doy
    cwDays& = era * 146097 + doe - 730425 ' 730425 = days from 0000-03-01 to 2000-01-01
END FUNCTION

' The date of day n from 2000-01-01.
SUB cwCivil (n AS LONG, y AS LONG, m AS LONG, d AS LONG)
    DIM z AS LONG, era AS LONG, doe AS LONG, yoe AS LONG, doy AS LONG, mp AS LONG
    z = n + 730425
    era = z \ 146097: IF z < 0 AND z MOD 146097 <> 0 THEN era = era - 1
    doe = z - era * 146097
    yoe = (doe - doe \ 1460 + doe \ 36524 - doe \ 146096) \ 365
    y = yoe + era * 400
    doy = doe - (365 * yoe + yoe \ 4 - yoe \ 100)
    mp = (5 * doy + 2) \ 153
    d = doy - (153 * mp + 2) \ 5 + 1
    IF mp < 10 THEN m = mp + 3 ELSE m = mp - 9
    IF m <= 2 THEN y = y + 1
END SUB

FUNCTION cwMonthDays& (y AS LONG, m AS LONG)
    SELECT CASE m
        CASE 4, 6, 9, 11: cwMonthDays& = 30
        CASE 2
            IF (y MOD 4 = 0 AND y MOD 100 <> 0) OR y MOD 400 = 0 THEN cwMonthDays& = 29 ELSE cwMonthDays& = 28
        CASE ELSE: cwMonthDays& = 31
    END SELECT
END FUNCTION

FUNCTION cw2$ (n AS LONG)
    cw2$ = RIGHT$("0" + LTRIM$(STR$(n)), 2)
END FUNCTION

' A year in four digits (five after 9999).
FUNCTION cw4$ (y AS LONG)
    cw4$ = RIGHT$("000" + LTRIM$(STR$(y)), 4 - (y > 9999))
END FUNCTION

' Seconds of a day as 09:00:00, and back.
FUNCTION cwClockText$ (s AS LONG)
    cwClockText$ = cw2$(s \ 3600) + ":" + cw2$((s \ 60) MOD 60) + ":" + cw2$(s MOD 60)
END FUNCTION

FUNCTION cwClockValue& (text AS STRING)
    cwClockValue& = VAL(LEFT$(text, 2)) * 3600& + VAL(MID$(text, 4, 2)) * 60& + VAL(MID$(text, 7, 2))
END FUNCTION

' The weekday of day d since 2000-01-01, 0 is Sunday.
FUNCTION cwWeekday& (d AS LONG)
    cwWeekday& = ((d + 6) MOD 7 + 7) MOD 7 ' 2000-01-01 was a Saturday
END FUNCTION

' The ISO week of day d: the week belongs to the year its Thursday is in.
SUB cwIsoWeek (d AS LONG, y AS LONG, week AS LONG)
    DIM thu AS LONG, m AS LONG, dd AS LONG
    thu = d - (cwWeekday(d) + 6) MOD 7 + 3
    cwCivil thu, y, m, dd
    week = (thu - cwDays(y, 1, 1)) \ 7 + 1
END SUB

' -1 for "2026-12-25" and "12-25" when there is such a day.
FUNCTION cwIsDay% (text AS STRING)
    DIM y AS LONG, m AS LONG, d AS LONG
    IF LEN(text) = 5 THEN cwIsDay% = cwReadDate("2000-" + text, y, m, d) ELSE cwIsDay% = cwReadDate(text, y, m, d) ' (a leap year)
END FUNCTION

' Reads YYYY-MM-DD.
FUNCTION cwReadDate% (t AS STRING, y AS LONG, m AS LONG, d AS LONG)
    cwReadDate% = 0
    IF LEN(t) <> 10 OR MID$(t, 5, 1) <> "-" OR MID$(t, 8, 1) <> "-" THEN EXIT FUNCTION
    IF NOT cwIsDigits(LEFT$(t, 4) + MID$(t, 6, 2) + MID$(t, 9, 2)) THEN EXIT FUNCTION
    y = VAL(LEFT$(t, 4)): m = VAL(MID$(t, 6, 2)): d = VAL(MID$(t, 9, 2))
    IF y < 1 OR m < 1 OR m > 12 THEN EXIT FUNCTION
    cwReadDate% = (d >= 1 AND d <= cwMonthDays(y, m))
END FUNCTION

' Adds a holiday, or gives it a new name; 0 (with cwgError) when it cannot.
FUNCTION cwAddHoliday% (day AS STRING, title AS STRING)
    DIM k AS LONG
    cwAddHoliday% = 0
    IF NOT cwIsDay(day) THEN cwgError = "the date is like 2026-04-13, or 12-31 for every year": EXIT FUNCTION
    FOR k = 1 TO cwgHolidayN
        IF cwgHolidayDay(k) = day THEN cwgHolidayTitle(k) = title: cwAddHoliday% = -1: EXIT FUNCTION
    NEXT
    IF cwgHolidayN >= cwgMaxHolidays THEN cwgError = "more than" + STR$(cwgMaxHolidays) + " holidays": EXIT FUNCTION
    cwgHolidayN = cwgHolidayN + 1
    cwgHolidayDay(cwgHolidayN) = day: cwgHolidayTitle(cwgHolidayN) = title
    IF cwgHolidays = "" THEN cwgHolidays = "|"
    cwgHolidays = cwgHolidays + day + "|"
    cwAddHoliday% = -1
END FUNCTION

' -1 when day d is a holiday; a working day is one from Monday to Friday that is not.
FUNCTION cwHoliday% (d AS LONG)
    DIM y AS LONG, m AS LONG, dd AS LONG, t AS STRING
    cwHoliday% = 0
    IF cwgHolidays = "" THEN EXIT FUNCTION
    cwCivil d, y, m, dd
    t = cw2$(m) + "-" + cw2$(dd) + "|"
    cwHoliday% = (INSTR(cwgHolidays, "|" + t) > 0 OR INSTR(cwgHolidays, "|" + cw4$(y) + "-" + t) > 0)
END FUNCTION

FUNCTION cwWorkday% (d AS LONG)
    DIM wd AS LONG
    wd = cwWeekday(d)
    cwWorkday% = 0
    IF wd = 0 OR wd = 6 THEN EXIT FUNCTION
    cwWorkday% = NOT cwHoliday(d)
END FUNCTION

' The holidays changed: jobs that go by them are looked up again (one that is
' due already stays due).
SUB cwAgain
    DIM i AS LONG, k AS LONG, now AS DOUBLE
    now = cwNow
    FOR k = 1 TO cwgN
        i = cwgAt(k)
        IF cwgRule(i).noHolidays OR cwgRule(i).onWork OR INSTR(cwgRule(i).domMore, "F") > 0 OR INSTR(cwgRule(i).domMore, "E") > 0 THEN
            IF cwgNext(i) < 0 OR cwgNext(i) > now THEN cwSchedule i, now
        END IF
    NEXT
END SUB

' Seconds the local time is ahead of UTC at a moment in UTC.
FUNCTION cwOffset# (utc AS DOUBLE)
    DIM s AS LONG, bad AS LONG
    IF cwgZoneSet THEN cwOffset# = cwgZone: EXIT FUNCTION
    TRY
        s = cwSysOffset((utc + 946684800#) * 1000) ' milliseconds since 1970
    CATCH e
        bad = e
    END TRY
    IF bad THEN PRINT "clockwork: the time zone of this computer is not known; set it with ClockZone": SYSTEM 1
    cwOffset# = s
END FUNCTION

' The same now. It asks the clock of the computer in UTC, so it is right in the
' hour that comes twice too.
FUNCTION cwOffsetNow#
    DIM t AS DOUBLE, bad AS LONG
    IF cwgZoneSet THEN cwOffsetNow# = cwgZone: EXIT FUNCTION
    IF cwgFake THEN cwOffsetNow# = cwgFakeNow - cwUtc(cwgFakeNow): EXIT FUNCTION
    TRY
        t = cwSysNow / 1000 - 946684800#
    CATCH e
        bad = e
    END TRY
    IF bad THEN PRINT "clockwork: the time zone of this computer is not known; set it with ClockZone": SYSTEM 1
    cwOffsetNow# = cwOffset(t)
END FUNCTION

' A local time in UTC.
FUNCTION cwUtc# (t AS DOUBLE)
    DIM u AS DOUBLE
    IF NOT cwgFake AND ABS(t - cwgSeen) < 1 THEN cwUtc# = t - cwOffsetNow: EXIT FUNCTION
    u = t - cwOffset(t)
    cwUtc# = t - cwOffset(u)
END FUNCTION

' Seconds that only go on: summer time and a clock that is set do not change
' them. For stopwatches and how long a run took.
FUNCTION cwSteady#
    DIM t AS DOUBLE, c AS DOUBLE, d AS DOUBLE, whole AS DOUBLE
    IF cwgFake THEN cwSteady# = cwgFakeNow + cwgSteadyAdd: EXIT FUNCTION
    t = TIMER(.001): c = ClockNow
    IF cwgSteadyOn THEN
        d = t - cwgSteadyTimer
        IF d < 0 THEN d = d + 86400# ' TIMER starts again at midnight
        whole = INT((c - cwgSteadyClock - d) / 86400# + 0.5)
        IF whole > 0 THEN d = d + whole * 86400# ' days without a look at it
        cwgSteadySum = cwgSteadySum + d
    END IF
    cwgSteadyTimer = t: cwgSteadyClock = c: cwgSteadyOn = -1
    cwSteady# = cwgSteadySum + cwgSteadyAdd
END FUNCTION

' From 0 to below 1, by chance. Its own, so that RND of the program stays the same.
FUNCTION cwRandom#
    IF cwgChance = 0 THEN cwgChance = INT(TIMER(.001) * 1000) MOD 2147483646 + 1
    cwgChance = (cwgChance * 16807) MOD 2147483647
    cwRandom# = (cwgChance - 1) / 2147483646#
END FUNCTION

FUNCTION cwFindWatch& (title AS STRING)
    DIM k AS LONG
    FOR k = 1 TO cwgWatchN
        IF cwgWatch(k).title = title THEN cwFindWatch& = k: EXIT FUNCTION
    NEXT
    cwFindWatch& = 0
END FUNCTION

' What a statement was given, read; stops with a message when it is not right.
FUNCTION cwNeedSpan# (who AS STRING, title AS STRING, text AS STRING)
    DIM s AS DOUBLE
    IF cwSpan(LCASE$(LTRIM$(RTRIM$(text))), s) THEN PRINT "clockwork: " + who + " " + title + ": " + text + " is not a time like 30s, 5m or 1h30m": SYSTEM 1
    cwNeedSpan# = s
END FUNCTION

FUNCTION cwNeedZone& (who AS STRING, zone AS STRING)
    DIM z AS LONG
    IF NOT cwReadZone(zone, z) THEN PRINT "clockwork: " + who + ": " + zone + " is not a zone like +07:00 or utc": SYSTEM 1
    cwNeedZone& = z
END FUNCTION

FUNCTION cwNeedTime# (who AS STRING, text AS STRING)
    DIM s AS DOUBLE
    s = ClockSeconds#(text)
    IF s < 0 THEN PRINT "clockwork: " + who + ": " + text + " is not a date like 2026-12-31 23:59": SYSTEM 1
    cwNeedTime# = s
END FUNCTION

' "Months" as "month"; stops when it is no unit.
FUNCTION cwUnit$ (who AS STRING, unit AS STRING)
    DIM u AS STRING
    u = LCASE$(LTRIM$(RTRIM$(unit)))
    IF RIGHT$(u, 1) = "s" THEN u = LEFT$(u, LEN(u) - 1)
    SELECT CASE u
        CASE "second", "minute", "hour", "day", "week", "month", "year", "weekday", "workday"
        CASE ELSE: PRINT "clockwork: " + who + ": " + unit + " is not a unit such as days or months": SYSTEM 1
    END SELECT
    cwUnit$ = u
END FUNCTION

SUB cwTooFar (who AS STRING)
    PRINT "clockwork: " + who + ": the date is outside the years 1 to 9999": SYSTEM 1
END SUB

' -1 when day d counts for the unit weekday or workday.
FUNCTION cwCounts% (d AS LONG, unit AS STRING)
    DIM wd AS LONG
    IF unit = "workday" THEN cwCounts% = cwWorkday(d): EXIT FUNCTION
    wd = cwWeekday(d)
    cwCounts% = (wd >= 1 AND wd <= 5)
END FUNCTION

' A note on one line, at most 500 bytes and not cut inside a letter.
FUNCTION cwLine$ (text AS STRING)
    DIM t AS STRING, i AS LONG
    t = text
    IF LEN(t) > 500 THEN
        i = 500
        DO WHILE i > 0 AND (ASC(t, i + 1) AND 192) = 128: i = i - 1: LOOP
        t = LEFT$(t, i)
    END IF
    FOR i = 1 TO LEN(t)
        IF ASC(t, i) < 32 THEN MID$(t, i, 1) = " "
    NEXT
    cwLine$ = t
END FUNCTION

' A number with at most three decimals.
FUNCTION cwNumber$ (n AS DOUBLE)
    cwNumber$ = LTRIM$(STR$(INT(n * 1000 + 0.5) / 1000))
END FUNCTION

'-------------------------------------------------------------------------------
' Words
'-------------------------------------------------------------------------------

' -1 when lang is Thai; stops when it is not a language of the module.
FUNCTION cwThai% (lang AS STRING)
    SELECT CASE LCASE$(LTRIM$(RTRIM$(lang)))
        CASE "th": cwThai% = -1
        CASE "en", "": cwThai% = 0
        CASE ELSE: PRINT "clockwork: the language " + lang + " is not en or th": SYSTEM 1
    END SELECT
END FUNCTION

' The words of one of the two languages.
FUNCTION cwSay$ (th AS LONG, english AS STRING, thai AS STRING)
    IF th THEN cwSay$ = thai ELSE cwSay$ = english
END FUNCTION

FUNCTION cwPick$ (list AS STRING, n AS LONG)
    DIM p AS LONG, k AS LONG
    p = 1
    FOR k = 2 TO n: p = INSTR(p, list, ",") + 1: NEXT
    cwPick$ = MID$(list, p, INSTR(p, list + ",", ",") - p)
END FUNCTION

' wd: 0 is Sunday (7 too).
FUNCTION cwDayName$ (wd AS LONG, th AS LONG)
    IF th THEN
        cwDayName$ = "วัน" + stWeekdayName$(wd MOD 7)
    ELSE
        cwDayName$ = cwPick$("Sunday,Monday,Tuesday,Wednesday,Thursday,Friday,Saturday", wd MOD 7 + 1)
    END IF
END FUNCTION

FUNCTION cwMonthName$ (m AS LONG, th AS LONG)
    IF th THEN
        cwMonthName$ = stMonthName$(m)
    ELSE
        cwMonthName$ = cwPick$("January,February,March,April,May,June,July,August,September,October,November,December", m)
    END IF
END FUNCTION

' 1 hour 30 minutes.
FUNCTION cwSpanWords$ (seconds AS DOUBLE, th AS LONG)
    DIM more AS DOUBLE, k AS LONG, n AS DOUBLE, size AS DOUBLE, t AS STRING, one AS STRING
    more = INT(seconds * 1000 + 0.5) / 1000
    FOR k = 1 TO 4
        size = VAL(cwPick$("86400,3600,60,1", k))
        IF k < 4 THEN n = INT(more / size) ELSE n = more
        more = INT((more - n * size) * 1000 + 0.5) / 1000
        IF n > 0 OR (k = 4 AND t = "") THEN
            one = LTRIM$(STR$(n)): IF LEFT$(one, 1) = "." THEN one = "0" + one
            t = t + " " + one + " " + cwSay$(th, cwPick$("day,hour,minute,second", k), cwPick$("วัน,ชั่วโมง,นาที,วินาที", k))
            IF NOT th AND n <> 1 THEN t = t + "s"
        END IF
    NEXT
    cwSpanWords$ = MID$(t, 2)
END FUNCTION
