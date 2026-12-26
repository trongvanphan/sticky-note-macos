# Reference apps

Read on 2026-12-25 (the last two on 2026-12-26) from public pages only. Facts below are what those pages state; opinions are marked.

## Apple Stickies (built in)
Source: <https://support.apple.com/guide/stickies/welcome/mac>
- New note, colour menu, fonts, pictures and PDFs dragged in, translucent, float on top, "Use as Default".
- Lists: Option-Tab starts one, Return adds an item, Return twice ends it, Tab and Shift-Tab change the level.
- Double-click the title bar to collapse. Arrange By groups notes. Find across all notes.
- Import and export of plain text, RTF and RTFD.
- Notes show only while the app is open. The close box deletes the note after asking.

## Stickier (free, macOS 13.1+)
Source: <https://apps.apple.com/us/app/stickier/id6447073047?mt=12>
- iCloud sync with an iOS app, revisions, checkboxes and links, menu bar access, global shortcut for a quick note,
  collapsible and floating windows, snap to grid, background images, hidden Dock icon.
- Reviews ask for: Return on a checkbox line makes the next checkbox; Tab indents it; thinner borders. One reports that
  applying a list to selected lines deletes the text.

## Notel (USD 9.99 once)
Source: <https://getnotel.app/>
- Glue to desktop, float on top, all desktops, full-screen support, multi-display.
- Stacks (every note into a pile), Peek (one keystroke brings the last note over any app, again puts it back).
- Reminders in natural language, themes, checklists with progress, tables, code, attachments, search, Markdown export.
- Local storage, no telemetry.

## Apple Notes (built in)
Sources: <https://support.apple.com/guide/notes/create-a-quick-note-apdf028f7034/mac>,
<https://support.apple.com/guide/notes/lock-your-notes-not28c5f5468/mac>
- Not a sticky note: one window with a list, though a Quick Note can be called from any app.
- Tables, PDFs, recordings, sharing with others and locked notes. Version 1.3 took the first four and refused the password
  (ADR 0009); of sharing it took giving a copy away, not writing together.

## Microsoft Sticky Notes (Windows)
Source: <https://support.microsoft.com/en-us/topic/get-started-with-sticky-notes-86b36182-fdf5-4f9b-af7a-2846f83263f5>
- Colours, basic formatting, pictures, a list of all notes, sync through a Microsoft account. No Mac app.

## What this means for us (opinion)
- The common core is small: a window per note, a layer, a colour, lists, one shortcut, one list of all notes.
- The complaints are about **text editing**, so list editing gets its own pure, tested module.
- Notes hidden under windows are useless and notes above everything are in the way. A desktop note that comes forward
  while you write in it, plus Peek, solves both.
