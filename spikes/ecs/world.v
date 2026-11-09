// World: entities, components and archetypes. Immediate structural changes
// only; deferred commands and bundles arrive in T6.
module ecs

@[heap]
pub struct World {
mut:
	entities   Entities
	registry   Registry
	archetypes []&Archetype
	arch_index map[string]u32
	resources  map[ComponentId]Entity
	bundles    map[int]BundleInfo
	deferred   []&CommandQueue
	warned     map[int]bool
pub mut:
	// moves counts archetype placements and moves, so tests can check that
	// a spawn or a merged command chain costs exactly one.
	moves    u64
	warnings []string
mut:
	// change_tick is the world's clock for change detection (D9). Each
	// system run advances it; writes outside systems use the current value.
	change_tick u32 = 1
	// The ticks of the system being fetched, read by its params.
	run_last u32
	run_this u32 = 1
	// archetype_generation grows when an archetype is added, so cached
	// query state knows to look for new matches.
	archetype_generation u32
}

// World.new creates a world holding only the empty archetype.
pub fn World.new() &World {
	mut w := &World{}
	w.archetype_for([]ComponentId{})
	return w
}

fn arch_key(ids []ComponentId) string {
	return ids.map(it.str()).join(',')
}

// archetype_for returns the archetype for a sorted component-id set,
// creating it when needed.
fn (mut w World) archetype_for(ids []ComponentId) &Archetype {
	key := arch_key(ids)
	if i := w.arch_index[key] {
		return w.archetypes[i]
	}
	id := u32(w.archetypes.len)
	mut columns := []Column{cap: ids.len}
	for cid in ids {
		info := w.registry.infos[cid]
		columns << Column{
			id:      cid
			size:    info.size
			scanned: info.scanned
		}
	}
	a := &Archetype{
		id:         id
		components: ids.clone()
		columns:    columns
	}
	w.archetypes << a
	w.arch_index[key] = id
	w.archetype_generation++
	return a
}

// entity_count is the number of live entities.
pub fn (w &World) entity_count() int {
	mut n := 0
	for a in w.archetypes {
		n += a.len()
	}
	return n
}

// contains reports whether `e` is alive.
pub fn (w &World) contains(e Entity) bool {
	return w.entities.contains(e)
}

// spawn creates an entity from one component or an `@[ecs.Bundle]` struct.
// A bundle is placed with one archetype move. A duplicate component in a
// bundle panics at the bundle type's first use.
pub fn (mut w World) spawn[T](c T) Entity {
	$for a in T.attributes {
		$if a is Bundle {
			info := w.bundle_info[T](&c) or { panic(err) }
			e := w.entities.alloc()
			w.place(e, info.parts, &c, typeof[T]().idx)
			return e
		}
	}
	w.warn_unmarked_bundle(&c)
	id := w.component_id[T]()
	mut a := w.archetype_for([id])
	e := w.entities.alloc()
	row := a.push_row(e)
	unsafe {
		*(&T(a.columns[0].ptr(row))) = c
	}
	a.columns[0].set_ticks(row, w.change_tick, w.change_tick)
	w.entities.locations[e.index] = EntityLocation{a.id, row}
	w.moves++
	w.run_on_add(id, a, row, e)
	return e
}

// insert adds or replaces a component or a bundle. Adding moves the entity
// to another archetype once; replacing writes in place.
pub fn (mut w World) insert[T](e Entity, c T) ! {
	$for a in T.attributes {
		$if a is Bundle {
			info := w.bundle_info[T](&c)!
			return w.insert_parts(e, info.parts, &c, typeof[T]().idx)
		}
	}
	if !w.entities.contains(e) {
		return error('insert: entity ${e} does not exist')
	}
	id := w.component_id[T]()
	loc := w.entities.locations[e.index]
	mut from := w.archetypes[loc.archetype]
	existing := from.column_index(id)
	if existing >= 0 {
		unsafe {
			*(&T(from.columns[existing].ptr(loc.row))) = c
			// Replacing a component changes it; it was not added.
			from.columns[existing].changed[loc.row] = w.change_tick
		}
		return
	}
	mut ids := from.components.clone()
	ids << id
	ids.sort()
	mut to := w.archetype_for(ids)
	row := w.move_entity(e, mut from, mut to)
	col := to.column_index(id)
	unsafe {
		*(&T(to.columns[col].ptr(row))) = c
	}
	to.columns[col].set_ticks(row, w.change_tick, w.change_tick)
	w.run_on_add(id, to, row, e)
}

