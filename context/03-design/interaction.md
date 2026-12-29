# Interaction

## Shortcuts
| Keys | Action | Where |
|---|---|---|
| Control-Option-N / S / L | New note / Peek / Library | everywhere |
| Command-N, Command-W | New, close | note |
| Command-Delete | Delete the note, when the text is empty or nothing is selected and the cursor is at the start; otherwise the system's "delete to line start" | note |
| Command-P | Print the note | note |
| Command-Shift-Option-V | Paste as plain text: the characters only, in the style at the cursor | note |
| Command-B, I, U | Bold, italic, underline | note |
| Command-Shift-X, Command-Shift-H | Strikethrough, highlight | note |
| Command-Shift-L, Command-Shift-U | Checklist, bullets | note |
| Command-Return | Tick or untick the line | note |
| Command-Shift-R | Remind me: opens the form with the time in the selection or line | note |
| Command-Plus, Minus, 0 | Text size | note |
| Command-1 to 8 | Paper | note |
| Command-Option-1, 2, 3 | Layer: desktop, normal, floating | note |
| Command-Option-T, Command-Shift-M | Translucent, collapse | note |
| Command-Option-L | Lock, unlock | note |
| Command-F, Command-Shift-F | Find in note, open Library search | note |
| Command-G, Command-Shift-G, Command-E, Command-J | Find next, previous, use the selection, jump to it | note |
| Command-, and Command-Q | Settings, quit | note, Library, Settings |

The keys of the commands of a note can be changed in Settings (F-46). Fixed are the usual ones of macOS: copy, paste, undo, find,
Settings, quit.

## Rules
- Keys for a note command need Control or Command, because Option alone types a character. Refused are keys of another command, of a
  global shortcut or of macOS, and Command-Shift-/, which AppKit keeps for the Help menu. A global shortcut cannot take the keys of a
  note command either. While the command is disabled its new keys do nothing, also where macOS has an editing command on them.
- When Delete has other keys or none, Command-Delete at the start of a note no longer deletes it. Elsewhere in the text it goes on
  deleting to the start of the line, unless another command has these keys.
- Escape during Peek ends it. So does the Peek shortcut. Notes on the Normal layer go back behind the windows that covered
  them.
- Opening the app again (Finder, Spotlight) starts Peek when notes are open, also after Hide All. Without open notes it
  shows the Library.
- The app has no menu bar unless its Dock icon is on, so every command is in the status menu, in a menu of the note, or on
  a shortcut. Import, Export, Bring Back Notes, Report a Problem and About are under More in the status menu.
- Only a click with the primary button, a command, or VoiceOver focusing or pressing the text gives a note the keyboard.
  A right click opens the menu and leaves the keyboard where it is. Buttons and checkboxes of a resting note act on the
  first click.
- Ticking a checkbox with a click does not scroll the note.
- The context menu of the text leaves out fonts, substitutions, automatic correction, text direction and the spelling
  panel.
- Global shortcuts do nothing while an alert waits for an answer.
- Hide All hides windows without closing notes; the next New Note, Peek or Show All brings them back.
- Closing gives the keyboard back to the app the user was in. So does closing the last of Library, Settings and other
  ordinary windows, unless the app has a Dock icon.
- Dropping a text file into a note inserts its text; an image is inserted as an image, a PDF or an `.m4a` as a file.
- With "Paste text without its look" in Settings (off at first, F-45), Command-V on text does what Command-Shift-Option-V does.
  Files, images, tables and what was cut from a note with a file in it are pasted as always, and a web address over a
  selection still makes a link. Dropping text keeps its look.
- Insert Table, Attach PDF, Record Audio, Share and Export as PDF have no shortcut at first. They are in the note's more menu, and in
  the Format and File menus.
- "Bring Notes to This Screen" (menu bar, Window menu) moves every open note to the screen with the pointer, also from other
  spaces, tidied. That is where they live from then on.
