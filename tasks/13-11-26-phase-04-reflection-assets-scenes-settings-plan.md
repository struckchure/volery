# Implementation Plan: Phase 4 — Reflection, assets, scenes, settings

> **Spec:** [docs/phases/phase-04-reflection-assets-scenes-settings.md](../docs/phases/phase-04-reflection-assets-scenes-settings.md) (approved 2026-11-13)
> **Task details:** [13-11-26-phase-04-reflection-assets-scenes-settings-todo.md](13-11-26-phase-04-reflection-assets-scenes-settings-todo.md). Task ids match the spec (T1–T16).

## Approach

Development speed first: build in the spec's order (reflect → ecs bridge → asset → image → world_serialization → settings), port the tests each feature needs, defer the rest to CI via `benchmark.md`. Focused tests per task; full `tools/check.vsh` once per batch. T1 (inventory) and T2 (spikes) are folded into the tasks that need them.

## Task list

- [x] T1 inventory · [x] T2 spikes · [x] T3 registry · [x] T4 RON · [x] T5 access · [x] T6 serde + ECS bridge · [x] T7 assets core · [x] T8 server · [x] T9 hot reload + saving · [x] T10 image · [x] T11 decoders · [ ] T12 world serialization · [ ] T13 settings · [ ] T14 round trip · [ ] T15 examples · [ ] T16 report

Checkpoints: after T6, after T10, at the end.
