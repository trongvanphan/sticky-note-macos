# Progress

What the milestones mean: `GOAL.md` § Build order. Update this file in the change that makes a line untrue.

| Milestone | Status | Notes |
|---|---|---|
| M0 Goal, specifications, decisions, agent setup | Done | |
| M1 `StickyCore` | In progress | |
| M2 Note windows | In progress | |
| M3 Around the notes | In progress | |
| M4 Bundle, icon, CI, measurements | In progress | Bundle, icon and scripts exist. Open: budgets on the real app, a first CI run, the installation |

## Known gaps

- `scripts/measure.sh` was tested with a stand-in app only. The first run on the real app has to confirm that it prints
  `launch_ms` and `new_note_ms`.
- `scripts/install.sh` was rehearsed in a temporary folder, not in `/Applications`.
- The bundle has the architecture of the Mac that builds it (`arm64` in CI). An Intel Mac has to build its own.
- The app is signed ad hoc and not notarized (ADR 0005): a downloaded copy is stopped by Gatekeeper.