- A note made with "New Sticky Note" in the Services menu does not take the keyboard. It is lifted above other windows until
  the user has clicked it and left it again, or has ended Peek or hidden all notes.
- "Earlier Versions" (the note's more menu, the Note menu, one selected note in the Library) lists when and with which first
  words. Choosing one keeps the current text as a version first. It starts Undo afresh, and it brings a note back from
  Recently Deleted.
- Backspace right after a list marker removes the marker. Not within 30 ms of the Backspace before it, unless the key is held
  down: that is an input method that types again (F-20), never a person.
- In a table, Tab and Shift-Tab go from cell to cell and Return makes a row. In an empty last row, Return ends the table.
- Return at the end of a line that ends in `=` writes the result behind it, then breaks the line as always (F-43). One undo
  takes both back, and nothing happens while an input method composes. A wrong number is the worst result, so whatever can be
  read in two ways gets none:
  - `35.000` and `35,000` are thirty-five thousand in every region, because nobody writes three zeros as decimals. For
    `35.500` another number of the line decides, then the region. A sign that would mean both thousands and decimals gives
    nothing (`1.250 + 0.750 =`), except before three zeros: `1.5 x 35.000 =` is 52.500.
  - Words may stand before the calculation, with a space, a dash or a colon behind them. They hold no digit and no other
    sign, or the calculation may have begun there (`35.000đ - 5.000 x 2 =`). Only a label with its colon may hold a small
    number or a date: `Table 5: 3 x 4 =` is 12.
  - Clock times (`8:30 + 1 =`), sums of dates (`31/12 - 25/12 =`) and numbers with a zero in front (`05/12 =`) give nothing.
    `1/5 =` is a division, and `1 / 3 + 1 / 3 =` with spaces is one of fractions.
  - `200 + 10% =` is 220, as on a pocket calculator. A sum that begins with a percentage gives nothing.
- `Tổng =`, `Tổng cộng =`, `Total =` or `Sum =` adds the lines above in the same way (F-54):
  - What counts is the amount at the end of each line, or behind its last `=`. Lines without a number, or with only a date or time
    (`Đi chợ 28/12`, `Thứ 2`, `December 2026`), are words. In a table it is the last column, without its heading. That has to be
    called `Thành tiền`, `Total` or the like when another column has prices or is `SL` or `Qty`: `3 | 15.000` is not 15.000.
  - It goes up to an empty line or the `Tổng =` before. Empty lines right above the new total do not count, or a table could have none.
  - All amounts need the same unit, or none: `35k` and `20.000` give nothing.
  - One line in doubt leaves the whole without a result. In doubt are: a number that stands elsewhere (`35.000 coffee`), a second
    amount in the line (`Rau 100.000, cà 20.000`), percentages, telephone
    numbers, unfinished calculations, `3 tr 5`, a rate (`1 USD = 25.400`), a number that is a name (`Bàn 5`, `Hotline 19001234`, `Mã đơn 123456`), nine or more digits without a sign between them, a number under 1,000 when
    all others are 10,000 or more (`iPhone 15`, `28.12`), what takes away or is left without a minus (`Giảm giá 50.000`, `Còn lại 85.000`, `Budget 500`), earned and
    spent in one list without a minus (`Lương`, `Tiền nhà`), and a sum that somebody wrote (`Tổng: 20.000`, `Subtotal $20`), as tax may follow it.
  - Only words like these are known. `iPhone 15` beside `Case 29.99` is added, as `Taxi 8` would be.
- "Copy Text from Picture" stands in the menu of a picture in the text (F-55). A strip at the bottom of the note says that it is read, with
  Cancel, and then for a moment "Text copied", "No text found" or "This picture cannot be read". Without text the clipboard stays as it was. The first time after an
  update macOS prepares for more than a minute; after that a picture takes under a second.
- A search in the Library shows what it finds in the text at once. Notes with the words in a picture join them while "Reading pictures…"
  stands beside their number. Clearing the field or closing the
  window ends the reading. A picture that comes during a search is read too. What was read is kept until the app quits, and in no file.
- A click on a PDF opens it, a click on a recording plays or stops it. One thing records or plays at a time.
- Whatever ends a note while it records (closing, locking, deleting, sleep, quitting) keeps the recording in it.
- Printing and "Export as PDF…" use dark ink on white, whatever the paper of the note, with margins of 2 cm.
- "Export as PDF…" in the menu of the selected cards of the Library makes one PDF (F-44): the notes in the order shown, each
  beginning on a new page. It is named after the note, or "3 notes". Recently Deleted does not offer it.
- A note with an app (F-38) is on the screen while that app is in front. Windows of Sticky Note itself are no other app: the
  one before them stays. Somebody who opens the note, by whatever command, sees it until they leave it. Peek and a due
  reminder show it, Hide All hides it. Choosing an app lifts a note from the desktop to Floating, where that app cannot
  cover it.
- "Link to Note" makes the selected words a link to another note, or puts its title at the cursor. It lists the twenty
  edited last; "Copy Link to Note" and pasting reach the others. A click opens the note. One in Recently Deleted is offered
  for Restore, for one that is gone the Mac beeps.
- Plain, Ruled and Squares are in the paper menu, and rest while the note has a picture.
- Deleting never asks. Restore is in the Library.
- After a note was deleted from the note itself, a strip lies where its header was: "Note deleted", and Undo (F-50). It goes after six
  seconds, with Hide All, at the end of Peek, or when the note is back. After Undo there or in a menu
  the note is lifted until the user has been in it. The keyboard is with the app of the user again, so Command-Z works there and not
  for the note. A strip that held the keyboard would swallow what they type next.
- "Undo Delete" (Edit menu, and the status menu when there is something) and Command-Z in the Library, unless its search field is in
  use, bring back what was deleted last: all notes of one deletion, open if they were open. Deletions by sync or `sticky` do not count.
- "Bring Back Notes…" (File menu, More in the status menu, Settings) asks for a day and adds what is gone (F-47, ADR 0013).
- A translucent note is solid while it is used, and steps back when the pointer and the keyboard leave it (F-49).
- A locked note refuses every change of its text, place and size, "Delete" and "Earlier Versions". Undo waits until it is
  unlocked. The Library can still delete it: there the note was chosen on purpose, and it comes back for 30 days.
- "Choose Picture…" and "Remove Picture" are in the paper menu. With a picture, Translucent cannot be chosen.
- Upcoming (F-53) has one order, so its menu offers only the papers. Cards move by themselves when a reminder comes, is answered, or a day begins.
- The Library forgets the chosen paper when its window closes, or notes would seem lost next time.

## Reminders
- The form: Return sets what is shown; Down takes the other reading, or walks through the offered times; Escape or a
  click elsewhere closes it. A time that has passed is never set: Return shows the next possible one first.
- The chip comes only while the user writes in a line that asks to be reminded. It is about that line, never takes the
  keyboard, and does not come back on the same day for a time that was set or dismissed. If the note already has a
  reminder, the chip opens the form instead of replacing it.
- A due note is lifted on every space, also while the notes are hidden, and does not take the keyboard. Done and Snooze
  leave the keyboard where it is. A click into the note ends the lift; the banner stays until there is an answer.
- A repeating reminder without an answer asks again at its next time, or at the early notice of that time.
- An early notice (F-52) looks and acts as a due reminder. Its banner says "Coming up" and when. The chip that offers a reminder names its early
  notice too, unless that moment is over and nothing repeats. Closing the note answers it, too.
- Done and Snooze are also in the note's menus while a reminder is due, and Remove Reminder while there is one.
- Closing a note that is due answers it, like Done: the user has seen it, and it would come back at every launch.
- The form closes with Hide All Notes and at the end of Peek.
