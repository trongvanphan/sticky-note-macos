# The unit tests took the keyboard from the person at the Mac
Fake windows in the tests called `NSWindow.becomeKey()`. AppKit reports that to the window server, so the real keyboard
focus left the app in front: words typed during a test run were lost, and `scripts/ui-test.sh` failed at random places.
Tests call `KeyboardUser.keyboardCame()` and `keyboardLeft()` instead. Never `becomeKey`, `makeKey` or `activate` in a unit test.
A loss that looks random: ask first what else was running. Load and activation were both blamed before being measured.
