# JSON that is read and written back

2026-12-28. `JSONSerialization` reads `-1e400` as minus infinity. Writing that raises an exception which `try?` does not catch, so one
damaged number would have stopped the app at every launch. Wherever parsed JSON is written again, look for `isValidJSONObject`.
