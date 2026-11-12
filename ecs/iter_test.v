module ecs

struct A {
mut:
	v int
}

struct B {
mut:
	v int
}

struct TableStored {
	s string
}

@[ecs.SparseSet]
struct SparseStored {
	v u32
}

@[ecs.Bundle]
struct TA {
	t TableStored
	a A
}

@[ecs.Bundle]
struct TAB {
	t TableStored
	a A
	b B
}

@[ecs.Bundle]
struct AB {
	a A
	b B
}

@[ecs.Bundle]
struct ASparse {
	a A
	s SparseStored
}

struct EAT {
	e Entity
	a &A
	t &TableStored
}

struct EA {
	e Entity
	a &A
}

struct QA {
	a &A
}

// Collected gathers results inside `each` closures: V copies captured
// values, so closures capture a reference.
@[heap]
struct Collected {
mut:
	items []string
}

// lib.rs:455 (Rust's `for_each` is `each`)
fn test_query_all_for_each() {
	mut world := World.new()
	e := world.spawn(TA{TableStored{'abc'}, A{123}})
	f := world.spawn(TA{TableStored{'def'}, A{456}})
	mut results := &Collected{}
	world.query[EAT]().each(world, fn [mut results] (mut it EAT) {
		results.items << '${it.e} ${it.a.v} ${it.t.s}'
	})
	assert results.items == ['${e} 123 abc', '${f} 456 def']
}

// lib.rs:503
fn test_query_single_component_for_each() {
	mut world := World.new()
	e := world.spawn(TA{TableStored{'abc'}, A{123}})
	f := world.spawn(TAB{TableStored{'def'}, A{456}, B{1}})
	mut results := &Collected{}
	world.query[EA]().each(world, fn [mut results] (mut it EA) {
		results.items << '${it.e} ${it.a.v}'
	})
	assert '${e} 123' in results.items
	assert '${f} 456' in results.items
}

struct AWithB {
	a  &A
	wb With[B]
}

// lib.rs:595
fn test_query_filter_with_for_each() {
	mut world := World.new()
	world.spawn(AB{A{123}, B{1}})
	world.spawn(A{456})
	mut results := &Collected{}
	world.query[AWithB]().each(world, fn [mut results] (mut it AWithB) {
		results.items << '${it.a.v}'
	})
	assert results.items == ['123']
}

struct AWithSparse {
	a  &A
	ws With[SparseStored]
}

// lib.rs:623
fn test_query_filter_with_sparse_for_each() {
	mut world := World.new()
	world.spawn(ASparse{A{123}, SparseStored{321}})
	world.spawn(A{456})
	mut results := &Collected{}
	world.query[AWithSparse]().each(world, fn [mut results] (mut it AWithSparse) {
		results.items << '${it.a.v}'
	})
	assert results.items == ['123']
}

// lib.rs:1567. Bevy panics when the query is used with another world; this
// checks the same error without the panic.
fn test_multiple_worlds_same_query_for_each() {
	mut world_a := World.new()
	world_b := World.new()
	query := world_a.query[QA]()
	query.each(world_a, fn (mut _ QA) {})
	query.plan.try_check_world(world_b) or { return }
	assert false
}

struct C32 {
mut:
	v int
}

struct DBool {
	v bool
}

@[ecs.Bundle]
struct CD {
	c C32
	d DBool
}

struct QCD {
	c &C32
	d &DBool
}

struct QC {
	c &C32
}

struct QCMut {
mut:
	c &C32
}

struct QCWithoutD {
	c &C32
	n Without[DBool]
}

// query/fetch.rs:4570 (Bevy's `contiguous_iter` is `chunks`)
fn test_contiguous_query_data() {
	mut world := World.new()
	world.spawn(CD{C32{0}, DBool{true}})
	world.spawn(CD{C32{1}, DBool{false}})
	world.spawn(C32{2})
	mut iter := world.query[QCD]().chunks(world)!
	c := iter.next()?
	assert c.column[C32]() == [C32{0}, C32{1}]
	assert c.column[DBool]() == [DBool{true}, DBool{false}]
	assert iter.next() == none
	mut present := []bool{len: 3}
	mut len := 0
	mut it2 := world.query[QC]().chunks(world)!
	for _ in 0 .. 2 {
		ch := it2.next()?
		for v in ch.column[C32]() {
			present[v.v] = true
			len++
		}
	}
	assert it2.next() == none
	assert len == 3
	assert present == [true, true, true]
	qm := world.query[QCMut]()
	mut it3 := qm.chunks_mut(mut world)!
	for _ in 0 .. 2 {
		ch := it3.next()?
		mut col := ch.column[C32]()
		for i in 0 .. ch.len {
			col[i].v *= 2
		}
	}
	assert it3.next() == none
	mut present6 := []bool{len: 6}
	len = 0
	mut it4 := qm.chunks(world)!
	for _ in 0 .. 2 {
		ch := it4.next()?
		for v in ch.column[C32]() {
			present6[v.v] = true
			len++
		}
	}
	assert present6 == [true, false, true, false, true, false]
	assert len == 3
	mut it5 := world.query[QCWithoutD]().chunks(world)!
	assert it5.next()?.column[C32]() == [C32{4}]
	assert it5.next() == none
}

