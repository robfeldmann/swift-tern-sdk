---
type: hub
stage: living
---

# Plans

One plan per piece of work. This page is rendered from each plan's frontmatter by `scripts/plans.py`: change `stage`, `order`, `description` or `completed` in the plan, then run `mise run quality:format`, which rewrites the page (`mise run quality:lint` fails while it is stale). Read a plan's Progress list and `Next:` line before resuming it, and its Approach and Acceptance before starting it.

## Active

- [Start the package](plans/start-the-package.md): The package's tooling, the wire in TernWire, and the wire's tests

## Proposed

- [Give a test on the Windows runner its own time](plans/give-a-test-on-the-windows-runner-its-own-time.md): On CI's Windows runner a test of microseconds reports 20 seconds or more, because every test starts at once beside the size tests' threads; find what a test waits for there, and make a test's time its own.
- [Make the repository ready for contributors](plans/make-the-repository-ready-for-contributors.md): A contributor with only the repository can find how sample code is written, how to contribute, and what each release changed; the files Tessera has for this and the SDK lacks are each taken or declined.

## Done

- 2026-12-07 [Run an SDK program natively on an iPhone](plans/run-an-sdk-program-natively-on-an-iphone.md): A spike that runs the dashboard example inside an iPhone app with no terminal, drawn by swift-tsp's native views, to learn what the SDK's session needs for a host with no tty before the tag, and the public entry it found missing.
