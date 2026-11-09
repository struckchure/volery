// Query[D] (spec §3.7 Q1, Q2): one struct `D` holds data and filter fields.
// At init, `$for f in D.fields` classifies each field once and records its
// byte offset in `D`. Iteration then writes pointers into those offsets
// directly, because the item's read-only fields cannot be assigned, even by
// the engine (V enforces field mutability everywhere).
module ecs

// Access is the set of components a query reads, writes or filters on.
// `with` holds every component the query requires (data terms included), as
// Bevy's `FilteredAccess::with` does; conflict checks use it to prove two
// queries never see the same entity.
pub struct Access {
pub mut:
	reads   []ComponentId
	writes  []ComponentId
	with    []ComponentId
	without []ComponentId
}

fn add_unique(mut list []ComponentId, id ComponentId) {
	if id !in list {
		list << id
	}
}

enum SlotKind {
	entity
	ptr   // `&T`, `Opt[T]`: a pointer at the field offset
	ticks // `Ref[T]`, `Mut[T]`: pointer, tick pointers and system ticks
	has   // `Has[T]`: a bool at the field offset
}

// Slot is a field the iterator writes.
struct Slot {
	kind     SlotKind
	offset   int
	id       ComponentId
	size     int
	required bool
	mark     bool // a plain `mut:` field: `iter_mut` marks each row changed
}

// RowFilter is an `Added`, `Changed` or `Or` term, checked per row. A plain
// filter is an `Or` with one alternative.
struct RowFilter {
	alts []Term
}

@[heap]
struct QueryState {
mut:
	terms       []Term
	slots       []Slot
	row_filters []RowFilter
	access      Access
	matched     []u32  // archetype ids, in creation order
	is_matched  []bool // by archetype id
	cols        []int  // matched index * slots.len + slot index → column, or -1
	seen        int    // archetypes already checked
}

// Query iterates the entities whose components match `D`.
pub struct Query[D] {
mut:
	state    &QueryState = unsafe { nil }
	world    &World      = unsafe { nil }
	last_run u32
	this_run u32
}

// component_ref infers `T` from a `&T` field value and returns its id.
fn component_ref[T](mut w World, _ &T) ComponentId {
	return w.component_id[T]()
}

// Query.new builds the query state for `D` in `w`. Outside a system, every
// existing change counts as new (the query has never run).
pub fn Query.new[D](mut w World) Query[D] {
	return Query[D]{
		state:    new_query_state[D](mut w)
		world:    w
		this_run: w.change_tick
	}
}

fn new_query_state[D](mut w World) &QueryState {
	mut st := &QueryState{}
	// A zeroed `D`, used only to read field types and offsets.
	scratch := unsafe { &D(vcalloc(int(sizeof(D)))) }
	base := u64(voidptr(scratch))
	$for f in D.fields {
		off := int(u64(unsafe { voidptr(&scratch.$(f.name)) }) - base)
		$if f.typ is Entity {
			st.slots << Slot{
				kind:   .entity
				offset: off
			}
		} $else $if f.typ is QueryTerm {
			t := scratch.$(f.name).term(mut w, f.is_mut)
			st.add_term(mut w, t, off)
		} $else {
			id := component_ref(mut w, scratch.$(f.name))
			st.add_term(mut w, Term{ kind: .data, id: id, write: f.is_mut }, off)
		}
	}
	return st
}

fn (mut st QueryState) add_term(mut w World, t Term, off int) {
	st.terms << t
	size := if t.kind in [.data, .opt, .ref, .mut_] { w.registry.infos[t.id].size } else { 0 }
	match t.kind {
		.data, .ref, .mut_, .opt {
			if t.kind != .opt {
				add_unique(mut st.access.with, t.id)
			}
			if t.write {
				add_unique(mut st.access.writes, t.id)
			} else {
				add_unique(mut st.access.reads, t.id)
			}
			st.slots << Slot{
				kind:     if t.kind in [.ref, .mut_] { SlotKind.ticks } else { SlotKind.ptr }
				offset:   off
				id:       t.id
				size:     size
				required: t.kind != .opt
				mark:     t.write && t.kind in [.data, .opt]
			}
		}
		.has {
			st.slots << Slot{
				kind:   .has
				offset: off
				id:     t.id
			}
		}
		.with {
			add_unique(mut st.access.with, t.id)
		}
		.without {
			add_unique(mut st.access.without, t.id)
		}
		.added, .changed {
			add_unique(mut st.access.reads, t.id)
			add_unique(mut st.access.with, t.id)
			st.row_filters << RowFilter{
				alts: [t]
			}
		}
		.or_ {
			mut ticked := false
			for alt in t.alts {
				if alt.kind in [.added, .changed] {
					add_unique(mut st.access.reads, alt.id)
					ticked = true
				}
			}
			if ticked {
				st.row_filters << RowFilter{
					alts: t.alts
				}
			}
		}
	}
}