fn (a &Archetype) column_index_opt(id ComponentId) ?int {
	i := a.column_index(id)
	return if i < 0 { none } else { i }
}

// move_entity copies the entity's shared components into `to` and removes
// it from `from`. Columns only in `to` are left for the caller to write.
fn (mut w World) move_entity(e Entity, mut from Archetype, mut to Archetype) u32 {
	loc := w.entities.locations[e.index]
	row := to.push_row(e)
	// Both component lists are sorted: merge-join them.
	mut i := 0
	mut j := 0
	for i < from.components.len && j < to.components.len {
		if from.components[i] == to.components[j] {
			unsafe {
				vmemcpy(to.columns[j].ptr(row), from.columns[i].ptr(loc.row), from.columns[i].size)
			}
			to.columns[j].set_ticks(row, unsafe { from.columns[i].added[loc.row] }, unsafe { from.columns[i].changed[loc.row] })
			i++
			j++
		} else if from.components[i] < to.components[j] {
			i++
		} else {
			j++
		}
	}
	w.remove_row(mut from, loc.row)
	w.entities.locations[e.index] = EntityLocation{to.id, row}
	w.moves++
	return row
}

fn (mut w World) remove_row(mut a Archetype, row u32) {
	if moved := a.swap_remove(row) {
		w.entities.locations[moved.index] = EntityLocation{a.id, row}
	}
}

// get returns a pointer to the entity's `T`, or none.
pub fn (mut w World) get[T](e Entity) ?&T {
	if !w.entities.contains(e) {
		return none
	}
	id := w.component_id[T]()
	loc := w.entities.locations[e.index]
	a := w.archetypes[loc.archetype]
	col := a.column_index_opt(id)?
	return unsafe { &T(a.columns[col].ptr(loc.row)) }
}

// despawn removes an entity and all its components.
pub fn (mut w World) despawn(e Entity) bool {
	if !w.entities.contains(e) {
		return false
	}
	loc := w.entities.locations[e.index]
	mut a := w.archetypes[loc.archetype]
	w.remove_row(mut a, loc.row)
	w.entities.release(e)
	return true
}

fn (w &World) run_on_add(id ComponentId, a &Archetype, row u32, e Entity) {
	if hook := w.registry.infos[id].on_add {
		col := a.column_index(id)
		hook(a.columns[col].ptr(row), e)
	}
}

// remove takes component `T` off an entity (one archetype move) and returns
// it, or none when the entity does not have it.
pub fn (mut w World) remove[T](e Entity) ?T {
	if !w.entities.contains(e) {
		return none
	}
	id := w.component_id[T]()
	loc := w.entities.locations[e.index]
	mut from := w.archetypes[loc.archetype]
	col := from.column_index(id)
	if col < 0 {
		return none
	}
	value := unsafe { *(&T(from.columns[col].ptr(loc.row))) }
	// Cached as a negative edge key so it never collides with an insert edge.
	key := -1 - typeof[T]().idx
	mut to := if t := from.edges[key] {
		w.archetypes[t]
	} else {
		ids := from.components.filter(it != id)
		a := w.archetype_for(ids)
		from.edges[key] = a.id
		a
	}
	w.move_entity(e, mut from, mut to)
	return value
}

// clear_entities despawns every entity; archetypes and their column memory
// are kept for reuse, as in Bevy.
pub fn (mut w World) clear_entities() {
	for mut a in w.archetypes {
		for e in a.entities {
			w.entities.release(e)
		}
		for c in a.columns {
			if c.scanned && a.entities.len > 0 {
				unsafe { vmemset(c.data, 0, a.entities.len * c.size) }
			}
		}
		a.entities.clear()
	}
	w.resources.clear()
}
