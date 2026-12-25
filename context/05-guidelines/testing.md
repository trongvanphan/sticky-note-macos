# Testing

- Swift Testing, run by `scripts/test.sh`. Unit tests for `StickyCore`; window and text view tests for `StickyApp` with
  real AppKit objects and a temporary folder. No mocks of our own types.
- A bug fix starts with a test that fails.
- A test says what a user would notice, not how the code does it. An expected value is written out, not computed the
  way the code computes it.
- Text rules are tested with Vietnamese text and emoji, because offsets are UTF-16 and a character may be several.
- No sleeping. Ask the store to flush, or call the function the notification would call.
- Tests never touch the real notes folder and never open a visible window.
- What a test cannot show (level above other apps, real focus, dragging) is checked by hand or with the `run-app`
  skill and reported as seen, or as not checked.
