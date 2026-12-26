# <item>: <what a user will notice>

- Issue: #<n>
- Base: <commit of main>
- Run: lite | full
- Status: Planned | Approved | Building | Verifying | Shipped in #<pull request> | Blocked: <reason>

## Problem
What happens now and for whom, checked in the code or the app on <commit>. Quote the sentence of the issue that matters.

## Specification
The rows and documents that change (`F-…`, `N-…`, `context/…`), or "none: they already say so". ADR: none | NNNN.

## Acceptance criteria

| Id | A user sees | Proof |
|---|---|---|
| AC-1 | <one checkable sentence> | test `<name>` \| picture `<name>.png` \| measured N-0x \| seen in the running app |

A proof that needs a person (dragging, real focus, another app in front) says so. It is then reported as not checked.

## Out of scope
- <what someone could expect here, and why it is not in this change>

## Tasks

| Id | Task | Files | Agent | Proves | Status |
|---|---|---|---|---|---|
| T-1 | | | session \| implementer \| ui-designer | AC-1 | open \| done <commit> |

## Decisions
- D-1: <choice>, because <reason>.

## Risks
- R-1: <what could go wrong with somebody's text or desktop, and what the plan does about it>

## Open questions
- Q-1: <question>. Recommended: <answer>. Decided: <by advisor, answer>

## Checks
The commands for these paths, from `context/05-guidelines/verification.md`.

## Record

Kept while the item runs. A run that was cut off continues from here.

| When | What | Result |
|---|---|---|
| <date> | advisor on the plan | |
| | review round 1, <lens> | |
| | verification 01 on <commit> | |
| | advisor on the result, <commit> | |

Findings: `R1-1 | grade | file:line | what | fixed in <commit> or rejected: <reason>`
