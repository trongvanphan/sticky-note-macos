# Branches written side by side miss each other's rules
`NotePrinter` was written while another branch added `Activation`, and nobody gave activation back after printing. After a
merge, search for every caller a new rule applies to (there: `NSApp.activate`, `runModal`). A second window for a note
needs every exit checked: hide all, end of Peek, close, delete, and the note being ordered in front again.
