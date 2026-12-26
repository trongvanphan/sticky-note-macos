@AGENTS.md

## Advisor strategy

Decisions that are expensive to undo go to Fable, and most of the typing goes to a cheaper model. Who asks whom depends on
the model of the **main session**.

### Main session weaker than Fable (Haiku, Sonnet, Opus): ask `advisor`

`advisor` runs on Fable and only reads. Ask it:

- before an approach is fixed, when the choice touches the note format, the boundary between the targets, window layers
  and focus, or anything an ADR covers;
- when a requirement can be read in two ways that lead to different behaviour;
- when the same failure has survived two attempts to fix it;
- once before you report a change of more than one file as done. Ask for a VERDICT.

It starts knowing nothing. Give it the goal, the file paths, what you tried with the exact errors, the results of the
checks, and one question. Do not ask it about a typo, a renamed symbol or a task whose steps are already written down.

### Main session on Fable or stronger: delegate to `implementer`

You are the advisor, so do not start one (a factory run does, for its approvals). Do small edits yourself. For a larger task, send `implementer` what should be
true afterwards, its files, your decisions and the command that proves the result.

- It answers `STATUS: BLOCKED` with a question: decide, and answer the **same** agent with SendMessage. A new one would
  have lost what it learned.
- It answers `STATUS: DONE`: read the diff and run the proof yourself before you believe it.
- Tasks run in parallel only when they share no file.

### The other agents

| Work | Agent |
|---|---|
| How something looks or is laid out | `ui-designer` |
| An issue needs a specification and a plan | `planner` |
| A finished diff needs a reader who did not write it | `reviewer` |
| Running the checks and recording the evidence | `verifier` |

Agents do not start agents; the main session does. A skill that brings its own agents may use them outside a factory run.

## Factory

`/factory-lite <issue>` and `/factory-full <issue>` take a GitHub issue to a merged pull request without anyone watching.
The owner types them; do not start one yourself. The process, its limits and its records: `docs/factory/README.md`.
