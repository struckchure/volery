# Bevy 0.20.1 reference: ECS part B: systems, commands, scheduling, observers, messages, relationships

> **Status:** research notes · 2026-11-08 · source: `.ref/bevy` at `a0577b5 Release 0.20.1`.
> Paths are `crates/bevy_ecs/src/<file>:<line>` unless another crate is named. Storage, entities, components, queries and `World` belong to the part-A note; they appear here only where behaviour depends on them. `template.rs` (BSN) is out of scope.
> **V claims** were checked with V 0.5.2 (`c300164`) in `/tmp/volery-vcheck-systems/`. Claims not checked are marked *(unverified)*.
> **`_release-content/`.** These are drafts for "the current development cycle" (`_release-content/README.md`). Several of them (`chain_weak`, schedule randomisation, panics-to-errors, `bevy_error_context`, function-system unification, `Discard` rename, `On<Add<B>>`) already match the 0.20.1 code. `panics-to-errors.md` still says "Bevy 0.xx", though. Treat these as 0.20.1 *code* whose release-note status is uncertain.

## 0. Headline findings

1. **The system-as-struct encoding works in V 0.5.2.** All of the following were checked:
   - `$for f in S.fields` plus `s.$(f.name).method()` dispatches to each param type's own method, with no virtual call per param.
   - `$if f.typ is SomeInterface` recognises a generic param struct (`Res[T]`) as a param.
   - `$if f.typ is &World` detects exclusive systems.
   - Recursing into a plain struct field gives user-defined `SystemParam` structs without a derive.
   - `f.attrs` and `f.is_mut` are readable, and so are struct attributes declared with an `@[attribute]` schema.
   - A generic `FunctionSystem[S]` boxes into an interface.
   - `ApplyFn(apply_cmd[C])` turns a generic function into a function pointer.
2. **Bevy 0.20 removed the separate exclusive-system type.**
   - `&mut World` is now an ordinary param (`crates/bevy_ecs/src/system/system_param.rs:822`).
   - Exclusivity is a runtime access value, `SystemAccess::{None, Shared, Exclusive}` (`crates/bevy_ecs/src/system/access.rs:14-28`). `validate_param` was folded into `get_param`, which returns `Result<_, SystemParamValidationError>` (`crates/bevy_ecs/src/system/system_param.rs:283-288`).
   - This is a better fit for V than the spec's "Exclusive systems take `&mut World`" wording: one system shape, with a `&World` field marking a system exclusive.
3. **A command queue in a `[]u8` arena silently corrupts commands that hold strings or arrays under V's default GC.**
   - Under the default `boehm_full_opt` GC, `[]u8` and `malloc_noscan` memory are not scanned. In a test, 1999 of 2000 strings stored in a byte arena were freed.
   - A `malloc`-backed arena, or `-gc boehm_full`, kept 0 of 2000 corrupt.
   - Bevy's byte-packed `CommandQueue` (`crates/bevy_ecs/src/world/command_queue.rs:102-174`) therefore ports only on a scanned arena. The same applies to any "pointer-free" storage that might hold a `string`. This bears on D7.
4. **0.20 code turns panics into errors**, using `catch_unwind` in both executors, per command and in the task pool. However, the default handler `match_severity` maps the default `Severity::Panic` back to a panic (`crates/bevy_ecs/src/error/handler.rs:119-160`).
   - V cannot catch panics: a panic in a spawned thread exits the whole process (rc=1, verified).
   - So V matches Bevy's *default* behaviour exactly. Only opt-in handlers that "log a panic and continue" diverge.
5. **`ParamSet` is a rule about access, not only a fix for Rust aliasing.**
   - Bevy panics at system init when params inside one system conflict (B0001/B0002; tests `conflicting_query_mut_system` at `crates/bevy_ecs/src/system/mod.rs:862` and `conflicting_system_resources` at `:970`).
   - V can drop `ParamSet` safely for non-exclusive params: structural changes are deferred, so two views of one column cannot dangle.
   - V must still forbid `&World` together with world-borrowing params, as Bevy does (`crates/bevy_ecs/src/system/system_param.rs:3187-3308`).
   - Usage: 4 examples and 7 engine source files outside bevy_ecs use `ParamSet<`.
6. **The spec is stale on `Replace`.** 0.20 renamed the hook and event to `Discard` / `on_discard` (`crates/bevy_ecs/src/lifecycle.rs:410`; `Replace` survives only as a doc alias). spec.md still lists `on_replace`.
7. **The executor has no dispatcher thread.**
   - Whichever worker finishes a system calls `tick_executor` under `try_lock` (`crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:324-360`).
   - All run-time state is bitsets indexed by topological position. Conflicts are precomputed as O(n²) bitsets in `init` (`:150-226`).
   - D12's "`thread T` as the task handle" is not enough. The executor needs a persistent pool, a blocking scope, a job queue on the caller's thread, and a main-thread queue.

---

## 1. Purpose and public surface

### 1.1 Systems and params (`system/`)
- **`System` trait** (`crates/bevy_ecs/src/system/system.rs`). Its methods:
  - `name`, `flags` (`SystemStateFlags: NON_SEND=1<<0, DEFERRED=1<<2`, `:23-31`)
  - `run_unsafe(input, UnsafeWorldCell) -> Result<Out, RunSystemError>` (`:88`)
  - `run`, which is run plus apply (`:105-114`), and `apply_deferred` (`:132`)
  - `queue_deferred(DeferredWorld)` (`:136`)
  - `initialize(&mut World) -> SystemAccess` (`:141`)
  - `check_change_tick`, `default_system_sets`, `get_last_run` and `set_last_run`

  `RunSystemError::{Skipped(SystemParamValidationError), Failed(BevyError)}` (`:369`).
- **Params** (`crates/bevy_ecs/src/system/system_param.rs`):
  - World data: `Query` (`:308`), `Single` and `Populated` (`:366-435`), `Res` and `ResMut` (`:677-730`)
  - Per-system state and buffers: `Local` (`:1004`), `Deferred<T: SystemBuffer>` (`:1215`), `NonSend` and `NonSendMut` (`:1320-1408`)
  - World access: `&World` (`:786`), `&mut World` (`:822`), `DeferredWorld` (`:853`)
  - Metadata: `&Archetypes`, `&Components`, `&Entities`, `&Bundles` and friends (`:1411-1590`), `SystemChangeTick` (`:1600`), `SystemName`
  - Wrappers: `Option<P>`, `Result<P, SystemParamValidationError>`, `If<P>`, `Vec<P>` (`:1652-1885`)
  - `ParamSet<(..)>`, with arity 1–8 (`:558-670`), and `ParamSet<Vec<P>>` (`:1889`)
  - `StaticSystemParam` (`:2205`), plus tuples of 0–16 params (`:2117`)
  - `#[derive(SystemParam)]` (`crates/bevy_ecs/macros/src/lib.rs:248-499`)
- **Composition:**
  - Inputs: `In`, `InRef`, `InMut` and `On<E>` are all `SystemInput` (`crates/bevy_ecs/src/system/input.rs:30-320`).
  - `pipe` / `PipeSystem` (`crates/bevy_ecs/src/system/combinator.rs:470-545`), `.map()` / `AdapterSystem` (`crates/bevy_ecs/src/system/adapter_system.rs:52-103`), and `CombinatorSystem` (`crates/bevy_ecs/src/system/combinator.rs:115`).
  - Runtime-built params via `SystemParamBuilder` (`crates/bevy_ecs/src/system/builder.rs:134`).
  - `SystemState<P>` caches params for exclusive code (`crates/bevy_ecs/src/system/function_system.rs:233`).
  - `RunSystemOnce` (`crates/bevy_ecs/src/system/system.rs:331`).
- **One-shot systems** (`crates/bevy_ecs/src/system/system_registry.rs`):
  - `SystemId<I,O>` is an entity (`:236`).
  - Calls: `register_system`, `run_system(_with)`, `run_system_cached(_with)`, `unregister_system`. `Commands::run_system*` queues the same calls.
  - `SystemHandle::{Strong, Weak}` (`:149`).
- **Commands** (`crates/bevy_ecs/src/system/commands/`):
  - `Command` (`command.rs:53`) and `EntityCommand` (`entity_command.rs:88`).
  - `Commands` (`mod.rs:102`) with `spawn`, `queue`, `queue_handled`, `queue_silenced`, `trigger`, `write_message`, `run_system`, `run_schedule`, `despawn_all` (`:483`, new in 0.20), `rebound_to` and `append`.
  - `EntityCommands` with insert, remove, despawn, observe, clone and `entry<T>()`.
  - `ParallelCommands` (`parallel_scope.rs`).
  - **Delayed commands live in `bevy_time`**: `DelayedCommands` (`crates/bevy_time/src/delayed_commands.rs:27,119,146`).

### 1.2 Scheduling (`schedule/`)
- **Schedules and the graph:**
  - `Schedules` is a resource (`crates/bevy_ecs/src/schedule/schedule.rs:51`).
  - `Schedule` has `add_systems`, `configure_sets`, `run_if`, `ambiguous_with` (`:393`), and `remove_systems_in_set` with `ScheduleCleanupPolicy` (`:1059`, `:1721`).
  - The `ScheduleBuilt` observer event (`:1930`).
  - `ScheduleBuildSettings` (`:1839`): ambiguity detection `Ignore`, hierarchy detection `Warn`, `auto_insert_apply_deferred=true`, `use_shortnames`, `report_sets`, and `shuffle_seed` behind the `debug` feature (`:1888`).
