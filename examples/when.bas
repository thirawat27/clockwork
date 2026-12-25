' Asks for a rule and says it in words, with its next five times. An empty line
' ends it. Try: monthly last fri 17:00
'   qb run examples/when.bas
'$IMPORT:'clockwork_words'
$CONSOLE:ONLY

DO
    LINE INPUT "Rule: ", rule$
    IF rule$ = "" THEN EXIT DO
    IF JobRuleValid(rule$) THEN
        PRINT "  "; JobRuleText(rule$)
        FOR i = 1 TO 5
            t$ = JobRuleNext(rule$, i)
            IF t$ <> "" THEN PRINT "  "; t$; "  "; ClockText(ClockSeconds(t$), "long")
        NEXT
    ELSE
        PRINT "  "; JobRuleError
    END IF
LOOP
SYSTEM
