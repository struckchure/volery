# 01 — bevy_ecs part A: data model and queries

> **Status:** reference study · 2026-11-08 · input for Phase 0 decisions D1, D7, D9, D10, D13 and the Phase 2 spec.
> **Source:** Bevy v0.20.1 (`crates/bevy_ecs/Cargo.toml:3`), read-only checkout at `.ref/bevy`. Line numbers refer to that checkout.
> **Citation convention:** short paths such as `entity/mod.rs:846` are relative to `crates/bevy_ecs/src/`. `bevy_ptr`, `benches/`, `examples/` and `_release-content/` are given from the repo root. `system/query.rs` and `system/function_system.rs` are in `bevy_ecs/src` too.
> **Scope:** `bevy_ptr`; in `bevy_ecs/src`: `storage/`, `entity/`, `component/`, `archetype.rs`, `bundle/`, `spawn.rs`, `change_detection/`, `query/`, `world/`, `entity_disabling.rs`, `resource.rs`, `batching.rs`, `intern.rs`, `name.rs`; `benches/benches/bevy_ecs/`. Systems, schedules, observers, messages, relationships, commands and errors belong to part B and appear here only where the data model depends on them.
> **`_release-content/`:** in this checkout it holds the 0.19 → 0.20 notes (per-column change ticks, `on_discard`, `iter_many` results). They describe 0.20 itself, not post-0.20 work. Cited where used.
> **V claims:** "(verified)" means checked with a scratch program in `/tmp/volery-vcheck-ecs-data/` against the installed `V 0.5.2`. "(unverified)" means not checked.

---

## 1. Purpose and public surface

### 1.1 bevy_ptr (`crates/bevy_ptr/src/lib.rs`)
Type-erased pointers that `bevy_ecs` uses to move component bytes without knowing `T`:
`Ptr<'a, A>` (shared, :291), `PtrMut<'a, A>` (exclusive, :307), `OwningPtr<'a, A>` (owns the value, must be dropped or moved, :329), `MovingPtr<'a, T, A>` (typed move-out-of-place, :353), `ThinSlicePtr<'a, T>` (slice without length in release builds, :1114), `ConstNonNull<T>` (:166). `A` is `Aligned` or `Unaligned` (:24, :30). Macros `move_as_ptr!` (:1345) and `deconstruct_moving_ptr!` (:1525) move a bundle into a `MovingPtr` and split it into fields without a copy.

### 1.2 Entities (`crates/bevy_ecs/src/entity/`)
- `Entity` (64-bit id), `EntityIndex`, `EntityGeneration`, `Entity::PLACEHOLDER` (`entity/mod.rs:529`).
- `EntityAllocator`: `alloc`, `alloc_many`, `free`, `free_many`, `build_remote_allocator`, `has_remote_allocator` (`entity/mod.rs:706-799`). `RemoteAllocator` (`entity/remote_allocator.rs:1045`): `alloc`, `is_closed` (:1084).
- `Entities` (location table): `get_spawned`, `get`, `contains`, `contains_spawned`, `check_can_spawn_at`, `count_spawned`, `entity_get_spawned_or_despawned_by/_tick` (`entity/mod.rs:827-1108`).
- Errors: `EntityNotSpawnedError::{Invalid, ValidButNotSpawned}` (:1161), `SpawnError::{AlreadySpawned, Invalid}` (:1112).
- Collections: `EntityHash` (:`entity/hash.rs`), `EntityHashMap/Set`, `EntityIndexMap/Set`, `UniqueEntityVec/Slice/Array`, `EntitySet` traits; `MapEntities`, `EntityCloner` (`entity/clone_entities.rs`).

### 1.3 Components and resources (`component/`, `resource.rs`)
- `trait Component: Send + Sync + 'static` (`component/mod.rs:530`): `STORAGE_TYPE` (:532), `type Mutability` (:540), hooks `on_add / on_insert / on_discard / on_remove / on_despawn` (:543-563), `register_required_components` (:572), `clone_behavior` (:582), `map_entities` (:668), `relationship_accessor` (:673), `HAS_SUMMARY_TICK` (:691). All set by `#[derive(Component)]` + `#[component(...)]`.
- `StorageType::{Table (default), SparseSet}` (:763); `Immutable` / `Mutable` (:732, :743).
- `ComponentId`, `ComponentInfo`, `ComponentDescriptor` (dynamic components with explicit `Layout` + drop fn), `Components` (`component/info.rs:31, :180, :213, :386`); `ComponentIds` (atomic counter), `ComponentsRegistrator`, `ComponentsQueuedRegistrator` (`component/register.rs:18, :64, :429`); `RequiredComponents` (`component/required.rs:120`).
- Reserved ids (`component/constants.rs`): `ADD=0, INSERT=1, DISCARD=2, REMOVE=3, DESPAWN=4, IS_RESOURCE=5, ARCHETYPE_CREATED=6`, asserted in `World::bootstrap` (`world/mod.rs:161-186`).
- `trait Resource: Component {}` (`resource.rs:87`). Resources are components on singleton entities tagged `IsResource(ComponentId)` (:124); `ResourceEntities` caches `ComponentId → Entity` (:91).

### 1.4 Storage (`storage/`)
`Storages { sparse_sets, tables, non_sends }` (`storage/mod.rs:43`); `Tables`, `Table`, `TableId`, `TableRow`, `Column` (`storage/table/`); `SparseSets`, `ComponentSparseSet`, `SparseSet<I, V>` (`storage/sparse_set.rs`). Public only for inspection; no safe mutable API.

### 1.5 Archetypes (`archetype.rs`)
`Archetype`, `ArchetypeId` (`EMPTY = 0`, :97), `ArchetypeRow`, `ArchetypeEntity`, `Archetypes`, `ArchetypeGeneration`, `Edges`, `ComponentIndex` (:770).

### 1.6 Bundles and spawning (`bundle/`, `spawn.rs`)
- `unsafe trait Bundle: DynamicBundle` (`bundle/mod.rs:168`), `BundleFromComponents` (:191), `DynamicBundle { type Effect }` (:206), `NoBundleEffect` (:254). Every `Component` is a `Bundle` (`bundle/impls.rs:16`); tuples of bundles up to 16 are bundles (`bundle/impls.rs:57, :176`).
- `BundleInfo`, `BundleId`, `Bundles`, `InsertMode::{Replace, Keep}` (`bundle/info.rs:63, :27, :395, :53`).
- `BundleScratch` / `BundleWriter`: build a bundle at runtime in a bump-allocated scratch buffer (`bundle/writer.rs:17, :79`).
- Related spawning: `Spawn<B>`, `SpawnIter`, `SpawnWith`, `WithRelated`, `WithOneRelated`, `SpawnRelated::spawn / spawn_one`, `related!` (`spawn.rs:41-487`).

### 1.7 Change detection (`change_detection/`)
`Tick`, `ComponentTicks`, `AtomicTick`, `CheckChangeTicks` (`change_detection/tick.rs`); `DetectChanges` / `DetectChangesMut` (`change_detection/traits.rs:27, :127`) with `is_added`, `is_changed`, `last_changed`, `added`, `set_changed`, `set_added`, `set_last_changed`, `bypass_change_detection`, `set_if_neq` (:221), `replace_if_neq` (:303), `clone_from_if_neq` (:351); `Ref`, `Mut`, `Res`, `ResMut`, `MutUntyped`, `ContiguousRef`, `ContiguousMut` (`change_detection/params.rs`). Constants `CHECK_TICK_THRESHOLD = 518_400_000`, `MAX_CHANGE_AGE = u32::MAX - (2*THRESHOLD - 1)` (`change_detection/mod.rs:21, :26`).

