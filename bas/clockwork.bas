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
' Names that start with cw are the module's own and may change.
'===============================================================================

CONST cwgMaxJobs = 64

' the jobs: name, whether it is an "in" job, next run (seconds since
' 2000-01-01, local time). Place 65 is for JobRuleValid when all 64 are taken.
DIM SHARED cwgN AS LONG, cwgName(1 TO 65) AS STRING, cwgIn(1 TO 65) AS LONG
DIM SHARED cwgEvery(1 TO 65) AS DOUBLE, cwgCron(1 TO 65) AS STRING
DIM SHARED cwgNext(1 TO 65) AS DOUBLE, cwgLast(1 TO 65) AS DOUBLE, cwgRuns(1 TO 65) AS LONG
DIM SHARED cwgPaused(1 TO 65) AS LONG, cwgOnce(1 TO 65) AS LONG

' the clock: the job due in this turn, stop, a clock of the program's own
DIM SHARED cwgDue AS LONG, cwgStop AS LONG, cwgFake AS LONG, cwgFakeNow AS DOUBLE, cwgError AS STRING
' what to add to TIMER for the time now, and the time cwNow gave last
DIM SHARED cwgShift AS DOUBLE, cwgSeen AS DOUBLE

'-------------------------------------------------------------------------------
' Jobs
'-------------------------------------------------------------------------------

