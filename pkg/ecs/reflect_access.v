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
