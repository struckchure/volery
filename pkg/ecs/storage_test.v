module ecs

struct W {
	v u32
}

@[ecs.SparseSet]
struct Sparse {
	v int
}

@[ecs.Immutable]
struct Frozen {
	v int
}

struct Named {
	name string
	tags []string
}

struct Zst {}

// storage/table/mod.rs:871
fn test_only_one_empty_table() {
	components := Components{}
	mut tables := Tables.new()
	id := tables.get_id_or_insert([]ComponentId{}, &components)
	assert id == table_id_empty
	assert tables.len() == 1
}

// storage/table/mod.rs:883
fn test_table() {
	mut components := Components{}
	cid := components.register_component[W]()
	mut tables := Tables.new()
	tid := tables.get_id_or_insert([cid], &components)
	mut table := tables.get_mut(tid)
	for i in u32(0) .. 200 {
		e := Entity.from_index(EntityIndex.from_raw_u32(i) or { panic('index') })
		row := table.allocate(e)
		value := W{row}
		table.columns[0].initialize(row, &value, 0)
	}
	assert table.entity_capacity() == 256
	assert table.entity_count() == 200
	for i in u32(0) .. 200 {
		assert unsafe { &W(table.columns[0].ptr(i)) }.v == i
	}
}

// Spike storage_test.v: ids are dense and stable; registration is idempotent.
fn test_component_ids_are_dense_and_stable() {
	mut c := Components{}
	a := c.register_component[W]()
	b := c.register_component[Named]()
	assert a == 0
	assert b == 1
	assert c.register_component[W]() == a
	assert c.component_id[Named]() or { 99 } == b
	assert c.component_id[Zst]() == none
	assert c.len() == 2
}

// Spike storage_test.v: the descriptor comes from comptime.
fn test_descriptor_from_comptime() {
	mut c := Components{}
	w := c.info(c.register_component[W]())
	assert w.name == 'ecs.W'
	assert w.size == 4
	assert !w.scanned
	assert w.storage == .table
	assert !w.immutable
	named := c.info(c.register_component[Named]())
	assert named.scanned
	sparse := c.info(c.register_component[Sparse]())
	assert sparse.storage == .sparse_set
	frozen := c.info(c.register_component[Frozen]())
	assert frozen.immutable
	zst := c.info(c.register_component[Zst]())
	assert zst.size == 0
}

// Spike storage_test.v: columns grow past their first capacity, keeping
// values and ticks; swap_remove reports the entity that moved.
fn test_columns_grow_and_swap_remove() {
	mut c := Components{}
	cid := c.register_component[W]()
	mut tables := Tables.new()
	mut t := tables.get_mut(tables.get_id_or_insert([cid], &c))
	for i in u32(0) .. 1000 {
		row := t.allocate(Entity.from_raw_u32(i) or { panic('index') })
		t.columns[0].initialize(row, &W{i * 2}, i)
	}
	assert t.entity_capacity() == 1024
	moved := t.swap_remove(10) or { panic('expected a moved entity') }
	assert moved.index_u32() == 999
	assert unsafe { &W(t.columns[0].ptr(10)) }.v == 1998
	assert t.columns[0].added_tick(10) == 999
	assert t.entity_count() == 999
	assert t.swap_remove(998) == none
}

// Spike storage_test.v: components holding references live in scanned
// memory and survive collections.
fn test_reference_components_survive_gc() {
	mut c := Components{}
	cid := c.register_component[Named]()
	mut tables := Tables.new()
	mut t := tables.get_mut(tables.get_id_or_insert([cid], &c))
	for i in u32(0) .. 300 {
		row := t.allocate(Entity.from_raw_u32(i) or { panic('index') })
		v := Named{
			name: 'entity ${i}'
			tags: ['t${i}', 'u${i}']
		}
		t.columns[0].initialize(row, &v, 0)
		if i % 50 == 0 {
			gc_collect()
		}
	}
	gc_collect()
	for i in u32(0) .. 300 {
		v := unsafe { &Named(t.columns[0].ptr(i)) }
		assert v.name == 'entity ${i}'
		assert v.tags == ['t${i}', 'u${i}']
	}
}

// Moving a row copies shared columns and ticks and drops the rest.
fn test_move_row_between_tables() {
	mut c := Components{}
	w := c.register_component[W]()
	n := c.register_component[Named]()
	mut tables := Tables.new()
	a := tables.get_id_or_insert([w], &c)
	b := tables.get_id_or_insert([w, n], &c)
	mut ta, mut tb := tables.two_mut(a, b)
	e0 := Entity.from_raw_u32(0) or { panic('index') }
	e1 := Entity.from_raw_u32(1) or { panic('index') }
	ta.columns[0].initialize(ta.allocate(e0), &W{7}, 3)
	ta.columns[0].initialize(ta.allocate(e1), &W{8}, 4)
	res := ta.move_to(0, mut tb)
	assert res.new_row == 0
	assert res.has_swapped
	assert res.swapped_in == e1
	assert unsafe { &W(tb.columns[tb.column_index(w)].ptr(0)) }.v == 7
	assert tb.columns[tb.column_index(w)].added_tick(0) == 3
	assert ta.entity_count() == 1
}
