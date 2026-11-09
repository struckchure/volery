// The closure tier (spec §3.7 Q2): `q.each(fn (mut m D) { ... })`.
module ecs

// each calls `f` for every matching row. Plain `mut:` fields are marked
// changed with one fill per column after the loop, instead of one store per
// row (D9 bulk marking); with `Added` / `Changed` filters it marks per row.
//
// Closure captures are copies in V (T2): `mut count := 0` captured as
// `[mut count]` stays 0 outside. Capture a reference (a heap struct or
// `&int`) to collect results, or use the cursor `for mut m in q.iter_mut()`,
// which has no such trap and is the default style.
pub fn (mut q Query[D]) each(f fn (mut d D)) {
	bulk := q.state.row_filters.len == 0
	mut it := q.cursor(!bulk)
	for {
		mut d := it.next() or { break }
		f(mut d)
	}
	if bulk {
		q.mark_all()
	}
}

// mark_all marks every matched row changed in each plain `mut:` field.
fn (mut q Query[D]) mark_all() {
	n := q.state.slots.len
	for mi, id in q.state.matched {
		a := q.world.archetypes[id]
		for si, s in q.state.slots {
			col := q.state.cols[mi * n + si]
			if s.mark && col >= 0 {
				fill_ticks(a.columns[col].changed, a.len(), q.this_run)
			}
		}
	}
}

@[direct_array_access]
fn fill_ticks(ticks &u32, len int, tick u32) {
	for i in 0 .. len {
		unsafe {
			ticks[i] = tick
		}
	}
}
