module ecs

// Query terms (D1). Every query field that is not a plain `&K`, an
// optional `?&K` or an `Entity` is one of these types. They implement
// `QueryTerm`, which is how `Query[D]` recognises them: `$if f.typ is
// QueryTerm` matches generic structs, while `$if f.typ is With` would never
// match `With[K]` (Phase 0).
//
// Terms that carry data (`Has`, and `Ref` / `Mut` in change_detection.v)
// fill themselves from a `ColumnView` (`reset`) and step to the next row
// (`advance`).

// TermKind says how a query field takes part in matching and iteration.
pub enum TermKind {
	data    // `&K`: required, pointer per row
	opt     // `?&K`: optional, pointer per row or none
	has     // `Has[K]`: bool per archetype
	ref     // `Ref[K]`: required, pointer per row, tick-aware read
	mut_    // `Mut[K]`: required, pointer per row, explicit change marking
	with    // `With[K]`: required, no data
	without // `Without[K]`: excluded
	added   // `Added[K]`: required, row filter on ticks
	changed // `Changed[K]`: required, row filter on ticks
	or_     // `Or[N]`: any of the alternatives
	and_    // a plain struct of filters inside an `Or`: all of them
	allow   // `Allow[K]`: matches with or without `K`, lifting its default filter
}

// Term is one query field after classification.
pub struct Term {
pub:
	kind  TermKind
	id    ComponentId
	write bool
	alts  []Term
}

// QueryTerm is implemented by every wrapper and filter type. It is a
// marker: queries only test `$if f.typ is QueryTerm` and call the methods
// on the concrete field type, which has
//   `term(mut w World, write bool) Term` (how it takes part in matching),
//   `reset(c ColumnView)` (points a wrapper at a row) and
//   `advance_by(n int)` (moves it `n` rows along its table; filters do
//   nothing).
// The interface declares only `query_term`, which nothing calls: the
// compiler checks every used generic method whose name an interface
// declares by scanning all used functions per specialization, which with
// the three real names cost over 2 GB of compiler memory per example build.
pub interface QueryTerm {
	query_term()
}

// ColumnView is one component of one entity, for `reset`: its value and
// tick pointers (nil when absent) and the ticks of the run.
pub struct ColumnView {
pub:
	data            voidptr
	added           &u32 = unsafe { nil }
	changed         &u32 = unsafe { nil }
	present         bool
	last_run        u32
	this_run        u32
	reference_write ReferenceWriteAccess
}

// With matches entities that have `T`.
pub struct With[K] {}

// advance_by does nothing: filters hold no per-row data.
pub fn (mut _ With[K]) advance_by(n int) {}

// reset does nothing: filters hold no per-row data.
pub fn (mut _ With[K]) reset(c ColumnView) {}

// query_term marks `With[K]` as a QueryTerm; it is never called.
pub fn (_ With[K]) query_term() {}

// term describes this field to `Query[D]`.
pub fn (_ With[K]) term(mut w World, write bool) Term {
	return Term{
		kind: .with
		id:   w.components.register_with(typeof[K]().idx, component_descriptor[K])
	}
}

// Without matches entities that do not have `T`.
pub struct Without[K] {}

// advance_by does nothing: filters hold no per-row data.
pub fn (mut _ Without[K]) advance_by(n int) {}

// reset does nothing: filters hold no per-row data.
pub fn (mut _ Without[K]) reset(c ColumnView) {}

// query_term marks `Without[K]` as a QueryTerm; it is never called.
pub fn (_ Without[K]) query_term() {}

// term describes this field to `Query[D]`.
pub fn (_ Without[K]) term(mut w World, write bool) Term {
	return Term{
		kind: .without
		id:   w.components.register_with(typeof[K]().idx, component_descriptor[K])
	}
}

// Added matches rows whose `T` was added since the system last ran.
pub struct Added[K] {}

// advance_by does nothing: the row filter reads ticks separately.
pub fn (mut _ Added[K]) advance_by(n int) {}

// reset does nothing: the row filter reads ticks separately.
pub fn (mut _ Added[K]) reset(c ColumnView) {}

// query_term marks `Added[K]` as a QueryTerm; it is never called.
pub fn (_ Added[K]) query_term() {}

// term describes this field to `Query[D]`.
pub fn (_ Added[K]) term(mut w World, write bool) Term {
	return Term{
		kind: .added
		id:   w.components.register_with(typeof[K]().idx, component_descriptor[K])
	}
}