### 1.8 Queries (`query/`, plus `system/query.rs`)
- **Data** (`QueryData`, `query/fetch.rs:324`): `Entity`, `EntityLocation`, `SpawnDetails`, `EntityRef`, `EntityMut`, `FilteredEntityRef/Mut`, `EntityRefExcept/MutExcept<B>`, `&Archetype`, `&T`, `&mut T`, `Mut<T>`, `Ref<T>`, `Option<D>`, `AnyOf<(..)>` (:3600), `Has<T>` (:3451), `NestedQuery<D, F>` (:3037), `NameOrEntity`, tuples 0..=15, `#[derive(QueryData)]` structs.
- **Filters** (`QueryFilter`, `query/filter.rs:84`): `With<T>` (:142), `Without<T>` (:253), `Or<(..)>` (:370), `Allow<T>` (:624), `Added<T>` (:757), `Changed<T>` (:996), `Spawned` (:1222), tuples, `#[derive(QueryFilter)]`.
- **Traits**: `WorldQuery` (`query/world_query.rs`), `QueryData`, `ContiguousQueryData` (:409), `IterQueryData` (:460), `ReadOnlyQueryData` (:467), `SingleEntityQueryData` (:477), `ReleaseStateQueryData` (:490), `ArchetypeQueryData` (:501), `ArchetypeFilter`.
- **State and iterators**: `QueryState<D, F>` (`query/state.rs:79`), `Query<'w, 's, D, F>`, `QueryIter`, `QueryManyIter`, `QueryCombinationIter`, `QueryParIter`, `QueryContiguousIter`, `QueryBuilder`, `QueryLens`.
- **`Query` methods** (`system/query.rs`): `iter(_mut)`, `iter_many(_mut)`, `iter_many_unique(_mut)`, `iter_combinations(_mut)`, `par_iter(_mut)`, `par_iter_many(_unique)(_mut)`, `contiguous_iter(_mut)`, `contiguous_par_iter(_mut)`, `get(_mut)`, `get_many(_mut)`, `get_many_unique(_mut)`, `single(_mut)`, `is_empty`, `contains`, `count`, `transmute_lens(_filtered)`, `join(_filtered)`, `as_readonly`, `reborrow`; `QueryIter::sort*` (`query/iter.rs:576-955`).
- **Access**: `Access`, `FilteredAccess`, `AccessFilters`, `FilteredAccessSet` (`query/access.rs:227, :609, :916, :965`).

### 1.9 World (`world/`)
- `World` (`world/mod.rs:98`): `spawn` (:1245), `spawn_empty`, `spawn_at` (:1078), `spawn_empty_at`, `spawn_batch` (:1319), `insert_batch` (:2541), `try_insert_batch`, `despawn`, `despawn_no_free`, `despawn_all::<F>` (:1691), `despawn_all_where::<D, F>`, `entity/entity_mut/get_entity/get_entity_mut` (taking `Entity`, `[Entity; N]`, `&[Entity]`, `&EntityHashSet` via `WorldEntityFetch`), `get`, `get_mut`, `modify_component`, `query`, `query_filtered`, `try_query`, resource API (`insert_resource`, `init_resource`, `resource(_mut)`, `resource_scope`, `resource_entity`), `register_component`, `register_disabling_component`, `increment_change_tick`, `check_change_ticks` (:3393), `clear_trackers`, `flush`, `clear_entities`.
- `EntityRef`, `EntityMut`, `EntityWorldMut` (`world/entity_access/world_mut.rs:54`), `Entry` API, `DeferredWorld` (`world/deferred_world.rs:28`), `UnsafeWorldCell` (`world/unsafe_world_cell.rs:85`), `UnsafeEntityCell` (:791).

### 1.10 Smaller modules
- `entity_disabling.rs`: `Disabled` (:136), `DefaultQueryFilters { disabling: SmallVec<[ComponentId; 4]> }` (:175), `World::register_disabling_component`.
- `batching.rs`: `BatchingStrategy { batch_size_limits: Range<usize>, batches_per_thread }` (:24), `calc_batch_size` (:94).
- `intern.rs`: `Interned<T>(&'static T)` (:54), `Internable::leak` (:104), `Interner<T>(RwLock<HashSet<&'static T>>)` (:138). Used for schedule and system-set labels.
- `name.rs`: `Name(HashedStr)` (:50), a `Cow<'static, str>` with a precomputed hash; `NameOrEntity` query data (:157).

---

## 2. Internals

### 2.1 Entity id
- `Entity` is `#[repr(C, align(8))] { index: EntityIndex, generation: EntityGeneration }`, field order swapped on big-endian so the struct equals a `u64` (`entity/mod.rs:423-432`). `to_bits = index_bits | generation << 32` (:566).
- `EntityIndex(NonMaxU32)` (:151). `u32::MAX` is never a valid index; it is the niche, so `Option<Entity>` is 8 bytes (test `entity_niche_optimization`, :1240). The raw bits are the `NonMaxU32` internal representation, obtained by transmute (:180). `nonmax` stores `index ^ u32::MAX`, so the low word of `to_bits` is `!index`. `PLACEHOLDER` is index `u32::MAX - 1`.
- `EntityGeneration(u32)`, wrapping; `cmp_approx` uses a signed difference with `DIFF_MAX = 1 << 31` (:327). Generations are not `Ord`.
- `Eq`, `Ord` and `Hash` all go through `to_bits` for codegen (:436-483). Ordering is by generation, then by **descending** index, because of the inverted low word. Test `entity_comparison` asserts `(idx 1, gen 1) > (idx 2, gen 1)` and `(idx 9, gen 1) < (idx 1, gen 9)` (:1280-1400).
- `EntityHash`: `bits.wrapping_mul(0x9e37_79b9_0000_0001)`, a single multiply that keeps nearby ids in nearby buckets and spreads bit flips into SwissTable's top 7 bits (`entity/hash.rs:47-77`; tests `entity_hash_keeps_similar_ids_together`, `entity_hash_id_bitflip_affects_high_7_bits`, `entity/mod.rs:1421, :1438`).

### 2.2 Entity metadata (`Entities`)
- `Entities { meta: Vec<EntityMeta> }`, indexed by `EntityIndex` (`entity/mod.rs:827`). `EntityMeta { generation, location: Option<EntityLocation>, spawned_or_despawned: { by: MaybeLocation, tick: Tick } }` (:1181).
- `EntityLocation` is `repr(align(8))` and 16 bytes: `archetype_id: u32`, `archetype_row: NonMaxU32`, `table_id: u32`, `table_row: NonMaxU32` (:1211).
- Lifecycle (module docs, `entity/mod.rs:1-80`): **unallocated → allocated** (allocator handed out the id) **→ spawned** (has a location) **→ despawned** (location `None`) **→ freed** (generation bumped, id back in the allocator). `get_spawned` reports a generation mismatch as `Invalid`, and a matching generation without a location as `ValidButNotSpawned` (:846).
- `mark_free(index, generations)` bumps the generation by `generations` and warns on wrap (:989). `ensure_index_index_is_valid` grows `meta` to its full capacity with `EntityMeta::FRESH`, on a cold path (:969).
- The spawn/despawn tick per index is kept for the `Spawned` filter and `SpawnDetails`. `check_change_ticks` clamps it like any other tick (:1073).

### 2.3 Entity allocator and remote allocation (`entity/remote_allocator.rs`)
- `Allocator { shared: Arc<SharedAllocator>, local_free: Box<ArrayVec<Entity, 128>> }` (:900). `SharedAllocator { free: FreeList, fresh: FreshAllocator, is_closed: AtomicBool }` (:829).
- **Fresh ids:** `FreshAllocator { next_entity_index: AtomicU32 }`; panics when it overflows `u32::MAX` (:749-800).
- **Free list:** `FreeBuffer([Chunk; 24])`. Chunk capacities are 512, 512, 1024, …, 2^31, so chunks never move once allocated. Chunks are allocated lazily. Index → (chunk, offset) comes from `leading_zeros` (:245-300). `Slot` stores an `Entity` in atomics so a remote reader can do an optimistic read (:61).
- **`FreeCount(AtomicU64)`** packs three fields (:400-512): a 33-bit length (with `1 << 32` meaning zero, so the count can underflow during races), a "disabled" bit that a `free` holds like a mutex, and a 30-bit generation that changes on every pop. That generation is what lets a CAS loop detect ABA.
- **`alloc` (local, `&self`):** `fetch_sub` on the length with `Relaxed` ordering, then read the slot, or fall back to the fresh cursor. LIFO order (:645).
- **`remote_alloc`:** read the state with `Acquire`; spin while disabled (yield every 64 spins); read the slot; CAS the state to `pop(1)`; retry on failure (:683).
- **`free` (`&mut`):** pushes into the 128-entry `local_free` and flushes to the shared list only when it is full (:957). `free_many` goes straight to the shared list if the batch does not fit. As a result, **despawned indices are not reused until 128 have been freed** (or `spawn_batch` flushes, `world/spawn_batch.rs:141`).
- Dropping `Allocator` closes the shared state; `RemoteAllocator::is_closed` tells holders their ids are now garbage (:884, :1084).
- Test `allocation_order_correctness` (:1173) pins the LIFO pop order.

