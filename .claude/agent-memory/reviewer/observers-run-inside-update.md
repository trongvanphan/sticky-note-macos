# Observers run before `update` returns

2026-12-28. The observers of `NoteStore.update` are called before it returns, and `ReminderCenter` changes the note again from there. A value
that is read from the store after `update` may already be somebody else's change: sync took such a step for its own. Take the value inside
the closure.
