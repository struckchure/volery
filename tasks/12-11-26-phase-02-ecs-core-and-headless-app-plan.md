# Implementation Plan: Phase 2 — ECS core and headless App

> **Spec:** [docs/phases/phase-02-ecs-core-and-headless-app.md](../docs/phases/phase-02-ecs-core-and-headless-app.md) (approved 2026-11-12)
> **Task details:** [tasks/12-11-26-phase-02-ecs-core-and-headless-app-todo.md](12-11-26-phase-02-ecs-core-and-headless-app-todo.md). Task ids match the spec (T1–T15); spec tasks too large for one session are split with letter suffixes (T3a, T3b, …). A spec task is ticked in the spec once all its parts are done.

## Overview

Phase 2 builds `volery.ecs` (a single-threaded ECS with Bevy 0.20.1's data model and the D1/D9/D10/D13 designs proven in `spikes/ecs/`) and `volery.app` (App, plugins, `Main` / `FixedMain`, the schedule runner), wires in `TimePlugin` and `LogPlugin`, and ports nine Bevy examples as acceptance tests. It ends at milestone M1, Headless ECS. The two Phase 0 shortfalls, cursor speed (7.8× a hand loop) and compile cost (15.8 s for 100 systems), are designed for from the start and measured early, not at the end.

## Architecture decisions (from the spec)

- **D1 struct queries and systems; struct systems only** (resolved question 3). Write access from the `mut:` section; non-param fields are local state; param groups are structs of params; `ecs.WorldAccess` in `mut:` makes a system exclusive.
- **Thin generic shims.** Per query or system type, the generic code builds a non-generic plan once (`QueryPlan`, `SystemMeta`) and fills items; everything else is shared code. This is Bevy's `register.rs` approach and the answer to the compile-cost miss.
- **Two-level cursor.** The outer step (next archetype) is out of line; the per-row step works from locals.
- **Memory per D7.** Plain-value columns, ticks, entity records and sparse arrays in `malloc_noscan`; reference-holding columns and the command queue in scanned memory.
- **Resources are entities** (Bevy 0.19+): resource change detection is component change detection.
- **Labels are interned values** (`ecs.schedule_label('Update')`, `ecs.set(enum_value)`, `ecs.system_set[T]()`).
- **Ordering subset in Phase 2** (resolved question 1): `before` / `after`, `chain`, `in_set`, `configure_sets`, automatic sync points, deterministic topological sort on a single-threaded executor.
- **`FixedMain` in Phase 2** (resolved question 2); `LogPlugin` in `volery.log.plugin` (question 4); GC default `boehm_full_opt` unless the numbers say otherwise (question 5).
- **Import graph:** `log, platform, utils ← ecs ← app ← time, log.plugin ← volery`. `ecs` and `app` never import `volery.time`.

## Definition of done (every task)

- `v run tools/check.vsh` passes on macOS (Linux runs in CI only, at your pushes).
- Ported tests keep their upstream names and cite file and line; T1's inventory marks them as done.
- `ecs/README.md` or `app/README.md` lists any parity note or divergence the task introduced.
- All three task lists are updated in the same commit: the todo, this plan's index, and the spec's §5.
- One commit per task, message prefixed with the task id (`T5a: …`). Nothing under `.ref/`, `thirdparty/` or `spikes/ecs/` is edited, except `spikes/v_capabilities` to pin new V bugs.

## Task list

### Part A: data model
- [x] T1: Test inventory of `bevy_ecs` and `bevy_app` (295 Phase 2 tests: 268 `bevy_ecs`, 27 `bevy_app`)
- [x] T2: Entities and the allocator
- [x] T3a: Component registry and table storage
- [x] T3b: Sparse sets, archetypes and cached edges
- [x] T4a: World operations and bundles
- [x] T4b: Resources as entities, `Disabled`, `despawn_all`
- [x] T4c: Batch inserts, `insert_if_new`, manual allocation, `WorldId`
- [x] T5a: Query plans, terms, `get` / `single` / `iter`
- [x] T5b: Access sets and conflicts
- [x] T5c: Two-level cursor, `iter_many`, `each`, chunks; early `iter_simple` and compile-cost numbers
- [x] T6: Change detection

### Checkpoint A: data model and queries (after T6)
- [ ] World, storage, query and change-detection tests from T1's list pass
- [ ] Cursor and compile-cost numbers from T5c against the spec's targets; if either misses its trigger, a plan before Part B
- [ ] Review with you

### Part B: systems, commands, messages, schedules
- [x] T7a: System params
- [x] T7b: System access, `WorldAccess`, `SystemState`
- [x] T7c: System configs, `run_system_once`, errors and the default handler
- [x] T8: Commands
- [x] T9: Messages
- [x] T10a: Labels, sets and the schedule graph
- [x] T10b: Single-threaded executor, sync points, `Schedules`

### Checkpoint B: ECS complete (after T10b)
- [x] Gate B1 tests pass (all 267 Phase 2 `bevy_ecs` tests from T1, plus the carried-over spike tests)
- [ ] Review with you

### Part C: App and plugins
- [x] T11a: `App`, `Plugin`, `PluginGroup`
- [x] T11b: `Main` / `FixedMain`, `ScheduleRunnerPlugin`, `AppExit`, small plugins
- [x] T12: `TimePlugin`, `LogPlugin`, plugin groups

### Part D: examples, benchmarks, report
- [x] T13a: Simple examples and the `examples-run` check step
- [x] T13b: `ecs_guide`, `change_detection`, `message`
- [x] T14a: Benchmark ports and compile cost
- [x] T14b: GC mode comparison and default
- [x] T15: Report (review with you pending)

### Phase 2 exit
- [ ] Gates B1–B5 ticked in the spec with links to results
- [ ] Roadmap and `docs/modules.md` updated; review with you

## Dependency graph

```
T1 ── T2 ── T3a ── T3b ── T4a ── T4b ── T4c ── T5a ── T5b ── T5c ── T6
T6 ── T7a ── T7b ── T7c ── T8 ── T9 ── T10a ── T10b
T10b ── T11a ── T11b ── T12 ── T13a ── T13b
T10b ── T14a ── T14b
all ── T15
```

T14a's iteration and spawn benchmarks can start after T6; it is listed after Part B so that the commands and messages benchmarks land with it.

## Order and parallelisation

One agent works the list top to bottom. The ECS core is a single dependency chain (each layer uses the one below), so parallel worktrees would not help until Part D, where T13 and T14 are independent.

High-risk items come early: T5c measures the cursor and compile cost before any system code exists, so a redesign at Checkpoint A costs little.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Two-level cursor stays above the 6× trigger | Medium: the convenient path is slow | Measured in T5c; chunks remain the documented fast path (Phase 0 Checkpoint C); decide at Checkpoint A |
| Compile cost stays above 20 s for 100 systems | High: slow builds for every user | Thin-shim rule from T3a on; compile-cost benchmark rerun in T5c, T7c and T14a; instantiation counts in the README |
| V generic or comptime bugs | Medium: each costs a workaround | Pin each in `spikes/v_capabilities`, work around in our code, record in the module README |
| Test volume: T1 found 295 Phase 2 tests and about 40 unlisted APIs | Medium: longer phase | Added to the spec (§2) and split into session-sized tasks (T4c, T5b, T7b); counts per task in the todo |
| Example output depends on randomness and wall-clock time | Low | Fixed seeds and `TimeUpdateStrategy.manual_duration`; the README says what changed |
| GC mode numbers are noisy | Low | Many frames, p50 / p99 / max; default stays `boehm_full_opt` if inconclusive (question 5) |

## Pushes

You push at checkpoints. CI's Linux checks job runs `check.vsh` on amd64, including `examples-run` once T13a adds it. No workflow changes are planned.

## Open questions

None. The spec's five questions were resolved on 2026-11-12.
