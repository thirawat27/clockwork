'===============================================================================
' clockwork_words ('$IMPORT:'clockwork_words', which brings clockwork)
'===============================================================================
' Says a rule of clockwork in words, in English or Thai:
'
'   PRINT JobRuleText("cron 30 8 * * 1-5")           at 08:30, Monday to Friday
'   PRINT JobRuleText("monthly last 18:00", "th")
'
' Names that start with cw are the module's own and may change.
'===============================================================================

'$IMPORT:'clockwork'

' The rule in words: "at 08:30, Monday to Friday". lang "th" for Thai. "" when
' the rule is not right.
FUNCTION JobRuleText$ (rule AS STRING, OPTIONAL lang AS STRING = "en")
    DIM r AS cwRule
    JobRuleText$ = ""
    IF cwParse(rule, r) THEN JobRuleText$ = cwRuleWords$(r, cwThai(lang))
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' "2026-12-31" or "12-31" as 31 December 2026.
FUNCTION cwDateWords$ (day AS STRING, th AS LONG)
    DIM t AS STRING
    IF th AND LEN(day) = 10 THEN cwDateWords$ = stDate$(day): EXIT FUNCTION
    t = LTRIM$(STR$(VAL(RIGHT$(day, 2)))) + " " + cwMonthName$(VAL(MID$(day, LEN(day) - 4, 2)), th)
    IF LEN(day) = 10 THEN t = t + STR$(VAL(LEFT$(day, 4)))
    cwDateWords$ = t
END FUNCTION

' A moment: 31 December 2026 18:00.
FUNCTION cwMomentWords$ (seconds AS DOUBLE, th AS LONG)
    cwMomentWords$ = cwDateWords$(ClockText$(seconds, "date"), th) + cwSay$(th, " ", " เวลา ") + cwShort$(RIGHT$(ClockText$(seconds), 8)) + cwSay$(th, "", " น.")
END FUNCTION

' 09:00:00 as 09:00.
FUNCTION cwShort$ (clock AS STRING)
    IF RIGHT$(clock, 3) = ":00" THEN cwShort$ = LEFT$(clock, 5) ELSE cwShort$ = clock
END FUNCTION

' "every 5 minutes", and "every hour" for one.
FUNCTION cwEveryWords$ (seconds AS DOUBLE, th AS LONG)
    DIM t AS STRING
    t = cwSpanWords$(seconds, th)
    IF LEFT$(t, 2) = "1 " AND INSTR(3, t, " ") = 0 THEN t = MID$(t, 3): IF th THEN cwEveryWords$ = "ทุก" + t: EXIT FUNCTION
    cwEveryWords$ = cwSay$(th, "every ", "ทุก ") + t
END FUNCTION

' The values of a set in words: "9 to 17", "Monday to Friday", "1, 15". first is
' the value of the first place. kind: 0 numbers, 4 months, 5 weekdays (which
' begin with Monday).
FUNCTION cwSetWords$ (set AS STRING, first AS LONG, kind AS LONG, th AS LONG)
    DIM s AS STRING, k AS LONG, n AS LONG, t AS STRING, base AS LONG
    s = set: base = first
    IF kind = 5 THEN s = MID$(set, 2, 6) + LEFT$(set, 1): base = 1
    k = 1
    DO WHILE k <= LEN(s)
        IF MID$(s, k, 1) = "1" THEN
            n = k
            DO WHILE MID$(s, n + 1, 1) = "1": n = n + 1: LOOP
            IF t <> "" THEN t = t + ", "
            IF n < k + 2 THEN n = k
            t = t + cwValueWords$(k - 1 + base, kind, th)
            IF n > k THEN t = t + cwSay$(th, " to ", cwSay$(kind = 0, "ถึง", " ถึง ")) + cwValueWords$(n - 1 + base, kind, th)
            k = n
        END IF
        k = k + 1
    LOOP
    cwSetWords$ = t
END FUNCTION

