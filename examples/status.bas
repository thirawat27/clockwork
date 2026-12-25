' A page with the jobs of a program: when each is due next, how it went, and
' buttons to pause it or run it now. The jobs go on in the same loop, and
' jobs.txt keeps them over a restart.
'   qbit install clockwork webnest
'   qb run examples/status.bas     then open http://localhost:8080/
'$IMPORT:'clockwork_files'
'$IMPORT:'clockwork_words'
'$IMPORT:'webnest'
$CONSOLE:ONLY
CONST jobsFile = "jobs.txt"

Job "ping", "every 20s"
Job "report", "mon-fri 09:00"
Job "cleanup", "monthly first sun 03:00"
loaded = JobLoad(jobsFile)

Web 8080
PRINT "http://localhost:8080/   Ctrl+C to stop."
DO
    IF WebWait(0.2) THEN ' the next request; after 0.2 seconds without one the jobs get their turn
        IF Route("GET", "/") THEN ReplyPage "Jobs", Page$, "td,th{padding:.4rem .8rem;text-align:left}form{display:inline}"
        IF Route("POST", "/run") THEN JobRunNow FormField("job"): Redirect "/"
        IF Route("POST", "/pause") THEN
            IF JobPaused(FormField("job")) THEN JobResume FormField("job") ELSE JobPause FormField("job")
            Redirect "/"
        END IF
    ELSEIF ClockPoll THEN
        ' here the program does the work of the job that is due
        JobDone "done by the example"
        IF NOT JobSave(jobsFile) THEN PRINT JobFileError
    END IF
LOOP

FUNCTION Page$
    DIM s AS STRING, i AS LONG, n AS STRING
    s = "<h1>Jobs</h1><table><tr><th>Job</th><th>When</th><th>Next</th><th>Runs</th><th>Last</th><th></th></tr>"
    FOR i = 1 TO JobCount
        n = JobName(i)
        s = s + "<tr><td>" + HtmlText(n) + "</td><td>" + HtmlText(JobRuleText(JobRule(n))) + "</td><td>" + NextRun(n) + "</td><td>" + STR$(JobRuns(n)) + "</td><td>" + JobResult(n) + "</td><td>"
        s = s + Knob$("/run", n, "Run now")
        IF JobPaused(n) THEN s = s + Knob$("/pause", n, "Resume") ELSE s = s + Knob$("/pause", n, "Pause")
        s = s + "</td></tr>"
    NEXT
    s = s + "</table><h2>History</h2><ul>"
    FOR i = 1 TO JobHistoryCount
        IF i > 20 THEN EXIT FOR
        s = s + "<li>" + HtmlText(JobHistory(i)) + "</li>"
    NEXT
    Page$ = s + "</ul>"
END FUNCTION

FUNCTION Knob$ (address AS STRING, n AS STRING, text AS STRING)
    Knob$ = "<form method='post' action='" + address + "'><input type='hidden' name='job' value='" + HtmlText(n) + "'><button>" + text + "</button></form> "
END FUNCTION
