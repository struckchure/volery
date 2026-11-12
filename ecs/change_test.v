module ecs

struct A {
mut:
	v int
}

struct B {
mut:
	v int
}

struct C {}

@[ecs.SparseSet]
struct SparseStored {
mut:
	v u32
}

@[ecs.Bundle]
struct AB {
	a A
	b B
}

struct QA {
	a &A
}

struct QEntity {
	e Entity
}

struct AddedA {
	e  Entity
	ad Added[A]
}

struct AddedB {
	e  Entity
	ad Added[B]
}

struct AddedAB {
	e   Entity
	ada Added[A]
	adb Added[B]
}

struct ChangedA {
	e  Entity
	ch Changed[A]
}

struct ChangedB {
	e  Entity
	ch Changed[B]
}

struct ChangedSparse {
	e  Entity
	ch Changed[SparseStored]
}

struct AddedSparse {
	e  Entity
	ad Added[SparseStored]
}

struct RefC {
	r Ref[C]
}

struct R2 {
	v int
}

fn entity_set[Q](mut w World) []u64 {
	mut out := w.query[Q]().iter(w).collect().map(it.e.to_bits())
	out.sort()
	return out
}

fn bits(es []Entity) []u64 {
	mut out := es.map(it.to_bits())
	out.sort()
	return out
}

// change_detection/mod.rs:105
fn test_change_tick_wraparound() {
	mut world := World.new()
	world.set_last_change_tick(Tick.new(max_u32))
	world.set_change_tick(Tick.new(0))
	// component added: 0, changed: 0
	world.spawn(C{})
	world.increment_change_tick()
	// Since the world is always ahead, as long as changes can't get older
	// than `u32::MAX` (which we ensure), the wrapping difference will always
	// be positive, so wraparound doesn't matter.
	assert world.query[RefC]().single(world)!.r.is_changed()
}

// change_detection/mod.rs:122
fn test_change_tick_scan() {
	mut world := World.new()
	// component added: 1, changed: 1
	world.spawn(C{})
	// a bunch of stuff happens, the component is now older than
	// `MAX_CHANGE_AGE`
	world.set_change_tick(Tick.new(world.read_change_tick().get() + max_change_age +
		check_tick_threshold))
	change_tick := world.read_change_tick()
	query := world.query[RefC]()
	for tracker in query.iter(world) {
		assert change_tick.relative_to(tracker.r.added()).get() > max_change_age
		assert change_tick.relative_to(tracker.r.last_changed()).get() > max_change_age
	}
	// scan change ticks and clamp those at risk of overflow
	world.check_change_ticks()
	for tracker in query.iter(world) {
		assert change_tick.relative_to(tracker.r.added()).get() == max_change_age
		assert change_tick.relative_to(tracker.r.last_changed()).get() == max_change_age
	}
}

struct R {}

// change_detection/mod.rs:182
fn test_mut_new() {
	mut added := u32(1)
	mut changed := u32(3)
	mut res := R{}
	val := Mut.new[R](&res, &added, &changed, 2, 4)
	assert !val.is_added()
	assert val.is_changed()
}

// change_detection/mod.rs:277
fn test_set_if_neq() {
	mut world := World.new()
	world.insert_resource(R2{0})
	// Resources are Changed when first added
	world.increment_change_tick()
	// This is required to update world::last_change_tick
	world.clear_trackers()
	mut r := world.resource_mut[R2]()
	assert !r.is_changed(), 'Resource must begin unchanged.'
	r.set_if_neq(R2{0})
	assert !r.is_changed(), 'Resource must not be changed after setting to the same value.'
	r.set_if_neq(R2{3})
	assert r.is_changed(), 'Resource must be changed after setting to a different value.'
}

// lib.rs:942
fn test_added_tracking() {
	mut world := World.new()
	a := world.spawn(A{123})
	for _ in 0 .. 2 {
		assert world.query[QA]().count(world) == 1
		assert world.query[AddedA]().count(world) == 1
	}
	for _ in 0 .. 2 {
		world.query[QA]().get(world, a)!
		world.query[AddedA]().get(world, a)!
	}
	world.clear_trackers()
	for _ in 0 .. 2 {
		assert world.query[QA]().count(world) == 1
		assert world.query[AddedA]().count(world) == 0
	}
	for _ in 0 .. 2 {
		world.query[QA]().get(world, a)!
		if _ := world.query[AddedA]().get(world, a) {
			assert false
		}
	}
}

