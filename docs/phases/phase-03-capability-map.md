# Phase 3 — capability map

> **Status:** approved 2026-11-13 · module ids and build order for the single Phase 3 spec, [phase-03-ecs-parity-and-scheduling.md](phase-03-ecs-parity-and-scheduling.md)
> **Roadmap:** [Phase 3 — ECS parity and scheduling](../../roadmap.md#phase-3--ecs-parity-and-scheduling)

Phase 3 is about three times Phase 2: about 670 in-scope Bevy tests (596 of `bevy_ecs` already classified as Phase 3 by Phase 2's T1, 20 of `bevy_app`, and the `bevy_tasks`, `bevy_state`, `bevy_transform` and `bevy_diagnostic` tests) and 24 acceptance examples. These parts can be built and checked separately, so Phase 3 is split into modules. Each gets its own spec, plan and todo, in build order. Test counts are estimates from the Phase 2 inventory until each module's spec recounts them.

## Modules

| Module id | Responsibility | Bevy sources (Phase 3 tests, approx.) | Depends on |
|---|---|---|---|
| `tasks` | `volery.tasks` per D12: persistent compute, async-compute and IO pools; blocking `scope` that runs jobs while it waits; batch claiming for `par_iter`; worker index on every job; main-thread queue; `Task[T]` with `poll`; single-threaded mode (`-d volery_single_threaded`); `TaskPoolPlugin` | `bevy_tasks` (18), `task_pool_plugin.rs` (1) | — |
| `executor` | Multi-threaded executor: access-set conflicts as bitsets, dependency counters, no dispatcher thread; main-thread systems (Bevy's `NonSend` replacement); `Query.par_iter`; ambiguity detection; schedule randomisation behind a debug flag; the data-race stress test (exit criterion) | `schedule/executor/*` (23), `query/par_iter`, `batching.rs` | `tasks` |
| `scheduling` | Run conditions and combinators, `distributive_run_if`, `before_weak` / `after_weak` / `chain_weak`, `chain_ignore_deferred`, `ScheduleBuilt`, build passes, piped systems and `In`, one-shot systems and `run_system_cached`, `SystemParamBuilder`, `Deferred`, custom commands, system stepping, D8's `FallbackErrorHandler` | `schedule/*` (≈110), `system/*` (≈95) | `executor` (both executors honour conditions) |
| `ecs-entities` | Required and immutable components, component hooks, observers and events (`On[Add[A]]`, `EntityEvent`, propagation), `EntityRef` / `EntityMut` / entity access, entity cloning, remote reservation, removal detection, `Name`, the `spawn` API | `component/required.rs` (30), `observer/*` (54), `event/*` (25), `world/entity_access` (44), `entity/*` (36), `lib.rs`, `spawn.rs`, `name.rs`, `bundle/tests.rs` (≈60) | `scheduling` (observers run systems with conditions) |
| `relationships` | `ChildOf` / `Children`, custom relationships, linked despawn, hierarchy, event traversal | `relationship/*` (31), `hierarchy.rs` (25) | `ecs-entities` (hooks) |
| `ecs-queries` | `AnyOf`, `Spawned`, `Allow`, `EntityRef` as query data, nested queries, combinations, sort, transmute and join, `QueryBuilder` | `query/*` (≈80) | `ecs-entities` |
| `state` | `volery.state`: `States`, `SubStates`, `ComputedStates`, `OnEnter` / `OnExit` / `OnTransition`, `in_state`, despawn on exit | `bevy_state` (22) | `scheduling`, `relationships` |
| `transform` | `volery.transform`: `Transform`, `GlobalTransform`, propagation with Bevy's static-scene optimisation | `bevy_transform` (12) | `relationships`, `executor` |
| `time-ecs` | `volery.time`'s App parts left from Phase 2: run conditions (`on_timer`, …), delayed commands; the 2 `bevy_time` tests deferred from Phase 2 | `bevy_time` (2) | `scheduling`, `ecs-entities` |
| `diagnostic` | `volery.diagnostic`: frame time, FPS, entity count, log output; `FrameCountPlugin` moves here from `app`; D7's memory diagnostic | `bevy_diagnostic` (3) | `app` (Phase 2) |

Remaining `bevy_app` tests (20: `propagate.rs` 17 with `relationships`, the task-pool and tracker tests with `tasks` and `ecs-entities`) go with the module that provides their feature.

## Build order

```
tasks ── executor ── scheduling ── ecs-entities ─┬─ relationships ─┬─ state
                                                 │                 └─ transform
                                                 ├─ ecs-queries
                                                 └─ time-ecs
diagnostic (any time after Phase 2)
```

The riskiest work comes first: worker threads under V's Boehm GC, and a data-race-free executor (the phase's exit criterion). `scheduling` comes after `executor` so run conditions are built once into both executors rather than retrofitted into the multi-threaded one.

Each module's acceptance examples (the roadmap's list of 24) are assigned in its spec: for example `ecs/parallel_query` to `executor`, `ecs/run_conditions` and `ecs/one_shot_systems` to `scheduling`, `ecs/observers` and `ecs/component_hooks` to `ecs-entities`, the `state/*` examples to `state`, `time/*` to `time-ecs`.

## Files

- This map: `docs/phases/phase-03-capability-map.md`.
- One spec per module: `docs/phases/phase-03-<module-id>.md` (for example `phase-03-tasks.md`).
- Plans and todos per AGENTS.md: `tasks/dd-mm-yy-phase-03-<module-id>-plan.md` and `-todo.md`.
- Phase 3's exit (roadmap): all module gates pass, plus the executor stress test under `-prod` and a sanitizer build.

## Open questions

1. **One spec per module, or one Phase 3 spec?** Phase 2 used one spec with many tasks. At about three times the size, the map proposes one spec per module, each approved before its work starts. Alternatively, a single spec with a section per module.
2. **Review cadence:** stop for your approval of each module's spec (10 stops), or approve the next few specs in one go (for example `tasks`, `executor` and `scheduling` together, since they form one chain)?
3. **Sanitizer:** the exit criterion asks for a sanitizer build. ThreadSanitizer and the Boehm collector may not work together on macOS. If they do not, is a stress test under `-prod` plus a debug-build ownership checker (each column records the system writing it and asserts no overlap) an acceptable substitute? The `executor` spec would settle this with a spike.
