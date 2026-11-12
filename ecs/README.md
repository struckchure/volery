# volery.ecs

Bevy 0.20.1's `bevy_ecs` in V: entities, archetype tables and sparse sets, resources as entities, change detection, queries and systems as structs (D1), bundles (D10), commands, messages, schedules and a single-threaded executor. Built in [Phase 2](../docs/phases/phase-02-ecs-core-and-headless-app.md); the multi-threaded executor, observers, hooks, relationships and the rest of `bevy_ecs` are Phase 3.

Status: T1 (test inventory), T2 (entities) T3a (registry, tables), T3b (sparse sets, archetypes), T4a (world, bundles), T4b (resources), T4c (batch inserts, manual allocation, `WorldId`) T5a (queries), T5b (access sets) and T5c (iteration tiers, first numbers) T6 (change detection) T7 (systems and params) T8 (commands) T9 (messages) and T10 (schedules) done: the ECS is complete for Phase 2.

## Parity notes and divergences

- **Entities** (T2): `Entity`, `EntityIndex` (stored inverted, like Bevy's `NonMaxU32`, so `to_bits` and ordering match) and `EntityGeneration` follow `entity/mod.rs`. Rust associated constants are module constants: `entity_placeholder`, `entity_generation_first`, `entity_generation_diff_max`. `cmp_approx` returns `ecs.Ordering`.
- **Allocator** (T2): Bevy's single-threaded behaviour: freed entities wait in a 128-entry local buffer and become reusable, last in first out, only when the next free flushes it; `alloc_many` takes the end of the free list, then fresh indices. `free` is spelled `free_entity`, because V reserves `free` for destructors. The remote (cross-thread) allocator is Phase 3.
- **`Entities`** (T2): `get_spawned` returns `InvalidEntityError` or `EntityValidButNotSpawnedError` with Bevy's messages. Bevy's `get` (`Result<Option<EntityLocation>>`) has no V equivalent (V has no option inside a result); callers use `get_spawned` and `contains`. The spawn/despawn tick and location tracking arrive with T6 and Phase 3.

## Bevy tests

[`tests_inventory.md`](tests_inventory.md) classifies all 1,022 `#[test]`s of `bevy_ecs`: 268 are ported in Phase 2, 596 wait for Phase 3, 32 for Phase 4, and 126 test Rust-only mechanisms. Each row names the task that ports it.

## Spike tests carried over

The Phase 0 prototype (`spikes/ecs/`) proved D1, D9, D10 and D13 with these tests. They are rewritten against `volery.ecs` by the listed task; the spike itself is not edited.

| Spike test | Task |
|---|---|
| `storage_test.v`: `test_component_ids_are_dense_and_stable`, `test_descriptor_from_comptime`, `test_columns_grow_past_initial_capacity`, `test_reference_components_survive_gc` | T3a |
| `storage_test.v`: `test_same_component_set_reuses_archetype` | T3b |
| `storage_test.v`: `test_freed_index_reused_with_new_generation` (adapted to Bevy's 128-free rule) | T2 |
| `storage_test.v`: `test_spawn_get_and_insert`, `test_despawn_keeps_other_rows_intact`, `test_remove_and_clear_entities` | T4a |
| `storage_test.v`: `test_on_add_hook_found_and_called` | Phase 3 (hooks) |
| `bundle_test.v`: `test_flat_and_embedded_bundles_with_defaults`, `test_named_nested_bundle`, `test_one_move_per_spawn_and_cached_transition`, `test_duplicate_component_in_bundle_is_an_error`, `test_insert_bundle_moves_once_and_replaces_in_place`, `test_unmarked_bundle_warns_once` | T4a |
| `bundle_test.v`: `test_commands_merge_chains_into_one_move`, `test_despawn_command_and_reserved_ids`, `test_queued_references_survive_gc` | T8 |
| `query_test.v`: `test_data_filter_entity_and_optional_fields`, `test_without_and_has`, `test_has_reports_per_archetype`, `test_or_filter`, `test_get_fills_optional_fields`, `test_get_and_single`, `test_archetypes_created_after_the_query_are_matched` | T5a |
| `query_test.v`: `test_access_from_field_sections`; `system_test.v`: `test_writing_read_only_query_field_does_not_compile` | T5b |
| `query_test.v`: `test_many_rows_across_growth`; `iter_test.v`: all five | T5c |
| `query_test.v`: `test_ref_and_mut_wrappers`, `test_mutable_optional_field_writes_and_marks`; `change_test.v`: all nine | T6 |
| `system_test.v`: `test_param_group_and_field_defaults`, `test_optional_and_missing_resources`, `test_single_skips_when_not_exactly_one`, `test_conflicting_queries_rejected_disjoint_allowed` | T7a |
| `system_test.v`: `test_world_access_exclusive_and_startup`, `test_world_access_read_only`, `test_exclusive_system_with_other_params_is_rejected` | T7b |
| `system_test.v`: `test_spec_example_runs_and_keeps_local_state` | T7c |
- **Components** (T3a): registration is one generic function (`component_descriptor[T]`) feeding a non-generic registry. A struct with no fields is zero-sized, as in Rust (C would give it one byte). Bevy's field-ignore attribute is spelled `@[volery.ecs.Ignore]`, since V attribute schemas are structs.
- **Tables** (T3a): columns hold raw bytes, sorted by component id; reference-holding components are in GC-scanned memory and everything else, ticks included, in `malloc_noscan` memory (D7). Capacity grows like Rust's `Vec` (4, then doubling), as Bevy's does. Tables are heap objects so references to them survive new tables being added. Old column blocks are left to the GC rather than freed, because a caller may still hold a pointer into them.
- **Sparse sets** (T3b): `ComponentSparseSet` keeps values and ticks in a dense column with a sparse index array (noscan). Bevy's typed `SparseSet<I, V>` is `SparseSetMap[V]`, keyed by `u32`, because `SparseSet` names the `@[ecs.SparseSet]` attribute.
- **Archetypes** (T3b): archetypes that differ only in sparse components share a table, as in Bevy. Insert and remove edges are cached per bundle id. Archetypes and tables are found by their sorted component list.
- **World and bundles** (T4a): `spawn`, `insert`, `remove`, `take`, `get` and `get_mut` take one component or an `@[ecs.Bundle]` struct; Rust tuples become declared bundle structs (D10). `spawn` returns the `Entity` (Bevy returns an `EntityWorldMut`); entity-scoped calls are `World` methods taking the entity (`world.insert(e, A{})!`, `world.take[A](e)`). `insert` and `remove` return an error for an entity that is not spawned, where Bevy panics (D8). `get_mut` marks the component changed when called (Bevy marks on the first write through `Mut`; V cannot see the write, D9). A duplicate component in a bundle panics in `spawn` and is an error from `insert`, at the bundle's first use. `spawn_batch` takes an array and allocates exactly one id per value.
- **Resources** (T4b): stored as components on their own entity with `IsResource`, as in Bevy 0.19+. Any struct can be a resource. `init_resource` uses `R{}` (V's field defaults stand for `Default`) and, when `R` has a method `from_world(mut w World)`, calls it on the new value (Bevy's `FromWorld`). Bevy keeps the resource cache with `IsResource` hooks; until hooks exist (Phase 3) the world applies the same rules itself: removing `IsResource` removes the resource, a second `IsResource` for the same resource is stripped with Bevy's warning, and removing a resource keeps its entity. Despawning a resource entity warns, as in Bevy, and also forgets the resource (Bevy leaves a stale cache entry that panics later). V does not see `@[ecs.Bundle]` on instances of a generic struct (pinned in `spikes/v_capabilities`), so the resource bundle's info is built by hand.
- **Default query filters** (T4b): a new world holds one entity, the `DefaultQueryFilters` resource, with `Disabled` registered; `register_disabling_component[C]` adds more. Queries apply them in T5a.
- **Batch inserts and manual allocation** (T4c): Bevy's batch APIs take an iterator of `(Entity, Bundle)` pairs; Volery's take two arrays, `entities` and `values`. `insert_batch` panics with Bevy's B0003 message for an entity that is not spawned; `try_insert_batch` returns `TryInsertBatchError` listing them. `despawn_no_free` returns the entity (still valid, not spawned) for a later `spawn_at`. `WorldId` comes from a process-wide atomic counter.
- **Queries** (T5a): `world.query[Q]()` returns a `QueryState[Q]`, used with a world argument (`qs.iter(w)`, `qs.get(w, e)`), as Bevy's `world.query::<D>()`; `qs.query(w)` gives the `Query[Q]` a system sees, bound to its world. Rust's `(data, filter)` pair is one struct (D1). A query panics when two fields alias a component one of them writes (B0001 inside one query; `try_query` returns the error) and when used with another world. Like Bevy, a query whose components are all table-stored is dense and walks tables, stepping pointers row by row; any other query walks archetypes and looks components up. Default query filters exclude disabling components the query does not mention (data, `With`, `Without` and `Has` mention; `?&T` does not). `QueryIter.collect()` stands in for Rust's iterator adaptors. `despawn_all[Q]` and `despawn_all_where[Q]` take a query struct. A query struct cannot be generic: V cannot evaluate `$if f.typ is QueryTerm` for a field of type `&K`.
- **Generic parameter names** (T5a): V miscompiles a type argument named like its generic parameter across modules (a user struct `D` passed as `[D]`; pinned in `spikes/v_capabilities`). The ECS's generic parameters use letters Bevy's tests and examples never use as type names: `K` (component or bundle), `Q` (query), `H` (resource), `J` (container value), `N` (`Or` alternatives).
- **Access sets** (T5b): `Access` and the filter clauses use a `ComponentIdSet` bitset, as Bevy, so they iterate in id order. `FilteredAccess` keeps filters in disjunctive normal form, so two queries with `Or` filters can be proved disjoint; conflict checks return the conflicting ids (or "all", for world access). `FilteredAccessSet` is a system's combined access (T7a uses it for B0001). V copies structs shallowly, so the clause operations copy bitsets where Bevy's `clone` would.
- **Iteration tiers** (T5c): the cursor (`for mut m in q.iter_mut()`), `each` (Bevy's `for_each`) and chunks (Bevy's `contiguous_iter`, as `chunks()` / `chunks_mut()` returning per-table array views). Chunks need a dense query without `Added` / `Changed` and return an error otherwise (Bevy's `QueryNotDenseError`); a `?&T` field gives an empty column where the table lacks `T`. `iter_many` yields a `QueryManyItem` per listed entity (Bevy 0.20 yields `Result`s); `.matched()` keeps the items.

- **Change detection** (T6): D9 on the real storage, with Bevy's `Tick` rules (wrapping comparison clamped to `max_change_age`, `check_change_ticks` clamping old ticks, `clear_trackers`). `World.get_mut` and `World.resource_mut` return a `Mut[T]`, which marks the value changed only when written through (`get_mut()`, `set_changed()`, `set_if_neq()`), as Bevy's `Mut` marks on `DerefMut`; `bypass()` writes without marking. In queries, a plain `mut:` field marks every row the cursor yields (D9), so Bevy tests that write some rows through `&mut T` use `Mut[T]` fields. Bevy's constants are module constants (`max_change_age`, `check_tick_threshold`).

- **Systems and params** (T7): a system is a struct with a `run() !` method; fields that implement `SystemParam` are params, struct fields are param groups (searched recursively) or local state, and a local with a `from_world(mut w World)` method is initialised from the world (Bevy's `Local` with `FromWorld`). `ecs.system(S{})` wraps one for a schedule; `World.run_system_once` runs one. Params: `Query`, `Single` (skips unless exactly one matches), `Populated` (skips when empty; `query()` for the rest), `Res`, `ResMut` (`get_mut` / `set_if_neq` / `set_changed` mark, D9), `WorldAccess` (`mut:` = exclusive, default section = read-all), `WorldId`; `@[optional]` makes a missing resource `none`. Conflicting params fail at init with Bevy's B0001 (queries) or B0002 (resources, world access) message, naming the field; Bevy panics there, Volery returns the error from `initialize` / `run_system_once`. A param that cannot be fetched returns `Skipped` (ignored by the default handler) or `ParamValidationError` ("Resource does not exist"); the default handler panics with Bevy's "Encountered an error in system `name`: …" unless an `EcsError` has a lower severity. `SystemState[P]` keeps a param struct's ticks across `get` calls. `EcsError` prints its context chain as Bevy does (`with_context`, `ensure`); causes are matched with `is`. Inside `Or`, a plain struct of filters is one alternative needing all of them (a Rust tuple). `Single` keeps its match in a one-element array, because V will not default-initialise a `Q` with `&T` fields.
- **Commands** (T8): spawns and inserts are typed records holding their components' bytes in GC-scanned memory (D7); consecutive inserts on one entity merge into one archetype move (D10). Everything else (remove, despawn, entry, resources, `despawn_all`, custom commands) is a queued function. Bevy's `Command` trait objects are `queue(fn (mut w World) !)`. A system's `Commands` queue is applied at its sync point (T10b) or by `run_system_once`; `Commands.new(mut queue, world)` and `world.commands()` / `flush_commands()` work outside systems. A failing command goes to the default handler (it panics, like Bevy's, unless the error has a lower severity); despawning a missing entity only warns, as in Bevy. `insert_if` evaluates its condition when queued, as Bevy does.
- **Messages** (T9): Bevy's double-buffered `Messages[M]` resource, `MessageReader` (own cursor), `PopulatedMessageReader`, `MessageWriter` (marks the resource changed, so `message_update_system` knows to swap), `MessageMutator` (`read()` returns pointers). `World.add_message[M]` registers a type (Bevy's `MessageRegistry::register_message`); `MessageUpdateSystem` and `SignalMessageUpdateSystem` are Bevy's update system and `FixedMain` signal, used by the App (T11b, T12). A reader of a type never added fails validation ("Message not initialized").
- **Schedules** (T10): labels are values (`ecs.schedule_label('Update')`); sets are `ecs.set(MySet.a)` (an enum value or a unit struct) or `ecs.system_set[S]()` (every system of type `S`, Bevy's system type set). Rust tuples of systems are `ecs.chain([...])` and `ecs.group([...])`, nestable; `before`, `after` and `in_set` take sets; `configure_sets` takes `set.after(..)`, `.in_set(..)` (nested sets) and `ecs.chain_sets([...])`. The builder reports Bevy's errors: hierarchy and dependency loops and cycles (cycles found with Tarjan's SCC), flattened dependency cycles, system type set ambiguity, cross dependencies, ordered sets that share a system, and configuring a system type set (a build error where Bevy panics in `configure_sets`). Systems run in a deterministic topological order (Kahn's algorithm, ties by insertion order). Sync points follow Bevy's `AutoInsertApplyDeferredPass` (distances per system, one sync point per distance, explicit `ecs.apply_deferred()` reused); `auto_insert_apply_deferred: false` turns them off. An exclusive system runs with the world's `last_change_tick` set to its own last run, as in Bevy. `Schedule.error_handler` receives system errors (Bevy's `FallbackErrorHandler` resource is Phase 3). The graph types (`DiGraph`, `Dag`, its analysis, grouping and flattening) work on `u64` node ids rather than Bevy's generic node types.
- **V issue seen in T7**: in the large `system_test.v`, V reported "cannot evaluate `$if` condition `f.typ is SystemParam`" for a system whose local field's type was also used as a component; a small program with the same shape compiles, so it is not pinned. The test uses a separate local type.
- **Own resources without generics** (T12, `builtin_resources.v`): `World.schedules()`, `get_schedules()`, `message_registry()`, `get_message_registry()` and `get_default_query_filters()` reach the ECS's own resources through their component ids, and `message_update_system()` / `signal_message_update_system()` build Bevy's two message systems. A V bug made them necessary: in a `module main` program that imports `volery.app` and defines a system, a generic call made inside `ecs` with a bare ECS type, whose generic returns its type parameter (`get_resource[Schedules]()` returns `?&H`, `resource_mut` returns `Mut[H]`), is emitted with the return type resolved in `main` (`Mut_main__Schedules`) or not emitted at all, and the C compile fails. Generics returning plain types (`init_resource`, `component_id`) are not affected. No small reproduction was found; the examples and `time/plugin_test.v` (a `module main` test) catch a regression. Other modules use these accessors rather than `resource[ecs.Schedules]()`.
- **`MessageUpdateSystem`** (fixed in T12): it moves its `last_change_tick` on only when it updates the buffers, as Bevy's run condition skips the whole system; before, a waiting frame advanced the tick and the next swap missed messages written before it. Found by `bevy_time`'s `event_update_should_wait_for_fixed_main`.
- **User type names** (T12): a user system struct named like an ECS type (`Tick`, for example) is resolved as the ECS type inside `ecs.system`'s generic code ("unknown method `Tick.run`"). Rename the user type.
- **Generic resources' methods** (T12): a value-receiver method of a generic struct instance called on `res.get()` in user code (`time.get().delta()`) is miscompiled (the pointer is not dereferenced). Give such methods pointer receivers, as `volery.time` does; plain structs are not affected.

## Benchmarks (T5c)

`v run tools/bench.vsh ecs` (`-prod -nocache`, clang `-O3 -flto`), Apple M4, 2026-11-12. Bevy's `iter_simple` data (Transform `Mat4`, Position, Rotation, Velocity; `pos += vel`), median of 11 samples.

| Benchmark | 10k | vs hand | 1M | vs hand |
|---|---|---|---|---|
| hand loop (two arrays) | 2.56 µs | 1× | 260 µs | 1× |
| cursor (`iter_mut`) | 7.03 µs | **2.75×** | 729 µs | 2.80× |
| `each` | 7.02 µs | 2.74× | 726 µs | 2.79× |
| chunks (`chunks_mut`) | 2.93 µs | 1.14× | 343 µs | 1.32× |

Phase 0's cursor was 7.8× (20.8 µs at 10k). T6 added two rows at 10k: `no_marking` (read-only `iter`, writing through a copied pointer, so no tick stores) 5.56 µs, which puts per-row marking at **1.29×** (target ≤ 1.3×); and Bevy's `no_detection` (`Mut[Position]` with `bypass()`) 18.4 µs, 7.1× a hand loop: a `Mut` field carries three pointers and two ticks per row and is not yet on the fast path (revisited in T14a; the spec sets no target for it). `@[inline]` on `Mut.advance_by` made no difference and was left off. Spec §6 targets: cursor ≤ 3× (met), chunks ≤ 1.3× (met at 10k, 1.32× at 1M, within noise of the target), trigger > 6× / > 2×.

**What made the cursor fast.** The cursor is two-level (spec §3.5). Measured on the way, at 10k rows:

| Change | Cursor |
|---|---|
| Phase 0 design: pointer fields bumped per row, slow path taking the cursor's address | 21.1 µs |
| Slow path taking and returning the cursor by value | 31.0 µs (V heap-copies the receiver) |
| Hot state split from a heap "cold" state; slow path through the cold pointer | 34.2 µs (the item's two pointers became one vector, stored and reloaded each row) |
| Items built as `base + row` from a loop-invariant row-0 item | 9.0 µs |
| No per-row entity store (`current_entity()` reads it on demand) | 7.1 µs |

The rule that came out of it: the cursor's address must never escape the caller's loop (no `mut it.field` passed to a function, no slow path with a `&cursor` receiver), and nothing but the row may be carried from one row to the next. Then clang keeps the cursor in registers. `next`, `finish_row` and `fill_item` are the only per-query generic functions on the path; table entry and the general path (sparse components, row filters) are shared, non-generic code.

**Baseline ports (T14a)**, same run conditions, 2026-11-12. Bevy's data and sizes; the spec sets no targets for these, they are the baseline later phases are measured against. There is no Bevy column: Bevy's numbers need a Rust toolchain (Phase 0 decision).

| Benchmark (Bevy file) | Work per iteration | Median |
|---|---|---|
| `iter_frag` (`iteration/iter_frag.rs`) | 26 archetypes × 20 entities, `data *= 2` | 757 ns |
| `spawn_many` (`bundles/spawn_many.rs`) | spawn 2,000 entities of 15 components, then `clear_entities` | 238 µs |
| `add_remove_table` (`components/add_remove_table.rs`) | insert then remove `B` on 10,000 entities | 798 µs |
| `add_remove_sparse_set` (`components/add_remove_sparse_set.rs`) | the same with a sparse `B` | 617 µs |
| `insert_simple` (`components/insert_simple.rs`) | new world, `spawn_batch` of 10,000 `Body` | 544 µs |
| `world_get_table` (`world/world_get.rs`) | `get` of 50,000 entities | 285 µs |
| `world_get_sparse` | the same, sparse storage | 306 µs |
| `all_added_detection` (`change_detection.rs`) | count 50,000 `Added` entities with a new query state | 1.12 ms |
| `all_changed_detection` | count 50,000 `Changed` entities | 1.12 ms |
| `empty_systems` (`scheduling/running_systems.rs`) | run a schedule of 100 empty systems | 449 ns |
| `spawn_commands` (`world/commands.rs`) | 10,000 `spawn_empty` with three `insert_if`, every fifth despawned, applied | 7.61 ms |
| `insert_commands` | insert `(Matrix, Vec3)` on 10,000 entities through commands, applied | 1.40 ms |
| `despawn_commands` | new world of 10,000, despawn each through commands (setup included) | 2.70 ms |
| `messages_write` (`events/write.rs`) | write 10,000 4-byte messages, `update` | 34.4 µs |
| `messages_iter` (`events/iter.rs`) | read 10,000 messages with a new cursor | 28.1 µs |

Notes: `spawn_commands` is the slowest per entity (760 ns): every `insert_if` takes a closure, as Bevy's does, and V allocates each closure context on the heap; the three commands per entity then merge into one archetype move. Change-detection counting is 22 ns per entity because `Added` / `Changed` are row filters, which take the general cursor path rather than the dense fast path; the row-filter path is a candidate for a later optimisation pass. No measure passed a trigger.

**GC mode (T14b)**: `v run tools/bench.vsh ecs-gc` builds `gc_stress.v` (10,000 entities, plain and reference-holding components, 5% churn per frame, 2,000 frames) with each collector mode. `boehm_full_opt` (V's default): frame p50 62 µs, p99 221–269 µs, max 1.1–2.0 ms; `boehm_incr_opt`: p50 81 µs, p99 741–767 µs, max 2.1–2.3 ms (three runs). The default stays `boehm_full_opt`; see `docs/features.md`.

**Compile cost** (`v run ecs/bench/compile_cost.vsh`: 100 systems of two queries each, 20 components): with real struct systems (T7c) debug **8.97 s**, `-prod` 13.46 s; T14a (final, all of Phase 2) debug **8.38 s**, `-prod` 12.14 s; queries only (T5c) debug 7.52 s, `-prod` 15.69 s (Phase 0: 15.8 s debug for the same shape with systems; target ≤ 10 s). Making the cold iterator path and item filling non-generic took it from 14.4 s to 7.5 s; V's monomorphisation and C generation scale with generic functions per query type.

## Examples (T13b)

`examples/ecs/ecs_guide.v`, `examples/ecs/change_detection.v` and `examples/ecs/message.v` are Bevy's examples ported, each with a `.out` file that `tools/check.vsh` compares (step `examples-run`; see `app/README.md`). Changes from Bevy, also noted in each file's header:

- **Randomness** (`ecs_guide`, `change_detection`): vlib's `rand` with a fixed seed, so the game is the same on every run (Bevy's output differs on every run, and the port's rolls differ from any run of Bevy's).
- **Time** (`change_detection`, `message`): a fixed 1/60 s per frame (`TimeUpdateStrategy`) instead of the wall clock. `ecs_guide` updates without Bevy's 5 s wait between rounds; its output is unchanged.
- **Endless loops** (`change_detection`, `message`): the apps exit after 120 and 200 frames.
- **`ecs_guide`**: Bevy's `PlayerStreak` enum with data is a sum type held in a struct component (`PlayerStreak{streak}`), so a system can replace it through a query without `unsafe`; the bundle is an `@[volery.ecs.Bundle]` struct; `Local<u32>` is a plain struct field.
- **`change_detection`**: `changed_by()` needs Bevy's `track_location` feature, which Volery does not have; Bevy prints nothing there without it, and so does the port.
- **Added for the examples**: `Commands.spawn_batch`, and `write` / `write_batch` / `write_default` on `MessageMutator` (Bevy's).
- **Attributes in user code** are written with their full path, `@[volery.ecs.Bundle]`, `@[volery.ecs.SparseSet]`: under the pinned V, `@[ecs.Bundle]` is an unknown-attribute warning (an error under `-W`). V parses the full path as two attributes, so the ECS matches attributes by name as well as by schema type.

