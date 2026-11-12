module ecs

// Queries (D1). One struct `D` holds data and filter fields:
//
//	struct Moving {
//		id  ecs.Entity
//		vel &Velocity            // read
//		hp  ?&Health             // optional
//		pl  ecs.With[Player]     // filter
//	mut:
//		pos &Position            // write
//	}
//
// `world.query[Q]()` returns a `QueryState[Q]` (Bevy's `QueryState`,
// used with a world); a system's `ecs.Query[Q]` field is bound to its world
// (Bevy's `Query`). Both share a non-generic `QueryPlan`, built once per
// query: the generic code classifies `D`'s fields and fills items, nothing
// else (thin shims, spec §3.5).
//
// Items are filled with typed comptime assignments (`item.$(f.name) = …`):
// V checks field mutability in user code, but comptime field access may
// assign read-only fields, `?&K` ones included.

// Slot is a field the iterator fills: an `Entity`, or a field backed by a
// component (`&K`, `?&K`, `Ref`, `Mut`, `Has`).
struct Slot {
	entity bool
	id     ComponentId
	kind   TermKind
	mark   bool // a plain `&K` or `?&K` field in `mut:`: `iter_mut` marks each row changed
	sparse bool
}

// RowFilter is an `Added`, `Changed` or `Or` term, checked per row. A plain
// filter is an `Or` with one alternative.
struct RowFilter {
	alts []Term
}

// QueryPlan is the non-generic part of a query: its terms, slots, access
// and the archetypes (and, for dense queries, tables) it matches. Matches
// are cached and extended as archetypes are created.
@[heap]
pub struct QueryPlan {
pub:
	world_id WorldId
	name     string
mut:
	terms       []Term // the fields' terms plus default-filter exclusions
	slots       []Slot
	field_slot  []int // per field of Q, in order: its slot, or -1 (filters)
	row_filters []RowFilter
	access      FilteredAccess
	dense       bool // every component involved is table-stored: iterate tables
	// match cache
	seen           int // archetypes already checked
	matched        []ArchetypeId
	is_matched     []bool // by archetype id
	matched_tables []TableId
	table_matched  []bool // by table id
}

// component_ref infers `T` from a `&K` field value and registers it.
fn component_ref[K](mut w World, _ &K) ComponentId {
	return w.register_component[K]()
}

// optional_ref infers `T` from a `?&K` field value and registers it.
fn optional_ref[K](mut w World, _ ?&K) ComponentId {
	return w.register_component[K]()
}

// component_ptr types a pointer like the `&K` field it is stored in.
@[inline]
fn component_ptr[K](_ &K, p voidptr) &K {
	return unsafe { &K(p) }
}

// optional_ptr types a pointer like the `?&K` field it is stored in: none
// when the entity has no `T`.
@[inline]
fn optional_ptr[K](_ ?&K, p voidptr) ?&K {
	if p == unsafe { nil } {
		return none
	}
	return unsafe { &K(p) }
}

// optional_next steps a `?&K` field to the next row; none stays none.
@[inline]
fn optional_next[K](o ?&K) ?&K {
	if p := o {
		return unsafe { p + 1 }
	}
	return none
}

// zeroed returns a zeroed `D`. Query structs hold `&K` fields, which V
// will not default-initialise, so items start as zeroed memory and every
// field is assigned before user code sees it.
@[inline]
fn zeroed[Q]() Q {
	return unsafe { *(&Q(vcalloc(int(sizeof(Q))))) }
}

// build_plan classifies `D`'s fields (the generic part of query creation).
fn build_plan[Q](mut w World) !&QueryPlan {
	mut plan := &QueryPlan{
		world_id: w.id
		name:     Q.name
	}
	scratch := zeroed[Q]()
	mut terms := []Term{}
	mut field_names := []string{}
	$for f in Q.fields {
		mut slot := -1
		$if f.typ is Entity {
			slot = plan.slots.len
			plan.slots << Slot{
				entity: true
			}
		} $else $if f.is_option {
			id := optional_ref(mut w, scratch.$(f.name))
			t := Term{
				kind:  .opt
				id:    id
				write: f.is_mut
			}
			terms << t
			field_names << f.name
			slot = plan.add_slot(t)
		} $else $if f.typ is QueryTerm {
			t := scratch.$(f.name).term(mut w, f.is_mut)
			terms << t
			field_names << f.name
			slot = plan.add_slot(t)
		} $else {
			id := component_ref(mut w, scratch.$(f.name))
			t := Term{
				kind:  .data
				id:    id
				write: f.is_mut
			}
			terms << t
			field_names << f.name
			slot = plan.add_slot(t)
		}
		plan.field_slot << slot
	}
	plan.finish(mut w, terms, field_names)!
	return plan
}