fn term_matches(a &Archetype, t Term) bool {
	return match t.kind {
		.data, .ref, .mut_, .with, .added, .changed { a.has(t.id) }
		.without { !a.has(t.id) }
		.opt, .has { true }
		.or_ { t.alts.any(term_matches(a, it)) }
	}
}

// update checks archetypes created since the last call; each archetype is
// checked once (archetypes are never removed).
fn (mut st QueryState) update(w &World) {
	for st.seen < w.archetypes.len {
		a := w.archetypes[st.seen]
		st.seen++
		st.is_matched << false
		if !st.terms.all(term_matches(a, it)) {
			continue
		}
		st.is_matched[a.id] = true
		st.matched << a.id
		for s in st.slots {
			st.cols << if s.kind == .entity { -1 } else { a.column_index(s.id) }
		}
	}
}

// ActiveFilter is a row filter resolved for one archetype.
struct ActiveFilter {
mut:
	always bool   // an archetypal alternative already matches every row
	ticks  []&u32 // tick arrays of the `Added` / `Changed` alternatives present
}

// QueryIter is the cursor: `for m in q.iter() {}` or `for mut m in
// q.iter_mut() {}`.
pub struct QueryIter[D] {
mut:
	st       &QueryState
	world    &World
	item     &D
	base     []&u8  // column data per slot (nil when absent)
	added    []&u32 // tick arrays per slot
	changed  []&u32
	filters  []ActiveFilter
	ents     []Entity
	mi       int // next matched archetype
	row      int
	len      int
	last_run u32
	this_run u32
	mark     bool // `iter_mut`: plain `mut:` fields mark each yielded row
}

fn (mut q Query[D]) cursor(mark bool) QueryIter[D] {
	q.state.update(q.world)
	n := q.state.slots.len
	mut it := QueryIter[D]{
		st:       q.state
		world:    q.world
		item:     unsafe { &D(vcalloc(int(sizeof(D)))) }
		base:     []&u8{len: n, init: unsafe { nil }}
		added:    []&u32{len: n, init: unsafe { nil }}
		changed:  []&u32{len: n, init: unsafe { nil }}
		filters:  []ActiveFilter{len: q.state.row_filters.len}
		last_run: q.last_run
		this_run: q.this_run
		mark:     mark
	}
	// The system ticks in Ref / Mut items never change during iteration.
	for s in q.state.slots {
		if s.kind == .ticks {
			unsafe {
				slot := &u8(it.item) + s.offset
				*(&u32(slot + tick_ref_last_run_offset)) = q.last_run
				*(&u32(slot + tick_ref_this_run_offset)) = q.this_run
			}
		}
	}
	return it
}

// iter returns a read-only cursor; it never marks changes.
pub fn (mut q Query[D]) iter() QueryIter[D] {
	return q.cursor(false)
}

// iter_mut returns a cursor that marks every yielded row changed in each
// plain `mut:` field (D9). `Mut[T]` fields mark only on explicit writes.
pub fn (mut q Query[D]) iter_mut() QueryIter[D] {
	return q.cursor(true)
}

// enter resolves columns and filters for the next non-empty matched archetype.
fn (mut it QueryIter[D]) enter() bool {
	for it.mi < it.st.matched.len {
		mi := it.mi
		it.mi++
		a := it.world.archetypes[it.st.matched[mi]]
		if a.len() == 0 {
			continue
		}
		it.ents = a.entities
		it.row = 0
		it.len = a.len()
		n := it.st.slots.len
		for si, s in it.st.slots {
			col := it.st.cols[mi * n + si]
			if col >= 0 {
				it.base[si] = a.columns[col].data
				it.added[si] = a.columns[col].added
				it.changed[si] = a.columns[col].changed
			} else {
				it.base[si] = unsafe { nil }
			}
			if s.kind == .has {
				unsafe {
					*(&bool(&u8(it.item) + s.offset)) = col >= 0
				}
			}
		}
		for fi, f in it.st.row_filters {
			mut af := ActiveFilter{}
			for alt in f.alts {
				match alt.kind {
					.added, .changed {
						col := a.column_index(alt.id)
						if col >= 0 {
							af.ticks << if alt.kind == .added {
								a.columns[col].added
							} else {
								a.columns[col].changed
							}
						}
					}
					else {
						if term_matches(a, alt) {
							af.always = true
						}
					}
				}
			}
			it.filters[fi] = af
		}
		return true
	}
	return false
}

