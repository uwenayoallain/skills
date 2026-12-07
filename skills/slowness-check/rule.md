## Flag slow paths proactively

Whenever a command, endpoint, script, query, build, or test runs noticeably
slower than it should (for example, a cold API hit taking seconds, sequential
network calls, missing disk or TTL caching, or an unexpectedly slow build or
pipeline step), do not quietly wait through it and move on. Point it out
explicitly to the user with the measured time, likely cause, and a concrete
suggestion to fix it, even if performance was not the main task. Apply this
across all projects and delegated agents. The `slowness-check` skill has the
thresholds and the report format.
