' The clock changes: midnight while the program runs, a clock that goes back
' (the end of summer time), and back to the real clock. Then rules that look
' right but are not, 64 jobs, and JobRunNow on one-time and paused jobs.
'$IMPORT:'clockwork'
$CONSOLE:ONLY
' ClockNow goes with DATE$ and TIME$ over midnight and never back
TIME$ = "23:59:58"
Job "report", "daily 09:00"
last# = ClockNow: d$ = DATE$
DO
    a$ = DATE$ + TIME$: n# = ClockNow: b$ = DATE$ + TIME$
    IF a$ = b$ THEN
        t$ = ClockText(n#)
        IF MID$(t$, 6, 5) + "-" + LEFT$(t$, 4) + MID$(t$, 12) <> a$ THEN wrong = wrong + 1
    END IF
    IF n# < last# THEN backward = backward + 1
    IF n# <> INT(n#) THEN parts = parts + 1
    last# = n#
    IF ClockPoll THEN PRINT "due at midnight: "; DueJob
LOOP UNTIL LEFT$(b$, 10) <> LEFT$(a$, 10) OR (LEFT$(b$, 10) <> d$ AND RIGHT$(b$, 2) >= "01")
PRINT "over midnight: wrong"; wrong; "backward"; backward; "parts of a second"; parts > 0; "runs"; JobRuns("report")
JobRemove "report"

ClockSetTime "2026-10-25 02:30:00"
Job "tick", "every 10s"
Job "day", "every 1d"
Job "minute", "cron * * * * *"
Job "two", "daily 02:00"
Job "three", "daily 03:00"
Job "soon", "in 90s"
Job "date", "once 2026-10-25 02:40"
Show "before"
ClockAdvance -3600
Show "an hour back"
ClockAdvance -86400
Show "a day back"
FOR i = JobCount TO 1 STEP -1: JobRemove JobName(i): NEXT

ClockSetTime "2099-01-01 00:00"
Job "x", "every 10s"
ClockSetTime ""
PRINT "real clock again:"; SecondsToRun("x") <= 10
JobRemove "x"

FOR i = 1 TO 12
    READ r$
    PRINT LEFT$(r$ + SPACE$(22), 22); JobRuleValid(r$); " "; JobRuleError
NEXT
DATA "once 2026-12-31T23:59","at 2026-12-31 23:59","every 1.5h","every 1.2.3s","once 2026-1x-05 10:00","daily 1.:30","cron 1.5 * * * *","cron . * * * *","cron */1.5 * * * *","cron 99999999999 * * * *","cron */99999999999 * * * *","every .s"
PRINT ClockSeconds("2026-1x-05"); ClockSeconds("2026-+1-05"); ClockSeconds("1999-12-31")

ClockSetTime "2026-12-14 08:00:00"
FOR i = 1 TO 64: Job "j" + LTRIM$(STR$(i)), "every 1h": NEXT
PRINT "64 jobs:"; JobRuleValid("every 5m"); JobRuleValid("every 5x"); " "; JobRuleError; JobCount; NextRun("j64")
FOR i = 64 TO 1 STEP -1: JobRemove JobName(i): NEXT
Job "once", "once 2026-12-31 23:59"
JobRunNow "once"
PRINT ClockWait; DueJob; " next ["; NextRun("once"); "]"
Job "paused", "every 1h": JobPause "paused": JobRunNow "paused"
PRINT ClockPoll; : JobResume "paused": PRINT ClockPoll; NextRun("paused")
SYSTEM

SUB Show (what AS STRING)
    DIM i AS LONG
    PRINT what; " "; ClockText(ClockNow)
    FOR i = 1 TO JobCount
        PRINT "  "; LEFT$(JobName(i) + SPACE$(8), 8); NextRun(JobName(i)); SecondsToRun(JobName(i))
    NEXT
END SUB
