# Reference

Every statement and function of clockwork. `[...]` may be left out. Names that start with `cw`
are the module's own and may change.

Three modules, so that a program only compiles what it uses:

| import | |
|---|---|
| `'$IMPORT:'clockwork'` | everything but the names below |
| `'$IMPORT:'clockwork_files'` | and `JobSave`, `JobLoad`, `ClockHolidayLoad`, `JobFileError` |
| `'$IMPORT:'clockwork_words'` | and `JobRuleText` |

The last two bring `clockwork` with them, and a program may import both.

## Jobs

| | |
|---|---|
| `Job name$, rule$[, text$]` | adds a job, or changes the rule of the job with that name. `text$` is for `JobText`; without it the job keeps the text it had. A rule that is not right ends the program with a message and exit code 1. Up to 4096 jobs |
| `JobAdd(name$, rule$[, text$])` | the same for names and rules that users type: -1, or 0 when the rule is not right or there are too many jobs (`JobRuleError` says why); then nothing is changed |
| `JobText(name$)` | the text that was given with the job |
| `JobRuleValid(rule$)` | -1 when `Job` would take the rule; it adds nothing |
| `JobRuleError` | why the last rule was not right, `""` when it was |
| `JobRemove name$` | |
| `JobPause name$` | not due until `JobResume` |
| `JobResume name$` | due again on its rule, counted from now (an `in 10m` job in 10 minutes). A `once` job whose time went by in the pause is due at once |
| `JobRunNow name$` | due in the next turn of the loop. A one-time job is done after that; a paused job stays paused |
| `JobExists(name$)` | -1 or 0 |
| `JobRuns(name$)` | how many times it was due |
| `NextRun(name$[, n])` | `YYYY-MM-DD HH:MM:SS`; `""` when it is paused, done or not there. `n` 2 is the run after that, up to 1000 (without random delays) |
| `SecondsToRun(name$)` | seconds until it is due, 0 when it is due now, -1 when never |
| `LastRun(name$)` | when it was last due; `""` before that |
| `JobRule(name$)` | its rule, in small letters |
| `JobPaused(name$)` | -1 or 0 |
| `JobCount`, `JobName(n)` | the jobs in the order they were added |

## Rules

Letters may be in any case. Extra spaces are allowed.

| rule | when |
|---|---|
| `every SPAN` | that long after it was added, and after every run. With `from`: at that time and every SPAN from there |
| `daily TIMES` | every day |
| `DAYS TIMES` | DAYS is a cron weekday field: `mon-fri`, `sat,sun`, `mon`, `1-5`, `fri-mon` |
| `workdays TIMES` | Monday to Friday, not on a `ClockHoliday` |
| `monthly 1,15,last TIMES` | days of the month; a month without that day (31) has no run, `last` is always there |
| `monthly first mon TIMES` | `first` to `fifth` (`1st` to `5th`) or `last` with a weekday; `first workday` and `last workday` go by the holidays too |
| `yearly 12-31,04-13 TIMES` | days of the year; `02-29` only in leap years |
| `cron M H D MON W` | the first whole minute that matches |
| `cron S M H D MON W` | with the seconds first |
| `@hourly`, `@daily` (`@midnight`), `@weekly`, `@monthly`, `@yearly` (`@annually`) | the cron lines `0 * * * *`, `0 0 * * *`, `0 0 * * 0`, `0 0 1 * *`, `0 0 1 1 *`; also after `cron` |
| `once YYYY-MM-DD HH:MM[:SS]` | once; a time that has passed is due at once. `at` is the same as `once` |
| `once HH:MM[:SS]` | once, the next time the clock says so |
| `in SPAN` | once, that long after it was added |
| `manual` | only with `JobRunNow` or `JobAfter` |

SPAN is a number with `s`, `m`, `h` or `d`, or several: `90s`, `1.5h`, `1h30m`; up to 100 years.
TIMES is `HH:MM` or `HH:MM:SS`, or several with commas: `09:00,12:30,18:00`. A rule has at most 4000
letters.

