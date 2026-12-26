# Changelog

All notable changes to clockwork are written here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-26

### Added

- Rules: `workdays`, `monthly` (days, `last`, `first mon`, `last workday`), `yearly`, several times a day (`daily 09:00,18:30`), `every 1h30m`, `once 18:30`, `manual`.
- Cron lines: a field for the seconds, `L`, `L-3`, `LW`, `15W`, `friL`, `fri#2`, `?`, and names such as `@hourly`.
- Limits after a rule that repeats: `on`, `between`, `except`, `from`, `until`, `max`, `random` and `zone`.
- `JobAdd` adds a job without stopping the program when the rule is not right, and `JobText` is a text that a job carries.
- `JobDone`, `JobFail`, `JobRetry`, `JobResult`, `JobNote`, `JobTry`, `JobFails`, `JobTook`, `JobLate`, `JobHistory`, `JobHistoryCount`: how the runs went, and trying again.
- `JobAfter`, `JobMissed`, `JobPriority`, `JobLimit`, `JobWarning`, `JobTag`, `JobTags`, `JobHasTag`, `JobPauseTag`, `JobResumeTag`: how the jobs are run.
- `JobRule`, `JobPaused`, `JobRuleNext`, and `NextRun(name$, n)` for the runs after the next one.
- `ClockHoliday`, `ClockHolidayClear`, `ClockHolidayName`, `ClockIsHoliday`, `ClockIsWorkday`: holidays and working days.
- `ClockZone`, `ClockToZone`, `ClockFromZone`: time zones as distances from UTC.
- `ClockAdd`, `ClockDiff`, `ClockPart`, `ClockSpan`, `ClockSpanText`, and the parts `long`, `thai` and `week` of `ClockText`: dates and lengths of time.
- `ClockWatch`, `ClockElapsed`, `ClockLap`, `ClockWatchPause`, `ClockWatchResume`, `ClockCountdown`, `ClockLeft`: stopwatches and countdowns.
- Module `clockwork_files`: `JobSave` and `JobLoad` keep the jobs over a restart, `ClockHolidayLoad` reads holidays from a file, `JobFileError` says why one of them failed.
- Module `clockwork_words`: `JobRuleText` says a rule in words, in English or Thai.
- Examples `office`, `status` and `when`.

### Changed

- Up to 4096 jobs; it was 64.
- Rules are looked up 30 years ahead; it was five. A cron line such as `0 0 29 2 mon`, which was never due before, may have a next run now.
- The package needs siamtext, for Thai dates and names. `qbit` installs it.
- Some messages of `JobRuleError` are worded differently.
- A rule has at most 4000 letters.

### Upgrading

- Programs for 0.1.1 work as they are.
- The new public names above can clash with a SUB, FUNCTION or variable of your own program, such as `JobDone` or `ClockAdd`. Rename yours. The names of `clockwork_files` and `clockwork_words` are only taken when you import those modules.

## [0.1.1] - 2026-12-23

### Added

- `ClockText` without arguments is the time now, and `ClockText(seconds#, part$)` gives the `date` or the `time` alone.

### Fixed

- Malformed numbers in rules are refused.
- Midnight, the end of summer time and a clock that is set while the program runs no longer upset the jobs.
- `JobRunNow` ends a one-time job, and a paused job stays paused.
- `JobResume` counts an `in` job from the start again, and `ClockSetTime` leaves it the time it still has to wait.

## [0.1.0] - 2026-12-14

- First release: jobs with intervals, times of day, weekdays, cron lines and one-time rules, the loop with `ClockWait` and `Due`, and a clock of the program's own for tests.

[1.0.0]: https://github.com/thirawat27/clockwork/compare/v0.1.1...v1.0.0
[0.1.1]: https://github.com/thirawat27/clockwork/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/thirawat27/clockwork/releases/tag/v0.1.0
