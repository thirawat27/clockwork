' A month end of an office in a second, on a clock of the program's own: working
' days and holidays, the last working day of the month, a job that fails and is
' tried again, a job after another job, and the history at the end. The news goes
' out as Telegram messages. Nothing is sent: record mode
' of the telegram package keeps the messages and they are shown here.
'   qbit install clockwork telegram
'   qb run examples/office.bas
'$IMPORT:'clockwork_words'
'$IMPORT:'telegram'
$CONSOLE:ONLY

CONST boss = "1001"                    ' the chat the messages go to
TgRecord                               ' for a real bot: TgToken with its token

ClockSetTime "2026-12-29 07:00"        ' a Tuesday
ClockHoliday "2026-12-31", "New Year's Eve"
ClockHoliday "01-01", "New Year's Day"

Job "open", "workdays 08:30"
Job "mail", "every 4h on workdays between 09:00 and 17:00"
Job "pay", "monthly last workday 15:00"
JobRetry "pay", 3, "10m"               ' after 10, 20 and 40 minutes
JobAfter "tell", "pay"                 ' once the pay is done
Job "end", "once 2027-01-04 12:00"

FOR i = 1 TO JobCount
    PRINT JobName(i); ": "; JobRuleText(JobRule(JobName(i)))
NEXT
PRINT

DO WHILE ClockWait
    IF Due("pay") THEN
        ' the bank does not answer the first time
        IF JobTry("pay") = 1 THEN JobFail "no answer from the bank" ELSE JobDone "paid 12 people"
    END IF
    IF Due("tell") THEN TgSend boss, "The pay is out: 312,500.50 baht, " + ClockText(ClockNow, "long")
    IF Due("open") THEN TgSend boss, "The office is open, " + ClockText(ClockNow, "long") + " " + ClockText(ClockNow, "time")
    IF Due("end") THEN ClockStop
LOOP

FOR i = JobHistoryCount TO 1 STEP -1
    PRINT JobHistory(i)
NEXT
PRINT
PRINT "What the bot sent:"
FOR i = 1 TO TgRecorded
    PRINT TgRecordedBody(i)
NEXT
SYSTEM
