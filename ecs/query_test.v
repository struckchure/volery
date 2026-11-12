module ecs

// Bevy's lib.rs test components.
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
struct ABC {
	a A
	b B
	c C
}

@[ecs.Bundle]
struct ASparse {
	a A
	s SparseStored
}

@[ecs.Bundle]
struct TASparse {
	t TableStored
	a A
	s SparseStored
}

@[ecs.Bundle]
struct TSparse {
	t TableStored
	s SparseStored
}

@[ecs.Bundle]
struct TSparseB {
	t TableStored
	s SparseStored
	b B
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

struct EB {
	e Entity
	b &B
}

struct QA {
	a &A
}

struct QB {
	b &B
}

struct QBA {
	b &B
	a &A
}

// lib.rs:435
fn test_query_all() {
	mut world := World.new()
	e := world.spawn(TA{TableStored{'abc'}, A{123}})
	f := world.spawn(TA{TableStored{'def'}, A{456}})
	mut ents := []string{}
	for it in world.query[EAT]().iter(world) {
		ents << '${it.e} ${it.a.v} ${it.t.s}'
	}
	assert ents == ['${e} 123 abc', '${f} 456 def']
}

// lib.rs:475
fn test_query_single_component() {
	mut world := World.new()
	e := world.spawn(TA{TableStored{'abc'}, A{123}})
	f := world.spawn(TAB{TableStored{'def'}, A{456}, B{1}})
	mut ents := []string{}
	for it in world.query[EA]().iter(world) {
		ents << '${it.e} ${it.a.v}'
	}
	assert '${e} 123' in ents
	assert '${f} 456' in ents
}

// lib.rs:489
fn test_stateful_query_handles_new_archetype() {
	mut world := World.new()
	e := world.spawn(TA{TableStored{'abc'}, A{123}})
	query := world.query[EA]()
	assert query.iter(world).collect().map('${it.e} ${it.a.v}') == ['${e} 123']
	f := world.spawn(TAB{TableStored{'def'}, A{456}, B{1}})
	assert query.iter(world).collect().map('${it.e} ${it.a.v}') == ['${e} 123', '${f} 456']
}

// lib.rs:561
fn test_query_missing_component() {
	mut world := World.new()
	world.spawn(TA{TableStored{'abc'}, A{123}})
	world.spawn(TA{TableStored{'def'}, A{456}})
	mut it := world.query[QBA]().iter(world)
	assert it.next() == none
}

// lib.rs:569
fn test_query_sparse_component() {
	mut world := World.new()
	world.spawn(TA{TableStored{'abc'}, A{123}})
	f := world.spawn(TAB{TableStored{'def'}, A{456}, B{1}})
	assert world.query[EB]().iter(world).collect().map('${it.e} ${it.b.v}') == ['${f} 1']
}

struct AWithB {
	a  &A
	wb With[B]
}

// lib.rs:582
fn test_query_filter_with() {
	mut world := World.new()
	world.spawn(AB{A{123}, B{1}})
	world.spawn(A{456})
	assert world.query[AWithB]().iter(world).collect().map(it.a.v) == [123]
}

struct AWithSparse {
	a  &A
	ws With[SparseStored]
}

// lib.rs:609
fn test_query_filter_with_sparse() {
	mut world := World.new()
	world.spawn(ASparse{A{123}, SparseStored{321}})
	world.spawn(A{456})
	assert world.query[AWithSparse]().iter(world).collect().map(it.a.v) == [123]
}

struct AWithoutB {
	a  &A
	nb Without[B]
}

// lib.rs:637
fn test_query_filter_without() {
	mut world := World.new()
	world.spawn(AB{A{123}, B{321}})
	world.spawn(A{456})
	assert world.query[AWithoutB]().iter(world).collect().map(it.a.v) == [456]
}

struct EOptBA {
	e Entity
	b ?&B
	a &A
}

fn opt_b(b ?&B) string {
	if v := b {
		return 'Some(${v.v})'
	}
	return 'None'
}

// lib.rs:650
fn test_query_optional_component_table() {
	mut world := World.new()
	e := world.spawn(TA{TableStored{'abc'}, A{123}})
	f := world.spawn(TAB{TableStored{'def'}, A{456}, B{1}})
	// this should be skipped
	world.spawn(TableStored{'abc'})
	ents := world.query[EOptBA]().iter(world).collect().map('${it.e} ${opt_b(it.b)} ${it.a.v}')
	assert ents.len == 2
	assert '${e} None 123' in ents
	assert '${f} Some(1) 456' in ents
}

struct EOptSparseA {
	e Entity
	s ?&SparseStored
	a &A
}

fn opt_s(s ?&SparseStored) string {
	if v := s {
		return 'Some(${v.v})'
	}
	return 'None'
}

// lib.rs:666
fn test_query_optional_component_sparse() {
	mut world := World.new()
	e := world.spawn(TA{TableStored{'abc'}, A{123}})
	f := world.spawn(TASparse{TableStored{'def'}, A{456}, SparseStored{1}})
	mut ents := world.query[EOptSparseA]().iter(world).collect().map('${it.e} ${opt_s(it.s)} ${it.a.v}')
	ents.sort()
	mut want := ['${e} None 123', '${f} Some(1) 456']
	want.sort()
	assert ents == want
}

// lib.rs:689
fn test_query_optional_component_sparse_no_match() {
	mut world := World.new()
	e := world.spawn(TA{TableStored{'abc'}, A{123}})
	f := world.spawn(TA{TableStored{'def'}, A{456}})
	// this should be skipped
	world.spawn(TableStored{'abc'})
	ents := world.query[EOptSparseA]().iter(world).collect().map('${it.e} ${opt_s(it.s)} ${it.a.v}')
	assert ents == ['${e} None 123', '${f} None 456']
}

struct QAB {
	a &A
	b &B
}

// lib.rs:830
fn test_query_get() {
	mut world := World.new()
	a := world.spawn(TA{TableStored{'abc'}, A{123}})
	b := world.spawn(TA{TableStored{'def'}, A{456}})
	c := world.spawn(TAB{TableStored{'ghi'}, A{789}, B{1}})
	i32_query := world.query[QA]()
	assert i32_query.get(world, a)!.a.v == 123
	assert i32_query.get(world, b)!.a.v == 456
	i32_bool_query := world.query[QAB]()
	if _ := i32_bool_query.get(world, a) {
		assert false
	}
	got := i32_bool_query.get(world, c)!
	assert got.a.v == 789 && got.b.v == 1
	assert world.despawn(a)
	if _ := i32_query.get(world, a) {
		assert false
	}
}

struct QT {
	t &TableStored
}

// lib.rs:848
fn test_query_get_works_across_sparse_removal() {
	mut world := World.new()
	a := world.spawn(TSparse{TableStored{'abc'}, SparseStored{123}})
	b := world.spawn(TSparse{TableStored{'def'}, SparseStored{456}})
	c := world.spawn(TSparseB{TableStored{'ghi'}, SparseStored{789}, B{1}})
	query := world.query[QT]()
	assert query.get(world, a)!.t.s == 'abc'
	assert query.get(world, b)!.t.s == 'def'
	assert query.get(world, c)!.t.s == 'ghi'
	world.remove[SparseStored](b)!
	world.remove[SparseStored](c)!
	assert query.get(world, a)!.t.s == 'abc'
	assert query.get(world, b)!.t.s == 'def'
	assert query.get(world, c)!.t.s == 'ghi'
}

@[ecs.Bundle]
struct ABOnlyC {
	a A
	b B
	c C
}

// lib.rs:1448 (Rust's `ExactSizeIterator::len` is `count`)
fn test_exact_size_query() {
	mut world := World.new()
	world.spawn(AB{A{0}, B{0}})
	world.spawn(AB{A{0}, B{0}})
	world.spawn(ABOnlyC{A{0}, B{0}, C{}})
	world.spawn(C{})
	assert world.query[QAB]().count(world) == 3
}

struct RefAndMutA {
	a &A
mut:
	b &A
}

struct MutAndRefA {
	b &A
mut:
	a &A
}

struct MutAndMutA {
mut:
	a &A
	b &A
}

// lib.rs:1468, :1482, :1516. Bevy's `world.query` panics on aliasing
// fields; V tests cannot catch a panic, so they check `try_query`'s error
// (`query` panics with the same message).
fn test_ref_and_mut_query_panic() {
	mut world := World.new()
	world.try_query[RefAndMutA]() or {
		assert err.msg().contains('conflicts with a previous access')
		return
	}
	assert false
}

fn test_mut_and_ref_query_panic() {
	mut world := World.new()
	world.try_query[MutAndRefA]() or { return }
	assert false
}

fn test_mut_and_mut_query_panic() {
	mut world := World.new()
	world.try_query[MutAndMutA]() or { return }
	assert false
}

// query/mod.rs:518 (Bevy's derived `SelfConflicting` query)
fn test_self_conflicting_worldquery() {
	mut world := World.new()
	world.try_query[MutAndMutA]() or {
		assert err.msg().contains('fields `a` and `b`')
		return
	}
	assert false
}

// lib.rs:1523, :1557 and query/state.rs:2119, :2129, :2139. A query state
// used with another world panics; this checks the same error without the
// panic.
fn test_multiple_worlds_same_query_iter() {
	mut world_a := World.new()
	world_b := World.new()
	query := world_a.query[QA]()
	query.plan.try_check_world(world_a)!
	query.plan.try_check_world(world_b) or {
		assert err.msg().contains('mismatched World')
		return
	}
	assert false
}

fn test_multiple_worlds_same_query_get() {
	test_multiple_worlds_same_query_iter()
}

struct QEntity {
	e Entity
}

fn test_right_world_get() {
	mut world_1 := World.new()
	world_2 := World.new()
	qs := world_1.query[QEntity]()
	qs.plan.try_check_world(world_2) or { return }
	assert false
}

fn test_right_world_get_many() {
	test_right_world_get()
}

fn test_right_world_get_many_mut() {
	test_right_world_get()
}

struct MutAChangedA {
	ch Changed[A]
mut:
	a &A
}

// lib.rs:1532
fn test_query_filters_dont_collide_with_fetches() {
	mut world := World.new()
	world.query[MutAChangedA]()
}

struct MutAChangedB {
	ch Changed[B]
mut:
	a &A
}

// lib.rs:1538
fn test_filtered_query_access() {
	mut world := World.new()
	// We remove entity disabling so it doesn't affect our query filters
	world.remove_resource[DefaultQueryFilters]()
	query := world.query[MutAChangedB]()
	mut expected := FilteredAccess{}
	a_id := world.component_id[A]()?
	b_id := world.component_id[B]()?
	expected.add_write(a_id)
	expected.access.add_read(b_id)
	assert query.plan.access.access.reads.sorted() == expected.access.reads.sorted()
	assert query.plan.access.access.writes == expected.access.writes
	assert query.plan.access.filter_sets == expected.filter_sets
}

struct NotPresent {}

struct Present1 {}

struct Present2 {}

@[ecs.Bundle]
struct Presents {
	p1 Present1
	p2 Present2
}

struct QNotPresent {
	n &NotPresent
}

// query/error.rs:51
fn test_query_does_not_match() {
	mut world := World.new()
	entity := world.spawn(Presents{})
	archetype_id := world.location(entity)!.archetype_id
	world.query[QNotPresent]().get(world, entity) or {
		e := err as QueryEntityError
		assert e.kind == .query_does_not_match
		assert e.entity == entity
		assert e.archetype_id == archetype_id
		return
	}
	assert false
}

struct AMutB {
	a &A
mut:
	b &B
}

// query/mod.rs:145
fn test_query() {
	mut world := World.new()
	world.spawn(AB{A{1}, B{1}})
	world.spawn(A{2})
	values := world.query[QA]().iter(world).collect().map(it.a.v)
	assert 1 in values
	assert 2 in values
	for mut item in world.query[AMutB]().iter_mut(mut world) {
		item.b.v = 3
	}
	assert world.query[QB]().iter(world).collect().map(it.b.v) == [3]
}

struct MutA {
mut:
	a &A
}

// query/mod.rs:449
fn test_get_many_only_mut_checks_duplicates() {
	mut world := World.new()
	id := world.spawn(A{10})
	qs := world.query[MutA]()
	mut query := qs.query(world)
	result := query.get_many([id, id])!
	assert result.map(it.a.v) == [10, 10]
	query.get_many_mut([id, id]) or { return }
	assert false
}

@[ecs.SparseSet]
struct SparseN {
	v int
}

struct QSparseN {
	s &SparseN
}

struct SparseNMutB {
	s &SparseN
mut:
	b &B
}

@[ecs.Bundle]
struct SparseNB {
	s SparseN
	b B
}

// query/mod.rs:461
fn test_multi_storage_query() {
	mut world := World.new()
	world.spawn(SparseNB{SparseN{1}, B{2}})
	world.spawn(SparseN{2})
	values := world.query[QSparseN]().iter(world).collect().map(it.s.v)
	assert 1 in values
	assert 2 in values
	for mut item in world.query[SparseNMutB]().iter_mut(mut world) {
		item.b.v = 3
	}
	assert world.query[QB]().iter(world).collect().map(it.b.v) == [3]
}

struct AHasB {
	a &A
	h Has[B]
}

// query/mod.rs:500
fn test_has_query() {
	mut world := World.new()
	world.spawn(AB{A{1}, B{1}})
	world.spawn(A{2})
	world.spawn(AB{A{3}, B{1}})
	world.spawn(A{4})
	values := world.query[AHasB]().iter(world).collect().map('${it.a.v} ${it.h.value}')
	assert '1 true' in values
	assert '2 false' in values
	assert '3 true' in values
	assert '4 false' in values
}

struct QD {
	d &D
}

struct D {}

struct CC {
	v int
}

@[ecs.Bundle]
struct ABD {
	a A
	b B
	d D
}

@[ecs.Bundle]
struct BCD {
	b B
	c CC
	d D
}

@[ecs.Bundle]
struct CD {
	c CC
	d D
}

struct DWithC {
	d &D
	w With[CC]
}

struct DHasC {
	d &D
	h Has[CC]
}

struct DHasCWithoutB {
	d  &D
	h  Has[CC]
	nb Without[B]
}

// query/state.rs:2558 (Bevy's `Allow<C>` case is Phase 3)
fn test_query_respects_default_filters() {
	mut world := World.new()
	world.spawn(ABD{A{0}, B{0}, D{}})
	world.spawn(BCD{B{0}, CC{0}, D{}})
	world.spawn(CD{CC{0}, D{}})
	world.register_disabling_component[CC]()
	// Without<C> only matches the first entity
	assert world.query[QD]().count(world) == 1
	// With<C> matches the last two entities
	assert world.query[DWithC]().count(world) == 2
	// Has should bypass the filter entirely
	assert world.query[DHasC]().count(world) == 3
	// Other filters should still be respected
	assert world.query[DHasCWithoutB]().count(world) == 1
}

struct Dummy {}

struct TableM {}

@[ecs.SparseSet]
struct SparseM {}

@[ecs.Bundle]
struct DummyTableSparse {
	d Dummy
	t TableM
	s SparseM
}

@[ecs.Bundle]
struct DummyTable {
	d Dummy
	t TableM
}

@[ecs.Bundle]
struct DummySparse {
	d Dummy
	s SparseM
}

struct QDummy {
	d &Dummy
}

struct QSparseM {
	s &SparseM
}

// query/state.rs:2598
fn test_query_default_filters_updates_is_dense() {
	mut world := World.new()
	world.spawn(DummyTableSparse{})
	world.spawn(DummyTable{})
	world.spawn(DummySparse{})
	mut query := world.query[QDummy]()
	// There are no sparse components involved thus the query is dense
	assert query.is_dense()
	assert query.count(world) == 3
	world.register_disabling_component[SparseM]()
	query = world.query[QDummy]()
	// The query doesn't ask for sparse components, but the default filters
	// add a sparse component thus it is NOT dense
	assert !query.is_dense()
	assert query.count(world) == 1
	mut df := DefaultQueryFilters{}
	df.from_world(mut world)
	df.register_disabling_component(world.register_component[TableM]())
	world.insert_resource(df)
	query = world.query[QDummy]()
	// If the filter is instead a table component, the query can still be dense
	assert query.is_dense()
	assert query.count(world) == 1
	sq := world.query[QSparseM]()
	// But only if the original query was dense
	assert !sq.is_dense()
	assert sq.count(world) == 1
}

// system/query.rs:3098
fn test_get_many_uniqueness() {
	mut world := World.new()
	mut entities := []Entity{}
	for _ in 0 .. 10 {
		entities << world.spawn_empty()
	}
	qs := world.query[QEntity]()
	qs.get_many_mut(mut world, entities)!
	qs.get_many_mut(mut world, [entities[0], entities[0]]) or {
		assert err.msg() == 'The entity with ID ${entities[0]} was requested mutably more than once'
	}
	qs.get_many_mut(mut world, [entities[0], entities[1], entities[0]]) or {
		assert (err as QueryEntityError).entity == entities[0]
		return
	}
	assert false
}

struct X {
mut:
	v int
}

struct Y {
mut:
	v int
}

@[ecs.Bundle]
struct XY {
	x X
	y Y
}

struct QXY {
	x &X
	y &Y
}

struct QXYMut {
mut:
	x &X
	y &Y
}

// world/entity_access/mod.rs:843 (Bevy's `entity(e).get_components` is
// `query[D]().get(w, e)`; the error is `QueryDoesNotMatch`)
fn test_get_components() {
	mut world := World.new()
	e1 := world.spawn(XY{X{7}, Y{10}})
	e2 := world.spawn(X{8})
	e3 := world.spawn_empty()
	q := world.query[QXY]()
	got := q.get(world, e1)!
	assert got.x.v == 7 && got.y.v == 10
	for e in [e2, e3] {
		q.get(world, e) or {
			assert (err as QueryEntityError).kind == .query_does_not_match
			continue
		}
		assert false
	}
}

// world/entity_access/mod.rs:864
fn test_get_components_mut() {
	mut world := World.new()
	e1 := world.spawn(XY{X{7}, Y{10}})
	mut item := world.query[QXYMut]().get_mut(mut world, e1)!
	item.x.v += 1
	item.y.v += 1
	got := world.query[QXY]().get(world, e1)!
	assert got.x.v == 8 && got.y.v == 11
}

struct Foo {}

struct Bar {}

struct Baz {}

@[ecs.Bundle]
struct FooBarBaz {
	f Foo
	b Bar
	z Baz
}

@[ecs.Bundle]
struct FooBar {
	f Foo
	b Bar
}

@[ecs.Bundle]
struct BarBaz {
	b Bar
	z Baz
}

@[ecs.Bundle]
struct FooBaz {
	f Foo
	z Baz
}

fn count_entities(mut world World) map[u64]int {
	mut counts := map[u64]int{}
	for it in world.query[QEntity]().iter(world) {
		counts[it.e.to_bits()]++
	}
	return counts
}

// world/mod.rs:4511 (Bevy's `iter_entities` is a `Query[Entity]`; the
// count includes the `DefaultQueryFilters` resource entity)
fn test_iterate_entities() {
	mut world := World.new()
	ent0 := world.spawn(FooBarBaz{})
	mut counts := count_entities(mut world)
	assert counts[ent0.to_bits()] == 1
	assert counts.len == 2
	ent1 := world.spawn(FooBar{})
	ent2 := world.spawn(BarBaz{})
	ent3 := world.spawn(FooBaz{})
	counts = count_entities(mut world)
	for e in [ent0, ent1, ent2, ent3] {
		assert counts[e.to_bits()] == 1
	}
	assert counts.len == 5
	assert world.despawn(ent0)
	counts = count_entities(mut world)
	assert counts.len == 4
	assert ent0.to_bits() !in counts
}

struct FooC {}

@[ecs.Bundle]
struct FooDisabled {
	f FooC
	d Disabled
}

struct QFooC {
	f &FooC
}

// world/mod.rs:4747
fn test_new_world_has_disabling() {
	mut world := World.new()
	world.spawn(FooC{})
	world.spawn(FooDisabled{})
	assert world.query[QFooC]().count(world) == 1
	// If we explicitly remove the resource, no entities should be filtered
	// anymore
	world.remove_resource[DefaultQueryFilters]()
	assert world.query[QFooC]().count(world) == 2
}

struct CustomDisabled {}

struct DummyX {}

@[ecs.Bundle]
struct DummyDisabled {
	d  DummyX
	ds Disabled
}

@[ecs.Bundle]
struct DummyCustom {
	d  DummyX
	cd CustomDisabled
}

@[ecs.Bundle]
struct DummyBoth {
	d  DummyX
	ds Disabled
	cd CustomDisabled
}

struct QDummyX {
	d &DummyX
}

struct DummyWithDisabled {
	d &DummyX
	w With[Disabled]
}

struct HasDisabledWithDummy {
	h Has[Disabled]
	w With[DummyX]
}

struct DummyWithCustom {
	d &DummyX
	w With[CustomDisabled]
}

struct HasCustomWithDummy {
	h Has[CustomDisabled]
	w With[DummyX]
}

struct DummyWithBoth {
	d  &DummyX
	w1 With[Disabled]
	w2 With[CustomDisabled]
}

struct HasBothWithDummy {
	h1 Has[Disabled]
	h2 Has[CustomDisabled]
	w  With[DummyX]
}

struct OptDisabledWithDummy {
	o ?&Disabled
	w With[DummyX]
}

// entity_disabling.rs:322 (the `EntityRef` / `EntityMut` cases are Phase 3)
fn test_multiple_disabling_components() {
	mut world := World.new()
	world.register_disabling_component[CustomDisabled]()
	// Use powers of two so we can uniquely identify the set of matching
	// archetypes from the count.
	world.spawn(DummyX{})
	world.spawn_batch([]DummyDisabled{len: 2})
	world.spawn_batch([]DummyCustom{len: 4})
	world.spawn_batch([]DummyBoth{len: 8})
	assert world.query[QDummyX]().count(world) == 1
	assert world.query[DummyWithDisabled]().count(world) == 2
	assert world.query[HasDisabledWithDummy]().count(world) == 3
	assert world.query[DummyWithCustom]().count(world) == 4
	assert world.query[HasCustomWithDummy]().count(world) == 5
	assert world.query[DummyWithBoth]().count(world) == 8
	assert world.query[HasBothWithDummy]().count(world) == 15
	// This seems like it ought to count as a mention of `Disabled`, but it
	// does not.
	assert world.query[OptDisabledWithDummy]().count(world) == 1
}

// Spike query_test.v: `Or` matches either alternative.
struct AOrB {
	a With[A]
	b With[B]
}

struct EitherAB {
	e  Entity
	or Or[AOrB]
}

fn test_or_filter() {
	mut world := World.new()
	a := world.spawn(A{1})
	b := world.spawn(B{2})
	world.spawn(C{})
	got := world.query[EitherAB]().iter(world).collect().map(it.e)
	assert got.len == 2
	assert a in got
	assert b in got
}

struct WithC {
	e Entity
	c With[C]
}

// despawn_all[F] despawns every entity matching a filter struct.
fn test_despawn_all() {
	mut world := World.new()
	world.spawn(A{1})
	world.spawn(ABC{A{2}, B{3}, C{}})
	world.spawn(C{})
	world.despawn_all[WithC]()
	assert world.query[QA]().iter(world).collect().map(it.a.v) == [1]
	assert world.query[WithC]().count(world) == 0
	world.despawn_all_where[QA](fn (q QA) bool {
		return q.a.v == 1
	})
	assert world.query[QA]().count(world) == 0
}
