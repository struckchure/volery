module ecs

// Bevy's lib.rs test components. `TableStored(&'static str)` holds a
// string, so its column is GC-scanned memory (D7).
struct A {
mut:
	v int
}

struct B {
mut:
	v int
}

struct C {}

struct TableStored {
mut:
	s string
}

@[ecs.SparseSet]
struct SparseStored {
mut:
	v u32
}

@[ecs.Bundle]
struct TableA {
	t TableStored
	a A
}

@[ecs.Bundle]
struct TableSparse {
	t TableStored
	s SparseStored
}

@[ecs.Bundle]
struct TableSparseA {
	t TableStored
	s SparseStored
	a A
}

@[ecs.Bundle]
struct ABTable {
	a A
	b B
	t TableStored
}

@[ecs.Bundle]
struct ABC {
	a A
	b B
	c C
}

@[ecs.Bundle]
struct BTable {
	b B
	t TableStored
}

// values collects every `T` in the world, archetype by archetype (a
// stand-in for `world.query::<&T>()` until queries land in T5a).
fn values[T](w &World) []T {
	id := w.component_id[T]() or { return []T{} }
	mut out := []T{}
	for arch in w.archetypes.all() {
		if !arch.contains(id) {
			continue
		}
		for ae in arch.entities() {
			out << *(w.get[T](ae.entity) or { panic('missing') })
		}
	}
	return out
}

// lib.rs:219
fn test_random_access() {
	mut world := World.new()
	e := world.spawn(TableSparse{TableStored{'abc'}, SparseStored{123}})
	f := world.spawn(TableSparseA{TableStored{'def'}, SparseStored{456}, A{1}})
	assert world.get[TableStored](e)?.s == 'abc'
	assert world.get[SparseStored](e)?.v == 123
	assert world.get[TableStored](f)?.s == 'def'
	assert world.get[SparseStored](f)?.v == 456
	// test archetype get_mut()
	mut ts := world.get_mut[TableStored](e)?
	ts.s = 'xyz'
	assert world.get[TableStored](e)?.s == 'xyz'
	// test sparse set get_mut()
	mut ss := world.get_mut[SparseStored](f)?
	ss.v = 42
	assert world.get[SparseStored](f)?.v == 42
}

@[ecs.Bundle]
struct FooBundle {
	x TableStored
	y SparseStored
}

@[ecs.Bundle]
struct NestedBundle {
	a   A
	foo FooBundle
	b   B
}

struct Ignored {}

@[ecs.Bundle]
struct BundleWithIgnored {
	c       C
	ignored Ignored @[ecs.Ignore]
}

// lib.rs:241
fn test_bundle_derive() {
	mut world := World.new()
	foo_ids := world.bundle_info(&FooBundle{})!.component_ids()
	assert foo_ids == [world.register_component[TableStored](),
		world.register_component[SparseStored]()]
	e1 := world.spawn(FooBundle{TableStored{'abc'}, SparseStored{123}})
	e2 := world.spawn(TableSparseA{TableStored{'def'}, SparseStored{456}, A{1}})
	assert world.get[TableStored](e1)?.s == 'abc'
	assert world.get[SparseStored](e1)?.v == 123
	assert world.get[TableStored](e2)?.s == 'def'
	assert world.get[SparseStored](e2)?.v == 456
	mut ts := world.get_mut[TableStored](e1)?
	ts.s = 'xyz'
	assert world.get[TableStored](e1)?.s == 'xyz'
	mut ss := world.get_mut[SparseStored](e2)?
	ss.v = 42
	assert world.get[SparseStored](e2)?.v == 42
	assert world.take[FooBundle](e1)? == FooBundle{TableStored{'xyz'}, SparseStored{123}}

	nested_ids := world.bundle_info(&NestedBundle{})!.component_ids()
	assert nested_ids == [world.register_component[A](), world.register_component[TableStored](),
		world.register_component[SparseStored](), world.register_component[B]()]
	e3 := world.spawn(NestedBundle{A{1}, FooBundle{TableStored{'ghi'}, SparseStored{789}}, B{2}})
	assert world.get[TableStored](e3)?.s == 'ghi'
	assert world.get[SparseStored](e3)?.v == 789
	assert world.get[A](e3)?.v == 1
	assert world.get[B](e3)?.v == 2
	assert world.take[NestedBundle](e3)? == NestedBundle{A{1}, FooBundle{TableStored{'ghi'}, SparseStored{789}}, B{2}}

	ignored_ids := world.bundle_info(&BundleWithIgnored{})!.component_ids()
	assert ignored_ids == [world.register_component[C]()]
	e4 := world.spawn(BundleWithIgnored{})
	assert world.get[C](e4) != none
	assert world.get[Ignored](e4) == none
	assert world.take[BundleWithIgnored](e4)? == BundleWithIgnored{}
}

