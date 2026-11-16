module ecs

import log

// invalid_id marks an unset archetype, table or row id.
pub const invalid_id = max_u32

// EntityLocation says where a spawned entity's components live
// (bevy_ecs/src/entity/mod.rs, `EntityLocation`).
pub struct EntityLocation {
pub:
	archetype_id  u32
	archetype_row u32
	table_id      u32
	table_row     u32
}

// EntityMeta is the per-index record: the current generation and, when the
// index is spawned, its location. Plain values only, so the meta array is
// noscan memory (D7).
struct EntityMeta {
mut:
	generation EntityGeneration
	spawned    bool
	location   EntityLocation
}

// Entities maps entity indices to their generation and location (Bevy's
// `Entities`, entity/mod.rs:830). An index is "valid" for an entity when the
// generations match, and "spawned" when it also has a location.
pub struct Entities {
mut:
	meta []EntityMeta
}

// clear forgets every entity.
pub fn (mut es Entities) clear() {
	es.meta.clear()
}

// get_spawned returns the location of `e`, or `InvalidEntityError` when the
// generation has moved on, or `EntityValidButNotSpawnedError` when the index
// is valid but not spawned.
pub fn (es &Entities) get_spawned(e Entity) !EntityLocation {
	i := int(e.index_u32())
	generation := if i < es.meta.len { es.meta[i].generation } else { entity_generation_first }
	if e.generation != generation {
		return InvalidEntityError{
			entity:             e
			current_generation: generation
		}
	}
	if i < es.meta.len && es.meta[i].spawned {
		return es.meta[i].location
	}
	return EntityValidButNotSpawnedError{
		entity: e
	}
}

// resolve_from_index returns the entity currently valid for `index`.
pub fn (es &Entities) resolve_from_index(index EntityIndex) Entity {
	i := int(index.index())
	if i < es.meta.len {
		return Entity.from_index_and_generation(index, es.meta[i].generation)
	}
	return Entity.from_index(index)
}

// is_index_spawned reports whether the entity at `index` is spawned.
pub fn (es &Entities) is_index_spawned(index EntityIndex) bool {
	i := int(index.index())
	return i < es.meta.len && es.meta[i].spawned
}

// contains reports whether `e` is valid (spawned or not).
pub fn (es &Entities) contains(e Entity) bool {
	return es.resolve_from_index(e.index).generation == e.generation
}

// contains_spawned reports whether `e` is valid and spawned.
pub fn (es &Entities) contains_spawned(e Entity) bool {
	es.get_spawned(e) or { return false }
	return true
}

// check_can_spawn_at returns an error when `e` is invalid or already spawned.
pub fn (es &Entities) check_can_spawn_at(e Entity) ! {
	es.get_spawned(e) or {
		if err is EntityValidButNotSpawnedError {
			return
		}
		return SpawnError{
			kind:  .invalid
			cause: err
		}
	}
	return SpawnError{
		kind: .already_spawned
	}
}

// set_location declares where index `index` lives (none despawns it),
// growing the meta array as needed; it returns the previous location.
pub fn (mut es Entities) set_location(index EntityIndex, location ?EntityLocation) ?EntityLocation {
	es.ensure_index(index)
	return es.update_existing_location(index, location)
}

// update_existing_location is `set_location` for an index already in range.
pub fn (mut es Entities) update_existing_location(index EntityIndex, location ?EntityLocation) ?EntityLocation {
	i := int(index.index())
	prev := es.meta[i]
	if loc := location {
		es.meta[i].spawned = true
		es.meta[i].location = loc
	} else {
		es.meta[i].spawned = false
	}
	if prev.spawned {
		return prev.location
	}
	return none
}

fn (mut es Entities) ensure_index(index EntityIndex) {
	i := int(index.index())
	if i >= es.meta.len {
		// Grow to the needed length, then to the array's capacity, as Bevy's
		// `ensure_index_index_is_valid` does.
		for es.meta.len <= i {
			es.meta << EntityMeta{}
		}
		for es.meta.len < es.meta.cap {
			es.meta << EntityMeta{}
		}
	}
}

// mark_free bumps the generation of despawned `index` by `generations` and
// returns the entity that will reuse it. A wrapped generation is logged, as
// in Bevy.
pub fn (mut es Entities) mark_free(index EntityIndex, generations u32) Entity {
	es.ensure_index(index)
	i := int(index.index())
	next, aliased := es.meta[i].generation.after_versions_and_could_alias(generations)
	es.meta[i].generation = next
	if aliased {
		log.warn('EntityIndex(${index}) generation wrapped on Entities::free, aliasing may occur')
	}
	return Entity.from_index_and_generation(index, next)
}

// len returns how many indices have a meta record.
pub fn (es &Entities) len() u32 {
	return u32(es.meta.len)
}

// is_empty reports whether no index has a meta record.
pub fn (es &Entities) is_empty() bool {
	return es.meta.len == 0
}

// count_spawned counts spawned indices (O(n), for tests and diagnostics).
pub fn (es &Entities) count_spawned() u32 {
	mut n := u32(0)
	for m in es.meta {
		if m.spawned {
			n++
		}
	}
	return n
}

// any_spawned reports whether any index is spawned.
pub fn (es &Entities) any_spawned() bool {
	for m in es.meta {
		if m.spawned {
			return true
		}
	}
	return false
}

// InvalidEntityError: the entity's generation is not the current one for
// its index (it was despawned and the index reused, or never existed).
pub struct InvalidEntityError {
	Error
pub:
	entity             Entity
	current_generation EntityGeneration
}

// msg is Bevy's message.
pub fn (e InvalidEntityError) msg() string {
	return 'The entity with ID ${e.entity} is invalid; its index now has generation ${e.current_generation}.'
}

// EntityValidButNotSpawnedError: the entity is valid but has no location.
pub struct EntityValidButNotSpawnedError {
	Error
pub:
	entity Entity
}

// msg is Bevy's message.
pub fn (e EntityValidButNotSpawnedError) msg() string {
	return 'The entity with ID ${e.entity} is not spawned.'
}

// SpawnErrorKind says why an entity cannot be spawned.
pub enum SpawnErrorKind {
	invalid
	already_spawned
}

// SpawnError: `spawn_at` was given an invalid or already spawned entity.
pub struct SpawnError {
	Error
pub:
	kind  SpawnErrorKind
	cause ?IError
}

// msg is Bevy's message.
pub fn (e SpawnError) msg() string {
	return match e.kind {
		.invalid {
			if c := e.cause {
				'Invalid id: ${c.msg()}'
			} else {
				'Invalid id'
			}
		}
		.already_spawned {
			'The entity can not be spawned as it already has a location.'
		}
	}
}