@[direct_array_access]
fn (it &QueryIter[D]) row_passes(row int) bool {
	for f in it.filters {
		if f.always {
			continue
		}
		mut ok := false
		for t in f.ticks {
			if is_newer(unsafe { t[row] }, it.last_run, it.this_run) {
				ok = true
				break
			}
		}
		if !ok {
			return false
		}
	}
	return true
}

// next yields the next matching row, or none at the end.
@[direct_array_access]
pub fn (mut it QueryIter[D]) next() ?D {
	for {
		if it.row >= it.len {
			if !it.enter() {
				return none
			}
		}
		row := it.row
		it.row++
		if it.filters.len > 0 && !it.row_passes(row) {
			continue
		}
		for si, s in it.st.slots {
			unsafe {
				slot := &u8(it.item) + s.offset
				match s.kind {
					.ptr {
						b := it.base[si]
						*(&voidptr(slot)) = if b != nil { b + row * s.size } else { nil }
						if it.mark && s.mark && b != nil {
							it.changed[si][row] = it.this_run
						}
					}
					.ticks {
						*(&voidptr(slot)) = it.base[si] + row * s.size
						*(&voidptr(slot + tick_ref_added_offset)) = &it.added[si][row]
						*(&voidptr(slot + tick_ref_changed_offset)) = &it.changed[si][row]
					}
					.entity {
						*(&Entity(slot)) = it.ents[row]
					}
					.has {}
				}
			}
		}
		return *it.item
	}
	return none
}

// get returns the item for one entity, or none if it does not match. It
// ignores `Added` / `Changed` filters and never marks.
pub fn (mut q Query[D]) get(e Entity) ?D {
	if !q.world.entities.contains(e) {
		return none
	}
	q.state.update(q.world)
	loc := q.world.entities.locations[e.index]
	if !q.state.is_matched[loc.archetype] {
		return none
	}
	mi := q.state.matched.index(loc.archetype)
	a := q.world.archetypes[loc.archetype]
	mut item := unsafe { &D(vcalloc(int(sizeof(D)))) }
	n := q.state.slots.len
	for si, s in q.state.slots {
		col := q.state.cols[mi * n + si]
		unsafe {
			slot := &u8(item) + s.offset
			match s.kind {
				.entity {
					*(&Entity(slot)) = e
				}
				.ptr {
					*(&voidptr(slot)) = if col >= 0 { a.columns[col].ptr(loc.row) } else { nil }
				}
				.ticks {
					c := a.columns[col]
					*(&voidptr(slot)) = c.ptr(loc.row)
					*(&voidptr(slot + tick_ref_added_offset)) = &c.added[loc.row]
					*(&voidptr(slot + tick_ref_changed_offset)) = &c.changed[loc.row]
					*(&u32(slot + tick_ref_last_run_offset)) = q.last_run
					*(&u32(slot + tick_ref_this_run_offset)) = q.this_run
				}
				.has {
					*(&bool(slot)) = col >= 0
				}
			}
		}
	}
	return *item
}

// single returns the only matching item, or an error when there are zero or
// several (T4 turns this into `Skipped`).
pub fn (mut q Query[D]) single() !D {
	mut it := q.iter()
	first := it.next() or { return error('single: no entity matches') }
	if _ := it.next() {
		return error('single: more than one entity matches')
	}
	return first
}

// count returns the number of matching entities.
pub fn (mut q Query[D]) count() int {
	q.state.update(q.world)
	if q.state.row_filters.len > 0 {
		mut n := 0
		mut it := q.iter()
		for _ in it {
			n++
		}
		return n
	}
	mut n := 0
	for id in q.state.matched {
		n += q.world.archetypes[id].len()
	}
	return n
}

// access returns the components the query reads, writes and filters on.
pub fn (q &Query[D]) access() Access {
	return q.state.access
}
