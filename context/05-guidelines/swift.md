# Swift guidelines

- **Boundary.** `StickyCore` does not import AppKit. If a rule can be stated without a window, it goes there.
- **State has one owner.** `NoteStore` owns notes. Windows ask it to change something and are told what changed; they
  keep no second copy of a note's state.
- **Concurrency.** Everything is `@MainActor` except the disk queue inside `NoteFiles`. No `DispatchQueue.main.async`
  to "make it work": find out why the order is wrong.
- **No polling.** React to notifications. Four timers are allowed, and none repeats: the two seconds before a sync (ADR 0012), the one that
  delays a save, the one for the next reminder (ADR 0006), and the one that ends the strip after a deletion (F-50).
- **Errors.** A disk error reaches the user once and never drops text. `try?` only where a comment says why the
  failure does not matter.
- **Text.** Every string a person sees goes through `L("…")` and has a Vietnamese line in
  `Resources/vi.lproj/Localizable.strings`. A test compares the two.
- **Numbers of the design** live in `Metrics`, colours in `Paper`. No literal colour elsewhere.
- **Views** get `setAccessibilityLabel` when they have no visible text.
- **Comments** say why. A deliberate limit is marked `// shortcut:` with what would make us revisit it.
- No dependency without an ADR.
