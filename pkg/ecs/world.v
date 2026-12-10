module ecs

import volery.pkg.reflect
import sync

// World holds every entity, component and resource (Bevy's world/mod.rs).
// Phase 2 has one thread, so the world is used through `mut` references.
// Generic methods are thin shims that resolve component ids and bundle
// infos, then call the non-generic methods below them.
@[heap]
pub struct World {
mut:
	id          WorldId
	entities    Entities
	allocator   EntityAllocator
	components  Components
	tables      Tables
	sparse_sets SparseSets
	archetypes  Archetypes
	bundles     Bundles
	warned      map[int]bool
	// resource_entities maps a resource's component id to its entity.
	resource_entities map[ComponentId]Entity
	is_resource       ComponentId
	// commands_mu serializes what `Commands` does to the world from
	// parallel systems: reserving entities and registering bundles (Bevy
	// reserves with atomics and registers at apply time). Exclusive world
	// access does not take it.
	commands_mu &sync.Mutex = sync.new_mutex()
	// command_queue is the world's own queue (`commands()`).
	command_queue &CommandQueue = &CommandQueue{}
	// hook_queue holds commands from hooks and observers, applied when the
	// world operation that ran them ends.
	hook_queue       &CommandQueue = &CommandQueue{}
	flushing         bool
	removed          RemovedTracker
	observers        Observers
	reference_writes &ReferenceWrites = &ReferenceWrites{}
	// type_registry_ptr is the world's reflection registry
	// (reflect_bridge.v).
	type_registry_ptr &reflect.TypeRegistry = unsafe { nil }
	// stepping_state is the world's stepping (stepping.v).
	stepping_state &Stepping = unsafe { nil }
	// parent_fn returns an entity's `ChildOf` parent, for propagating
	// events (set by the relationship code).
	parent_fn ?fn (w &World, e Entity) ?Entity
	// change_tick is the world's clock for change detection (D9). It starts
	// at 1, as Bevy's does; `last_change_tick` at 0.
	change_tick      u32 = 1
	last_change_tick u32
	last_check_tick  u32
pub mut:
	// warnings collects warnings raised by the world (e.g. a struct that
	// looks like a forgotten bundle), for tests.
	warnings []string
}

// World.new creates a world. Like Bevy's, it starts with `IsResource`
// registered and one entity: the `DefaultQueryFilters` resource, which
// registers `Disabled`.
pub fn World.new() &World {
	mut w := &World{
		id:         WorldId.new()
		allocator:  EntityAllocator.new()
		tables:     Tables.new()
		archetypes: Archetypes.new()
	}
	w.is_resource = w.components.register_component[IsResource]()
	w.init_resource[DefaultQueryFilters]()
	w.parent_fn = hierarchy_parent
	return w
}

// entities returns the entity meta records.
pub fn (w &World) entities() &Entities {
	return &w.entities
}

// entity_allocator returns the allocator, for spawning at chosen ids.
pub fn (mut w World) entity_allocator() &EntityAllocator {
	return &w.allocator
}

// components returns the component registry.
pub fn (w &World) components() &Components {
	return &w.components
}

// archetypes returns every archetype.
pub fn (w &World) archetypes() &Archetypes {
	return &w.archetypes
}

// tables returns every table.
pub fn (w &World) tables() &Tables {
	return &w.tables
}

// bundles returns the cached bundle infos.
pub fn (w &World) bundles() &Bundles {
	return &w.bundles
}

// change_tick returns the world's current change tick.
pub fn (w &World) change_tick() u32 {
	return w.change_tick
}

// register_component returns the id of `T`, registering it on first use.
// Generic code in this module calls `register_with` itself, as this
// function does, so that it is specialised only for the types that code
// outside names.
pub fn (mut w World) register_component[K]() ComponentId {
	return w.components.register_with(typeof[K]().idx, component_descriptor[K])
}

// component_id returns the id of `T` if it is registered.
pub fn (w &World) component_id[K]() ?ComponentId {
	return w.components.component_id[K]()
}

// contains reports whether `e` is spawned.
pub fn (w &World) contains(e Entity) bool {
	return w.entities.contains_spawned(e)
}

