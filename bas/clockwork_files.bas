'===============================================================================
' clockwork_files ('$IMPORT:'clockwork_files', which brings clockwork)
'===============================================================================
' What clockwork keeps in files:
'
'   JobSave, JobLoad     the jobs, how they stand and the history, over a restart
'   ClockHolidayLoad     holidays from a text file
'   JobFileError         why one of them gave 0
'
' Names that start with cw are the module's own and may change.
'===============================================================================

'$IMPORT:'clockwork'

DIM SHARED cwgFileError AS STRING ' the last file error

'-------------------------------------------------------------------------------
' Over a restart
'-------------------------------------------------------------------------------

' Writes the jobs, how they stand and the history to a file. -1, or 0 when it
' cannot be written (JobFileError says why).
FUNCTION JobSave% (file AS STRING)
    DIM t AS STRING, i AS LONG, k AS LONG, n AS LONG, f AS LONG, tb AS STRING, nl AS STRING, bad AS LONG
    JobSave% = 0: cwgFileError = ""
    IF file = "" THEN cwgFileError = "there is no file name": EXIT FUNCTION
    tb = CHR$(9): nl = CHR$(10)
    t = "clockwork 1" + nl
    FOR k = 1 TO cwgN
        i = cwgAt(k)
        t = t + "J" + tb + cwPack$(cwgName(i)) + tb + cwPack$(cwgRule(i).text) + tb + cwNumber$(cwgPaused(i))
        t = t + tb + cwNumber$(cwgNext(i)) + tb + cwNumber$(cwgLast(i)) + tb + cwNumber$(cwgRuns(i))
        t = t + tb + cwNumber$(cwgMore(i).count) + tb + cwNumber$(cwgMore(i).fails) + tb + cwNumber$(cwgMore(i).extra)
        t = t + tb + cwNumber$(cwgMore(i).again) + tb + cwNumber$(cwgMore(i).tries) + tb + cwNumber$(cwgMore(i).planned)
        t = t + tb + cwNumber$(cwgMore(i).utc) + tb + cwgMore(i).result + tb + cwPack$(cwgMore(i).remark)
        t = t + tb + cwNumber$(cwgMore(i).took) + tb + cwNumber$(cwgMore(i).late) + tb + cwPack$(cwgMore(i).tags)
        t = t + tb + cwNumber$(cwgMore(i).rank) + tb + cwgMore(i).missed + tb + cwNumber$(cwgMore(i).missedMax)
        t = t + tb + cwNumber$(cwgMore(i).retries) + tb + cwNumber$(cwgMore(i).retryWait) + tb + cwNumber$(cwgMore(i).retryTimes)
        t = t + tb + cwPack$(cwgMore(i).after) + tb + cwgMore(i).afterWhen + tb + cwNumber$(cwgMore(i).lateMax) + tb + cwNumber$(cwgMore(i).tookMax)
        t = t + tb + cwPack$(cwgMore(i).text) + nl
    NEXT
    FOR k = cwgPastN TO 1 STEP -1
        n = cwPastAt(k)
        t = t + "H" + tb + cwPack$(cwgPast(n).job) + tb + cwNumber$(cwgPast(n).at) + tb + cwgPast(n).result
        t = t + tb + cwNumber$(cwgPast(n).took) + tb + cwNumber$(cwgPast(n).late) + tb + cwPack$(cwgPast(n).remark) + nl
    NEXT
    t = t + "E" + nl
    ' to a new file first: a program that is stopped here leaves the old one
    f = FREEFILE
    TRY
        OPEN file + ".new" FOR OUTPUT AS #f
        PRINT #f, t;
        CLOSE #f
        IF _FILEEXISTS(file) THEN KILL file
        NAME file + ".new" AS file
    CATCH e
        bad = e
    END TRY
    IF bad THEN
        CLOSE #f
        cwgFileError = file + " cannot be written (error" + STR$(bad) + ")": EXIT FUNCTION
    END IF
    JobSave% = -1
END FUNCTION

