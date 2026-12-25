---
name: release-is-waiting-for-notarization
description: Version 1.1.0 is installed on the owner's Mac since 2026-12-26; no public release until notarization is decided
metadata:
  type: project
---
Version 1.1.0 was finished and installed in /Applications on 2026-12-26. No GitHub release was made on purpose: the app is not notarized, so people who download it are stopped by Gatekeeper.
**Why:** a first contact that looks like malware would hurt the plan to offer it nationwide ([[sticky-note-product-goal]]).
**How to apply:** ask whether the owner has a paid Apple Developer account before preparing a release. Report: `docs/report-2026-12-26.md` in the repo.