// add_slot records the slot of a data-bearing term and returns its index,
// or -1 for pure filters.
fn (mut plan QueryPlan) add_slot(t Term) int {
	match t.kind {
		.data, .opt, .ref, .mut_, .has {
			plan.slots << Slot{
				id:   t.id
				kind: t.kind
				mark: t.write && t.kind in [.data, .opt]
			}
			return plan.slots.len - 1
		}
		else {
			return -1
		}
	}
}

// finish is the non-generic rest of query creation: access, conflicts
// within the query, default query filters, row filters and density.
fn (mut plan QueryPlan) finish(mut w World, terms []Term, field_names []string) ! {
	// Two fields of one component, at least one written, alias (Bevy's
	// B0001 check inside one query, query/mod.rs:518).
	for i, a in terms {
		for j in i + 1 .. terms.len {
			b := terms[j]
			if a.kind in [.data, .opt, .ref, .mut_] && b.kind in [.data, .opt, .ref, .mut_]
				&& a.id == b.id && (a.write || b.write) {
				name := w.components.info(a.id).name
				return EcsError{
					message: '&mut ${name} conflicts with a previous access in this query (fields `${field_names[i]}` and `${field_names[j]}` of ${plan.name}). Shared access cannot coincide with exclusive access.'
				}
			}
		}
	}
	for t in terms {
		term_access(mut plan.access, t)
		plan.terms << t
		match t.kind {
			.added, .changed {
				plan.row_filters << RowFilter{
					alts: [t]
				}
			}
			.or_ {
				if t.alts.any(it.kind in [.added, .changed]) {
					plan.row_filters << RowFilter{
						alts: t.alts
					}
				}
			}
			else {}
		}
	}
	if filters := w.get_resource[DefaultQueryFilters]() {
		for id in filters.disabling {
			if !plan.access.contains(id) {
				plan.access.and_without(id)
				plan.terms << Term{
					kind: .without
					id:   id
				}
			}
		}
	}
	plan.dense = true
	for t in plan.terms {
		if !plan.term_is_dense(w, t) {
			plan.dense = false
		}
	}
	for mut s in plan.slots {
		if !s.entity && w.components.info(s.id).storage == .sparse_set {
			unsafe {
				s.sparse = true
			}
		}
	}
}

fn (plan &QueryPlan) term_is_dense(w &World, t Term) bool {
	if t.kind == .or_ {
		return t.alts.all(plan.term_is_dense(w, it))
	}
	return w.components.info(t.id).storage == .table
}

// is_dense reports whether the query iterates tables (every component it
// involves is table-stored) rather than archetypes.
pub fn (plan &QueryPlan) is_dense() bool {
	return plan.dense
}

// access returns the query's access set.
pub fn (plan &QueryPlan) access() &FilteredAccess {
	return &plan.access
}

// update checks archetypes created since the last call; each archetype is
// checked once (archetypes are never removed).
fn (mut plan QueryPlan) update(w &World) {
	all := w.archetypes.all()
	for plan.seen < all.len {
		a := all[plan.seen]
		plan.seen++
		plan.is_matched << false
		if !plan.terms.all(term_matches(a, it)) {
			continue
		}
		plan.is_matched[a.id] = true
		plan.matched << a.id
		if plan.dense {
			for plan.table_matched.len <= int(a.table_id) {
				plan.table_matched << false
			}
			if !plan.table_matched[a.table_id] {
				plan.table_matched[a.table_id] = true
				plan.matched_tables << a.table_id
			}
		}
	}
}

// check_world panics when `w` is not the world the query was made for, as
// Bevy does.
fn (plan &QueryPlan) check_world(w &World) {
	plan.try_check_world(w) or { panic(err) }
}

// try_check_world returns the world-mismatch error instead of panicking.
pub fn (plan &QueryPlan) try_check_world(w &World) ! {
	if plan.world_id != w.id {
		return error('Encountered a mismatched World. This QueryState (${plan.name}) was created from ${plan.world_id}, but a method was called using ${w.id}.')
	}
}

