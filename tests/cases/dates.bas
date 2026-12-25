' Adding to dates, whole units between them, parts, ISO weeks, long dates,
' lengths of time, and time zones.
'$IMPORT:'clockwork'
$CONSOLE:ONLY
DIM t AS DOUBLE
DO
    READ d$, n&, u$
    IF d$ = "" THEN EXIT DO
    t = ClockAdd(ClockSeconds(d$), n&, u$)
    PRINT d$; n&; u$; " = "; ClockText(t)
LOOP
DATA "2026-01-31 10:00",1,"month","2028-01-31",1,"months","2026-01-31",-2,"months","2028-02-29",1,"year","2028-02-29",-4,"years","2026-12-31 23:59:59",1,"second"
DATA "2027-01-01",-1,"minutes","2026-12-31 13:00",12,"Hours","2028-02-28",1,"day","2027-02-28",1,"days","2026-12-14",3,"weeks","2026-12-18 09:00",1,"weekdays","2026-12-19",-1,"weekday"
DATA "2026-12-25",5,"weekdays","1999-12-31",1,"month","0001-01-31",1,"month","9999-11-30",1,"month","2026-12-14",0,"weekdays"
DATA "",0,""
ClockHoliday "2026-12-25": ClockHoliday "01-01"
PRINT "workdays: "; ClockText(ClockAdd(ClockSeconds("2026-12-24"), 1, "workdays"), "date"); " "; ClockText(ClockAdd(ClockSeconds("2027-01-04"), -1, "workdays"), "date")
DO
    READ a$, b$, u$
    IF a$ = "" THEN EXIT DO
    PRINT a$; " to "; b$; ClockDiff(ClockSeconds(a$), ClockSeconds(b$), u$); u$; ClockDiff(ClockSeconds(b$), ClockSeconds(a$), u$)
LOOP
DATA "2026-01-31","2026-02-28","months","2026-01-31","2026-02-27","months","2026-01-15 10:00","2026-03-15 09:59","months","2024-02-29","2026-02-28","years","2024-02-29","2026-02-27","years"
DATA "2026-12-14","2027-01-01","days","2026-12-14 23:00","2026-12-15 01:00","days","2026-12-14 23:00","2026-12-15 01:30","hours","2026-12-14","2027-01-01","weeks","2026-12-14","2027-01-01","weekdays","2026-12-14","2027-01-01","workdays","2026-12-12","2026-12-13","weekdays","2026-12-14 10:00","2026-12-14 10:01:30","minutes"
DATA "","",""
DO
    READ d$
    IF d$ = "" THEN EXIT DO
    t = ClockSeconds(d$)
    PRINT ClockText(t, "week"); ClockPart(t, "week"); ClockPart(t, "weekyear"); ClockPart(t, "weekday"); ClockPart(t, "yearday"); ClockPart(t, "quarter"); ClockPart(t, "monthdays"); ClockPart(t, "leap"); " "; ClockText(t, "long")
LOOP
DATA "2026-12-14","2027-01-01","2027-01-03","2027-01-04","2020-12-31","2021-01-03","2024-12-30","2028-12-31","2000-01-01","1999-12-31","1900-03-01","0001-01-01","9999-12-31",""
t = ClockSeconds("2026-02-07 04:05:06")
PRINT ClockPart(t, "year"); ClockPart(t, "month"); ClockPart(t, "day"); ClockPart(t, "hour"); ClockPart(t, "minute"); ClockPart(t, "Second"); ClockText(t, "thai"); "|"; ClockText(ClockSeconds("2026-12-14"), "thai"); "|"; ClockText(t, "other")
PRINT ClockSpan("1h30m"); ClockSpan("90 s"); ClockSpan("2D 1.5h"); ClockSpan("5"); ClockSpan(""); ClockSpan("-5m"); ClockSpan("m"); ClockSpan("1..5s"); ClockSpan("99999999999999999999d")
PRINT ClockSpanText(5400); "|"; ClockSpanText(90061); "|"; ClockSpanText(1); "|"; ClockSpanText(0); "|"; ClockSpanText(1.5); "|"; ClockSpanText(.25); "|"; ClockSpanText(-60); "|"; ClockSpanText(59.9999); "|"; ClockSpanText(90061, "th")

' zones: noon in Bangkok is 05:00 UTC
ClockZone "+07:00"
t = ClockSeconds("2026-12-14 12:00")
PRINT ClockText(ClockToZone(t, "utc")); " "; ClockText(ClockToZone(t, "+09:00")); " "; ClockText(ClockToZone(t, "-3:30")); " "; ClockText(ClockFromZone(t, "-08:00")); " "; ClockText(ClockFromZone(ClockToZone(t, "+5"), "+05:00"))
ClockSetTime "2026-12-14 23:30"
Job "tokyo", "daily 01:00 zone +09:00"
Job "monday utc", "mon 23:00 zone utc"
Job "new year", "once 2027-01-01 00:00 zone +14:00"
Job "every", "every 1h between 00:00 and 02:00 zone utc"
FOR i = 1 TO JobCount: PRINT JobName(i); " "; NextRun(JobName(i)); " "; NextRun(JobName(i), 2); SecondsToRun(JobName(i)): NEXT
ClockZone "+08:00" ' the computer goes to another zone: the same moments
FOR i = 1 TO JobCount: PRINT JobName(i); " "; NextRun(JobName(i)); " "; NextRun(JobName(i), 2); : NEXT
PRINT
FOR i = 1 TO 6
    r = ClockWait: PRINT ClockText; " "; DueJob
NEXT

' the end of summer time: at 03:00 the clock goes back to 02:00
FOR i = JobCount TO 1 STEP -1: JobRemove JobName(i): NEXT
ClockSetTime "2026-10-25 02:30": ClockZone "+02:00"
Job "utc", "daily 01:15 zone utc"
Job "gone", "daily 00:45 zone utc"
Job "local", "daily 02:45"
PRINT NextRun("utc"); SecondsToRun("utc"); NextRun("gone"); SecondsToRun("gone")
ClockAdvance 1800
DO WHILE ClockPoll: PRINT ClockText; " "; DueJob: LOOP
ClockZone "+01:00": ClockAdvance -3600
PRINT NextRun("utc"); SecondsToRun("utc"); NextRun("utc", 2)
FOR i = 1 TO 4: r = ClockWait: PRINT ClockText; " "; DueJob: NEXT

' the zone of the computer itself: there and back is the same
ClockZone "": ClockSetTime ""
t = ClockNow
PRINT ABS(ClockFromZone(ClockToZone(t, "utc"), "utc") - t) < .01; ABS(ClockToZone(t, "utc") - t) <= 50400
SYSTEM