### 2.4 Component registry
- `ComponentId(usize)` is a dense index into `Components.components: Vec<Option<ComponentInfo>>` (`component/info.rs:180, :386`). `indices: TypeIdHashMap<ComponentId>` maps Rust types to ids. `queued: RwLock<QueuedComponents>` holds registrations made from `&World`. `ComponentIds { next: AtomicUsize }` hands out ids concurrently (`component/register.rs:18`).
- `ComponentInfo { descriptor, hooks: ComponentHooks, required_components, required_by: IndexSet }` (`component/info.rs:31`). `ComponentDescriptor { name, storage_type, is_send_and_sync, type_id: Option<TypeId>, layout: Layout, drop: Option<unsafe fn(OwningPtr)>, mutable, summary_tick, clone_behavior, relationship_accessor }` (:213). `new::<T>` asserts that summary ticks are table-only and derives `drop` from `needs_drop` (:264-286).
- `register_component::<T>` first looks up `indices`, then the queue, then allocates a fresh id. The work is split into type-erased helpers (`register_component_checked`, `register_component_unchecked`) "to cut down on monomorphized code" (`component/register.rs:163-230`).
- Registration is **lazy**. `init_state` of every `&T` query term calls `world.register_component::<T>()` (`crates/bevy_ecs/src/query/fetch.rs:1967`). Bevy ECS has no inventory step for components.
- `RequiredComponents { direct, all }` keeps the depth-first, inherited set. Each `RequiredComponentConstructor` is an `Arc<dyn Fn(&mut Table, &mut SparseSets, Tick, TableRow, Entity, MaybeLocation)>` (`component/required.rs:26, :120`). Recursion is rejected (:538).

### 2.5 Table storage
- `BlobArray { item_layout: Layout, data: NonNull<u8>, drop: Option<fn>, #[cfg(debug)] capacity }` (`storage/blob_array.rs:16`). An untyped array; `size` is always a multiple of `align`, so element *i* is at `data + i*size`.
- `ThinArrayPtr<T> { data: NonNull<T>, #[cfg(debug)] capacity }` (`storage/thin_array_ptr.rs:17`).
- `Column { data: BlobArray, added_ticks: ThinArrayPtr<UnsafeCell<Tick>>, changed_ticks: ThinArrayPtr<UnsafeCell<Tick>>, changed_by: MaybeLocation<ThinArrayPtr<..>>, summary_tick: Option<AtomicTick> }` (`storage/table/column.rs:27`). **A column stores neither length nor capacity.** Those live once in the owning `Table` or sparse set. Ticks sit in arrays parallel to the data (SoA).
- `Table { columns: ImmutableSparseSet<ComponentId, Column>, entities: Vec<Entity> }` (`storage/table/mod.rs:204`). `entities.capacity()` is the capacity of every column. `reserve` grows `entities` and then reallocates every column to match, under an `AbortOnPanic` guard (:401-487). Column order is sorted by `ComponentId` (`build` asserts this, :178).
- `Tables { tables: Vec<Table>, table_ids: HashMap<Box<[ComponentId]>, TableId> }`. Table 0 is the empty table (:609-621). `get_id_or_insert` takes a sorted id slice (:670).
- **Row removal** uses swap-remove across all columns and returns the entity that was swapped in so the caller can fix its location (:228).
- **`move_row::<DROP>`** pops the source row into a new destination row with a merge-join over the two sorted column lists. Shared columns move bytes and ticks; source-only columns are dropped (`DROP=true`) or forgotten (`DROP=false`, used by `take`); destination-only columns are left uninitialised for the caller to fill (:743-823). `Column::initialize_from_unchecked` also refreshes the destination summary tick on a `#[cold]` path (`column.rs:246-315`).

### 2.6 Sparse-set storage
- `SparseArray<I, V> { values: Vec<Option<V>> }` (`storage/sparse_set.rs:24`). `SparseSet<I, V> { dense: Vec<V>, indices: Vec<I>, sparse: SparseArray<I, NonMaxUsize> }` (:504), with immutable boxed variants. These generic sets also back table columns and archetype component lists.
- `ComponentSparseSet { dense: Column, entities: Vec<EntityIndex> (Vec<Entity> in debug), sparse: SparseArray<EntityIndex, TableRow> }` (:157). `TableRow` is `NonMaxU32`, so a sparse slot is 4 bytes. **The sparse array is sized by the highest entity index that ever held the component.**
- `insert` replaces in place when present, otherwise pushes (:212). `remove` swap-removes and patches the moved entity's sparse slot (:422). Debug builds store full `Entity` values to assert generations.
- `SparseSets { sets: SparseSet<ComponentId, ComponentSparseSet> }`. A set is created when a bundle containing the component is registered (`Storages::prepare_component`, `storage/mod.rs:55`).

### 2.7 Archetypes
- `Archetype { id, table_id, edges: Edges, entities: Vec<ArchetypeEntity>, components: ImmutableSparseSet<ComponentId, ArchetypeComponentInfo { storage_type }>, flags: ArchetypeFlags }` (`archetype.rs:388`). `ArchetypeEntity { entity, table_row }` (:326).
- **Archetype ≠ table.** An archetype is the full component set (table + sparse). A table holds only the table components. Many archetypes that differ only in sparse components share one table. Archetype rows and table rows therefore diverge, which is why `ArchetypeEntity` carries `table_row`.
- `Archetypes { archetypes: Vec<Archetype>, by_components: HashMap<{table: Box<[ComponentId]>, sparse: Box<[ComponentId]>}, ArchetypeId>, by_component: ComponentIndex }` (:763-784). `ComponentIndex = HashMap<ComponentId, HashMap<ArchetypeId, ArchetypeRecord { column: Option<usize> }>>` (:770, :787). Archetype 0 is empty (:97, :798).
- **Archetypes are never removed.** `ArchetypeGeneration` is just `archetypes.len()` (:752, :823), so `&archetypes[gen..]` yields exactly the new ones.
- `Edges { insert_bundle: SparseArray<BundleId, ArchetypeAfterBundleInsert>, remove_bundle: SparseArray<BundleId, Option<ArchetypeId>>, take_bundle: … }` (:211). `ArchetypeAfterBundleInsert { archetype_id, bundle_status: Box<[Added|Existing]>, required_components: Box<[ctor]>, inserted: Box<[ComponentId]> (added first), added_len }` (:132).
- `ArchetypeFlags` (10 bits) record whether any component has an add/insert/discard/remove/despawn hook or observer, so hook dispatch exits early (:363-384). `Archetypes::update_flags` rewrites flags when an observer is added (:959).

### 2.8 Bundles: info, insert, spawn, despawn
- `BundleInfo { id, contributed_component_ids: Box<[ComponentId]> (explicit then required), required_component_constructors }` (`bundle/info.rs:63`). `new` panics on duplicate components and appends required components depth-first, skipping any that are explicit. Explicit values always win (:87-170; test `required_components_bundle_priority`, `component/required.rs:1314`).
- `Bundles` maps `TypeId → BundleId`, `TypeId → contributed BundleId` (used by `remove_with_requires`), and dynamic `Box<[ComponentId]> → BundleId` (:395-406).
- **Archetype transition** (`bundle/insert.rs:546-670`, `insert_bundle_into_archetype`): check the edge cache. On a miss, classify each explicit component as `Existing` or `Added` and add required components only if absent. If nothing is added, cache a self-edge. Otherwise merge with the current table components and sort, `get_id_or_insert` the table, merge sparse components, `get_id_or_insert` the archetype, and cache the edge. The insert itself picks `ArchetypeMoveType::{SameArchetype, NewArchetypeSameTable, NewArchetypeNewTable}` (:94-103).
- **Insert hook and observer order** (`bundle/insert.rs:137-200, :446-528`):
  1. With `InsertMode::Replace`, for components already present: Discard observers, then `on_discard` hooks.
  2. Move the row and write the values. `Keep` leaves existing values alone.
  3. `on_add` hooks for added components, then Add observers.
  4. `on_insert` hooks and Insert observers, for all inserted components (`Replace`) or only the added ones (`Keep`).

  **Hooks run before observers on add and insert.**
- **Despawn order** (`world/entity_access/world_mut.rs:1705-1860`):
  1. Despawn observers, then `on_despawn` hooks.
  2. Discard observers, then `on_discard`.
  3. Remove observers, then `on_remove`.
  4. Write `RemovedComponents` messages, set the location to `None`, record the despawn tick.
  5. Swap-remove from the archetype and fix the swapped entity's location; remove from sparse sets; swap-remove from the table and fix the swapped entity's location.
  6. `despawn` (not `despawn_no_free`) then calls `mark_free` and frees the id.

  **On removal, observers run before hooks.**
