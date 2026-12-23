# Reference

Every statement and function of clockwork. `[...]` may be left out. Names that start with `cw`
are the module's own and may change.

## Jobs

| | |
|---|---|
| `Job name$, rule$` | adds a job, or changes the rule of the job with that name. A rule that is not right ends the program with a message and exit code 1. Up to 64 jobs |
| `JobRuleValid(rule$)` | -1 when `Job` would take the rule; it adds nothing |
| `JobRuleError` | why the last rule was not right, `""` when it was |
| `JobRemove name$` | |
| `JobPause name$` | not due until `JobResume` |
| `JobResume name$` | due again on its rule, counted from now (an `in 10m` job in 10 minutes). A `once` job whose time went by in the pause is due at once |
| `JobRunNow name$` | due in the next turn of the loop. A one-time job is done after that; a paused job stays paused |
| `JobExists(name$)` | -1 or 0 |
| `JobRuns(name$)` | how many times it was due |
| `NextRun(name$)` | `YYYY-MM-DD HH:MM:SS`; `""` when it is paused, done or not there |
| `SecondsToRun(name$)` | seconds until it is due, 0 when it is due now, -1 when never |
| `LastRun(name$)` | when it was last due; `""` before that |
| `JobCount`, `JobName(n)` | the jobs in the order they were added |

## Rules

Letters may be in any case. Extra spaces are allowed.

| rule | when |
|---|---|
| `every N` + `s`, `m`, `h` or `d` | N seconds, minutes, hours or days after it was added, and after every run. N may have decimals |
| `daily HH:MM` | every day |
| `DAYS HH:MM` | DAYS is a cron weekday field: `mon-fri`, `sat,sun`, `mon`, `1-5` |
| `cron M H D MON W` | the first whole minute that matches |
| `once YYYY-MM-DD HH:MM[:SS]` | once; a time that has passed is due at once. `at` is the same as `once` |
| `in N` + `s`, `m`, `h` or `d` | once, N after it was added |

Cron fields: minute 0-59, hour 0-23, day 1-31, month 1-12 or `jan`-`dec`, weekday 0-7 or
`sun`-`sat` (0 and 7 are Sunday). Each field is `*` or a list of `a`, `a-b`, `*/n`, `a-b/n`,
`a/n` (from `a` to the end). When day and weekday are both given (not `*`), a minute matches
when either one does. clockwork looks up to five years ahead; a line that never matches (such as
`0 0 31 2 *`) is never due.

## The loop

| | |
|---|---|
| `ClockWait` | -1 when a job is due (it sleeps until then, at most a second at a time); 0 after `ClockStop` or when no job will be due again |
| `ClockPoll` | -1 when a job is due now, else 0 at once |
| `Due(name$)` | -1 when that job is due in this turn |
| `DueJob` | the name of the job due in this turn; `""` when none |
| `ClockStop` | `ClockWait` and `ClockPoll` give 0 from now on |

Each turn has one job. When several are due, the one with the earliest time comes first; at the
same time, the one added first. After a turn, an interval job is due again `N` after that turn,
and a cron job at the next matching minute after it: runs missed while the computer slept are not
made up.

When the clock of the computer goes back (the end of summer time, or a clock that was set),
`every` and `in` jobs keep the time they had left, and cron lines with `*` as the hour go on in the
new time. Jobs at fixed hours keep their next run when it went back by up to 3 hours, so
`daily 01:30` does not run twice in that night; after more than that they are looked up again. When
it goes forward, a job whose time was skipped is due at once.

## Time

| | |
|---|---|
| `ClockNow` | seconds since 2000-01-01 00:00 local time, with milliseconds. It follows `DATE$` and `TIME$`: midnight, summer time and a clock that is set (also with `TIME$ =` in the program) |
| `ClockText([seconds#[, part$]])` | `YYYY-MM-DD HH:MM:SS`; with `part$` `"date"` only `YYYY-MM-DD`, with `"time"` only `HH:MM`. Without `seconds#`: now |
| `ClockSeconds(text$)` | reads `YYYY-MM-DD`, `YYYY-MM-DD HH:MM` or `YYYY-MM-DD HH:MM:SS` (`T` in place of the space too); -1 when it is not a date. Times before 2000 are below 0, so -1 is also 1999-12-31 23:59:59 |
| `ClockSetTime when$` | a clock of the program's own that starts at `when$`; `ClockWait` jumps to the next job instead of sleeping. The jobs that repeat are counted again from that time, and an `in` job keeps the time it still has to wait. From the year 2000 on. `ClockSetTime ""` goes back to the real clock, and the jobs that repeat are counted again from now |
| `ClockAdvance seconds#` | moves the program's own clock |
