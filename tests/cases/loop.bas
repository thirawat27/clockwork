' The loop: which job is due in each turn, pause, resume, run now, remove and
' stop, on a clock of the program's own (no real waiting).
'$IMPORT:'clockwork'
$CONSOLE:ONLY
ClockSetTime "2026-12-14 08:59:00"
Job "tick", "every 20s"
Job "report", "daily 09:00"
Job "lunch", "mon-fri 12:00"
Job "once", "in 30s"
DO WHILE ClockWait
    turns = turns + 1
    PRINT ClockText(ClockNow); " "; DueJob; Due("tick"); Due("report")
    IF Due("tick") AND JobRuns("tick") = 3 THEN JobPause "tick": PRINT "  pause tick, next:[" + NextRun("tick") + "]"
    IF Due("report") THEN JobRunNow "lunch"
    IF Due("lunch") AND JobRuns("lunch") = 1 THEN JobResume "tick": PRINT "  resume tick, next: " + NextRun("tick")
    IF Due("tick") AND JobRuns("tick") = 6 THEN JobRemove "tick": PRINT "  removed tick:"; JobExists("tick"); " next lunch "; NextRun("lunch")
    IF Due("lunch") AND JobRuns("lunch") = 2 THEN ClockStop
    IF turns = 50 THEN PRINT "too many turns": ClockStop
LOOP
PRINT "turns"; turns; " runs:"; JobRuns("report"); JobRuns("lunch"); JobRuns("once"); " last report "; LastRun("report"); " once next:[" + NextRun("once") + "]"
PRINT "poll after stop:"; ClockPoll
SYSTEM
