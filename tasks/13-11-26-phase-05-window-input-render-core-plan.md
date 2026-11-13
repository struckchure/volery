# Implementation Plan: Phase 5 — Window, input, render core

> **Spec:** [docs/phases/phase-05-window-input-render-core.md](../docs/phases/phase-05-window-input-render-core.md) (approved 2026-11-13)
> **Task details:** [13-11-26-phase-05-window-input-render-core-todo.md](13-11-26-phase-05-window-input-render-core-todo.md). Task ids match the spec (T1–T17).

## Approach

Two tracks in parallel (spec §2), two agents in separate worktrees, merged by the lead:
- **Track A — window and input:** T2 window, T3 input, T4 SDL backend, T5 input examples.
- **Track B — render data:** T6 sub-apps and extract, T7 mesh, T8 camera, T9 shader preprocessor.

Then T10–T17 (shader build, render core, pipelines and phases, core pipeline, materials, screenshots, examples, report) on the merged tree, again two at a time where they don't overlap. Development speed first: focused tests per task, full check per batch, deferred tests and benchmarks in `benchmark.md`.

## Task list

- [ ] T1 inventory (folded into tasks) · [ ] T2 window · [ ] T3 input · [ ] T4 SDL backend · [ ] T5 input examples · [ ] T6 extract · [ ] T7 mesh · [ ] T8 camera · [ ] T9 shader preprocessor · [ ] T10 shader build · [ ] T11 render core · [ ] T12 pipelines and phases · [ ] T13 core pipeline · [ ] T14 materials · [ ] T15 screenshots · [ ] T16 examples · [ ] T17 report

Checkpoints: A after T5, B after T13, end.