FUNCTION cwValueWords$ (n AS LONG, kind AS LONG, th AS LONG)
    SELECT CASE kind
        CASE 4: cwValueWords$ = cwMonthName$(n, th)
        CASE 5: cwValueWords$ = cwDayName$(n, th)
        CASE ELSE: cwValueWords$ = LTRIM$(STR$(n))
    END SELECT
END FUNCTION

' How many values a set has.
FUNCTION cwHowMany& (set AS STRING)
    DIM k AS LONG, n AS LONG
    FOR k = 1 TO LEN(set)
        IF MID$(set, k, 1) = "1" THEN n = n + 1
    NEXT
    cwHowMany& = n
END FUNCTION

' The step of a set that goes evenly round the clock from 0 (0,15,30,45 is 15);
' 0 when it does not.
FUNCTION cwStep& (set AS STRING)
    DIM n AS LONG, k AS LONG
    cwStep& = 0
    n = cwHowMany(set)
    IF n = 0 THEN EXIT FUNCTION
    IF LEN(set) MOD n <> 0 THEN EXIT FUNCTION
    n = LEN(set) \ n
    FOR k = 1 TO LEN(set) STEP n
        IF MID$(set, k, 1) = "0" THEN EXIT FUNCTION
    NEXT
    cwStep& = n
END FUNCTION

