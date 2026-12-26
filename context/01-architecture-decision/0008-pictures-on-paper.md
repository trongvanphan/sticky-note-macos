# 0008. Lay a picture under the paper, and compute how much paper covers it

- Status: Accepted
- Date: 2026-12-26

## Context
Stickier and Better Stickies let people use their own picture as the background of a note, and the owner asked for it. A
note that cannot be read is no note, and a photo has bright and dark parts beside each other. No product page that was read
says how text stays readable (`../00-product/research-2026-12-b.md`).

## Decision
The picture lies below the paper, and the paper over it becomes a veil whose strength the app computes.

- The veil is the least that keeps ink at 4.5:1 on the darkest and the lightest part of the picture, 7:1 with Increase
  Contrast. It is never below 70 % on light and 50 % on dark paper, so that a note still has the colour of
  its paper. The rule is in `Paper.Tone.veil`. The picture is judged in cells of about 3 pt: dots smaller than that do not
  make a letter unreadable. Because cells soften the extremes, the app aims at 4.7 and 7.3.
- It is drawn the other way round, with the same colours: opaque paper, and on it the picture at the rest of the strength.
  A veil on top has soft corners, beside which the bare picture shone out as a rim.
- Secondary ink becomes ink on a picture: the veil has no room for a paler one.
- The picture is copied to `attachments/` as PNG like any image, at most 1600 px, and its name is in the state as `picture`.
  It is decoded in the background, one after the other, at the size of the note. Until then, and when the file is missing, the paper is plain.
- A note with a picture is not see-through, and is not empty when it is closed. Printing leaves the picture out.
- `isLocked` (F-29) comes with the same change of the format. The state gets `version` 2. Both fields are absent when they
  say nothing. Files of version 1 are read as before.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Computed veil (chosen) | Readable with every picture, nothing to adjust | A strong photo looks paler than the original |
| A slider for opacity | Freedom | People set it for one picture in one appearance; unreadable in the other |
| Text on a box over the picture | Picture untouched | Looks like a web banner, not like paper |
| Ready-made pictures | Always fit | Artwork to make, licences, app size (N-04) |

## Consequences
- Version 1.1.0 does not know `picture`. If it opens the folder afterwards, it moves the pictures to the Trash at launch and
  drops the field at the next change of a note.
- A state file that is damaged or cannot be opened may have named a picture, so then no image is cleaned up at that launch.
- Pictures cost memory: about 1.6 MB for a note of the usual size, so N-02 holds for about ten of them. `scripts/measure.sh` has five of them among its 20 notes.
