# implementer memory

One line per lesson, details in the file. A lesson is a lead: check that it still holds.

- [Macs without Xcode](toolchain-without-xcode.md): use `scripts/swift.sh`; why plain `swift build` and `swift test` fail
- [Standard output into a file](stdout-is-buffered.md): flush what another program waits for
- [Shared scratchpad](shared-scratchpad.md): use your own `mktemp -d` folder, delete only what you made
- [Time limits in tests](time-limits-in-tests.md): a wait that fails now and then may be a busy main thread, not a leak
- [Tests took the keyboard](tests-took-the-keyboard.md): no `becomeKey` in unit tests; it reaches the window server
