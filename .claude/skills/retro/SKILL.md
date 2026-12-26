---
name: retro
description: Looks back at a coding session or a factory item, and proposes what to change so that the next one goes better.
argument-hint: "[session or factory item; default: this session]"
disable-model-invocation: true
---

# Retrospective

Suggest improvements to the **environment** of the agents, not to the app. Subject: $ARGUMENTS

1. Load the `writing-for-agents` skill. It is the style for every file you will propose to change.
2. Read the primary sources. Without a subject, that is this conversation.
   - A factory item: `docs/factory/<item>/plan.md`, above all its Decisions, Record and findings, and the commits.
   - An earlier session: its log, a `.jsonl` file in the folder of this checkout under `~/.claude/projects/`. Search it
     instead of reading it whole. It is private: quote nothing from it in a file of this repository.
3. Look for candidates, one category after the other. Each needs a moment in the session that shows it.
4. Present them, most costly first: what happened, the change, the file it goes to. Mark the one you would do first.
   Change nothing yet.
5. Make the changes the owner picks, on a branch, and open a pull request (`pr`).

The review is complete when every category was looked at, also those where you found nothing.

## Categories

- **Navigation.** The agent took long to find a file, or missed one that depends on another. A line in `AGENTS.md`
  § Where to look or in the repo map may fix it.
- **Automated checks.** The agent made a mistake that a check could have caught. Look first at `scripts/check.sh`,
  `context/05-guidelines/verification.md` and `.github/workflows/ci.yml`: a check that exists and was not run, or not
  asked for, is the finding.
- **Rules.** `reviewer` or `advisor` let a mistake through, or a rule was unclear. A **mechanical** rule (a banned call,
  a forbidden import, a file in the wrong place) becomes a test or a script. Only a **judgement** becomes text, in
  `context/05-guidelines/` or in the agent that needs it.
- **Delegation.** A briefing that had to be repeated, an agent that answered `BLOCKED` for something it could have been
  told, work the session did again. Fix the agent's definition in `.claude/agents/` or the table in `CLAUDE.md`.
- **Permissions.** A command that was refused or asked about without need, or one that should have been. See
  `.claude/settings.json` and `.claude/factory/`.
- **Tool economy.** An expensive call that could be cheaper: a long log read whole, all tests where a filter was enough,
  a build started twice.
- **Information.** Something the agent needed and could not see: a log, a picture, a state of the app.
- **No-ops.** Lines in `AGENTS.md`, `CLAUDE.md`, skills or agents that change nothing in how an agent behaves. Removing
  is as good a result as adding.

## Where a lesson goes

| Lesson | Place |
|---|---|
| Every session needs it | `AGENTS.md`; `CLAUDE.md` if only Claude Code needs it. Each line costs in every session |
| Needed for one kind of work | the skill or the guideline for that work |
| One agent needs it | its definition, or its memory in `.claude/agent-memory/` |
| A wish of the owner, or a fact the repository does not show | `.claude/memory/` |
| A decision and its reason | `docs/build-log.md` |

The implementer has the least room in its context: it explores, writes and debugs. The reviewer gets a diff. So a rule
about how code should look belongs to the reviewer first.