' The times of day of a rule in words. again is -1 for times that go on through
' the day ("every 15 minutes").
FUNCTION cwTimeWords$ (r AS cwRule, th AS LONG, again AS LONG)
    DIM t AS STRING, p AS LONG, h AS LONG, m AS LONG, hours AS STRING, stp AS LONG
    DIM ofHours AS STRING
    again = 0
    IF r.times <> "" THEN
        FOR p = 1 TO LEN(r.times) STEP 9
            t = t + ", " + cwShort$(MID$(r.times, p, 8))
        NEXT
    ELSEIF INSTR(r.secs, "1") = 1 AND cwHowMany(r.secs) = 1 AND cwHowMany(r.mins) * cwHowMany(r.hours) <= 8 THEN
        FOR h = 0 TO 23
            FOR m = 0 TO 59
                IF MID$(r.hours, h + 1, 1) = "1" AND MID$(r.mins, m + 1, 1) = "1" THEN t = t + ", " + cw2$(h) + ":" + cw2$(m)
            NEXT
        NEXT
    END IF
    IF t <> "" THEN cwTimeWords$ = cwSay$(th, "at " + MID$(t, 3), "เวลา " + MID$(t, 3) + " น."): EXIT FUNCTION
    again = -1
    ofHours = cwSay$(th, " of every hour", " ของทุกชั่วโมง")
    IF INSTR(r.hours, "0") THEN
        t = cwSay$(th, "the hours ", "ชั่วโมงที่ "): IF NOT th AND cwHowMany(r.hours) = 1 THEN t = "hour "
        t = t + cwSetWords$(r.hours, 0, 0, th)
        hours = cwSay$(th, " in ", " ใน") + t: ofHours = cwSay$(th, " of ", " ของ") + t
    END IF
    IF INSTR(r.secs, "1") <> 1 OR cwHowMany(r.secs) <> 1 THEN
        stp = cwStep(r.secs)
        IF stp > 0 AND stp < 60 THEN
            t = cwEveryWords$(stp, th)
        ELSE
            t = cwSay$(th, "at second ", "ที่วินาที ") + cwSetWords$(r.secs, 0, 0, th)
        END IF
        IF INSTR(r.mins, "0") THEN t = t + cwSay$(th, " in minute ", " ในนาทีที่ ") + cwSetWords$(r.mins, 0, 0, th)
        cwTimeWords$ = t + hours: EXIT FUNCTION
    END IF
    stp = cwStep(r.mins)
    IF stp > 0 AND stp < 60 THEN
        cwTimeWords$ = cwEveryWords$(stp * 60, th) + hours
    ELSEIF stp = 60 AND cwStep(r.hours) > 0 THEN
        cwTimeWords$ = cwEveryWords$(cwStep(r.hours) * 3600#, th)
    ELSE
        cwTimeWords$ = cwSay$(th, "at minute ", "ที่นาที ") + cwSetWords$(r.mins, 0, 0, th) + ofHours
    END IF
END FUNCTION

' The days of a rule in words; "" for every day.
FUNCTION cwDaysWords$ (r AS cwRule, th AS LONG)
    DIM t AS STRING, p AS LONG, q AS LONG, one AS STRING, n AS LONG, part AS STRING, oj AS STRING
    oj = cwSay$(th, ", or ", " หรือ")
    IF r.yearDays <> "" THEN
        FOR p = 1 TO LEN(r.yearDays) STEP 6
            t = t + ", " + cwDateWords$(MID$(r.yearDays, p, 5), th)
        NEXT
        cwDaysWords$ = cwSay$(th, "every year on ", "ทุกปี วันที่ ") + MID$(t, 3): EXIT FUNCTION
    END IF
    IF NOT r.domAny THEN
        IF INSTR(r.doms, "1") THEN t = oj + cwSay$(th, "day ", "วันที่ ") + cwSetWords$(r.doms, 1, 0, th) + cwSay$(th, " of the month", " ของเดือน")
        p = 1
        DO WHILE p <= LEN(r.domMore)
            q = INSTR(p, r.domMore, " "): one = MID$(r.domMore, p, q - p): p = q + 1
            n = VAL(MID$(one, 2))
            SELECT CASE one
                CASE "F": part = cwSay$(th, "the first working day of the month", "วันทำงานแรกของเดือน")
                CASE "E": part = cwSay$(th, "the last working day of the month", "วันทำงานสุดท้ายของเดือน")
                CASE "LW": part = cwSay$(th, "the last day from Monday to Friday of the month", "วันจันทร์ถึงวันศุกร์วันสุดท้ายของเดือน")
                CASE "L0": part = cwSay$(th, "the last day of the month", "วันสุดท้ายของเดือน")
                CASE ELSE
                    IF LEFT$(one, 1) = "L" THEN
                        part = LTRIM$(STR$(n)) + cwSay$(th, " day", " วันก่อนวันสุดท้ายของเดือน")
                        IF NOT th THEN
                            IF n > 1 THEN part = part + "s"
                            part = part + " before the last day of the month"
                        END IF
                    ELSE
                        part = cwSay$(th, "the day from Monday to Friday nearest to day ", "วันจันทร์ถึงวันศุกร์ที่ใกล้วันที่ ") + LTRIM$(STR$(n))
                        IF th THEN part = part + " ที่สุด"
                    END IF
            END SELECT
            t = t + oj + part
        LOOP
    END IF
    IF NOT r.dowAny THEN
        IF INSTR(r.dows, "1") THEN t = t + oj + cwSetWords$(r.dows, 0, 5, th)
        p = 1
        DO WHILE p <= LEN(r.dowMore)
            q = INSTR(p, r.dowMore, " "): one = MID$(r.dowMore, p, q - p): p = q + 1
            part = cwDayName$(VAL(LEFT$(one, 1)), th)
            n = VAL(MID$(one, 3)): IF n = 0 THEN n = 6
            IF th THEN
                IF n = 6 THEN part = part + "สุดท้ายของเดือน" ELSE part = part + "ที่" + STR$(n) + " ของเดือน"
            ELSE
                part = "the " + cwPick$("first,second,third,fourth,fifth,last", n) + " " + part + " of the month"
            END IF
            t = t + oj + part
        LOOP
    END IF
    t = MID$(t, LEN(oj) + 1)
    IF INSTR(r.mons, "0") THEN
        IF t <> "" THEN t = t + cwSay$(th, " in ", " ใน") ELSE t = cwSay$(th, "every day in ", "ทุกวันใน")
        t = t + cwSay$(th, "", "เดือน") + cwSetWords$(r.mons, 1, 4, th)
    END IF
    cwDaysWords$ = t
END FUNCTION

' A rule that was read in words.
FUNCTION cwRuleWords$ (r AS cwRule, th AS LONG)
    DIM t AS STRING, days AS STRING, sep AS STRING, again AS LONG, p AS LONG, one AS STRING, z AS LONG
    sep = cwSay$(th, ", ", " ")
    SELECT CASE r.kind
        CASE 0: t = cwSay$(th, "only when the program says so", "เมื่อโปรแกรมสั่งเท่านั้น")
        CASE 1: t = cwEveryWords$(r.span, th)
        CASE 3
            IF r.clockOnly THEN
                one = cwShort$(cwClockText$(r.onceAt))
                t = cwSay$(th, "once, the next time it is " + one, "ครั้งเดียว เมื่อถึงเวลา " + one + " น. ครั้งถัดไป")
            ELSE
                t = cwSay$(th, "once, ", "ครั้งเดียว วันที่ ") + cwMomentWords$(r.onceAt, th)
            END IF
        CASE 4: t = cwSay$(th, "once, after ", "ครั้งเดียว อีก ") + cwSpanWords$(r.span, th)
        CASE ELSE
            t = cwTimeWords$(r, th, again)
            days = cwDaysWords$(r, th)
            IF days = "" AND NOT again AND NOT r.onWork AND r.onDays = "" THEN days = cwSay$(th, "every day", "ทุกวัน")
            IF days <> "" THEN t = t + sep + days
    END SELECT
    IF r.onWork THEN t = t + sep + cwSay$(th, "on working days", "ในวันทำงาน")
    IF r.onDays <> "" THEN t = t + sep + cwSay$(th, "on ", "เฉพาะ") + cwSetWords$(r.onDays, 0, 5, th)
    IF r.hasBetween THEN
        t = t + sep + cwSay$(th, "between ", "ระหว่าง ") + cwShort$(cwClockText$(r.openAt)) + cwSay$(th, " and ", " ถึง ") + cwShort$(cwClockText$(r.closeAt)) + cwSay$(th, "", " น.")
    END IF
    one = ""
    FOR p = 1 TO LEN(r.noTimes) STEP 18
        one = one + ", " + cwShort$(MID$(r.noTimes, p, 8)) + cwSay$(th, " to ", " ถึง ") + cwShort$(MID$(r.noTimes, p + 9, 8)) + cwSay$(th, "", " น.")
    NEXT
    IF r.noDays <> "" THEN one = one + ", " + cwSetWords$(r.noDays, 0, 5, th)
    p = 1
    DO WHILE p <= LEN(r.noDates)
        z = INSTR(p, r.noDates, " ")
        one = one + ", " + cwDateWords$(MID$(r.noDates, p, z - p), th): p = z + 1
    LOOP
    IF r.noHolidays THEN one = one + ", " + cwSay$(th, "holidays", "วันหยุด")
    IF one <> "" THEN t = t + sep + cwSay$(th, "except ", "ยกเว้น ") + MID$(one, 3)
    IF r.hasFrom THEN t = t + sep + cwSay$(th, "from ", "ตั้งแต่วันที่ ") + cwMomentWords$(r.fromAt, th)
    IF r.hasUntil THEN
        IF r.untilAt - INT(r.untilAt / 86400#) * 86400# = 86399 THEN one = cwDateWords$(ClockText$(r.untilAt, "date"), th) ELSE one = cwMomentWords$(r.untilAt, th)
        t = t + sep + cwSay$(th, "until ", "จนถึงวันที่ ") + one
    END IF
    IF r.maxRuns THEN
        t = t + sep + cwSay$(th, "at most ", "ไม่เกิน") + cwSay$(th, LTRIM$(STR$(r.maxRuns)), STR$(r.maxRuns)) + cwSay$(th, " time", " ครั้ง")
        IF NOT th AND r.maxRuns > 1 THEN t = t + "s"
    END IF
    IF r.later > 0 THEN t = t + sep + cwSay$(th, "up to ", "ช้าลงแบบสุ่มไม่เกิน ") + cwSpanWords$(r.later, th) + cwSay$(th, " later by chance", "")
    IF r.hasZone THEN
        z = ABS(r.zone): one = "+": IF r.zone < 0 THEN one = "-"
        t = t + sep + cwSay$(th, "in the time of UTC", "ตามเวลา UTC")
        IF z THEN t = t + one + LEFT$(cwClockText$(z), 5)
    END IF
    cwRuleWords$ = t
END FUNCTION