// matches_entity reports whether spawned `e` (at `loc`) matches the query's
// archetype terms.
fn (plan &QueryPlan) matches_location(loc EntityLocation) bool {
	return int(loc.archetype_id) < plan.is_matched.len && plan.is_matched[loc.archetype_id]
}

// view returns the column view of slot `s` for entity `e` at `loc`.
fn (plan &QueryPlan) view(w &World, s Slot, e Entity, loc EntityLocation, last_run u32, this_run u32) ColumnView {
	if !s.sparse {
		if col := w.tables.get(loc.table_id).get_column(s.id) {
			return ColumnView{
				data:     col.ptr(loc.table_row)
				added:    unsafe { &col.added[loc.table_row] }
				changed:  unsafe { &col.changed[loc.table_row] }
				present:  true
				last_run: last_run
				this_run: this_run
			}
		}
	} else if set := w.sparse_sets.get(s.id) {
		if row := set.dense_row(e) {
			return ColumnView{
				data:     set.dense.ptr(row)
				added:    unsafe { &set.dense.added[row] }
				changed:  unsafe { &set.dense.changed[row] }
				present:  true
				last_run: last_run
				this_run: this_run
			}
		}
	}
	return ColumnView{
		data:     unsafe { nil }
		last_run: last_run
		this_run: this_run
	}
}

// fill_entity points every field of `item` at entity `e`'s components.
fn fill_entity[Q](mut item Q, plan &QueryPlan, w &World, e Entity, loc EntityLocation, last_run u32, this_run u32) {
	mut fi := 0
	$for f in Q.fields {
		si := plan.field_slot[fi]
		fi++
		$if f.typ is Entity {
			item.$(f.name) = e
		} $else {
			if si >= 0 {
				view := plan.view(w, plan.slots[si], e, loc, last_run, this_run)
				$if f.is_option {
					item.$(f.name) = optional_ptr(item.$(f.name), view.data)
				} $else $if f.typ is QueryTerm {
					item.$(f.name).reset(view)
				} $else {
					item.$(f.name) = component_ptr(item.$(f.name), view.data)
				}
			}
		}
	}
}

// row_passes reports whether `e` passes the `Added` / `Changed` filters.
fn (plan &QueryPlan) row_passes(w &World, e Entity, loc EntityLocation, last_run u32, this_run u32) bool {
	arch := w.archetypes.get(loc.archetype_id)
	for f in plan.row_filters {
		mut ok := false
		for alt in f.alts {
			match alt.kind {
				.added, .changed {
					if ticks := w.ticks_by_id(e, alt.id) {
						tick := if alt.kind == .added { ticks.added } else { ticks.changed }
						if tick_is_newer(tick, last_run, this_run) {
							ok = true
						}
					}
				}
				else {
					if term_matches(arch, alt) {
						ok = true
					}
				}
			}
			if ok {
				break
			}
		}
		if !ok {
			return false
		}
	}
	return true
}

// mark_entity marks `e`'s plain `mut:` fields changed at `tick`.
fn (plan &QueryPlan) mark_entity(mut w World, e Entity, loc EntityLocation, tick u32) {
	for s in plan.slots {
		if !s.mark {
			continue
		}
		view := plan.view(w, s, e, loc, 0, 0)
		if view.present {
			unsafe {
				*view.changed = tick
			}
		}
	}
}

// QueryState is a query used with a world passed to each call (Bevy's
// `QueryState`, from `world.query::<Q>()`). Changes count from the world's
// last change tick.
pub struct QueryState[Q] {
pub:
	plan &QueryPlan
}

// query returns the query state for `D`, matching every archetype that
// exists now and, on later calls, those created since. It panics when two
// fields of `D` alias (one writing a component another reads).
pub fn (mut w World) query[Q]() QueryState[Q] {
	return w.try_query[Q]() or { panic(err) }
}

// try_query is `query` returning the aliasing error instead of panicking.
pub fn (mut w World) try_query[Q]() !QueryState[Q] {
	plan := build_plan[Q](mut w)!
	return QueryState[Q]{
		plan: plan
	}
}

// query_with returns a `Query[Q]` bound to `w`, as a system would see it,
// with explicit change ticks.
pub fn (qs QueryState[Q]) query_with(w &World, last_run u32, this_run u32) Query[Q] {
	qs.plan.check_world(w)
	return Query[Q]{
		plan:     qs.plan
		world:    w
		last_run: last_run
		this_run: this_run
	}
}