' Reads what JobSave wrote, after the Job lines of the program. A job with the
' same name and rule goes on as it stood: its next run, runs and results, and
' runs that were missed meanwhile are due (JobMissed). One whose rule is another
' now keeps the new rule. Jobs that only the file has are added with their
' settings. -1, or 0 when there is no such file or it is not right
' (JobFileError says why, and nothing is changed).
FUNCTION JobLoad% (file AS STRING)
    DIM t AS STRING, pass AS LONG, p AS LONG, q AS LONG, n AS LONG, w AS STRING, f(0 TO 29) AS STRING
    DIM bad AS STRING, ended AS LONG, names AS STRING, added AS LONG, from AS STRING
    JobLoad% = 0
    from = file
    IF file <> "" AND NOT _FILEEXISTS(file) AND _FILEEXISTS(file + ".new") THEN from = file + ".new" ' JobSave was stopped
    IF NOT cwReadFile(from, t) THEN EXIT FUNCTION
    IF LEFT$(t, 12) <> "clockwork 1" + CHR$(10) OR RIGHT$(t, 1) <> CHR$(10) THEN cwgFileError = file + " is not a file of JobSave": EXIT FUNCTION
    FOR pass = 1 TO 2 ' look at every line first, then take them
        p = 13: n = 1: ended = 0: names = CHR$(9)
        IF pass = 2 THEN cwgPastN = 0: cwgPastTop = 0
        DO WHILE p <= LEN(t)
            q = INSTR(p, t, CHR$(10)): n = n + 1
            w = MID$(t, p, q - p): p = q + 1
            IF ended THEN bad = "text after the end": EXIT DO
            SELECT CASE LEFT$(w, 2)
                CASE "J" + CHR$(9)
                    IF NOT cwSplit(w, f(), 29) THEN bad = "the number of parts is not right": EXIT DO
                    IF pass = 1 THEN
                        bad = cwCheckJob$(f())
                        IF bad <> "" THEN EXIT DO
                        IF INSTR(names, CHR$(9) + f(1) + CHR$(9)) THEN bad = "the job is there twice": EXIT DO
                        names = names + f(1) + CHR$(9)
                        IF cwFind(cwUnpack$(f(1))) = 0 THEN added = added + 1
                        IF cwgN + added > cwgMaxJobs THEN bad = "more than" + STR$(cwgMaxJobs) + " jobs": EXIT DO
                    ELSE
                        cwTakeJob f()
                    END IF
                CASE "H" + CHR$(9)
                    IF NOT cwSplit(w, f(), 6) THEN bad = "the number of parts is not right": EXIT DO
                    IF pass = 1 THEN
                        IF NOT (cwIsTime(f(2)) AND cwIsTime(f(4)) AND cwIsTime(f(5)) AND cwIsResult(f(3))) THEN bad = "the run is not right": EXIT DO
                    ELSE
                        cwAddPast VAL(f(2)), cwUnpack$(f(1)), f(3), VAL(f(4)), VAL(f(5)), cwUnpack$(f(6))
                    END IF
                CASE "E": ended = -1
                CASE ELSE: bad = "it is not a job or a run": EXIT DO
            END SELECT
        LOOP
        IF bad = "" AND NOT ended THEN bad = "the end of the file is missing"
        IF bad <> "" THEN cwgFileError = file + ": line" + STR$(n) + ": " + bad: EXIT FUNCTION
    NEXT
    cwgError = ""
    JobLoad% = -1
END FUNCTION

' Why the last JobSave, JobLoad or ClockHolidayLoad gave 0.
FUNCTION JobFileError$
    JobFileError$ = cwgFileError
END FUNCTION

'-------------------------------------------------------------------------------
' Holidays
'-------------------------------------------------------------------------------

