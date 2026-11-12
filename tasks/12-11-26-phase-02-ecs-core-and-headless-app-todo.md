# Phase 2 tasks

Plan: [tasks/12-11-26-phase-02-ecs-core-and-headless-app-plan.md](12-11-26-phase-02-ecs-core-and-headless-app-plan.md) · Spec: [docs/phases/phase-02-ecs-core-and-headless-app.md](../docs/phases/phase-02-ecs-core-and-headless-app.md)

Every task also meets the Definition of done in the plan. Sizes: S = 1–2 files, M = 3–5 files. Upstream paths: Bevy = `.ref/bevy/crates`, benchmarks = `.ref/bevy/benches/benches/bevy_ecs`. The Phase 0 prototype in `spikes/ecs/` is the reference for D1, D9, D10 and D13; it is read, not edited.

---

## Part A: data model

Test counts come from T1's inventory ([`ecs/tests_inventory.md`](../ecs/tests_inventory.md), [`app/tests_inventory.md`](../app/tests_inventory.md)), which lists each test with its task. If a test turns out to need an API from a later task, the later task ports it and its row moves. Each task ticks its rows' **Done** column.

### T1: Test inventory of `bevy_ecs` and `bevy_app`

**Description:** Classify every `#[test]` in `bevy_ecs/src` and `bevy_app/src` as Phase 2, Phase 3 or not applicable, so the gates have exact counts and each later task knows which tests it ports.

**Acceptance criteria:**
- [x] `ecs/tests_inventory.md` and `app/tests_inventory.md`: per upstream file, each test's name, line, phase (2 / 3 / 4 / 5 / n/a), task and note (the reason for n/a or a later phase; "adapted" or "spec gap" where relevant); a summary by file. Linked from `ecs/README.md` and `app/README.md`
- [x] Counts: `bevy_ecs` 1,022 tests: 268 Phase 2, 596 Phase 3, 32 Phase 4, 126 n/a; `bevy_app` 54: 27 Phase 2, 20 Phase 3, 2 Phase 5, 5 n/a. Filled into spec §6 (B1, B2) and the tasks below
- [x] APIs the Phase 2 tests use that the spec had not listed added to spec §2 ("Added after the T1 inventory"); two divergences added to §7; large tasks split (T4c, T5b access sets, T7b system access)
- [x] Spike tests to carry over listed with their target task (`ecs/README.md`)

**Verification:**
- [x] Every test counted once: 1,076 rows, matched one to one against the tests extracted from the sources; whole files of later-phase features classified by rule, the rest read test by test (five reviewers in parallel) and spot-checked
- [x] `v run tools/check.vsh`

**Dependencies:** None
**Files:** `ecs/tests_inventory.md`, `app/tests_inventory.md`, `ecs/README.md`, `app/README.md`, `docs/phases/phase-02-ecs-core-and-headless-app.md`
**Size:** M

### T2: Entities and the allocator