// location returns where spawned `e` lives.
pub fn (w &World) location(e Entity) !EntityLocation {
	return w.entities.get_spawned(e)
}

// spawn creates an entity from one component or an `@[volery.ecs.Bundle]` struct,
// with one archetype move. A bundle with a duplicate component panics at
// its first use, as Bevy panics at bundle registration.
pub fn (mut w World) spawn[K](b K) Entity {
	info := w.bundle_info(&b) or { panic(err) }
	e := w.allocator.alloc()
	w.spawn_at_parts(e, info, &b)
	return e
}

// spawn_empty creates an entity with no components.
pub fn (mut w World) spawn_empty() Entity {
	e := w.allocator.alloc()
	w.place(e, archetype_id_empty)
	return e
}

// spawn_batch spawns one entity per value and returns them in order.
pub fn (mut w World) spawn_batch[K](items []K) []Entity {
	mut out := []Entity{cap: items.len}
	if items.len == 0 {
		return out
	}
	info := w.bundle_info(&items[0]) or { panic(err) }
	for i in 0 .. items.len {
		e := w.allocator.alloc()
		w.spawn_at_parts(e, info, &items[i])
		out << e
	}
	return out
}

// spawn_at_parts places allocated entity `e` in the archetype of `info` and
// writes the bundle's values from `src`.
fn (mut w World) spawn_at_parts(e Entity, info &BundleInfo, src voidptr) {
	to := w.insert_target(archetype_id_empty, info)
	w.place(e, to)
	fresh := []bool{len: info.parts.len, init: true}
	w.write_parts(e, info.parts, src, fresh)
	w.after_insert(e, info)
	w.on_inserted(e, info.parts, fresh)
}

// after_insert applies the `IsResource` rules when a bundle carried it.
fn (mut w World) after_insert(e Entity, info &BundleInfo) {
	if sorted_contains(info.sorted, w.is_resource) {
		if p := w.get_by_id(e, w.is_resource) {
			marker := unsafe { *&IsResource(p) }
			w.apply_is_resource_rules(e, true, marker)
		}
	}
}

// place puts allocated, unspawned entity `e` into archetype `arch_id` with
// uninitialised component values.
fn (mut w World) place(e Entity, arch_id ArchetypeId) {
	mut arch := w.archetypes.get_mut(arch_id)
	mut table := w.tables.get_mut(arch.table_id)
	table_row := table.allocate(e)
	arch_row := arch.allocate(e, table_row)
	w.entities.set_location(e.index(), EntityLocation{
		archetype_id:  arch_id
		archetype_row: arch_row
		table_id:      arch.table_id
		table_row:     table_row
	})
}

// insert_target returns the archetype `from` moves to when the components
// of `info` are added, cached as an edge.
fn (mut w World) insert_target(from ArchetypeId, info &BundleInfo) ArchetypeId {
	arch := w.archetypes.get(from)
	if info.id >= 0 {
		if to := arch.insert_edge(info.id) {
			return to
		}
	}
	ids := sorted_union(arch.components, info.sorted)
	to := if ids.len == arch.components.len {
		from
	} else {
		w.archetypes.get_id_or_insert(ids, &w.components, mut w.tables)
	}
	if info.id >= 0 {
		w.archetypes.get_mut(from).set_insert_edge(info.id, to)
	}
	return to
}

// remove_target returns the archetype `from` moves to when the components
// of `info` are removed, cached as an edge.
fn (mut w World) remove_target(from ArchetypeId, info &BundleInfo) ArchetypeId {
	arch := w.archetypes.get(from)
	if to := arch.remove_edge(info.id) {
		return to
	}
	mut ids := arch.components.clone()
	sorted_remove(mut ids, info.sorted)
	to := if ids.len == arch.components.len {
		from
	} else {
		w.archetypes.get_id_or_insert(ids, &w.components, mut w.tables)
	}
	w.archetypes.get_mut(from).set_remove_edge(info.id, to)
	return to
}

