# Agent instructions

## Plans and task lists

Name plan and task-list files in `tasks/` as `dd-mm-yy-<title>-plan.md` and `dd-mm-yy-<title>-todo.md`, not `plan.md` / `todo.md`. Use the date the plan is written and a kebab-case title, usually the phase spec's slug. Example: `tasks/09-11-26-phase-00-spikes-and-skeleton-plan.md`. Each plan keeps its own files, so older plans are never overwritten. Once a plan and its task list are fully complete (every item ticked), move both to `tasks/archive/` with `git mv` and update the links to them.

## Checks

Run `v run tools/check.vsh` before every commit: it runs on the pinned, patched V that [vvm](https://github.com/struckchure/vvm) builds from `.v-version` and `.v-patches/` (`vvm which --strict`), and checks the layout (no root `v.mod`), formatting, vet, builds of the examples related to the changes (examples are not run as tests) and `v -W test`. Commit messages for planned work start with the task id (`T3a: …`).
