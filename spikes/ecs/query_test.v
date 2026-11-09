module ecs

// Each _test.v file compiles separately, so the shared component types are
// declared again here.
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

struct Health {
mut:
	hp int
}

struct Player {}

struct Enemy {}

struct Moving {
	id     Entity
	vel    &Vel
	health ?&Health
	player With[Player]
mut:
	pos &Pos
}

fn setup() &World {
	mut w := World.new()
	for i in 0 .. 5 {
		e := w.spawn(Pos{f32(i), 0})
		w.insert(e, Vel{1, 2}) or { panic(err) }
		w.insert(e, Player{}) or { panic(err) }
		if i % 2 == 0 {
			w.insert(e, Health{10 * i}) or { panic(err) }
		}
	}
	// Not matched by Moving: no Player.
	e := w.spawn(Pos{100, 0})
	w.insert(e, Vel{1, 2}) or { panic(err) }
	w.insert(e, Enemy{}) or { panic(err) }
	return w
}

fn test_data_filter_entity_and_optional_fields() {
	mut w := setup()
	mut q := Query.new[Moving](mut w)
	mut seen := 0
	mut with_health := 0
	for mut m in q.iter_mut() {
		assert w.contains(m.id)
		m.pos.x += m.vel.x
		if h := m.health {
			assert h.hp % 10 == 0
			with_health++
		}
		seen++
	}
	assert seen == 5
	assert with_health == 3
	assert q.count() == 5
	mut xs := []f32{}
	for m in q.iter() {
		xs << m.pos.x
	}
	xs.sort()
	assert xs == [f32(1), 2, 3, 4, 5]
}

fn test_access_from_field_sections() {
	mut w := setup()
	q := Query.new[Moving](mut w)
	acc := q.access()
	pos := w.component_id[Pos]()
	vel := w.component_id[Vel]()
	assert acc.writes == [pos]
	assert vel in acc.reads
	assert w.component_id[Health]() in acc.reads
	assert w.component_id[Player]() in acc.with
	assert pos in acc.with && vel in acc.with
	assert w.component_id[Health]() !in acc.with
}

struct EnemyView {
	e     Entity
	enemy Has[Enemy]
	pos   &Pos
	not_p Without[Player]
}

fn test_without_and_has() {
	mut w := setup()
	mut q := Query.new[EnemyView](mut w)
	mut n := 0
	for v in q.iter() {
		assert v.enemy.value
		assert v.pos.x == 100
		n++
	}
	assert n == 1
}

struct AnyPos {
	pos    &Pos
	player Has[Player]
}

fn test_has_reports_per_archetype() {
	mut w := setup()
	mut q := Query.new[AnyPos](mut w)
	mut players := 0
	mut others := 0
	for v in q.iter() {
		if v.player.value {
			players++
		} else {
			others++
		}
	}
	assert players == 5
	assert others == 1
}

struct PlayerOrEnemy {
	pos    &Pos
	either Or[Either]
}

struct Either {
	p With[Player]
	e With[Enemy]
}

struct Bare {}

fn test_or_filter() {
	mut w := setup()
	b := w.spawn(Pos{-1, 0})
	w.insert(b, Bare{}) or { panic(err) }
	mut q := Query.new[PlayerOrEnemy](mut w)
	assert q.count() == 6
	mut all := Query.new[AnyPos](mut w)
	assert all.count() == 7
}

struct RefMut {
	r Ref[Vel]
mut:
	m Mut[Pos]
}

fn test_ref_and_mut_wrappers() {
	mut w := setup()
	mut q := Query.new[RefMut](mut w)
	acc := q.access()
	assert w.component_id[Pos]() in acc.writes
	assert w.component_id[Vel]() in acc.reads
	for mut v in q.iter_mut() {
		mut p := v.m.get_mut()
		p.y = v.r.get().y
	}
	for v in q.iter() {
		assert v.m.get().y == 2
	}
}

struct Healing {
	e Entity
mut:
	hp ?&Health
}

fn test_mutable_optional_field_writes_and_marks() {
	mut w := setup()
	spawned := w.change_tick
	w.increment_change_tick()
	mut q := Query.new[Healing](mut w)
	mut healed := 0
	for mut m in q.iter_mut() {
		if mut h := m.hp {
			h.hp += 1
			healed++
		}
	}
	assert healed == 3
	acc := q.access()
	assert w.component_id[Health]() in acc.writes
	assert w.component_id[Health]() !in acc.with
	mut hps := []int{}
	for m in q.iter() {
		if h := m.hp {
			hps << h.hp
		}
	}
	hps.sort()
	assert hps == [1, 21, 41]
	// iter_mut marked every Health row it yielded, after the inserts.
	w.increment_change_tick()
	mut changed := Query.new[ChangedHealth](mut w)
	changed.last_run = spawned
	assert changed.count() == 3
}

struct ChangedHealth {
	c Changed[Health]
}

fn test_get_fills_optional_fields() {
	mut w := setup()
	mut q := Query.new[Healing](mut w)
	mut with_hp := 0
	mut without := 0
	for m in q.iter() {
		got := q.get(m.e) or { panic('missing ${m.e}') }
		assert got.e == m.e
		if h := got.hp {
			mh := m.hp or { panic('iter and get disagree') }
			assert voidptr(h) == voidptr(mh)
			with_hp++
		} else {
			assert m.hp == none
			without++
		}
	}
	assert with_hp == 3
	assert without == 3
}

fn test_get_and_single() {
	mut w := setup()
	mut q := Query.new[EnemyView](mut w)
	v := q.single() or { panic(err) }
	assert v.pos.x == 100
	got := q.get(v.e) or { panic('get') }
	assert got.pos.x == 100
	mut moving := Query.new[Moving](mut w)
	assert moving.get(v.e) == none
	if _ := moving.single() {
		assert false, 'five entities match, single must fail'
	}
}

fn test_archetypes_created_after_the_query_are_matched() {
	mut w := setup()
	mut q := Query.new[Moving](mut w)
	assert q.count() == 5
	// A new archetype: Pos, Vel, Player plus a new component.
	e := w.spawn(Pos{50, 0})
	w.insert(e, Vel{1, 1}) or { panic(err) }
	w.insert(e, Player{}) or { panic(err) }
	w.insert(e, Name{'late'}) or { panic(err) }
	assert q.count() == 6
	mut found := false
	for m in q.iter() {
		if m.id == e {
			found = true
			assert m.pos.x == 50
		}
	}
	assert found
}

fn test_many_rows_across_growth() {
	mut w := World.new()
	for i in 0 .. 5000 {
		e := w.spawn(Pos{f32(i), 0})
		w.insert(e, Vel{1, 0}) or { panic(err) }
	}
	mut q := Query.new[PosVel](mut w)
	for mut m in q.iter_mut() {
		m.pos.x += m.vel.x
	}
	mut sum := f64(0)
	for m in q.iter() {
		sum += m.pos.x
	}
	assert sum == f64(5000) * 4999 / 2 + 5000
}

struct PosVel {
	vel &Vel
mut:
	pos &Pos
}
