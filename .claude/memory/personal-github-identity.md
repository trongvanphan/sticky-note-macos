---
name: personal-github-identity
description: This repo is public and personal; commits use the identity set in the repo, never the global one
metadata:
  type: feedback
---
This repository is public under the owner's personal GitHub account. It has a git identity of its own with the GitHub noreply address, which differs from the global one of the owner's Mac.
**Why:** a work address, or anything from the owner's other projects, must not end up in a public repository.
**How to apply:** check `git config user.email` in a new clone or worktree before committing: it must end in `users.noreply.github.com`. Look for private names before pushing, also in memory files. Use `GH_HOST=github.com` with `gh`.
