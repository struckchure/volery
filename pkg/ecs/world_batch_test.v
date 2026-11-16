module ecs

struct BA {
	v int
}

struct BB {
	v int
}

struct BC {}

struct BTableStored {
	s string
}

@[ecs.Bundle]
struct BAB {
	a BA
	b BB
}

@[ecs.Bundle]
struct BBC {
	b BB
	c BC
}

@[ecs.Bundle]
struct BTableA {
	t BTableStored
	a BA
}

// lib.rs:373
fn test_spawning_with_manual_entity_allocation() {
	mut world := World.new()
	start := world.entities().count_spawned()
	e1 := world.entity_allocator().alloc()
	world.spawn_at(e1, BTableA{BTableStored{'abc'}, BA{123}})!
	e2 := world.entity_allocator().alloc()
	world.try_despawn_no_free(e2) or {
		assert err is EntityDespawnError
		assert (err as EntityDespawnError).cause is EntityValidButNotSpawnedError
	}
	assert !world.despawn(e2)
	world.entity_allocator().free_entity(e2)
	mut e3 := world.entity_allocator().alloc()
	world.spawn_at(e3, BTableA{BTableStored{'junk'}, BA{0}})!
	e3 = world.despawn_no_free(e3)?
	world.spawn_at(e3, BTableA{BTableStored{'def'}, BA{456}})!
	assert world.entities().count_spawned() == start + 2
	assert world.despawn(e1)
	assert world.entities().count_spawned() == start + 1
	assert world.get[BTableStored](e1) == none
	assert world.get[BA](e1) == none
	assert world.get[BTableStored](e3)?.s == 'def'
	assert world.get[BA](e3)?.v == 456
}

// lib.rs:1758
fn test_insert_batch() {
	mut world := World.new()
	e0 := world.spawn(BA{0})
	e1 := world.spawn(BB{0})
	world.insert_batch([e0, e1], [BAB{BA{1}, BB{0}}, BAB{BA{0}, BB{1}}])
	assert *world.get[BA](e0)? == BA{1}, "first entity's A component should have been replaced"
	assert *world.get[BB](e0)? == BB{0}, 'first entity should have received B component'
	assert *world.get[BA](e1)? == BA{0}, 'second entity should have received A component'
	assert *world.get[BB](e1)? == BB{1}, "second entity's B component should have been replaced"
}

// lib.rs:1790 (Bevy's `query.get_many` reads through `get` until T5a)
fn test_insert_batch_same_archetype() {
	mut world := World.new()
	e0 := world.spawn(BAB{BA{0}, BB{0}})
	e1 := world.spawn(BAB{BA{0}, BB{0}})
	e2 := world.spawn(BB{0})
	world.insert_batch([e0, e1, e2], [BBC{BB{1}, BC{}}, BBC{BB{2}, BC{}}, BBC{BB{3}, BC{}}])
	assert world.get[BA](e0)?.v == 0
	assert world.get[BB](e0)?.v == 1
	assert world.get[BC](e0) != none
	assert world.get[BA](e1)?.v == 0
	assert world.get[BB](e1)?.v == 2
	assert world.get[BC](e1) != none
	assert world.get[BA](e2) == none
	assert world.get[BB](e2)?.v == 3
	assert world.get[BC](e2) != none
}

// lib.rs:1810
fn test_insert_batch_if_new() {
	mut world := World.new()
	e0 := world.spawn(BA{0})
	e1 := world.spawn(BB{0})
	world.insert_batch_if_new([e0, e1], [BAB{BA{1}, BB{0}}, BAB{BA{0}, BB{1}}])
	assert *world.get[BA](e0)? == BA{0}, "first entity's A component should not have been replaced"
	assert *world.get[BB](e0)? == BB{0}, 'first entity should have received B component'
	assert *world.get[BA](e1)? == BA{0}, 'second entity should have received A component'
	assert *world.get[BB](e1)? == BB{0}, "second entity's B component should not have been replaced"
}

// lib.rs:1842
fn test_try_insert_batch() {
	mut world := World.new()
	e0 := world.spawn(BA{0})
	e1 := Entity.from_raw_u32(10_000)?
	world.try_insert_batch([e0, e1], [BAB{BA{1}, BB{0}}, BAB{BA{0}, BB{1}}]) or {
		assert err is TryInsertBatchError
		assert (err as TryInsertBatchError).entities[0] == e1
		assert *world.get[BA](e0)? == BA{1}, "first entity's A component should have been replaced"
		assert *world.get[BB](e0)? == BB{0}, 'first entity should have received B component'
		return
	}
	assert false, 'expected an error'
}

// lib.rs:1866
fn test_try_insert_batch_if_new() {
	mut world := World.new()
	e0 := world.spawn(BA{0})
	e1 := Entity.from_raw_u32(10_000)?
	world.try_insert_batch_if_new([e0, e1], [BAB{BA{1}, BB{0}}, BAB{BA{0}, BB{1}}]) or {
		assert (err as TryInsertBatchError).entities[0] == e1
		assert *world.get[BA](e0)? == BA{0}, "first entity's A component should not have been replaced"
		assert *world.get[BB](e0)? == BB{0}, 'first entity should have received B component'
		return
	}
	assert false, 'expected an error'
}

struct V {
	s string
}

struct VA {}

@[ecs.Bundle]
struct VAV {
	a VA
	v V
}

// bundle/tests.rs:208
fn test_insert_if_new() {
	mut world := World.new()
	id := world.spawn(V{'one'})
	world.insert_if_new(id, V{'two'})!
	world.insert_if_new(id, VAV{VA{}, V{'three'}})!
	// should still contain "one"
	assert world.get[VA](id) != none
	assert *world.get[V](id)? == V{'one'}
}

@[ecs.SparseSet]
struct SparseV {
	s string
}

@[ecs.SparseSet]
struct SparseVA {}

@[ecs.Bundle]
struct SparseVAV {
	a SparseVA
	v SparseV
}

// bundle/tests.rs:230
fn test_sparse_set_insert_if_new() {
	mut world := World.new()
	id := world.spawn(SparseV{'one'})
	world.insert_if_new(id, SparseV{'two'})!
	world.insert_if_new(id, SparseVAV{SparseVA{}, SparseV{'three'}})!
	assert world.get[SparseVA](id) != none
	assert *world.get[SparseV](id)? == SparseV{'one'}
}

// world/identifier.rs:109
fn test_world_ids_unique() {
	ids := []WorldId{len: 50, init: WorldId.new()}
	for i, id1 in ids {
		for id2 in ids[i + 1..] {
			assert id1 != id2, 'WorldIds should not repeat'
		}
	}
	a := World.new()
	b := World.new()
	assert a.id() != b.id()
}
