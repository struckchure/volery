# Implementation Plan: Phase 3 — ECS parity and scheduling

> **Spec:** [docs/phases/phase-03-ecs-parity-and-scheduling.md](../../docs/phases/phase-03-ecs-parity-and-scheduling.md) (approved 2026-11-13)
> **Task details:** [13-11-26-phase-03-ecs-parity-and-scheduling-todo.md](13-11-26-phase-03-ecs-parity-and-scheduling-todo.md). Task ids match the spec (T1–T14).

## Approach

Development speed first (2026-11-13). Build modules in the capability map's order (tasks → executor → scheduling → entities → relationships, queries, state, transform, time-ecs, diagnostic). Each task ports the tests its feature needs; the rest go to `benchmark.md` → Deferred tests. Benchmarks, the stress test and deferred tests run batched at T14, mostly in CI.

## Definition of done (every task)

- `v run tools/check.vsh` passes on macOS.
- Todo, this index and spec §5 ticked in the same commit; commit message starts with the task id.
- Deferred tests and benchmarks listed in `benchmark.md`.

## Task list

- [x] T1 tasks · [x] T2 executor · [x] T3 run conditions · [x] T4 system extras · [x] T5 hooks / required · [x] T6 observers · [x] T7 entity access · [x] T8 relationships · [x] T9 queries · [x] T10 state · [x] T11 transform · [x] T12 time-ecs, diagnostic · [x] T13 examples · [x] T14 stress, benchmarks, report

Checkpoints: after T4 (scheduling complete), after T9 (ECS parity), at the end.
