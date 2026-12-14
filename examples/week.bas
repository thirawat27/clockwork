' A week of a small shop in a second: the jobs run on a clock of the
' program's own (ClockSetTime), so nothing waits. This is also how to test
' the jobs of a program.
'   qb run examples/week.bas
'$IMPORT:'clockwork'
$CONSOLE:ONLY

ClockSetTime "2026-12-14 07:00"        ' a Monday morning
Job "open", "mon-sat 08:00"
Job "close", "mon-sat 20:00"
Job "stock", "cron 0 10,15 * * mon-sat"
Job "backup", "daily 23:30"
Job "accounts", "sun 18:00"

DO WHILE ClockWait
    PRINT ClockText(ClockNow); "  "; DueJob
    IF Due("accounts") THEN ClockStop          ' the end of the week
LOOP
PRINT
PRINT "The shop opened"; JobRuns("open"); "times; the stock was counted"; JobRuns("stock"); "times."
SYSTEM
