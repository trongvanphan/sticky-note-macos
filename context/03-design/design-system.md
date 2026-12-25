# Design system

The object is a piece of good paper. Everything that is not paper, ink or shadow has to earn its place.

## Papers
Eight, by name: yellow, peach, pink, lilac, sky, mint, sand, graphite. Values live only in
`Sources/StickyCore/Paper.swift`; tests hold ink on paper to 7:1 and secondary ink to 4.5:1, light and dark.
- Light papers are pale and warm, with ink that is a very dark tone of the same hue, not black.
- Dark papers are deep and muted, with ink that is a very light tone of the same hue, not white.

Printed notes use `Paper.printed`: nearly black on white, with a paler highlight.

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

## Checkbox
Drawn, not a character: a rounded square, 1.2 pt stroke in secondary ink. Done is filled with ink, with a paper-coloured
tick; its text is dimmed and struck through.

## Motion
150 ms, ease-out, only for: controls fading in, collapse, Tidy Up and Stack. None with Reduce Motion.

## Do not
No glossy gradient, tape, pin or curled corner. No tooltip where a label is visible. No confirmation for something that
can be undone.
