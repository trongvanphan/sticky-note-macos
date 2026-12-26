---
description: Takes issues all the way - specification, plan, build, review by lens, verification, merged pull request - unattended. The advisor agent approves in the owner's place.
argument-hint: <issue>[+<issue>] [<issue> ...]
disable-model-invocation: true
---

Run the full factory for: $ARGUMENTS

If no issue number is given, print how to use the command and stop.

Read `docs/factory/README.md` first. It defines the gates, the limits and what is never done without the owner. By typing
this command the owner has agreed that the pull requests of the issues named here are merged, once `advisor` answers
`ship`, and to nothing else.

For each item, in order:

1. Do what § Before an item says.
2. `planner` changes the specification and writes the plan. Read both yourself, then `advisor` approves or corrects. A
   correction goes back to the same `planner`.
3. Send the tasks one by one, to `implementer` or, for how something looks, to `ui-designer`. Give each its row of the
   plan, the decisions, and the command that proves it. Check the result, then commit.
4. Review as § Review says. Fixes go to the agent that wrote the code. Add the lessons of `reviewer` to its memory: it
   cannot write them itself.
5. `verifier` runs the checks and commits the evidence. A red check is fixed by the agent whose task it was, then
   verified again.
6. Land it as § Landing says.

Finish with the report.
