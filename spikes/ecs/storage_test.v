module ecs

struct Pos {
mut:
	x f32
	y f32
}

struct Vel {
	x f32
	y f32
}

struct Name {
	s string
}

@[SparseSet]
struct Marker {}

@[Immutable]
struct Frozen {
	v int
}

struct Hooked {
mut:
	seen Entity
	runs int
}

fn (mut h Hooked) on_add(e Entity) {
	h.seen = e
	h.runs++
}

fn test_component_ids_are_dense_and_stable() {
	mut w := World.new()
	a := w.component_id[Pos]()
	b := w.component_id[Vel]()
	c := w.register[Name]()
	assert [a, b, c] == [ComponentId(0), 1, 2]
	assert w.component_id[Pos]() == a
	assert w.register[Vel]() == b
	assert w.registry.infos.len == 3
}

fn test_descriptor_from_comptime() {
	mut w := World.new()
	pos := w.info(w.component_id[Pos]())
	assert pos.name == 'ecs.Pos' // module-qualified, like Bevy's type paths
	assert pos.size == 8
	assert !pos.scanned
	assert !pos.sparse
	assert pos.on_add == none
	name := w.info(w.component_id[Name]())
	assert name.scanned
	assert w.info(w.component_id[Marker]()).sparse
	assert w.info(w.component_id[Frozen]()).immutable
	assert w.info(w.component_id[Hooked]()).on_add != none
}

fn test_spawn_get_and_insert() {
	mut w := World.new()
	e := w.spawn(Pos{1, 2})
	assert w.contains(e)
	mut p := w.get[Pos](e) or { panic('no Pos') }
	assert p.x == 1
	p.x = 5
	assert (w.get[Pos](e) or { panic('') }).x == 5
	assert w.get[Vel](e) == none
	w.insert(e, Vel{3, 4})!
	assert (w.get[Pos](e) or { panic('') }).x == 5
	assert (w.get[Vel](e) or { panic('') }).y == 4
	// Replacing writes in place: no new archetype.
	n := w.archetypes.len
	w.insert(e, Vel{7, 8})!
	assert w.archetypes.len == n
	assert (w.get[Vel](e) or { panic('') }).x == 7
}

fn test_same_component_set_reuses_archetype() {
	mut w := World.new()
	a := w.spawn(Pos{})
	w.insert(a, Vel{})!
	b := w.spawn(Vel{})
	w.insert(b, Pos{})!
	assert w.entities.locations[a.index].archetype == w.entities.locations[b.index].archetype
	// empty, {Pos}, {Vel}, {Pos, Vel}
	assert w.archetypes.len == 4
}

fn test_despawn_keeps_other_rows_intact() {
	mut w := World.new()
	mut es := []Entity{}
	for i in 0 .. 100 {
		es << w.spawn(Pos{f32(i), 0})
	}
	for i in 0 .. 100 {
		if i % 3 == 0 {
			assert w.despawn(es[i])
		}
	}
	assert !w.despawn(es[0])
	for i in 0 .. 100 {
		if i % 3 == 0 {
			assert !w.contains(es[i])
			assert w.get[Pos](es[i]) == none
		} else {
			assert (w.get[Pos](es[i]) or { panic('') }).x == f32(i)
		}
	}
	assert w.entity_count() == 66
}

fn test_freed_index_reused_with_new_generation() {
	mut w := World.new()
	a := w.spawn(Pos{})
	w.despawn(a)
	b := w.spawn(Pos{})
	assert b.index == a.index
	assert b.generation == a.generation + 1
	assert !w.contains(a)
	assert w.get[Pos](a) == none
}

fn test_columns_grow_past_initial_capacity() {
	mut w := World.new()
	mut es := []Entity{}
	for i in 0 .. 1000 {
		es << w.spawn(Pos{f32(i), f32(-i)})
	}
	for i, e in es {
		p := w.get[Pos](e) or { panic('') }
		assert p.x == f32(i) && p.y == f32(-i)
	}
}

fn test_reference_components_survive_gc() {
	mut w := World.new()
	mut es := []Entity{}
	for i in 0 .. 2000 {
		es << w.spawn(Name{'entity-${i}'})
	}
	for _ in 0 .. 3 {
		_ := []u8{len: 1 << 20}
		gc_collect()
	}
	for i, e in es {
		assert (w.get[Name](e) or { panic('') }).s == 'entity-${i}'
	}
}

fn test_on_add_hook_found_and_called() {
	mut w := World.new()
	e := w.spawn(Hooked{})
	h := w.get[Hooked](e) or { panic('') }
	assert h.runs == 1
	assert h.seen == e
	f := w.spawn(Pos{})
	w.insert(f, Hooked{})!
	assert (w.get[Hooked](f) or { panic('') }).runs == 1
}

fn test_remove_and_clear_entities() {
	mut w := World.new()
	e := w.spawn(Pos{1, 2})
	w.insert(e, Vel{3, 4})!
	v := w.remove[Vel](e) or { panic('no Vel') }
	assert v.x == 3
	assert w.get[Vel](e) == none
	assert (w.get[Pos](e) or { panic('') }).y == 2
	assert w.remove[Vel](e) == none
	w.insert(e, Vel{5, 6})!
	n := w.archetypes.len
	w.remove[Vel](e) or { panic('') }
	assert w.archetypes.len == n // cached edge, no new archetype
	f := w.spawn(Name{'x'})
	w.clear_entities()
	assert w.entity_count() == 0
	assert !w.contains(e) && !w.contains(f)
	g := w.spawn(Pos{})
	assert w.contains(g)
}