// query returns a `Query[Q]` bound to `w`, with the world's ticks.
pub fn (qs QueryState[Q]) query(w &World) Query[Q] {
	return qs.query_with(w, w.last_change_tick, w.change_tick)
}

// iter returns a read-only cursor over `w`.
pub fn (qs QueryState[Q]) iter(w &World) QueryIter[Q] {
	mut q := qs.query(w)
	return q.iter()
}

// iter_mut returns a cursor over `w` that marks plain `mut:` fields changed.
pub fn (qs QueryState[Q]) iter_mut(mut w World) QueryIter[Q] {
	mut q := qs.query(w)
	return q.iter_mut()
}

// get returns `e`'s item.
pub fn (qs QueryState[Q]) get(w &World, e Entity) !Q {
	mut q := qs.query(w)
	return q.get(e)
}

// get_mut returns `e`'s item and marks its plain `mut:` fields changed.
pub fn (qs QueryState[Q]) get_mut(mut w World, e Entity) !Q {
	mut q := qs.query(w)
	return q.get_mut(e)
}

// get_many returns the items of `entities`, in order.
pub fn (qs QueryState[Q]) get_many(w &World, entities []Entity) ![]Q {
	mut q := qs.query(w)
	return q.get_many(entities)
}

// get_many_mut is `get_many` for writing; an entity listed twice is
// `AliasedMutability`.
pub fn (qs QueryState[Q]) get_many_mut(mut w World, entities []Entity) ![]Q {
	mut q := qs.query(w)
	return q.get_many_mut(entities)
}

// single returns the only matching item.
pub fn (qs QueryState[Q]) single(w &World) !Q {
	mut q := qs.query(w)
	return q.single()
}

// count returns the number of matching entities.
pub fn (qs QueryState[Q]) count(w &World) int {
	mut q := qs.query(w)
	return q.count()
}

// is_empty reports whether no entity matches.
pub fn (qs QueryState[Q]) is_empty(w &World) bool {
	mut q := qs.query(w)
	return q.is_empty()
}

// contains reports whether `e` matches.
pub fn (qs QueryState[Q]) contains(w &World, e Entity) bool {
	mut q := qs.query(w)
	return q.contains(e)
}

// is_dense reports whether the query iterates tables.
pub fn (qs QueryState[Q]) is_dense() bool {
	return qs.plan.dense
}

// Query iterates the entities whose components match `D` in one world: a
// system param (T7a) or `QueryState.query(w)`.
pub struct Query[Q] {
mut:
	plan     &QueryPlan = unsafe { nil }
	world    &World     = unsafe { nil }
	last_run u32
	this_run u32
}

// iter returns a read-only cursor; it never marks changes.
pub fn (mut q Query[Q]) iter() QueryIter[Q] {
	return q.cursor(false)
}

// iter_mut returns a cursor that marks every yielded row changed in each
// plain `mut:` field (D9). `Mut[K]` fields mark only on explicit writes.
pub fn (mut q Query[Q]) iter_mut() QueryIter[Q] {
	return q.cursor(true)
}

fn (mut q Query[Q]) cursor(mark bool) QueryIter[Q] {
	q.plan.update(q.world)
	return QueryIter[Q]{
		plan:     q.plan
		world:    q.world
		item:     zeroed[Q]()
		last_run: q.last_run
		this_run: q.this_run
		mark:     mark
	}
}

// get returns `e`'s item, or `QueryEntityError` (`not_spawned`,
// `query_does_not_match`).
pub fn (mut q Query[Q]) get(e Entity) !Q {
	return q.get_item(e, false)
}

// get_mut returns `e`'s item and marks its plain `mut:` fields changed.
pub fn (mut q Query[Q]) get_mut(e Entity) !Q {
	return q.get_item(e, true)
}

fn (mut q Query[Q]) get_item(e Entity, mark bool) !Q {
	loc := q.world.entities.get_spawned(e) or {
		return QueryEntityError{
			kind:   .not_spawned
			entity: e
			cause:  err
		}
	}
	q.plan.update(q.world)
	if !q.plan.matches_location(loc)
		|| !q.plan.row_passes(q.world, e, loc, q.last_run, q.this_run) {
		return QueryEntityError{
			kind:         .query_does_not_match
			entity:       e
			archetype_id: loc.archetype_id
		}
	}
	mut item := zeroed[Q]()
	fill_entity[Q](mut item, q.plan, q.world, e, loc, q.last_run, q.this_run)
	if mark {
		q.plan.mark_entity(mut q.world, e, loc, q.this_run)
	}
	return item
}

