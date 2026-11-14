module ecs

// Iteration tiers (D1, spec §3.5):
//
//	for mut m in q.iter_mut() { m.pos.x += m.vel.x }   // cursor: the default
//	q.each(fn (mut m Moving) { m.pos.x += m.vel.x })  // closure
//	for ch in q.chunks_mut()! {                        // per-table arrays
//		mut pos := ch.column[Position]()
//		vel := ch.column[Velocity]()
//		for i in 0 .. ch.len { pos[i].x += vel[i].x }
//	}
//
// The cursor is two-level. The outer step (`enter`: next matched table,
// pointing every field at its row 0 and resolving tick arrays) runs once per
// table, out of line. The inner step for a dense query without row filters
// is small enough to inline into the caller's loop: bump each pointer field
// by one element, store the change ticks of plain `mut:` fields and the
// entity. Everything else (archetype iteration over sparse components, row
// filters) goes through `next_slow`.

// QueryIter is the cursor: `for m in q.iter() {}` or `for mut m in
// q.iter_mut() {}`. Its fields are the hot state of the inner loop; the
// rest lives in a heap `IterCold`, so the cursor's own address never
// escapes the caller's loop and the C compiler keeps it in registers. Only
// `next`, `finish_row` and `fill_item` are generic per query; the cold
// path is shared code.
pub struct QueryIter[Q] {
mut:
	base     Q // the item at row 0 of the current table (fast path)
	row      int = -1
	len      int
	ents     &Entity = unsafe { nil } // the current table's entity column (dense)
	mark0    &u32    = unsafe { nil } // changed ticks of up to two plain `mut:` fields
	mark1    &u32    = unsafe { nil }
	this_run u32
	fast     bool // dense, no row filters, at most two marked fields
	cold     &IterCold = unsafe { nil }
}

// IterCold is the cursor state the inner loop does not touch.
@[heap]
struct IterCold {
mut:
	plan        &QueryPlan
	world       &World
	mi          int // next matched table (dense) or archetype
	arch        &Archetype = unsafe { nil }
	dense_table &Table     = unsafe { nil }
	row         int        = -1 // general path: current row
	len         int
	last_run    u32
	this_run    u32
	mark        bool
	// The general path's current entity and its column views.
	entity Entity
	views  []ColumnView
}

// TableEnter is the hot state for a newly entered table.
struct TableEnter {
	ok    bool
	table &Table = unsafe { nil }
	len   int
	ents  &Entity = unsafe { nil }
	mark0 &u32    = unsafe { nil }
	mark1 &u32    = unsafe { nil }
}

fn (mut q Query[Q]) cursor(mark bool) QueryIter[Q] {
	q.plan.update(q.world)
	mut nmarked := 0
	if mark {
		for s in q.plan.slots {
			if s.mark {
				nmarked++
			}
		}
	}
	return QueryIter[Q]{
		base:     zeroed[Q]()
		this_run: q.this_run
		fast:     q.plan.dense && q.plan.row_filters.len == 0 && nmarked <= 2
		cold:     &IterCold{
			plan:     q.plan
			world:    q.world
			last_run: q.last_run
			this_run: q.this_run
			mark:     mark
		}
	}
}

// next yields the next matching row, or none at the end.
@[direct_array_access; inline]
pub fn (mut it QueryIter[Q]) next() ?Q {
	if it.fast {
		if it.row + 1 < it.len {
			it.row++
			return it.finish_row()
		}
		en := it.cold.enter_table()
		if !en.ok {
			return none
		}
		it.base = table_base[Q](it.cold, en.table)
		it.len = en.len
		it.ents = en.ents
		it.mark0 = en.mark0
		it.mark1 = en.mark1
		it.row = 0
		return it.finish_row()
	}
	if !it.cold.next_general() {
		return none
	}
	return general_item[Q](it.cold)
}

// general_item builds the general path's current item.
@[noinline]
fn general_item[Q](c &IterCold) Q {
	mut item := zeroed[Q]()
	fill_item[Q](mut item, c.plan, c.views, c.entity)
	return item
}