@[ecs.SparseSet]
struct S32 {
	v int
}

struct QSMut {
mut:
	s &S32
}

// query/fetch.rs:4633
fn test_sparse_set_contiguous_query() {
	mut world := World.new()
	world.spawn(S32{0})
	world.query[QSMut]().chunks_mut(mut world) or {
		assert err.msg().contains('non-dense')
		return
	}
	assert false
}

struct D32 {
	v int
}

@[ecs.Bundle]
struct CD32 {
	c C32
	d D32
}

struct OptCD {
	c ?&C32
	d &D32
}

// query/fetch.rs:4686
fn test_option_contiguous_test() {
	mut world := World.new()
	world.spawn(CD32{C32{0}, D32{1}})
	world.spawn(D32{2})
	world.spawn(C32{3})
	mut present := []bool{len: 3}
	mut it := world.query[OptCD]().chunks(world)!
	for {
		ch := it.next() or { break }
		cs := ch.column[C32]()
		ds := ch.column[D32]()
		for i in 0 .. ds.len {
			if i < cs.len {
				assert !present[cs[i].v]
				present[cs[i].v] = true
			}
			assert !present[ds[i].v]
			present[ds[i].v] = true
		}
	}
	assert present == [true, true, true]
}

struct AF {
	v f32
}

@[ecs.SparseSet]
struct SparseU {
	v u32
}

@[ecs.Bundle]
struct AFSparse {
	a AF
	s SparseU
}

struct QAFSparse {
	a &AF
	s &SparseU
}

// query/iter.rs:3475 (Bevy inspects its cursor's buffers; here, the cursor
// has loaded no rows before the first `next` and has them after)
fn test_query_iter_cursor_state_non_empty_after_next() {
	mut world := World.new()
	world.spawn(AFSparse{AF{0}, SparseU{11}})
	world.spawn(AFSparse{AF{1.1}, SparseU{22}})
	world.spawn(AFSparse{AF{2.22}, SparseU{33}})
	mut it := world.query[QAFSparse]().iter(world)
	assert it.cold.len == 0
	it.next()?
	assert it.cold.len == 3
	assert it.cold.row == 0
}

struct AOrB {
	a With[A]
	b With[B]
}

struct NotA {
	n Without[A]
}

struct NestedOr {
	o  Or[AOrB]
	na Or[NotAOrB]
}

struct NotAOrB {
	na Without[A]
	b  With[B]
}

struct QOrAB {
	e Entity
	o Or[AOrB]
}

struct QNestedOr {
	e Entity
	o Or[AOrB]
	p Or[NotAOrB]
}

// query/mod.rs:162 (adapted: Bevy checks `size_hint` and combinations;
// here, `count` agrees with the items yielded for nested `Or` filters)
fn test_query_filtered_exactsizeiterator_len() {
	mut world := World.new()
	for _ in 0 .. 6 {
		world.spawn(A{0})
	}
	for _ in 0 .. 4 {
		world.spawn(B{0})
	}
	for _ in 0 .. 3 {
		world.spawn(AB{A{0}, B{0}})
	}
	world.spawn_empty()
	qs := world.query[QOrAB]()
	assert qs.count(world) == 13
	assert qs.iter(world).collect().len == 13
	nested := world.query[QNestedOr]()
	// (A or B) and (not A or B) = B
	assert nested.count(world) == 7
	assert nested.iter(world).collect().len == 7
}

struct EWithA {
	e Entity
	w With[A]
}

struct QAB {
	a &A
	b &B
}

struct QBMut {
mut:
	b &B
}

struct OptAB {
	a ?&A
	b &B
}

