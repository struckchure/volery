# Agent instructions

## Plans and task lists

Name plan and task-list files in `tasks/` as `dd-mm-yy-<title>-plan.md` and `dd-mm-yy-<title>-todo.md`, not `plan.md` / `todo.md`. Use the date the plan is written and a kebab-case title, usually the phase spec's slug. Example: `tasks/09-11-26-phase-00-spikes-and-skeleton-plan.md`. Each plan keeps its own files, so older plans are never overwritten. Once a plan and its task list are fully complete (every item ticked), move both to `tasks/archive/` with `git mv` and update the links to them.

## Checks

Commits don't wait for a full `v run tools/check.vsh`. Before committing, run `v fmt`, the focused tests of the modules you changed (`v -W test pkg/<module>` or one `_test.v` file) and the examples your change affects, all on the pinned V (`vvm which --strict`). `tools/check.vsh` (layout, imports, formatting, vet, related example builds and every test) stays as a tool: run it when you want the whole picture, or start the manual CI workflow, which runs it on Linux. Commit messages for planned work start with the task id (`T3a: …`).
