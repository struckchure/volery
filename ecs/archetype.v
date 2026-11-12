module ecs

// ArchetypeId identifies an archetype in `Archetypes`. Archetype 0 is the
// empty archetype, where spawned-but-empty entities live.
pub type ArchetypeId = u32

// archetype_id_empty is the archetype with no components.
pub const archetype_id_empty = ArchetypeId(0)

// ArchetypeEntity is an entity in an archetype and its row in the table.
pub struct ArchetypeEntity {
pub:
	entity    Entity
	table_row u32
}

// Archetype groups entities with exactly the same set of components (Bevy's
// archetype.rs). Table components live in the archetype's table (shared
// with archetypes that differ only in sparse components); sparse components
// live in their sparse sets. Edges cache where adding or removing a bundle
// leads, so repeated spawns and inserts are a lookup (D10).
@[heap]
pub struct Archetype {
pub:
	id                ArchetypeId
	table_id          TableId
	components        []ComponentId // all components, sorted
	table_components  []ComponentId // sorted
	sparse_components []ComponentId // sorted
mut:
	entities     []ArchetypeEntity
	insert_edges map[int]ArchetypeId // bundle id → archetype after inserting it
	remove_edges map[int]ArchetypeId // bundle id → archetype after removing it
}

// len returns the number of entities.
pub fn (a &Archetype) len() u32 {
	return u32(a.entities.len)
}

// is_empty reports whether the archetype has no entities.
pub fn (a &Archetype) is_empty() bool {
	return a.entities.len == 0
}

// entities returns the entities with their table rows.
pub fn (a &Archetype) entities() []ArchetypeEntity {
	return a.entities
}

// contains reports whether the archetype has component `id`.
pub fn (a &Archetype) contains(id ComponentId) bool {
	return sorted_contains(a.components, id)
}

// insert_edge returns the cached archetype reached by inserting bundle
// `bundle_id`.
pub fn (a &Archetype) insert_edge(bundle_id int) ?ArchetypeId {
	return a.insert_edges[bundle_id] or { return none }
}

// set_insert_edge caches the archetype reached by inserting a bundle.
pub fn (mut a Archetype) set_insert_edge(bundle_id int, to ArchetypeId) {
	a.insert_edges[bundle_id] = to
}

// remove_edge returns the cached archetype reached by removing bundle
// `bundle_id`.
pub fn (a &Archetype) remove_edge(bundle_id int) ?ArchetypeId {
	return a.remove_edges[bundle_id] or { return none }
}

// set_remove_edge caches the archetype reached by removing a bundle.
pub fn (mut a Archetype) set_remove_edge(bundle_id int, to ArchetypeId) {
	a.remove_edges[bundle_id] = to
}

// allocate adds `e` (stored at `table_row`) and returns its archetype row.
pub fn (mut a Archetype) allocate(e Entity, table_row u32) u32 {
	a.entities << ArchetypeEntity{
		entity:    e
		table_row: table_row
	}
	return u32(a.entities.len - 1)
}

// set_entity_table_row updates the table row recorded for archetype row
// `row` (after the table swap-removed a row).
pub fn (mut a Archetype) set_entity_table_row(row u32, table_row u32) {
	a.entities[row] = ArchetypeEntity{
		entity:    a.entities[row].entity
		table_row: table_row
	}
}

// ArchetypeSwapRemoveResult says which entity moved into the removed row.
pub struct ArchetypeSwapRemoveResult {
pub:
	swapped_entity ?Entity
	table_row      u32 // table row of the removed entity
}

// swap_remove removes archetype row `row` by moving the last entity into
// it.
pub fn (mut a Archetype) swap_remove(row u32) ArchetypeSwapRemoveResult {
	removed := a.entities[row]
	last := a.entities.len - 1
	if int(row) != last {
		a.entities[row] = a.entities[last]
		a.entities.delete_last()
		return ArchetypeSwapRemoveResult{
			swapped_entity: a.entities[row].entity
			table_row:      removed.table_row
		}
	}
	a.entities.delete_last()
	return ArchetypeSwapRemoveResult{
		swapped_entity: none
		table_row:      removed.table_row
	}
}

// clear_entities removes every entity record.
pub fn (mut a Archetype) clear_entities() {
	a.entities.clear()
}

// Archetypes holds every archetype of a world; archetype 0 is empty.
pub struct Archetypes {
mut:
	archetypes []&Archetype
	by_ids     map[string]ArchetypeId
}

// Archetypes.new returns the archetypes of a new world: just the empty one.
pub fn Archetypes.new() Archetypes {
	mut a := Archetypes{}
	a.archetypes << &Archetype{
		id:       archetype_id_empty
		table_id: table_id_empty
	}
	a.by_ids[''] = archetype_id_empty
	return a
}

// len returns the number of archetypes.
pub fn (a &Archetypes) len() int {
	return a.archetypes.len
}

// get returns archetype `id`.
pub fn (a &Archetypes) get(id ArchetypeId) &Archetype {
	return a.archetypes[id]
}

// get_mut returns archetype `id` for writing.
pub fn (mut a Archetypes) get_mut(id ArchetypeId) &Archetype {
	return a.archetypes[id]
}

// all returns every archetype, in creation order.
pub fn (a &Archetypes) all() []&Archetype {
	return a.archetypes
}

// get_id_or_insert returns the archetype for exactly `components` (sorted),
// creating it, and its table if needed, on first use.
pub fn (mut a Archetypes) get_id_or_insert(components []ComponentId, registry &Components, mut tables Tables) ArchetypeId {
	key := ids_key(components)
	if id := a.by_ids[key] {
		return id
	}
	mut table_ids := []ComponentId{}
	mut sparse_ids := []ComponentId{}
	for c in components {
		if registry.info(c).storage == .sparse_set {
			sparse_ids << c
		} else {
			table_ids << c
		}
	}
	table_id := tables.get_id_or_insert(table_ids, registry)
	id := ArchetypeId(a.archetypes.len)
	a.archetypes << &Archetype{
		id:                id
		table_id:          table_id
		components:        components.clone()
		table_components:  table_ids
		sparse_components: sparse_ids
	}
	a.by_ids[key] = id
	return id
}

// clear_entities empties every archetype.
pub fn (mut a Archetypes) clear_entities() {
	for mut arch in a.archetypes {
		arch.clear_entities()
	}
}

// sorted_contains reports whether sorted `ids` holds `id`.
fn sorted_contains(ids []ComponentId, id ComponentId) bool {
	mut lo := 0
	mut hi := ids.len
	for lo < hi {
		mid := (lo + hi) / 2
		if ids[mid] == id {
			return true
		}
		if ids[mid] < id {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return false
}

// sorted_union merges two sorted id lists without duplicates.
fn sorted_union(a []ComponentId, b []ComponentId) []ComponentId {
	mut out := []ComponentId{cap: a.len + b.len}
	mut i := 0
	mut j := 0
	for i < a.len || j < b.len {
		if j >= b.len || (i < a.len && a[i] < b[j]) {
			out << a[i]
			i++
		} else if i >= a.len || b[j] < a[i] {
			out << b[j]
			j++
		} else {
			out << a[i]
			i++
			j++
		}
	}
	return out
}

// sorted_remove removes from sorted `source` every value in sorted `remove`
// (bundle/remove.rs:484).
fn sorted_remove[K](mut source []K, remove []K) {
	mut out := []K{cap: source.len}
	mut ri := 0
	for v in source {
		for ri < remove.len && v > remove[ri] {
			ri++
		}
		if ri < remove.len && v == remove[ri] {
			continue
		}
		out << v
	}
	source = out
}
