# 0004. Use NSTextView on TextKit 1, with structure in the text

- Status: Accepted
- Date: 2026-12-25

## Context
We need native editing (input methods such as Vietnamese Telex, spelling, undo, services), checkboxes that look good
and can be clicked, and hanging indents for lists. Notes are short.

## Decision
- `NSTextView` with a subclass of `NSLayoutManager` (TextKit 1). It draws our own checkbox in place of the `☐` and `☑`
  characters.
- A line's kind is written in the line itself: leading tabs for the level, then `• `, `☐ ` or `☑ `. Nothing else
  stores structure. Indents, dimming of done items and link colour are derived by `NoteStyler` after each edit.
- Decisions about lists (Return, Tab, toggles, shortcuts such as `[] `) are pure functions in `StickyCore/ListEditing`.
- Never transform text while an input method is composing (`hasMarkedText()`).

## Alternatives considered
| Option | For | Against |
|---|---|---|
| TextKit 1 (chosen) | Drawing glyphs ourselves is one override; long proven | Lays out whole text; fine for notes |
| TextKit 2 | Lazy layout | Custom drawing needs fragments and view providers; gains nothing for short text |
| Checkbox as attachment | Real view | Each one is an object to serialize, copy and undo |

## Consequences
- Plain text copied from a note is readable, with `☐` in it.
- Undo works on text alone, because everything else is derived from it.
