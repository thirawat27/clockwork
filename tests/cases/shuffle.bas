' Jobs that are added, removed, paused, tried again and moved by a clock that
' jumps, in no particular order. sum is made of every turn: which job, its runs,
' tries and how late it was.
'$IMPORT:'clockwork'
$CONSOLE:ONLY
DIM SHARED seed AS LONG, turns AS LONG, wrong AS LONG, sum AS _INTEGER64
seed = 7
ClockSetTime "2026-12-14 08:00"
ClockZone "+07:00"
FOR n = 1 TO 4000
    a$ = "j" + LTRIM$(STR$(Pick(90)))
    SELECT CASE Pick(12)
        CASE 1, 2: Job a$, "every " + LTRIM$(STR$(Pick(400))) + "s"
        CASE 3: Job a$, "daily " + RIGHT$("0" + LTRIM$(STR$(Pick(23))), 2) + ":30 zone +03:00"
        CASE 4: Job a$, "in " + LTRIM$(STR$(Pick(900))) + "s"
        CASE 5: JobRemove a$
        CASE 6: JobPause a$
        CASE 7: JobResume a$
        CASE 8: JobRunNow a$
        CASE 9: IF JobExists(a$) THEN JobPriority a$, Pick(5) - 3: JobRetry a$, 2, "40s"
        CASE 10: IF JobExists(a$) AND JobExists("j1") AND a$ <> "j1" THEN JobAfter a$, "j1", "any"
        CASE 11: IF JobExists(a$) THEN JobMissed a$, MID$("onceskipall ", Pick(3) * 4 - 3, 4), "200s"
        CASE 12: Turn 5: ClockAdvance Pick(300)
    END SELECT
NEXT
PRINT "jobs"; JobCount; "turns"; turns; "wrong"; wrong; "sum"; sum
' nothing is left that could be due: ClockWait does not go on waiting
FOR i = 1 TO JobCount: JobPause JobName(i): NEXT
PRINT ClockWait;
FOR i = 1 TO JobCount: JobRemove JobName(1 + i MOD JobCount): NEXT
PRINT JobCount; ClockWait
Job "one", "every 1h": Job "two", "every 2h"
JobRemove "one": PRINT ClockWait; DueJob; " "; LastRun("two") = ClockText
PRINT JobRuleValid("daily 09:00 except " + STRING$(5000, "1")); JobRuleError
SYSTEM

' Up to most turns. What NextRun and SecondsToRun say has to fit together.
SUB Turn (most AS LONG)
    DIM k AS LONG, i AS LONG, best AS STRING, title AS STRING
    FOR k = 1 TO most
        IF NOT ClockPoll THEN EXIT SUB
        turns = turns + 1
        title = DueJob
        sum = (sum * 31 + VAL(MID$(title, 2)) * 7 + JobRuns(title) + JobTry(title) + INT(JobLate(title))) MOD 1000000007
        IF Pick(4) = 1 THEN JobFail "no" ELSE JobDone
        FOR i = 1 TO JobCount
            IF SecondsToRun(JobName(i)) > 0 AND NextRun(JobName(i)) < ClockText THEN wrong = wrong + 1
        NEXT
    NEXT
END SUB

' From 1 to n, the same on every computer.
FUNCTION Pick& (n AS LONG)
    seed = (seed * 16807~&&) MOD 2147483647
    Pick& = seed \ 8 MOD n + 1
END FUNCTION
