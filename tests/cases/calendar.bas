' Days of the month, nth weekdays, several times a day, cron with seconds, L,
' W, # and @names, and what a rule is limited by: the next three runs of each.
'$IMPORT:'clockwork'
$CONSOLE:ONLY
ClockHoliday "2026-12-31", "New Year's Eve"
ClockHoliday "01-01", "New Year"
ClockSetTime "2026-12-14 08:59:30"   ' a Monday
DO
    READ r$
    IF r$ = "" THEN EXIT DO
    IF NOT JobRuleValid(r$) THEN PRINT r$; ": "; JobRuleError: _CONTINUE
    Job "x", r$
    PRINT r$
    PRINT "   "; NextRun("x"); " | "; NextRun("x", 2); " | "; NextRun("x", 3)
LOOP
DATA "daily 18:30, 09:00,12:15:30","fri-mon 10:00","workdays 08:30"
DATA "monthly 31 09:00","monthly 1,15,last 18:00","monthly first mon 09:00","monthly 5th thu 09:00","monthly last fri 17:00"
DATA "monthly first workday 09:00","monthly last workday 17:00","yearly 02-29 00:00","yearly 12-31,01-01 23:59"
DATA "cron 15,45 0 9 * * *","cron */20 59 8 14 12 ?","cron 0 0 L * *","cron 0 0 L-3 * *","cron 0 9 LW * *","cron 0 9 15W * *","cron 0 9 1W 5 *"
DATA "cron 0 9 * * fri#2","cron 0 9 * * 5L","cron 0 9 13 * friL","@hourly","cron @weekly","@monthly","@yearly"
DATA "every 45m between 09:00 and 10:30","every 15m on mon-fri between 16:30 and 17:00 except 16:40-16:50","every 6h between 22:00 and 04:00"
DATA "every 2d from 2026-12-10 07:00","every 90m from 2026-12-14 except 09:00-12:30","daily 09:00 except sat,sun,2026-12-15,12-16,holidays"
DATA "daily 09:00 from 2026-12-20 until 2026-12-21","daily 09:00 until 2026-12-15 08:59","daily 07:00 max 2","EVERY  1h  30m","in 1h30m","once 08:00","at 18:00"
DATA "daily 09:00 between 10:00 and 11:00","cron 0 0 31 2 *","yearly 02-29 00:00 on mon","manual"
DATA ""
' what is not right
DO
    READ r$
    IF r$ = "" THEN EXIT DO
    PRINT LEFT$(r$ + SPACE$(34), 34); JobRuleValid(r$); " "; JobRuleError; JobRuleNext(r$)
LOOP
DATA "monthly","monthly 09:00","monthly 32 09:00","monthly 0 09:00","monthly sixth mon 09:00","monthly third workday 09:00","monthly 1, 09:00","yearly 02-30 09:00","yearly dec 09:00"
DATA "daily 09:00,","daily 09:00 between 09:00","daily 09:00 between 9 and 17","daily 09:00 between 09:00 and 09:00","daily 09:00 except","daily 09:00 except foo","daily 09:00 except 25:00-26:00"
DATA "daily 09:00 on","daily 09:00 on funday","daily 09:00 max 0","daily 09:00 max 5 max 6","daily 09:00 random 5","daily 09:00 from tomorrow","daily 09:00 zone bangkok","daily 09:00 zone +15:00"
DATA "in 5m max 3","in 5m zone utc","once 2026-12-31 max 2","manual max 3","every 5","every","every 9999999999d","@reboot","@daily 09:00","cron 0 0 32W * *","cron 0 0 L-31 * *","cron 0 0 * * fri#6","cron 0 0 * * L","cron 0 0 ?/2 * *","cron 0 0 0 0 0 0 0","cron 60 0 0 * * *"
DATA ""
PRINT "["; JobRuleNext("every 1h", 3, "2026-12-31 22:30"); "] ["; JobRuleNext("every 1h", 0); "] ["; JobRuleNext("daily 09:00 max 2", 3); "] ["; NextRun("x", -1); "] ["; NextRun("nobody", 2); "]"
SYSTEM