- **Spawn:** `World::spawn` = `entity_allocator.alloc()` + `spawn_at_unchecked` (`world/mod.rs:1245-1265`). `spawn_batch` reserves capacity and pairs `alloc_many` with a cached `BundleSpawner` (`world/spawn_batch.rs:15`).
- `DynamicBundle::Effect` runs after insertion. It is how `Children::spawn(...)` / `children![]` / `related!` spawn related entities: `SpawnRelatedBundle` inserts the relationship target and then spawns the list (`spawn.rs:292-360`).
- `BundleWriter` pushes `(ComponentId, ptr)` pairs into a `Bump` scratch buffer and writes them as one dynamic bundle (`bundle/writer.rs:17-160`). Entity cloning uses it.

### 2.9 Change ticks
- `Tick(u32)`. `World.change_tick: AtomicU32` is bumped once per system run (`increment_change_tick`, `world/mod.rs:3229`). Each system keeps `last_run`; a never-run system starts at `change_tick - MAX_CHANGE_AGE`, so everything looks new on its first run (`system/function_system.rs:303`).
- `is_newer_than(last_run, this_run)`: `min(this_run - self, MAX) < min(this_run - last_run, MAX)` with wrapping subtraction (`change_detection/tick.rs:57-65`). It works across u32 wraparound because `this_run` is always the newest tick.
- `World::check_change_ticks` runs a scan at most every `CHECK_TICK_THRESHOLD` ticks. The scan clamps every tick older than `MAX_CHANGE_AGE` (in tables, sparse sets, non-sends, entity meta and schedules) and triggers the `CheckChangeTicks` event so user structures can clamp too (`world/mod.rs:3393-3420`, `change_detection/tick.rs:80-90, :173`).
- Per component instance: `added` and `changed` ticks in the column's parallel arrays. `changed_by` is a `&'static Location`, compiled in only with the `track_location` feature (`MaybeLocation` is a ZST otherwise).
- **Per-column summary tick (0.20):** `summary_tick: Option<AtomicTick>`, opt-in with `#[component(summary_tick)]`, table storage only (`component/info.rs:264-268`). It is updated on every `set_changed` / `set_added` / insert / replace / row move (`change_detection/traits.rs:447-485`, `column.rs:184-245`). `AtomicTick::set` reads before it stores to avoid an x86 cache-line cliff (`change_detection/tick.rs:123-136`). Nothing in the query engine reads it. Users read it through `ContiguousComponentTicksRef::summary_tick_is_changed()` to skip whole tables in contiguous iteration (`change_detection/params.rs:234`). `Changed<T>` still checks each row (`query/filter.rs:1129-1160`). Release note: `_release-content/release-notes/per_column_change_ticks.md`.
- `Mut<'w, T> { value: &'w mut T, ticks: ComponentTicksMut { added, changed, changed_by, last_run, this_run, summary_tick } }` (`params.rs:1018, :245`). `DerefMut` calls `set_changed`, which writes `changed = this_run` and the summary tick (`traits.rs:494-500`). Reading through `Mut` never marks. `set_if_neq` compares with `PartialEq` and marks only when the value differs (`traits.rs:221`). `ContiguousMut::deref_mut` marks **every row of the slice** (`params.rs:1270-1276`).

### 2.10 Query engine
**Trait split.** `WorldQuery` (`query/world_query.rs`) defines:
- `type Fetch<'w>`: per-iteration cursor data.
- `type State`: cached ids.
- `init_fetch`, `set_archetype`, `set_table`.
- `const IS_DENSE`.
- `update_component_access`, `init_nested_access`, `init_state`, `get_state`, `matches_component_set`, `update_archetypes`.

`QueryData` adds `IS_READ_ONLY`, `IS_ARCHETYPAL`, `type ReadOnly`, `type Item<'w, 's>`, `fetch(...) -> Option<Item>` (`None` only for non-archetypal data such as `NestedQuery`), and `iter_access` (`query/fetch.rs:324-390`). `QueryFilter` adds `IS_ARCHETYPAL` and `filter_fetch -> bool` (`query/filter.rs:84-113`). All of it is implemented for tuples 0..=15 by `all_tuples!` (`world_query.rs` end).

**Per-term fetches.**
- `&T` → `ReadFetch { components: StorageSwitch<T, Option<ThinSlicePtr<UnsafeCell<T>>>, Option<&ComponentSparseSet>> }` (`fetch.rs:1860`). `StorageSwitch` is a `union` whose arm is picked by the **compile-time constant** `T::STORAGE_TYPE`, so neither the union nor the branch costs anything at runtime (`fetch.rs:4229-4270`).
- `&mut T` → `WriteFetch`, which adds the added/changed tick slices, `Option<&AtomicTick>`, `changed_by`, `last_run` and `this_run` (:2373).
- A dense fetch indexes `slice[row]`. A sparse fetch does `sparse_set.get(entity)`, i.e. `sparse[index] → dense row`, per row.

**`QueryState<D, F>`** (`query/state.rs:79`) holds:
- `world_id`
- `archetype_generation`
- `matched_tables: FixedBitSet`
- `matched_archetypes: FixedBitSet`
- `component_access: FilteredAccess`
- `matched_storage_ids: Vec<StorageId>`, where `StorageId` is a `union { table_id, archetype_id }` (:51)
- `is_dense: bool`
- `fetch_state: D::State`
- `filter_state: F::State`

**Construction** (`state.rs:185-300`):
1. `D::init_state` / `F::init_state` register components.
2. Build `FilteredAccess`. Filter access goes into a separate temporary access set first, so filters never conflict with fetches.
3. `DefaultQueryFilters::modify_access` adds `Without<X>` for every disabling component the query does not mention (`entity_disabling.rs:226`).
4. `is_dense = D::IS_DENSE && F::IS_DENSE && default_filters.is_dense()`.
5. `init_access` panics with B0001 on conflicts inside a system (:198).

**Incremental matching** (`update_archetypes_unsafe_world_cell`, `state.rs:565-625`):
- If the query has no required components, scan `archetypes[old_generation..]`.
- Otherwise pick the required component with the **fewest archetypes** in `ComponentIndex` and scan only that list, skipping ids below the old generation.
- `new_archetype` (:646) tests `D` and `F` `matches_component_set` plus the DNF `filter_sets`, then sets bits. Dense queries push each **table** once; sparse queries push each **archetype**.
- Every `Query` system param calls `update_archetypes` before use (`query_unchecked_with_ticks`, :444).

**Iteration** (`query/iter.rs`):
- `QueryIterationCursor { is_dense, storage_id_iter, table_entities, archetype_entities, fetch, filter, current_len, current_row }` (:2988).
- `next()` (:3146): when `current_row == current_len`, advance to the next storage and call `set_table` / `set_archetype` once. Then per row: `filter_fetch`, then `fetch`.
- `fold` drives specialised loops: `fold_over_table_range` (:241), `fold_over_archetype_range` (:308, reaches rows through `ArchetypeEntity.table_row`), and `fold_over_dense_archetype_range` (:382), used when a sparse-mode archetype has the same length as its table, so rows map 1:1.

**Random access** `Query::get(e)` (`system/query.rs:1877-1920`): `entities.get_spawned(e)` → test the `matched_archetypes` bit → `init_fetch` + `set_archetype` → `filter_fetch` → `fetch`. Fetch state is rebuilt on every call.

**Access model.**
- `Access { reads, writes: InvertibleComponentIdSet, archetypal: ComponentIdSet }`. Writes imply reads (`access.rs:227`; `reads_and_writes` was renamed to `reads` in 0.20, see `_release-content/migration-guides/access_fields_rename.md`).
- `FilteredAccess { access, required, filter_sets: Vec<AccessFilters { with, without }> }` in DNF (:609).
- `is_compatible`: the plain accesses are compatible, or every filter set of one side is ruled out by every filter set of the other (`With<A>` vs `Without<A>`) (:792).
- Resource reads and writes are recorded as component access with an implicit `With<IsResource>` (:1065-1092).

**Parallel iteration** (`state.rs:1620-1720`):
- `batch_size = calc_batch_size(max storage length, threads)` with `BatchingStrategy` clamps (`par_iter.rs:134`).
- Storages at least one batch long are split into ranged tasks. Smaller storages are queued, up to 128 per task, until a batch's worth of entities has accumulated.

**Contiguous iteration (0.20).**
- Requires `is_dense` and archetypal filters. Yields per-table slices: `&[T]` for `&T`; `ContiguousMut<T>` (slice plus tick slices) for `&mut T` (`fetch.rs:2031-2066`; `state.rs:1485-1610`).
- Returns `None` when the query is not dense (`examples/ecs/contiguous_query.rs`).

