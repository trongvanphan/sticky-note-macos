---
name: add-string
description: Adds, changes or removes text a person sees in the app - menu item, button, label, tooltip, alert, accessibility label, empty state - in English and Vietnamese together. Use whenever a change in Sources/StickyApp contains wording, also when the wording is only a small part of the change.
---

# Add a string

English is the key and stands in the code. Every other language has a line for it.

1. In the code: `L("New Note")`. The key is a literal. A value goes in with a format, never inside the key, because the
   finished sentence would not be found in the file:

   ```swift
   String(format: L("%ld of %ld done"), done, total)
   ```

2. In `Resources/vi.lproj/Localizable.strings`, with the same key, beside related lines:

   ```
   "New Note" = "Ghi chú mới";
   "%ld of %ld done" = "Xong %1$ld trên %2$ld";
   ```

   The placeholders have the same number and type as in the key; a Swift `Int` is `%ld`. Number them (`%1$ld`, `%2$ld`)
   when the order may change.
3. If you changed or removed English text, change or remove its line as well.
4. Run `scripts/test.sh`. A test compares the keys in the code with the file.
5. Look at it in Vietnamese when it has to fit somewhere (`run-app`). Vietnamese is often longer.

## Wording

- Use the terms of `context/00-product/glossary.md`: note, paper, layer, Library, Peek.
- English menu items and buttons: title case, as in macOS ("Tidy Up", "Move to Recently Deleted"). `…` only when the
  command needs more input. Sentences: sentence case.
- Vietnamese: sentence case, short, the words macOS uses in Vietnamese. Do not translate word for word, and do not
  address the user as "bạn" where a verb is enough.
- Say what happens. Do not blame, apologise or add an exclamation mark.
- A control without visible text gets `setAccessibilityLabel(L("…"))`.

Not translated: the text of notes, file names, log messages.

A new language needs its folder `Resources/<language>.lproj` and an entry in `CFBundleLocalizations` of
`Resources/Info.plist`.
