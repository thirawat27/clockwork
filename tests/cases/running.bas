' How jobs are run: tries after a failure, jobs after others, priorities, tags,
' missed runs, limits and warnings, results and the history.
'$IMPORT:'clockwork'
$CONSOLE:ONLY
DIM SHARED n AS LONG
PRINT "-- try again: 1m, 2m, 4m, then failed for good"
ClockSetTime "2026-12-14 08:00"
Job "send", "once 2026-12-14 08:10"
JobRetry "send", 3, "1m"
JobAfter "alarm", "send", "failed"
JobAfter "thanks", "send"
JobAfter "log", "send", "any"
DO WHILE ClockWait
    PRINT ClockText(ClockNow, ""); " "; DueJob; JobTry(DueJob);
    IF Due("send") THEN JobFail "no answer" + STR$(JobTry("send")): JobDone "too late to say": PRINT " next ["; NextRun("send"); "] "; JobResult("send"); JobFails("send"); JobNote("send");
    PRINT
LOOP
PRINT JobRuns("send"); JobRuns("alarm"); JobRuns("thanks"); JobRuns("log"); " "; JobResult("alarm"); " ["; JobResult("thanks"); "]"
RemoveAll

PRINT "-- the second try works; the rule goes on; a wait past the next run is left out"
ClockSetTime "2026-12-14 08:00"
Job "a", "every 1h max 3": JobRetry "a", 5, "20m", 4
JobAfter "b", "a"
JobAfter "c", "b"
DO WHILE ClockWait
    n = n + 1
    PRINT ClockText(ClockNow, "time"); " "; DueJob; JobTry(DueJob);
    IF Due("a") AND n <> 2 THEN JobFail: PRINT " failed, next "; NextRun("a"); " "; NextRun("a", 2);
    IF n = 2 THEN JobDone "fine"
    PRINT
    IF n > 20 THEN ClockStop
LOOP
FOR i = 1 TO JobHistoryCount: PRINT i; JobHistory(i): NEXT
PRINT JobHistoryCount("a"); JobHistory(1, "b"); "|"; JobHistory(3, "a", "note"); "|"; JobHistory(1, "a", "result"); "|"; JobHistory(99); "|"; JobHistory(0)
RemoveAll

PRINT "-- the highest priority first, then the time, then the order"
ClockSetTime "2026-12-14 08:00"
Job "low", "daily 09:00": JobPriority "low", -1
Job "one", "daily 09:00"
Job "early", "daily 08:59"
Job "high", "daily 09:00": JobPriority "high", 5
JobTag "low", "mail, night,mail": JobTag "one", "night"
PRINT JobTags("low"); "|"; JobTags("one"); "|"; JobTags("high"); "|"; JobHasTag("low", "mail"); JobHasTag("low", "ma"); JobHasTag("one", "mail"); JobHasTag("low", "mail,night")
ClockAdvance 3600
DO WHILE ClockPoll: PRINT DueJob; " "; : LOOP
JobPauseTag "night"
PRINT "| paused"; JobPaused("low"); JobPaused("one"); JobPaused("high"); JobPaused("nobody"); "["; NextRun("one"); "]"
JobResumeTag "night"
PRINT NextRun("one"); JobPaused("one")
RemoveAll

PRINT "-- the program was busy from 08:00 to 12:30"
ClockSetTime "2026-12-14 08:00"
Job "once", "cron 0 * * * *"
Job "skip", "cron 0 * * * *": JobMissed "skip", "skip"
Job "all", "cron 0 * * * *": JobMissed "all", "all"
Job "two", "cron 0 * * * *": JobMissed "two", "all", "100m"
Job "late", "cron 0 * * * *": JobMissed "late", "once", "1h"
Job "each", "every 1h": JobMissed "each", "all"
Job "phase", "every 40m": JobMissed "phase", "all", "45m"
ClockAdvance 4.5 * 3600
DO WHILE ClockPoll
    PRINT DueJob; " "; LastRun(DueJob); " late"; JobLate(DueJob)
LOOP
FOR i = 1 TO JobCount: PRINT JobName(i); JobRuns(JobName(i)); JobResult(JobName(i)); " "; NextRun(JobName(i)); " / "; : NEXT
PRINT
PRINT JobHistoryCount("skip"); JobHistory(1, "skip")
RemoveAll

PRINT "-- late, slow and still busy"
ClockSetTime "2026-12-14 08:00"
Job "slow", "every 10m": JobLimit "slow", "1m", "5m"
ClockAdvance 12 * 60 + 5
p = ClockPoll
PRINT JobWarning; "|"; JobWarning; "|"
ClockAdvance 11 * 60
JobDone "x" + CHR$(9) + "y" + CHR$(10) + "z"
PRINT JobWarning; "|"; JobWarning; "|"; JobWarning; "|"; JobTook("slow"); JobLate("slow"); JobNote("slow")
JobDone: JobFail ' the run is over: nothing happens
PRINT JobResult("slow"); JobFails("slow"); JobTry("slow"); JobTry("nobody"); JobResult("nobody"); JobHistory(1, "", "took"); " "; JobHistory(1, "", "late"); " "; JobHistory(1, "", "job"); " "; JobHistory(1, "", "time")
JobLimit "slow", ""
ClockAdvance 3600: p = ClockPoll: ClockAdvance 3600: JobDone
PRINT "none: ["; JobWarning; "]"
RemoveAll

PRINT "-- a job by hand, a paused job after another, a job after one that is gone"
Job "hand", "manual"
PRINT ClockWait; "["; NextRun("hand"); "]"; SecondsToRun("hand"); JobRule("hand")
JobAfter "sleeper", "hand": JobPause "sleeper"
JobRunNow "hand"
DO WHILE ClockWait: PRINT DueJob; " "; : LOOP
JobResume "sleeper": JobRunNow "hand"
DO WHILE ClockWait: PRINT DueJob; " "; : LOOP
JobRemove "hand": JobAfter "sleeper", ""
PRINT ClockWait; JobRuns("sleeper"); JobHistoryCount
SYSTEM

SUB RemoveAll
    DO WHILE JobCount: JobRemove JobName(1): LOOP
END SUB