' Adds the holidays of a text file, one on a line: "2026-04-13 Songkran". Empty
' lines and lines that start with # are left out. 0 when it cannot be read or
' a line is not right (JobFileError says why, and nothing is added), else -1.
FUNCTION ClockHolidayLoad% (file AS STRING)
    DIM t AS STRING, pass AS LONG, p AS LONG, q AS LONG, w AS STRING, d AS STRING, n AS LONG, k AS LONG, added AS LONG
    ClockHolidayLoad% = 0
    IF NOT cwReadFile(file, t) THEN EXIT FUNCTION
    IF LEFT$(t, 3) = CHR$(239) + CHR$(187) + CHR$(191) THEN t = MID$(t, 4)
    t = t + CHR$(10)
    FOR pass = 1 TO 2 ' look at every line first, then add
        p = 1: n = 0
        DO WHILE p <= LEN(t)
            q = INSTR(p, t, CHR$(10)): n = n + 1
            w = MID$(t, p, q - p): p = q + 1
            IF RIGHT$(w, 1) = CHR$(13) THEN w = LEFT$(w, LEN(w) - 1)
            FOR k = 1 TO LEN(w)
                IF MID$(w, k, 1) = CHR$(9) THEN MID$(w, k, 1) = " "
            NEXT
            w = LTRIM$(RTRIM$(w))
            IF w <> "" AND LEFT$(w, 1) <> "#" THEN
                k = 1
                DO WHILE k <= LEN(w)
                    IF INSTR(" ,", MID$(w, k, 1)) THEN EXIT DO
                    k = k + 1
                LOOP
                d = LEFT$(w, k - 1): w = LTRIM$(MID$(w, k + 1))
                IF pass = 1 THEN
                    added = added + 1
                    IF NOT cwIsDay(d) THEN cwgFileError = file + ": line" + STR$(n) + " does not begin with a date like 2026-04-13 or 12-31": EXIT FUNCTION
                    IF cwgHolidayN + added > cwgMaxHolidays THEN cwgFileError = file + ": more than" + STR$(cwgMaxHolidays) + " holidays": EXIT FUNCTION
                ELSE
                    k = cwAddHoliday(d, w)
                END IF
            END IF
        LOOP
    NEXT
    cwAgain
    ClockHolidayLoad% = -1
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' Reads a file of up to 8 MB; 0 (with cwgFileError) when it cannot.
FUNCTION cwReadFile% (file AS STRING, text AS STRING)
    DIM f AS LONG, bad AS LONG, big AS LONG
    cwReadFile% = 0: cwgFileError = "": text = ""
    IF NOT _FILEEXISTS(file) THEN cwgFileError = "there is no file " + file: EXIT FUNCTION
    f = FREEFILE
    TRY
        OPEN file FOR BINARY ACCESS READ AS #f
        IF LOF(f) > 8388608 THEN
            big = -1
        ELSE
            text = SPACE$(LOF(f)): GET #f, , text
        END IF
        CLOSE #f
    CATCH e
        bad = e
    END TRY
    IF bad THEN CLOSE #f: cwgFileError = file + " cannot be read (error" + STR$(bad) + ")": EXIT FUNCTION
    IF big THEN cwgFileError = file + " is too big": EXIT FUNCTION
    cwReadFile% = -1
END FUNCTION

' Text for one part of a line of JobSave: without tabs and line ends; and back.
FUNCTION cwPack$ (text AS STRING)
    DIM i AS LONG, c AS STRING, t AS STRING
    FOR i = 1 TO LEN(text)
        c = MID$(text, i, 1)
        SELECT CASE ASC(c)
            CASE 9: c = "\t"
            CASE 10: c = "\n"
            CASE 13: c = "\r"
            CASE 92: c = "\\"
        END SELECT
        t = t + c
    NEXT
    cwPack$ = t
END FUNCTION

FUNCTION cwUnpack$ (text AS STRING)
    DIM i AS LONG, c AS STRING, t AS STRING
    i = 1
    DO WHILE i <= LEN(text)
        c = MID$(text, i, 1)
        IF c = "\" THEN
            i = i + 1: c = MID$(text, i, 1)
            SELECT CASE c
                CASE "t": c = CHR$(9)
                CASE "n": c = CHR$(10)
                CASE "r": c = CHR$(13)
            END SELECT
        END IF
        t = t + c: i = i + 1
    LOOP
    cwUnpack$ = t
END FUNCTION

' Splits a line at its tabs into f(0) to f(last); 0 when it has more or fewer parts.
FUNCTION cwSplit% (text AS STRING, f() AS STRING, last AS LONG)
    DIM p AS LONG, q AS LONG, k AS LONG, t AS STRING
    cwSplit% = 0
    t = text + CHR$(9): p = 1
    DO WHILE p <= LEN(t)
        IF k > last THEN EXIT FUNCTION
        q = INSTR(p, t, CHR$(9))
        f(k) = MID$(t, p, q - p): k = k + 1: p = q + 1
    LOOP
    cwSplit% = (k = last + 1)
END FUNCTION

