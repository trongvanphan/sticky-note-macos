---
name: verify-change
description: Chooses the checks a change needs from the paths it touches, runs them and reports the real results. Use before saying that work is done, before a commit that others will build on, before pushing, and when asked to check, test or verify a change in this repository.
---

# Verify a change

1. List what changed, including new files:

   ```bash
   { git diff --name-only "$(git merge-base origin/main HEAD)"; git ls-files --others --exclude-standard; } | sort -u
   ```

2. Read the table in `context/05-guidelines/verification.md` and take every row that matches. It is the only list of
   checks, so do not work from memory.
3. Run them from cheap to expensive: `bash -n` and `shellcheck` for scripts, `scripts/test.sh`, `scripts/build-app.sh`,
   `scripts/render.sh`, `scripts/measure.sh`. When every row matches, `scripts/check.sh` does the tests, the bundle and
   the budgets in one go. One at a time: two builds in one checkout wait for each other.
4. Read the output. Exit code 0 with fewer tests than before is a finding. Open the pictures in `dist/render/` with the
   Read tool.
5. Compare with the acceptance text of the F or N row. A check marked **A** needs the running app (`run-app`).

A new worktree builds everything once, which takes a minute or two. Give the command a long timeout.

## A red result

Find the cause before running it again. These are not the code:

- `Unknown error parsing property list`: someone called `swift build` directly. Use `scripts/swift.sh`.
- `measure.sh` exits with 2: it measured nothing, and the message says why. It needs a session with a screen.
- One budget missed on a busy Mac: run it again when the Mac is quiet. Missed twice, it is the code.

`scripts/install.sh` is not a check. It replaces the owner's app, and comes after the checks passed and the merge (AGENTS.md).

## Report

```
<command>    <passed / failed>    <counts or numbers>
Seen:        <what you saw in which picture or in the app>
Not checked: <what, and why>
```

If code changed after a check, that check is out of date. Run it again or say so.
