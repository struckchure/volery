# Phase 2 tasks

Plan: [tasks/12-11-26-phase-02-ecs-core-and-headless-app-plan.md](12-11-26-phase-02-ecs-core-and-headless-app-plan.md) · Spec: [docs/phases/phase-02-ecs-core-and-headless-app.md](../docs/phases/phase-02-ecs-core-and-headless-app.md)

Every task also meets the Definition of done in the plan. Sizes: S = 1–2 files, M = 3–5 files. Upstream paths: Bevy = `.ref/bevy/crates`, benchmarks = `.ref/bevy/benches/benches/bevy_ecs`. The Phase 0 prototype in `spikes/ecs/` is the reference for D1, D9, D10 and D13; it is read, not edited.

---

## Part A: data model

### T1: Test inventory of `bevy_ecs` and `bevy_app`

**Description:** Classify every `#[test]` in `bevy_ecs/src` (1,023) and `bevy_app/src` (54) as Phase 2, Phase 3 or not applicable, so the gates have exact counts and each later task knows which tests it ports.

**Acceptance criteria:**
- [ ] `ecs/README.md` and `app/README.md` created, each with an inventory table per upstream file: test name, line, phase (2 / 3 / n/a), reason for n/a (Rust-only mechanics such as lifetimes, `ParamSet`, `Send`, compile-fail doc tests), and the Volery task that ports it
- [ ] Per-file and total Phase 2 counts filled into spec §6 (gates B1, B2) and the T-tasks below
- [ ] The spike tests worth carrying over (D1, D9, D10, D13 evidence) listed with their target task

**Verification:**
- [ ] Every `#[test]` counted once: the table totals equal `grep -c '#\[test\]'` per file
- [ ] `v run tools/check.vsh`

**Dependencies:** None
**Files:** `ecs/README.md`, `app/README.md`, `docs/phases/phase-02-ecs-core-and-headless-app.md`
**Size:** M

### T2: Entities and the allocator

