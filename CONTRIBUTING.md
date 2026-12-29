# Contributing

Every change reaches `main` through a pull request, also those of coding agents. The owner decides what is merged, and is
the only one who may go without one.

1. **For anything larger than a small fix, open an issue first.** The app is small on purpose:
   [`features.md`](context/02-requirements/features.md) § Not built says what was left out and why.
2. Work on a branch or a fork. [`AGENTS.md`](AGENTS.md) has the map, the boundaries and the conventions, for people too.
   The ones that matter most: no dependency (the Windows app: only those of ADR 0014), no network code, and text in the
   app in English and Vietnamese. If you do not know Vietnamese, say so in the pull request.
3. Run a copy with notes of its own, so that nothing touches yours: set `STICKY_NOTE_HOME` to an empty folder.
4. Run the checks for the files you changed: [`verification.md`](context/05-guidelines/verification.md). A bug fix has a
   test that failed before it.
5. Open the pull request and fill in its template. "Not checked" is a good answer where it is true. CI has to be green.

Leave real notes, names and local paths out of issues, pictures and commits: everything here is public.

Your contribution is under the [MIT licence](LICENSE) of the project.
