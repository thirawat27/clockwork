' The dates, lengths of time and rules of clockwork with the checks of qbtest.
'$IMPORT:'clockwork_words'
'$IMPORT:'qbtest'
$CONSOLE:ONLY
TestTiming 0
ClockSetTime "2026-12-14 08:00"

TestGroup "Dates"
Test "a month after the last day of a month"
    ExpectText ClockText(ClockAdd(ClockSeconds("2028-01-31"), 1, "month"), "date"), "2028-02-29"
Test "adding and counting go together"
    t# = ClockSeconds("2026-02-01 13:14:15")
    FOR n = 1 TO 40
        ExpectEqual ClockDiff(t#, ClockAdd(t#, n, "months"), "months"), n
        ExpectEqual ClockDiff(t#, ClockAdd(t#, n, "weekdays"), "weekdays"), n
        ExpectEqual ClockDiff(ClockAdd(t#, -n, "days"), t#, "days"), n
    NEXT
Test "ISO weeks around the new year"
    ExpectText ClockText(ClockSeconds("2027-01-03"), "week"), "2026-W53-7"
    ExpectText ClockText(ClockSeconds("2027-01-04"), "week"), "2027-W01-1"

TestGroup "Rules"
Test "a rule that is not right says why"
    ExpectFalse JobRuleValid("monthly 32 09:00")
    ExpectStartsWith JobRuleError, "monthly is like"
Test "the last Friday of the month, five times"
    FOR n = 1 TO 5
        t# = ClockSeconds(JobRuleNext("monthly last fri 17:00", n))
        ExpectEqual ClockPart(t#, "weekday"), 5
        Expect ClockPart(t#, "day") + 7 > ClockPart(t#, "monthdays")
    NEXT
Test "words in two languages"
    ExpectText JobRuleText("mon-fri 08:30"), "at 08:30, Monday to Friday"
    ExpectContains JobRuleText("mon-fri 08:30", "th"), "วันจันทร์ถึงวันศุกร์"

TestGroup "Jobs"
Test "a failure is tried again"
    Job "a", "daily 09:00": JobRetry "a", 1, "5m"
    Expect ClockWait: JobFail "no"
    ExpectText NextRun("a"), "2026-12-14 09:05:00"
    Expect ClockWait: JobDone
    ExpectText JobResult("a"), "ok"
    ExpectEqual JobTry("a"), 2
    ExpectText NextRun("a"), "2026-12-15 09:00:00"
TestDone