// query/mod.rs:715 (Bevy runs these as systems; here, queries bound to the
// world)
fn test_many_entities() {
	mut world := World.new()
	world.spawn(AB{A{0}, B{0}})
	world.spawn(AB{A{0}, B{0}})
	world.spawn(A{0})
	world.spawn(B{0})
	has_a := world.query[EWithA]().iter(world).collect().map(it.e)
	has_a_and_b := world.query[QAB]()
	assert has_a_and_b.iter_many(world, has_a).matched().len == 2
	assert has_a_and_b.iter_many(world, has_a).count() == 3
	mut b_query := world.query[QBMut]().query(world)
	for item in b_query.iter_many_mut(has_a).matched() {
		mut b := item.b
		b.v = 1
	}
	for item in world.query[OptAB]().iter(world) {
		if _ := item.a {
			assert item.b.v == 1
		} else {
			assert item.b.v == 0
		}
	}
}

struct PosVel {
	vel &B
mut:
	pos &A
}

// Spike iter_test.v: the three tiers give identical results across two
// tables.
fn test_three_tiers_give_identical_results() {
	mut world := World.new()
	for i in 0 .. 10 {
		world.spawn(AB{A{i}, B{1}})
	}
	for i in 0 .. 5 {
		world.spawn(TAB{TableStored{'x'}, A{100 + i}, B{2}})
	}
	qs := world.query[PosVel]()
	for mut m in qs.iter_mut(mut world) {
		m.pos.v += m.vel.v
	}
	qs.each_mut(mut world, fn (mut m PosVel) {
		m.pos.v += m.vel.v
	})
	mut chunks := qs.chunks_mut(mut world)!
	for {
		ch := chunks.next() or { break }
		mut pos := ch.column[A]()
		vel := ch.column[B]()
		for i in 0 .. ch.len {
			pos[i].v += vel[i].v
		}
	}
	mut got := world.query[QA]().iter(world).collect().map(it.a.v)
	got.sort()
	mut want := []int{len: 10, init: index + 3}
	want << []int{len: 5, init: 106 + index}
	assert got == want
}

// Spike iter_test.v: captures are copies; capture a reference.
fn test_each_captures_are_copies_use_a_reference() {
	mut world := World.new()
	world.spawn(A{1})
	world.spawn(A{2})
	mut count := 0
	world.query[QA]().each(world, fn [mut count] (mut _ QA) {
		count++
	})
	assert count == 0
	mut c := &Collected{}
	world.query[QA]().each(world, fn [mut c] (mut it QA) {
		c.items << '${it.a.v}'
	})
	assert c.items.len == 2
}

struct ChangedA {
	a  &A
	ch Changed[A]
}

// Spike iter_test.v: chunks reject row filters.
fn test_chunks_reject_row_filters() {
	mut world := World.new()
	world.spawn(A{1})
	world.query[ChangedA]().chunks(world) or {
		assert err.msg().contains('single rows')
		return
	}
	assert false
}

// Spike iter_test.v: a chunk's column of a component its table lacks is
// empty.
fn test_chunk_column_of_missing_component_is_empty() {
	mut world := World.new()
	world.spawn(A{1})
	mut it := world.query[QA]().chunks(world)!
	ch := it.next()?
	assert ch.column[B]().len == 0
	assert ch.column[A]().len == 1
}

// Spike iter_test.v: `each` and `chunks_mut` mark every row of plain `mut:`
// fields; `iter` never marks.
fn test_each_and_chunks_mut_mark_every_row() {
	mut world := World.new()
	for i in 0 .. 4 {
		world.spawn(AB{A{i}, B{1}})
	}
	qs := world.query[PosVel]()
	id := world.component_id[A]()?
	world.change_tick = 7
	for _ in qs.iter(world) {
	}
	for ae in world.archetypes().get(world.location(world.query[EA]().iter(world).collect()[0].e)!.archetype_id).entities() {
		assert world.ticks_by_id(ae.entity, id)?.changed == 1
	}
	qs.each_mut(mut world, fn (mut _ PosVel) {})
	for it in world.query[EA]().iter(world) {
		assert world.ticks_by_id(it.e, id)?.changed == 7
	}
	world.change_tick = 9
	mut chunks := qs.chunks_mut(mut world)!
	for {
		chunks.next() or { break }
	}
	for it in world.query[EA]().iter(world) {
		assert world.ticks_by_id(it.e, id)?.changed == 9
	}
}
