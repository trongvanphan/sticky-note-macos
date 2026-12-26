---
name: settings-and-strips
description: How to judge the height of Settings and small slips of paper in pictures, and what a picture of them cannot show
metadata:
  type: project
---

2026-12-26, version 1.5 work.

- Judge Settings by `settings-troubled-*`, not by the usual state: with every message showing it was 100 points taller. It is
  784 of the 800 allowed, so the next row needs a divided window. `StickyRender` prints the heights.
- A caption that breaks for two words costs 14 points. Measure it with `NSString.size` at 11 pt against 264 before writing it.
- A slip that stands for a note takes the note's own width and edges. A fixed width looked foreign and hung over narrow notes.
- **Why:** the owner's texts are in two languages, and Vietnamese decides what fits.
- **How to apply:** draw a new strip beside a collapsed note and over the 160 wide one, in Vietnamese.
- `NSAlert` drawn off screen has no background, so its picture shows only the layout. Buttons in Settings look blurred in pictures.
- Pictures of the Library differ from run to run by the time of day on the cards.
