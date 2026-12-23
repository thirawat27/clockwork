' An "in" job keeps the time it still has to wait when the clock of the program
' changes and when it is paused; years below 1000 have four digits.
'$IMPORT:'clockwork'
$CONSOLE:ONLY
ClockSetTime "2030-01-01 08:00"
Job "soon", "in 10m"
Job "day", "once 2030-01-02 00:00"
ClockAdvance 60
ClockSetTime "2026-12-14 09:00"
PRINT "another clock: "; NextRun("soon"); SecondsToRun("soon")
ClockSetTime ""
s# = SecondsToRun("soon")
PRINT "the real clock: "; s# > 530 AND s# <= 540
ClockSetTime "2026-12-14 09:00"
s# = SecondsToRun("soon")
PRINT "back again: "; s# > 530 AND s# <= 540; NextRun("day")

Job "pause", "in 10m"
JobPause "pause"
ClockAdvance 3600
JobResume "pause"
PRINT "after a pause: "; NextRun("pause")
JobRunNow "pause"
DO WHILE ClockPoll: LOOP
JobPause "pause": JobResume "pause"
PRINT "done stays done: ["; NextRun("pause"); "]"

t$ = ClockText(ClockSeconds("0999-01-02 03:04:05"))
PRINT t$; ClockSeconds(t$) = ClockSeconds("0999-01-02 03:04:05")
q# = ClockSeconds("2026-12-14 09:05:30")
PRINT ClockText(q#, "date"); "|"; ClockText(q#, "Time"); "|"; ClockText(q#, ""); "|"; ClockText(-1)
ClockSetTime "2026-12-14 09:05:30"
PRINT "now: "; ClockText; "|"; ClockText$
SYSTEM