// Changed matches rows whose `T` changed (or was added) since the system
// last ran.
pub struct Changed[K] {}

// advance_by does nothing: the row filter reads ticks separately.
pub fn (mut _ Changed[K]) advance_by(n int) {}

// reset does nothing: the row filter reads ticks separately.
pub fn (mut _ Changed[K]) reset(c ColumnView) {}

// query_term marks `Changed[K]` as a QueryTerm; it is never called.
pub fn (_ Changed[K]) query_term() {}

// term describes this field to `Query[D]`.
pub fn (_ Changed[K]) term(mut w World, write bool) Term {
	return Term{
		kind: .changed
		id:   w.components.register_with(typeof[K]().idx, component_descriptor[K])
	}
}

// Or matches when any field of `S` matches. `S` is a struct whose fields are
// filters (`With`, `Without`, `Added`, `Changed`, nested `Or`):
//
//	struct AOrB {
//		a ecs.With[A]
//		b ecs.With[B]
//	}
//
//	struct Q {
//		either ecs.Or[AOrB]
//	}
pub struct Or[N] {}

// advance_by does nothing: the row filter reads ticks separately.
pub fn (mut _ Or[N]) advance_by(n int) {}

// reset does nothing: the row filter reads ticks separately.
pub fn (mut _ Or[N]) reset(c ColumnView) {}

// query_term marks `Or[N]` as a QueryTerm; it is never called.
pub fn (_ Or[N]) query_term() {}

// term describes this field to `Query[Q]`. A field of `N` that is a plain
// struct of filters is one alternative needing all of them (a Rust tuple
// inside `Or<(..)>`); an empty struct matches everything.
pub fn (_ Or[N]) term(mut w World, write bool) Term {
	s := N{}
	mut alts := []Term{}
	$for f in N.fields {
		$if f.typ is QueryTerm {
			alts << s.$(f.name).term(mut w, false)
		} $else $if f.typ is $struct {
			alts << group_term(mut w, s.$(f.name))
		}
	}
	return Term{
		kind: .or_
		alts: alts
	}
}

// group_term is the conjunction of the filter fields of `g`.
fn group_term[G](mut w World, g G) Term {
	mut alts := []Term{}
	$for f in G.fields {
		$if f.typ is QueryTerm {
			alts << g.$(f.name).term(mut w, false)
		} $else $if f.typ is $struct {
			alts << group_term(mut w, g.$(f.name))
		}
	}
	return Term{
		kind: .and_
		alts: alts
	}
}

// Has reports whether the entity has `T`, without accessing it. Read it as
// `m.flag.value`.
pub struct Has[K] {
pub:
	value bool
}

// advance_by does nothing: `Has` is constant per archetype.
pub fn (mut _ Has[K]) advance_by(n int) {}

// reset records whether the entity has `T`.
pub fn (mut h Has[K]) reset(c ColumnView) {
	h.value = c.present
}

// query_term marks `Has[K]` as a QueryTerm; it is never called.
pub fn (_ Has[K]) query_term() {}

// term describes this field to `Query[D]`.
pub fn (_ Has[K]) term(mut w World, write bool) Term {
	return Term{
		kind: .has
		id:   w.components.register_with(typeof[K]().idx, component_descriptor[K])
	}
}

// term_matches reports whether archetype `a` satisfies term `t`.
fn term_matches(a &Archetype, t Term) bool {
	return match t.kind {
		.data, .ref, .mut_, .with, .added, .changed { a.contains(t.id) }
		.without { !a.contains(t.id) }
		.opt, .has, .allow { true }
		.or_ { t.alts.any(term_matches(a, it)) }
		.and_ { t.alts.all(term_matches(a, it)) }
	}
}

// Allow matches entities with or without `K`, and lifts the default query
// filter on `K` (Bevy's `Allow<T>`): `Query` with an `Allow[Disabled]`
// field sees disabled entities too.
pub struct Allow[K] {}

// advance_by does nothing: filters hold no per-row data.
pub fn (mut _ Allow[K]) advance_by(n int) {}

// reset does nothing: filters hold no per-row data.
pub fn (mut _ Allow[K]) reset(c ColumnView) {}

// query_term marks `Allow[K]` as a QueryTerm; it is never called.
pub fn (_ Allow[K]) query_term() {}

// term describes this field to `Query[D]`.
pub fn (_ Allow[K]) term(mut w World, write bool) Term {
	return Term{
		kind: .allow
		id:   w.components.register_with(typeof[K]().idx, component_descriptor[K])
	}
}