// table_base returns the item at row 0 of table `t`. It is out of line and
// returns by value, so `next` stays small enough to inline and the cursor's
// address never escapes.
@[noinline]
fn table_base[Q](c &IterCold, t &Table) Q {
	mut base := zeroed[Q]()
	fill_item[Q](mut base, c.plan, c.plan.table_views(c.world, t, 0, c.last_run, c.this_run), entity_placeholder)
	return base
}

// finish_row builds the item for the current row from the table's row-0
// item (`base + row` per pointer field: loop-invariant bases, nothing
// carried from row to row but the row itself), stores the change ticks and
// entity fields, and returns it.
@[direct_array_access; inline]
fn (mut it QueryIter[Q]) finish_row() Q {
	row := it.row
	it.cold.plan.mark_reference_entity(it.cold.world, unsafe { it.ents[row] })
	mut item := it.base
	$for f in Q.fields {
		$if f.typ is Entity {
			item.$(f.name) = unsafe { it.ents[row] }
		} $else $if f.is_option {
			item.$(f.name) = optional_add(item.$(f.name), row)
		} $else $if f.typ is QueryTerm {
			item.$(f.name).advance_by(row)
		} $else {
			item.$(f.name) = unsafe { item.$(f.name) + row }
		}
	}
	if it.mark0 != unsafe { nil } {
		unsafe {
			it.mark0[row] = it.this_run
		}
		if it.mark1 != unsafe { nil } {
			unsafe {
				it.mark1[row] = it.this_run
			}
		}
	}
	return item
}

// current_entity returns the entity of the item `next` last returned.
pub fn (it &QueryIter[Q]) current_entity() Entity {
	if it.fast {
		return unsafe { it.ents[it.row] }
	}
	return it.cold.entity
}

// enter_table moves a fast cursor to the next non-empty matched table.
@[noinline]
fn (mut c IterCold) enter_table() TableEnter {
	for c.mi < c.plan.matched_tables.len {
		t := c.world.tables.get(c.plan.matched_tables[c.mi])
		c.mi++
		if t.entity_count() == 0 {
			continue
		}
		mut m0 := unsafe { &u32(nil) }
		mut m1 := unsafe { &u32(nil) }
		if c.mark {
			for s in c.plan.slots {
				if !s.mark {
					continue
				}
				if col := t.get_column(s.id) {
					if m0 == unsafe { nil } {
						m0 = col.changed
					} else {
						m1 = col.changed
					}
				}
			}
		}
		return TableEnter{
			ok:    true
			table: t
			len:   int(t.entity_count())
			ents:  unsafe { &Entity(t.entities.data) }
			mark0: m0
			mark1: m1
		}
	}
	return TableEnter{}
}

// next_general moves the general path to the next passing row (archetype
// iteration for non-dense queries, row filters, dense queries marking more
// than two fields), setting `entity` and `views`; false at the end.
@[noinline]
fn (mut c IterCold) next_general() bool {
	for {
		c.row++
		if c.row >= c.len {
			if !c.enter() {
				return false
			}
		}
		e := if c.plan.dense {
			c.dense_table.entities[c.row]
		} else {
			c.arch.entities[c.row].entity
		}
		loc := c.world.entities.get_spawned(e) or { panic(err) }
		if c.plan.row_filters.len > 0
			&& !c.plan.row_passes(c.world, e, loc, c.last_run, c.this_run) {
			continue
		}
		c.views = c.plan.entity_views(c.world, e, loc, c.last_run, c.this_run)
		c.plan.mark_reference_entity(c.world, e)
		if c.mark {
			c.plan.mark_entity(mut c.world, e, loc, c.this_run)
		}
		c.entity = e
		return true
	}
	return false
}

// enter moves the general path to the next non-empty matched table
// (dense) or archetype.
fn (mut c IterCold) enter() bool {
	if c.plan.dense {
		for c.mi < c.plan.matched_tables.len {
			t := c.world.tables.get(c.plan.matched_tables[c.mi])
			c.mi++
			if t.entity_count() == 0 {
				continue
			}
			c.dense_table = t
			c.len = int(t.entity_count())
			c.row = 0
			return true
		}
		return false
	}
	for c.mi < c.plan.matched.len {
		a := c.world.archetypes.get(c.plan.matched[c.mi])
		c.mi++
		if a.len() == 0 {
			continue
		}
		c.arch = a
		c.len = int(a.len())
		c.row = 0
		return true
	}
	return false
}

