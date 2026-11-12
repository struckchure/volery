# Phase 2 — ECS core and headless App

> **Status:** approved 2026-11-12 · Mohammed
> **Roadmap:** [Phase 2](../../roadmap.md#phase-2--ecs-core-and-headless-app--m1) · **Milestone:** M1 Headless ECS · **Decisions exercised:** D1 (query and system encoding), D4 (layout), D7 (memory), D8 (errors), D9 (change detection), D10 (bundles), D13 (registration)
> **Bevy reference:** `docs/bevy/01-ecs-data-model.md`, `02-ecs-systems-scheduling.md`, `03-app-runtime.md`
> **Upstream sources:** Bevy 0.20.1 at `.ref/bevy` (`crates/bevy_ecs`, `crates/bevy_app`, `crates/bevy_time/src/lib.rs`, `examples/`, `benches/benches/bevy_ecs`)
> **Starting point:** the Phase 0 prototype in `spikes/ecs/` (D1, D9, D10, D13 proven there). Phase 2 writes the real modules from its results; it does not move the spike files.

## 1. Goal

At the end of Phase 2, a V program can build a Bevy-style headless app and run it:

```v
import volery
import volery.app
import volery.ecs

struct Position { x f32 y f32 }
struct Velocity { x f32 y f32 }

struct Moving {
	vel &Velocity
mut:
	pos &Position
}

struct Movement {
mut:
	q ecs.Query[Moving]
}

fn (mut s Movement) run() ! {
	for mut m in s.q.iter_mut() {
		m.pos.x += m.vel.x
	}
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(Position{}).insert(Velocity{1, 0})
}

fn main() {
	mut a := app.new()
	a.add_plugins(volery.minimal_plugins())
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_systems(app.update, ecs.system(Movement{}))
	a.run()
}
```

`volery.ecs` is a single-threaded ECS with Bevy 0.20.1's data model (entities, archetype tables and sparse sets, resources as entities, change ticks, messages, commands), D1 queries and systems, and a schedule that orders systems with `before` / `after` / `chain` / sets. `volery.app` provides `App`, plugins, the `Main` schedule order, the schedule runner and `AppExit`. `Time` is wired in through `TimePlugin`. The nine acceptance examples (§6) run and print what Bevy's print.

The multi-threaded executor, run conditions, observers, hooks, relationships, states and the rest of `bevy_ecs` are Phase 3.

## 2. Scope

### In scope

| Area | What | Bevy source | Tests |
|---|---|---|---|
| Entities | `Entity` (index + generation), allocator with Bevy 0.20's reuse rule (freed indices reused only after 128 frees accumulate, last in first out), ordering by generation then descending index, `EntityHashMap` / `EntityHashSet`, reserved ids for commands | `entity/mod.rs`, `entity/allocator`, `entity_set.rs` | in-scope tests of `entity/mod.rs` |
| Storage | Archetypes, tables, columns per D7 (`malloc_noscan` for plain values, scanned memory when `isreftype(T)`), opt-in sparse sets (`@[ecs.SparseSet]`), archetype edges cached per bundle | `archetype.rs`, `storage/` | `storage/sparse_set.rs`, `storage/table/mod.rs` |
| Components | First-use registration (D13) through thin generic shims over non-generic code; descriptor from comptime; `@[ecs.SparseSet]`; `@[ecs.Immutable]` recognised and recorded (enforcement is Phase 3) | `component/` | via `lib.rs` tests |
| Resources | Resources as singleton entities (0.19); `insert_resource`, `init_resource`, `remove_resource`, `resource[T]()`, `resource_mut[T]()`; a new `World` already holds one; resource entities appear in unfiltered queries such as `Query[Entity]` | `resource.rs`, `world/mod.rs` | `resource.rs`, resource tests in `lib.rs` |
| Disabling | `Disabled` component, `DefaultQueryFilters` resource; queries skip disabled entities unless they mention `Disabled` | `entity_disabling.rs` | `entity_disabling.rs` |
| World API | `spawn`, `spawn_empty`, `spawn_batch`, `insert`, `remove`, `take`, `get`, `get_mut`, `despawn`, `despawn_all[F]` (with filter), `contains`, `entities().len()`, `clear_entities`, `increment_change_tick`, `query[D]()` | `world/mod.rs`, `world/entity_access` (insert, remove, get only) | in-scope tests of `world/mod.rs`, `world/entity_access/mod.rs` |
| Bundles | D10: `@[ecs.Bundle]` structs flattened at comptime, field defaults, nested and embedded bundles, duplicate check at first use, missing-attribute warning in debug | `bundle/` | `bundle/tests.rs` |
| Queries | D1 struct queries: `&T`, `?&T`, `Entity`, `With`, `Without`, `Added`, `Changed`, `Or`, `Has`, `Ref`, `Mut` (D9); `iter`, `iter_mut`, `iter_many`, `get`, `get_mut`, `single`, `single_mut`, `is_empty`, `contains`, `count`; `each`; per-archetype `chunks` / `chunks_mut`; access sets and B0001 conflict check; **two-level cursor** (§3.5) | `query/` | in-scope tests of `query/state.rs`, `query/mod.rs`, `query/fetch.rs`, `query/iter.rs`, `query/access.rs` |
| Change detection | D9 per column `added` / `changed` u32 arrays, wrapping `is_newer`, world tick per system run, **periodic tick clamping** (`CHECK_TICK_THRESHOLD`), `Res.is_changed()` / `is_added()` | `change_detection/` | `change_detection/mod.rs` |
| System params | `Query`, `Single`, `Populated`, `Res`, `ResMut`, `Commands`, `MessageReader`, `MessageWriter`, `MessageMutator`, `ecs.WorldAccess` (exclusive in `mut:`, read-all in the default section), param groups, local state, `@[optional]` | `system/system_param.rs`, `system/function_system.rs` | in-scope tests of `system/system_param.rs`, `system/mod.rs` |
| Systems | A system is a struct with a `run() !` method (D1), and only that; `ecs.system[T](s)` turns it into a `SystemConfig`; `World.run_system_once` | `system/` | as above |
| Commands | `Commands` / `EntityCommands`: spawn, insert, remove, despawn, `insert_resource`, `remove_resource`, `queue(fn (mut w World))`; merged chains (one archetype move); scanned command memory (D7); applied at sync points and at the end of each schedule | `system/commands/`, `world/command_queue.rs` | `system/commands/mod.rs`, `world/command_queue.rs` |
| Messages | `Messages[T]` double buffer, `MessageReader` / `MessageWriter` / `MessageMutator`, `add_message[T]`, `message_update_system` in `First`; unread messages dropped after two updates; with `TimePlugin`, swaps wait until `FixedMain` has run | `message/` | `message/*.rs` |
| Schedules | `Schedule`, `Schedules` resource, schedule labels as values (§3.7), single-threaded executor, `before` / `after` between systems and sets, `chain`, `in_set`, `configure_sets`, automatic sync points on ordering edges with deferred params, final apply at schedule end, cycle detection with a readable error | `schedule/` | in-scope tests of `schedule/schedule.rs`, `schedule/mod.rs`, `schedule/graph/dag.rs` |
| Errors (D8 baseline) | Systems return `!`; `EcsError`, `Skipped` (from `Single` and `Populated`, ignored); the default handler (log, then panic when the severity is `.panic`, Bevy's default) | `error/` | own tests |
| App | `App`, `Plugin` (implicit V interface: `build`, optional `ready`, `finish`, `cleanup`, `name`, `is_unique`), `PluginGroup` with `set`, `disable`, `add_before` / `add_after`; `Main` schedule order (`StateTransition` slot once before `PreStartup`), `MainScheduleOrder` and `FixedMainScheduleOrder` as editable resources; `FixedMain`; `ScheduleRunnerPlugin` (`run_once`, `run_loop(wait)`); `AppExit` message and `App.run() AppExit`; `app.update()` for tests | `crates/bevy_app/src` | `app.rs`, `plugin_group.rs` |
| Plugins wired here | `TimePlugin` (in `volery.time`: `Time`, `Time[Real]`, `Time[Virtual]`, `Time[Fixed]`, `TimeUpdateStrategy`, `time_system` in `First`, the fixed-main loop, message gating), `FrameCountPlugin`, `LogPlugin` (§3.1), `PanicHandlerPlugin` (no-op, as on non-wasm targets), `TerminalCtrlCHandlerPlugin`; `volery.minimal_plugins()` and the headless subset of `volery.default_plugins()` | `bevy_time/src/lib.rs`, `bevy_diagnostic` (frame count), `bevy_log/src/lib.rs`, `bevy_internal` | the 5 `bevy_time` tests that need an App (deferred from Phase 1): the 3 of `lib.rs` here; `distributive_run_if_compiles` (run conditions) and `delayed_queues_should_run_with_time_plugin_enabled` (delayed commands) moved to Phase 3 by T12; own tests |
| GC mode (D7) | Frame-time spikes under `-gc boehm_full_opt` and `-gc boehm_incr_opt` on an ECS stress test; the default is chosen from the numbers and documented | — | benchmark |
| Benchmarks | Ports of `benches/benches/bevy_ecs` cases (§6) and the compile-cost benchmark from Phase 0 | `benches/benches/bevy_ecs` | baseline recorded |

### Added after the T1 inventory (2026-11-12)

T1 classified all 1,076 Bevy tests ([`ecs/tests_inventory.md`](../../ecs/tests_inventory.md), [`app/tests_inventory.md`](../../app/tests_inventory.md)). The Phase 2 tests use these Bevy APIs and rules, which the scope above did not list. They are part of Phase 2:

| Area | Added | Bevy tests |
|---|---|---|
| World | `clear_trackers`, `last_change_tick`, `is_resource_added[T]` / `is_resource_changed[T]`, `resource_entity[T]`, `get_many` (read-only, duplicates allowed), `insert_batch` / `insert_batch_if_new` and `try_` forms (errors list the bad entities), `insert_if_new`, `spawn_at` / `despawn_no_free` with manual allocation, `EntityGeneration` `cmp_approx` / `after_versions`; `WorldId`, unique per world, with queries and system states panicking when used on another world | `lib.rs`, `bundle/tests.rs`, `entity/mod.rs`, `world/identifier.rs`, `query/state.rs` |
| Resources | `init_resource` uses a `from_world(mut w World) T` method when the type has one (Bevy's `FromWorld`), else `T.default()` or the zero value; removing a resource keeps its entity and re-inserting reuses it and its `ComponentId`; `clear_entities` removes resources too | `resource.rs`, `lib.rs`, `world/mod.rs` |
| Disabling | `register_disabling_component[T]` (several disabling components); an optional `?&Disabled` field does not count as mentioning it | `entity_disabling.rs`, `query/state.rs` |
| Bundles | Empty bundles; `take[B]` returns a whole bundle; `@[ecs.Ignore]` on a bundle field leaves it out (filled with its default on `take`) | `lib.rs`, `world/mod.rs` |
| Queries | `iter_many` yields `!Item` per listed entity and `.matched()` keeps the hits (Bevy 0.20); two fields of one component in one query struct, at least one in `mut:`, are rejected; access sets keep `Or` filters as clause lists, so `Or` queries can be proved disjoint; `?&A` is not `With[A]`, `&B` is; `Changed[A]` inside `Or` is a read of `A`; conflict checks return the conflicting ids; `chunks()` over a sparse-set field is an error, and a `?&T` field yields an empty column for archetypes without `T` | `query/*.rs`, `system/mod.rs` |
| Systems | System access is none / shared / exclusive: mutable `WorldAccess` rejects every other param (including `@[optional]` and empty queries) and another `WorldAccess`; read-only `WorldAccess` with `Commands` is allowed. `ecs.SystemState[P]` keeps a param struct's state across fetches on a world (Bevy's `SystemState`); a built system can be initialised and run directly. A non-param field whose type has `from_world` is initialised from the world. `run_system_once` tells a validation failure (`Failed`, e.g. "Resource does not exist") from `Skipped`; in a schedule a validation failure goes to the handler with Bevy's message. `EcsError` displays its context chain as Bevy does; the default severity is `.panic`; the default handler's panic message is Bevy's | `system/*.rs`, `error/bevy_error.rs`, `schedule/executor/mod.rs` |
| Commands | `entry[T]()` with `or_insert`, `or_default`, `and_modify`, `or_from_world`; `insert_if`, `insert_if_new`, `insert_if_new_and`, `insert_if_neq`, `insert_resource_if_neq` and `try_` forms; `remove_by_id`; `Commands.despawn_all[F]`, `despawn_all_where`; a standalone `CommandQueue` (`apply`, `append`) and `Commands` over it; despawning a missing entity warns (D8: an error at warn severity) | `system/commands/mod.rs`, `world/command_queue.rs` |
| Messages | `PopulatedMessageReader` (skips the system when empty), `iter_current_update_messages`, `World.write_message`, `write_batch` returning message ids | `message/*.rs`, `app.rs` |
| Schedules | Sets nested in sets (`configure_sets` with `in_set`), with hierarchy and dependency cycle errors; build errors `SystemTypeSetAmbiguity`, `CrossDependency`, `SetsHaveOrderButIntersect`; configuring a system type set panics; `ecs.group([...])` (an unordered group, usable inside `chain`); an explicit `ecs.apply_deferred()` system; the `auto_insert_apply_deferred` build setting; `systems_in_set` on the schedule graph; cycles found with Tarjan's SCC as Bevy reports them | `schedule/*.rs` |
| App | `PluginGroup` `contains[T]`, `enabled[T]`, `try_add_before` / `try_add_after` (errors) and `_overwrite` forms, re-adding a plugin moves it, `add_group` merging; a plain `fn (mut a App)` is a plugin (Bevy accepts functions as plugins); `is_plugin_added` / `get_added_plugins` work in `finish` and `cleanup`; a plugin may add plugins in `finish`; a plugin is not "added" during its own `build`; `run()` inside `build` panics; generic plugins with different type arguments are different plugins; when several `AppExit` messages are written, the first error wins | `app.rs`, `plugin_group.rs` |

**Kept as divergences** (listed in §7): an exclusive system cannot take other params (Bevy allows `&mut World` next to some params; D1 keeps the Phase 0 rule); a panicking command ends the process (D8), so Bevy's two command-queue panic-safety tests become Phase 3 tests of commands that return errors.

### Out of scope

| Item | Where it goes |
|---|---|
| Multi-threaded executor, `tasks` / `TaskPoolPlugin`, `par_iter` | Phase 3 (D12) |
| Run conditions, `before_weak` / `after_weak`, `chain_ignore_deferred`, ambiguity detection, build passes, `ScheduleBuilt`, piping and `In` inputs, `run_system_cached`, one-shot systems, `SystemParamBuilder`, stepping | Phase 3 |
| Hooks, observers, events (`Event`, `EntityEvent`, triggers), required components, immutable-component enforcement, removal detection (`RemovedComponents`) | Phase 3 |
| `EntityRef` / `EntityMut` / `EntityWorldMut` as query terms, `AnyOf`, `Spawned`, `Allow`, combinations, sort, transmute, join, nested queries | Phase 3 |
| Relationships, `ChildOf` / `Children`, `SpawnWith` children closures | Phase 3 |
| `FallbackErrorHandler` resource and Bevy's selectable handlers | Phase 3 (Phase 2 has the default handler only) |
| `state`, `transform`, `diagnostic` beyond `FrameCount` | Phase 3 |
| Sub-apps (`SubApp`, extract) | Phase 5 (render world) |
| Reflection, `register[T]` for data-only types, scenes | Phase 4 |
| Entity cloning (`clone_entities.rs`), `MapEntities`, remote entity reservation | Phases 3 and 4 |
| Summary ticks and `changed_by` locations (`-d volery_track_location`) | Phase 3 |
| Benchmarks against Bevy itself | Not until a Rust toolchain is approved (Phase 0 decision) |

### Rules for this phase

- **Bevy's behaviour, V's shape.** Semantics follow Bevy 0.20.1 and are cited by file and line where not obvious. The shape follows the accepted ADRs (D1, D7–D10, D13); deviations from Bevy go in §7 and `ecs/README.md`.
- **Tests come from upstream.** Every in-scope Bevy test is ported with its name, source file and line. T1 classified all 1,022 `#[test]`s of `bevy_ecs` and the 54 of `bevy_app` (268 and 27 are Phase 2; 267 after T10b); the gate counts in §6 come from that list.
- **The spike is a reference, not a base.** Code is rewritten for the real module; tests that proved D1–D13 in `spikes/ecs/` are carried over where they still apply. The spike stays as it is.
- **Generic code is a thin shim.** Everything that does not depend on the query or system type lives in non-generic functions (Bevy's `register.rs:163-230` approach), to meet the compile-time target in §6.
- **Every pub item has a doc comment** (§3.10).

## 3. Design

### 3.1 Layout and import graph

```
ecs/          volery.ecs          World, entities, storage, components, resources, queries,
                                  change detection, params, systems, commands, messages,
                                  schedules, single-threaded executor, errors
ecs/bench/                        benchmarks (tools/bench.vsh ecs)
app/          volery.app          App, Plugin, PluginGroup, Main / FixedMain order,
                                  ScheduleRunnerPlugin, AppExit, PanicHandlerPlugin,
                                  TerminalCtrlCHandlerPlugin, FrameCountPlugin
time/         volery.time         + TimePlugin, time_system, fixed-main loop, message gating
log/plugin/   volery.log.plugin   LogPlugin
volery.v      volery              minimal_plugins(), default_plugins() (headless subset)
examples/app/, examples/ecs/, examples/hello_world.v   ported acceptance examples
```

Import direction, no cycles:

```
log, platform, utils ← ecs ← app ← time (TimePlugin), log.plugin ← volery (plugin groups)
```

- `ecs` logs through `volery.log`, so `LogPlugin` cannot live in `volery.log` (that module would then import `app`, which imports `ecs`, which imports `log`). It goes in the submodule `volery.log.plugin`, as `math.proj` sits under `math`.
- `TimePlugin` stays in `volery.time`, as in Bevy, so `ecs` and `app` must not import `volery.time`. `ScheduleRunnerPlugin` takes a vlib `time.Duration`, which `volery.time` already uses.
- `FrameCountPlugin` lives in `app` for now; Phase 3 moves it to `volery.diagnostic` when that module exists.

### 3.2 Entities and storage

- `Entity` is a `u64`-sized struct: `index u32` (an `EntityIndex`, never `u32` max) and `generation u32`, with Bevy's `to_bits` / `from_bits` layout, ordering and `Display` (`5v0`).
- The allocator keeps a free list, reuses indices only after 128 frees accumulate (last in first out), and reserves ids atomically-in-spirit for commands (single-threaded in Phase 2; the reservation counter is shaped so Phase 3 can make it atomic).
- Tables: one column per component, struct-of-arrays, rows parallel to an `entities` array. Column memory per D7: `malloc_noscan` when `!isreftype(T)`, GC-scanned otherwise; tick arrays, entity records and sparse arrays are noscan.
- Sparse sets: `@[ecs.SparseSet]` components live in a per-component sparse set; archetypes record them but tables do not hold them. Queries over sparse components walk the archetype's entities and look them up.
- Archetype edges (`insert bundle B` → archetype, `remove bundle B` → archetype) are cached, so a repeated spawn or insert is a lookup plus one copy per component (D10).

### 3.3 Components, resources, disabling

- Registration (D13) on first use; `ComponentId` is dense per world. The descriptor: name (`T.name`), size, alignment, scanned or not, storage kind, immutability flag.
- Resources are entities that hold the resource as a component plus a marker; `World` keeps a `ComponentId → Entity` map for them. `Res[T]` / `ResMut[T]` read that entity's column and ticks, so resource change detection is component change detection.
- `DefaultQueryFilters` holds the ids that queries exclude unless their data struct mentions them (as a field, `With`, `Without` or `Has`). `Disabled` is registered in it when the world is created.

### 3.4 Bundles and commands

As decided in D10, with the spike's changes. `Commands` queues commands in one scanned buffer (D7). Consecutive commands on one entity merge, so `commands.spawn(a).insert(b)` is one archetype move. `queue(fn (mut w World))` covers custom commands until Phase 3's command traits. Commands apply:

1. at automatic sync points: between two systems with an ordering edge when the first has deferred params (`Commands`, `MessageWriter` does not count: Bevy writes messages directly), as Bevy's `auto_insert_apply_deferred` does;
2. at the end of every schedule run (Bevy's `apply_final_deferred`).

### 3.5 Queries and iteration

D1 as accepted, with two Phase 2 changes:

- **Two-level cursor.** `iter_mut()` returns a cursor whose `next()` handles one row from locals: the outer step (next matching archetype, rebasing column pointers) runs only when the row range is exhausted, out of line. Target and trigger in §6. If the cursor still misses, the chunk tier remains the documented fast path (decided at Phase 0 Checkpoint C).
- **Thin generic shims.** Field classification, access sets, archetype matching and filter resolution are computed once per query type into a non-generic `QueryPlan` (arrays of component ids, offsets and term kinds). The generic part fills items (`item.$(f.name) = …`) and nothing else.

`iter_many(entities)` yields `!Item` for each listed entity, and `.matched()` keeps only the hits (Bevy 0.20); `get` / `get_mut` return `!Item` with Bevy's `QueryEntityError` cases (`QueryDoesNotMatch`, `NotSpawned`, `AliasedMutability` for `get_many_mut`). `single` returns `!Item` with `QuerySingleError` (`NoEntities`, `MultipleEntities`).

### 3.6 Systems and params

As in D1. `ecs.system[T](s T) SystemConfig` is the generic entry: it classifies `T`'s fields once, builds the access set, rejects conflicts (B0001, naming both fields) and returns a type-erased system. Struct systems are the only kind (resolved question 3). Exclusive systems: an `ecs.WorldAccess` field in `mut:` and no other params.

### 3.7 Schedules and labels

Bevy's labels are types (`Update`, a unit struct with a derived `ScheduleLabel`). V has no derive, so labels are values:

```v
// in app: the Main labels
pub const update = ecs.schedule_label('Update')

// user code: a custom schedule or set
const my_schedule = ecs.schedule_label('MySchedule')

enum MySystems {
	before_round
	round
	after_round
}

a.configure_sets(app.update, ecs.chain_sets([ecs.set(MySystems.before_round), ecs.set(MySystems.round),
	ecs.set(MySystems.after_round)]))
a.add_systems(app.update, ecs.chain([ecs.system(NewRound{}), ecs.system(NewPlayer{})]).in_set(ecs.set(MySystems.before_round)))
a.add_systems(app.update, ecs.system(Score{}).in_set(ecs.set(MySystems.round)))
a.add_systems(app.update, ecs.system(Report{}).after(ecs.system_set[Score]()))
```

- `schedule_label(name)` interns the name; two labels with the same name are the same schedule.
- `ecs.set[E](e E)` makes a set from any enum value (type index plus value); `ecs.system_set[T]()` is the set holding every system of type `T` (Bevy's system type set).
- The single-threaded executor topologically sorts each schedule when it changes (Kahn's algorithm, ties broken by insertion order so runs are deterministic; Bevy's tests accept any order the constraints allow), inserts sync points, and reports cycles, found with Tarjan's SCC as Bevy does, with the system and set names on the cycle.

### 3.8 Messages

`Messages[T]` is a resource with two buffers and a running counter, as in Bevy. `MessageReader[T]` keeps its own cursor (local state in the system struct), `read()` returns the unread messages oldest first, `len()`, `is_empty()`, `clear()`. `MessageWriter[T]`: `write`, `write_batch`, `write_default`. `MessageMutator[T]`: `read()` with mutable items. `message_update_system` runs in `First`; with `TimePlugin`, it swaps only after `FixedMain` has run at least once since the last swap (Bevy's `ShouldUpdateMessages`).

### 3.9 App

```v
pub interface Plugin {
	build(mut a App)
}
// optional methods found by comptime when a plugin is added: ready, finish, cleanup, name, is_unique
```

- `app.new()` is Bevy's `App::new()`: it adds the `Main` schedule, `MainScheduleOrder`, `FixedMainScheduleOrder`, `AppExit` messages, `message_update_system` and the default runner (run `update()` once).
- `add_plugins` accepts a plugin or a `PluginGroup`; a unique plugin added twice panics with Bevy's message (a startup programming error, as in Bevy). Plugin tuples become arrays (`[]Plugin`) or repeated calls.
- `PluginGroup` is a builder: `set[T](plugin)`, `disable[T]()`, `add_before[T]` / `add_after[T]`, keyed by plugin type.
- `run()` calls `finish` and `cleanup` on all plugins, then the runner, and returns `AppExit` (`success` or `error(code)`).
- `ScheduleRunnerPlugin.run_once()` runs one update; `run_loop(wait)` updates until an `AppExit` message, sleeping to keep `wait` per frame.

### 3.10 Code style

As in Phase 1 (`v fmt`, `v vet`, `-W`, a doc comment on every pub item, `unsafe` only with a comment saying why it is sound, `@[inline]` and assembly only with a measured win), plus:

- Bevy's names are kept (`spawn_batch`, `iter_many`, `insert_resource`, `MessageReader`), so ported tests and examples read like the Rust.
- Every ported test keeps the upstream name and cites file and line.
- Ported examples keep Bevy's printed output; where Bevy uses randomness or wall-clock time, the port fixes the seed or uses `TimeUpdateStrategy.manual_duration`, and the README says so.

### 3.11 Commands

```sh
v run tools/check.vsh                                  # every commit
V_MACOS_V3_NO_FALLBACK=1 v -W test ecs                 # one module
v run examples/ecs/ecs_guide.v                         # an acceptance example
v run tools/bench.vsh ecs                              # benchmarks (-prod -nocache)
v run tools/bench.vsh ecs-gc                           # GC mode comparison
v run tools/bench.vsh ecs-compile                      # compile cost (100 systems)
```

`check.vsh` gains an `examples-run` step: each ported example under `examples/` that has a `.out` file next to it is run and its output compared.

## 4. Dependencies

None outside the repository. `volery.ecs` and `volery.app` use `volery.log`, `volery.platform` and `volery.utils`; `volery.time` gains imports of `volery.app` and `volery.ecs`.

## 5. Tasks

Ordered; each lands with its tests. Parts too big for one session get letter suffixes in the plan.

- [x] **T1 — Test inventory**: classify every `#[test]` in `bevy_ecs` and `bevy_app` (Phase 2 / Phase 3 / not applicable, with a reason); list them per file in `ecs/tests_inventory.md` and `app/tests_inventory.md`; fix the gate counts in §6.
- [x] **T2 — Entities**: `Entity`, allocator with the 128-free reuse rule, ordering, `EntityHashMap` / `Set`, reservation; `entity/mod.rs` tests.
- [x] **T3 — Storage and registration**: component registry (thin generic shim), tables with D7 column memory, sparse sets, archetypes and cached edges; storage tests.
- [x] **T4 — World, bundles, resources**: spawn / insert / remove / take / despawn / `despawn_all[F]`, `@[ecs.Bundle]` flattening, resources as entities, `Disabled` and `DefaultQueryFilters`; `bundle/tests.rs`, `resource.rs`, `entity_disabling.rs`, world tests.
- [x] **T5 — Queries**: `QueryPlan`, terms, access sets and conflicts, `get`, `single`, `iter`, `iter_many`, chunks, `each`, two-level cursor; query tests.
- [x] **T6 — Change detection**: ticks, `Ref`, `Mut`, `Added`, `Changed`, tick clamping, resource ticks; `change_detection/mod.rs` tests and the spike's D9 tests.
- [x] **T7 — Systems and params**: `SystemParam`, `ecs.system[T]`, `Res`, `ResMut`, `Single`, `Populated`, `WorldAccess`, param groups, `@[optional]`, `run_system_once`, `EcsError` / `Skipped` and the default handler; param and system tests.
- [x] **T8 — Commands**: command queue in scanned memory, merged chains, entity commands, `queue`; `system/commands/mod.rs`, `world/command_queue.rs` tests.
- [x] **T9 — Messages**: `Messages[T]`, reader, writer, mutator, update system; `message/*.rs` tests.
- [x] **T10 — Schedules**: labels, sets, `before` / `after` / `chain` / `configure_sets`, topological sort, sync points, cycle errors, single-threaded executor, `Schedules`; schedule tests.
- [x] **T11 — App**: `App`, `Plugin`, `PluginGroup`, `Main` / `FixedMain` order resources, `ScheduleRunnerPlugin`, `AppExit`, `FrameCountPlugin`, `PanicHandlerPlugin`, `TerminalCtrlCHandlerPlugin`; `app.rs`, `plugin_group.rs` tests.
- [x] **T12 — Time and log plugins**: `TimePlugin`, fixed-main loop, message gating, `LogPlugin` in `volery.log.plugin`, `volery.minimal_plugins()` / `default_plugins()`; the 3 deferred `bevy_time` tests of `lib.rs` (the other 2 need Phase 3's run conditions and delayed commands).
- [x] **T13 — Acceptance examples**: the nine examples of §6 with `.out` files; the `examples-run` check step.
- [x] **T14 — Benchmarks and GC mode**: `bevy_ecs` benchmark ports, compile cost, GC mode comparison; default GC mode chosen and documented.
- [x] **T15 — Report**: `ecs/README.md`, `app/README.md` (parity notes, divergences, benchmark tables), gates ticked, roadmap and `docs/modules.md` updated.

Checkpoints: after T6 (data model and queries), after T10 (systems, commands, messages, schedules), and at the end.

## 6. Acceptance

| Gate | Passes when | Blocks |
|---|---|---|
| B1 — ECS parity | All 267 Phase 2 tests from T1's inventory of `bevy_ecs` pass (268 at T1; `panic_inside_system` reclassified n/a in T10b), plus the D1–D13 tests carried over from the spike | Phase 3 |
| B2 — App parity | All 27 Phase 2 tests of `bevy_app` (13 in `app.rs`, 14 in `plugin_group.rs`) and the 3 deferred `bevy_time` tests of `lib.rs` pass (the other 2 moved to Phase 3 with run conditions and delayed commands) | Phase 3 |
| B3 — examples | The nine examples below run and print Bevy's output (deterministic variants where §3.10 says so) | M1 |
| B4 — performance | Benchmark baseline recorded; cursor and compile-time targets met or explained with a plan; GC default chosen from the numbers | — (a miss needs an explanation and a plan) |
| B5 — checks | `tools/check.vsh` green on macOS (including `examples-run`) and in CI | Phase 3 |

**Acceptance examples** (all present in Bevy 0.20.1's `examples/`, checked 2026-11-12):

| Example | Exercises |
|---|---|
| `hello_world` | `App`, `Startup`, a param-less struct system |
| `app/headless` | `ScheduleRunnerPlugin` `run_once` and `run_loop`, local state, plugin group `set` |
| `app/plugin` | custom `Plugin` with config, `Res[Time]`, `ResMut` |
| `app/plugin_group` | custom `PluginGroup`, `disable`, ordering |
| `ecs/ecs_guide` | the whole Phase 2 surface: resources, commands, queries, sets, `chain`, `after`, local state, `AppExit` from a `MessageWriter`, `ScheduleRunnerPlugin.run_loop` |
| `ecs/change_detection` | `Ref`, `Changed`, `Res.is_changed()`, `set_if_neq` |
| `ecs/message` | `add_message`, `MessageWriter` / `Reader` / `Mutator`, `chain`, `Timer` |
| `ecs/startup_system` | `Startup` vs `Update` order |
| `ecs/system_param` | a param group (Bevy's `#[derive(SystemParam)]`) |

**Benchmarks** (`-prod -nocache`, Apple M4, ports of `benches/benches/bevy_ecs` with the same data):

| Measure | Target | Trigger |
|---|---|---|
| `iter_simple` cursor vs hand loop, 10k rows (Phase 0: 7.8×) | ≤ 3× | > 6× |
| `iter_simple` chunks vs hand loop, 10k rows | ≤ 1.3× | > 2× |
| Per-row change marking vs none | ≤ 1.3× | > 2× |
| Compile cost, 100 systems / 200 queries, debug (Phase 0: 15.8 s) | ≤ 10 s | > 20 s |
| `iter_frag`, `spawn_many`, `add_remove` (table and sparse), `insert_simple`, `world_get`, `added` / `changed` detection, `commands` spawn / insert / despawn, `messages` send / iter | recorded as baseline | — |

**Gate results (T15, 2026-11-12):**

- [x] **B1 — ECS parity.** All 267 Phase 2 tests of `bevy_ecs` pass (`ecs/tests_inventory.md`, every Phase 2 row ticked), with the spike's D1–D13 tests carried over. Evidence: [`ecs/README.md`](../../ecs/README.md), [`ecs/tests_inventory.md`](../../ecs/tests_inventory.md).
- [x] **B2 — App parity.** All 27 Phase 2 tests of `bevy_app` (`app/tests_inventory.md`) and the 3 `bevy_time` tests of `lib.rs` (`time/plugin_test.v`, including Bevy's message-gating tests, which found a bug in `MessageUpdateSystem`). Evidence: [`app/README.md`](../../app/README.md), [`time/README.md`](../../time/README.md).
- [x] **B3 — examples.** The nine examples run and print Bevy's output; `examples-run` compares each with its `.out` file. Deterministic variants (seeded randomness, manual time, frame limits) are listed in [`app/README.md`, Examples](../../app/README.md#examples-t13a) and [`ecs/README.md`, Examples](../../ecs/README.md#examples-t13b).
- [x] **B4 — performance.** Cursor 2.75× a hand loop (target ≤ 3×), chunks 1.14× (≤ 1.3×), per-row marking 1.29× (≤ 1.3×), compile cost 8.38 s debug for 100 systems / 200 queries (≤ 10 s); baseline ports of 15 Bevy benchmarks recorded; GC default `boehm_full_opt`, chosen from `gc_stress.v` (p99 221–269 µs against 741–767 µs incremental). No measure passed a trigger. Evidence: [`ecs/README.md`, Benchmarks](../../ecs/README.md#benchmarks-t5c), [`docs/features.md`, Garbage collector mode](../../docs/features.md#garbage-collector-mode).
- [ ] **B5 — checks.** `tools/check.vsh` is green on macOS arm64 (2026-11-12, 332 V files, including `examples-run`). CI: waiting for the push.

## 7. Rust-shaped designs replaced

| Bevy | Why Rust does it | Volery |
|---|---|---|
| Schedule and set labels as types (`#[derive(ScheduleLabel)] struct Update;`, `#[derive(SystemSet)] enum MySet`) | Labels need `Hash + Eq + Debug + DynEq` trait impls | Labels are interned values (`ecs.schedule_label('Update')`); any enum value becomes a set through `ecs.set(e)`; `ecs.system_set[T]()` for a system's type set |
| `add_systems(Update, (a, b).chain())` with tuples of systems | Variadic tuples, `IntoScheduleConfigs` impls | `ecs.system(A{})` returns a `SystemConfig`; `ecs.chain([...])` takes an array; `add_systems` is variadic over configs |
| Function systems with any arity, `IntoSystem` | Trait impls over every function arity | System = struct with param fields and `run() !` (D1), even for a system with no params, so every system has its own type for ordering |
| `Local<T>` | A function has no fields | A non-param field of the system struct |
| `#[derive(SystemParam)]` | Derive macro | A struct whose fields are params (param group) |
| Plugin tuples, `plugin_group!` macro | Variadic tuples, macros | `[]Plugin` arrays; `PluginGroup` builder keyed by plugin type |
| `Plugin` trait with default methods | Traits with defaults | `Plugin` interface with `build`; the other methods are found by comptime when present |
| `App::run() -> AppExit` through `set_runner(Box<dyn FnOnce(App) -> AppExit>)` | Ownership of `App` moves into the runner | The runner is `fn (mut a App) AppExit`; `App` is not consumed |
| `world.resource::<T>()` panicking on a missing resource | Rust convention | Kept: `resource[T]()` panics with Bevy's message; `get_resource[T]() ?&T` returns none |
| `Box<dyn Command>` command queue of closures | Trait objects | Typed command records in one scanned buffer (D10), plus `queue(fn (mut w World))` |
| Exclusive systems taking `&mut World` next to other params | Rust's borrow rules allow it when the params do not alias | An exclusive system (`ecs.WorldAccess` in `mut:`) takes no other params (D1, Phase 0); it reads what it needs from the world |
| `catch_unwind` around queued commands (`world/command_queue.rs` panic-safety tests) | Unwinding panics can be caught | Panics are fatal (D8); commands report failures as errors instead |

## 8. Risks and open questions

**Risks**
- **Cursor speed.** Phase 0 found the per-row cursor 7.8× a hand loop; the two-level loop is aimed at ~3×. If it stays above the trigger, chunks remain the documented fast path, as accepted at Phase 0 Checkpoint C.
- **Compile time.** 2,000 generic instantiations cost 9.7 s in Phase 0. The thin-shim rule must hold across queries, params, bundles and commands, or large programs build slowly.
- **V compiler bugs in generic and comptime code.** Phase 1 found seven; this phase leans harder on generics and `$for`. Each new one is pinned in `spikes/v_capabilities` and worked around in our code (Principle 5).
- **Test volume.** T1 found 295 Phase 2 tests (268 `bevy_ecs`, 27 `bevy_app`) and about 40 APIs the scope had not listed (§2, "Added after the T1 inventory"). The todo's tasks carry their counts.
- **Determinism of examples.** `ecs_guide` and `message` use randomness and real time; their `.out` files only work with fixed seeds and manual time, which changes the program slightly (§3.10).

**Resolved questions** (2026-11-12)
1. **Ordering in Phase 2:** yes. `before` / `after`, `chain`, `in_set`, `configure_sets` and automatic sync points land on the single-threaded executor (§3.7), because `ecs_guide` and `message` need them. Weak edges, run conditions, ambiguity detection and the rest of scheduling stay in Phase 3.
2. **`FixedMain` in Phase 2:** yes. Message gating with `TimePlugin` depends on it, so the fixed-main loop lands in T12; the `ecs/fixed_timestep` example stays in Phase 3.
3. **Struct systems only.** Plain `fn () !` systems were rejected: they cannot take params (V cannot read a function's parameter types at compile time), every `fn () !` has the same type so `before` / `after` cannot tell two apart, and closure captures are copies. A param-less system is a small struct.
4. **`LogPlugin`** lives in `volery.log.plugin` (§3.1).
5. **GC default:** if the numbers do not separate the two modes, keep V's default, `boehm_full_opt`.