// lib.rs:406 (counts through `values` until T5a)
fn test_despawn_table_storage() {
	mut world := World.new()
	e := world.spawn(TableA{TableStored{'abc'}, A{123}})
	f := world.spawn(TableA{TableStored{'def'}, A{456}})
	assert values[TableStored](world).len == 2
	assert world.despawn(e)
	assert values[TableStored](world).len == 1
	assert world.get[TableStored](e) == none
	assert world.get[A](e) == none
	assert world.get[TableStored](f)?.s == 'def'
	assert world.get[A](f)?.v == 456
}

// lib.rs:420
fn test_despawn_mixed_storage() {
	mut world := World.new()
	e := world.spawn(TableSparse{TableStored{'abc'}, SparseStored{123}})
	f := world.spawn(TableSparse{TableStored{'def'}, SparseStored{456}})
	assert values[TableStored](world).len == 2
	assert world.despawn(e)
	assert values[TableStored](world).len == 1
	assert world.get[TableStored](e) == none
	assert world.get[SparseStored](e) == none
	assert world.get[TableStored](f)?.s == 'def'
	assert world.get[SparseStored](f)?.v == 456
}

// lib.rs:705 (results compared as sorted lists instead of hash sets)
fn test_add_remove_components() {
	mut world := World.new()
	e1 := world.spawn(ABTable{A{1}, B{3}, TableStored{'abc'}})
	e2 := world.spawn(ABTable{A{2}, B{4}, TableStored{'xyz'}})
	mut a := values[A](world).map(it.v)
	a.sort()
	assert a == [1, 2]
	assert world.take[A](e1)? == A{1}
	assert values[A](world).map(it.v) == [2]
	mut bs := values[B](world).map(it.v)
	bs.sort()
	assert bs == [3, 4]
	world.insert(e1, A{43})!
	a = values[A](world).map(it.v)
	a.sort()
	assert a == [2, 43]
	assert world.get[B](e1)?.v == 3
	world.insert(e1, C{})!
	assert world.get[C](e1) != none
	assert world.get[C](e2) == none
}

// lib.rs:762
fn test_table_add_remove_many() {
	mut world := World.new()
	mut entities := []Entity{}
	for _ in 0 .. 10_000 {
		entities << world.spawn(B{0})
	}
	for i, e in entities {
		world.insert(e, A{i})!
	}
	for i, e in entities {
		assert world.take[A](e)? == A{i}
	}
}

// lib.rs:789
fn test_sparse_set_add_remove_many() {
	mut world := World.new()
	mut entities := []Entity{}
	for _ in 0 .. 4 {
		entities << world.spawn(A{2})
	}
	for i, e in entities {
		world.insert(e, SparseStored{u32(i)})!
	}
	for i, e in entities {
		assert world.take[SparseStored](e)? == SparseStored{u32(i)}
	}
}

// lib.rs:810
fn test_remove_missing() {
	mut world := World.new()
	e := world.spawn(TableA{TableStored{'abc'}, A{123}})
	assert world.take[B](e) == none
}

@[ecs.Bundle]
struct ATable {
	a A
	t TableStored
}

// lib.rs:817
fn test_spawn_batch() {
	mut world := World.new()
	world.spawn_batch([]ATable{len: 100, init: ATable{A{index}, TableStored{'abc'}}})
	assert values[A](world).map(it.v) == []int{len: 100, init: index}
}

// lib.rs:1223
fn test_empty_spawn() {
	mut world := World.new()
	e := world.spawn_empty()
	world.insert(e, A{0})!
	assert world.get[A](e)? == A{0}
}

// lib.rs:1327
fn test_remove() {
	mut world := World.new()
	e1 := world.spawn(ABTable{A{1}, B{1}, TableStored{'a'}})
	assert world.get[TableStored](e1)? == TableStored{'a'}
	assert world.get[A](e1)? == A{1}
	assert world.get[B](e1)? == B{1}
	assert world.get[C](e1) == none, 'C is not in the entity, so it should not exist'
	world.remove[ABC](e1)!
	assert world.get[TableStored](e1)? == TableStored{'a'}, 'TableStored is not in the removed bundle, so it should exist'
	assert world.get[A](e1) == none
	assert world.get[B](e1) == none
	assert world.get[C](e1) == none
}