**Description:** `Entity` (index + generation, Bevy's bit layout, ordering and display), the allocator with Bevy 0.20's reuse rule, reservation for commands, and entity hash collections.

**Acceptance criteria:**
- [ ] `Entity` with `index()`, `generation()`, `to_bits()`, `from_bits()`, `placeholder`, `str()` as Bevy (`5v0`); ordering by generation, then descending index
- [ ] Allocator: freed indices reused only after 128 frees accumulate, last in first out; generations bump on free; `reserve` for commands, flushed before use
- [ ] `EntityHashMap[V]` / `EntityHashSet` (wrappers over V maps keyed by `to_bits()`)
- [ ] T1's Phase 2 tests of `entity/mod.rs` and `entity/entity_set.rs` ported

**Verification:**
- [ ] `V_MACOS_V3_NO_FALLBACK=1 v -W test ecs`

**Dependencies:** T1
**Files:** `ecs/entity.v`, `ecs/allocator.v`, `ecs/entity_set.v`, `ecs/entity_test.v`
**Size:** M

### T3a: Component registry and table storage

**Description:** First-use registration (D13) as a thin generic shim over non-generic code, the component descriptor from comptime, and tables with D7 column memory.

**Acceptance criteria:**
- [ ] `register_component[T]()` is the only generic step: it builds a `ComponentInfo` (name, size, alignment, scanned or not, storage kind, immutability flag, drop-free) and hands it to non-generic code; dense `ComponentId` per world
- [ ] Attribute schemas `@[ecs.SparseSet]`, `@[ecs.Immutable]`, `@[ecs.Bundle]` declared under `-W`
- [ ] Columns: `malloc_noscan` when `!isreftype(T)`, GC-scanned otherwise; `added` / `changed` tick arrays noscan; swap-remove keeps rows dense
- [ ] Tables: struct-of-arrays rows with an `entities` array; move a row between tables
- [ ] T1's Phase 2 tests of `storage/table/mod.rs`; the spike's GC-survival test for reference columns

**Verification:**
- [ ] `v -W test ecs`; a GC stress test (`gc_collect` between inserts) keeps string components intact

**Dependencies:** T2
**Files:** `ecs/component.v`, `ecs/column.v`, `ecs/table.v`, `ecs/storage_test.v`
**Size:** M

### T3b: Sparse sets, archetypes and cached edges

**Description:** Sparse-set storage for `@[ecs.SparseSet]` components, archetypes (table plus sparse components), and the insert / remove edges cached per bundle.

**Acceptance criteria:**
- [ ] `SparseSet` per component: dense values plus sparse index array (noscan), ticks alongside
- [ ] `Archetype`: id, table id, component set (sorted ids), entity list with table rows; archetype lookup by component set
- [ ] Edges: `insert bundle B` and `remove bundle B` from each archetype cached after first use
- [ ] T1's Phase 2 tests of `storage/sparse_set.rs`, archetype tests from `lib.rs`

**Verification:**
- [ ] `v -W test ecs`

**Dependencies:** T3a
**Files:** `ecs/sparse_set.v`, `ecs/archetype.v`, `ecs/archetype_test.v`
**Size:** M

### T4a: World operations and bundles

**Description:** `World` with the immediate API and D10 bundles.

**Acceptance criteria:**
- [ ] `spawn`, `spawn_empty`, `spawn_batch`, `insert`, `remove`, `take`, `get`, `get_mut`, `despawn`, `contains`, `entities().len()`, `clear_entities`, `increment_change_tick`
- [ ] `@[ecs.Bundle]` flattening (flat, embedded, named nested), field defaults, one archetype move per spawn or insert, duplicate component error at the bundle type's first use, missing-attribute warning in debug builds
- [ ] T1's Phase 2 tests of `bundle/tests.rs`, `world/mod.rs` and `world/entity_access/mod.rs` (insert, remove, get, despawn), plus the spike's D10 tests

**Verification:**
- [ ] `v -W test ecs`

**Dependencies:** T3b
**Files:** `ecs/world.v`, `ecs/bundle.v`, `ecs/world_test.v`, `ecs/bundle_test.v`
**Size:** M

### T4b: Resources as entities, `Disabled`, `despawn_all`

**Description:** Bevy 0.19+'s resource model and default query filters.

**Acceptance criteria:**
- [ ] Resources stored on singleton entities; `insert_resource`, `init_resource` (uses the type's zero value or `T.default()` when present), `remove_resource`, `resource[T]()` (panics with Bevy's message), `get_resource[T]() ?&T`, `resource_mut[T]()`, `contains_resource[T]()`
- [ ] A new `World` holds the same resource entities Bevy's does; resource entities appear in unfiltered `Query[Entity]` scans
- [ ] `Disabled`, `DefaultQueryFilters`; `despawn_all[F]()` with a filter struct
- [ ] T1's Phase 2 tests of `resource.rs`, `entity_disabling.rs` and resource tests in `lib.rs`

**Verification:**
- [ ] `v -W test ecs`

**Dependencies:** T4a
**Files:** `ecs/resource.v`, `ecs/disabling.v`, `ecs/resource_test.v`
**Size:** M

### T5a: Query plans, terms, access sets, `get` / `single` / `iter`

**Description:** D1 queries over a non-generic `QueryPlan`.

**Acceptance criteria:**
- [ ] `Query[D]` classifies `D`'s fields once into a `QueryPlan` (component ids, term kinds, field offsets, read / write / with / without sets); archetype matching and filter resolution are non-generic
- [ ] Terms: `&T`, `?&T`, `Entity`, `With`, `Without`, `Or`, `Has` (`Added`, `Changed`, `Ref`, `Mut` arrive in T6); default query filters applied unless `D` mentions the filtered component
- [ ] B0001 conflict check naming both fields; `Without` makes queries disjoint
- [ ] `get`, `get_mut`, `get_many_mut` (`AliasedMutability`), `single`, `single_mut` (`QuerySingleError`), `iter`, `is_empty`, `contains`, `count`; new archetypes picked up after creation
- [ ] T1's Phase 2 tests of `query/state.rs`, `query/mod.rs`, `query/fetch.rs`, `query/access.rs`; the spike's D1 query tests

**Verification:**
- [ ] `v -W test ecs`; writing a read-only field is a compile error (fixture as in the spike)

**Dependencies:** T4b
**Files:** `ecs/query.v`, `ecs/query_plan.v`, `ecs/filters.v`, `ecs/access.v`, `ecs/query_test.v`
**Size:** M

### T5b: Two-level cursor, `iter_many`, `each`, chunks; early numbers

**Description:** The iteration tiers, with the cursor redesigned per spec §3.5, and the first measurements of the two Phase 0 shortfalls.

**Acceptance criteria:**
- [ ] `iter_mut()` cursor: per-row step from locals, archetype step out of line; same results as the spike's tiers
- [ ] `iter_many(entities)`, `each(fn)`, `chunks()` / `chunks_mut()` (array views, `nogrow | nofree`); chunks reject `Added` / `Changed`
- [ ] `ecs/bench/` with `iter_simple` (hand loop, cursor, `each`, chunks; 10k and 1M); `tools/bench.vsh ecs` points at it, the spike suite renamed `ecs-spike`
- [ ] The compile-cost generator ported to `ecs/bench/compile_cost.vsh` against `volery.ecs`; numbers in `ecs/README.md`
- [ ] T1's Phase 2 tests of `query/iter.rs`

**Verification:**
- [ ] `v -W test ecs`; `v run tools/bench.vsh ecs`; `v run ecs/bench/compile_cost.vsh`

**Dependencies:** T5a
**Files:** `ecs/iter.v`, `ecs/chunks.v`, `ecs/bench/main.v`, `ecs/bench/compile_cost.vsh`, `tools/bench.vsh`
**Size:** M

### T6: Change detection

**Description:** D9 on the real storage, plus Bevy's tick clamping.

**Acceptance criteria:**
- [ ] `Tick`, wrapping `is_newer_than`, world tick advanced per system run (and by `increment_change_tick`); `check_change_ticks` clamps ticks older than `CHECK_TICK_THRESHOLD` (518,400,000) as Bevy does
- [ ] `Added`, `Changed`, `Ref[T]`, `Mut[T]` (`get`, `get_mut`, `set_changed`, `set_if_neq`, `bypass`); plain `mut:` fields mark every yielded row; `iter` never marks; `each` and `chunks_mut` mark in bulk
- [ ] Resource ticks (`Res.is_changed()`, `is_added()`) through the resource entity's column
- [ ] T1's Phase 2 tests of `change_detection/mod.rs`; the spike's D9 tests and the `change_detection` port

**Verification:**
- [ ] `v -W test ecs`; per-row marking cost in `ecs/README.md`

**Dependencies:** T5b
**Files:** `ecs/ticks.v`, `ecs/change_detection.v`, `ecs/change_test.v`
**Size:** M

## Checkpoint A: data model and queries

- [ ] World, storage, query and change-detection tests from T1's list pass
- [ ] Cursor and compile-cost numbers from T5b against spec §6; a plan if either is past its trigger
- [ ] Review with you

---

## Part B: systems, commands, messages, schedules

### T7a: System params

**Description:** The `SystemParam` interface and every Phase 2 param.

**Acceptance criteria:**
- [ ] `SystemParam` (`init_param`, `fetch_param`, access reporting); field classification once per system type into a non-generic `SystemMeta`
- [ ] `Query`, `Single` and `Populated` (return `Skipped`), `Res`, `ResMut`, `ecs.WorldAccess` (exclusive in `mut:`, read-all otherwise; exclusive with other params rejected), param groups, local-state fields, `@[optional]` params
- [ ] Conflicts between params rejected at init with both field names
- [ ] T1's Phase 2 tests of `system/system_param.rs`; the spike's D1 system tests

**Verification:**
- [ ] `v -W test ecs`

**Dependencies:** T6
**Files:** `ecs/system_param.v`, `ecs/params.v`, `ecs/system_param_test.v`
**Size:** M

### T7b: System configs, `run_system_once`, errors and the default handler

**Description:** `ecs.system[T]` and the D8 baseline.

**Acceptance criteria:**
- [ ] `ecs.system[T](s T) SystemConfig` builds a type-erased system (struct systems only); `World.run_system_once[T](s)` runs one with its params
- [ ] `EcsError` (message, context, severity, cause), `Skipped`; the default handler logs through `volery.log` and panics on `.panic` severity, ignores `Skipped`
- [ ] Compile cost rerun with systems; numbers in `ecs/README.md`
- [ ] T1's Phase 2 tests of `system/mod.rs` and `system/system.rs`

**Verification:**
- [ ] `v -W test ecs`; `v run ecs/bench/compile_cost.vsh`

**Dependencies:** T7a
**Files:** `ecs/system.v`, `ecs/error.v`, `ecs/system_test.v`
**Size:** M

### T8: Commands

**Description:** Deferred world changes per D10, applied by the caller (sync points arrive in T10b).

**Acceptance criteria:**
- [ ] `Commands` param over one scanned queue; `spawn`, `spawn_empty`, `entity(e)`, `insert_resource`, `remove_resource`, `queue(fn (mut w World))`; `EntityCommands` `insert`, `remove`, `despawn`, `id()`
- [ ] Consecutive commands on one entity merge (one archetype move); ids reserved at queue time; commands on a despawned entity return an `EcsError` to the handler instead of panicking (D8)
- [ ] `World.flush()` / `apply_deferred` for a system's queue
- [ ] T1's Phase 2 tests of `system/commands/mod.rs` and `world/command_queue.rs`; the spike's D10 command tests

**Verification:**
- [ ] `v -W test ecs`

**Dependencies:** T7b
**Files:** `ecs/commands.v`, `ecs/command_queue.v`, `ecs/commands_test.v`
**Size:** M

### T9: Messages

**Description:** Bevy's double-buffered messages.

**Acceptance criteria:**
- [ ] `Messages[T]` resource (two buffers, running counter, `update()`), `MessageReader[T]` (own cursor, `read`, `len`, `is_empty`, `clear`), `MessageWriter[T]` (`write`, `write_batch`, `write_default`), `MessageMutator[T]`
- [ ] `World.add_message[T]()`, `message_update_system`; unread messages dropped after two updates; a `ShouldUpdateMessages` hook for `TimePlugin` (T12)
- [ ] T1's Phase 2 tests of `message/*.rs`

**Verification:**
- [ ] `v -W test ecs`

**Dependencies:** T8
**Files:** `ecs/message.v`, `ecs/message_test.v`
**Size:** S

### T10a: Labels, sets and the schedule graph

**Description:** Ordering for the single-threaded executor (resolved question 1).

**Acceptance criteria:**
- [ ] `schedule_label(name)` (interned), `set[E](e E)`, `system_set[T]()`
- [ ] `SystemConfig` `before`, `after`, `in_set`; `chain([...])`; `configure_sets` with `before` / `after` / `chain_sets`
- [ ] Graph build: deterministic topological sort (Kahn, ties by insertion order); cycles reported with the names on the cycle; sets flattened to systems
- [ ] T1's Phase 2 tests of `schedule/graph/dag.rs`, `schedule/set.rs` and the ordering tests of `schedule/schedule.rs` and `schedule/mod.rs`

**Verification:**
- [ ] `v -W test ecs`

**Dependencies:** T9
**Files:** `ecs/label.v`, `ecs/schedule_graph.v`, `ecs/schedule_test.v`
**Size:** M

### T10b: Single-threaded executor, sync points, `Schedules`

**Description:** Running schedules with Bevy's deferred-apply rules.

**Acceptance criteria:**
- [ ] `Schedule` (systems, configs, rebuilt when changed), `Schedules` resource, `World.run_schedule(label)`, `add_systems` on a schedule
- [ ] Single-threaded executor: runs in sorted order, advances ticks, sends errors to the handler, applies commands at automatic sync points (ordering edge after a system with deferred params) and at the end of each run
- [ ] T1's remaining Phase 2 tests of `schedule/*.rs` and `schedule/executor/mod.rs`

**Verification:**
- [ ] `v -W test ecs`

**Dependencies:** T10a
**Files:** `ecs/schedule.v`, `ecs/executor.v`, `ecs/executor_test.v`
**Size:** M

## Checkpoint B: ECS complete (gate B1)

- [ ] Every Phase 2 `bevy_ecs` test from T1's list passes, plus the carried-over spike tests
- [ ] Review with you

---

## Part C: App and plugins

### T11a: `App`, `Plugin`, `PluginGroup`

**Description:** Bevy's App and plugin model in V.

**Acceptance criteria:**
- [ ] `app.new()`, `add_plugins` (plugin or group), `add_systems`, `configure_sets`, `insert_resource`, `init_resource`, `add_message`, `world()`, `update()`
- [ ] `Plugin` interface (`build`); `ready`, `finish`, `cleanup`, `name`, `is_unique` found by comptime when present; adding a unique plugin twice is an error with Bevy's message
- [ ] `PluginGroup` builder: `add`, `set[T]`, `disable[T]`, `add_before[T]`, `add_after[T]`
- [ ] T1's Phase 2 tests of `bevy_app/src/app.rs` and `plugin_group.rs`

**Verification:**
- [ ] `v -W test app`

**Dependencies:** T10b
**Files:** `app/app.v`, `app/plugin.v`, `app/plugin_group.v`, `app/app_test.v`, `app/plugin_group_test.v`
**Size:** M

### T11b: `Main` / `FixedMain`, `ScheduleRunnerPlugin`, `AppExit`, small plugins

**Description:** The frame structure and the headless runner.

**Acceptance criteria:**
- [ ] `Main` runs `PreStartup` (after the `StateTransition` slot), `Startup`, `PostStartup` once, then `First`, `PreUpdate`, `StateTransition` slot, `RunFixedMainLoop`, `Update`, `SpawnScene` slot, `PostUpdate`, `Last`; `MainScheduleOrder` and `FixedMainScheduleOrder` editable resources; `FixedMain` order (`FixedFirst` … `FixedLast`)
- [ ] `AppExit` message (`success`, `error(code)`); `run() AppExit`; `ScheduleRunnerPlugin.run_once()` and `run_loop(wait)`
- [ ] `FrameCountPlugin` (`FrameCount` resource, wraps), `PanicHandlerPlugin` (no-op), `TerminalCtrlCHandlerPlugin` (first Ctrl-C writes `AppExit`)
- [ ] Remaining T1 Phase 2 tests of `bevy_app`

**Verification:**
- [ ] `v -W test app`

**Dependencies:** T11a
**Files:** `app/main_schedule.v`, `app/runner.v`, `app/exit.v`, `app/plugins.v`, `app/main_schedule_test.v`
**Size:** M

### T12: `TimePlugin`, `LogPlugin`, plugin groups

**Description:** Wire Phase 1's `time` and `log` into the App.

**Acceptance criteria:**
- [ ] `volery.time`: `TimePlugin` inserts `Time`, `Time[Real]`, `Time[Virtual]`, `Time[Fixed]`, `TimeUpdateStrategy`; `time_system` in `First`; `run_fixed_main_schedule` in `RunFixedMainLoop`; `ShouldUpdateMessages` gating
- [ ] `volery.log.plugin`: `LogPlugin` (level, filter, custom layer hook as Bevy's fields allow)
- [ ] `volery.minimal_plugins()` (`FrameCountPlugin`, `TimePlugin`, `ScheduleRunnerPlugin`) and the headless `default_plugins()` (`PanicHandlerPlugin`, `LogPlugin`, `FrameCountPlugin`, `TimePlugin`, `ScheduleRunnerPlugin`, `TerminalCtrlCHandlerPlugin`), both `PluginGroup`s
- [ ] The 5 `bevy_time` tests deferred from Phase 1 ported

**Verification:**
- [ ] `v -W test time`, `v -W test log`, `v -W test app`

**Dependencies:** T11b
**Files:** `time/plugin.v`, `time/plugin_test.v`, `log/plugin/plugin.v`, `volery.v`, `docs/modules.md`
**Size:** M

---

## Part D: examples, benchmarks, report

### T13a: Simple examples and the `examples-run` check step

**Description:** Port six examples and make `check.vsh` run them.

**Acceptance criteria:**
- [ ] `examples/hello_world.v`, `examples/ecs/startup_system.v`, `examples/ecs/system_param.v`, `examples/app/headless.v`, `examples/app/plugin.v`, `examples/app/plugin_group.v`, each with a `.out` file holding Bevy's output (deterministic where needed, noted in a header comment)
- [ ] `check.vsh` `examples-run` step: runs every example with a `.out` next to it and diffs the output
- [ ] `examples/app/skeleton.v` (Phase 0) kept or replaced by the real App

**Verification:**
- [ ] `v run tools/check.vsh`

**Dependencies:** T12
**Files:** the six examples and `.out` files, `tools/check.vsh`
**Size:** M

### T13b: `ecs_guide`, `change_detection`, `message`

**Description:** The three larger examples.

**Acceptance criteria:**
- [ ] `examples/ecs/ecs_guide.v` (sets, `chain`, `after`, resources, commands, local state, `AppExit` from a writer), `examples/ecs/change_detection.v`, `examples/ecs/message.v`, with `.out` files; randomness seeded and time manual, the changes listed in `ecs/README.md`

**Verification:**
- [ ] `v run tools/check.vsh`

**Dependencies:** T13a
**Files:** three examples and `.out` files, `ecs/README.md`
**Size:** M

### T14a: Benchmark ports and compile cost

**Description:** The baseline the spec asks for.

**Acceptance criteria:**
- [ ] Ports with Bevy's data and names: `iteration` (`iter_simple`, `iter_frag`), `bundles/spawn_many`, `components/add_remove_table` and `_sparse_set`, `components/insert_simple`, `world` get, `change_detection` added / changed, `scheduling` (empty systems), commands spawn / insert / despawn, `events` send / iter (messages)
- [ ] Table in `ecs/README.md` (Apple M4, `-prod -nocache`, median of 11) against spec §6 targets; compile cost final number
- [ ] A miss past its trigger has an explanation and a plan

**Verification:**
- [ ] `v run tools/bench.vsh ecs`; `v run ecs/bench/compile_cost.vsh`

**Dependencies:** T10b (iteration parts can start after T6)
**Files:** `ecs/bench/*.v`, `ecs/README.md`
**Size:** M

### T14b: GC mode comparison and default

**Description:** D7's open measurement.

**Acceptance criteria:**
- [ ] Stress test: 10k entities with plain and reference-holding components, spawning and despawning a share each frame, 2,000 frames; frame time p50 / p99 / max under `-gc boehm_full_opt` and `-gc boehm_incr_opt`
- [ ] Default chosen from the numbers (`boehm_full_opt` if inconclusive, resolved question 5) and documented in `ecs/README.md` and `docs/features.md`

**Verification:**
- [ ] `v run tools/bench.vsh ecs-gc`

**Dependencies:** T14a
**Files:** `ecs/bench/gc_stress.v`, `tools/bench.vsh`, `ecs/README.md`, `docs/features.md`
**Size:** S

### T15: Report

**Acceptance criteria:**
- [ ] `ecs/README.md` and `app/README.md`: parity notes, divergences, inventory with done marks, benchmark tables
- [ ] Spec §6 gates B1–B5 ticked with links (B5 after CI on your push); roadmap Phase 2 status and `docs/modules.md` updated

**Verification:**
- [ ] Review with you

**Dependencies:** all
**Files:** `ecs/README.md`, `app/README.md`, `docs/phases/phase-02-ecs-core-and-headless-app.md`, `roadmap.md`, `docs/modules.md`
**Size:** M

## Phase 2 exit

- [ ] Gates B1–B5 ticked in the spec with links to results
- [ ] Roadmap and `docs/modules.md` updated; review with you
