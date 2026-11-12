@[has_globals]
module ecs

import sync.stdatomic

__global volery_ecs_max_world_id = u64(0)

// WorldId identifies a world, unique for the life of the process (Bevy's
// world/identifier.rs). Queries and system states remember the world they
// were made for and panic when used with another.
pub struct WorldId {
mut:
	id u64
}

// WorldId.new returns a fresh id.
pub fn WorldId.new() WorldId {
	return WorldId{stdatomic.add_u64(&volery_ecs_max_world_id, 1)}
}

// str prints the id.
pub fn (id WorldId) str() string {
	return 'WorldId(${id.id})'
}

// id returns the world's unique id.
pub fn (w &World) id() WorldId {
	return w.id
}