**Description:** `Entity` (index + generation, Bevy's bit layout, ordering and display), the allocator with Bevy 0.20's reuse rule, reservation for commands, and entity hash collections.

**Acceptance criteria:**
- [x] `Entity` with `index()`, `generation()`, `to_bits()`, `from_bits()`, `placeholder` (displays `PLACEHOLDER`), `str()` as Bevy (`5v0`, padding as Bevy); ordering by generation, then descending index; `EntityGeneration` `cmp_approx`, `after_versions`, `DIFF_MAX`
- [x] Allocator: freed indices reused only after 128 frees accumulate, last in first out; generations bump on free; `alloc_many`; `reserve` for commands, flushed before use
- [x] `EntityHashMap[V]` / `EntityHashSet` (wrappers over V maps keyed by `to_bits()`); `Entities` meta (generation, location) with Bevy's `get_spawned` errors
- [x] 7 tests (`entity/mod.rs`); spike: `test_freed_index_reused_with_new_generation` (adapted to the 128-free rule)

**Verification:**
- [x] `V_MACOS_V3_NO_FALLBACK=1 v -W test ecs`

**Dependencies:** T1
**Files:** `ecs/entity.v`, `ecs/allocator.v`, `ecs/entity_set.v`, `ecs/entity_test.v`
**Size:** M

### T3a: Component registry and table storage

**Description:** First-use registration (D13) as a thin generic shim over non-generic code, the component descriptor from comptime, and tables with D7 column memory.

**Acceptance criteria:**
- [x] `register_component[T]()` is the only generic step: it builds a `ComponentInfo` (name, size, scanned or not, storage kind, immutability flag; V has no `alignof`, and V's allocators align to 16 bytes) and hands it to non-generic code; dense `ComponentId` per world
- [x] Attribute schemas `@[ecs.SparseSet]`, `@[ecs.Immutable]`, `@[ecs.Bundle]`, `@[ecs.Ignore]` declared under `-W`
- [x] Columns: `malloc_noscan` when `!isreftype(T)`, GC-scanned otherwise; `added` / `changed` tick arrays noscan; swap-remove keeps rows dense; capacity grows to powers of two (256 rows for 200 entities, as Bevy)
- [x] Tables: struct-of-arrays rows with an `entities` array; move a row between tables
- [x] 2 tests (`storage/table/mod.rs`); spike: `test_component_ids_are_dense_and_stable`, `test_descriptor_from_comptime`, `test_columns_grow_past_initial_capacity`, `test_reference_components_survive_gc`

**Verification:**
- [x] `v -W test ecs`; a GC stress test (`gc_collect` between inserts) keeps string components intact

**Dependencies:** T2
**Files:** `ecs/component.v`, `ecs/column.v`, `ecs/table.v`, `ecs/storage_test.v`
**Size:** M

### T3b: Sparse sets, archetypes and cached edges

**Description:** Sparse-set storage for `@[ecs.SparseSet]` components, archetypes (table plus sparse components), and the insert / remove edges cached per bundle.

**Acceptance criteria:**
- [x] `ComponentSparseSet` per component (and Bevy's typed `SparseSet<I, V>` as `SparseSetMap[V]`): dense values plus sparse index array (noscan), ticks alongside
- [x] `Archetype`: id, table id, component set (sorted ids), entity list with table rows; archetype lookup by component set
- [x] Edges: `insert bundle B` and `remove bundle B` from each archetype cached after first use
- [x] 3 tests (`storage/sparse_set.rs`, `bundle/remove.rs`); spike: `test_same_component_set_reuses_archetype`

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T3a
**Files:** `ecs/sparse_set.v`, `ecs/archetype.v`, `ecs/archetype_test.v`
**Size:** M

### T4a: World operations and bundles

**Description:** `World` with the immediate API and D10 bundles.

**Acceptance criteria:**
- [x] `spawn`, `spawn_empty`, `spawn_batch`, `insert`, `remove`, `take` (components and whole bundles), `get`, `get_mut`, `get_many`, `despawn`, `contains`, `entities().len()`, `clear_entities` (resources join in T4b), `increment_change_tick`; errors name the entity that is not spawned
- [x] `@[ecs.Bundle]` flattening (flat, embedded, named nested, empty), field defaults, `@[ecs.Ignore]` fields, one archetype move per spawn or insert, duplicate component error at the bundle type's first use, missing-attribute warning in debug builds
- [x] 23 tests (`lib.rs` 13, `world/entity_access/mod.rs` 7, `world/mod.rs` 2, `world/spawn_batch.rs` 1; `clear_entities` moved to T4b, `world_collections_system` to T7b); spike: `test_spawn_get_and_insert`, `test_despawn_keeps_other_rows_intact`, `test_remove_and_clear_entities` and the D10 bundle tests

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T3b
**Files:** `ecs/world.v`, `ecs/bundle.v`, `ecs/world_test.v`, `ecs/bundle_test.v`
**Size:** M

### T4b: Resources as entities, `Disabled`, `despawn_all`

**Description:** Bevy 0.19+'s resource model and default query filters.

**Acceptance criteria:**
- [x] Resources stored on singleton entities; `insert_resource`, `init_resource` (`from_world` method, else `T.default()`, else the zero value), `remove_resource` (keeps the entity; re-inserting reuses it and its `ComponentId`), `resource[T]()` (panics with Bevy's message), `get_resource[T]() ?&T`, `resource_mut[T]()`, `contains_resource[T]()`, `resource_entity[T]()`, `is_resource_added[T]()` / `is_resource_changed[T]()` (ticks land in T6)
- [x] A new `World` holds the same resource entities Bevy's does; resource entities appear in unfiltered `Query[Entity]` scans
- [x] `Disabled`, `DefaultQueryFilters`, `register_disabling_component[T]` (`despawn_all[F]()` moved to T5a, where filters exist)
- [x] 6 tests (`resource.rs` 2, `lib.rs` 2, `world/mod.rs` 2; the four that need queries moved to T5a and T5b)

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T4a
**Files:** `ecs/resource.v`, `ecs/disabling.v`, `ecs/resource_test.v`
**Size:** M

### T4c: Batch inserts, `insert_if_new`, manual allocation, `WorldId`

**Description:** World APIs found by T1 (spec §2, "Added after the T1 inventory").

**Acceptance criteria:**
- [x] `insert_batch`, `insert_batch_if_new`, `try_insert_batch`, `try_insert_batch_if_new` (errors list the entities that were not spawned); `insert_if_new` for table and sparse components
- [x] `spawn_at` with a manually allocated entity, `despawn_no_free`, `try_despawn_no_free`
- [x] `WorldId`, unique per world (checked by queries and system states in T5a and T7b)
- [x] 9 tests (`lib.rs` 6, `bundle/tests.rs` 2, `world/identifier.rs` 1)

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T4b
**Files:** `ecs/world_batch.v`, `ecs/world_id.v`, `ecs/world_batch_test.v`
**Size:** S

### T5a: Query plans, terms, `get` / `single` / `iter`

**Description:** D1 queries over a non-generic `QueryPlan`.

**Acceptance criteria:**
- [x] `Query[D]` classifies `D`'s fields once into a `QueryPlan` (component ids, term kinds, field offsets); archetype matching and filter resolution are non-generic; a query remembers its `WorldId` and panics on another world
- [x] Terms: `&T`, `?&T`, `Entity`, `With`, `Without`, `Or`, `Has` (`Added`, `Changed`, `Ref`, `Mut` arrive in T6); default query filters applied unless `D` mentions the filtered component (an optional `?&Disabled` does not count)
- [x] `get`, `get_mut`, `get_many`, `get_many_mut` (`AliasedMutability`), `single`, `single_mut` (`QuerySingleError`), `iter`, `is_empty`, `contains`, `count`; new archetypes picked up after creation
- [x] `despawn_all[F]()` with a filter struct (from T4b)
- [x] 38 tests (`lib.rs` 21, `query/mod.rs` 5, `query/state.rs` 5, `world/mod.rs` 2, `world/entity_access/mod.rs` 2, `entity_disabling.rs` 1, `query/error.rs` 1, `system/query.rs` 1); spike: the D1 query tests (covered by the Bevy ports, plus `test_or_filter`); the `values` test helper stays an archetype walk, because V cannot use a generic struct as a query (noted in `ecs/README.md`)

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T4c
**Files:** `ecs/query.v`, `ecs/query_plan.v`, `ecs/filters.v`, `ecs/query_test.v`
**Size:** M

### T5b: Access sets and conflicts

**Description:** The access model the scheduler and the B0001 check rely on, with Bevy's `Or` handling.

**Acceptance criteria:**
- [x] Access sets: component reads and writes, plus filter clauses kept in disjunctive form, so `Or` queries can be proved disjoint; `?&A` is not `With[A]`, `&B` is; `Changed[A]` inside `Or` is a read of `A`
- [x] Conflict checks return the conflicting ids (for B0001 messages naming both fields); two fields of one component in one query struct, one in `mut:`, rejected; two read fields allowed
- [x] 16 tests (`query/access.rs` 11, `query/access_iter.rs` 4, `entity_disabling.rs` 1; the six `system/mod.rs` tests need systems and moved to T7a and T7b)

**Verification:**
- [x] `v -W test ecs`; writing a read-only field is a compile error (fixture as in the spike)

**Dependencies:** T5a
**Files:** `ecs/access.v`, `ecs/access_test.v`
**Size:** M

### T5c: Two-level cursor, `iter_many`, `each`, chunks; early numbers

**Description:** The iteration tiers, with the cursor redesigned per spec §3.5, and the first measurements of the two Phase 0 shortfalls.

**Acceptance criteria:**
- [x] `iter_mut()` cursor: per-row step from registers (items as `base + row`), table step out of line; same results as the spike's tiers (cursor 2.75× a hand loop at 10k)
- [x] `iter_many(entities)` yields `!Item` per entity, `.matched()` keeps hits; `each(fn)`; `chunks()` / `chunks_mut()` (array views, `nogrow | nofree`); chunks reject `Added` / `Changed` and sparse-set fields (error); a `?&T` field yields an empty column where `T` is absent
- [x] `ecs/bench/` with `iter_simple` (hand loop, cursor, `each`, chunks; 10k and 1M); `tools/bench.vsh ecs` points at it, the spike suite renamed `ecs-spike`
- [x] The compile-cost generator ported to `ecs/bench/compile_cost.vsh` against `volery.ecs`; numbers in `ecs/README.md` (7.5 s debug, queries only)
- [x] 11 tests (`lib.rs` 5, `query/fetch.rs` 3, `query/mod.rs` 2, `query/iter.rs` 1); spike: the iteration-tier tests, `test_many_rows_across_growth`

**Verification:**
- [x] `v -W test ecs`; `v run tools/bench.vsh ecs`; `v run ecs/bench/compile_cost.vsh`

**Dependencies:** T5b
**Files:** `ecs/iter.v`, `ecs/chunks.v`, `ecs/bench/main.v`, `ecs/bench/compile_cost.vsh`, `tools/bench.vsh`
**Size:** M

### T6: Change detection

**Description:** D9 on the real storage, plus Bevy's tick clamping.

**Acceptance criteria:**
- [x] `Tick`, wrapping `is_newer_than`, world tick advanced per system run (and by `increment_change_tick`), `last_change_tick`, `clear_trackers`; `check_change_ticks` clamps ticks older than `CHECK_TICK_THRESHOLD` (518,400,000) as Bevy does
- [x] `Added`, `Changed`, `Ref[T]`, `Mut[T]` (`get`, `get_mut`, `set_changed`, `set_if_neq`, `bypass`); plain `mut:` fields mark every yielded row; `iter` never marks; `each` and `chunks_mut` mark in bulk
- [x] Resource ticks (`Res.is_changed()`, `is_added()`, `World.is_resource_added` / `is_resource_changed`) through the resource entity's column
- [x] 9 tests (`lib.rs` 5, `change_detection/mod.rs` 4; the three that run as systems moved to T7a); spike: the D9 tests (the `change_detection` example port is T13b)

**Verification:**
- [x] `v -W test ecs`; per-row marking cost in `ecs/README.md` (1.29×)

**Dependencies:** T5c
**Files:** `ecs/ticks.v`, `ecs/change_detection.v`, `ecs/change_test.v`
**Size:** M

## Checkpoint A: data model and queries

- [x] The Phase 2 tests of T2–T6 pass (127 from the inventory after moves to later tasks) plus their spike tests
- [x] Cursor and compile-cost numbers from T5c against spec §6: cursor 2.75× (target ≤ 3×), chunks 1.14×, marking 1.29×, compile 7.5 s debug (queries only); none past its trigger
- [ ] Review with you

---

## Part B: systems, commands, messages, schedules

### T7a: System params

**Description:** The `SystemParam` interface and every Phase 2 param.

**Acceptance criteria:**
- [x] `SystemParam` (`init_param`, `fetch_param`, access reporting); field classification once per system type into a non-generic `SystemMeta`
- [x] `Query`, `Single` and `Populated` (return `Skipped`), `Res`, `ResMut`, `WorldId`, param groups, local-state fields (initialised with `from_world` when the type has it), `@[optional]` params; a missing resource is a validation failure with Bevy's message
- [x] Conflicts between params rejected at init with both field names (B0001, from T5b's conflict lists)
- [x] 41 tests (the three needing `Commands` moved to T8, `changed_resource_system` to T10b); spike: the D1 system tests

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T6
**Files:** `ecs/system_param.v`, `ecs/params.v`, `ecs/system_param_test.v`
**Size:** M

### T7b: System access, `WorldAccess`, `SystemState`

**Description:** Exclusive and read-all world access, and running params outside a schedule.

**Acceptance criteria:**
- [x] System access is none / shared / exclusive; `ecs.WorldAccess` in `mut:` is exclusive and rejects every other param (including `@[optional]` and empty queries) and a second `WorldAccess`; read-only `WorldAccess` is shared read-all and may sit next to `Commands`
- [x] `ecs.SystemState[P]`: a param struct's state kept across fetches on one world (panics on another world), so `Changed` works between fetches
- [x] 14 tests (`system/access.rs` 11, `system/mod.rs` 3)

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T7a
**Files:** `ecs/system_access.v`, `ecs/system_state.v`, `ecs/system_access_test.v`
**Size:** M

### T7c: System configs, `run_system_once`, errors and the default handler

**Description:** `ecs.system[T]` and the D8 baseline.

**Acceptance criteria:**
- [x] `ecs.system[T](s T) SystemConfig` builds a type-erased system (struct systems only); a built system can be initialised and run on a world; `World.run_system_once[T](s)` returns `RunSystemError` telling `Failed` (validation, e.g. "Resource does not exist") from `Skipped`
- [x] `EcsError` (message, context chain displayed as Bevy does, severity defaulting to `.panic`, cause), `Skipped`; the default handler logs through `volery.log` and panics on `.panic` with Bevy's message ("Encountered an error in system `<name>`: …"), ignores `Skipped`
- [x] Compile cost rerun with systems; numbers in `ecs/README.md` (8.97 s debug)
- [x] 18 tests (`command_processing` moved to T8, `missing_message_error` to T9); spike: `test_spec_example_runs_and_keeps_local_state`

**Verification:**
- [x] `v -W test ecs`; `v run ecs/bench/compile_cost.vsh`

**Dependencies:** T7b
**Files:** `ecs/system.v`, `ecs/error.v`, `ecs/system_test.v`
**Size:** M

### T8: Commands

**Description:** Deferred world changes per D10, applied by the caller (sync points arrive in T10b).

**Acceptance criteria:**
- [x] `Commands` param over one scanned queue; `spawn`, `spawn_empty`, `entity(e)`, `insert_resource`, `insert_resource_if_neq`, `remove_resource`, `despawn_all[F]`, `despawn_all_where`, `queue(fn (mut w World))`; `EntityCommands` `insert`, `insert_if`, `insert_if_new`, `insert_if_new_and`, `insert_if_neq` and `try_` forms, `remove`, `remove_by_id`, `despawn`, `id()`, `entry[T]()` (`or_insert`, `or_default`, `and_modify`, `or_from_world`)
- [x] Consecutive commands on one entity merge (one archetype move); ids reserved at queue time; a command on a missing entity sends an `EcsError` to the handler (despawn of a missing entity at warn severity) instead of panicking (D8)
- [x] A standalone `CommandQueue` (`apply(mut w)`, `append`) and `Commands` over it; `World.flush()` / `apply_deferred` for a system's queue
- [x] 17 tests (`system/commands/mod.rs` 11, `system/system_param.rs` 3, `world/command_queue.rs` 1, `system/mod.rs` 1, `system/system.rs` 1); spike: the D10 command tests

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T7c
**Files:** `ecs/commands.v`, `ecs/command_queue.v`, `ecs/commands_test.v`
**Size:** M

### T9: Messages

**Description:** Bevy's double-buffered messages.

**Acceptance criteria:**
- [x] `Messages[T]` resource (two buffers, running counter, `update()`, `iter_current_update_messages`), `MessageReader[T]` (own cursor, `read`, `len`, `is_empty`, `clear`), `PopulatedMessageReader[T]` (skips the system when empty), `MessageWriter[T]` (`write`, `write_batch` returning ids, `write_default`), `MessageMutator[T]`
- [x] `World.add_message[T]()`, `World.write_message`, `message_update_system`; unread messages dropped after two updates; a `ShouldUpdateMessages` hook for `TimePlugin` (T12)
- [x] 4 tests (`message/messages.rs` 2, `message/message_reader.rs` 1, `system/system_param.rs` 1)

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T8
**Files:** `ecs/message.v`, `ecs/message_test.v`
**Size:** S

### T10a: Labels, sets and the schedule graph

**Description:** Ordering for the single-threaded executor (resolved question 1).

**Acceptance criteria:**
- [x] `schedule_label(name)` (interned), `set[E](e E)`, `system_set[T]()`
- [x] `SystemConfig` `before`, `after`, `in_set`; `chain([...])`, `group([...])` (unordered, usable inside `chain`); `configure_sets` with `before` / `after` / `in_set` (nested sets) / `chain_sets`
- [x] Graph build: deterministic topological sort (Kahn, ties by insertion order); cycles found with Tarjan's SCC and reported with names; hierarchy and dependency cycle errors; `SystemTypeSetAmbiguity`, `CrossDependency`, `SetsHaveOrderButIntersect`; configuring a system type set is a build error (Bevy panics in `configure_sets`); `systems_in_set`
- [x] 29 tests (`schedule/mod.rs` 13, `schedule/graph/dag.rs` 7, `schedule/schedule.rs` 3, `schedule/set.rs` 2, `schedule/graph/graph_map.rs` 2, `schedule/node.rs` 1, `schedule/graph/tarjan_scc.rs` 1)

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T9
**Files:** `ecs/label.v`, `ecs/schedule_graph.v`, `ecs/schedule_test.v`
**Size:** M

### T10b: Single-threaded executor, sync points, `Schedules`

**Description:** Running schedules with Bevy's deferred-apply rules.

**Acceptance criteria:**
- [x] `Schedule` (systems, configs, rebuilt when changed, `auto_insert_apply_deferred` setting), `Schedules` resource, `World.run_schedule(label)`, `add_systems` on a schedule
- [x] Single-threaded executor: runs in sorted order, advances ticks, sends errors to the handler, applies commands at automatic sync points (ordering edge after a system with deferred params), at explicit `ecs.apply_deferred()` systems and at the end of each run
- [x] 20 tests (`schedule/schedule.rs` 9, `schedule/executor/mod.rs` 6, `schedule/mod.rs` 3, `schedule/set.rs` 1, `system/mod.rs` 1; `panic_inside_system` reclassified n/a: a panic ends the process)

**Verification:**
- [x] `v -W test ecs`

**Dependencies:** T10a
**Files:** `ecs/schedule.v`, `ecs/executor.v`, `ecs/executor_test.v`
**Size:** M

## Checkpoint B: ECS complete (gate B1)

- [x] All 267 Phase 2 `bevy_ecs` tests from the inventory pass (268 at T1; `panic_inside_system` reclassified n/a), plus the carried-over spike tests
- [ ] Review with you

---

## Part C: App and plugins

### T11a: `App`, `Plugin`, `PluginGroup`

**Description:** Bevy's App and plugin model in V.

**Acceptance criteria:**
- [x] `app.new()`, `add_plugins` (plugin or group), `add_systems`, `configure_sets`, `insert_resource`, `init_resource`, `add_message`, `world()`, `update()`
- [x] `Plugin` interface (`build`); `ready`, `finish`, `cleanup`, `name`, `is_unique` found by comptime when present; adding a unique plugin twice is an error with Bevy's message
- [x] `PluginGroup` builder: `add`, `set[T]`, `disable[T]`, `add_before[T]`, `add_after[T]`
- [x] `PluginGroup` `contains[T]`, `enabled[T]`, `try_add_before` / `try_add_after` and `_overwrite` forms, re-adding moves a plugin, `add_group` merging; a `fn (mut a App)` is a plugin; Bevy's App rules from spec §2 ("Added after the T1 inventory"); a unique plugin added twice panics with Bevy's message
- [x] 24 tests (`plugin_group.rs` 14, `app.rs` 10)

**Verification:**
- [x] `v -W test app`

**Dependencies:** T10b
**Files:** `app/app.v`, `app/plugin.v`, `app/plugin_group.v`, `app/app_test.v`, `app/plugin_group_test.v`
**Size:** M

### T11b: `Main` / `FixedMain`, `ScheduleRunnerPlugin`, `AppExit`, small plugins

**Description:** The frame structure and the headless runner.

**Acceptance criteria:**
- [x] `Main` runs `PreStartup` (after the `StateTransition` slot), `Startup`, `PostStartup` once, then `First`, `PreUpdate`, `StateTransition` slot, `RunFixedMainLoop`, `Update`, `SpawnScene` slot, `PostUpdate`, `Last`; `MainScheduleOrder` and `FixedMainScheduleOrder` editable resources; `FixedMain` order (`FixedFirst` … `FixedLast`)
- [x] `AppExit` message (`success`, `error(code)`); `run() AppExit`; `ScheduleRunnerPlugin.run_once()` and `run_loop(wait)`
- [x] `FrameCountPlugin` (`FrameCount` resource, wraps), `PanicHandlerPlugin` (no-op), `TerminalCtrlCHandlerPlugin` (first Ctrl-C writes `AppExit`)
- [x] When several `AppExit` messages are written, the first error wins
- [x] 3 tests (`app.rs`)

**Verification:**
- [x] `v -W test app`

**Dependencies:** T11a
**Files:** `app/main_schedule.v`, `app/runner.v`, `app/exit.v`, `app/plugins.v`, `app/main_schedule_test.v`
**Size:** M

### T12: `TimePlugin`, `LogPlugin`, plugin groups

**Description:** Wire Phase 1's `time` and `log` into the App.

**Acceptance criteria:**
- [x] `volery.time`: `TimePlugin` inserts `Time`, `Time[Real]`, `Time[Virtual]`, `Time[Fixed]`, `TimeUpdateStrategy`; `time_system` in `First`; `run_fixed_main_schedule` in `RunFixedMainLoop`; `ShouldUpdateMessages` gating
- [x] `volery.log.plugin`: `LogPlugin` (level, filter, custom layer hook as Bevy's fields allow)
- [x] `volery.minimal_plugins()` (`FrameCountPlugin`, `TimePlugin`, `ScheduleRunnerPlugin`) and the headless `default_plugins()` (`PanicHandlerPlugin`, `LogPlugin`, `FrameCountPlugin`, `TimePlugin`, `ScheduleRunnerPlugin`, `TerminalCtrlCHandlerPlugin`), both `PluginGroup`s
- [x] The 5 `bevy_time` tests deferred from Phase 1: the 3 of `lib.rs` ported; `distributive_run_if_compiles` and `delayed_queues_should_run_with_time_plugin_enabled` moved to Phase 3 (run conditions, delayed commands)

**Verification:**
- [x] `v -W test time`, `v -W test log`, `v -W test app`

**Dependencies:** T11b
**Files:** `time/plugin.v`, `time/plugin_test.v`, `log/plugin/plugin.v`, `volery.v`, `docs/modules.md`
**Size:** M

---

## Part D: examples, benchmarks, report

### T13a: Simple examples and the `examples-run` check step

**Description:** Port six examples and make `check.vsh` run them.

**Acceptance criteria:**
- [x] `examples/hello_world.v`, `examples/ecs/startup_system.v`, `examples/ecs/system_param.v`, `examples/app/headless.v`, `examples/app/plugin.v`, `examples/app/plugin_group.v`, each with a `.out` file holding Bevy's output (deterministic where needed, noted in a header comment)
- [x] `check.vsh` `examples-run` step: runs every example with a `.out` next to it and diffs the output
- [x] `examples/app/skeleton.v` (Phase 0) kept: it checks the module layout

**Verification:**
- [x] `v run tools/check.vsh`

**Dependencies:** T12
**Files:** the six examples and `.out` files, `tools/check.vsh`
**Size:** M

### T13b: `ecs_guide`, `change_detection`, `message`

**Description:** The three larger examples.

**Acceptance criteria:**
- [x] `examples/ecs/ecs_guide.v` (sets, `chain`, `after`, resources, commands, local state, `AppExit` from a writer), `examples/ecs/change_detection.v`, `examples/ecs/message.v`, with `.out` files; randomness seeded and time manual, the changes listed in `ecs/README.md`

**Verification:**
- [x] `v run tools/check.vsh`

**Dependencies:** T13a
**Files:** three examples and `.out` files, `ecs/README.md`
**Size:** M

### T14a: Benchmark ports and compile cost

**Description:** The baseline the spec asks for.

**Acceptance criteria:**
- [x] Ports with Bevy's data and names: `iteration` (`iter_simple`, `iter_frag`), `bundles/spawn_many`, `components/add_remove_table` and `_sparse_set`, `components/insert_simple`, `world` get, `change_detection` added / changed, `scheduling` (empty systems), commands spawn / insert / despawn, `events` send / iter (messages)
- [x] Table in `ecs/README.md` (Apple M4, `-prod -nocache`, median of 11) against spec §6 targets; compile cost final number
- [x] A miss past its trigger has an explanation and a plan

**Verification:**
- [x] `v run tools/bench.vsh ecs`; `v run ecs/bench/compile_cost.vsh`

**Dependencies:** T10b (iteration parts can start after T6)
**Files:** `ecs/bench/*.v`, `ecs/README.md`
**Size:** M

### T14b: GC mode comparison and default

**Description:** D7's open measurement.

**Acceptance criteria:**
- [x] Stress test: 10k entities with plain and reference-holding components, spawning and despawning a share each frame, 2,000 frames; frame time p50 / p99 / max under `-gc boehm_full_opt` and `-gc boehm_incr_opt`
- [x] Default chosen from the numbers (`boehm_full_opt` if inconclusive, resolved question 5) and documented in `ecs/README.md` and `docs/features.md`

**Verification:**
- [x] `v run tools/bench.vsh ecs-gc`

**Dependencies:** T14a
**Files:** `ecs/bench/gc_stress.v`, `tools/bench.vsh`, `ecs/README.md`, `docs/features.md`
**Size:** S

### T15: Report

**Acceptance criteria:**
- [x] `ecs/README.md` and `app/README.md`: parity notes, divergences, inventory with done marks, benchmark tables
- [x] Spec §6 gates B1–B4 ticked with links (B5 after CI on your push); roadmap Phase 2 status and `docs/modules.md` updated

**Verification:**
- [ ] Review with you

**Dependencies:** all
**Files:** `ecs/README.md`, `app/README.md`, `docs/phases/phase-02-ecs-core-and-headless-app.md`, `roadmap.md`, `docs/modules.md`
**Size:** M

## Phase 2 exit

- [ ] Gates B1–B5 ticked in the spec with links to results
- [ ] Roadmap and `docs/modules.md` updated; review with you
