# Design system

The object is a piece of good paper. Everything that is not paper, ink or shadow has to earn its place.

## Papers
Eight, by name: yellow, peach, pink, lilac, sky, mint, sand, graphite. Values live only in
`Sources/StickyCore/Paper.swift`; tests hold ink on paper to 7:1 (on a picture 4.5:1) and
secondary ink to 4.5:1, light and dark.
- Light papers are pale and warm, with ink that is a very dark tone of the same hue, not black.
- Dark papers are deep and muted, with ink that is a very light tone of the same hue, not white.

Printed notes use `Paper.printed`: nearly black on white, with a paler highlight.

A picture (F-28) shows through the paper, which covers it as far as reading needs, more on a strong photo. The least is 70 %
on light paper and half on dark paper: a dark photo turns pale paper grey long before the ink is hard to read. All of the
note is then in full ink. No other effect: no blur, frame or shadow around the text, and no rim of bare picture at the edge.

Lines on the paper (F-40) are 1 pt of ink at 13 % (dark: 16 %), under every line of text and on to the end of the note, so
that letters stand on them. Squares are as wide as a line is high and begin at the text. They are left out on a picture, in
print and on the cards of the Library.

Translucent paper (F-49) is 62 % over the blur of what lies behind. It is solid while the note is used or asks for something:
pointer over it, focus in it, a strip at its bottom edge. With Reduce Transparency it is always solid.

## Type
System font, 14 pt by default (11 to 28). Line spacing 1.15. The first line gets no special size: a note is not a
document. Header title 11 pt medium.

## Space
| Where | Value |
|---|---|
| Header height, also the collapsed height | 28 |
| Text inset, left and right / bottom | 14 / 12 |
| Corner radius | 12, continuous |
| List indent per level | 20 |
| New note | 260 x 240 |
| Gap between tidied notes, and to the screen edge | 16 |

## Header
At rest, an open note shows only paper and text; if it has a checklist, the count (`2/5`) stays. With the pointer over the
note, or focus in it, the controls fade in: close on the left; paper, layer and more on the right. A collapsed note
shows its title. Icons are SF Symbols, 11 pt, in secondary ink.

A locked note has a closed lock at the left end, in line with the text, also at rest. The close button stands beside it.
A note with an app shows the icon of that app there, after the lock, in its own colours: it says why the note comes and goes.

A reminder adds a bell and its time beside the count or the title: `21:00` today, `Sat 21:00` within a week, else `26/12`.
When there is no room, first the time goes, then the title. The bell is filled, in full ink, while the reminder is due.

## Reminders
- Chip and banner are strips at the bottom edge, on the highlight colour of the paper at 60 % (dark: 75 %). The text gives
  them room; they never cover it. Chip: 26 high, radius 7. Banner: one row of 34, two when the note is narrow, only the
  two buttons in the smallest note.
- Buttons are ink on paper, radius 7: the main one filled with ink, others ink at 8 %, or bare. One filled button at a time.
- The form is a lighter slip of the note's own paper, 300 wide, with the note's corner radius. It lies on the note, below
  the header.
- The full date is always written out before it is set. Secondary: how far away it is, and the lunar date.

## Deleted note
What is left of a deleted note (F-50) is a slip of its paper, over where the header was: as wide as the note, at most 260,
always within its edges, never translucent. One row of 34, words 12 pt in full ink on the line of the text, a button of 24,
5 from the edge, so that its corner follows that of the paper. "Undo" is a soft button without a symbol: the word says it all.
Where the words do not fit, "Deleted" is enough.

## Settings
One form, at most 800 high with every message showing, in both languages: that is what a 13 inch MacBook Air has room for
(`settings-troubled-*` in `dist/render/`). A row that no longer fits is the reason to divide the window, not to press the
rows closer.
- Rows 6 apart, a caption 4 below its control, 12 between two folders, 20 between subjects.
- Pop-up menus are of normal size, every button is small. Captions are 268 wide: one line, two at most.
- One caption for each control. It says what the control is for, and once that is chosen, how it is doing.

## Library
A card is its note made small: same paper, picture and ink, 176 high, 16 apart, 20 from the edge of the window. Toolbar
icons have no circle of their own, because the toolbar draws one; only the filter gets a filled one while notes are left
out.

In Upcoming the cards stand under headings: 13 pt semibold, the day beside it 12 pt in the second label colour. The footer of a card then has
the time of the reminder, and only what the heading does not say already; the bell would repeat it.

## Tables, files, recording
- Pipes and the line of dashes are secondary ink at 45 %, the head is bold. No grid and no filled rows.
- A file is its title on ink at 10 %, without underline: a label, not an address.
- The strip of a recording is the banner of a reminder with another symbol and one filled button. It says since when, not
  for how long: a running clock would need a timer.

## Checkbox
Drawn, not a character: a rounded square, 1.2 pt stroke in secondary ink. Done is filled with ink, with a paper-coloured
tick; its text is dimmed and struck through.

## Motion
- 150 ms, ease-out, for what the user asked for: controls fading in, translucent paper turning solid, collapse, Tidy Up, Stack.
- 400 ms, ease-in-out, for what goes because nobody uses it: solid paper turning translucent again, the slip of a deleted note
  when its time is up. A pointer that slips out and in again leaves no flicker, and nothing blinks at the edge of the eye.
- The slip does not fade in: it is there at once, as the part of the note that stayed. Undo takes it away at once.
- None with Reduce Motion.

## Do not
No glossy gradient, tape, pin or curled corner. No tooltip where a label is visible. No confirmation for something that
can be undone.
