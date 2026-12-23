# clockwork

Jobs that run on a schedule for [QBNex](https://github.com/thirawat27/QBNex), as plain BASIC
statements: intervals, times of day, weekdays, cron lines and one-time jobs. Written entirely in
QBNex BASIC: one file, no native library, the same on Windows, Linux and macOS.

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

## Rules

| `Job name$, rule$` | |
|---|---|
| `"every 30s"`, `"every 5m"`, `"every 2h"`, `"every 1d"`, `"every 1.5h"` | from now, again and again |
| `"daily 09:00"` | every day at that time |
| `"mon-fri 08:30"`, `"sat,sun 10:00"`, `"mon 07:00"` | on those days |
| `"cron 0 */6 * * *"` | a cron line: minute, hour, day, month, weekday |
| `"once 2026-12-31 23:59"` | one time, at that moment |
| `"in 90s"` | one time, that long from now |

Cron lines take `*`, numbers, ranges `1-5`, lists `1,15`, steps `*/15` and `0-30/10`, and the
names `jan`...`dec` and `sun`...`sat` (7 is Sunday too). When both the day and the weekday are
given, either one is enough, as in cron: `cron 0 8 13 * fri` is 08:00 on the 13th and on Fridays.

A rule that is not right stops the program with a message that says why. To check rules that
users type, `JobRuleValid(rule$)` and `JobRuleError` say it without stopping.

Calling `Job` again with the same name changes the rule of that job.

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

With a window or a server:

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
| `NextRun(name$)` | `"2026-12-14 09:00:00"`; `""` when never |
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

[docs/reference.md](docs/reference.md) has every statement and function.

## License

MIT
