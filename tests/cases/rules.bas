' Rules, the next run times, and cron lines, on a clock of the program's own.
'$IMPORT:'clockwork'
$CONSOLE:ONLY
ClockSetTime "2026-12-14 08:59:30"   ' a Monday
Job "ping", "every 10s"
Job "half", "every 1.5h"
Job "report", "daily 09:00"
Job "standup", "mon-fri 08:30"
Job "weekend", "sat,sun 10:00"
Job "six", "cron 0 */6 * * *"
Job "quarter", "cron 15,45 9-17 * * 1-5"
Job "first", "cron 0 0 1 * *"
Job "leap", "cron 0 12 29 feb *"
Job "jan", "cron 30 7 * jan mon"
Job "either", "cron 0 8 13 * fri"
Job "sunday7", "cron 0 6 * * 7"
Job "new year", "once 2027-01-01 00:00"
Job "soon", "in 90s"
FOR i = 1 TO JobCount
    n$ = JobName(i)
    PRINT LEFT$(n$ + SPACE$(10), 10); NextRun(n$); SecondsToRun(n$)
NEXT
PRINT "now "; ClockText(ClockNow)
FOR i = 1 TO 12
    READ r$
    PRINT LEFT$(r$ + SPACE$(22), 22); JobRuleValid(r$); " "; JobRuleError
NEXT
DATA "every 5m","every","every 5x","every -1s","daily 25:00","daily 9:15","mon-fry 08:00","cron * * * *","cron 60 * * * *","cron */0 * * * *","cron 0 0 * 13 *","once 2026-02-30 10:00"
PRINT ClockText(ClockSeconds("2000-01-01")); ClockSeconds("2000-01-02 00:00:01"); ClockSeconds("2026-1-1")
PRINT ClockText(ClockSeconds("2099-12-31 23:59:59")); " "; ClockText(ClockSeconds("1999-12-31 23:00"))
SYSTEM
