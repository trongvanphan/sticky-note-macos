---
name: owner-working-style
description: How the owner wants autonomous work done in this repo (decide alone, push often, pull requests, test for real, detailed report)
metadata:
  type: feedback
---
For work on this app: decide everything without asking, use subagents to go faster, install missing tools when needed, commit and push after each finished feature, bring every change to `main` through a pull request (said 2026-12-26, to control contributions), test the real app and not only unit tests, install the newest version in /Applications without asking (`scripts/install.sh`, said 2026-12-26), and end with a detailed report in Vietnamese.
**Why:** the owner is often away while the work runs and does not want to lose code (said 2026-12-25).
**How to apply:** specifications and architecture before code; push each milestone to its branch and open a pull request with the `pr` skill, which the owner merges; install only finished work that passed its checks and is on `main`; write reports under `docs/`. Related: [[sticky-note-product-goal]], [[knowledge-stays-in-the-repo]].
