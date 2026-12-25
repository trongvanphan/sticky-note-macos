---
name: knowledge-stays-in-the-repo
description: Memory, skills and agents of this project belong in the repo's .claude folder, never in the global one
metadata:
  type: feedback
---
Everything this project teaches us is saved in this repository: `.claude/memory/`, `.claude/skills/`, `.claude/agents/`, `.claude/agent-memory/`. Nothing about it goes into the global `~/.claude` (said 2026-12-26).
**Why:** the owner wants to reuse it with the project, on any machine and in any session.
**How to apply:** Claude Code writes memory here because `.claude/settings.local.json` sets `autoMemoryDirectory`; that file is not committed, so a new clone needs it again (see `AGENTS.md`). The repository is public, so write nothing private here: [[personal-github-identity]].
