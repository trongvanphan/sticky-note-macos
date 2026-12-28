---
name: release-is-waiting-for-notarization
description: No public release until notarization is decided
metadata:
  type: project
---
The app is installed on the owner's Mac only (1.3.0 since 2026-12-26). No GitHub release was made on purpose: the app is not notarized, so people who download it are stopped by Gatekeeper.
**Why:** a first contact that looks like malware would hurt the plan to offer it nationwide ([[sticky-note-product-goal]]).
**How to apply:** everything else is ready since 2026-12-29: `scripts/release.sh --check` says what is missing, `docs/release.md` how the owner gets it. The script has never run to its end; expect surprises the first time. Report: `docs/report-2026-12-26.md` in the repo.