// get_many returns the items of `entities`, in order; the same entity may
// appear more than once.
pub fn (mut q Query[Q]) get_many(entities []Entity) ![]Q {
	mut out := []Q{cap: entities.len}
	for e in entities {
		out << q.get(e)!
	}
	return out
}

// get_many_mut is `get_many` for writing; an entity listed twice is
// `AliasedMutability`.
pub fn (mut q Query[Q]) get_many_mut(entities []Entity) ![]Q {
	for i, a in entities {
		for b in entities[..i] {
			if a == b {
				return QueryEntityError{
					kind:   .aliased_mutability
					entity: a
				}
			}
		}
	}
	mut out := []Q{cap: entities.len}
	for e in entities {
		out << q.get_mut(e)!
	}
	return out
}

// single returns the only matching item, or `QuerySingleError`.
pub fn (mut q Query[Q]) single() !Q {
	return q.single_item(false)
}

// single_mut is `single` for writing.
pub fn (mut q Query[Q]) single_mut() !Q {
	return q.single_item(true)
}

fn (mut q Query[Q]) single_item(mark bool) !Q {
	mut it := q.cursor(mark)
	first := it.next() or {
		return QuerySingleError{
			kind:  .no_entities
			query: q.plan.name
		}
	}
	if _ := it.next() {
		return QuerySingleError{
			kind:  .multiple_entities
			query: q.plan.name
		}
	}
	return first
}

// count returns the number of matching entities.
pub fn (mut q Query[Q]) count() int {
	q.plan.update(q.world)
	if q.plan.row_filters.len > 0 {
		mut n := 0
		mut it := q.iter()
		for _ in it {
			n++
		}
		return n
	}
	mut n := 0
	for id in q.plan.matched {
		n += int(q.world.archetypes.get(id).len())
	}
	return n
}

// is_empty reports whether no entity matches.
pub fn (mut q Query[Q]) is_empty() bool {
	mut it := q.iter()
	if _ := it.next() {
		return false
	}
	return true
}

// contains reports whether `e` matches.
pub fn (mut q Query[Q]) contains(e Entity) bool {
	q.get(e) or { return false }
	return true
}

// QueryIter is the cursor: `for m in q.iter() {}` or `for mut m in
// q.iter_mut() {}`. A dense query walks matched tables, stepping every
// pointer field by one element per row; any other query walks matched
// archetypes and looks each entity's components up.
pub struct QueryIter[Q] {
mut:
	plan     &QueryPlan
	world    &World
	item     Q
	mi       int // next matched table or archetype
	row      int = -1
	len      int
	table    &Table     = unsafe { nil }
	arch     &Archetype = unsafe { nil }
	last_run u32
	this_run u32
	mark     bool
	// last_entity is the entity of the item `next` last returned.
	last_entity Entity
}

// enter moves to the next non-empty matched table (dense) or archetype.
fn (mut it QueryIter[Q]) enter() bool {
	if it.plan.dense {
		for it.mi < it.plan.matched_tables.len {
			t := it.world.tables.get(it.plan.matched_tables[it.mi])
			it.mi++
			if t.entity_count() == 0 {
				continue
			}
			it.table = t
			it.len = int(t.entity_count())
			it.row = 0
			fill_table_row[Q](mut it.item, it.plan, t, 0, it.last_run, it.this_run)
			return true
		}
		return false
	}
	for it.mi < it.plan.matched.len {
		a := it.world.archetypes.get(it.plan.matched[it.mi])
		it.mi++
		if a.len() == 0 {
			continue
		}
		it.arch = a
		it.len = int(a.len())
		it.row = 0
		return true
	}
	return false
}

// fill_table_row points every field of `item` at `row` of table `t`.
fn fill_table_row[Q](mut item Q, plan &QueryPlan, t &Table, row u32, last_run u32, this_run u32) {
	mut fi := 0
	$for f in Q.fields {
		si := plan.field_slot[fi]
		fi++
		$if f.typ is Entity {
		} $else {
			if si >= 0 {
				view := if col := t.get_column(plan.slots[si].id) {
					ColumnView{
						data:     col.ptr(row)
						added:    unsafe { &col.added[row] }
						changed:  unsafe { &col.changed[row] }
						present:  true
						last_run: last_run
						this_run: this_run
					}
				} else {
					ColumnView{
						data:     unsafe { nil }
						last_run: last_run
						this_run: this_run
					}
				}
				$if f.is_option {
					item.$(f.name) = optional_ptr(item.$(f.name), view.data)
				} $else $if f.typ is QueryTerm {
					item.$(f.name).reset(view)
				} $else {
					item.$(f.name) = component_ptr(item.$(f.name), view.data)
				}
			}
		}
	}
}

