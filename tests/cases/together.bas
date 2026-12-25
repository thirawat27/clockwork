' With other packages: a reminder that a telegram bot sends (record mode, no
' network), Thai dates from siamtext, and a page of webnest for the jobs.
'$IMPORT:'clockwork'
'$IMPORT:'siamtext'
'$IMPORT:'telegram'
'$IMPORT:'webnest'
$CONSOLE:ONLY
TgRecord
ClockSetTime "2026-12-30 08:00"
ClockHoliday "2026-12-31", "วันสิ้นปี"
Job "morning", "daily 09:00 max 2"
DO WHILE ClockWait
    IF ClockIsHoliday THEN m$ = "วันนี้หยุด: " + ClockHolidayName ELSE m$ = "วันทำงาน"
    TgSend "1001", ClockText(ClockNow, "thai") + " " + m$
LOOP
FOR i = 1 TO TgRecorded: PRINT TgRecordedMethod(i); " "; TgRecordedBody(i): NEXT
d$ = ClockText(ClockNow, "date")
PRINT ThaiDate(d$, "full") = ClockText(ClockNow, "thai"); ThaiDate(d$, "short"); " "; WeekdayOf(d$) = ClockPart(ClockNow, "weekday") MOD 7
PRINT HtmlText(JobHistory(1)); " "; JsonField("next", NextRun("morning"))
SYSTEM