// collect returns every remaining item (of a copy of the cursor).
pub fn (it QueryIter[Q]) collect() []Q {
	mut c := it
	mut out := []Q{}
	for {
		item := c.next() or { break }
		out << item
	}
	return out
}

// each calls `f` for every matching row (Bevy's `for_each`). Plain `mut:`
// fields are marked changed with one fill per column after the loop (D9
// bulk marking); with `Added` / `Changed` filters, or for a non-dense
// query, it marks per row.
//
// Closure captures are copies in V: `mut count := 0` captured as
// `[mut count]` stays 0 outside. Capture a reference (a heap struct or
// `&int`) to collect results, or use the cursor `for mut m in q.iter_mut()`,
// which has no such trap and is the default style.
pub fn (mut q Query[Q]) each(f fn (mut item Q)) {
	bulk := q.plan.dense && q.plan.row_filters.len == 0
	mut it := q.cursor(!bulk)
	for {
		mut item := it.next() or { break }
		f(mut item)
	}
	if bulk {
		q.mark_all()
	}
}

// each calls `f` for every matching row of `w` (read-only: nothing is
// marked).
pub fn (qs QueryState[Q]) each(w &World, f fn (mut item Q)) {
	mut it := qs.iter(w)
	for {
		mut item := it.next() or { break }
		f(mut item)
	}
}

// each_mut is `each` with change marking of plain `mut:` fields.
pub fn (qs QueryState[Q]) each_mut(mut w World, f fn (mut item Q)) {
	mut q := qs.query(w)
	q.each(f)
}

// mark_all marks every matched row changed in each plain `mut:` field.
fn (mut q Query[Q]) mark_all() {
	for tid in q.plan.matched_tables {
		t := q.world.tables.get(tid)
		for s in q.plan.slots {
			if s.mark {
				if col := t.get_column(s.id) {
					fill_ticks(col.changed, int(t.entity_count()), q.this_run)
				}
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

// QueryManyItem is one result of `iter_many`: the item, or the error that
// kept the entity out (Bevy 0.20 yields `Result<Item, QueryEntityError>`).
pub struct QueryManyItem[Q] {
pub:
	entity Entity
	item   Q
	ok     bool
	err    ?IError
}

// QueryManyIter walks a list of entities (Bevy's `iter_many`).
pub struct QueryManyIter[Q] {
mut:
	q        Query[Q]
	entities []Entity
	i        int
	mark     bool
}

// iter_many yields a result for each of `entities`, in order: the item, or
// why the entity does not match. `.matched()` keeps only the items.
pub fn (mut q Query[Q]) iter_many(entities []Entity) QueryManyIter[Q] {
	return QueryManyIter[Q]{
		q:        q
		entities: entities
	}
}

// iter_many_mut is `iter_many` that marks plain `mut:` fields changed.
pub fn (mut q Query[Q]) iter_many_mut(entities []Entity) QueryManyIter[Q] {
	return QueryManyIter[Q]{
		q:        q
		entities: entities
		mark:     true
	}
}

// iter_many yields a result for each of `entities` in `w`.
pub fn (qs QueryState[Q]) iter_many(w &World, entities []Entity) QueryManyIter[Q] {
	mut q := qs.query(w)
	return q.iter_many(entities)
}

// next yields the next result.
pub fn (mut it QueryManyIter[Q]) next() ?QueryManyItem[Q] {
	if it.i >= it.entities.len {
		return none
	}
	e := it.entities[it.i]
	it.i++
	item := it.q.get_item(e, it.mark) or {
		return QueryManyItem[Q]{
			entity: e
			item:   zeroed[Q]()
			err:    err
		}
	}
	return QueryManyItem[Q]{
		entity: e
		item:   item
		ok:     true
	}
}

// count returns the number of remaining results (matches and errors).
pub fn (it QueryManyIter[Q]) count() int {
	return it.entities.len - it.i
}

// matched returns the items of the remaining entities that match.
pub fn (it QueryManyIter[Q]) matched() []Q {
	mut c := it
	mut out := []Q{}
	for {
		r := c.next() or { break }
		if r.ok {
			out << r.item
		}
	}
	return out
}
