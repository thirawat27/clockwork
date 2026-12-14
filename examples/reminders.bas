' Reminders on the screen: a drink of water every 30 minutes, a stretch every
' hour on working days, and lunch at noon.
'   qb run examples/reminders.bas
'$IMPORT:'clockwork'
$CONSOLE:ONLY

Job "water", "every 30m"
Job "stretch", "cron 0 9-17 * * mon-fri"
Job "lunch", "mon-fri 12:00"

PRINT "Reminders are on. Next ones:"
FOR i = 1 TO JobCount
    PRINT "  "; JobName(i); " at "; NextRun(JobName(i))
NEXT

DO WHILE ClockWait
    t$ = MID$(ClockText(ClockNow), 12, 5)
    IF Due("water") THEN PRINT t$; "  Drink some water."
    IF Due("stretch") THEN PRINT t$; "  Stand up and stretch."
    IF Due("lunch") THEN PRINT t$; "  Lunch time!": BEEP
LOOP
SYSTEM
