' Rules in words, in English and in Thai.
'$IMPORT:'clockwork_words'
$CONSOLE:ONLY
DO
    READ r$
    IF r$ = "" THEN EXIT DO
    PRINT r$
    PRINT "   "; JobRuleText(r$)
    PRINT "   "; JobRuleText(r$, "th")
LOOP
DATA "every 1h","every 90s","every 1.5h","every 1d","every 0.5s","in 1h30m","once 2026-12-31 23:59","once 18:30","manual"
DATA "daily 09:00","daily 09:00,18:30:15","mon-fri 08:30","sat,sun 10:00","workdays 08:30","fri-mon 07:00"
DATA "monthly 1,15,last 09:00","monthly first mon 09:00","monthly last fri 17:00","monthly last workday 17:00","monthly first workday 08:00","yearly 12-31,04-13 23:59"
DATA "cron 0 */6 * * *","cron */15 * * * *","cron 0 */2 * * *","cron * * * * *","cron 30 * * * *","cron 15,45 9-17 * * 1-5","cron 0 9-17 * * *","cron 0 8 13 * fri","cron 30 7 * jan,jun-aug mon"
DATA "cron */10 * * * * *","cron 5,10 30 9 * * *","cron 0 0 L-3 * *","cron 0 0 L-1 * *","cron 0 9 15W * *","cron 0 9 LW * *","cron 0 9 * 12 fri#2","cron 0 9 */10 * *","cron */7 * * * *","@hourly","@daily","@weekly","@monthly","@yearly"
DATA "every 15m on mon-fri between 09:00 and 17:00 except 12:00-13:00","daily 09:00 except sat,sun,2026-12-25,12-31,holidays","every 2d from 2026-12-14 09:00 until 2027-01-31","daily 09:00 on workdays until 2027-01-31 12:00 max 1","daily 09:00 random 5m max 10 zone +07:00","daily 09:00 zone utc","daily 09:00 zone -03:30"
DATA ""
PRINT "["; JobRuleText("daily 25:00"); "] "; JobRuleError
SYSTEM