// write_parts copies each part from `src` into `e`'s storage. A part marked
// fresh is initialised (added and changed at the current tick); the others
// replace an existing value and are marked changed.
fn (mut w World) write_parts(e Entity, parts []BundlePart, src voidptr, fresh []bool) {
	loc := w.entities.get_spawned(e) or { panic(err) }
	mut table := w.tables.get_mut(loc.table_id)
	for i, p in parts {
		value := unsafe { &u8(src) + p.offset }
		col := table.column_index(p.id)
		if col >= 0 {
			if fresh[i] {
				table.columns[col].initialize(loc.table_row, value, w.change_tick)
			} else {
				table.columns[col].replace(loc.table_row, value, w.change_tick)
			}
		} else {
			mut set := w.sparse_sets.get_or_insert(w.components.info(p.id))
			set.insert(e, value, w.change_tick)
		}
	}
}

// move_entity moves spawned `e` from its archetype to `to`. Table columns
// both tables share move with their ticks; table columns `to` lacks are
// dropped; sparse components `to` lacks are removed from their sets. It
// returns the new location.
fn (mut w World) move_entity(e Entity, to ArchetypeId) EntityLocation {
	old := w.entities.get_spawned(e) or { panic(err) }
	if old.archetype_id == to {
		return old
	}
	mut from_arch := w.archetypes.get_mut(old.archetype_id)
	mut to_arch := w.archetypes.get_mut(to)
	for id in from_arch.sparse_components {
		if !sorted_contains(to_arch.sparse_components, id) {
			if mut set := w.sparse_sets.get(id) {
				set.remove(e)
			}
		}
	}
	res := from_arch.swap_remove(old.archetype_row)
	if swapped := res.swapped_entity {
		w.set_archetype_row(swapped, old.archetype_row)
	}
	mut new_table_row := old.table_row
	if from_arch.table_id != to_arch.table_id {
		mut from_table, mut to_table := w.tables.two_mut(from_arch.table_id, to_arch.table_id)
		mv := from_table.move_to(old.table_row, mut to_table)
		if mv.has_swapped {
			w.set_table_row(mv.swapped_in, old.table_row)
		}
		new_table_row = mv.new_row
	}
	new_arch_row := to_arch.allocate(e, new_table_row)
	loc := EntityLocation{
		archetype_id:  to
		archetype_row: new_arch_row
		table_id:      to_arch.table_id
		table_row:     new_table_row
	}
	w.entities.update_existing_location(e.index(), loc)
	return loc
}

// set_archetype_row records that `e` now sits at archetype row `row`.
fn (mut w World) set_archetype_row(e Entity, row u32) {
	loc := w.entities.get_spawned(e) or { panic(err) }
	w.entities.update_existing_location(e.index(), EntityLocation{
		...loc
		archetype_row: row
	})
}

// set_table_row records that `e` now sits at table row `row`, in its meta
// record and in its archetype's entity list.
fn (mut w World) set_table_row(e Entity, row u32) {
	loc := w.entities.get_spawned(e) or { panic(err) }
	w.entities.update_existing_location(e.index(), EntityLocation{
		...loc
		table_row: row
	})
	mut arch := w.archetypes.get_mut(loc.archetype_id)
	arch.set_entity_table_row(loc.archetype_row, row)
}

// insert adds or replaces one component or a bundle on `e`: at most one
// archetype move, and an in-place write for components `e` already has
// (marked changed, not added). It fails when `e` is not spawned or the
// bundle has a duplicate component.
pub fn (mut w World) insert[K](e Entity, b K) ! {
	info := w.bundle_info(&b)!
	w.insert_parts(e, info, &b)!
}

// insert_by_id adds or replaces exactly one already registered component.
// The non-null value must point to a live value of that component's type,
// outside ECS storage, for the duration of this call. Bundle-marked component
// types are not flattened. Requirements, hooks, claims and ticks follow insert.
// Invalid ids, null values and entities that are not spawned return errors.
pub fn (mut w World) insert_by_id(e Entity, id ComponentId, value voidptr) ! {
	if u64(id) >= u64(w.components.infos.len) {
		return EcsError{ message: 'insert_by_id requires a registered component id' }
	}
	if isnil(value) {
		return EcsError{ message: 'insert_by_id requires a non-null component value' }
	}
	w.entities.get_spawned(e)!
	info := w.component_bundle_info(id)
	w.insert_parts(e, info, value)!
}