// lib.rs:992
fn test_added_queries() {
	mut world := World.new()
	e1 := world.spawn(A{0})
	assert entity_set[AddedA](mut world) == bits([e1])
	world.insert(e1, B{0})!
	assert entity_set[AddedA](mut world) == bits([e1])
	assert entity_set[AddedB](mut world) == bits([e1])
	world.clear_trackers()
	assert entity_set[AddedA](mut world).len == 0
	e2 := world.spawn(AB{A{1}, B{1}})
	assert entity_set[AddedA](mut world) == bits([e2])
	assert entity_set[AddedB](mut world) == bits([e2])
	assert entity_set[AddedAB](mut world) == bits([e2])
}

struct MutA {
	a Mut[A]
}

// lib.rs:1022. Bevy's `&mut A` marks on write through `DerefMut`; the
// conditional write here uses `Mut[A]`, which marks only on `get_mut()`
// (D9: a plain `mut:` field would mark every row).
fn test_changed_trackers() {
	mut world := World.new()
	e1 := world.spawn(AB{A{0}, B{0}})
	e2 := world.spawn(AB{A{0}, B{0}})
	e3 := world.spawn(AB{A{0}, B{0}})
	world.spawn(AB{A{0}, B{0}})
	world.clear_trackers()
	mut i := 0
	for mut item in world.query[MutA]().iter_mut(mut world) {
		if i % 2 == 0 {
			mut a := item.a.get_mut()
			a.v += 1
		}
		i++
	}
	assert entity_set[ChangedA](mut world) == bits([e1, e3])
	// ensure changing an entity's archetypes also moves its changed state
	world.insert(e1, C{})!
	assert entity_set[ChangedA](mut world) == bits([e3, e1]), 'changed entities list should not change'
	// spawning a new A entity should not change existing changed state
	world.insert(e1, AB{A{0}, B{0}})!
	assert entity_set[ChangedA](mut world) == bits([e3, e1]), 'changed entities list should not change'
	// removing an unchanged entity should not change changed state
	assert world.despawn(e2)
	assert entity_set[ChangedA](mut world) == bits([e3, e1]), 'changed entities list should not change'
	// removing a changed entity should remove it from enumeration
	assert world.despawn(e1)
	assert entity_set[ChangedA](mut world) == bits([e3]), 'e1 should no longer be returned'
	world.clear_trackers()
	assert entity_set[ChangedA](mut world).len == 0
	e4 := world.spawn_empty()
	world.insert(e4, A{0})!
	assert entity_set[ChangedA](mut world) == bits([e4])
	assert entity_set[AddedA](mut world) == bits([e4])
	world.insert(e4, A{1})!
	assert entity_set[ChangedA](mut world) == bits([e4])
	world.clear_trackers()
	// ensure inserting multiple components set changed state for all
	// components and set added state for non existing components even when
	// changing archetype.
	world.insert(e4, AB{A{0}, B{0}})!
	assert entity_set[AddedA](mut world).len == 0
	assert entity_set[ChangedA](mut world) == bits([e4])
	assert entity_set[AddedB](mut world) == bits([e4])
	assert entity_set[ChangedB](mut world) == bits([e4])
}

struct MutSparse {
	s Mut[SparseStored]
}

// lib.rs:1127
fn test_changed_trackers_sparse() {
	mut world := World.new()
	e1 := world.spawn(SparseStored{0})
	e2 := world.spawn(SparseStored{0})
	e3 := world.spawn(SparseStored{0})
	world.spawn(SparseStored{0})
	world.clear_trackers()
	mut i := 0
	for mut item in world.query[MutSparse]().iter_mut(mut world) {
		if i % 2 == 0 {
			mut s := item.s.get_mut()
			s.v += 1
		}
		i++
	}
	assert entity_set[ChangedSparse](mut world) == bits([e1, e3])
	// ensure changing an entity's archetypes also moves its changed state
	world.insert(e1, C{})!
	assert entity_set[ChangedSparse](mut world) == bits([e3, e1])
	// spawning a new SparseStored entity should not change existing changed
	// state
	world.insert(e1, SparseStored{0})!
	assert entity_set[ChangedSparse](mut world) == bits([e3, e1])
	// removing an unchanged entity should not change changed state
	assert world.despawn(e2)
	assert entity_set[ChangedSparse](mut world) == bits([e3, e1])
	// removing a changed entity should remove it from enumeration
	assert world.despawn(e1)
	assert entity_set[ChangedSparse](mut world) == bits([e3])
	world.clear_trackers()
	assert entity_set[ChangedSparse](mut world).len == 0
	e4 := world.spawn_empty()
	world.insert(e4, SparseStored{0})!
	assert entity_set[ChangedSparse](mut world) == bits([e4])
	assert entity_set[AddedSparse](mut world) == bits([e4])
	world.insert(e4, A{1})!
	assert entity_set[ChangedSparse](mut world) == bits([e4])
	world.clear_trackers()
	// ensure inserting multiple components set changed state for all
	// components and set added state for non existing components even when
	// changing archetype.
	world.insert(e4, SparseStored{0})!
	assert entity_set[AddedSparse](mut world).len == 0
	assert entity_set[ChangedSparse](mut world) == bits([e4])
}