After a rule that repeats, in any order:

| | |
|---|---|
| `on DAYS`, `on workdays` | only on those days |
| `between 09:00 and 17:00` | only then, both ends too; `between 22:00 and 04:00` goes over midnight |
| `except LIST` | not then. LIST has times `12:00-13:00` (13:00 itself is allowed again), weekdays `sat,sun`, dates `2026-12-25`, days of every year `12-31` and `holidays`, with commas |
| `from DATE`, `until DATE` | `2026-12-14` or `2026-12-14 09:00`. `until` a date without a time takes in that whole day |
| `max N` | at most N runs (other tries after `JobFail` do not count) |
| `random SPAN` | each run up to SPAN later, by chance; for `in` and `once` too |
| `zone +07:00`, `zone utc` | the times of the rule are in that zone; for `once` too. Zones are fixed distances from UTC, without names and summer time |

An `every` job whose time is not allowed is due at the first moment that is: `every 45m between
09:00 and 17:00` begins at 09:00 each day. With `from` it keeps to its steps. Days are days of the
calendar: `on fri between 22:00 and 02:00` is early Friday and late Friday.

Cron fields: second 0-59, minute 0-59, hour 0-23, day 1-31, month 1-12 or `jan`-`dec`, weekday 0-7
or `sun`-`sat` (0 and 7 are Sunday). Each field is `*` or a list of `a`, `a-b`, `*/n`, `a-b/n`,
`a/n` (from `a` to the end). When day and weekday are both given (not `*`), a minute matches
when either one does.

The day field also takes `L` (the last day of the month), `L-3` (three days before it), `15W` (the day
from Monday to Friday nearest to the 15th, in the same month) and `LW` (the last day from Monday to
Friday). The weekday field also takes `friL` or `5L` (the last Friday of the month) and `fri#2` or `5#2`
(the second Friday). `?` is the same as `*` in both.

clockwork looks up to 30 years ahead; a line that never matches (such as `0 0 31 2 *`) is never due.

| | |
|---|---|
| `JobRuleText(rule$[, lang$])` | (`clockwork_words`) the rule in words, `lang$` `"en"` or `"th"`; `""` when it is not right |
| `JobRuleNext(rule$[, n[, when$]])` | time `n` (1 to 1000) of a rule that is not a job, counted from `when$` (`"2026-12-14 08:00"`, from the year 2000 on) or from now; `""` when never |

## The loop

| | |
|---|---|
| `ClockWait` | -1 when a job is due (it sleeps until then, at most a second at a time); 0 after `ClockStop` or when no job will be due again |
| `ClockPoll` | -1 when a job is due now, else 0 at once |
| `Due(name$)` | -1 when that job is due in this turn |
| `DueJob` | the name of the job due in this turn; `""` when none |
| `ClockStop` | `ClockWait` and `ClockPoll` give 0 from now on |

Each turn has one job. When several are due, the one with the earliest time comes first; at the
same time, the one added first (`JobPriority` comes before both). After a turn, an interval job is due again `N` after that turn,
and a cron job at the next matching minute after it: runs missed while the computer slept are not
made up, unless `JobMissed` says so.

When the clock of the computer goes back (the end of summer time, or a clock that was set),
`every` and `in` jobs keep the time they had left, and cron lines with `*` as the hour go on in the
new time. Jobs at fixed hours keep their next run when it went back by up to 3 hours, so
`daily 01:30` does not run twice in that night; after more than that they are looked up again. When
it goes forward, a job whose time was skipped is due at once. A rule with a `zone` goes by UTC, so
nothing changes for it.

## How jobs are run

Except for the two with a tag, these stop the program with a message when there is no job with that
name. Calling `Job` again keeps the settings.