// insert_parts is the non-generic body of `insert`.
fn (mut w World) insert_parts(e Entity, info &BundleInfo, src voidptr) ! {
	w.insert_parts_mode(e, info, src, .replace)!
}

// insert_parts_mode inserts a bundle; with `.keep`, components `e` already
// has are left untouched (Bevy's `InsertMode::Keep`).
fn (mut w World) insert_parts_mode(e Entity, info &BundleInfo, src voidptr, mode InsertMode) ! {
	w.entities.get_spawned(e)!
	if mode != .keep {
		mut discarded := []ComponentId{}
		for {
			loc := w.entities.get_spawned(e)!
			from := w.archetypes.get(loc.archetype_id)
			mut replaced := []ComponentId{}
			for p in info.parts {
				if from.contains(p.id) && !discarded.contains(p.id) {
					replaced << p.id
				}
			}
			if replaced.len == 0 {
				break
			}
			discarded << replaced
			w.lifecycle(.discard, e, replaced)
		}
		// A callback may have reinserted an already discarded component.
		w.release_component_claims(e, info.sorted)
	}
	current := w.entities.get_spawned(e)!
	from := w.archetypes.get(current.archetype_id)
	fresh := info.parts.map(!from.contains(it.id))
	to := w.insert_target(current.archetype_id, info)
	w.move_entity(e, to)
	if mode == .keep {
		mut parts := []BundlePart{}
		for i, p in info.parts {
			if fresh[i] {
				parts << p
			}
		}
		all_fresh := []bool{len: parts.len, init: true}
		w.write_parts(e, parts, src, all_fresh)
		w.after_insert(e, info)
		w.on_inserted(e, parts, all_fresh)
	} else {
		w.write_parts(e, info.parts, src, fresh)
		w.after_insert(e, info)
		w.on_inserted(e, info.parts, fresh)
	}
}

// remove removes the components of `T` (one component or a bundle) that
// `e` has, ignoring the others, with one archetype move. It fails when `e`
// is not spawned.
pub fn (mut w World) remove[K](e Entity) ! {
	b := K{}
	info := w.bundle_info(&b)!
	w.remove_parts(e, info)!
}

fn (mut w World) remove_parts(e Entity, info &BundleInfo) ! {
	loc := w.entities.get_spawned(e)!
	present := info.sorted.filter(w.archetypes.get(loc.archetype_id).contains(it))
	if present.len > 0 {
		w.on_removing(e, present, false)
	}
	w.reconcile_removing(e, present, info.sorted, false)!
	current := w.entities.get_spawned(e)!
	w.release_component_claims(e, info.sorted)
	marker := w.resource_marker(e, info.sorted)
	to := w.remove_target(current.archetype_id, info)
	w.move_entity(e, to)
	if m := marker {
		w.apply_is_resource_rules(e, false, m)
	}
	w.flush_hook_commands()
}

// remove_ids removes components `ids` from `e` (any order), without an
// edge cache.
fn (mut w World) remove_ids(e Entity, ids []ComponentId) ! {
	loc := w.entities.get_spawned(e)!
	mut sorted := ids.clone()
	sorted.sort()
	present := sorted.filter(w.archetypes.get(loc.archetype_id).contains(it))
	if present.len > 0 {
		w.on_removing(e, present, false)
	}
	w.reconcile_removing(e, present, sorted, false)!
	current := w.entities.get_spawned(e)!
	w.release_component_claims(e, sorted)
	marker := w.resource_marker(e, sorted)
	mut keep := w.archetypes.get(current.archetype_id).components.clone()
	sorted_remove(mut keep, sorted)
	to := w.archetypes.get_id_or_insert(keep, &w.components, mut w.tables)
	w.move_entity(e, to)
	if m := marker {
		w.apply_is_resource_rules(e, false, m)
	}
	w.flush_hook_commands()
}

