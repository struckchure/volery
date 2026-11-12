module ecs

import log

// InsertMode says what an insert does with components the entity already
// has (Bevy's `InsertMode`).
pub enum InsertMode {
	replace // overwrite them (marked changed)
	keep    // leave them as they are
}

// insert_if_new adds the components of `b` that `e` does not have yet and
// leaves the others untouched.
pub fn (mut w World) insert_if_new[K](e Entity, b K) ! {
	info := w.bundle_info(&b)!
	w.insert_parts_mode(e, info, &b, .keep)!
}

// insert_batch inserts `values[i]` on `entities[i]`. It panics, as Bevy
// does, when an entity is not spawned; `try_insert_batch` returns an error
// instead.
pub fn (mut w World) insert_batch[K](entities []Entity, values []K) {
	w.insert_batch_mode(entities, values, .replace) or { panic(err) }
}

// insert_batch_if_new is `insert_batch` that keeps existing components.
pub fn (mut w World) insert_batch_if_new[K](entities []Entity, values []K) {
	w.insert_batch_mode(entities, values, .keep) or { panic(err) }
}

// try_insert_batch inserts `values[i]` on `entities[i]`, skipping entities
// that are not spawned and listing them in a `TryInsertBatchError`.
pub fn (mut w World) try_insert_batch[K](entities []Entity, values []K) ! {
	w.try_insert_batch_mode(entities, values, .replace)!
}

// try_insert_batch_if_new is `try_insert_batch` that keeps existing
// components.
pub fn (mut w World) try_insert_batch_if_new[K](entities []Entity, values []K) ! {
	w.try_insert_batch_mode(entities, values, .keep)!
}

fn (mut w World) insert_batch_mode[K](entities []Entity, values []K, mode InsertMode) ! {
	if entities.len != values.len {
		panic('ecs: insert_batch needs one value per entity')
	}
	if values.len == 0 {
		return
	}
	info := w.bundle_info(&values[0]) or { panic(err) }
	for i, e in entities {
		w.insert_parts_mode(e, info, &values[i], mode) or {
			return error('error[B0003]: Could not insert a bundle (of type `${K.name}`) for entity ${e} because: ${err.msg()}. See: https://bevyengine.org/learn/errors/b0003')
		}
	}
}

fn (mut w World) try_insert_batch_mode[K](entities []Entity, values []K, mode InsertMode) ! {
	if entities.len != values.len {
		panic('ecs: try_insert_batch needs one value per entity')
	}
	if values.len == 0 {
		return
	}
	info := w.bundle_info(&values[0])!
	mut missing := []Entity{}
	for i, e in entities {
		w.insert_parts_mode(e, info, &values[i], mode) or { missing << e }
	}
	if missing.len > 0 {
		return TryInsertBatchError{
			bundle_type: K.name
			entities:    missing
		}
	}
}

// TryInsertBatchError lists the entities a batch insert skipped because
// they were not spawned.
pub struct TryInsertBatchError {
	Error
pub:
	bundle_type string
	entities    []Entity
}

// msg is Bevy's message.
pub fn (e TryInsertBatchError) msg() string {
	return 'Could not insert bundles of type ${e.bundle_type} into the entities with the following IDs because they do not exist: ${e.entities}'
}

// spawn_at spawns `b` on entity `e`, which must be valid and not spawned
// (allocated with `entity_allocator().alloc()`, or left by
// `despawn_no_free`).
pub fn (mut w World) spawn_at[K](e Entity, b K) !Entity {
	w.entities.check_can_spawn_at(e)!
	info := w.bundle_info(&b)!
	w.spawn_at_parts(e, info, &b)
	return e
}

// spawn_empty_at spawns `e` with no components.
pub fn (mut w World) spawn_empty_at(e Entity) !Entity {
	w.entities.check_can_spawn_at(e)!
	w.place(e, archetype_id_empty)
	return e
}

// despawn_no_free despawns `e` but keeps its id valid, so it can be spawned
// again with `spawn_at`; it returns `e`, or none (with a warning) when `e`
// is not spawned.
pub fn (mut w World) despawn_no_free(e Entity) ?Entity {
	w.try_despawn_no_free(e) or {
		log.warn(err.msg())
		return none
	}
	return e
}