- **Configuration** (`crates/bevy_ecs/src/schedule/config.rs`):
  - Ordering: `before`/`after`, `before_weak`/`after_weak` (`:161-190`), `before_ignore_deferred`/`after_ignore_deferred` (`:193-220`), `in_set`.
  - Conditions: `run_if` and `distributive_run_if` (`:225`).
  - Ambiguity: `ambiguous_with` and `ambiguous_with_all` (`:238`, `:251`).
  - Chaining: `chain`, `chain_ignore_deferred` (`:292`) and `chain_weak` (`:302`).
- **Run conditions** (`crates/bevy_ecs/src/schedule/condition.rs`):
  - Combinators: `and_then`, `and_eager`, `nand_*`, `or_else`, `or_eager`, `nor_*`, `xor`, `xnor` (`:135-592`).
  - `common_conditions` (`:606-1355`): `run_once`, `resource_*`, `on_message`, `any_with_component`, `any_component_removed`, `any_match_filter`, `not`, `condition_changed(_to)`.
- **Executors** (`crates/bevy_ecs/src/schedule/executor/`):
  - The `SystemExecutor` trait (`mod.rs:29`) and the `ApplyDeferred` marker system (`mod.rs:159`).
  - `SingleThreadedExecutor` (`single_threaded.rs:32`), `MultiThreadedExecutor` (`multi_threaded.rs:86`) and the `MainThreadExecutor` resource (`:884`).
  - `ExecutorKind` is gone. `default_executor()` picks the multi-threaded executor whenever std and the `multi_threaded` feature are on and the target is not wasm (`mod.rs:48`).
- **Debug and labels:**
  - The `Stepping` resource (`crates/bevy_ecs/src/schedule/stepping.rs:96`) needs the `bevy_debug_stepping` feature.
  - Labels: `ScheduleLabel` and `SystemSet` via `define_label!` (`crates/bevy_ecs/src/label.rs:39-135`), `Interned<T>` (`crates/bevy_ecs/src/intern.rs:54`), and `SystemTypeSet<F>`, an implicit set per system function (`crates/bevy_ecs/src/schedule/set.rs:184`).

### 1.3 Events, observers, messages, hooks, relationships
- **Events:**
  - `Event { type Trigger }` (`crates/bevy_ecs/src/event/mod.rs:89`), `EntityEvent::event_target` (`:369`), and `EventPattern` (`:118`; `Add<B>` became `On<Add<B>>` in 0.20).
  - Triggers: `GlobalTrigger`, `EntityTrigger`, `PropagateEntityTrigger<AUTO, E, T>` and `EntityComponentsTrigger` (`crates/bevy_ecs/src/event/trigger.rs:49-457`).
  - `Traversal<D>` (`crates/bevy_ecs/src/traversal.rs:28`).
- **Observers** (`crates/bevy_ecs/src/observer/`):
  - The `Observer` component (`distributed_storage.rs:207`), `ObserverDescriptor` (`:394`) and `ObservedBy` (`:500`).
  - The `On<E>` param (`system_param.rs:25`), with `propagate` (`:139`).
  - Observer `run_if` (`condition.rs`).
  - Entry points: `World::add_observer`, `EntityWorldMut::observe`, `World::trigger` (immediate) and `Commands::trigger` (deferred).
- **Messages** (`crates/bevy_ecs/src/message/`):
  - `Message` (`mod.rs:100`) and the `Messages<M>` resource (`messages.rs:95`).
  - Params: `MessageReader` (`message_reader.rs:34`), `PopulatedMessageReader` (`:141`), `MessageWriter` (`message_writer.rs:62`), `MessageMutator` (`message_mutator.rs:57`).
  - `MessageCursor` (`message_cursor.rs:54`), `MessageRegistry` and `ShouldUpdateMessages` (`message_registry.rs:11-33`), `message_update_system` (`update.rs:27`), and `RemovedComponents<T>` (`crates/bevy_ecs/src/lifecycle.rs:584`).
- **Lifecycle** (`crates/bevy_ecs/src/lifecycle.rs`):
  - `ComponentHooks { on_add, on_insert, on_discard, on_remove, on_despawn }` (`:153`). Each hook is an `fn(DeferredWorld, HookContext)` (`:84-88`).
  - Lifecycle events `Add`, `Insert`, `Discard`, `Remove`, `Despawn`, with fixed `EventKey`s 0–4 (`crates/bevy_ecs/src/component/constants.rs:6-18`).
- **Relationships:**
  - `Relationship` (`crates/bevy_ecs/src/relationship/mod.rs:111`) and `RelationshipTarget` (`:270`).
  - Collections: `Vec`, `SmallVec`, `EntityHashSet`, `Entity` (one-to-one), `IndexSet`, `BTreeSet` (`crates/bevy_ecs/src/relationship/relationship_source_collection.rs`).
  - `related_methods.rs` and `relationship_query.rs` (ancestors, descendants, leaves, siblings).
  - Hierarchy: `ChildOf` and `Children` (`crates/bevy_ecs/src/hierarchy.rs:105-152`) and `children!` (`:485`). The parent-component validation observer moved to `crates/bevy_app/src/hierarchy.rs:64`.
- **Errors** (`crates/bevy_ecs/src/error/`):
  - `BevyError` (`bevy_error.rs:64`) with `Severity` (`:297`) and `context`/`with_context` (`:458-531`, in 0.20.1).
  - `ErrorContext::{System, RunCondition, Command, Observer}` (`handler.rs:10-41`).
  - `ErrorHandler = fn(BevyError, ErrorContext)` (`:105`), plus the `FallbackErrorHandler` resource (`:117`).

---

## 2. Internals

### 2.1 FunctionSystem and the param lifecycle
- **`FunctionSystem`** has fields `{func, state: Option<{param: P::State, world_id}>, system_meta: {name, flags, last_run: Tick}, is_exclusive}` (`crates/bevy_ecs/src/system/function_system.rs:497-524`, `:32-42`). Cloning one gives an *uninitialised* system. Running it on another world panics (`:693`).
- **`initialize`** (`:769-792`) runs in this order:
  1. `init_state` runs once.
  2. `last_run = change_tick.relative_to(Tick::MAX)`, so on the **first run everything looks Added/Changed**.
  3. `init_access` fills a fresh `SystemAccess`.
  4. `is_exclusive` is cached.
- **`run_unsafe`** (`:662-746`):
  - A non-exclusive system does `change_tick = world.increment_change_tick()` (atomic), then `get_param(..)?`, so a validation error returns before the body runs. Then the body runs and `last_run = change_tick`.
  - An exclusive system instead swaps `world.last_change_tick`, restoring it with a Drop guard. Afterwards it calls `world.flush()` and sets `last_run = increment_change_tick()`.
  - The return type goes through `IntoResult` (`:592-627`). Accepted types are `T`, `Result<T, BevyError>`, `Result<T, RunSystemError>` and `Never`. That is how fallible systems fit an `Out=()` slot.
- **Param lifecycle** (`crates/bevy_ecs/src/system/system_param.rs:219-288`):
  - `init_state(&mut World) -> State`
  - `init_access(&State, &mut SystemMeta, &mut SystemAccess, &mut World)`, which **must panic on a conflict**
  - `get_param(&mut State, .., change_tick) -> Result<Item, ValidationError>`, called on every run
  - `apply(&mut State, &SystemMeta, &mut World)` at sync points, and `queue(.., DeferredWorld)` for observers and one-shots
- **Tuples:** for a tuple of params, `init_access`, `apply` and `get_param` run in field order, and `get_param` short-circuits with `?` (`:2041-2116`).
- **The derive:** `#[derive(SystemParam)]` delegates to the tuple of its field types. It also re-wraps each field's validation error with that field's name (`crates/bevy_ecs/macros/src/lib.rs:429-482`).
- **Validation** (`SystemParamValidationError{skipped, message, param, field}`, `crates/bevy_ecs/src/system/system_param.rs:2755-2795`):

  | Param | Outcome |
  |---|---|
  | `Single`, 0 or 2+ matches | Skipped |
  | `Populated` or `PopulatedMessageReader`, when empty | Skipped |
  | `Res` / `ResMut` / `NonSend`, when missing | **Invalid**, sent to the error handler (which panics by default) |
  | `If<P>` | forces Skipped |
  | `Option<P>` | becomes `None` |
  | `Result<P, _>` | passes the error to the body |

  Executors drop Skipped and send Failed to the handler.
- **`Local<T>`:** its state is `SyncCell<T>` from `FromWorld` (`:1050-1075`). It registers no access.
- **`Deferred<T>`:** sets `DEFERRED` (`:1244-1279`). `Commands` = `Deferred<CommandQueue>` + `&Entities` + `&EntityAllocator`.
- **Resources are components on singleton entities.**
  - `Res<T>` registers `FilteredAccess{read id, with IS_RESOURCE}` (`:691-693`), where `IS_RESOURCE = ComponentId(5)` (`crates/bevy_ecs/src/component/constants.rs:16`).
  - A conflict suggests `Without<IsResource>` or `ParamSet`.
- **`NonSend`/`NonSendMut`:**
  - They set the system's `NON_SEND` flag (`crates/bevy_ecs/src/system/system_param.rs:1282-1311`).
  - The data lives in separate storage that records `origin_thread_id` and aborts if touched from another thread (`crates/bevy_ecs/src/storage/non_send.rs:30,74-81`).
  - `NonSendMarker` is a data-less param that just pins the system to the main thread. It is used in `bevy_winit`, `bevy_render/src/view/window` and `bevy_app/src/task_pool_plugin.rs`.
