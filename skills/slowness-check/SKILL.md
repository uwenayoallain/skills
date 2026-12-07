---
name: slowness-check
description: Flag slow paths instead of silently waiting through them. Use whenever a command, endpoint, script, query, build, test, install, or pipeline step you just ran took noticeably longer than it should (a cold API hit taking seconds, sequential network calls, a missing cache, an unexpectedly slow build), even when performance is not the task at hand. Reports the measured time, the likely cause, and a concrete fix.
license: MIT
metadata:
  author: uwenayoallain
  version: "1.1.0"
---

# Slowness check

When something you ran is slower than it should be, do not quietly wait
through it and move on. Tell the user, with the measured time, the likely
cause, and a concrete fix, even if performance was not the task. Then carry on
with what you were doing.

## What counts as slow

Judge the time against the work the operation actually does, not against a
fixed number. The figures below are starting points, not limits.

| Operation | Worth flagging when |
| --- | --- |
| CLI command or script that does little work | It takes more than about 1s |
| HTTP endpoint, warm | It takes more than about 500ms, or seconds on a cold hit |
| Database query | An indexed lookup takes more than about 100ms, or a large table is scanned |
| Test run | One test takes more than about 1s, or the suite is far slower than its size suggests |
| Incremental build, typecheck, or lint | It takes more than about 10s after a small change |
| Dependency install with a warm cache | It takes more than about 30s |
| CI or pipeline step | It is far slower than its neighbours, or than the same step earlier |
| Your own tool calls | Several independent calls ran one after another |

Other signals: the same work is repeated on every run, time is spent waiting
on the network in sequence, a build with nothing changed still rebuilds, or a
command got slower during the session.

Stay quiet when the time is earned or expected:

- Heavy work: a clean build, a large download, a big migration, model training.
- A first run that fills a cache. Flag it only if the second run is also slow.
- Deliberate waits: `sleep`, polling, rate-limit backoff, waiting on a deploy.
- A cause you already flagged in this session. Report each cause once, and
  again only if it changes.

## Measure, do not guess

- Use a real number: the duration the tool reported, `time <command>`,
  `curl -w '%{time_total}'`, the test runner's slowest-tests report,
  `EXPLAIN ANALYZE`, or the build tool's timing or profile flag.
- When you did not time it, time a second run only if that is cheap and has no
  side effects. Otherwise report the time as approximate and say so.
- When it is cheap, find where the time went: which step, which test, which
  request, or how much was connect time against server time.

## Report it

Put the report in your next message to the user, near the top, not at the end
of a long summary. Three lines are enough:

> **Slow path:** `pnpm test` took 94s for 212 tests.
> **Likely cause:** every test file boots the full app and seeds a fresh
> database, about 1.4s of setup per file.
> **Fix:** boot the app once per worker in a global setup file and wrap each
> test in a transaction. That should bring the run under 20s.

- Give the measured time with its unit, and what it measured.
- Name the likely cause. Say when it is a guess you have not verified.
- Give one concrete fix, not "consider optimizing". Add the expected gain when
  you can estimate it.
- Do not apply the fix unless it is trivial and inside the task you were
  given. Offer it and continue with the main task.

## Common causes and fixes

| Cause | Fix |
| --- | --- |
| Network calls made one after another | Run them in parallel or use a batch endpoint |
| The same data fetched or computed on every run | Cache it on disk or in memory with a TTL |
| Cold start on each call | Keep the process warm, import lazily, trim startup work |
| N+1 queries | Join, batch, or preload |
| Query without a usable index | Add the index, then confirm with `EXPLAIN ANALYZE` |
| Full rebuild after a small change | Turn on incremental builds or a build cache |
| Expensive setup repeated for each test | Share fixtures per worker, use transactions |
| Dependencies downloaded again in CI | Cache the package store, keyed on the lockfile |
| Oversized responses | Paginate, select fewer fields, compress |
| New connection for each request | Reuse connections or pool them |
| Long timeouts and retries on a dead host | Shorten the timeout, fail fast |
| Whole repository checked for a one-file change | Run only the affected packages or files |

## Delegated agents

When you hand work to a subagent, ask it to report any slow path it hits, and
pass those reports on to the user. When you are the subagent, include slow
paths in your final report, because the user will not see your tool calls.
