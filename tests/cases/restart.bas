' JobSave and JobLoad: a restart keeps the jobs, their settings, the runs that
' were missed and the history; files that are not right change nothing.
'$IMPORT:'clockwork_files'
$CONSOLE:ONLY
CONST f = "clockwork-restart.tmp"
IF _FILEEXISTS(f) THEN KILL f
PRINT JobLoad(f); JobFileError
ClockSetTime "2026-12-14 08:00"
Job "report", "daily 09:00 max 3"
Job "hourly", "every 1h": JobMissed "hourly", "all"
Job "once", "in 10m"
Job "other", "daily 10:00"
Job "stopped", "daily 11:00": JobPause "stopped"
Job "added " + CHR$(9) + "\n งาน", "mon-fri 12:00 between 08:00 and 18:00": JobTag "added " + CHR$(9) + "\n งาน", "ก,ข": JobPriority "added " + CHR$(9) + "\n งาน", -3
JobRetry "report", 2, "90s", 1.5
JobAfter "then", "report", "any": Job "then", "manual", "to:" + CHR$(9) + "แอน": JobLimit "then", "1m", "2m"
ClockZone "+07:00"
Job "utc", "daily 05:00 zone +03:00"
DO WHILE ClockWait
    IF Due("once") THEN JobDone "ครั้งเดียว" + CHR$(10) + "ok"
    IF Due("report") THEN JobFail "no \ paper": EXIT DO
LOOP
PRINT "saved:"; JobSave(f); " ["; JobFileError; "]"
Show
RemoveAll

PRINT "-- three and a half hours later the program starts again"
ClockSetTime "2026-12-14 12:30"
Job "report", "Daily  09:00 max 3"      ' the same rule
Job "hourly", "every 1h": JobMissed "hourly", "all"
Job "once", "in 10m"
Job "other", "daily 23:00"              ' another rule now
Job "new", "daily 13:00"
PRINT JobLoad(f); JobFileError
Show
n = 0
DO WHILE ClockPoll: PRINT DueJob; " "; LastRun(DueJob); JobTry(DueJob): LOOP
PRINT "report"; JobRuns("report"); NextRun("report", 2); " ["; NextRun("report", 3); "]"
JobPause "then"
PRINT "then: "; JobRule("then"); JobText("then"); JobText("report"); " | "; JobTags("added " + CHR$(9) + "\n งาน")
OPEN f FOR BINARY AS #1: good$ = SPACE$(LOF(1)): GET #1, , good$: CLOSE #1
count = JobCount: RemoveAll

PRINT "-- files that are not right"
TryFile "", "empty"
TryFile "hello" + CHR$(10), "another file"
TryFile LEFT$(good$, LEN(good$) - 2), "no end"
TryFile good$ + "x" + CHR$(10), "more"
TryFile LEFT$(good$, 200) + CHR$(10) + "E" + CHR$(10), "cut line"
TryFile Change$(good$, "daily 09:00 max 3", "daily 99:00 max 3"), "rule"
TryFile Change$(good$, "daily 10:00", "daily 10:00" + CHR$(9)), "parts"
TryFile Change$(good$, CHR$(9) + "failed" + CHR$(9), CHR$(9) + "burned" + CHR$(9)), "result"
TryFile Change$(good$, CHR$(9) + "1.5" + CHR$(9), CHR$(9) + "1E9" + CHR$(9)), "number"
TryFile Change$(good$, CHR$(9) + "1.5" + CHR$(9), CHR$(9) + "0" + CHR$(9)), "factor"
TryFile Change$(good$, "J" + CHR$(9) + "hourly", "J" + CHR$(9) + "report"), "twice"
TryFile Change$(good$, CHR$(9) + "all" + CHR$(9), CHR$(9) + "no" + CHR$(9)), "setting"
TryFile Change$(good$, CHR$(10) + "H" + CHR$(9), CHR$(10) + "X" + CHR$(9)), "line"
big$ = "": one$ = MID$(good$, 13, INSTR(13, good$, CHR$(10)) - 12)
FOR i = 1 TO 4097: big$ = big$ + Change$(one$, "report", "r" + LTRIM$(STR$(i))): NEXT
TryFile "clockwork 1" + CHR$(10) + big$ + "E" + CHR$(10), "too many"
Job "mine", "daily 09:00": JobAfter "mine", "then"
TryFile Change$(good$, "report" + CHR$(9) + "any", "mine" + CHR$(9) + "any"), "a circle is left out"
PRINT JobSave("no-such-folder-here/x/jobs.txt"); JobSave(""); JobFileError
KILL f
PRINT _FILEEXISTS(f + ".new")
SYSTEM

SUB Show
    DIM i AS LONG, n AS STRING
    FOR i = 1 TO JobCount
        n = JobName(i)
        PRINT "  "; n; " ["; NextRun(n); "] runs"; JobRuns(n); JobPaused(n); JobResult(n); JobFails(n); JobNote(n)
    NEXT
    PRINT "  history"; JobHistoryCount; JobHistory(1); " / "; JobHistory(JobHistoryCount)
END SUB

SUB RemoveAll
    DO WHILE JobCount: JobRemove JobName(1): LOOP
END SUB

SUB TryFile (text AS STRING, what AS STRING)
    DIM ok AS LONG, was AS LONG
    was = JobCount
    OPEN f FOR OUTPUT AS #1: PRINT #1, text; : CLOSE #1
    ok = JobLoad(f)
    PRINT what; ":"; ok; JobCount - was; JobFileError
END SUB

FUNCTION Change$ (text AS STRING, a AS STRING, b AS STRING)
    DIM p AS LONG
    p = INSTR(text, a)
    IF p = 0 THEN PRINT "not there: "; a: Change$ = text: EXIT FUNCTION
    Change$ = LEFT$(text, p - 1) + b + MID$(text, p + LEN(a))
END FUNCTION
