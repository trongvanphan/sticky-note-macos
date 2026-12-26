---
name: improve-codebase-architecture
description: Looks for places where the structure of the code gets in the way, shows them as a visual HTML report, and works out the one you pick.
argument-hint: "[file, target or problem; default: what changed most lately]"
disable-model-invocation: true
---

# Improve the architecture

Find **deepening opportunities**: changes that turn shallow modules into deep ones, so that the code is easier to test and
to find your way in. Scope: $ARGUMENTS

Read first:

- [VOCABULARY.md](VOCABULARY.md): **module**, **interface**, **depth**, **seam**, **adapter**, **leverage**, **locality**,
  and the deletion test. Use these words exactly.
- `context/00-product/glossary.md` for the names of things in the app.
- `context/01-architecture-decision/` and `AGENTS.md` § Boundaries. They are decided. `StickyCore` without AppKit and
  `NoteStore` as the only writer are seams to build on, not candidates.

## 1. Explore

**Scope before you scan.** A deeper module pays off when the code around it changes again. Take the direction the owner
gave. Without one, let the history choose:

```bash
git log --since=3.months --name-only --format= -- Sources | sort | uniq -c | sort -rn | head -15
```

Send one `Explore` agent through that part, and ask where it meets friction:

- Understanding one idea takes jumping between many small files.
- A module is **shallow**: its interface is nearly as complex as what it does.
- A function was pulled out to be testable, but the bugs are in how it is called (no **locality**).
- A rule that needs no window sits in `StickyApp`, where only a running app can test it.
- A part has no test, or is hard to test through its interface.

A long file alone is not friction. Apply the **deletion test** to whatever looks shallow, and read the code of each
candidate yourself before you present it.

## 2. Show the candidates

Write one HTML file, as [HTML-REPORT.md](HTML-REPORT.md) describes, to `$TMPDIR/architecture-review-<timestamp>.html`, so
nothing lands in the repository. Open it and give the owner the full path. Each candidate is a card with:

- **Files**, **Problem**, **Solution**, and **Wins** in terms of locality, leverage and tests;
- a **before and after** drawing;
- **Strength**: `Strong`, `Worth exploring` or `Speculative`.

End with the one you would do first, and why. Three good candidates are better than ten. None is a valid result.

A candidate that contradicts an ADR appears only when the friction is worth opening the ADR again, and its card says so.
Do not propose interfaces yet. Ask which candidate to work out.

## 3. Work out the one that was picked

Settle it one round at a time: ask all questions that can be answered now together, numbered, each with your
recommendation, so that "yes" is a full answer. Look facts up yourself. Ask only for decisions the owner would want to
make, and decide the rest.

Cover the constraints, the dependencies and their category, what sits behind the seam, and which tests stay, go or are
new. When the interface could take very different shapes, design it twice (VOCABULARY.md § Design it twice).

- A new name for a concept goes into the glossary.
- A lasting decision gets an ADR from `0000-template.md`. So does a rejected candidate, when its reason would stop
  the next review from proposing it again.

Done when nothing is assumed silently. Then ask whether to build it. It is built like any change: on a branch, behaviour
unchanged and the tests green before and after, and a pull request (`pr`).
