module ecs

import sync

struct ReferenceWrite {
	entity Entity
	id     ComponentId
}

// Journal identities rather than storage pointers: archetype moves cannot
// leave dangling entries. Parallel writers enqueue; reconciliation is exclusive.
// Writes are appended to a list (repeats allowed) and deduplicated when taken;
// the two lists swap, so a steady frame allocates nothing here.
@[heap]
struct ReferenceWrites {
mut:
	mu    &sync.Mutex = sync.new_mutex()
	dirty []ReferenceWrite
	spare []ReferenceWrite
}

fn (mut writes ReferenceWrites) mark(entity Entity, id ComponentId) {
	writes.mu.lock()
	writes.dirty << ReferenceWrite{entity, id}
	writes.mu.unlock()
}

// take returns the writes since the last take, each (entity, component) once,
// ordered by entity and component. The list is valid until the next take.
fn (mut writes ReferenceWrites) take() []ReferenceWrite {
	writes.mu.lock()
	defer { writes.mu.unlock() }
	mut out := unsafe { writes.dirty }
	writes.dirty = unsafe { writes.spare }
	writes.dirty.clear()
	writes.spare = unsafe { out }
	if out.len < 2 {
		return out
	}
	out.sort_with_compare(compare_reference_writes)
	mut n := 1
	for i in 1 .. out.len {
		if out[i] != out[n - 1] {
			out[n] = out[i]
			n++
		}
	}
	out.trim(n)
	writes.spare = unsafe { out }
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
		world.release_component_claim(write.entity, write.id)
		visit := world.components.infos[write.id].references or { continue }
		if value := world.get_by_id(write.entity, write.id) {
			if source := world.components.infos[write.id].reference_source {
				world.refresh_component_claims(source(value, mut dw))
			}
			claims := component_claims(visit, value, mut dw)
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

fn compare_reference_writes(a &ReferenceWrite, b &ReferenceWrite) int {
	ea, eb := a.entity.to_bits(), b.entity.to_bits()
	if ea != eb {
		return if ea < eb { -1 } else { 1 }
	}
	if a.id != b.id {
		return if a.id < b.id { -1 } else { 1 }
	}
	return 0
}
