module ecs

// Id-based helpers for tools that read and write the world through
// reflection without knowing types (the remote protocol).

// resource_entity_by_id returns the entity holding the resource with
// component id `id`.
pub fn (w &World) resource_entity_by_id(id ComponentId) ?Entity {
	return w.resource_entities[id] or { return none }
}

// mark_changed_by_id marks `e`'s component `id` changed this tick, after a
// write through a pointer from `get_by_id` (Bevy's `MutUntyped` deref).
pub fn (mut w World) mark_changed_by_id(e Entity, id ComponentId) {
	if _, changed := w.tick_ptrs(e, id) {
		unsafe {
			*changed = w.change_tick
		}
	}
}

// entity_component_ids returns the ids of `e`'s components, none when `e`
// does not exist.
pub fn (w &World) entity_component_ids(e Entity) ?[]ComponentId {
	loc := w.entities.get_spawned(e) or { return none }
	return w.archetypes.get(loc.archetype_id).components.clone()
}

// component_id_by_type_idx returns the component id of the type with V
// type index `idx` (`typeof[T]().idx`), if registered.
pub fn (c &Components) component_id_by_type_idx(idx int) ?ComponentId {
	return c.by_type[idx] or { return none }
}

// component_ticks_by_id returns the added and changed ticks of `e`'s
// component `id`.
pub fn (w &World) component_ticks_by_id(e Entity, id ComponentId) ?(u32, u32) {
	added, changed := w.tick_ptrs(e, id)?
	return *added, *changed
}

// read_removed_by_id returns the entities that lost component `id` after
// cursor `seen` (a sequence number, 0 at first) and the new cursor
// (`RemovedComponents` by id).
pub fn (w &World) read_removed_by_id(id ComponentId, seen u64) ([]Entity, u64) {
	b := w.removed.bufs[id] or { return []Entity{}, seen }
	end := b.start + u64(b.prev.len + b.cur.len)
	mut from := seen
	if from < b.start {
		from = b.start
	}
	mut out := []Entity{}
	for s in from .. end {
		i := int(s - b.start)
		out << if i < b.prev.len { b.prev[i] } else { b.cur[i - b.prev.len] }
	}
	return out, end
}

// removed_component_ids returns the ids of components with recorded
// removals.
pub fn (w &World) removed_component_ids() []ComponentId {
	return w.removed.bufs.keys()
}
