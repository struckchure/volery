module ecs

// local_free_capacity is how many freed entities the allocator holds back
// before they become reusable (Bevy's `ArrayVec<Entity, 128>`,
// entity/remote_allocator.rs:905).
pub const local_free_capacity = 128

// max_entities is the number of indices an allocator can hand out (u32 max
// is the placeholder index).
pub const max_entities = max_u32

// EntityAllocator hands out entity ids (Bevy's `EntityAllocator`,
// entity/mod.rs:700, over `remote_allocator::Allocator`).
//
// Fresh indices are counted up from zero. A freed entity (already carrying
// its next generation) first goes into a local buffer of
// `local_free_capacity`; when that buffer is full, the next free moves the
// whole buffer to the shared free list, and only then are those entities
// reused, last in first out. Phase 2 is single-threaded; Bevy's remote
// allocator (allocation from other threads) is Phase 3.
pub struct EntityAllocator {
mut:
	free       []Entity // shared free list, reused from the end
	local_free []Entity // held back until it reaches local_free_capacity
	next_index u32      // first index never handed out
}

// EntityAllocator.new returns an empty allocator.
pub fn EntityAllocator.new() EntityAllocator {
	return EntityAllocator{
		local_free: []Entity{cap: local_free_capacity}
	}
}

// alloc returns an entity, reusing the most recently flushed free entity if
// there is one, else a fresh index.
pub fn (mut a EntityAllocator) alloc() Entity {
	if a.free.len > 0 {
		return a.free.pop()
	}
	return a.alloc_fresh()
}

fn (mut a EntityAllocator) alloc_fresh() Entity {
	if a.next_index == max_entities {
		panic('too many entities')
	}
	e := Entity.from_index(EntityIndex{ bits: ~a.next_index })
	a.next_index++
	return e
}

// alloc_many returns `count` entities: the last `count` of the free list in
// list order, then fresh indices (Bevy's `alloc_many`).
pub fn (mut a EntityAllocator) alloc_many(count u32) []Entity {
	mut out := []Entity{cap: int(count)}
	reused := if int(count) < a.free.len { int(count) } else { a.free.len }
	start := a.free.len - reused
	out << a.free[start..]
	a.free.trim(start)
	if u64(a.next_index) + u64(count - u32(reused)) >= u64(max_entities) {
		panic('too many entities')
	}
	for _ in reused .. int(count) {
		out << a.alloc_fresh()
	}
	return out
}

// free_entity makes `freed` reusable once the local buffer is flushed
// (Bevy's `free`; V reserves the name `free` for destructors). `freed` must
// carry the generation its index will have next (see `Entities.mark_free`).
pub fn (mut a EntityAllocator) free_entity(freed Entity) {
	if a.local_free.len == local_free_capacity {
		a.flush_freed()
	}
	a.local_free << freed
}

// free_many frees several entities: into the local buffer if they fit,
// else straight to the shared free list (Bevy's `free_many`).
pub fn (mut a EntityAllocator) free_many(freed []Entity) {
	if a.local_free.len + freed.len <= local_free_capacity {
		a.local_free << freed
	} else {
		a.free << freed
	}
}

// flush_freed moves the locally held frees to the shared free list, making
// them reusable now. Tests use it to make reuse predictable.
pub fn (mut a EntityAllocator) flush_freed() {
	a.free << a.local_free
	a.local_free.clear()
}

// total_entity_indices returns how many indices were ever handed out fresh.
pub fn (a &EntityAllocator) total_entity_indices() u32 {
	return a.next_index
}

// num_free returns how many entities wait in the shared free list.
pub fn (a &EntityAllocator) num_free() u32 {
	return u32(a.free.len)
}
