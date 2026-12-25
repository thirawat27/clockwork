' Stopwatches and countdowns, holidays from a file, random delays, a clock
' that is a hair early, and what a program sees while its jobs run.
'$IMPORT:'clockwork_files'
$CONSOLE:ONLY
CONST f = "clockwork-holidays.tmp"
ClockSetTime "2026-12-14 08:00"
ClockWatch "run"
ClockAdvance 90
PRINT ClockElapsed("run"); ClockLap("run"); ClockLap("run");
ClockAdvance 10.5
PRINT ClockLap("run"); : ClockWatchPause "run": ClockAdvance 1000: PRINT ClockElapsed("run");
ClockWatchPause "run": ClockWatchResume "run": ClockWatchResume "run": ClockAdvance 5: PRINT ClockElapsed("run"); ClockLap("run")
ClockCountdown "tea", "4m"
ClockAdvance 60: PRINT ClockLeft("tea"); ClockElapsed("tea"); ClockLeft("run"); ClockLeft("nobody"); ClockElapsed("nobody"); ClockLap("nobody")
ClockSetTime "2030-01-01 00:00": PRINT "another clock:"; ClockLeft("tea");
ClockAdvance -3600: PRINT ClockLeft("tea");                ' summer time ends: no time went by
ClockSetTime "": PRINT ClockLeft("tea") > 175 AND ClockLeft("tea") <= 180;
ClockSetTime "2026-12-14 08:00": ClockAdvance 200: PRINT ClockLeft("tea")
ClockWatch "run": PRINT ClockElapsed("run")
ClockSetTime "": ClockWatch "real": _DELAY 0.3: t# = ClockElapsed("real"): PRINT "real:"; t# >= 0.28 AND t# < 2
TIME$ = "23:59:59": ClockWatch "night": _DELAY 1.5: t# = ClockElapsed("night"): PRINT "over midnight:"; t# >= 1.4 AND t# < 4

PRINT "-- holidays"
ClockSetTime "2026-12-30 12:00"
Job "work", "workdays 09:00": Job "open", "daily 10:00 except holidays"
PRINT NextRun("work"); " "; NextRun("open")
OPEN f FOR OUTPUT AS #1
PRINT #1, CHR$(239); CHR$(187); CHR$(191); "# วันหยุด"
PRINT #1, "2026-12-31 วันสิ้นปี": PRINT #1, "": PRINT #1, "  01-01"; CHR$(9); "วันขึ้นปีใหม่  ": PRINT #1, "2027-01-01,ปีใหม่ 2570": PRINT #1, "2027-01-02"
CLOSE #1
PRINT ClockHolidayLoad(f); JobFileError; NextRun("work"); " "; NextRun("open")
PRINT ClockHolidayName(ClockSeconds("2026-12-31 23:59")); "|"; ClockHolidayName(ClockSeconds("2027-01-01")); "|"; ClockHolidayName(ClockSeconds("2028-01-01")); "|"; ClockHolidayName; "|"
PRINT ClockIsHoliday; ClockIsHoliday(ClockSeconds("2027-01-02")); ClockIsHoliday(ClockSeconds("2028-01-02")); ClockIsWorkday; ClockIsWorkday(ClockSeconds("2026-12-31")); ClockIsWorkday(ClockSeconds("2027-01-03")); ClockIsWorkday(ClockSeconds("2027-01-04"))
OPEN f FOR OUTPUT AS #1: PRINT #1, "2027-05-01 a": PRINT #1, "2027-02-29 b": CLOSE #1
PRINT ClockHolidayLoad(f); JobFileError; ClockIsHoliday(ClockSeconds("2027-05-01"))
KILL f: PRINT ClockHolidayLoad(f); JobFileError
ClockHoliday "2026-12-31", "last day": PRINT ClockHolidayName(ClockSeconds("2026-12-31"))
ClockHolidayClear: PRINT NextRun("work"); ClockIsHoliday(ClockSeconds("2027-01-01"))
JobRemove "work": JobRemove "open"

PRINT "-- by chance"
RANDOMIZE USING 5: a = RND: RANDOMIZE USING 5
ClockSetTime "2026-12-14 08:00"
Job "r", "daily 09:00 random 10m"
Job "s", "in 1m random 1m"
FOR i = 1 TO 200
    IF NOT ClockWait THEN EXIT FOR
    IF Due("s") THEN IF ClockNow < ClockSeconds("2026-12-14 08:01") OR ClockNow > ClockSeconds("2026-12-14 08:02") THEN wrong = wrong + 1
    IF Due("r") THEN
        m = (ClockNow - ClockSeconds(ClockText(ClockNow, "date") + " 09:00")) / 60
        IF m < 0 OR m >= 10 THEN wrong = wrong + 1
        IF m < 5 THEN low = low + 1
        IF NextRun("r", 2) <> ClockText(INT(ClockNow / 86400) * 86400 + 2 * 86400 + 32400) THEN wrong = wrong + 1
    END IF
NEXT
PRINT "wrong"; wrong; "both halves"; low > 50 AND low < 150; "days"; ClockDiff(ClockSeconds("2026-12-14"), ClockNow, "days"); "RND is as it was"; RND = a
JobRemove "r": JobRemove "s"

PRINT "-- many jobs, with a text"
FOR i = 1 TO 300
    IF NOT JobAdd("n" + LTRIM$(STR$(i)), "in " + LTRIM$(STR$(301 - i)) + "s", "text " + LTRIM$(STR$(i))) THEN PRINT "not added"; i
NEXT
PRINT JobCount; JobText("n1"); "|"; JobText("n300"); "|"; JobText("nobody"); "|"; NextRun("n64") > NextRun("n65"); JobAdd("n1", "in 5x"); JobRuleError; "|"; JobAdd("bad", "x"); JobExists("bad")
Job "n1", "in 1m": PRINT JobText("n1"); "|";
n = 0: DO WHILE ClockWait: n = n + 1: last$ = JobText(DueJob): JobRemove DueJob: LOOP
PRINT n; last$; JobCount
FOR i = 1 TO 4096: a = JobAdd("n" + STR$(i), "in 1h"): NEXT
PRINT JobCount; JobAdd("one more", "in 1h"); JobRuleError; JobAdd("n 7", "in 2h")
FOR i = JobCount TO 1 STEP -1: JobRemove JobName(i): NEXT

PRINT "-- a clock a hair before the run does not give it twice"
ClockSetTime "2026-12-14 08:59:59"
Job "nine", "daily 09:00"
ClockAdvance 0.9997
PRINT ClockPoll; ClockPoll; JobRuns("nine"); NextRun("nine")
ClockSetTime "2026-12-14 08:59:59"
Job "count", "every 1h from 2026-12-14 max 2"
ClockAdvance 0.9997
DO WHILE ClockWait: IF Due("count") THEN PRINT DueJob; " "; LastRun("count"); JobRuns("count"): IF JobRuns("count") = 2 THEN ClockStop
LOOP
PRINT "["; NextRun("count"); "]"
SYSTEM