// advance_item steps every per-row field to the next table row.
fn (mut it QueryIter[Q]) advance_item() {
	$for f in Q.fields {
		$if f.typ is Entity {
		} $else $if f.is_option {
			it.item.$(f.name) = optional_next(it.item.$(f.name))
		} $else $if f.typ is QueryTerm {
			it.item.$(f.name).advance()
		} $else {
			it.item.$(f.name) = unsafe { it.item.$(f.name) + 1 }
		}
	}
}

// next yields the next matching row, or none at the end.
pub fn (mut it QueryIter[Q]) next() ?Q {
	for {
		it.row++
		if it.row >= it.len {
			if !it.enter() {
				return none
			}
		} else if it.plan.dense {
			it.advance_item()
		}
		e, loc := it.current()
		if !it.plan.dense {
			fill_entity[Q](mut it.item, it.plan, it.world, e, loc, it.last_run, it.this_run)
		}
		if it.plan.row_filters.len > 0
			&& !it.plan.row_passes(it.world, e, loc, it.last_run, it.this_run) {
			continue
		}
		if it.mark {
			it.plan.mark_entity(mut it.world, e, loc, it.this_run)
		}
		$for f in Q.fields {
			$if f.typ is Entity {
				it.item.$(f.name) = e
			}
		}
		it.last_entity = e
		return it.item
	}
	return none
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

// current returns the entity at the cursor and its location.
fn (it &QueryIter[Q]) current() (Entity, EntityLocation) {
	e := if it.plan.dense {
		it.table.entities[it.row]
	} else {
		it.arch.entities[it.row].entity
	}
	loc := it.world.entities.get_spawned(e) or { panic(err) }
	return e, loc
}

// QueryEntityErrorKind says why a query could not return an entity's item.
pub enum QueryEntityErrorKind {
	query_does_not_match
	not_spawned
	aliased_mutability
}

// QueryEntityError is Bevy's `QueryEntityError`.
pub struct QueryEntityError {
	Error
pub:
	kind         QueryEntityErrorKind
	entity       Entity
	archetype_id ArchetypeId
	cause        ?IError
}

// msg is Bevy's message.
pub fn (e QueryEntityError) msg() string {
	return match e.kind {
		.query_does_not_match {
			'The query does not match entity ${e.entity}'
		}
		.not_spawned {
			if c := e.cause {
				c.msg()
			} else {
				'The entity with ID ${e.entity} is not spawned.'
			}
		}
		.aliased_mutability {
			'The entity with ID ${e.entity} was requested mutably more than once'
		}
	}
}

// QuerySingleErrorKind says why `single` failed.
pub enum QuerySingleErrorKind {
	no_entities
	multiple_entities
}

// QuerySingleError is Bevy's `QuerySingleError`.
pub struct QuerySingleError {
	Error
pub:
	kind  QuerySingleErrorKind
	query string
}

// msg is Bevy's message.
pub fn (e QuerySingleError) msg() string {
	return match e.kind {
		.no_entities { 'No entities fit the query ${e.query}' }
		.multiple_entities { 'Multiple entities fit the query ${e.query}' }
	}
}

// despawn_all despawns every entity matching filter struct `F` (Bevy's
// `despawn_all::<Q>()`).
pub fn (mut w World) despawn_all[Q]() {
	qs := w.query[Q]()
	mut doomed := []Entity{}
	mut cursor := qs.iter(w)
	for {
		cursor.next() or { break }
		doomed << cursor.last_entity
	}
	for e in doomed {
		w.despawn(e)
	}
}

// despawn_all_where despawns every entity matching `D` for which `cond`
// returns true.
pub fn (mut w World) despawn_all_where[Q](cond fn (Q) bool) {
	qs := w.query[Q]()
	mut doomed := []Entity{}
	mut cursor := qs.iter(w)
	for {
		item := cursor.next() or { break }
		if cond(item) {
			doomed << cursor.last_entity
		}
	}
	for e in doomed {
		w.despawn(e)
	}
}