// lib.rs:1232
fn test_changed_query() {
	mut world := World.new()
	e1 := world.spawn(AB{A{0}, B{0}})
	assert entity_set[ChangedA](mut world) == bits([e1])
	world.clear_trackers()
	assert entity_set[ChangedA](mut world).len == 0
	mut am := world.get_mut[A](e1)?
	am.set_if_neq(A{1})
	assert entity_set[ChangedA](mut world) == bits([e1])
}

struct PlainMutA {
mut:
	a &A
}

// Spike change_test.v: plain `mut:` fields mark every yielded row; `iter`
// never marks.
fn test_plain_mut_marks_every_yielded_row_and_iter_never_marks() {
	mut world := World.new()
	for _ in 0 .. 3 {
		world.spawn(A{0})
	}
	world.spawn(SparseStored{1})
	world.clear_trackers()
	for _ in world.query[QA]().iter(world) {
	}
	assert entity_set[ChangedA](mut world).len == 0
	for _ in world.query[PlainMutA]().iter_mut(mut world) {
	}
	assert entity_set[ChangedA](mut world).len == 3
}

// Spike change_test.v: `Mut[T]`: `get()` and `bypass()` do not mark;
// `get_mut()` and `set_changed()` do; `set_if_neq()` only when different.
fn test_mut_marks_only_explicit_writes() {
	mut world := World.new()
	e := world.spawn(A{1})
	world.clear_trackers()
	mut m := world.get_mut[A](e)?
	_ = m.get()
	mut b := m.bypass()
	b.v = 5
	assert !m.is_changed()
	assert world.get[A](e)?.v == 5
	assert !m.set_if_neq(A{5})
	assert !m.is_changed()
	m.set_changed()
	assert m.is_changed()
	world.clear_trackers()
	mut m2 := world.get_mut[A](e)?
	mut p := m2.get_mut()
	p.v = 6
	assert m2.is_changed()
	assert entity_set[ChangedA](mut world).len == 1
}

struct RefA {
	e Entity
	r Ref[A]
}

// Spike change_test.v: `Ref[T]` reports ticks without filtering; replacing
// a component marks it changed, not added.
fn test_ref_reports_ticks_and_replace_changes_but_does_not_add() {
	mut world := World.new()
	e := world.spawn(A{1})
	f := world.spawn(A{2})
	world.clear_trackers()
	world.insert(e, A{10})!
	mut seen := map[u64]string{}
	for item in world.query[RefA]().iter(world) {
		seen[item.e.to_bits()] = '${item.r.get().v} ${item.r.is_added()} ${item.r.is_changed()}'
	}
	assert seen[e.to_bits()] == '10 false true'
	assert seen[f.to_bits()] == '2 false false'
}

struct ChangedAOrB {
	ca Changed[A]
	cb Changed[B]
}

struct EitherChanged {
	e  Entity
	or Or[ChangedAOrB]
}

// Spike change_test.v: `Or` across `Changed` filters is checked per row.
fn test_or_of_changed_filters() {
	mut world := World.new()
	e1 := world.spawn(AB{A{0}, B{0}})
	e2 := world.spawn(AB{A{0}, B{0}})
	world.spawn(AB{A{0}, B{0}})
	world.clear_trackers()
	mut a := world.get_mut[A](e1)?
	a.set_changed()
	mut b := world.get_mut[B](e2)?
	b.set_changed()
	assert entity_set[EitherChanged](mut world) == bits([e1, e2])
}

// Spike change_test.v: the tick comparison survives u32 wraparound.
fn test_is_newer_handles_wraparound() {
	assert tick_is_newer(max_u32, max_u32 - 1, 2)
	assert !tick_is_newer(max_u32 - 2, max_u32 - 1, 2)
	assert Tick.new(5).is_newer_than(Tick.new(4), Tick.new(6))
	mut t := Tick.new(0)
	assert t.check_tick(Tick.new(max_change_age + 10))
	assert t.get() == 10
}