| | |
|---|---|
| `JobPriority name$, n` | of the jobs that are due, the highest `n` comes first; 0 at the start |
| `JobRetry name$, times, wait$[, factor#]` | after `JobFail` it is tried again, up to `times` times (0 to 1000): after `wait$` (`"30s"`), then `factor#` times as long each time (2; from 1 to 100), at most a day. When the next run of the rule comes before that, the run of the rule is the next one |
| `JobMissed name$, policy$[, limit$]` | runs that were missed: `"once"` makes them up with one run (every job at the start), `"skip"` leaves them out, `"all"` makes up each one. Runs later than `limit$` (`"10m"`) are left out; without it 1 minute for `"skip"`, none for the others. An `every` job with `"all"` keeps its steps |
| `JobAfter name$, first$[, when$]` | due each time the job `first$` is done: `when$` `"ok"`, `"failed"` (after the last try) or `"any"`. Adds the job with the rule `manual` when it is not there; a job that is there keeps its rule too. It is not due while paused. `first$` `""` ends it. Jobs cannot wait for each other in a circle |
| `JobLimit name$, late$[, took$]` | gives a `JobWarning` when it starts later than `late$`, takes longer than `took$`, or is still busy when its next run is due. `""` is no limit |
| `JobWarning` | the oldest warning not read yet (the last 50 are kept), `""` when none |
| `JobTag name$, tags$` | gives it tags (`"mail,night"`) in place of those it had |
| `JobTags(name$)`, `JobHasTag(name$, tag$)` | its tags; -1 or 0 |
| `JobPauseTag tag$`, `JobResumeTag tag$` | `JobPause` and `JobResume` for every job with the tag |

## How the runs went

| | |
|---|---|
| `JobDone [note$]` | the job of this turn is done. A turn without `JobDone` or `JobFail` is done when the next one begins. In front of an `ELSE` on the same line it needs its note: `JobDone ""` |
| `JobFail [note$]` | the job of this turn failed |
| `JobResult(name$)` | the last run: `"ok"`, `"failed"`, `"missed"`, `"running"` (in its turn) or `""` |
| `JobNote(name$)` | its note, on one line of at most 500 bytes |
| `JobTry(name$)` | 1, or 2 and more when it is tried again; 0 before the first run |
| `JobTook(name$)`, `JobLate(name$)` | seconds the last run took; seconds it began after its time |
| `JobFails(name$)` | how many runs failed, each try counted |
| `JobHistoryCount([name$])` | how many runs the history has, of all jobs or of one. It keeps the last 200 |
| `JobHistory(n[, name$[, part$]])` | run `n`, 1 is the newest: `2026-12-14 09:00:00  report  failed  no paper`. `part$`: `"time"`, `"job"`, `"result"`, `"took"`, `"late"` or `"note"`. Runs left out together because they were too late are one line, `missed` |

## Over a restart

These need `'$IMPORT:'clockwork_files'`.

| | |
|---|---|
| `JobSave(file$)` | writes the jobs, how they stand and the history to a text file: -1, or 0 when it cannot |
| `JobLoad(file$)` | reads it, after the `Job` lines of the program: -1, or 0 when there is no such file or it is not right; then nothing is changed |
| `JobFileError` | why `JobSave`, `JobLoad` or `ClockHolidayLoad` gave 0 |

A job of the program with the same name and rule goes on as it stood: next run, number of runs,
results, paused or not, another try that waits. Its settings (`JobRetry`, `JobTag`, ...) are those of
the program. Runs that were missed meanwhile are due, as `JobMissed` says. When the rule is another
one now, only the last run, the numbers of runs and failures and the result are taken. Jobs that only
the file has are added, with their settings. The history is that of the file. Holidays, `ClockZone`
and stopwatches are not in it.

Call `JobDone` before `JobSave` in the turn of a job: a result `running` after `JobLoad` is a job in
whose turn the program ended.

## Holidays

