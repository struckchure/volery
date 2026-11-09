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
	ptr // `&T`, `Opt[T]`, `Ref[T]`, `Mut[T]`: a pointer at the field offset
	has // `Has[T]`: a bool at the field offset
}

// Slot is a field the iterator writes.
struct Slot {
	kind     SlotKind
	offset   int
	id       ComponentId
	size     int
	required bool
}

@[heap]
struct QueryState {
mut:
	terms      []Term
	slots      []Slot
	access     Access
	matched    []u32  // archetype ids, in creation order
	is_matched []bool // by archetype id
	cols       []int  // matched index * slots.len + slot index → column, or -1
	seen       int    // archetypes already checked
}

// Query iterates the entities whose components match `D`.
pub struct Query[D] {
mut:
	state &QueryState = unsafe { nil }
	world &World      = unsafe { nil }
}

// component_ref infers `T` from a `&T` field value and returns its id.
fn component_ref[T](mut w World, _ &T) ComponentId {
	return w.component_id[T]()
}

// Query.new builds the query state for `D` in `w`.
pub fn Query.new[D](mut w World) Query[D] {
	return Query[D]{
		state: new_query_state[D](mut w)
		world: w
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
				kind:     .ptr
				offset:   off
				id:       t.id
				size:     size
				required: t.kind != .opt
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
		}
		.or_ {
			for alt in t.alts {
				if alt.kind in [.added, .changed] {
					add_unique(mut st.access.reads, alt.id)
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

// QueryIter is the cursor: `for m in q.iter() {}` or `for mut m in
// q.iter_mut() {}`. Each row bumps every pointer field by its component size.
pub struct QueryIter[D] {
mut:
	st    &QueryState
	world &World
	item  &D
	cur   []&u8 // current pointer per slot (nil for absent optional columns)
	ents  []Entity
	mi    int // next matched archetype
	row   int
	len   int
}

// iter returns a read-only cursor.
pub fn (mut q Query[D]) iter() QueryIter[D] {
	q.state.update(q.world)
	return QueryIter[D]{
		st:    q.state
		world: q.world
		item:  unsafe { &D(vcalloc(int(sizeof(D)))) }
		cur:   []&u8{len: q.state.slots.len, init: unsafe { nil }}
	}
}

// iter_mut returns a cursor for systems that write; T5 adds change marking.
pub fn (mut q Query[D]) iter_mut() QueryIter[D] {
	return q.iter()
}

// enter points every slot at row 0 of the next non-empty matched archetype.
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
			unsafe {
				slot := &u8(it.item) + s.offset
				match s.kind {
					.entity {}
					.ptr {
						it.cur[si] = if col >= 0 { a.columns[col].data } else { nil }
						*(&voidptr(slot)) = it.cur[si]
					}
					.has {
						*(&bool(slot)) = col >= 0
					}
				}
			}
		}
		return true
	}
	return false
}

// next yields the next row, or none at the end.
@[direct_array_access]
pub fn (mut it QueryIter[D]) next() ?D {
	if it.row >= it.len {
		if !it.enter() {
			return none
		}
	} else {
		for si, s in it.st.slots {
			if s.kind == .ptr && it.cur[si] != unsafe { nil } {
				unsafe {
					it.cur[si] = it.cur[si] + s.size
					*(&voidptr(&u8(it.item) + s.offset)) = it.cur[si]
				}
			}
		}
	}
	for s in it.st.slots {
		if s.kind == .entity {
			unsafe {
				*(&Entity(&u8(it.item) + s.offset)) = it.ents[it.row]
			}
		}
	}
	it.row++
	return *it.item
}

// get returns the item for one entity, or none if it does not match.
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