- **`&mut World`:**
  - It sets `NON_SEND` and calls `require_exclusive_access` (`crates/bevy_ecs/src/system/system_param.rs:835-837`).
  - Any metadata or world-borrowing param alongside it panics. Only `Local`, `In*`, `&mut QueryState` and `&mut SystemState` may accompany it (`:3187-3308`).
- **`ParamSet` access rule** (`:599-613`):
  1. Each sub-param's `init_access` runs against a *clone* of the system's access. This catches conflicts with params outside the set.
  2. Each sub-param's own access is then collected into a fresh set and `extend`-merged.

  So sub-params may conflict with each other but not with the rest of the system. `pN()` calls `get_param` lazily and panics if validation fails (`:651-664`). Every sub-param is also fetched once eagerly, purely to validate (`:631-635`).

### 2.2 Access representation (shared with part A)
- **`Access`:** `{reads, writes: InvertibleComponentIdSet, archetypal}` (`crates/bevy_ecs/src/query/access.rs:227-237`).
  - Each set is a `FixedBitSet`, stored as `Included` or `Excluded` (the complement, used for `read_all`/`write_all`, `:3-10`).
  - `archetypal` holds `Has<T>`-style presence reads, which never conflict.
  - `is_compatible` = `writes∩other.reads=∅ ∧ other.writes∩reads=∅` (`:430-435`).
- **`FilteredAccess`:** `{access, required, filter_sets: Vec<{with, without}>}` (`:609-614`). The filter sets are in disjunctive normal form: `Or` expands into a cross product.
  - `is_compatible` (`:792-810`): if the raw accesses are compatible, return true.
  - Otherwise *every* pair of filter sets must be provably disjoint: `a.with∩b.without≠∅` or `a.without∩b.with≠∅` (`:944-951`).
- **`FilteredAccessSet`:** `{combined_access, filtered_accesses}`. It first checks the combined access coarsely, then falls back to O(n·m) fine checks (`:1018-1057`).
- **`SystemAccess`:**
  - `None` is compatible with everything; `Exclusive` with nothing (`crates/bevy_ecs/src/system/access.rs:52-60`).
  - `try_add` adds the access even when it conflicts and returns `Err` (`:235-243`).
- These checks run only at init time and at schedule build, never per frame.

### 2.3 Command queue byte layout
- **Structure:**
  - `CommandQueue{bytes: Vec<MaybeUninit<u8>>, ..}` (`crates/bevy_ecs/src/world/command_queue.rs:42-56`).
  - `CommandMeta{consume_command_and_get_size: unsafe fn(OwningPtr<Unaligned>, Option<&mut World>, &mut usize)}` (`:25-34`). One function pointer serves as apply, size and drop.
- **`push<C>`** (`:102-174`) appends `#[repr(C, packed)] {meta, command: C}` with a single `write_unaligned`.
  - The layout is `[fnptr][C bytes][fnptr][C bytes]…`, with no alignment padding. A zero-sized command takes only the fnptr.
- **The consume function:**
  1. Advances the cursor by `size_of::<C>()`.
  2. Copies `C` out with `read_unaligned`, because applying it may reallocate the buffer.
  3. With a world: `apply(world)` then `world.flush()`. Without a world, it only drops the command.
  4. Wraps everything in `catch_unwind` and sends panics to `ErrorContext::Command` (`:136-143`, `:349-361`).
- **Apply and nesting:**
  - `apply(world)` first flushes the world's own queue, then runs from 0 (`:181-190`). The runner re-reads the base pointer before each command (`:248-345`).
  - The world has its own queue (`crates/bevy_ecs/src/world/mod.rs:126`). `flush_commands` sets `command_queue_start = end` while it runs, so a nested flush sees only newly appended commands (`:3153-3190`).
  - **Result:** commands queued by a command, hook or observer run **depth-first**, immediately after their parent.
- **`Commands::spawn`:**
  - Reserves the entity id right away through the lock-free `EntityAllocator::alloc` (`crates/bevy_ecs/src/entity/mod.rs:781`).
  - Queues `spawn_at(entity, bundle)` (`crates/bevy_ecs/src/system/commands/mod.rs:268-278`).
  - `queue(cmd)` captures the error handler inside the closure (`cmd.handle_error()`, `:558`). A missing entity in an `EntityCommand` becomes an error, not a panic (`crates/bevy_ecs/src/system/commands/entity_command.rs:98-105`).
- **`ParallelCommands`:** one `CommandQueue` per thread in `ThreadLocal<RefCell<_>>` (`crates/bevy_utils/src/parallel_queue.rs:8-10`). The order across threads is unspecified.

### 2.4 One-shot systems
- **Storage:** systems are entities with a `RegisteredSystem{initialized, system: Option<Box<dyn System>>}` component (`crates/bevy_ecs/src/system/system_registry.rs:24-29`). The required `SystemIdMarker` stores the input and output `TypeId`s for the mismatch check.
- **`run_system_with`** (`:673-748`):
  1. **Take** the boxed system out of the component; if it is not there, return `SystemMissing` ("recursive or panicked", `:871`).
  2. Initialise it once.
  3. `run_without_applying_deferred`.
  4. `queue_deferred` into the world queue.
  5. Put it back.
  6. `world.flush()`.

  Recursion through `commands.run_system(self_id)` therefore works, while direct re-entrant calls return an error.
- **Cached systems:** `register_system_cached` only accepts zero-sized system types, and stores the id in a `CachedSystemId<S>` resource (`:760-792`).
- **Strong handles:** a strong `SystemHandle` despawns its system on `Drop`, through a `ConcurrentQueue` (`:120`, `:225-230`).

### 2.5 Schedule graph build
- **`ScheduleGraph`** (`crates/bevy_ecs/src/schedule/schedule.rs:759`) has these fields:
  - `systems` and `system_sets`: slotmaps keyed by `SystemKey`/`SystemSetKey` (`crates/bevy_ecs/src/schedule/node.rs:248-252,457,715`)
  - `hierarchy: Dag<NodeId>`, where set→member means membership
  - `dependency: Dag<NodeId>`, where a→b means a runs before b
  - `set_systems: DagGroups`
  - `ambiguous_with: UnGraph` and `ambiguous_with_all`
  - `weak_node_edges` and `strict_node_edges`
  - `changed`
  - `passes: IndexMap<TypeId, Box<dyn ScheduleBuildPassObj>>`

  Graphs are IndexMap adjacency lists, so iteration order is deterministic (`crates/bevy_ecs/src/schedule/graph/graph_map.rs:72-78`).
- **Configs:**
  - `ScheduleConfigs` is a tree built from tuples of 1–20 elements (`crates/bevy_ecs/src/schedule/config.rs:722-759`).
  - Every ordering target is a **set**. Ordering against a function uses its `SystemTypeSet` (`:51-65`). Ordering against a function added twice is a `SystemTypeSetAmbiguity` error (`crates/bevy_ecs/src/schedule/node.rs:870`).
  - Edge options travel in a `TypeId → Box<dyn Any>` map (markers `Weak` and `IgnoreDeferred`).
- **Group `run_if`:** if the group has several members, `run_if` creates an `AnonymousSet` holding the conditions, so they are evaluated once (`crates/bevy_ecs/src/schedule/schedule.rs:847`). `distributive_run_if` clones the condition onto each leaf instead.
- **`process_configs`** (`:880-976`) links consecutive chain groups.
  - A "densely chained" side links only its last or first node; otherwise all |prev|×|cur| node pairs are linked.
  - Weak chains are never treated as dense.
- **`build_schedule`** (`:1224-1394`) runs these steps:
  1. Toposort the hierarchy and report cycles.
  2. Transitive reduction of the hierarchy, warning about redundant memberships (default Warn).
  3. Toposort the dependency graph.
  4. Cross-dependency check: a node may not be ordered against its own set.
  5. `set_systems = hierarchy.group_by_key` (`crates/bevy_ecs/src/schedule/graph/dag.rs:527`).
  6. Overlapping-groups check: ordered sets must not share systems.
  7. Type-set ambiguity check.
  8. **Flatten** (`dag.rs:572`): each set becomes its systems, in-edges and out-edges fan out, and an empty set links its predecessors directly to its successors.
  9. Run the build passes. The auto sync pass is one of them. Inserted `ApplyDeferred` nodes are initialised as Exclusive.
  10. Optional shuffle (debug feature).
  11. Toposort the flat graph.
  12. **`resolve_weak_edges`** (`schedule.rs:1396`): for every *transitive-closure* pair that conflicts, add a direct edge. Then remove weak edges between non-conflicting systems, unless a strict edge also exists.
      - "Conflict" (`systems_conflict`, `:1504`) means: `from.has_deferred()`, either side is exclusive, the accesses are incompatible, or either side conflicts with the other's run-condition accesses.
  13. Transitive reduction of the flat graph.
  14. **Ambiguity detection** (`crates/bevy_ecs/src/schedule/node.rs:597-657`) runs over every *disconnected* pair (O(n²) from `DagAnalysis.disconnected`).
      - Pairs covered by `ambiguous_with` or `ambiguous_with_all` are skipped.
      - Component ids listed in `Schedules.ignored_scheduling_ambiguities` are filtered out.
      - Exclusive pairs are reported with an empty component list.
  15. `build_schedule_inner` (`schedule.rs:1529`) produces `SystemSchedule`.
