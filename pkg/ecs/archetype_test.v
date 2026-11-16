module ecs

struct Foo {
	v int
}

struct TestComponent1 {}

struct TestComponent2 {}

@[ecs.SparseSet]
struct SparseA {
	v int
}

struct TableB {
	v int
}

fn eid(i u32) Entity {
	return Entity.from_raw_u32(i) or { panic('index') }
}

// bundle/remove.rs:504
fn test_sorted_remove() {
	mut a := [1, 2, 3, 4, 5, 6, 7]
	sorted_remove(mut a, [1, 2, 3, 5, 7])
	assert a == [4, 6]
	a = [1]
	sorted_remove(mut a, [1])
	assert a == []int{}
	a = [1]
	sorted_remove(mut a, [2])
	assert a == [1]
}

// storage/sparse_set.rs:865
fn test_sparse_set() {
	mut set := SparseSetMap[Foo]{}
	e0, e1, e2, e3, e4 := eid(0), eid(1), eid(2), eid(3), eid(4)
	set.insert(e1.index_u32(), Foo{1})
	set.insert(e2.index_u32(), Foo{2})
	set.insert(e3.index_u32(), Foo{3})
	assert set.get(e0.index_u32()) == none
	assert set.get(e1.index_u32())? == Foo{1}
	assert set.get(e2.index_u32())? == Foo{2}
	assert set.get(e3.index_u32())? == Foo{3}
	assert set.get(e4.index_u32()) == none
	assert set.values() == [Foo{1}, Foo{2}, Foo{3}]
	assert set.remove(e2.index_u32())? == Foo{2}
	assert set.remove(e2.index_u32()) == none
	assert set.get(e0.index_u32()) == none
	assert set.get(e1.index_u32())? == Foo{1}
	assert set.get(e2.index_u32()) == none
	assert set.get(e3.index_u32())? == Foo{3}
	assert set.get(e4.index_u32()) == none
	assert set.remove(e1.index_u32())? == Foo{1}
	assert set.get(e0.index_u32()) == none
	assert set.get(e1.index_u32()) == none
	assert set.get(e2.index_u32()) == none
	assert set.get(e3.index_u32())? == Foo{3}
	assert set.get(e4.index_u32()) == none
	set.insert(e1.index_u32(), Foo{10})
	assert set.get(e1.index_u32())? == Foo{10}
	mut p := set.get_mut(e1.index_u32())?
	unsafe {
		*p = Foo{11}
	}
	assert set.get(e1.index_u32())? == Foo{11}
}

// storage/sparse_set.rs:914
fn test_sparse_sets() {
	mut components := Components{}
	mut sets := SparseSets{}
	id_1 := components.register_component[TestComponent1]()
	id_2 := components.register_component[TestComponent2]()
	assert sets.len() == 0
	assert sets.is_empty()
	sets.get_or_insert(components.info(id_1))
	assert sets.len() == 1
	sets.get_or_insert(components.info(id_2))
	assert sets.len() == 2
	mut shape := sets.sets().map('${it.id}:${it.len()}')
	shape.sort()
	assert shape == ['${id_1}:0', '${id_2}:0']
}

// Component sparse sets keep values, ticks and entity rows consistent
// through swap-removal.
fn test_component_sparse_set_insert_replace_remove() {
	mut components := Components{}
	id := components.register_component[SparseA]()
	mut sets := SparseSets{}
	mut s := sets.get_or_insert(components.info(id))
	for i in u32(0) .. 10 {
		s.insert(eid(i), &SparseA{int(i)}, i)
	}
	s.insert(eid(3), &SparseA{33}, 50)
	row3 := s.dense_row(eid(3))?
	assert s.column().added_tick(row3) == 3
	assert s.column().changed_tick(row3) == 50
	assert s.remove(eid(0))
	assert !s.remove(eid(0))
	assert !s.contains(eid(0))
	assert s.len() == 9
	for i in u32(1) .. 10 {
		want := if i == 3 { 33 } else { int(i) }
		assert unsafe { &SparseA(s.get(eid(i))?) }.v == want
	}
}

// Spike storage_test.v: the same component set reuses its archetype; sparse
// components share the table of their table-only counterpart.
fn test_same_component_set_reuses_archetype() {
	mut components := Components{}
	a := components.register_component[SparseA]()
	b := components.register_component[TableB]()
	mut tables := Tables.new()
	mut archetypes := Archetypes.new()
	assert archetypes.len() == 1
	only_b := archetypes.get_id_or_insert([b], &components, mut tables)
	both := archetypes.get_id_or_insert(sorted_union([a], [b]), &components, mut tables)
	again := archetypes.get_id_or_insert([a, b], &components, mut tables)
	assert both == again
	assert only_b != both
	assert archetypes.get(both).table_id == archetypes.get(only_b).table_id
	assert archetypes.get(both).sparse_components == [a]
	only_a := archetypes.get_id_or_insert([a], &components, mut tables)
	assert archetypes.get(only_a).table_id == table_id_empty
	assert archetypes.get(both).contains(a)
	assert !archetypes.get(only_b).contains(a)
	mut arch := archetypes.get_mut(only_b)
	arch.set_insert_edge(7, both)
	assert archetypes.get(only_b).insert_edge(7)? == both
	assert archetypes.get(only_b).insert_edge(8) == none
}

// Archetype rows swap-remove like table rows.
fn test_archetype_swap_remove() {
	mut archetypes := Archetypes.new()
	mut arch := archetypes.get_mut(archetype_id_empty)
	for i in u32(0) .. 3 {
		arch.allocate(eid(i), i)
	}
	res := arch.swap_remove(0)
	assert res.swapped_entity? == eid(2)
	assert res.table_row == 0
	assert arch.entities()[0].entity == eid(2)
	last := arch.swap_remove(1)
	assert last.swapped_entity == none
	assert arch.len() == 1
}