// resource_marker returns `e`'s `IsResource` when `ids` would remove it.
fn (w &World) resource_marker(e Entity, ids []ComponentId) ?IsResource {
	if !sorted_contains(ids, w.is_resource) {
		return none
	}
	p := w.get_by_id(e, w.is_resource)?
	return unsafe { *&IsResource(p) }
}

// take removes every component of `T` from `e` and returns them as a `T`;
// if `e` lacks any of them, it removes nothing and returns none. Fields
// marked `@[volery.ecs.Ignore]` keep their defaults.
pub fn (mut w World) take[K](e Entity) ?K {
	mut out := K{}
	info := w.bundle_info(&out) or { return none }
	loc := w.entities.get_spawned(e) or { return none }
	arch := w.archetypes.get(loc.archetype_id)
	for p in info.parts {
		if !arch.contains(p.id) {
			return none
		}
	}
	for p in info.parts {
		src := w.get_by_id(e, p.id) or { return none }
		unsafe { vmemcpy(&u8(&out) + p.offset, src, p.size) }
	}
	w.remove_parts(e, info) or { return none }
	return out
}

// get returns a pointer to `e`'s `T`, or none when `e` is not spawned or
// lacks `T`. The pointer is valid until the next structural change.
pub fn (w &World) get[K](e Entity) ?&K {
	id := w.components.component_id[K]()?
	p := w.get_by_id(e, id)?
	return unsafe { &K(p) }
}

// get_mut returns `e`'s `K` as a `Mut`, which marks it changed only when
// written through (`get_mut`, `set_changed`, `set_if_neq`), as Bevy's
// `Mut` marks on `DerefMut`. Changes count from the world's last change
// tick.
pub fn (mut w World) get_mut[K](e Entity) ?Mut[K] {
	id := w.components.component_id[K]()?
	m := w.mut_parts(e, id)?
	return Mut[K]{
		value:           unsafe { &K(m.value) }
		added:           m.added
		changed:         m.changed
		last_run:        w.last_change_tick
		this_run:        w.change_tick
		reference_write: m.reference_write
	}
}

// MutParts is what a `Mut` of `e`'s component `id` is built from, before
// its type is known, so the lookup is one function for every type.
struct MutParts {
	value           voidptr
	added           &u32 = unsafe { nil }
	changed         &u32 = unsafe { nil }
	reference_write ReferenceWriteAccess
}

// mut_parts finds `e`'s component `id` for a `Mut`; immutable components
// return none.
fn (mut w World) mut_parts(e Entity, id ComponentId) ?MutParts {
	if w.components.infos[id].immutable {
		return none
	}
	p := w.get_by_id(e, id)?
	added, changed := w.tick_ptrs(e, id)?
	if w.components.infos[id].references != none {
		return MutParts{
			value:           p
			added:           added
			changed:         changed
			reference_write: ReferenceWriteAccess{
				writes: w.reference_writes
				entity: e
				id:     id
			}
		}
	}
	return MutParts{
		value:   p
		added:   added
		changed: changed
	}
}

// tick_ptrs returns pointers to `e`'s ticks for component `id`.
fn (w &World) tick_ptrs(e Entity, id ComponentId) ?(&u32, &u32) {
	loc := w.entities.get_spawned(e) or { return none }
	if col := w.tables.get(loc.table_id).get_column(id) {
		return unsafe { &col.added[loc.table_row] }, unsafe { &col.changed[loc.table_row] }
	}
	set := w.sparse_sets.get(id)?
	row := set.dense_row(e)?
	return unsafe { &set.dense.added[row] }, unsafe { &set.dense.changed[row] }
}

// get_by_id returns a pointer to `e`'s component `id`.
pub fn (w &World) get_by_id(e Entity, id ComponentId) ?voidptr {
	loc := w.entities.get_spawned(e) or { return none }
	if !w.archetypes.get(loc.archetype_id).contains(id) {
		return none
	}
	if col := w.tables.get(loc.table_id).get_column(id) {
		return col.ptr(loc.table_row)
	}
	set := w.sparse_sets.get(id)?
	return set.get(e)
}

