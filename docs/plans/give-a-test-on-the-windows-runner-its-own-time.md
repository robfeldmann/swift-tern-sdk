---
type: plan
stage: proposed
created: 2026-12-06
order: 2
description: On CI's Windows runner a test of microseconds reports 20 seconds or more, because every test starts at once beside the size tests' threads; find what a test waits for there, and make a test's time its own.
---

# Give a test on the Windows runner its own time

Goal: on CI's Windows job a test's reported time is about the time its body runs, so a limit on a test bounds that test and not the run around it. It is done when no test of microseconds reports seconds there, and no test's result depends on how busy the runner is.

## Progress

- [ ] 1 What a test on the Windows runner waits for
- [ ] 2 The change the measurement names

**Next:** not started.

## Approach

**Today.** CI's Windows job runs `swift test` on a runner of 4 cores. Swift Testing starts every test at once: in each run's log every `started` line comes before the first `passed`, and the first test finishes only after 3 to 10 seconds. The tests that end last are the size tests (`GrowthCheck.isLinear`, about 30 seconds each), each of which runs its work on a thread of its own, beside the 318 threads of `JSONTestSuiteTests`' readers. A test that does almost nothing therefore reports roughly the whole run's time: of 1,166 tests, 850 to 1,069 reported 20 seconds or more in three runs of 32 to 62 seconds, and 994 of 1,069 did when the package had no examples. One of those runs failed 86 cases of `JSONTestSuiteTests`, whose readers had 2 seconds from the moment they were handed to a thread; that limit now counts 20 seconds from a reader's first instruction, so a late start fails nothing, and the suite's time limit is five minutes.

**What is not known.** Which tests run during the stall, and whether a held-back thread waits to be scheduled or is stopped partway: the job's log is flushed once, at the end, so its lines carry no time of their own. Whether macOS and Linux runners show the same shape with more cores hiding it. Whether any other test holds a short wall-clock limit against work on a thread; a search found none.

**The change.** Slice 1 measures on the Windows runner: each test's start and end by a clock of its own (Swift Testing's event stream or xUnit output), the runner's thread and core counts, and one run with the size tests alone and one without them. Slice 2 follows the measurement. The candidates are the size tests run serialized or in a `swift test` invocation of their own, a bound on the tests run at once, if `swift test` offers one that Swift Testing honors, or `.serialized` on the suites that start threads, and the JSON suite's readers run on the cooperative pool instead of a thread each.

## Decisions

## Discoveries

- 2026-12-06 Found when CI's Windows job failed once on `f7ed924` and passed on a rerun of the same commit. `JSONTestSuiteTests` takes 43 to 44 seconds there in a passing run and 30 seconds before the examples were added.
- 2026-12-06 Swift Testing's time limit does not end a case that waits on a thread: with the suite's limit at one minute and a reader that never starts, the test process was still running after 140 seconds. The limit records an issue and cancels the test's task, and a continuation that no thread resumes does not end on cancellation.
