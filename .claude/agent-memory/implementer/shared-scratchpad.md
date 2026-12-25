# The scratchpad is shared between agents
Agents of one session get the same scratchpad folder. One ran `rm -rf` on `scratchpad/base`, which another had made as a
git worktree for a comparison run. Make a folder of your own with `mktemp -d` inside it, and delete only what you made.
