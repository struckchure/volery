# Phase 3 — ECS parity and scheduling

> **Status:** approved 2026-11-13 · Mohammed (one spec per phase; development speed first, benchmarks and non-blocking tests deferred to CI and tracked in [`benchmark.md`](../../benchmark.md)).
> **Roadmap:** [Phase 3](../../roadmap.md#phase-3--ecs-parity-and-scheduling) · **Decisions exercised:** D1, D7, D8, D9, D10, D12, D13
> **Bevy reference:** `docs/bevy/01-ecs-data-model.md`, `02-ecs-systems-scheduling.md`, `03-app-runtime.md` §3 (tasks), §5 (state), §6 (transform), §8 (diagnostic)
> **Upstream sources:** Bevy 0.20.1 at `.ref/bevy` (`crates/bevy_ecs`, `bevy_tasks`, `bevy_state`, `bevy_transform`, `bevy_diagnostic`, `bevy_time`, `bevy_app/src/{propagate,task_pool_plugin}.rs`)
> **Module map:** [phase-03-capability-map.md](phase-03-capability-map.md) (module ids and build order; this spec is the single Phase 3 spec)

## 1. Goal

At the end of Phase 3, Volery has the rest of `bevy_ecs` and the crates built directly on it:
- non-conflicting systems run in parallel on a persistent task pool, with no data races;
- run conditions, observers, hooks, required components and relationships work as in Bevy 0.20;
- states, transforms and the core diagnostics run as plugins.

The 24 acceptance examples (§6) run. A user can write:

```v
@[ecs.Required: 'Transform']
struct Player {}

fn (p &Player) on_add(mut w ecs.DeferredWorld, ctx ecs.HookContext) {
	log.info('player ${ctx.entity} added')
}

struct OnDamage {
	ecs.EntityEventBase
	amount int
}

a.add_systems(app.update, ecs.system(Movement{}).run_if(state.in_state(GameState.playing)))
	.add_observer(fn (ev ecs.On[OnDamage], mut q ecs.Query[HealthOf]) ! { ... })
```

## 2. Scope

The scope is the roadmap's Phase 3 list. The modules are those of the [capability map](phase-03-capability-map.md):

| Module | What | Bevy tests (approx.) |
|---|---|---|
| `tasks` | D12 pools (compute, async-compute, IO), blocking `scope` that helps, `par_iter` batch claiming, worker index, main-thread queue, `Task[T]` with `poll`, single-threaded mode, `TaskPoolPlugin` | 19 |
| `executor` | Multi-threaded executor (bitset conflicts, dependency counters, no dispatcher thread), main-thread systems (`NonSend` replacement), `Query.par_iter`, ambiguity detection, debug schedule randomisation | 23 + par_iter |
| `scheduling` | Run conditions and combinators, `distributive_run_if`, weak edges, `chain_ignore_deferred`, `ScheduleBuilt`, build passes, piped systems and `In`, one-shot systems, `run_system_cached`, `SystemParamBuilder`, `Deferred`, custom commands, stepping, `FallbackErrorHandler` | ≈205 |
| `ecs-entities` | Required and immutable components, hooks, observers and events, `EntityRef` / `EntityMut`, cloning, remote reservation, removal detection, `Name`, spawn API | ≈250 |
| `relationships` | `ChildOf` / `Children`, custom relationships, linked despawn, hierarchy, propagation | ≈73 |
| `ecs-queries` | `AnyOf`, `Spawned`, `Allow`, `EntityRef` as data, nested queries, combinations, sort, transmute, join, `QueryBuilder` | ≈80 |
| `state` | `States`, `SubStates`, `ComputedStates`, transitions, `in_state`, despawn on exit | 22 |
| `transform` | `Transform`, `GlobalTransform`, propagation with the static-scene optimisation | 12 |
| `time-ecs` | Timer run conditions, delayed commands; 2 `bevy_time` tests left from Phase 2 | 2 |
| `diagnostic` | Frame time, FPS, entity count, log output, `FrameCountPlugin` moved here, D7 memory diagnostic | 3 |

**Out of scope:** `ParamSet` (n/a, roadmap), function systems (struct systems only, Phase 2 rule), BSN, reflection-based tests (Phase 4).

**Rules for this phase**
- Development speed first. Port the tests a feature needs to be trusted. Tests that don't block implementation are listed in `benchmark.md` (Deferred tests) and run in CI at the end. Benchmarks and stress tests run last, batched, in CI.
- Examples may be adapted to Volery and need not reproduce Bevy's output exactly; where output is deterministic they get `.out` files.
- Generic code stays a thin shim over non-generic code (Phase 2's compile-cost rule).

## 3. Design

- **Tasks (D12).** `volery.tasks.TaskPool` owns N V threads created once. Each sleeps on a semaphore and pulls closures from a mutex-protected queue. `scope(fn (mut s Scope))` blocks; while it waits, the caller runs queued jobs. `par_for(n, batch, fn (start, end, worker))` claims batches with an atomic counter. `spawn_task[T](f) Task[T]` returns a pollable handle. The pools are global (`ComputeTaskPool`, `AsyncComputeTaskPool`, `IoTaskPool`), created by `TaskPoolPlugin` with Bevy's `TaskPoolOptions` thread counts. `-d volery_single_threaded` runs everything inline.
- **Executor.** At build time each system gets a conflict bitset over the other systems, computed from `SystemAccess`. At run time: dependency counters, a ready queue, and an "unstarted and not conflicting with running systems" check done by whichever thread finishes a system (no dispatcher thread). Exclusive and main-thread systems run on the calling (main) thread. Deferred buffers are applied at the sync points Phase 2 inserts. `MultiThreadedExecutor` is the default when more than one worker exists; `SingleThreadedExecutor` stays available.
- **Ownership checker (sanitizer substitute).** ThreadSanitizer is not used with Boehm GC. A debug flag `-d volery_access_check` makes every column and resource record which system is writing it, and asserts at run time that no other system reads or writes it at the same time. The `-prod` stress test plus this checker form the exit criterion.
- **Run conditions** are struct systems whose `run() !bool` returns the result; combinators (`and`, `or`, `nand`, `nor`, `xor`, `xnor`, `not`) wrap them. Conditions are evaluated once per schedule run per system or set, as in Bevy.
- **Observers and hooks.** Hooks are methods on the component (`on_add`, `on_insert`, `on_discard`, `on_remove`, `on_despawn`), found at comptime when the component is registered. Observers are entities holding an erased runner. An observer is a struct system whose first field is `ecs.On[E]`, or a closure.
- **Required components** come from a `required()` method returning `[ecs.require(T{...}), …]`: typed values instead of Bevy's `#[require(T = expr)]` (a struct attribute can only name types, not construct them).
- **Relationships** are pairs of components declared by methods returning each other's zero value (`fn (c ChildOf) relationship_target() Children`, `fn (c Children) relationship() ChildOf`, optional `linked_spawn()`); hooks generated at registration keep both sides in sync, as in Bevy.
- **State** uses V enums or structs as `States`. `StateTransition` runs once before `PreStartup` (already in `Main` since Phase 2). `in_state(s)` is a run condition.
- **Transform** follows Bevy's propagation, with the static-scene optimisation (dirty bits per subtree), and parallel over roots through `par_iter`.

## 4. Dependencies

No C libraries. vlib: `sync`, `sync.stdatomic`, `runtime` (core count). Built on Phase 2's `ecs`, `app`, `time`, `log`, `math`.

## 5. Tasks

Ordered; each lands with its core tests. Others go to `benchmark.md` → Deferred tests.

- [x] **T1 — tasks**: pools, scope, par_for, worker index, main-thread queue, `Task[T]`, single-threaded mode, `TaskPoolPlugin`; core `bevy_tasks` tests.
- [x] **T2 — executor**: multi-threaded executor, main-thread systems, conflict bitsets, ambiguity detection, `Query.par_iter`, access checker; executor tests.
- [x] **T3 — run conditions and scheduling extras**: conditions, combinators, `distributive_run_if`, weak edges, `chain_ignore_deferred`, `ScheduleBuilt`, `FallbackErrorHandler`.
- [x] **T4 — systems extras**: piped systems and `In`, one-shot systems, `run_system_cached`, `Deferred`, custom commands, `SystemParamBuilder`, stepping.
- [x] **T5 — hooks, required and immutable components, removal detection, `Name`**.
- [x] **T6 — observers and events**: `Event`, `EntityEvent`, `On[E]`, lifecycle events `Add` / `Insert` / `Discard` / `Remove` / `Despawn`, propagation, observer run conditions.
- [x] **T7 — entity access**: `EntityRef`, `EntityMut`, `EntityWorldMut` API, cloning, remote reservation, spawn API.
- [x] **T8 — relationships and hierarchy**: `ChildOf`, `Children`, custom relationships, linked despawn, `SpawnWith`, propagation (`bevy_app::propagate`).
- [x] **T9 — queries**: `AnyOf`, `Spawned`, `Allow`, `EntityRef` data, nested queries, combinations, sort, transmute, join, `QueryBuilder`.
- [x] **T10 — state**.
- [x] **T11 — transform**.
- [x] **T12 — time-ecs and diagnostic**: `on_timer` conditions, delayed commands, diagnostics plugins, `FrameCountPlugin` move, memory diagnostic.
- [x] **T13 — acceptance examples** (§6).
- [x] **T14 — stress test, benchmarks, deferred tests** (batched; CI), report, roadmap update.

## 6. Acceptance

| Gate | Passes when |
|---|---|
| E1 — features | Every module of §2 implemented, with its core tests passing |
| E2 — examples | The 24 roadmap examples run (adapted where needed) |
| E3 — exit criterion | Stress test under `-prod` with no race, and with `-d volery_access_check` reporting no overlap (CI) |
| E4 — deferred | Deferred tests and benchmarks of `benchmark.md` run in CI; failures become tasks |
| E5 — checks | `tools/check.vsh` green |

Examples: `ecs/observers`, `ecs/component_hooks`, `ecs/relationships`, `ecs/hierarchy`, `ecs/one_shot_systems`, `ecs/run_conditions`, `ecs/fixed_timestep`, `ecs/parallel_query`, `ecs/error_handling`, `ecs/fallible_params`, `ecs/removal_detection`, `ecs/entity_disabling`, `ecs/immutable_components`, `ecs/delayed_commands`, `ecs/system_stepping`, `state/states`, `state/sub_states`, `state/computed_states`, `state/custom_transitions`, `time/time`, `time/timers`, `time/virtual_time`, `async_tasks/async_compute`, `diagnostics/log_diagnostics`.

## 7. Rust-shaped designs replaced

| Bevy | V |
|---|---|
| async-executor, `Task<T>` futures | Persistent threads, blocking scopes, pollable `Task[T]` (D12) |
| `thread_local!`, `Parallel<T>` | Worker index per job |
| `NonSend` | Main-thread systems + main-thread queue |
| `#[require(...)]`, `#[component(on_add = ...)]` | Struct attribute + methods found at comptime |
| `IntoObserverSystem` for closures | Struct observers or closures with an `On[E]` first parameter |
| `#[derive(States)]`, `#[derive(Relationship)]` | Attributes plus comptime checks |
| ThreadSanitizer | `-d volery_access_check` ownership checker |

## 8. Risks

| Risk | Mitigation |
|---|---|
| Boehm GC with worker threads (stop-the-world, thread registration) | V threads register with the GC; first task is the pool, with a GC stress test deferred to CI |
| V generic bugs across modules (Phase 2 found seven) | Thin shims, builtin accessors by id |
| Data races in the executor | Access checker, stress test |
| Scope too large for the session budget | Core tests only; the rest deferred to CI via `benchmark.md` |

## Results (2026-11-13)

- **E1 — features: met.** Every module of §2 is implemented with its core tests: `tasks/`, `ecs/` (executor, conditions, system extras, stepping, lifecycle, observers, entity access, relationships, query extras), `state/`, `transform/`, `time/` (conditions, delayed commands), `diagnostic/`.
- **E2 — examples: met.** The 24 examples run and are checked against `.out` files by `examples-run` (single-threaded for deterministic output). They are Volery adaptations, as agreed: headless, frame-limited, printing instead of drawing. Bevy's `examples/time/` live in `examples/timing/`, because a directory named `time` under `examples/` shadows vlib's `time` for every example program.
- **E3 — exit criterion: deferred to CI** (stress test under `-prod`, `-d volery_access_check`), tracked in [`benchmark.md`](../../benchmark.md).
- **E4 — deferred tests and benchmarks:** listed in `benchmark.md`, to run in CI.
- **E5 — checks: met** on macOS.

Divergences found while building, all recorded in module comments and `benchmark.md`: required components come from a `required()` method; relationships pair by methods; stepping lives in a `World` field (`set_stepping`) rather than a resource; `InitState[S]` as a plugin hits a V generic bug from `main`, so programs call `state.insert_state`; delayed-command deadlines start one frame later; `FrameCount` stays in `app`. Seven more pinned-V bugs are in `spikes/v_capabilities/README.md`.
