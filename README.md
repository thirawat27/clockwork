# clockwork

Jobs that run on a schedule for [QBNex](https://github.com/thirawat27/QBNex), as plain BASIC
statements: intervals, times of day, weekdays, cron lines and one-time jobs. Written entirely in
QBNex BASIC: no native library, the same on Windows, Linux and macOS. Thai dates and names come from
[siamtext](https://github.com/thirawat27/siamtext), which `qbit` installs with it.

[ภาษาไทย](README.th.md)

```basic
'$IMPORT:'clockwork'
$CONSOLE:ONLY

Job "water", "every 30m"
Job "report", "daily 09:00"
Job "standup", "mon-fri 08:30"
Job "backup", "cron 0 */6 * * *"

DO WHILE ClockWait
    IF Due("water") THEN PRINT "Drink some water."
    IF Due("report") THEN MakeReport
LOOP
```

`ClockWait` sleeps until the next job is due. The loop runs once for every job that is due, and
`Due` says which one it is. There are no callbacks, no threads and nothing to set up.

## Install

```sh
qbit install clockwork          # from the registry
qbit install ./clockwork        # or from a copy of this repository
```

## Showcase

[`week`](examples/week.bas) runs a week of a shop in a second, on a clock of its own (the middle of the week
is left out here):

```text
2026-12-14 08:00:00  open
2026-12-14 10:00:00  stock
2026-12-14 15:00:00  stock
2026-12-14 20:00:00  close
2026-12-14 23:30:00  backup
...
2026-12-19 23:30:00  backup
2026-12-20 18:00:00  accounts

The shop opened 6 times; the stock was counted 12 times.
```

## Examples

| | |
|---|---|
| [reminders](examples/reminders.bas) | water every 30 minutes, a stretch every hour on working days, lunch at noon |
| [week](examples/week.bas) | a week of a shop in a second, on a clock of the program's own |
| [backup](examples/backup.bas) | copies a file every night, with the date in its name, and keeps a log |
| [office](examples/office.bas) | working days and holidays, a job that fails and is tried again, a job after another, the history, and Telegram messages in record mode (with telegram and siamtext) |
| [status](examples/status.bas) | a web page with the jobs, to pause them or run them now, kept over a restart (with webnest) |
| [when](examples/when.bas) | type a rule: it says it in words, with the next five times |

## Rules

| `Job name$, rule$` | |
|---|---|
| `"every 30s"`, `"every 5m"`, `"every 2h"`, `"every 1d"`, `"every 1.5h"` | from now, again and again |
| `"daily 09:00"`, `"daily 09:00,18:30"` | every day at that time, or several |
| `"mon-fri 08:30"`, `"sat,sun 10:00"`, `"mon 07:00"` | on those days |
| `"workdays 08:30"` | Monday to Friday, but not on a `ClockHoliday` |
| `"monthly 1,15 09:00"`, `"monthly last 18:00"` | days of the month, the last day |
| `"monthly first mon 09:00"`, `"monthly last workday 17:00"` | the first Monday, the last working day |
| `"yearly 12-31 23:59"` | a day of every year |
| `"cron 0 */6 * * *"`, `"@hourly"` | a cron line: minute, hour, day, month, weekday; or its name |
| `"once 2026-12-31 23:59"` | one time, at that moment |
| `"once 18:30"` | one time, when the clock says so next |
| `"in 90s"`, `"in 1h30m"` | one time, that long from now |

A rule that repeats can be limited, with one or more of these after it:

```basic
Job "check", "every 15m on mon-fri between 09:00 and 17:00 except 12:00-13:00"
Job "news", "daily 07:00 except sun,12-25,holidays from 2027-01-01 until 2027-06-30"
Job "trial", "every 1h max 10"
Job "fetch", "daily 02:00 random 10m zone +09:00"
```

Cron lines take `*`, numbers, ranges `1-5`, lists `1,15`, steps `*/15` and `0-30/10`, and the
names `jan`...`dec` and `sun`...`sat` (7 is Sunday too), also `L`, `15W`, `friL` and `fri#2`, and a
field for the seconds in front. When both the day and the weekday are
given, either one is enough, as in cron: `cron 0 8 13 * fri` is 08:00 on the 13th and on Fridays.

A rule that is not right stops the program with a message that says why. To check rules that
users type, `JobRuleValid(rule$)` and `JobRuleError` say it without stopping, and `JobRuleNext(rule$, n)` gives its next
times. With `'$IMPORT:'clockwork_words'`, `JobRuleText(rule$)` says a rule in words (`JobRuleText(rule$, "th")`
in Thai).

Calling `Job` again with the same name changes the rule of that job. For reminders that users make,
`JobAdd(name$, rule$, text$)` gives 0 in place of stopping, and `JobText(DueJob)` is the text of the
job that is due.

## The loop

| | |
|---|---|
| `DO WHILE ClockWait` ... `LOOP` | one turn for every job that is due; ends after `ClockStop`, or when no job will be due again |
| `ClockPoll` | -1 when a job is due now, else 0 at once: for a loop that does other things too |
| `Due(name$)` | -1 when that job is the one due in this turn |
| `DueJob` | the name of the job due in this turn |
| `ClockStop` | `ClockWait` gives 0 from now on |

When jobs are due at the same moment, they come one turn each, in the order they were added. A
computer that slept or was busy does not make up the runs it missed: the job runs once, and then
on its rule again.

### Failures, other jobs, a restart

```basic
'$IMPORT:'clockwork_files'                  ' clockwork, and JobSave and JobLoad
Job "report", "monthly last workday 17:00"
JobRetry "report", 3, "10m"                 ' after JobFail: in 10, 20 and 40 minutes
JobAfter "tell", "report"                   ' when the report is done
x = JobLoad("jobs.txt")                     ' goes on from the last time

DO WHILE ClockWait
    IF Due("report") THEN
        IF NOT MakeReport THEN JobFail "no paper"
    END IF
    IF Due("tell") THEN TellEveryone
    JobDone
    x = JobSave("jobs.txt")
LOOP
```

| | |
|---|---|
| `JobDone [note$]`, `JobFail [note$]` | how the run of this turn went |
| `JobRetry name$, times, wait$` | tries again after `JobFail`, and waits longer each time |
| `JobAfter name$, first$` | due when the job `first$` is done, or failed (`"failed"`) |
| `JobMissed name$, policy$` | runs missed while the computer slept: `"once"`, `"skip"` or `"all"` |
| `JobPriority name$, n` | who comes first when several are due |
| `JobLimit name$, late$, took$`, `JobWarning` | a warning when a job is late, slow or still busy |
| `JobTag name$, tags$`, `JobPauseTag tag$`, `JobResumeTag tag$` | many jobs at once |
| `JobResult(name$)`, `JobHistory(n)` | how the last run went; the last 200 runs |
| `JobSave(file$)`, `JobLoad(file$)` | (`clockwork_files`) keep the jobs, their next runs and the history over a restart |

### With a window or a server

```basic
DO WHILE FormOpen                     ' formkit
    IF ClockPoll THEN
        IF Due("save") THEN SaveAll
    END IF
    ...
LOOP
```

## Jobs

| | |
|---|---|
| `NextRun(name$)` | `"2026-12-14 09:00:00"`; `""` when never. `NextRun(name$, 2)` is the run after that |
| `SecondsToRun(name$)` | seconds until it is due; -1 when never |
| `LastRun(name$)` | when it was last due |
| `JobRuns(name$)` | how many times it was due |
| `JobPause name$`, `JobResume name$` | stop and start it; runs it missed are not made up |
| `JobRunNow name$` | due in the next turn |
| `JobRemove name$`, `JobExists(name$)` | |
| `JobCount`, `JobName(n)` | every job, 1 to `JobCount` |

## Time

Times are the local time of the computer, through midnight and summer time too. `ClockNow` is the time now as seconds since
2000-01-01 00:00, `ClockText(seconds)` writes it as `2026-12-14 09:00:00` (`ClockText` alone: now;
`ClockText(seconds, "time")`: `09:00`; `"date"`: `2026-12-14`), and
`ClockSeconds("2026-12-14 09:00")` reads it back.

```basic
t# = ClockSeconds("2026-01-31")
PRINT ClockText(ClockAdd(t#, 1, "months"), "date")            ' 2026-02-28
PRINT ClockDiff(ClockNow, ClockSeconds("2027-01-01"), "days")  ' days left
PRINT ClockPart(ClockNow, "week"); ClockText(ClockNow, "long")
PRINT ClockText(ClockToZone(ClockNow, "+09:00"), "time")       ' in Tokyo

ClockWatch "work"                                             ' a stopwatch
PRINT ClockSpanText(ClockElapsed("work"))                     ' 12 minutes 5 seconds
ClockCountdown "tea", "4m"                                    ' and a countdown
PRINT ClockLeft("tea")

ClockHoliday "2026-04-13", "Songkran"                         ' or ClockHolidayLoad(file$) of clockwork_files
```

## Tests and demos: a clock of your own

```basic
ClockSetTime "2026-12-14 07:00"     ' a Monday morning
Job "open", "mon-sat 08:00"
DO WHILE ClockWait                  ' jumps to 08:00 at once, without waiting
    ...
LOOP
```

With `ClockSetTime`, `ClockWait` moves the clock to the next job instead of sleeping, so a week
of jobs runs in a moment. `ClockAdvance seconds` moves it by hand, and `ClockSetTime ""` goes back
to the real clock. This package's own tests run that way.

## Limits

- A program can have up to 4096 jobs, 1000 holidays and 64 stopwatches; the history keeps the last 200 runs.
- Jobs run one after the other in the loop of the program, and only while the program runs. A job that
  takes long holds up the others (`JobLimit` tells you).
- `ClockWait` wakes up about 5 milliseconds after the time of a job, or later when the computer is busy. It
  is not for exact timing below that.
- Time zones are fixed distances from UTC (`+07:00`), without names and without summer time.
- A rule is looked up at most 30 years ahead.

[docs/reference.md](docs/reference.md) has every statement and function.

## License

MIT
