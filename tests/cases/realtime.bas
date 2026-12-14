' The real clock: ClockWait sleeps until the jobs are due.
'$IMPORT:'clockwork'
$CONSOLE:ONLY
start# = ClockNow
Job "fast", "every 1s"
Job "once", "in 1.5s"
DO WHILE ClockWait
    PRINT DueJob; JobRuns(DueJob)
    IF JobRuns("fast") = 4 THEN ClockStop
LOOP
took# = ClockNow - start#
PRINT "took about four seconds:"; took# >= 3.9 AND took# < 6
now$ = ClockText(ClockNow)
PRINT "clock text:"; LEN(now$); MID$(now$, 5, 1) + MID$(now$, 11, 1) + MID$(now$, 14, 1)
SYSTEM
