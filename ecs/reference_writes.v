module ecs

import sync

struct ReferenceWrite {
	entity Entity
	id     ComponentId
}

// Journal identities rather than storage pointers: archetype moves cannot
// leave dangling entries. Parallel writers enqueue; reconciliation is exclusive.
@[heap]
struct ReferenceWrites {
mut:
	mu    &sync.Mutex = sync.new_mutex()
	dirty map[string]ReferenceWrite
}

fn (mut writes ReferenceWrites) mark(entity Entity, id ComponentId) {
	writes.mu.lock()
	writes.dirty['${entity.to_bits()}:${id}'] = ReferenceWrite{entity, id}
	writes.mu.unlock()
}

fn (mut writes ReferenceWrites) take() []ReferenceWrite {
	writes.mu.lock()
	defer { writes.mu.unlock() }
	mut out := []ReferenceWrite{cap: writes.dirty.len}
	for _, write in writes.dirty {
		out << write
	}
	writes.dirty = map[string]ReferenceWrite{}
	return out
}

fn (world &World) mark_reference_write(entity Entity, id ComponentId) {
	if world.components.infos[id].references != none {
		mut writes := world.reference_writes
		writes.mark(entity, id)
	}
}

fn (world &World) reference_write_access(entity Entity, id ComponentId, entities &Entity, row int) ReferenceWriteAccess {
	if world.components.infos[id].references == none {
		return ReferenceWriteAccess{}
	}
	return ReferenceWriteAccess{
		writes:   world.reference_writes
		entity:   entity
		id:       id
		// This borrow, like the component pointer, ends at structural changes.
		entities: unsafe { entities }
		row:      row
	}
}

fn (plan &QueryPlan) mark_reference_entity(world &World, entity Entity) {
	for slot in plan.slots {
		if !slot.entity && slot.mark {
			if world.get_by_id(entity, slot.id) != none {
				world.mark_reference_write(entity, slot.id)
			}
		}
	}
}

// flush_component_references reconciles components exposed for writing after borrows and parallel
// writers finish. AssetPlugin calls this in PreUpdate; standalone worlds can
// call it explicitly. There is no reachability or whole-world polling sweep.
pub fn (mut world World) flush_component_references() {
	mut writes := world.reference_writes
	mut dw := DeferredWorld{ world: unsafe { world } }
	for write in writes.take() {
		world.release_component_claims(write.entity, [write.id])
		visit := world.components.infos[write.id].references or { continue }
		if value := world.get_by_id(write.entity, write.id) {
			if source := world.components.infos[write.id].reference_source {
				world.refresh_component_claims(source(value, mut dw))
			}
			claims := visit(value, mut dw)
			if claims.len > 0 {
				world.components.infos[write.id].reference_claims[write.entity.to_bits()] = claims
			}
		}
	}
}

struct ReferenceWriteAccess {
	writes   &ReferenceWrites = unsafe { nil }
	id       ComponentId
	entity   Entity
	entities &Entity = unsafe { nil }
mut:
	row int
}

fn (access &ReferenceWriteAccess) mark() {
	if isnil(access.writes) {
		return
	}
	entity := if isnil(access.entities) {
		access.entity
	} else {
		unsafe { access.entities[access.row] }
	}
	mut writes := access.writes
	writes.mark(entity, access.id)
}