// lib.rs:1365
fn test_take() {
	mut world := World.new()
	world.spawn(ABTable{A{1}, B{1}, TableStored{'1'}})
	e2 := world.spawn(ABTable{A{2}, B{2}, TableStored{'2'}})
	world.spawn(ABTable{A{3}, B{3}, TableStored{'3'}})
	mut results := values[TableStored](world).map(it.s)
	results.sort()
	assert results == ['1', '2', '3']
	removed := world.take[BTable](e2)?
	assert removed == BTable{B{2}, TableStored{'2'}}
	results = values[TableStored](world).map(it.s)
	results.sort()
	assert results == ['1', '3']
	mut a := values[A](world).map(it.v)
	a.sort()
	assert a == [1, 2, 3]
	assert world.get[A](e2)? == A{2}
	assert world.get[B](e2) == none
}

@[ecs.Bundle]
struct DupA {
	x A
	y A
}

// lib.rs:1461. Bevy's `spawn` panics; V tests cannot catch a panic, so this
// checks the error `insert` returns for the same bundle (`spawn` panics with
// the same message).
fn test_duplicate_components_panic() {
	mut world := World.new()
	e := world.spawn_empty()
	world.insert(e, DupA{A{1}, A{2}}) or {
		assert err.msg() == 'Bundle ecs.DupA has duplicate components: ecs.A'
		return
	}
	assert false, 'a duplicate component was accepted'
}

struct Dense {
mut:
	v u8
}

struct Dense2 {}

@[ecs.SparseSet]
struct Sparse {}

@[ecs.Bundle]
struct DenseSparse {
	d Dense
	s Sparse
}

// world/entity_access/mod.rs:206
fn test_removing_sparse_updates_archetype_row() {
	mut world := World.new()
	e1 := world.spawn(DenseSparse{Dense{0}, Sparse{}})
	e2 := world.spawn(DenseSparse{Dense{1}, Sparse{}})
	world.remove[Sparse](e1)!
	assert world.get[Dense](e2)? == Dense{1}
}

// world/entity_access/mod.rs:224
fn test_removing_dense_updates_table_row() {
	mut world := World.new()
	e1 := world.spawn(DenseSparse{Dense{0}, Sparse{}})
	e2 := world.spawn(DenseSparse{Dense{1}, Sparse{}})
	world.remove[Dense](e1)!
	assert world.get[Dense](e2)? == Dense{1}
}

// world/entity_access/mod.rs:271
fn test_inserting_sparse_updates_archetype_row() {
	mut world := World.new()
	e1 := world.spawn(Dense{0})
	e2 := world.spawn(Dense{1})
	world.insert(e1, Sparse{})!
	assert world.get[Dense](e2)? == Dense{1}
}

// world/entity_access/mod.rs:289
fn test_inserting_dense_updates_archetype_row() {
	mut world := World.new()
	e1 := world.spawn(Dense{0})
	e2 := world.spawn(Dense{1})
	world.insert(e1, Sparse{})!
	world.remove[Sparse](e1)!
	// archetype with [e2, e1]
	// table with [e1, e2]
	world.insert(e2, Dense2{})!
	assert world.get[Dense](e1)? == Dense{0}
}

// world/entity_access/mod.rs:315
fn test_inserting_dense_updates_table_row() {
	mut world := World.new()
	e1 := world.spawn(Dense{0})
	e2 := world.spawn(Dense{1})
	world.insert(e1, Sparse{})!
	world.remove[Sparse](e1)!
	world.insert(e1, Dense2{})!
	assert world.get[Dense](e2)? == Dense{1}
}

// world/entity_access/mod.rs:342
fn test_despawning_entity_updates_archetype_row() {
	mut world := World.new()
	e1 := world.spawn(Dense{0})
	e2 := world.spawn(Dense{1})
	world.insert(e1, Sparse{})!
	world.remove[Sparse](e1)!
	assert world.despawn(e2)
	assert world.get[Dense](e1)? == Dense{0}
}