- **Graph algorithms:**
  - Toposort: Pierce's iterative Tarjan SCC (`crates/bevy_ecs/src/schedule/graph/tarjan_scc.rs:19`). Cycles are listed with Johnson's algorithm (`crates/bevy_ecs/src/schedule/graph/graph_map.rs:368-411`).
  - `DagAnalysis::new` (`crates/bevy_ecs/src/schedule/graph/dag.rs:280`) computes the transitive reduction and closure with the Habib–Morvan–Rampon method, plus a `reachable` n×n `FixedBitSet`.
- **Randomisation** (`crates/bevy_ecs/src/schedule/schedule.rs:1306-1309`):
  - It reinserts the flat-graph nodes in an order shuffled by `Xoshiro128PlusPlus(seed)`, which changes the Tarjan visit order. It is build-time only.
  - Auto sync distances still pin systems (TODO at `:1878-1881`). The docs recommend the single-threaded executor alongside it (`:1871-1877`).
- **`SystemSchedule`** (`crates/bevy_ecs/src/schedule/executor/mod.rs:73`) has these fields, all indexed by **topological position**:
  - `systems`, `system_conditions`
  - `system_dependencies`: in-degree in the reduced flat graph
  - `system_dependents`: successors
  - `set_conditions`, listed outer-first in hierarchy topological order
  - `sets_with_conditions_of_systems` and `systems_in_sets_with_conditions`: bitsets taken from the hierarchy reachability matrix (`crates/bevy_ecs/src/schedule/schedule.rs:1576-1610`)

  `update_schedule` (`:1625`) moves the systems out of the old schedule and back in with `Option::take`.
- **Lazy rebuild and the running schedule:** `Schedule::run` (`:571`) runs `check_change_ticks`, then `initialize` (which rebuilds only if `graph.changed`), then reads the fallback handler once, then calls `executor.run`. `World::try_schedule_scope` removes the schedule while it runs (`crates/bevy_ecs/src/world/mod.rs:3907`).

### 2.6 Auto sync points (`crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs`)
- **State:** `AutoInsertApplyDeferredPass{no_sync_edges, auto_sync_node_ids: HashMap<u32 distance, SystemKey>}` (`:27`). The map persists across rebuilds.
- **`build`** (`:72-220`):
  1. Walk the flat toposort, keeping `(distance, pending_sync)` per node.
     - A valid *explicit* `ApplyDeferred` is one with no conditions on itself or any ancestor set. It resets `needs_sync`.
     - Otherwise `needs_sync = pending || has_deferred`.
  2. For each out-edge:
     - If the edge is in `no_sync_edges` (`IgnoreDeferred`) and the target is not exclusive, the pending flag *bubbles* to the target.
     - Otherwise the edge weight is 1 when a sync is needed.
     - `target.distance = max(target.distance, node.distance + w)`.
  3. Second pass: wherever the distance differs across an edge, splice in the sync node for the target's distance. An explicit node at that distance is reused.
- **Effects:**
  - There is at most one auto `ApplyDeferred` per distance level, shared by independent chains (test `merges_sync_points_into_one`, `crates/bevy_ecs/src/schedule/schedule.rs:2148`).
  - Auto sync nodes are `ambiguous_with_all`.
  - `collapse_set` (`auto_insert_apply_deferred.rs:222`) carries `IgnoreDeferred` through sets.