// get_mut_by_id is `get_by_id` for writing; immutable components return none.
// Accepted writes mark the component changed, as the typed mutable accessor does.
pub fn (mut w World) get_mut_by_id(e Entity, id ComponentId) ?voidptr {
	loc := w.entities.get_spawned(e) or { return none }
	if !w.archetypes.get(loc.archetype_id).contains(id) {
		return none
	}
	if w.components.infos[id].immutable {
		return none
	}
	w.mark_reference_write(e, id)
	mut table := w.tables.get_mut(loc.table_id)
	col := table.column_index(id)
	if col >= 0 {
		unsafe {
			table.columns[col].changed[loc.table_row] = w.change_tick
		}
		return table.columns[col].ptr(loc.table_row)
	}
	mut set := w.sparse_sets.get(id)?
	row := set.dense_row(e)?
	unsafe {
		set.dense.changed[row] = w.change_tick
	}
	return set.dense.ptr(row)
}

// despawn removes `e` and all its components, returning false (with a
// warning, as Bevy) when `e` is not spawned.
pub fn (mut w World) despawn(e Entity) bool {
	w.try_despawn(e) or {
		logger.warn(err.msg())
		return false
	}
	return true
}

// try_despawn removes `e` and all its components, or returns
// `EntityDespawnError` when `e` is not spawned.
pub fn (mut w World) try_despawn(e Entity) ! {
	w.try_despawn_no_free(e)!
	next := w.entities.mark_free(e.index(), 1)
	w.allocator.free_entity(next)
	w.flush_hook_commands()
}

// try_despawn_no_free removes `e`'s components and location without freeing
// its id, so it can be spawned again with `spawn_at`.
pub fn (mut w World) try_despawn_no_free(e Entity) ! {
	w.entities.get_spawned(e) or {
		return EntityDespawnError{
			cause: err
		}
	}
	ids := w.archetypes.get(w.entities.get_spawned(e)!.archetype_id).components.clone()
	if ids.len > 0 {
		w.on_removing(e, ids, true)
	}
	w.reconcile_removing(e, ids, [], true)!
	// Hooks and observers may have changed `e`'s location (inserts through
	// the world); read it again.
	loc := w.entities.get_spawned(e)!
	w.release_component_claims(e, w.archetypes.get(loc.archetype_id).components.clone())
	if marker := w.resource_marker(e, [w.is_resource]) {
		logger.warn('Resource entities are not supposed to be despawned.')
		if w.resource_entities[marker.component_id] or { entity_placeholder } == e {
			w.resource_entities.delete(marker.component_id)
		}
	}
	mut arch := w.archetypes.get_mut(loc.archetype_id)
	for id in arch.sparse_components {
		if mut set := w.sparse_sets.get(id) {
			set.remove(e)
		}
	}
	res := arch.swap_remove(loc.archetype_row)
	if swapped := res.swapped_entity {
		w.set_archetype_row(swapped, loc.archetype_row)
	}
	mut table := w.tables.get_mut(loc.table_id)
	if moved := table.swap_remove(loc.table_row) {
		w.set_table_row(moved, loc.table_row)
	}
	w.entities.update_existing_location(e.index(), none)
}

// clear_entities despawns every entity, resource entities included (so
// resources, `DefaultQueryFilters` among them, are gone afterwards).
pub fn (mut w World) clear_entities() {
	mut writes := w.reference_writes
	writes.take()
	w.detach_reference_sources()
	// Bulk clear bypasses lifecycle hooks, but still releases ownership.
	for mut info in w.components.infos {
		for _, claims in info.reference_claims {
			for claim in claims {
				claim.release()
			}
		}
		info.reference_claims.clear()
	}
	w.resource_entities.clear()
	w.tables.clear()
	w.sparse_sets.clear_entities()
	w.archetypes.clear_entities()
	w.entities.clear()
	w.allocator = EntityAllocator.new()
}

// EntityDespawnError: `try_despawn` was given an entity that is not spawned.
pub struct EntityDespawnError {
	Error
pub:
	cause IError
}

// msg is Bevy's message.
pub fn (e EntityDespawnError) msg() string {
	return 'Could not despawn entity: ${e.cause.msg()}'
}