' -1 for a number of seconds from a file, not farther than 10000 years.
FUNCTION cwIsTime% (text AS STRING)
    DIM t AS STRING
    t = text: IF LEFT$(t, 1) = "-" THEN t = MID$(t, 2)
    cwIsTime% = 0
    IF LEN(t) > 24 OR NOT cwIsNumber(t) THEN EXIT FUNCTION
    cwIsTime% = (VAL(t) <= 320000000000#)
END FUNCTION

FUNCTION cwIsWhole% (text AS STRING)
    DIM t AS STRING
    t = text: IF LEFT$(t, 1) = "-" THEN t = MID$(t, 2)
    cwIsWhole% = 0
    IF LEN(t) > 10 OR NOT cwIsDigits(t) THEN EXIT FUNCTION
    cwIsWhole% = (VAL(t) <= 2147483647)
END FUNCTION

FUNCTION cwIsResult% (text AS STRING)
    cwIsResult% = (text = "" OR text = "ok" OR text = "failed" OR text = "missed" OR text = "running")
END FUNCTION

' What is wrong with a job from a file; "" when nothing is.
FUNCTION cwCheckJob$ (f() AS STRING)
    DIM r AS cwRule, k AS LONG, n AS STRING
    cwCheckJob$ = "a number is not right"
    FOR k = 1 TO 8 ' the whole numbers
        n = f(VAL(MID$("0306070810111922", k * 2 - 1, 2)))
        IF NOT cwIsWhole(n) THEN EXIT FUNCTION
        IF k <> 7 AND LEFT$(n, 1) = "-" AND n <> "-1" THEN EXIT FUNCTION ' (the priority may be below 0)
    NEXT
    FOR k = 1 TO 12 ' the times
        n = f(VAL(MID$("040509121316172123242728", k * 2 - 1, 2)))
        IF NOT cwIsTime(n) THEN EXIT FUNCTION
        IF k <> 5 AND LEFT$(n, 1) = "-" AND n <> "-1" THEN EXIT FUNCTION ' (UTC may be before 2000)
    NEXT
    IF VAL(f(22)) < 0 OR VAL(f(22)) > 1000 OR VAL(f(24)) < 1 OR VAL(f(24)) > 100 THEN EXIT FUNCTION
    cwCheckJob$ = "a setting is not right"
    IF NOT cwIsResult(f(14)) THEN EXIT FUNCTION
    IF INSTR(" once skip all  ", " " + f(20) + " ") = 0 OR INSTR(" ok failed any  ", " " + f(26) + " ") = 0 THEN EXIT FUNCTION
    IF f(18) <> "" AND (LEN(f(18)) < 3 OR LEFT$(f(18), 1) <> "," OR RIGHT$(f(18), 1) <> ",") THEN EXIT FUNCTION
    IF NOT cwParse(cwUnpack$(f(2)), r) THEN cwCheckJob$ = cwgError: EXIT FUNCTION
    cwCheckJob$ = ""
END FUNCTION

' Takes a job from a file (cwCheckJob looked at it).
SUB cwTakeJob (f() AS STRING)
    DIM i AS LONG, title AS STRING, rule AS STRING
    title = cwUnpack$(f(1)): rule = cwUnpack$(f(2))
    i = cwFind(title)
    IF i = 0 THEN
        i = cwAdd(title)
        IF NOT cwSetRule(i, rule) THEN EXIT SUB
        cwgMore(i).tags = cwUnpack$(f(18)): cwgMore(i).rank = VAL(f(19))
        cwgMore(i).missed = f(20): cwgMore(i).missedMax = VAL(f(21))
        cwgMore(i).retries = VAL(f(22)): cwgMore(i).retryWait = VAL(f(23)): cwgMore(i).retryTimes = VAL(f(24))
        IF f(25) <> "" THEN IF NOT cwCircle(title, cwUnpack$(f(25))) THEN cwgMore(i).after = cwUnpack$(f(25)): cwgChained = -1
        cwgMore(i).afterWhen = f(26)
        cwgMore(i).lateMax = VAL(f(27)): cwgMore(i).tookMax = VAL(f(28))
        cwgMore(i).text = cwUnpack$(f(29))
    END IF
    cwgLast(i) = VAL(f(5)): cwgRuns(i) = VAL(f(6)): cwgMore(i).fails = VAL(f(8))
    cwgMore(i).result = f(14): cwgMore(i).remark = cwUnpack$(f(15))
    cwgMore(i).took = VAL(f(16)): cwgMore(i).late = VAL(f(17))
    cwgAhead = cwgNever
    IF cwgRule(i).text <> cwTidy$(rule) THEN EXIT SUB ' the program has another rule now
    cwgPaused(i) = (VAL(f(3)) <> 0): cwgNext(i) = VAL(f(4))
    cwgMore(i).count = VAL(f(7)): cwgMore(i).extra = VAL(f(9)): cwgMore(i).again = VAL(f(10))
    cwgMore(i).tries = VAL(f(11)): cwgMore(i).planned = VAL(f(12)): cwgMore(i).utc = VAL(f(13))
    cwMark i
END SUB