### 2.11 World, cells, deferred world
- `World { id, entities, entity_allocator, components, component_ids, resource_entities, archetypes, storages, bundles, observers, removed_components, change_tick: AtomicU32, last_change_tick, last_check_tick, last_trigger_id, command_queue_start, command_queue: SyncUnsafeCell<CommandQueue> }` (`world/mod.rs:98-127`).
- `bootstrap` registers the 5 lifecycle event keys, `IsResource` and `ArchetypeCreated` at fixed ids, then `init_resource::<DefaultQueryFilters>()`. **A fresh World therefore already contains one resource entity** (:161-186).
- `EntityWorldMut { world: &mut World, entity, location: Option<EntityLocation> }` (`world_mut.rs:54`). The location becomes `None` after an in-place despawn.
- `UnsafeWorldCell { ptr: NonNull<World>, #[debug] allows_mutable_access }` (`unsafe_world_cell.rs:85`). `DeferredWorld` wraps one and forbids structural changes: hooks and observers may mutate components or queue commands, but must not move archetypes mid-operation (`deferred_world.rs:28`).
- **Resources as entities:**
  - `insert_resource` spawns (or reuses) an entity with `(R, IsResource(id_of_R))`.
  - `IsResource::on_insert` fills `ResourceEntities`. When a second entity receives the same resource, the hook removes it again and warns. `on_discard` clears the cache. `on_despawn` warns (`resource.rs:124-210`).
  - **Resource entities match unfiltered queries** (`Query<Entity>`, `EntityRef`). `World::iter_entities` documents this (`world/mod.rs:991`). Only `Disabled` is a default filter.
  - `FilteredResources*` are deprecated in favour of `Query<FilteredEntityRef, With<IsResource>>` (`_release-content/migration-guides/deprecate_filtered_resources.md`).

---

## 3. Hot paths and how Bevy makes them fast

1. **Dense iteration** (`iter.rs:241-300`): one `set_table` per table hoists every column base pointer into the fetch. The per-row work is `base + row*size` for each term. `ThinSlicePtr` drops the length, `get_unchecked` drops bounds checks, and `StorageSwitch` is resolved at compile time. Archetypal filters return a constant `true` and fold away. `fold` (not `next`) is what `for_each` and `Iterator::fold` use, so the loop has no per-row storage-switch test.
2. **Dense vs archetype mode** is decided once per `QueryState`. Sparse components or sparse default filters force archetype mode with the `table_row` indirection. Mixing in a single sparse component degrades every table component to the archetype path. Benches `iter_simple_foreach_hybrid`, `iter_frag_sparse`.
3. **Incremental query cache:** archetypes are append-only, so updating a `QueryState` costs O(new archetypes), or O(archetypes containing the rarest required component). Bench `empty_archetypes.rs`, `components/archetype_updates.rs`.
4. **Structural changes:** cached archetype edges per `BundleId` make the second insert of the same bundle into the same archetype a sparse-array lookup. Moves are a merge-join over sorted column lists with no hashing. A move that keeps the table (sparse-only change) skips the table entirely. Benches `add_remove_table`, `add_remove_sparse_set`, `add_remove_big_*`, `insert_simple(_unbatched)`, `bundles/insert_many`, `spawn_many(_zst)`.
5. **Hook and observer early-out:** `ArchetypeFlags` bits are checked before any dispatch (`archetype.rs:363`).
6. **Entity lookup:** one `Vec` index plus a generation compare. Locations are 16 bytes and 8-aligned, so they load as two words. `Entity` compares as a `u64`; `EntityHash` is a single multiply. Benches `world/world_get.rs`, `entity_hash.rs`.
7. **Allocation:** local `alloc` is a relaxed atomic decrement with no CAS. Frees are batched by 128. `alloc_many` hands out a contiguous range for `spawn_batch`. Bench `world/entity_allocator.rs`.
8. **Change detection:** the tick arrays are separate from the data, so `Changed<T>` scans only 4-byte ticks. Read-only `&T` never touches ticks. `Mut<T>` writes a tick only on `DerefMut`. Summary ticks let contiguous users skip a whole table. Benches `iter_simple_no_detection(_contiguous)`, `iter_simple_summary_tick`, `par_iter_simple_summary_tick`, `change_detection.rs`.
9. **Monomorphisation control:** registration and bundle code is written type-erased behind thin generic shims to keep compile time and binary size down (`register.rs:172, :215`).
10. **Parallel batching:** small tables are coalesced, large tables are split by range, and there are at most 128 storages per task (`query/state.rs:1646`).
11. **`AtomicTick::set`** loads before it stores, so the store is skipped when the value is unchanged (`change_detection/tick.rs:123`).

Benchmarks worth porting first (`benches/benches/bevy_ecs/`):
- `iteration/iter_simple*`: 10k entities × (Transform Mat4, Position, Rotation, Velocity), `pos += vel`, in foreach, system, sparse, wide, contiguous, summary-tick and no-detection variants.
- `iteration/iter_frag*`: 26 archetypes; tests fragmentation.
- `iteration/heavy_compute.rs`, `iteration/par_iter_simple.rs`.
- `components/add_remove_*`, `components/archetype_updates.rs`.
- `bundles/spawn_many.rs`, `world/spawn.rs`, `world/despawn.rs`, `world/world_get.rs`, `world/entity_allocator.rs`.
- `empty_archetypes.rs`, `fragmentation.rs`, `change_detection.rs`.

Stress test: `examples/stress_tests/many_components.rs` (dynamic components, many archetypes).

---

## 4. Rust-shaped mechanisms → V replacement

| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `WorldQuery`/`QueryData`/`QueryFilter` with GATs `Fetch<'w>`, `Item<'w,'s>`, `shrink`, `shrink_fetch` | Generic per-type code over a heterogeneous term list; lifetime variance must be proven by hand | Data struct `D` and filter struct `F`; `$for f in D.fields` unrolls at compile time; the term type is recovered by inference from the field value (`fn cid[T](_ &T)` called with `d.$(f.name)`). No lifetimes. | High (verified: `foo[f.typ]()` fails to compile on V 0.5.2; inference from `d.$(f.name)` works) |
| `all_tuples!` impls for 0..=15 tuples; `Or<(A,B)>`, `AnyOf<(..)>` | No variadic generics | Struct fields; `Or[T]` / `AnyOf[T]` take a nested struct whose fields are the alternatives | High |
| Filter trait impls on `With<T>`, `Changed<T>`, … | Trait dispatch | Zero-size generic marker structs with methods such as `update_access(mut acc)` and `matches(...)`. Calling the method on each field value is static duck typing; every call is monomorphised. | High (verified) |
| `ReadOnly` assoc type, `ReadOnlyQueryData`, `IterQueryData`, `SingleEntityQueryData`, `ReleaseStateQueryData` | Aliasing soundness in the type system; iterator item lifetimes | Write access = the field is in `mut:` (`f.is_mut`). V already rejects writes through an immutable `&T` field ("field `vel` … is immutable"). Drop the Iter/Release/SingleEntity traits: V iterators do not hand out items that outlive `next`. | High (verified) |
| `StorageSwitch` union + `const STORAGE_TYPE` | Zero-cost per-type branch inside one generic body | `$if` over a comptime constant from the component's attribute; two separate fetch fields | High |
| `#[derive(Component)]` + `#[component(storage, immutable, summary_tick, on_add=…)]` | Proc-macros generate the trait impl | Typed attribute schemas: `@[attribute] struct SparseSet {}` used as `@[SparseSet]`, read with `$for a in T.attributes { $if a is SparseSet {..} }`. Hooks are plain methods `on_add(..)`, detected by `$for m in T.methods` and called with `t.$method(..)`. **Schema fields cannot have defaults**, so use one marker schema per option. | High (verified) |
| `Mutability = Immutable/Mutable` sealed types | Type-level immutability | `@[Immutable]` marker; `Query` construction rejects a `mut:` field whose component is immutable with `$compile_error` | Medium (`$compile_error` in a generic branch unverified) |
| `Mut<T>` + `DerefMut` marks changed | Deref overloading | See D9 (§7.3) | — |
| `Bundle` tuples, `DynamicBundle`, `BundleFromComponents`, `MovingPtr`, `move_as_ptr!`, `deconstruct_moving_ptr!`, `Effect` | Moving values out of a tuple without copies; no placement new; `Drop` obligations | A bundle is any struct marked `@[Bundle]`; fields are components or nested `@[Bundle]` structs (embedding or named fields), flattened by comptime recursion. Values are copied into columns with `$for` + `unsafe` pointer stores. An `apply_effect` method on the struct, if present, runs after insertion. | High (verified flattening, including an embedded bundle) |
| `bevy_ptr` (`Ptr`, `PtrMut`, `OwningPtr`, `Aligned`) | Lifetimes and drop obligations on erased pointers | `voidptr` / `&u8` inside `unsafe`; optional thin wrapper types for debug assertions | High |
| `UnsafeCell<Tick>`, `SyncUnsafeCell`, `UnsafeWorldCell` | Interior mutability under `&`; split borrows | Plain pointers; the scheduler's access sets guarantee disjointness. Keep `DeferredWorld` as an **API restriction**: it has a real design reason, since hooks must not change structure during a move. | High |
| `Drop`, `needs_drop`, drop fn in `BlobArray`, `AbortOnPanic`, `ManuallyDrop`, `mem::forget` | RAII; unwinding safety | Components are value types. The column drop fn is non-nil only if `T` has a `free()` method (detected at comptime). No unwinding guards: V panics are fatal (D8). | Medium |
| `TypeId` + `TypeIdHashMap` | Runtime type identity | `typeof[T]().idx` (an int, but **not dense**, e.g. 822120648) → per-World `map[int]ComponentId`. Cache the ids in `QueryState` / `BundleInfo` so the hot path never hashes. | High (verified idx is an int) |
| `Send`/`Sync` bounds, `NonSend` | Compiler thread-safety | None; main-thread-only resources (roadmap) | High |
| `Arc<SharedAllocator>` + carefully ordered atomics | Shared ownership, memory model | A `&SharedAllocator` on the heap, never freed while the World lives (GC keeps it alive), plus `sync.stdatomic` (`store_u64`, `load_u64`, `AtomicVal[T].compare_and_swap`; there are no u32 free functions) | Medium (API names verified, semantics not tested) |
| `#[track_caller]` + `MaybeLocation` | Capture the caller location implicitly | V cannot capture the caller implicitly. Behind `-d volery_track_location`, take an explicit `loc string = @FILE_LINE` parameter in `@[params]` option structs | Low |
| `NonMaxU32` niche, `Option<Entity>` = 8 bytes | Niche optimisation | Plain `struct Entity { index u32; generation u32 }` with sentinel `index == u32_max` for "none"; avoid `?Entity` in storage. Store `~index` in `to_bits()`/compare (or compare explicitly) to keep Bevy's descending-index order | High |
| `Interner` + `Box::leak` | `'static` borrows for labels | V strings are immutable and GC-managed: `map[string]int` interning or plain strings | High |
| `RequiredComponentConstructor(Arc<dyn Fn>)` | Type-erased closures | A plain generic function instantiated per component, `fn [C] write_default(col voidptr, row int)`, stored as a fn pointer | High (unverified detail) |
| `Iterator` / `fold` / `FnMut` closures | Zero-cost iteration abstraction | `for mut m in q.iter_mut()` via a `next() ?D` method; `q.each(fn (mut m D))`; per-table slices for the hottest loops (§5) | High (verified, benchmarked) |

