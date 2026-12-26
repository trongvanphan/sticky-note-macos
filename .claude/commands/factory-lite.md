---
description: Small, clear issues from plan to merged pull request, unattended and with few agents. The advisor agent approves in the owner's place.
argument-hint: <issue>[+<issue>] [<issue> ...]
disable-model-invocation: true
---

Run the light factory for: $ARGUMENTS

If no issue number is given, print how to use the command and stop.

Read `docs/factory/README.md` first. It defines the gates, the limits and what is never done without the owner. By typing
this command the owner has agreed that the pull requests of the issues named here are merged, once `advisor` answers
`ship`, and to nothing else.

For each item, in order:

1. Do what § Before an item says. If § When lite is not enough applies, skip the issue and say so in the report.
2. Write a short plan yourself. Three criteria are often enough. `advisor` approves it.
3. Build it yourself, test first. Send a change of how something looks to `ui-designer`. Do not use `planner`,
   `implementer`, `reviewer` or `verifier`: for a small change the briefing costs more than the work.
4. Run the checks with the `verify-change` skill on the committed state and write `verification-01.md`.
5. Land it as § Landing says. The VERDICT of `advisor` is the only review here, so ask it to look for lost text first.

Finish with the report.