### 2.7 Condition evaluation (both executors)
- **Within a condition list:** all conditions are evaluated without short-circuiting, using `fold(true, &&)` (`crates/bevy_ecs/src/schedule/executor/single_threaded.rs:219`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:789`). This lets stateful conditions advance their own state.
- **Skipped and failed conditions** both count as false. Failed ones are also reported to the handler with `ErrorContext::RunCondition`.
- **Set conditions run once per schedule run**, when the first system in the set is reached (the `evaluated_sets` bitset). A false result marks all of the set's systems completed.
- **A system's own conditions run even when an enclosing set has already skipped it** (`single_threaded.rs:107-113`; multi-threaded `should_run` at `:572-634`). As a result, `run_once` and other `Local`-based conditions advance anyway.

### 2.8 Executors
- **`SingleThreadedExecutor`:**
  - Its state is the bitsets `{evaluated_sets, completed_systems, unapplied_systems}` (`crates/bevy_ecs/src/schedule/executor/single_threaded.rs:32`).
  - The loop (`:53-169`) walks topological order:
    1. Evaluate set conditions, then the system's own conditions.
    2. Mark the system completed.
    3. If the system is `ApplyDeferred`, apply every system in `unapplied` in index order.
    4. Otherwise run it under `catch_unwind` and add it to `unapplied`.
  - If `apply_final_deferred` is set, everything left is applied at the end.
- **`MultiThreadedExecutor`** (`crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:86-148`):
  - Shared fields: `state: Mutex<ExecutorState>`, `system_completion: ConcurrentQueue` (bounded to n) and `starting_systems`.
  - `ExecutorState` holds:
    - `num_dependencies_remaining: Vec<usize>`
    - the bitsets `ready_systems`, `running`, `skipped`, `completed`, `unapplied` and `evaluated_sets`
    - flags `exclusive_running`, `local_thread_running`
    - per-system `SystemTaskMetadata{conflicting_systems, condition_conflicting_systems, dependents, is_send, is_exclusive}`
  - **`init`** (`:150-226`) precomputes every conflict bitset in O(n²).
  - **`run`** (`:233-319`):
    - Calls `ComputeTaskPool.scope_with_executor(false, main_thread_executor, |s| tick_executor())`.
    - The scope thread runs scope-local and external tasks but does *not* steal from the global pool.
    - Afterwards it applies the final deferred buffers and `resume_unwind`s any panic the handler stored.
  - **Completion protocol** (`:324-360`):
    1. A finished task pushes onto `system_completion`.
    2. It then loops: `try_lock`, drain the queue, decrement dependents (`signal_dependents`, `:752`), call `spawn_system_tasks`, unlock.
    3. It re-checks the queue and loops again if it is non-empty.

    A losing `try_lock` returns at once, so no completion is ever lost.
  - **`spawn_system_tasks`** (`:428-524`) iterates a copy of `ready`. **`can_run`** (`:531-567`) rejects a system when:
    - it is exclusive and anything is running;
    - it is `!Send` and the local thread is busy;
    - its set conditions or its own conditions conflict with `running`;
    - it is not skipped and `conflicting_systems ∩ running ≠ ∅`.

    A system skipped by its conditions signals its dependents immediately and triggers a re-scan.
  - **Where systems run:**
    - Send systems go to `scope.spawn` (workers).
    - `!Send` systems go to `spawn_on_external` (the main thread) or the scope thread.
    - Exclusive systems go to `spawn_on_scope`, the calling thread (`:677`).
  - **Exclusive deferred buffers:** this executor runs exclusive systems with `System::run`, which **applies the exclusive system's own buffers immediately**. The single-threaded executor applies them at the next sync point. The difference is mostly invisible, because exclusive systems cannot take `Commands` or `Deferred` (§2.1).
  - **Fallback:** without a pool (no_std or wasm), the default is the single-threaded executor (`crates/bevy_ecs/src/schedule/executor/mod.rs:48`).
- **bevy_tasks pieces the executor uses:**
  - `TaskPool{executor: Arc<async_executor::Executor>, threads}` (`crates/bevy_tasks/src/task_pool.rs:135`), with thread-local `LOCAL_EXECUTOR` and `THREAD_EXECUTOR` (`:145-148`).
  - `scope_with_executor` (`:336-368`) blocks the caller while it ticks the scope and external executors, until every spawned task resolves.
  - `Scope::{spawn, spawn_on_scope, spawn_on_external}` (`:653-686`). Each task is wrapped in `catch_unwind`.

### 2.9 Observers and triggers
- **Registration:**
  - An observer is an entity holding `Observer{system: Box, descriptor{event_keys, components, entities}, runner: fn ptr, conditions, error_handler, last_trigger_id, despawned_watched_entities}` (`crates/bevy_ecs/src/observer/distributed_storage.rs:207,394`).
  - Its `on_add` hook queues registration (`:451-492`), so an observer is live after the next flush. `World::spawn` flushes.
  - Exclusive systems are rejected as observers.
- **Index:**
  - `Observers` has dedicated fields `add`, `insert`, `discard`, `remove` and `despawn`, plus `cache: HashMap<EventKey, CachedObservers>` (`crates/bevy_ecs/src/observer/centralized_storage.rs:27-44`).
  - `CachedObservers{global_observers, component_observers: Map<ComponentId,{global_observers, entity_component_observers}>, entity_observers}` (`:119`). Every leaf is an `EntityHashMap<ObserverRunner>`, so the order *within* a leaf is arbitrary by design (`crates/bevy_ecs/src/observer/distributed_storage.rs:153-155`).
  - The first component observer for a lifecycle key sets the archetype flag `ON_*_OBSERVER` (`crates/bevy_ecs/src/observer/mod.rs:321-345`; flag bits at `crates/bevy_ecs/src/archetype.rs:368-378`).
- **Dispatch order within one trigger** (`crates/bevy_ecs/src/event/trigger.rs:179,457`):
  1. Global observers.
  2. Entity observers of the target.
  3. For each component: component-global observers, then component+entity observers.
- **Runner** (`crates/bevy_ecs/src/observer/runner.rs:35-122`):
  1. **Dedup**: if `last_trigger_id == world.last_trigger_id`, return. So `Insert<(A,B)>` runs an observer once.
  2. AND all conditions without short-circuiting.
  3. Build `On`.
  4. `run_unsafe`.
  5. Send a Failed result to the observer's handler or the fallback handler.
  6. `queue_deferred`, so commands go to the world queue rather than being applied between observers.
- **Propagation** (`crates/bevy_ecs/src/event/trigger.rs:279-336`):
  - Dispatch at the target; then, while `propagate` is set, read `Traversal` (default `&ChildOf`) on the current entity, call `set_event_target(next)`, and dispatch again.
  - Every hop gets a new trigger id and runs the global observers again.
  - There is no cycle check (`crates/bevy_ecs/src/traversal.rs:14-18`).
  - `propagate(false)` is shared trigger state, so it stops the next hop.
- **Timing:** `World::trigger` runs synchronously (`crates/bevy_ecs/src/world/deferred_world.rs:762`). `Commands::trigger` and `DeferredWorld::trigger` queue a command instead.
- **Cleanup:** `ObservedBy` `on_remove` (`crates/bevy_ecs/src/observer/distributed_storage.rs:513`) despawns an entity-observer once all the entities it watches are gone.

### 2.10 Hooks and lifecycle order
The rule is: when adding, hooks run before observers; when removing, observers run before hooks (`crates/bevy_ecs/src/observer/distributed_storage.rs:186-191`).

| Operation | Order |
|---|---|
| Spawn (`crates/bevy_ecs/src/bundle/spawner.rs:165-193`) | `on_add` hooks → Add observers → `on_insert` hooks → Insert observers |
| Insert, Replace mode (`crates/bevy_ecs/src/bundle/insert.rs:160-189,443-525`) | Discard observers → `on_discard` hooks (existing components, old value still readable) → move and write → `on_add` (new only) → Add observers → `on_insert` (all) → Insert observers |
| `insert_if_new` (Keep mode) | No Discard; Add and Insert fire only for components actually added |
| Remove (`crates/bevy_ecs/src/bundle/remove.rs:171-212`) | Discard observers → `on_discard` → Remove observers → `on_remove` → data removed |
| Despawn (`crates/bevy_ecs/src/world/entity_access/world_mut.rs:1720-1786`) | Despawn observers → `on_despawn` → Discard observers → `on_discard` → Remove observers → `on_remove` → `RemovedComponents` written → storage freed |

- Hooks and observers get a `DeferredWorld`. It allows no structural changes, because hooks run in the middle of an archetype move. `commands()` and `trigger` queue onto the world queue.
- Every structural operation on `EntityWorldMut` ends with `world.flush()`, so everything those hooks queued runs depth-first. Test `component_hook_order_recursive_multiple` (`crates/bevy_ecs/src/bundle/tests.rs:174`) expects the order A, B, D, C.

### 2.11 Messages
- **Buffers:**
  - `Messages<M>{messages_a, messages_b: {Vec<MessageInstance{id, msg}>, start_message_count}, message_count}` (`crates/bevy_ecs/src/message/messages.rs:95,331`).
  - `write` pushes to b with `id = count++` (`:125`).
  - `update()` swaps a and b, clears b, and sets `b.start = count` (`:193`). It asserts `a.start + a.len == b.start`.
- **Cursor:**
  - `MessageCursor{last_message_count}` defaults to 0, so a new reader sees the whole backlog (`crates/bevy_ecs/src/message/message_cursor.rs:54`).
  - Reading chains `a[last-a.start..]` and `b[last-b.start..]`, with saturating subtraction (`crates/bevy_ecs/src/message/iterators.rs:54`).
  - The cursor advances per yielded item, so a partial read leaves the rest unread.
  - Messages unread for two updates are dropped silently. `missed_messages` reports how many (`crates/bevy_ecs/src/message/message_cursor.rs:132`).
- **Update scheduling:**
  - `MessageRegistry.run_updates` skips types that have been idle for two updates (`crates/bevy_ecs/src/message/message_registry.rs:66`).
  - `message_update_system` runs in `First` (`crates/bevy_app/src/sub_app.rs:96-100`).
  - `bevy_time` switches it to `ShouldUpdateMessages::Waiting` and signals from `FixedPostUpdate`, so FixedUpdate readers never miss messages (`crates/bevy_time/src/lib.rs:101-104`).
- **`RemovedComponents`:** per-component `Messages<RemovedComponentEntity>`, updated by `World::clear_trackers` (`crates/bevy_ecs/src/world/mod.rs:1796`).
- **Parallel read:** `MessageParIter` splits the a and b slices into batches on the `ComputeTaskPool` (`crates/bevy_ecs/src/message/iterators.rs:150`).

### 2.12 Relationships
- **Source side:**
  - The source component (e.g. `ChildOf`) is forced **Immutable** by the derive (`crates/bevy_ecs/macro_logic/src/component.rs:310`). Every change therefore passes through hooks.
  - It gets `on_insert` (`crates/bevy_ecs/src/relationship/mod.rs:150`) and `on_discard` (`:219`).
- **Target side:** the target component gets `on_discard` (`:307`), and also `on_despawn` (`:332`) when `linked_spawn` is set.
- **`on_insert(S→T)`:**
  - Honours `RelationshipHookMode` (Run, Skip, RunIfNotLinked).
  - A self-reference without `ALLOW_SELF_REFERENTIAL` is warned about and removed.
  - For a one-to-one relationship, the previous source is evicted (`source_to_remove_before_add`, `crates/bevy_ecs/src/relationship/relationship_source_collection.rs:389`).
  - It then **queues** an `entry::<Target>().and_modify(add).or_insert`. A missing target is warned about and the relationship removed.
- **`on_discard(S)`:**
  - Removes S from T's collection **immediately**.
  - If the collection is now empty, it queues removal of the target component, guarded by "still empty".
- **Target hooks:**
  - The target's `on_discard` queues `try_remove::<Relationship>` on each source.
  - The target's `on_despawn` queues `try_despawn` on each source, so a linked despawn recurses through commands.
- **Collections:**
  - `Vec::remove` scans from the back (`:157`).
  - `Vec` `insert(i)` is push-then-swap, **not order-preserving**. `insert_stable` is the shifting version (`:190`).

### 2.13 Errors and labels
- **`BevyError`:**
  - Layout: `Box<{error: Box<dyn Error>, context: Vec<Cow<str>>, severity, panic_payload, backtrace}>`. It is boxed so `Result` stays one pointer wide (`crates/bevy_ecs/src/error/bevy_error.rs:262-281`).
  - A blanket `From<E: Error>` (`:536-552`) makes `?` work.
  - `Severity` levels are `Ignore < Trace < … < Error < Panic`, with `Panic` as the default (`:297-314`).
- **Handlers:**
  - Ready-made handlers: `panic`, `error`, `warn`, `info`, `debug`, `trace`, `ignore` (`crates/bevy_ecs/src/error/handler.rs:149-199`).
  - A handler change takes effect only after the running schedule finishes (`:111-113`).
- **Labels:**
  - `define_label!` uses `DynEq` and `DynHash` (`crates/bevy_ecs/src/label.rs:9-37`).
  - `Interner(RwLock<HashSet<&'static T>>)` leaks each distinct value once. After that, equality is a pointer compare (`crates/bevy_ecs/src/intern.rs:138-153`).

---

## 3. Hot paths and how Bevy makes them fast

| Path | Technique | Cite |
|---|---|---|
| Per-system run | One atomic tick increment. Statically dispatched, inlined `get_param` per param. A query re-matches archetypes only when the archetype generation changed. No allocation. | `crates/bevy_ecs/src/system/function_system.rs:662-746`; `crates/bevy_ecs/src/query/state.rs:444-455` |
| Scheduling decisions | No hashing at run time. Everything is `FixedBitSet` or `Vec<usize>` by topological index. Conflicts precomputed; `can_run` = a few `is_disjoint` calls. | `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:150-226,531-567` |
| Executor wakeups | No dispatcher thread. The finishing worker ticks under `try_lock`. Bounded lock-free completion queue. Exclusive and `!Send` systems run on the scope thread without a handoff. | `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:324-360,638-720` |
| Fewer barriers | One shared sync point per distance level. Transitive reduction. `chain_weak` drops edges between non-conflicting systems (used in render, Core2d/3d, extract and UI per PR 25128). | `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:72-220`; `crates/bevy_ecs/src/schedule/schedule.rs:1396` |
| Conditions | Set conditions evaluated once per run, not once per member system. | `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:219` |
| Lazy build | Rebuild only if `graph.changed`. Systems initialised once. | `crates/bevy_ecs/src/schedule/schedule.rs:612` |
| Commands | Append-only byte arena, one function pointer per command, monomorphised apply, no boxing. Entity ids reserved without a world lock. | `crates/bevy_ecs/src/world/command_queue.rs:102-174`; `crates/bevy_ecs/src/entity/mod.rs:781` |
| Observers and hooks | Archetype flag bits checked before any per-component loop. An event key with no observers returns early. Dedicated lifecycle caches skip hashing. Monomorphised runner function pointers. `#[inline(never)]` shared dispatch keeps code size small. Dedup is one `u32` compare. | `crates/bevy_ecs/src/archetype.rs:368-378,678`; `crates/bevy_ecs/src/world/deferred_world.rs:605,762` |
| Messages | `Vec` push. The registry stops swapping idle types. Ids are implicit from a counter. | `crates/bevy_ecs/src/message/message_registry.rs:66` |
| Errors | `BevyError` is one pointer; `Result<(), BevyError>` is register-sized. | `crates/bevy_ecs/src/error/bevy_error.rs:262` |

---

## 4. Rust-shaped mechanisms → V replacement

| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `IntoSystem` / `SystemParamFunction` impls for 0–16 params, `Marker` generics (`crates/bevy_ecs/src/system/function_system.rs:995`) | No variadics; coherence | The system is a struct; its fields are params; `fn (mut s S) run() !`. A generic `FunctionSystem[S]` boxed as an interface `ScheduleSystem` | High (verified) |
| `SystemParam::Item<'w,'s>` GAT, `StaticSystemParam` | Lifetimes; inference | Param structs hold raw pointers that are re-fetched each run. One `SystemParam` interface: `init(mut w, mut meta)`, `fetch(w, ticks) !`, `apply(mut w)`. Comptime `$for f in S.fields { $if f.typ is SystemParam { s.$(f.name).fetch(..)! } }` | High (verified) |
| `#[derive(SystemParam)]` | Trait impls need codegen | A plain struct whose fields are params. Comptime recurses when the field is a `$struct` that does not implement `SystemParam` | High (verified) |
| `Local<T>` + `SyncCell` | Per-system state must pass through the param trait; `!Sync` state | Any field that is not a param *is* local state, and persists in the struct. Optional `init(mut w World)` method for `FromWorld`. Keep `Local[T]` only as a naming alias | High |
| `ReadOnlySystemParam` / `ReadOnlySystem` unsafe markers (run conditions must be read-only) | Compile-time proof | Comptime check: every param field must also implement `ReadOnlyParam`, otherwise `$compile_error` | Medium (`$compile_error` in a `$for` branch unverified) |
| `ParamSet` (`crates/bevy_ecs/src/system/system_param.rs:558`) | Two `&mut` aliases are illegal | Drop it for non-exclusive params. The system access is the union, and intra-system conflicts are allowed (memory-safe, because structural changes are deferred). Keep the build-time panic for `&World` + world-borrowing params. Optional `ParamSet` alias for porting | Medium |
| `NonSend<T>` + `Send`/`Sync` | Compiler thread-safety | A main-thread resource flag (struct attribute `@[main_thread]`) or a `NonSend[T]` param type that sets the system's `NON_SEND` flag. `NonSendMarker` as a zero-size param. Debug-assert the thread id on access | High |
| `&mut World` with `UnsafeWorldCell` and `DeferredWorld` types | Borrow checker | A `&World` field marks a system exclusive (verified `$if f.typ is &World`). Hooks and observers get the `World` plus a debug `structural_lock` counter instead of a separate type | High / Medium |
| `In<T>` / `InRef` / `InMut` / `SystemInput::Inner<'i>` | Lifetime GATs | Input is a `run` argument, `fn (mut s S) run(input I) !O`, wrapped by `FunctionSystemIO[S, I, O]` | Medium (generic inference unverified) |
| `IntoResult` + `Never` impls | Accept several return types | Systems are `!` (or `!O`). `Skipped` is a distinct `IError` type checked with `err is Skipped` | High (verified) |
| `define_label!` + `DynEq`/`DynHash`/`dyn_clone` + leaked `&'static` interning | Dyn equality and hash for trait objects | Labels intern to a `u32` id from (type name + value hash). Enum labels via `typeof[T]().name + int(v)` | High |
| `ScheduleConfigs` from 1–20-tuples; `chain()` on tuples | Variadics | Arrays of a concrete `SystemConfigs` struct: `ecs.chain([ecs.sys[A](), ecs.sys[B]().after(set)])` | High |
| Edge options `TypeId → Box<dyn Any>` | Extensible without generics | A bitflag field `edge_flags u8` (weak, ignore_deferred) | High |
| `Option::take` moving systems out and back in `update_schedule` | Ownership | A stable `[]ScheduleSystem` array; `SystemSchedule` stores indices | High |
| `SyncUnsafeCell`, lifetime transmute in `scope`, `__rust_begin_short_backtrace` | Borrow checker; backtrace trimming | `unsafe {}` with raw pointers under the same invariants. Drop the backtrace shims | High |
| async `TaskPool`, `Scope`, `FallibleTask` | Futures-based pool | A persistent worker pool of OS threads, a job channel, a WaitGroup-joined scope, and per-thread job queues for "on scope" and "on main" (§7.3) | High (primitives verified) |
| `catch_unwind` (executors, per command, task pool) | Rust panics unwind | None. Panics are fatal (verified: a thread panic exits the process). Errors go to `!` | High |
| `CommandQueue` `OwningPtr<Unaligned>` + `repr(packed)` | Type erasure without boxing | Same layout on a **GC-scanned** `malloc` arena. The function pointer `apply_cmd[C]` returns the payload size | High (verified incl. GC hazard) |
| `LastTickGuard`, `flush_commands` start guard (Drop) | RAII | `defer { … }` | High |
| `SystemHandle::Strong` (Arc + Drop) | RAII | Plain `SystemId`, with explicit `unregister_system` | High |
| `DelayedCommands` submit on Drop (`crates/bevy_time/src/delayed_commands.rs:119`) | RAII | Closure scope `cmds.delayed(dur, fn (mut c Commands) {..})`, or explicit `.submit()` | Medium |
| `Event::Trigger<'a>` GAT + `unsafe trait Trigger` | Static dispatch strategy per type | `enum TriggerKind {global, entity, propagate, auto_propagate}` taken from a struct attribute (`@[entity_event: 'propagate']`) plus the `Trigger` struct | High |
| `EventPattern`, `Add<B>(PhantomData<B>)` | Type-level component list | `ecs.Add[B]` as an empty generic struct, or `world.observe_add[B](..)`. Component ids from `$for` over B | Medium (unverified) |
| `ObserverRunner` over `PtrMut` | Heterogeneous storage | Same: a `fn (mut w World, obs Entity, ctx &TriggerContext, ev voidptr, trig &Trigger)` pointer from a generic instance | High (fn-pointer-of-generic verified) |
| `*_risky` methods, `PhantomData` in `MessageId<M>` | Can't hide trait methods; unused generics illegal | Module-private fields; plain `u64` ids | High |
| `#[derive(Event/Message/Component)]`, `#[relationship(..)]` | Trait impls | Any struct; options via `@[attribute]`-declared struct attributes (verified) | High |
| `MaybeLocation` / `#[track_caller]` | Rust caller location | `@FILE`/`@LINE` in debug builds, or drop it | Medium |

---

## 5. V-way optimisation opportunities

1. **Monomorphised fetch, one virtual call per system.** `FunctionSystem[S].run_erased` expands every param's `fetch` inline through `$for`. The only dynamic dispatch is the interface call per system (verified). Add `@[direct_array_access]` to the column loops inside `Query`.
2. **Command arena on scanned memory, padded to 8.**
   - Allocate with `malloc` and `realloc`, which the GC scans. Do not use `[]u8` or `malloc_noscan` (verified hazard).
   - Store `[fnptr][u32 size][payload padded to 8]`, so an aligned payload can be passed straight to `apply_cmd[C]`. Copy it out only when the arena may grow during apply. Simpler: nested commands go to the world queue, as in Bevy, and the outer queue is read-only during apply.
   - Optional: a second `malloc_noscan` arena for commands that comptime proves pointer-free. It only helps if V can detect "contains pointers" at comptime *(unverified)*, and it makes ordering across two arenas harder. Not worth it initially.
3. **Precomputed executor tables as flat `[]u64` bitsets.** Port `FixedBitSet` as `[]u64` with `@[direct_array_access]` intersection loops. For schedules with 64 systems or fewer (most Bevy schedules), specialise to a single `u64` mask: `can_run` becomes `conflicts[i] & running == 0`.
4. **A simpler multi-threaded executor first.**
   - The scope (main) thread runs a dispatcher loop: pop a completion from a `chan int`, update the counters and bitsets, push ready jobs to the worker channel, and run exclusive or `NON_SEND` jobs itself.
   - This avoids Bevy's `try_lock` ticking on workers, at the cost of one channel hop per completion.
   - Measure, then optionally move to Bevy's "finisher ticks" design with `sync.Mutex.try_lock` (verified to exist).
5. **Static single-threaded fast path.** For a schedule with no conditions, the single-threaded executor is a flat `for i in 0..n` over pre-resolved function pointers, with `ApplyDeferred` resolved to "apply indices [k..m]" at build time. No bitsets are needed.
6. **Messages as two flat `[]M` plus start counts.** Ids are implicit (`id = start + index`), which drops `MessageInstance`. `swap` exchanges two array headers. Keep the "idle type stops swapping" optimisation. An opt-in per-worker `ParMessageWriter` merged at sync is a deliberate divergence, since ids would be assigned at merge.
7. **Observers in insertion-ordered flat arrays.** Store `[]ObserverEntry{entity, runner}`, with `map[u32]int` indices for the per-entity and per-component maps. This gives a deterministic order, a strict refinement of Bevy's "arbitrary". Keep the archetype flag bits and the empty-key early-out exactly.
8. **Hooks concatenated at comptime.** A relationship hook and a user hook become one generated `fn`, as Bevy's derive does (`crates/bevy_ecs/macro_logic/src/component.rs:252-268`).
9. **Labels as `u32`.** Set membership, `ambiguous_with` and ordering use integer keys, so the build graph can be `[]u32` adjacency lists instead of IndexMap.
10. **`-prod` plus `unsafe` world access.** Systems hold `&World`-derived raw pointers. Check access conflicts only at build time, then use `unsafe` unchecked reads in loops.

---

## 6. Parity-critical behaviour

**Systems and params**
- A system's first run sees every component as Added or Changed (`last_run = MAX-relative`, `crates/bevy_ecs/src/system/function_system.rs:781`).
- Every non-exclusive run increments the world change tick once.
- `Single` and `Populated` **skip**. Missing `Res` **fails**, and the default handler panics. `Option`/`If`/`Result` wrappers change this as listed in §2.1.
- Conflicts within one system panic at init in Bevy (B0001/B0002). If V allows them, document the divergence.
- `&World` excludes world-borrowing params. Exclusive systems are `NON_SEND`. Exclusive systems cannot be observers.

**Commands**
- Within one system, commands apply in push order.
- A command's own commands run immediately after it, depth-first. That holds for hooks and observers too.
- Buffers apply in topological index order at each `ApplyDeferred` and at the end of the schedule.
- An `EntityCommand` on a missing entity is an error, not a panic.

**Scheduling**
- The order of unordered systems is unspecified.
- `chain` adds edges *and* sync points (unless `chain_ignore_deferred`).
- `chain_weak` keeps an edge only where the two systems conflict, are exclusive, have deferred buffers, or conflict with the other's conditions. It also materialises transitive conflict edges.
- There is one auto sync point per distance level.
- Set conditions run once per schedule run. Own conditions run even if the system was skipped by its set. Within a list nothing short-circuits. Condition errors count as false.
- Group `run_if` is evaluated once; `distributive_run_if` once per member.
- A system added twice cannot be ordered against by function.
- Ambiguity detection is off by default.
- Build errors are listed in `crates/bevy_ecs/src/schedule/error.rs:22`.

**Observers**
- At most once per trigger id. Global → entity → component order.
- Hooks before observers on add and insert; observers before hooks on discard, remove and despawn.
- `Commands::trigger` is deferred; `World::trigger` is immediate.
- Propagation re-runs global observers at each hop. There is no cycle check.
- An observer is registered at the next flush. An entity observer despawns itself once every entity it watches is gone.

**Messages**
- A new reader sees the backlog. Messages unread for two updates are dropped silently. FIFO per type.
- Updated in `First`, or after fixed steps when `bevy_time` is present.

**Relationships**
- Source components are immutable. The target collection updates at the next flush. Removal from the collection is immediate.
- Self-reference is rejected unless allowed. A missing target removes the relationship with a warning.
- `linked_spawn` despawns recursively through commands. One-to-one relationships evict the previous source. `Vec` `insert` is swap-based.

**Tests worth porting**

Systems (`crates/bevy_ecs/src/system/`):
- `mod.rs`:
  - basics: `simple_system` (`:472`), `changed_resource_system` (`:578`), `local_system` (`:996`), `non_send_system` (`:1064`)
  - `With`/`Without` disjointness: the `or_*`/`any_of_*` set (`:629-854`), `disjoint_query_mut_system` (`:870`)
  - conflicts: `conflicting_query_mut_system` (`:862`), `conflicting_system_resources*` (`:970-990`), `get_system_conflicts` (`:1205`)
  - change ticks: `system_state_change_detection` (`:1347`), `pipe_change_detection` (`:1796`)
  - fallible: `simple_fallible_system` (`:1905`), `simple_fallible_exclusive_system` (`:1920`), `with_input` (`:1983`)
- `system_param.rs`: `system_param_*` derive tests (`:2904-3069`), `missing_resource_error` (`:3132`), `missing_message_error` (`:3146`), `mutable_world_*` (`:3187-3308`), `exclusive_systems_are_non_send` (`:3355`).
- `access.rs`: `check_compatibility` (`:358`), `conflict_reporting` (`:382`), `try_add_returns_correctly` (`:436`).
- `system_registry.rs`: `nested_systems` (`:1069`), `cached_system` (`:1127`), `run_system_recursive` (`:1342`), `wrong_system_type` (`:1374`), `run_system_invalid_params` (`:1315`).

Command queue (`crates/bevy_ecs/src/world/command_queue.rs`): `test_command_queue_inner` (`:477`), `test_command_queue_inner_nested_panic_safe_handled` (`:593`, ordering only), `test_uninit_bytes` (`:660`).

Commands (`crates/bevy_ecs/src/system/commands/mod.rs`): `commands` (`:2601`), `append` (`:3081`), `despawn_all_command_despawns` (`:3113`), `entity_commands_entry` (`:2549`).

Schedule (`crates/bevy_ecs/src/schedule/`):
- `mod.rs`:
  - ordering: `order_systems` (`:199`), `add_systems_correct_order_nested` (`:275`)
  - conditions: `multiple_conditions_on_system_sets` (`:435`), `system_set_conditions_and_change_detection` (`:523`), `mixed_conditions_and_change_detection` (`:573`)
  - `schedule_build_errors` (`:629-838`) and `system_ambiguity` (`:903-1320`)
  - `parallel_execution` (`:173`)
- `schedule.rs`:
  - auto sync: `inserts_a_sync_point` (`:2029`), `explicit_sync_point_used_as_auto_sync_point` (`:2046`), `conditional_explicit_sync_point_not_used_as_auto_sync_point*` (`:2064-2122`), `merges_sync_points_into_one` (`:2148`), `bubble_sync_point_through_ignore_deferred_node` (`:2224`)
  - `chain_ignore_deferred` variants (`:2389-2552`) and the 20 weak-ordering tests (`:3088-3572`)
  - `schedule_builds_randomly_with_shuffler` (`:2991`): port it as "all valid orders reachable", because the seeds are specific to Xoshiro.
- `condition.rs`: `run_condition_combinators`, `multiple_run_conditions_is_and_operation` (`:1950-2045`).
- `executor/mod.rs`: the `*_validation_{failure,skip,success}` matrix (`:635-920`).
- `executor/multi_threaded.rs`: `skipped_systems_notify_dependents`, `exclusive_system_reporting_send_releases_the_local_thread`.
- `graph/dag.rs`: `toposort`, `flatten`, `overlapping_groups` (`:746-1004`).

Observers (`crates/bevy_ecs/src/observer/mod.rs`):
- order: `observer_order_spawn_despawn` (`:535`), `observer_order_replace` (`:599`), `observer_order_recursive` (`:619`)
- dedup: `observer_multiple_matches` (`:759`)
- propagation: `observer_propagating*` (`:1202-1425`)
- run conditions: `observer_run_condition_*` (`:1618-1700`)
- cleanup: `despawning_observer_removes_observed_by` (`:1879`), `observer_system_despawns_observer` (`:1930`)

Hook order (`crates/bevy_ecs/src/bundle/tests.rs`): `component_hook_order_*` (`:76-174`).

Messages: `test_events` (`crates/bevy_ecs/src/event/mod.rs:487`; it covers messages despite the filename) and the cursor tests (`:734-858`).

Relationships:
- `hierarchy.rs`: `hierarchy` (`crates/bevy_ecs/src/hierarchy.rs:534`), `insert_children` (`:619`), `self_parenting_invalid` (`:747`), `replace_children_order` (`:1026`).
- `relationship/`: `self_relationship_succeeds_with_allow_self_referential` (`crates/bevy_ecs/src/relationship/mod.rs:842`), `one_to_one_relationship_reinsert` (`crates/bevy_ecs/src/relationship/relationship_source_collection.rs:806`).

---

## 7. Input for decisions

### 7.1 D1: system-param encoding (evidence: verified with V 0.5.2)
- **Recommend:** a system is a struct, and **every field that implements the `ecs.SystemParam` interface is a param**. The other fields are handled as follows:
  - a `&World` field makes the system exclusive;
  - any other struct field that contains params is a user param group, found by recursion;
  - every remaining field is local state.

  This removes `Local`, `#[derive(SystemParam)]` and `StaticSystemParam` all at once. Verified pieces:
  - `$if f.typ is Interface` matches `Res[T]`
  - recursion into nested structs
  - `s.$(f.name).method()` dispatching per field
  - interface boxing of `FunctionSystem[S]`
  - `f.attrs`, and struct attributes with an `@[attribute] pub struct System{schedule string}` schema (no warning)
- **Keep Bevy's four-phase lifecycle** as interface methods: `init` (state and access), `fetch(..) !`, `apply`, and an optional `queue`. Return `Skipped{}` from `fetch` to skip a run.
- **Optional params:** use a field attribute `@[optional]` (verified readable), or an `Opt[P]` wrapper. A `?Res[T]` field type is *(unverified)* with comptime dispatch.
- **Access sets:** build them at init time, not comptime, because `ComponentId`s are dense per world. `typeof[T]().idx` is a hash-like `int` (e.g. `1476452787`), so it needs a registry that maps it to a dense id.
- **Interpolation gotcha:** `${typeof(s.$(f.name)).name}` and `${s.$(f.name).x()}` do not parse inside string interpolation. Assign to a local first.
- **Closure systems** (`system_closure` example): support `fn [captures] (mut w World) !` as an exclusive closure system. Closures with typed params cannot be reflected *(unverified that V exposes function parameter types at comptime)*.

### 7.2 D8: errors and panics
- **Recommend:** systems, conditions, observers and commands return `!`. Define these types:
  - `struct EcsError { Error; message string; context []string; severity Severity; cause ?IError }`
  - `struct Skipped { Error; param string; reason string }`
  - `ErrorContext` as a sum type `System | RunCondition | Command | Observer`
  - `FallbackErrorHandler` as a resource holding `fn (err IError, ctx ErrorContext)`, defaulting to "panic if severity == .panic, else log"

  Do not name the message field `msg`: a field `msg` alongside `msg()` printed an empty message in the test. Verified pieces: `err is Skipped` and the `EcsError{...err, context: ctx}` rebuild.
- **Panics:** keep them fatal. V cannot catch them; a panic in any thread exits the process (verified). This matches Bevy's default handler, which re-panics `Severity::Panic`.
- **The real divergence:** Bevy users who install a `warn` handler survive a panicking system; V users don't. Mitigate by turning Bevy panic sites that are user errors into `!` returns. Examples: an `EntityCommand` on a missing entity (Bevy already does this), and `Single` (already a skip).
- **Cache the handler per schedule run**, as Bevy does (`crates/bevy_ecs/src/schedule/schedule.rs:584`).

### 7.3 D12: tasks without async (what the executor actually needs)
These are taken from `crates/bevy_tasks/src/task_pool.rs:135-686` and `multi_threaded.rs`:
1. A persistent pool of N worker threads. V's `spawn` makes one OS thread per call, so do not spawn per system.
2. `scope(f)`, which blocks the caller until every spawned job is done (a `sync.WaitGroup`, verified). While it blocks, the caller drains its *own* job queue (`spawn_on_scope`, for exclusive systems) and the main-thread queue (`spawn_on_external`, for `NON_SEND` systems).
3. A completion channel (`chan int`, verified) or a lock-free ring.
4. `try_lock` (verified) if Bevy's "finisher ticks" design is used.
5. No per-task panic capture.

- **API shape:** `pool.scope(fn [..] (mut s Scope) { s.spawn(job); s.spawn_on_scope(job) })`. A job is `fn ()` or a small struct with a `run()` method. `thread T` remains fine for `AsyncComputeTaskPool`-style fire-and-forget work, but not for the executor.
- **Web:** use the single-threaded executor, as Bevy does without std or the `multi_threaded` feature.

### 7.4 ParamSet and NonSend
- **ParamSet:**
  - Drop it for non-exclusive params, and document "V allows conflicting params in one system; Bevy panics (B0001)". Every valid Bevy `ParamSet` program ports to two plain fields.
  - Keep the build-time check that `&World` cannot coexist with world-borrowing params (`mutable_world_*` tests). This is a real hazard: structural changes invalidate cached query and resource pointers.
  - One caveat: with D9 change detection, two mutable views of one column within a system must both mark changes. Define the rule there.
  - Usage to port: `examples/showcase/alien_cake_addict.rs:271`, `examples/3d/shadow_caster_receiver.rs`, `examples/ui/text/multiline_text_input.rs`, `examples/tools/scene_viewer/scene_viewer_plugin.rs`, plus 7 engine files (camera_controller, ui_widgets popover, sprite_render mesh2d material).
- **NonSend:** the roadmap's "main-thread-only resources" is right for *data*. Bevy's actual unit of scheduling is the **system flag** `NON_SEND`, so V needs:
  1. a resource attribute or `NonSend[T]` param type that sets the flag;
  2. a `NonSendMarker` zero-size param for systems that call window or OS APIs without ECS data (`bevy_winit`, `bevy_render` window and `task_pool_plugin` use it);
  3. a `MainThreadExecutor` equivalent, so a render sub-app's `NON_SEND` systems reach the real main thread;
  4. a debug-only thread-id assertion on access, standing in for Bevy's abort.

---

## 8. Spec and roadmap divergences

1. **The spec says components have `on_replace` hooks.** 0.20 uses `on_discard`, `Discard` and `DISCARD` (`crates/bevy_ecs/src/lifecycle.rs:410`).
2. **The spec says "Exclusive systems take `&mut World`".** In 0.20 that is a param, and exclusivity is computed (`crates/bevy_ecs/src/system/access.rs:14-28`; `_release-content/migration-guides/function_systems.md`). `ExclusiveFunctionSystem` no longer exists.
3. **The spec puts delayed commands under ECS Commands.** They are in `bevy_time` (`crates/bevy_time/src/delayed_commands.rs`). They depend on `Time` and use Drop to submit.
4. **The spec and gap register say "Panics cannot be caught … Treat panics as fatal; document divergence".** This is correct, but the divergence is smaller than implied: Bevy's default handler also panics. Observers are not wrapped individually; their panics surface through the triggering system or command.
5. **The spec's example `fn (mut s Movement) run()` has no `!`.** Fallible systems need `run() !`, and observer and piped systems need an input argument.
6. **The roadmap's "`ParamSet` … not needed".** True for memory safety, but it changes observable behaviour: B0001/B0002 panics become accepted programs. The roadmap must also keep the exclusive-param exclusion (§7.4).
7. **The roadmap's "Main-thread-only resources replace `NonSend`".** This misses the per-system `NON_SEND` flag, `NonSendMarker` and `MainThreadExecutor` (§7.4).
8. **The roadmap's D12 "`thread T` as the task handle".** Insufficient; see §7.3.
9. **The roadmap's D7 "component storage kept free of GC-scanned pointers".** Under V's default GC this means storage *must* be POD or *must* be allocated scanned. A noscan buffer holding a `string` corrupts (verified, 1999/2000). The same applies to the command arena and message buffers.
10. **The spec's Scheduling list is missing:**
    - ordering: `before_weak`/`after_weak`, `chain_ignore_deferred`, `*_ignore_deferred`
    - conditions: `distributive_run_if`, condition combinators (`and_then`, `or_else`, eager forms), `common_conditions`
    - building: `ScheduleBuildSettings`, `ScheduleBuildPass` extensibility, the `ScheduleBuilt` event, `remove_systems_in_set` with `ScheduleCleanupPolicy`
    - execution: `ApplyDeferred` as an explicit system, `MainThreadExecutor`, custom `SystemExecutor` (example `custom_executor`)
    - stepping (`Stepping`, in bevy_ecs, not only dev_tools)
11. **The spec's Systems list is missing:**
    - composition: system piping and `map`, `In`/`InRef`/`InMut` inputs
    - runtime and one-shot: `SystemParamBuilder` (runtime-built params), `run_system_cached`, `SystemState`, `RunSystemOnce`
    - params and wrappers: `If<P>`, `Option`/`Result`/`Vec` wrappers, `PopulatedMessageReader`, `MessageMutator`, `RemovedComponents`, `ParallelCommands`
12. **Schedule randomisation is debug-only (`feature = "debug"`) and build-time only.** It cannot move systems across auto sync distances. Its release status is uncertain, since the note is in `_release-content`.
13. **The spec says observers use `On<Add, A>`-style events.** The 0.20 code uses `On<Add<A>>` (`EventPattern`, `crates/bevy_ecs/src/event/mod.rs:118`). Pointer events are flat (`PointerPress`), per `_release-content/migration-guides/flat_pointer_events.md`.
14. **Missing from both docs:**
    - message update gating by fixed timestep (`ShouldUpdateMessages`)
    - the two-update drop rule
    - observer cleanup via `ObservedBy`
    - hierarchy validation moving to `bevy_app` (`crates/bevy_app/src/hierarchy.rs:64`)
    - the `ArchetypeCreated` event (key 6)
15. **Roadmap Phase 2 lists `Single` and `Populated`, but their skip semantics need D8's `Skipped` type**, which is Phase 3. Pull a minimal `Skipped` error into Phase 2.

---

## 9. Examples

All 35 `examples/ecs/` entries in `Cargo.toml` (lines 2428–5714) are in this area. Each `name` equals the file stem:

| Area | Examples |
|---|---|
| Systems and params | `ecs_guide`, `system_param`, `generic_system`, `system_closure`, `system_piping`, `fallible_params`, `startup_system`, `callbacks` |
| Scheduling | `custom_schedule`, `run_conditions`, `fixed_timestep`, `nondeterministic_system_order` (ambiguity detection), `custom_executor`, `system_stepping` (`required-features = ["bevy_debug_stepping"]`, `Cargo.toml:2800`) |
| Commands and one-shots | `one_shot_systems`, `delayed_commands` (bevy_time) |
| Errors | `error_handling`, `fallible_params` |
| Observers, events, hooks | `observers`, `observer_propagation`, `component_hooks`, `removal_detection`, `immutable_components` |
| Messages | `message` |
| Relationships | `hierarchy`, `relationships` |
| Part A, overlapping | `change_detection`, `custom_query_param`, `dynamic`, `entity_disabling`, `iter_combinations`, `parallel_query`, `contiguous_query`, `extraction`, `state_scoped` |
| Out of scope | `hotpatching_systems` (`required-features = ["hotpatching"]`, `Cargo.toml:5500`; maps to V `-live`) |

Related examples outside `ecs/`:
- `app/custom_loop`, `app/thread_pool_resources`, `app/headless`, `app/log_layers_ecs` (`NonSend`)
- `async_tasks/async_compute`, `async_tasks/async_channel_pattern`, `async_tasks/external_source_external_thread` (D12)
- `showcase/alien_cake_addict` (`ParamSet`)
- the picking and UI examples that use `.observe(..)`, e.g. `ui/ui_drag_and_drop`, `ui/scroll_and_overflow/scroll` (propagation through `ChildOf`)
