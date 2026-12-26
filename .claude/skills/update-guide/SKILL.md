---
name: update-guide
description: Redraws the diagrams in context/00-product/diagrams and rebuilds the two user guides, docs/guide.html in English and docs/huong-dan.html in Vietnamese. Use when a change makes a picture or the guide untrue - a shortcut, menu wording, setting, layer, file format, script, agent, version or measured number - and when asked for a new diagram or a change to the guide (HDSD).
---

# Update the guides and the diagrams

| File | What it is |
|---|---|
| `guide.html`, `guide.en.html` here | Text of the long guides, Vietnamese and English. The only place to edit them. Change both together |
| `build.py` here | Fills in version, diagrams and pictures, writes `docs/huong-dan.html` and `docs/guide.html`, checks ids and links, and stops when the two languages differ in sections, rows or pictures |
| `diagrams.py` here | Draws every `context/00-product/diagrams/*.svg`, and the English ones in `en/` |
| `english.py` here | The English of every label in `diagrams.py` |
| `docs/huong-dan.md` | The short Vietnamese guide that GitHub shows. Edit by hand; it must not contradict the long one. In English, `README.md` is the short one |

A push to `main` that changes one of them publishes both (`.github/workflows/pages.yml`): Vietnamese at
<https://trongvanphan.github.io/sticky-note-macos/>, English at <https://trongvanphan.github.io/sticky-note-macos/en/>. Nothing
else is published.

## Text

Edit `guide.html` and `guide.en.html`, then:

```bash
python3 .claude/skills/update-guide/build.py
```

It needs only Python and the `sips` of macOS. Vietnamese menu names come from `Resources/vi.lproj/Localizable.strings`, whose
keys are the English ones, shortcuts from
`context/03-design/interaction.md`, phrases from `context/04-data/reminder-phrases.md`, numbers from the last run of
`scripts/measure.sh`. What nobody has seen working is marked "Chưa xác minh" and
"Not verified yet". Examples are written for the reader, not translated: English phrases, English notes in the pictures. No `<strong>` inside the `<p>` of a callout:
the style puts it on a line of its own.

## Diagrams

Edit `diagrams.py`, with Vietnamese labels, and give each new label its English in `english.py`. Then draw and rebuild:

```bash
PYTHONDONTWRITEBYTECODE=1 python3 .claude/skills/update-guide/diagrams.py <folder that contains diagkit.py>
python3 .claude/skills/update-guide/build.py
```

`diagkit.py` belongs to the owner's personal `html-svg-diagrams` skill and is not in this repository. Without it, correct a
label directly in both SVG files and make the same change in `diagrams.py` and `english.py`. The run must end with `0 problems`.

A new diagram needs a function in `diagrams.py`, a row in the README of the diagrams folder, and a
`{{diagram <name>}}` in both guides; `build.py` stops when a picture is not used.

## Look at it

Take a screenshot of each changed picture and section with a headless browser, and look for text outside its box, lines
through boxes and labels on lines. The build cannot see that.

After a change to the script or style of the page (they live in `docs/huong-dan.html` itself), scroll with the wheel from
top to bottom in a window of 800 px and one of 1400 px. The page once threw the reader back to the top in windows under
900 px, where the sidebar is a block above the text, and pictures of single sections did not show it.