| | |
|---|---|
| `ClockHoliday date$[, name$]` | a day for `workdays` and `except holidays`: `"2026-04-13"`, or `"12-31"` for every year. Up to 1000 |
| `ClockHolidayLoad(file$)` | (`clockwork_files`) adds those of a text file, one on a line: `2026-04-13 Songkran`. Empty lines and lines that begin with `#` are left out. -1, or 0 (`JobFileError`) when a line is not right; then none is added |
| `ClockHolidayClear` | forgets them |
| `ClockIsHoliday([seconds#])`, `ClockHolidayName([seconds#])` | for the day of that time, or today |
| `ClockIsWorkday([seconds#])` | -1 from Monday to Friday when it is no holiday |

## Time

| | |
|---|---|
| `ClockNow` | seconds since 2000-01-01 00:00 local time, with milliseconds. It follows `DATE$` and `TIME$`: midnight, summer time and a clock that is set (also with `TIME$ =` in the program) |
| `ClockText([seconds#[, part$]])` | `YYYY-MM-DD HH:MM:SS`; with `part$` `"date"` only `YYYY-MM-DD`, with `"time"` only `HH:MM`, `"long"` `Monday 14 December 2026`, `"thai"` `วันจันทร์ที่ 14 ธันวาคม พ.ศ. 2569` (`ThaiDate` of siamtext), `"week"` the ISO week `2026-W51-1`. Without `seconds#`: now |
| `ClockSeconds(text$)` | reads `YYYY-MM-DD`, `YYYY-MM-DD HH:MM` or `YYYY-MM-DD HH:MM:SS` (`T` in place of the space too); -1 when it is not a date. Times before 2000 are below 0, so -1 is also 1999-12-31 23:59:59 |
| `ClockSetTime when$` | a clock of the program's own that starts at `when$`; `ClockWait` jumps to the next job instead of sleeping. The jobs that repeat are counted again from that time, and an `in` job keeps the time it still has to wait. From the year 2000 on. `ClockSetTime ""` goes back to the real clock, and the jobs that repeat are counted again from now |
| `ClockAdvance seconds#` | moves the program's own clock |
| `ClockZone zone$` | how far local time is ahead of UTC (`"+07:00"`, `"utc"`), for rules with a `zone` and the two below. `""`: the zone of the computer, as at the start |
| `ClockToZone(seconds#, zone$)`, `ClockFromZone(seconds#, zone$)` | a local time as the time in a zone, and back |

## Dates and lengths of time

| | |
|---|---|
| `ClockAdd(seconds#, n, unit$)` | the time with `n` units added, back when `n` is below 0: `seconds`, `minutes`, `hours`, `days`, `weeks`, `months`, `years`, `weekdays` (Monday to Friday) or `workdays` (not on holidays either), with or without the last `s`. A month after 31 January is the last day of February |
| `ClockDiff(first#, second#, unit$)` | whole units from the first to the second, below 0 when the second is earlier. `weekdays` and `workdays` count the days after the first up to the second |
| `ClockPart(seconds#, part$)` | a number: `year`, `month`, `day`, `hour`, `minute`, `second`, `weekday` (1 is Monday, 7 Sunday), `yearday`, `week` (ISO), `weekyear` (the year of that week), `quarter`, `monthdays`, `leap` (-1 or 0) |
| `ClockSpan(text$)` | `"1h30m"` as seconds; -1 when it is not right |
| `ClockSpanText(seconds#[, lang$])` | `1 hour 30 minutes`, or in Thai with `"th"` |

`ClockAdd` gives times from the year 1 to 9999. A unit or part that is not in the list ends the program
with a message.

## Stopwatch and countdown

| | |
|---|---|
| `ClockWatch name$` | starts a stopwatch from 0, or starts it again. Up to 64 names |
| `ClockElapsed(name$)` | seconds on it |
| `ClockLap(name$)` | seconds since the last `ClockLap` or the start |
| `ClockWatchPause name$`, `ClockWatchResume name$` | |
| `ClockCountdown name$, span$` | starts a countdown (`"5m"`); the statements above work on it too |
| `ClockLeft(name$)` | seconds left, 0 when it is over |

Summer time and a clock of the computer that is set do not change them. With `ClockSetTime` they go
by the program's own clock.
