---
name: time-limits-in-tests
description: A test that waits for AppKit with a short wall-clock limit fails when other main-actor tests are added
metadata:
  type: project
---

2026-12-26. All app tests share the main thread. While one awaits, the others run, so a limit of five seconds can pass
with only a few turns of the run loop. `aClosedNoteFreesItsWindowAndText` failed in half of the runs after slow print tests
were added, and looked like a leak.

**Why:** the time belongs to the whole suite, not to the test.
**How to apply:** raise the limit and run it several times. If it then always passes, it was the limit; a leak never frees.
See [[toolchain-without-xcode]] for running tests.