---

## 5. V-way optimisation opportunities

1. **GC-aware column allocation (D7).** `isreftype(T)` is false for plain-value structs and true for structs containing `string`, `[]T`, `map` or `&T` (verified).
   - At registration, allocate the column buffer of a `!isreftype` component with `malloc_noscan`. The GC does not scan it but still tracks it; `free` releases it explicitly.
   - Allocate ref-holding components in scanned memory (`vcalloc` / normal GC allocation). Never move their bytes into noscan memory.
   - Entity meta, tick arrays, sparse arrays and `EntityLocation` arrays are always noscan.
   - (`malloc_noscan`, `vcalloc_noscan` and `malloc_uncollectable` exist in `vlib/builtin/allocation.c.v`; verified present.)
2. **Comptime-dense fast path.** Bevy computes `is_dense` at runtime because default filters and dynamic queries can change it. In V, when every component in `D` and `F` has table storage (known from attributes at compile time), emit only the table loop. Fall back to an archetype-mode loop only when `DefaultQueryFilters` contains a sparse component (a runtime check once per `QueryState`).
3. **Pointer-bump cursor.** Per table, set each `&T` field of the item struct to the column base, and add 1 to each pointer per row (`c.item.$(f.name) + 1` scales by the pointee size). Mark the method `@[direct_array_access]`. Rough benchmark, 1M entities, `pos += vel` on 3×f32, `-prod`, same machine, noisy:
   - hand-written `[]` loop: 346–559 µs
   - cursor `for mut m in it`: 413–897 µs
   - `each(fn)`: 391–695 µs
   - index-multiply cursor with a `[]voidptr` base array: 579–726 µs

   The comptime encoding costs about 1.0–1.3× a hand loop; there is no structural cost.