' Adds a job, or changes the rule of a job with that name. rule:
'   "every 30s"  "every 5m"  "every 2h"  "every 1d"   from now, again and again
'   "daily 09:00"                                    every day at that time
'   "mon-fri 08:30"   "sat,sun 10:00"   "mon 07:00"   on those days
'   "cron 0 */6 * * *"                               a cron line: minute hour
'                                                    day month weekday
'   "once 2026-12-31 23:59"   "in 90s"               one time only ("at" is
'                                                    the same as "once")
' A rule that is not right stops the program with a message.
SUB Job (title AS STRING, rule AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i = 0 THEN
        IF cwgN >= cwgMaxJobs THEN PRINT "clockwork: more than"; cwgMaxJobs; "jobs": SYSTEM 1
        cwgN = cwgN + 1: i = cwgN
        cwgName(i) = title: cwgRuns(i) = 0: cwgLast(i) = -1
    END IF
    IF NOT cwSetRule(i, rule) THEN PRINT "clockwork: job " + title + ": " + cwgError: SYSTEM 1
END SUB

' -1 when rule is a rule that Job takes. JobRuleError says what is wrong.
FUNCTION JobRuleValid% (rule AS STRING)
    DIM keepN AS LONG
    keepN = cwgN
    cwgName(cwgN + 1) = ""
    JobRuleValid% = cwSetRule(cwgN + 1, rule)
    cwgN = keepN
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
    FOR k = i TO cwgN - 1
        cwgName(k) = cwgName(k + 1): cwgIn(k) = cwgIn(k + 1): cwgEvery(k) = cwgEvery(k + 1)
        cwgCron(k) = cwgCron(k + 1): cwgNext(k) = cwgNext(k + 1): cwgLast(k) = cwgLast(k + 1)
        cwgRuns(k) = cwgRuns(k + 1): cwgPaused(k) = cwgPaused(k + 1): cwgOnce(k) = cwgOnce(k + 1)
    NEXT
    cwgN = cwgN - 1
    IF cwgDue = i THEN
        cwgDue = 0
    ELSEIF cwgDue > i THEN
        cwgDue = cwgDue - 1
    END IF
END SUB

' The job is not due until JobResume.
SUB JobPause (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN cwgPaused(i) = -1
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
END SUB

' Makes the job due at once, in the next turn of the loop. A one-time job is
' done after that; a paused job stays paused.
SUB JobRunNow (title AS STRING)
    DIM i AS LONG
    i = cwFind(title)
    IF i THEN cwgNext(i) = cwNow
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
' done, or no such job).
FUNCTION NextRun$ (title AS STRING)
    DIM i AS LONG, now AS DOUBLE
    i = cwFind(title)
    NextRun$ = ""
    IF i = 0 THEN EXIT FUNCTION
    now = cwNow
    IF cwgPaused(i) OR cwgNext(i) < 0 THEN EXIT FUNCTION
    NextRun$ = ClockText$(cwgNext(i))
END FUNCTION

' Seconds until the job is due (0 when it is due now); -1 when never.
FUNCTION SecondsToRun# (title AS STRING)
    DIM i AS LONG, t AS DOUBLE, now AS DOUBLE
    i = cwFind(title)
    SecondsToRun# = -1
    IF i = 0 THEN EXIT FUNCTION
    now = cwNow
    IF cwgPaused(i) OR cwgNext(i) < 0 THEN EXIT FUNCTION
    t = cwgNext(i) - now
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
    IF n >= 1 AND n <= cwgN THEN JobName$ = cwgName(n) ELSE JobName$ = ""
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
        t = cwSoonest#
        IF t < 0 THEN ClockWait% = 0: EXIT FUNCTION
        t = t - ClockNow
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
    DIM i AS LONG, now AS DOUBLE, best AS LONG
    ClockPoll% = 0
    cwgDue = 0
    IF cwgStop THEN EXIT FUNCTION
    now = cwNow
    FOR i = 1 TO cwgN
        IF NOT cwgPaused(i) AND cwgNext(i) >= 0 AND cwgNext(i) <= now + 0.0005 THEN
            IF best = 0 THEN
                best = i
            ELSEIF cwgNext(i) < cwgNext(best) THEN
                best = i
            END IF
        END IF
    NEXT
    IF best = 0 THEN EXIT FUNCTION
    cwgDue = best
    cwgRuns(best) = cwgRuns(best) + 1
    cwgLast(best) = cwgNext(best)
    IF cwgOnce(best) THEN cwgNext(best) = -1 ELSE cwSchedule best, now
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
' left out. part: "date" for 2026-12-14, "time" for 09:00.
FUNCTION ClockText$ (OPTIONAL seconds AS DOUBLE = -1D300, OPTIONAL part AS STRING = "")
    DIM d AS LONG, s AS LONG, y AS LONG, m AS LONG, dd AS LONG, t AS STRING
    IF seconds = -1D300 THEN seconds = cwNow
    d = INT(seconds / 86400#)
    s = INT(seconds - d * 86400#)
    cwCivil d, y, m, dd
    t = RIGHT$("000" + LTRIM$(STR$(y)), 4 - (y > 9999)) + "-" + cw2$(m) + "-" + cw2$(dd) + " " + cw2$(s \ 3600) + ":" + cw2$((s \ 60) MOD 60) + ":" + cw2$(s MOD 60)
    SELECT CASE LCASE$(part)
        CASE "date": t = LEFT$(t, LEN(t) - 9)
        CASE "time": t = MID$(t, LEN(t) - 7, 5)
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
    IF MID$(t, 5, 1) <> "-" OR MID$(t, 8, 1) <> "-" THEN EXIT FUNCTION
    IF NOT cwIsDigits(LEFT$(t, 4) + MID$(t, 6, 2) + MID$(t, 9, 2)) THEN EXIT FUNCTION
    y = VAL(LEFT$(t, 4)): m = VAL(MID$(t, 6, 2)): d = VAL(MID$(t, 9, 2))
    IF y < 1 OR m < 1 OR m > 12 OR d < 1 OR d > cwMonthDays(y, m) THEN EXIT FUNCTION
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
    DIM s AS DOUBLE, was AS DOUBLE, i AS LONG
    was = cwNow
    IF when = "" THEN
        IF NOT cwgFake THEN EXIT SUB
        cwgFake = 0: s = ClockNow
    ELSE
        s = ClockSeconds#(when)
        IF s < 0 THEN PRINT "clockwork: ClockSetTime " + when + " is not a date": SYSTEM 1
        cwgFake = -1: cwgFakeNow = s
    END IF
    cwgSeen = s
    FOR i = 1 TO cwgN
        IF NOT cwgOnce(i) THEN
            cwSchedule i, s
        ELSEIF cwgIn(i) AND cwgNext(i) >= 0 THEN
            cwgNext(i) = cwgNext(i) - was + s ' it still has as long to wait
        END IF
    NEXT
END SUB

' Moves the program's own clock (ClockSetTime) on by seconds.
SUB ClockAdvance (seconds AS DOUBLE)
    IF cwgFake THEN cwgFakeNow = cwgFakeNow + seconds
END SUB

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' The time now, for the jobs. When the clock went back (the end of summer
' time, a clock that was set), what counts from a moment (every, in) goes back
' with it, and a cron line is looked up again. But a job at fixed hours does not
' run twice in the hour that comes twice: up to 3 hours it keeps its time.
FUNCTION cwNow#
    DIM now AS DOUBLE, back AS DOUBLE, i AS LONG, f(1 TO 5) AS STRING
    now = ClockNow
    back = cwgSeen - now
    cwgSeen = now
    IF back > 1.5 THEN
        FOR i = 1 TO cwgN
            IF cwgNext(i) >= 0 THEN
                IF cwgCron(i) <> "" THEN
                    IF NOT cwFields(cwgCron(i), f()) THEN f(2) = ""
                    IF f(2) = "*" OR back > 10800 THEN cwSchedule i, now
                ELSEIF cwgIn(i) OR NOT cwgOnce(i) THEN
                    cwgNext(i) = cwgNext(i) - back
                    IF cwgNext(i) < now THEN cwgNext(i) = now
                END IF
            END IF
        NEXT
    END IF
    cwNow# = now
END FUNCTION

FUNCTION cwFind& (title AS STRING)
    DIM i AS LONG
    FOR i = 1 TO cwgN
        IF cwgName(i) = title THEN cwFind& = i: EXIT FUNCTION
    NEXT
    cwFind& = 0
END FUNCTION

' The next time of any job; -1 when none.
FUNCTION cwSoonest#
    DIM i AS LONG, t AS DOUBLE
    t = -1
    FOR i = 1 TO cwgN
        IF NOT cwgPaused(i) AND cwgNext(i) >= 0 THEN
            IF t < 0 OR cwgNext(i) < t THEN t = cwgNext(i)
        END IF
    NEXT
    cwSoonest# = t
END FUNCTION

' Reads rule into job i and sets its next run; 0 (with cwgError) when the
' rule is not right.
FUNCTION cwSetRule% (i AS LONG, rule AS STRING)
    DIM r AS STRING, w AS STRING, rest AS STRING, sp AS LONG, n AS DOUBLE, u AS STRING
    DIM hh AS LONG, mm AS LONG, ss AS LONG, cr AS STRING, s AS DOUBLE
    cwSetRule% = 0: cwgError = ""
    r = LCASE$(LTRIM$(RTRIM$(rule)))
    DO WHILE INSTR(r, "  "): r = LEFT$(r, INSTR(r, "  ") - 1) + MID$(r, INSTR(r, "  ") + 1): LOOP
    sp = INSTR(r, " ")
    IF sp = 0 THEN cwgError = "a rule has two parts or more, such as " + CHR$(34) + "every 5m" + CHR$(34): EXIT FUNCTION
    w = LEFT$(r, sp - 1): rest = MID$(r, sp + 1)
    cwgEvery(i) = 0: cwgCron(i) = "": cwgOnce(i) = 0: cwgIn(i) = 0
    SELECT CASE w
        CASE "every", "in"
            u = RIGHT$(rest, 1)
            n = VAL(LEFT$(rest, LEN(rest) - 1))
            IF NOT cwIsNumber(LEFT$(rest, LEN(rest) - 1)) OR n <= 0 THEN cwgError = "the time after " + w + " is like 30s, 5m, 2h or 1d": EXIT FUNCTION
            SELECT CASE u
                CASE "s": cwgEvery(i) = n
                CASE "m": cwgEvery(i) = n * 60
                CASE "h": cwgEvery(i) = n * 3600
                CASE "d": cwgEvery(i) = n * 86400
                CASE ELSE: cwgError = "the time after " + w + " ends with s, m, h or d": EXIT FUNCTION
            END SELECT
            IF w = "in" THEN cwgOnce(i) = -1: cwgIn(i) = -1: cwgNext(i) = cwNow + cwgEvery(i)
        CASE "cron"
            IF NOT cwCronValid(rest) THEN EXIT FUNCTION
            cwgCron(i) = rest
        CASE "once", "at"
            s = ClockSeconds#(rest)
            IF s < 0 THEN cwgError = "the time after " + w + " is like 2026-12-31 23:59": EXIT FUNCTION
            cwgOnce(i) = -1: cwgNext(i) = s
        CASE ELSE
            ' "daily 09:00", "mon-fri 08:30", "sat,sun 10:00"
            IF NOT cwClock(rest, hh, mm, ss) OR ss <> 0 THEN cwgError = "the time is like 09:00 (hours and minutes)": EXIT FUNCTION
            IF w = "daily" THEN
                cr = LTRIM$(STR$(mm)) + " " + LTRIM$(STR$(hh)) + " * * *"
            ELSE
                cr = LTRIM$(STR$(mm)) + " " + LTRIM$(STR$(hh)) + " * * " + w
            END IF
            IF NOT cwCronValid(cr) THEN cwgError = "the days are like mon-fri, sat,sun or daily": EXIT FUNCTION
            cwgCron(i) = cr
    END SELECT
    cwgPaused(i) = 0
    IF NOT cwgOnce(i) THEN cwSchedule i, cwNow
    cwSetRule% = -1
END FUNCTION

' The next run of job i after the time now.
SUB cwSchedule (i AS LONG, now AS DOUBLE)
    IF cwgEvery(i) > 0 THEN
        cwgNext(i) = now + cwgEvery(i)
    ELSEIF cwgCron(i) <> "" THEN
        cwgNext(i) = cwCronNext#(cwgCron(i), now)
    END IF
END SUB

' -1 when line is five cron fields that clockwork reads.
FUNCTION cwCronValid% (cronLine AS STRING)
    DIM f(1 TO 5) AS STRING, k AS LONG, lo AS LONG, hi AS LONG
    cwCronValid% = 0
    IF NOT cwFields(cronLine, f()) THEN cwgError = "a cron line has five parts: minute hour day month weekday": EXIT FUNCTION
    FOR k = 1 TO 5
        cwRange k, lo, hi
        IF cwSet$(f(k), lo, hi, k) = "" THEN
            cwgError = "part" + STR$(k) + " of the cron line (" + f(k) + ") is not right": EXIT FUNCTION
        END IF
    NEXT
    cwCronValid% = -1
END FUNCTION

' The first whole minute after now that the cron line matches; -1 when none
' in the next 5 years.
FUNCTION cwCronNext# (cronLine AS STRING, now AS DOUBLE)
    DIM f(1 TO 5) AS STRING, mins AS STRING, hours AS STRING, doms AS STRING, mons AS STRING, dows AS STRING
    DIM d AS LONG, t AS DOUBLE, m0 AS LONG, y AS LONG, mo AS LONG, dd AS LONG, wd AS LONG
    DIM h AS LONG, mi AS LONG, limit AS LONG, domAny AS LONG, dowAny AS LONG, dayOk AS LONG
    cwCronNext# = -1
    IF NOT cwFields(cronLine, f()) THEN EXIT FUNCTION
    mins = cwSet$(f(1), 0, 59, 1): hours = cwSet$(f(2), 0, 23, 2): doms = cwSet$(f(3), 1, 31, 3)
    mons = cwSet$(f(4), 1, 12, 4): dows = cwSet$(f(5), 0, 7, 5)
    IF MID$(dows, 8, 1) = "1" THEN MID$(dows, 1, 1) = "1" ' 7 is Sunday too
    domAny = (f(3) = "*"): dowAny = (f(5) = "*")
    t = INT(now / 60) * 60 + 60 ' the next whole minute
    d = INT(t / 86400#)
    m0 = INT((t - d * 86400#) / 60)
    FOR limit = 0 TO 366 * 5
        cwCivil d, y, mo, dd
        IF MID$(mons, mo, 1) = "1" THEN
            wd = (d + 6) MOD 7 ' 2000-01-01 was a Saturday
            IF domAny AND dowAny THEN
                dayOk = -1
            ELSEIF domAny THEN
                dayOk = (MID$(dows, wd + 1, 1) = "1")
            ELSEIF dowAny THEN
                dayOk = (MID$(doms, dd, 1) = "1")
            ELSE ' both given: either one (as cron does)
                dayOk = (MID$(dows, wd + 1, 1) = "1") OR (MID$(doms, dd, 1) = "1")
            END IF
            IF dayOk THEN
                FOR h = m0 \ 60 TO 23
                    IF MID$(hours, h + 1, 1) = "1" THEN
                        FOR mi = 0 TO 59
                            IF h * 60 + mi >= m0 AND MID$(mins, mi + 1, 1) = "1" THEN
                                cwCronNext# = d * 86400# + h * 3600# + mi * 60#: EXIT FUNCTION
                            END IF
                        NEXT
                    END IF
                NEXT
            END IF
        END IF
        d = d + 1: m0 = 0
    NEXT
END FUNCTION

' Splits a cron line into five fields; 0 when there are not five.
FUNCTION cwFields% (cronLine AS STRING, f() AS STRING)
    DIM t AS STRING, k AS LONG, p AS LONG
    t = LTRIM$(RTRIM$(cronLine)) + " "
    cwFields% = 0
    FOR k = 1 TO 5
        DO WHILE LEFT$(t, 1) = " ": t = MID$(t, 2): LOOP
        p = INSTR(t, " ")
        IF p = 0 OR t = "" THEN EXIT FUNCTION
        f(k) = LCASE$(LEFT$(t, p - 1)): t = MID$(t, p + 1)
    NEXT
    IF LTRIM$(t) <> "" THEN EXIT FUNCTION
    cwFields% = -1
END FUNCTION

SUB cwRange (k AS LONG, lo AS LONG, hi AS LONG)
    SELECT CASE k
        CASE 1: lo = 0: hi = 59
        CASE 2: lo = 0: hi = 23
        CASE 3: lo = 1: hi = 31
        CASE 4: lo = 1: hi = 12
        CASE 5: lo = 0: hi = 7
    END SELECT
END SUB

' The values a cron field takes, as a string of 0 and 1 from lo (or 0) to hi;
' "" when the field is not right. Fields: * 5 1-5 1,3,5 */15 0-30/10 and the
' names of months (jan) and weekdays (mon).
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
            IF a < lo OR b > hi OR a > b THEN EXIT FUNCTION
        END IF
        FOR v = a TO b STEP stp
            MID$(r, v - lo + 1, 1) = "1"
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
