---
name: wizard
description: Writes an interactive bash script that leads the owner through steps only a person can do - the Apple Developer account, certificates and notarization, GitHub secrets and repository settings, an unfamiliar web console, a one-off migration. Not for steps an agent can do itself.
---

# Wizard

A **wizard** is a bash script that walks a person through a manual procedure, one stage at a time. It opens each page,
says what to click and copy, takes the values, puts them where they belong, asks before anything that cannot be undone,
and shows how many stages are left.

[template.sh](template.sh) has all of that already. **Your job is to scope the procedure and write its stages.** Leave the
library above the `STAGES` marker as it is.

A wizard is made for one run: write it to the scratchpad or another folder outside the repository. It goes to `scripts/`
only when the owner will need it again, and then in a pull request like any other change.

## Where values go

The repository is public, so nothing a wizard captures is written into it.

- **Passwords, keys and certificates for this Mac:** the keychain. For notarization `xcrun notarytool store-credentials
  <profile>` asks for the values itself and stores them; the wizard only runs it and never sees them.
- **What CI needs:** `set_secret` for secrets, `set_var` for the rest.
- **Anything else:** `write_env`, with `ENV_FILE` set to a path outside the checkout. The app and its scripts read no
  `.env`.

## Process

### 1. Scope the procedure

Work out every manual step and every value. Read the repository first: `scripts/`, `.github/workflows/`, and ADR 0005 for
signing and distribution. For a migration: the state now, the state wanted, and what between them cannot be undone.

Show the owner the ordered stages with what each produces. They may add, drop or reorder.

**Done when** every stage has a name and a place in the order, and for each value you know where the person finds it, where it
is stored, and whether it is secret.

### 2. Map each stage

Write the exact path: which page, what to click, where the value is shown, which variable it fills. Web consoles change,
so check the current documentation. Where you still do not know, say so in the stage. Never invent a step.

**Done when** a stranger could follow every stage.

### 3. Write it

Copy `template.sh`, replace the example stage with one `stage` for each step, and set `TOTAL_STAGES`. The helpers are
`stage`, `say`, `step`, `note`, `warn`, `open_url`, `ask`, `ask_secret`, `write_env`, `set_secret`, `set_var`, `pause` and
`confirm`.

- Open the page before asking for its value.
- `ask_secret` for everything secret, `confirm` before everything that cannot be undone, costs money or is public.
- One task for each stage: the screen is cleared between them.
- It runs in the bash 3.2 of macOS: no associative arrays, no `${x,,}`, no `mapfile`.

### 4. Check it and hand it over

- `/bin/bash -n <script>`, `shellcheck -S warning <script>`, `chmod +x <script>`.
- Do not run it: it opens pages and waits for a person. Follow it by reading instead. Every value of step 1 is captured
  and lands where step 1 said, and every `set_secret` name is a `secrets.*` name in a workflow.
- Give the owner the command with the full path. It is started from the checkout, so that `gh` knows the repository, and
  in a terminal of its own, not with the `!` of Claude Code.