4. **Per-table slice API** (Bevy's contiguous iteration) as the documented fast path: `for ch in q.chunks_mut() { ch.pos[i] += ch.vel[i] }`, where fields are V fixed-length views over raw pointers built inside `unsafe`. This lets the C compiler auto-vectorise under `-prod -cflags -march=native`.
5. **Change marking as bulk tick fills** (D9 option A): for dense `each`/chunk loops that run to completion, write `changed = this_run` for the whole visited range with one loop per `mut` column (a memset-like fill of u32s).
6. **Summary tick without atomics.** In single-threaded and dense-parallel execution, column writers are exclusive (the property Bevy relies on, `column.rs:500-520`). Keep a plain `u32` per column, written once per system run at the end of iteration (the max tick written), and use it **inside** `Changed[T]` filtering to skip whole tables automatically. Bevy leaves this to user code. The result is identical; only speed differs.
7. **Simpler entity allocator.** Use a `[]Entity` LIFO free stack owned by the World plus an atomic fresh cursor (`stdatomic.fetch_add_u64` on a u64 holder). `RemoteAllocator` only bumps the fresh cursor and never takes from the free list, so no lock-free stack is needed. The cost is weaker id reuse for remote allocations; uniqueness and error semantics are unchanged. Make the 128-entry delayed reuse a constant so Bevy's observable reuse order stays reproducible.
8. **Flat SoA entity table:** `generations []u32`, `locations []EntityLocation` (16 B), `spawn_ticks []u32`, all noscan.
9. **Sparse sets:** `sparse []u32` with sentinel `u32_max`, `dense []u32` (entity index), and a `Column`. Grow `sparse` lazily by entity index, as Bevy does.
10. **Archetype and table identity:** sort the component ids, hash them to a `u64` with FNV/xxhash, and use `map[u64][]ArchetypeId` with collision check. Edges: a `[]u32` per archetype indexed by `BundleId` with a sentinel (Bevy uses `SparseArray<BundleId, …>`).
11. **Row moves with `C.memcpy`**, one call per shared column, merge-joined over the sorted id lists as Bevy does.
12. **Bundle writes without erased pointers:** the comptime flattening knows each field's type, so it emits `*(&T(col_base) + row) = b.field` directly. No `OwningPtr` and no per-component function-pointer calls. Required components get one generated `write_default[C]` each.
13. **`Query.get`:** cache `init_fetch` state per `QueryState` (column lookup per archetype in a small `[]` keyed by archetype id), instead of rebuilding fetch state on each call as Bevy does.
14. **Parallel iteration:** reuse Bevy's batching rule exactly (`batching.rs`, `query/state.rs:1646`) on V threads (D12). It is policy, not a Rust mechanism.

---

## 6. Parity-critical behaviour

**Entities**
- A stale id is `Invalid` (generation mismatch); an id that is allocated but not spawned is `ValidButNotSpawned` (`entity/mod.rs:846`).
- The generation bumps on free. Generation wrap warns (:989).
- Ordering is by generation, then **descending index** (test `entity_comparison`, `entity/mod.rs:1280`). This is visible through `sort()` of entity lists, `BTreeSet<Entity>` and `QueryIter::sort::<Entity>`. Volery's `Entity` must compare `(generation, ~index)` to match. `EntityHash` also hashes the inverted bits. `PLACEHOLDER` displays as "PLACEHOLDER" (:675).
- The free list is LIFO with delayed reuse through a 128-entry local buffer. Port test `allocation_order_correctness` (`remote_allocator.rs:1173`), plus `allocator` (`entity/mod.rs:1503`), `uniqueness`, `chunk_capacity_sums` and `chunk_indexing` if the chunked buffer is kept.
- `spawn_at` an already-spawned id → `SpawnError::AlreadySpawned` (`entity/mod.rs:922`). Port `spawning_with_manual_entity_allocation` (`lib.rs:373`) and `entity_spawn_despawn_tracking` (`world/mod.rs:4702`).
- `despawn_all::<F>()` despawns in reverse iteration order and frees with `free_many` (`world/mod.rs:1712-1752`).

**Storage and archetypes**
- Swap-remove changes the row of the last entity, so iteration order after a despawn is not stable.
- Archetypes and tables are never freed.
- Exactly one empty table and one empty archetype (`only_one_empty_table`, `storage/table/mod.rs:871`).
- Port `table` (:883), `sparse_set` / `sparse_sets` (`sparse_set.rs:865, :914`), and from `lib.rs`: `despawn_table_storage` (:406), `despawn_mixed_storage` (:420), `add_remove_components` (:705), `table_add_remove_many` (:762), `sparse_set_add_remove_many` (:789), `query_get_works_across_sparse_removal` (:848), `clear_entities` (:1691).

**Bundles and insertion**
- A duplicate component in a bundle panics (`duplicate_components_panic`, `lib.rs:1461`).
- `insert` overwrites and drops the old value (`insert_overwrite_drop(_sparse)`, :1662, :1675). `InsertMode::Keep` keeps it (`insert_batch_if_new`, :1810).
- Required components: explicit values win, insertion is depth-first, and a spawn-then-insert does not overwrite (`component/required.rs:858, :1314, :1400, :1427`). Recursion errors (:1346, :1364).
- Hook and observer order as in §2.8. Hooks see `DeferredWorld`.
- Port `bundle/tests.rs`, `spawn_batch` (`lib.rs:817`), `insert_batch*` (:1758-1866), `take` (:1365), `remove` (:1327), `remove_missing` (:810).

**Change detection**
- Ticks are compared with wrapping arithmetic. A system's first run sees everything as added and changed.
- Changes older than `MAX_CHANGE_AGE` stop being detected deterministically (the clamp in `is_newer_than`).
- Port `change_expiration`, `change_tick_wraparound`, `change_tick_scan`, `set_if_neq`, `mut_new`, `map_mut` (`change_detection/mod.rs:70-300`), and from `lib.rs`: `added_tracking` (:942), `added_queries` (:992), `changed_trackers(_sparse)` (:1022, :1127), `changed_query` (:1232), `remove_tracking` (:871), plus `par_iter_mut_change_detection` (`query/mod.rs:794`).
- Summary ticks: `summary_tick_is_disabled_by_default`, `…enabled_via_an_attribute`, `…updated_when_archetypes_change(_on_remove)`, `summary_ticks_reflect_changes_to_*` (`query/mod.rs:890-1018`).
- `Changed<T>` is true on the add tick too, because insert sets `changed = added`.
- `Ref<T>` on a read-only query reports ticks without marking.

**Queries**
- Conflicting access inside one query panics: `&mut A, &A`, `EntityMut` with anything, and similar (`lib.rs:1468-1516`). `Without` makes queries disjoint (`filtered_query_access`, :1538).
- `Option<&T>` / `Has<T>` add read access but no `With` (`query/access.rs:595-606`).
- `ExactSizeIterator` only when all filters are archetypal (`exact_size_query`, `lib.rs:1448`; `test_is_archetypal_size_hints`, :1724; `query_filtered_exactsizeiterator_len`, `query/mod.rs:162`).
- `iter_many*` yields `Result<Item, QueryEntityError>` in 0.20; use `.matched()` for the old behaviour (`_release-content/migration-guides/query_many_iter_results.md`).
- `iter_combinations` order and count (`query/mod.rs:312-430`). `get_many_mut` checks duplicates (:449). `multi_storage_query` (:461), `any_query` (:483), `has_query` (:500).
- A query from world A used on world B panics (`multiple_worlds_same_query_*`, `lib.rs:1523-1567`; `right_world_get*`, `state.rs:2119-2139`).
- A new archetype that appears after `QueryState` creation is picked up (`stateful_query_handles_new_archetype`, `lib.rs:489`).
- **Known Bevy bug to reproduce or document:** a dense query transmuted to `Option<&Sparse>` / `Has<Sparse>` reports absence (`dense_query_over_option_is_buggy`, `query/state.rs:2451`). Decide explicitly whether Volery matches this.
- Sorting: `query_iter_sorts` and related tests (`query/iter.rs:3316-3637`).
- Transmute and join rules: `query/state.rs:2160-2558`.

**Disabling and resources**
- Default filters apply only to queries built after registration. A query that mentions the disabling component (`With`, `Has`, `Allow`) sees disabled entities. An entity with two disabling components appears only in queries that mention both (`entity_disabling.rs:1-60`).
- Port `filters_modify_access` (`entity_disabling.rs:209`), `query_respects_default_filters` and `query_default_filters_updates_is_dense` (`query/state.rs:2558, :2598`), and `new_world_has_disabling` (`world/mod.rs:4747`).
- Resources: inserting the same resource on a second entity is rejected with a warning. Resource entities appear in unfiltered queries. Port `resource` (`lib.rs:1250`), `resource_scope*` (:1576-1608), `world_resource_entity` (`world/mod.rs:4836`), `iter_resources(_mut)` (:4284, :4317).

---

## 7. Input for decisions

### 7.1 D1: query encoding (evidence, all verified on V 0.5.2)
- **Data struct:**
  - `&T` fields, with write access from the `mut:` section (`f.is_mut`); the compiler enforces read-only fields.
  - `?&T` for `Option` (`f.is_option` is reported).
  - `Entity` field for the id; `Has[T]` for a bool; `Ref[T]` / `Mut[T]` for tick-aware access (D9).
- **Filter struct:** named fields of zero-size generic markers (`with_player ecs.With[Player]`).
  - The spec's repeated `_` fields do not compile ("field name `_` duplicate").
  - `$if f.typ is With` does not match a generic base type. Classify fields by calling a method on the field value instead.
- **Getting the component type from a field:** `foo[f.typ]()` produces a C compile error in 0.5.2. Infer from the value instead: `x := d.$(f.name); cid := world.component_id(x)` where `fn component_id[T](_ &T)`.
- **Per-query cached state (mirrors `QueryState`):**
  - `[N]ComponentId` per field, in field order.
  - `matched_tables` / `matched_archetypes` bitsets.
  - `matched_storage_ids []u32`.
  - `archetype_generation`.
  - `is_dense`: comptime value AND the runtime default-filter check.
  - `FilteredAccess`: reads/writes/required bitsets plus DNF `[]AccessFilters`.
- **Iteration tiers:**
  - `iter`/`iter_mut` through a `next() ?D` cursor.
  - `each(fn)`.
  - `chunks(_mut)`, the contiguous per-table slices.
- **`Option` handling:** resolve `?&T` per archetype, not per row; nil when the column is absent. Bevy does the same in `set_archetype`.
- **What to drop:** the Iter/ReadOnly/ReleaseState/SingleEntity trait taxonomy. **Keep:** `IS_ARCHETYPAL` (for exact sizes), `IS_DENSE`, and DNF access filters (needed for B0001 and executor parallelism).

### 7.2 D7: memory
- No GC pointers in noscan memory, ever. The column class is chosen per component by `isreftype(T)` (verified) at registration.
- Bevy's own components contradict "component storage free of GC-scanned pointers": `Name` holds a `Cow<str>` (`name.rs:50`), and many components hold `Vec`/`String`/`Handle`. **Two column classes are mandatory.**
- Keep `Column` without length or capacity; `Table.entities` drives capacity (`table/mod.rs:401`). Element stride = `sizeof(T)`. V has no `alignof`; `sizeof` is a multiple of the alignment in C, and `malloc` is 16-aligned.
- Free buffers explicitly on table or sparse-set clear, because archetypes and tables never die. A GC-on world leaks nothing as long as columns are reachable from `World`.

### 7.3 D9: change detection without `DerefMut`
**What Bevy does.**
- `&mut T` yields `Mut<T>`; only `DerefMut` / `set_*` mark the row.
- Reads through `Mut` do not mark.
- `set_if_neq` marks only if the value differs.
- `ContiguousMut` deref marks the whole slice.

**Why coarse marking fails parity.** The canonical example `ecs/change_detection` iterates `Query<(Entity, &mut MyComponent)>` every frame and changes about 10% of rows with `set_if_neq`, then prints `Changed<MyComponent>` hits. Coarse "mark every visited row" would report 100% of rows every frame and break the example. Value-compare snapshots cost a copy and a compare per row and need `==` on every component type.

**Recommendation: hybrid.**
1. A plain `mut: pos &Pos` field marks each row as it is yielded (one u32 store per mut field per row; a bulk fill for completed `each`/chunk loops). This matches Bevy for the dominant unconditional-write systems such as transform and physics updates.
2. A `mut: c ecs.Mut[MyComponent]` field gives explicit control: `c.get()` reads, `c.get_mut()` returns `&T` and marks, `c.set_if_neq(v)`, `c.set_changed()`, `c.bypass()`. Conditional writers port to this form (as `ecs/change_detection` does).
3. Read-only `Ref[T]` exposes `is_added`, `is_changed` and `last_changed`.

The same split applies to `ResMut[T]`: `get_mut()` marks; a `bypass()` accessor does not.

### 7.4 D10: bundles and spawn
- A bundle in Bevy is only an **ordered component-id list** (explicit components, then required), cached per type as a `BundleId`, plus an optional post-insert `Effect`. Archetype edges are keyed by `BundleId`. Nothing in that model needs tuples.
- **V design** (verified pieces):
  - `@[Bundle] struct Player { Mover; hp Hp }` with an embedded bundle, flattened recursively at comptime. A non-`@[Bundle]` struct passed to `spawn` is a single component.
  - Field defaults replace `..default()`.
  - Ad-hoc multi-component spawns use a named bundle struct, or a builder: `world.spawn(A{}).insert(B{})`, which costs an extra archetype move. Recommend generated `spawn2[A, B]` … `spawnN` helpers only if benchmarks show the builder chain hurts.
- `spawn` is a **V keyword**: a free function `spawn(...)` fails to parse ("expression in `spawn` must be a function call"). Methods `world.spawn(..)` / `commands.spawn(..)` are fine (verified).
- **Children and related entities:** an `apply_effect(mut e EntityWorldMut)` method on a bundle struct, or a `children: ecs.SpawnWith(fn (mut s RelatedSpawner) { s.spawn(A{}) })` closure field, mirrors `SpawnWith` (`spawn.rs:155`). Arrays of heterogeneous children are not possible without sum types; closures cover `children![]`.
- **Keep:** `InsertMode::{Replace, Keep}`, duplicate detection (comptime is possible: two fields of the same component type → `$compile_error`), the required-components rules, and the hook order in §2.8.
- **Dynamic bundles:** a `BundleWriter`-like `[](ComponentId, voidptr)` scratch buffer for reflection, scenes and BRP.

### 7.5 D13: registration
- **Bevy ECS already registers on first use.** `QueryData::init_state` → `world.register_component::<T>()`. Bundles register their components when first spawned. `ComponentIds` is atomic, so registration can be queued from `&World` (`register.rs:18, :508`). Only `bevy_reflect` relies on inventory-style auto-registration. The ECS half of D13 is therefore settled by parity: register on first use, keyed by `typeof[T]().idx` in a per-World map.
- **Descriptor from comptime:**
  - name `T.name`
  - size `sizeof(T)`
  - storage, immutability and summary-tick flags from attribute schemas
  - hooks from `T.methods`
  - required components from a `require(mut r RequiredComponents)` method (unverified)
  - `isreftype(T)` for the D7 column class
- **Keep** the reserved ids 0–6 and the bootstrap order (`world/mod.rs:161`). Observers and resources depend on them.

---

## 8. Spec/roadmap divergences

1. **Hook names.** The spec lists `on_replace`; 0.20 calls it `on_discard` with `DiscardEvent` and id `DISCARD = 2` (`component/mod.rs:553`, `component/constants.rs`, `_release-content/migration-guides/component_ids.md`).
2. **Spec query example is not valid V 0.5.2.** Duplicate `_` fields are rejected. `@[mut]` and any unknown attribute now warn "Unvalidated attributes are deprecated; declare a schema with `@[attribute]`" (verified; `~/v/doc/custom_attributes.md`). The same applies to the spec's `@[uniform: 0]`, `@[reflect]` and similar: each needs an `@[attribute]` schema, and schema fields cannot have defaults. Use the roadmap's `mut:` form.
3. **Query coverage.** The spec omits `AnyOf`, `Mut`, `Spawned`/`SpawnDetails`, `Allow`, `EntityRef`/`EntityMut`/`Filtered*`/`*Except`, `EntityLocation`, `&Archetype`, `NestedQuery`, contiguous iteration, `iter_combinations`, `sort*`, `transmute_lens`/`join`, `get_many*`. `iter_many` changed to yield `Result` in 0.20.
4. **"Opt-in per-column change ticks (0.20)"** is one summary tick per column, opt-in through `#[component(summary_tick)]`, table storage only. It is consumed only by user code in contiguous iteration (`summary_tick_is_changed`); `Changed<T>` does not use it. Per-row ticks are always on.
5. **"Remote reservation."** The 0.20 vocabulary is allocate → spawn: `EntityAllocator::alloc/alloc_many`, `build_remote_allocator`, `World::spawn_at/spawn_empty_at/despawn_no_free`. Freed indices are reused only after a 128-entry batch flush (LIFO). Commands build on this split, which matters to part B.
6. **Resources as entities.** The spec misses the `IsResource` marker, the `ResourceEntities` cache, the fact that resource entities show up in unfiltered queries (`Query<Entity>`, `EntityRef`, `iter_entities`), the one resource entity in every fresh World (`DefaultQueryFilters`), and the deprecation of `FilteredResources` in favour of queries.
7. **D7 wording** ("component storage free of GC-scanned pointers") cannot hold for Bevy's own components (`Name`, anything with `Vec`/`String`). It needs two column classes (§7.2).
8. **D9 option "mark every entity a write query visits"** breaks the `ecs/change_detection` acceptance example (§7.3).
9. **D13 framing.** Bevy ECS does not use `inventory` for components; it registers lazily. Only reflection auto-registration is Rust-shaped.
10. **Phase 2 vs Phase 3.** Default query filters affect `QueryState` construction (`is_dense`, access) and `World::bootstrap` from day one. The plumbing (`DefaultQueryFilters` with only `Disabled`) belongs in Phase 2 even if `Allow` and custom disabling components land in Phase 3.
11. **`despawn_all` (0.20)** is filter-generic: `despawn_all::<F>()` and `despawn_all_where::<D, F>(cond)` (`world/mod.rs:1691, :1698`).
12. **`spawn` is a V keyword.** Only method forms are possible, which is fine for `world.spawn` / `commands.spawn`. Avoid it as a free-function or module-level name.
13. **Spec gap register "typed queries rely on traits".** Confirmed solvable on V 0.5.2 (D1 evidence), with the `foo[f.typ]()` limitation and its value-inference workaround.
14. **0.20 `ComponentInfo` no longer stores its id.** Iterators return `(ComponentId, &ComponentInfo)` (`_release-content/migration-guides/component_info_id.md`). Mirror this in the API shape.

---

## 9. Examples

From `Cargo.toml` `[[example]]` entries (`path = "examples/ecs/<name>.rs"`), relevant to the data model:

| Example | Covers | Needs rendering |
|---|---|---|
| `ecs_guide` | Entities, components, resources, queries, change detection overview | No |
| `change_detection` | `Mut`, `set_if_neq`, `Changed`, `Ref`, `changed_by` (**D9 acceptance**) | DefaultPlugins (log only) |
| `component_hooks` | `on_add`/`on_insert`/`on_discard`/`on_remove` order | DefaultPlugins (log only) |
| `immutable_components` | `#[component(immutable)]`, hook-observed mutation | No |
| `custom_query_param` | `#[derive(QueryData/QueryFilter)]` structs (**D1 acceptance**) | No |
| `dynamic` | `ComponentDescriptor`, dynamic components and queries (`QueryBuilder`, `FilteredEntityMut`) | No (`World::new()`) |
| `entity_disabling` | `Disabled`, `DefaultQueryFilters`, `Allow` | Camera2d |
| `removal_detection` | `RemovedComponents` after despawn and remove | Sprite |
| `iter_combinations` | `iter_combinations_mut` | 3D |
| `parallel_query` | `par_iter_mut`, `BatchingStrategy` | Sprite |
| `contiguous_query` | `contiguous_iter_mut`, `ContiguousMut` | DefaultPlugins (no visuals) |
| `relationships`, `hierarchy` | `SpawnRelated`, `children!` effects (shared with part B) | `hierarchy`: 2D |

Stress test: `many_components` (`examples/stress_tests/many_components.rs`), with dynamic component counts and archetype explosion; a headless variant is a good Phase 2 benchmark.

Suggested Phase 2 order: `ecs_guide` → `custom_query_param` → `dynamic` (headless) → `change_detection` → `immutable_components` → `component_hooks`. The rendering-dependent ones follow in Phases 5–6.