// world/entity_access/mod.rs:366
fn test_despawning_entity_updates_table_row() {
	mut world := World.new()
	e1 := world.spawn(Dense{0})
	e2 := world.spawn(Dense{1})
	world.insert(e1, Sparse{})!
	world.remove[Sparse](e1)!
	assert world.despawn(e1)
	assert world.get[Dense](e2)? == Dense{1}
}

@[ecs.Bundle]
struct EmptyBundle {}

// world/mod.rs:4580
fn test_spawn_empty_bundle() {
	mut world := World.new()
	e := world.spawn(EmptyBundle{})
	assert world.contains(e)
	assert world.archetypes().get(world.location(e)!.archetype_id).components.len == 0
}

// world/mod.rs:4586 (Bevy's `get_entity` forms over arrays and sets become
// `contains`)
fn test_get_entity() {
	mut world := World.new()
	e1 := world.spawn_empty()
	e2 := world.spawn_empty()
	assert world.contains(e1)
	assert world.contains(e2)
	world.despawn(e1)
	assert !world.contains(e1)
	world.location(e1) or {
		assert err is InvalidEntityError
		assert err.msg().contains('${e1}')
		return
	}
	assert false
}

// world/spawn_batch.rs:137. Bevy reserves indices from the iterator's size
// hint and frees the unused ones; V's `spawn_batch` takes an array, so it
// allocates exactly one index per value and nothing can leak.
fn test_spawn_batch_does_not_leak_entities() {
	mut world := World.new()
	items := []A{len: 25, init: A{index}}
	world.spawn_batch(items)
	total := world.allocator.total_entity_indices()
	assert total == 25
	world.allocator.flush_freed()
	assert world.allocator.num_free() == 0
}

// Spike storage_test.v / bundle_test.v: one archetype move per spawn;
// repeat spawns reuse the cached edge; inserting writes in place when the
// entity already has every component (changed, not added).
fn test_one_move_per_spawn_and_in_place_replace() {
	mut world := World.new()
	e := world.spawn(ABTable{A{1}, B{2}, TableStored{'x'}})
	archetypes := world.archetypes().len()
	world.spawn(ABTable{A{3}, B{4}, TableStored{'y'}})
	assert world.archetypes().len() == archetypes
	world.change_tick = 5
	world.insert(e, ABTable{A{10}, B{20}, TableStored{'z'}})!
	assert world.get[A](e)?.v == 10
	loc := world.location(e)!
	col := world.tables().get(loc.table_id).get_column(world.component_id[A]()?)?
	assert col.added_tick(loc.table_row) == 1
	assert col.changed_tick(loc.table_row) == 5
}

struct Pos {
	x f32
}

struct Vel {
	x f32
}

struct Mover {
	p Pos
	v Vel
}

// Spike bundle_test.v: a struct whose fields are all components but which
// lacks `@[ecs.Bundle]` is spawned as one component, with a warning.
fn test_unmarked_bundle_warns_once() {
	mut world := World.new()
	world.register_component[Pos]()
	world.register_component[Vel]()
	world.spawn(Mover{})
	world.spawn(Mover{})
	assert world.warnings.len == 1
	assert world.warnings[0].contains('did you forget @[ecs.Bundle]')
}

// Despawned ids come back with a new generation after the allocator's
// local buffer is flushed.
fn test_despawn_frees_the_id_with_the_next_generation() {
	mut world := World.new()
	e := world.spawn(A{1})
	assert world.despawn(e)
	assert !world.despawn(e)
	world.allocator.flush_freed()
	f := world.spawn(A{2})
	assert f.index_u32() == e.index_u32()
	assert f.generation().to_bits() == 1
	assert world.get[A](e) == none
	assert world.get[A](f)?.v == 2
}

// Despawning and clearing keep reference-holding components alive and
// consistent across collections.
fn test_scanned_components_survive_moves_and_gc() {
	mut world := World.new()
	mut es := []Entity{}
	for i in 0 .. 500 {
		es << world.spawn(TableStored{'v${i}'})
	}
	for i, e in es {
		if i % 3 == 0 {
			world.insert(e, A{i})!
		}
		if i % 5 == 0 {
			world.despawn(e)
		}
	}
	gc_collect()
	for i, e in es {
		if i % 5 == 0 {
			continue
		}
		assert world.get[TableStored](e)?.s == 'v${i}'
	}
	world.clear_entities()
	assert world.entities().count_spawned() == 0
	assert values[TableStored](world).len == 0
}
