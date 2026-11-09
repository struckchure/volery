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

struct Tag {}

struct PosVel {
	vel &Vel
mut:
	pos &Pos
}

struct ChangedPos {
	p &Pos
	c Changed[Pos]
}

fn make_world() &World {
	mut w := World.new()
	for i in 0 .. 300 {
		e := w.spawn(Pos{f32(i), 0})
		w.insert(e, Vel{1, f32(i % 7)}) or { panic(err) }
		if i % 3 == 0 {
			// A second archetype, so iteration crosses tables.
			w.insert(e, Tag{}) or { panic(err) }
		}
	}
	return w
}

fn positions(mut w World) []Pos {
	mut q := Query.new[PosVel](mut w)
	mut out := []Pos{}
	for m in q.iter() {
		out << *m.pos
	}
	return out
}

fn test_three_tiers_give_identical_results() {
	mut a := make_world()
	mut b := make_world()
	mut c := make_world()
	mut qa := Query.new[PosVel](mut a)
	for mut m in qa.iter_mut() {
		m.pos.x += m.vel.x
		m.pos.y += m.vel.y
	}
	mut qb := Query.new[PosVel](mut b)
	qb.each(fn (mut m PosVel) {
		m.pos.x += m.vel.x
		m.pos.y += m.vel.y
	})
	mut qc := Query.new[PosVel](mut c)
	mut chunks := 0
	for ch in qc.chunks_mut() {
		mut pos := ch.column[Pos]()
		vel := ch.column[Vel]()
		for i in 0 .. ch.len {
			pos[i].x += vel[i].x
			pos[i].y += vel[i].y
		}
		assert ch.entities.len == ch.len
		chunks++
	}
	assert chunks == 2
	pa := positions(mut a)
	assert pa == positions(mut b)
	assert pa == positions(mut c)
	assert pa.len == 300
}

fn changed_count(mut w World, last_run u32) int {
	mut q := Query.new[ChangedPos](mut w)
	q.last_run = last_run
	q.this_run = w.change_tick
	return q.count()
}

fn test_each_and_chunks_mut_mark_every_row() {
	for tier in ['each', 'chunks_mut', 'chunks'] {
		mut w := make_world()
		last := w.increment_change_tick()
		w.increment_change_tick()
		mut q := Query.new[PosVel](mut w)
		q.last_run = last
		q.this_run = w.change_tick
		match tier {
			'each' {
				q.each(fn (mut m PosVel) {})
			}
			'chunks_mut' {
				for _ in q.chunks_mut() {
				}
			}
			else {
				for _ in q.chunks() {
				}
			}
		}
		expected := if tier == 'chunks' { 0 } else { 300 }
		assert changed_count(mut w, last) == expected, tier
	}
}

struct Totals {
mut:
	sum f32
}

fn test_each_captures_are_copies_use_a_reference() {
	mut w := make_world()
	mut q := Query.new[PosVel](mut w)
	mut copied := f32(0)
	q.each(fn [mut copied] (mut m PosVel) {
		copied += m.vel.x
	})
	assert copied == 0 // the capture was a copy
	mut totals := &Totals{}
	q.each(fn [mut totals] (mut m PosVel) {
		totals.sum += m.vel.x
	})
	assert totals.sum == 300
}

fn test_chunks_reject_row_filters() {
	// Changed[T] selects single rows, which chunks cannot express. The check
	// is a panic, so only its condition is tested here.
	mut w := make_world()
	q := Query.new[ChangedPos](mut w)
	assert q.state.row_filters.len == 1
}

fn test_chunk_column_of_missing_component_is_empty() {
	mut w := make_world()
	mut q := Query.new[PosVel](mut w)
	for ch in q.chunks() {
		assert ch.column[Pos]().len == ch.len
		assert ch.column[Tag]().len in [0, ch.len]
		assert ch.column[ChangedPos]().len == 0
	}
}
