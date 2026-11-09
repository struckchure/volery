// Query terms (spec §3.7 Q1). Every query field that is not a plain `&T` or
// an `Entity` is one of these types. They implement `QueryTerm`, which is
// how `Query[D]` recognises them: `$if f.typ is QueryTerm` matches generic
// structs, while `$if f.typ is With` would never match `With[T]` (T2).
//
// Wrappers that carry data (`Opt`, `Has`, `Ref`, `Mut`) keep their payload
// at offset 0, so the query writes it directly into the item.
module ecs

// TermKind says how a query field takes part in matching and iteration.
pub enum TermKind {
	data    // `&T`: required, pointer per row
	opt     // `Opt[T]`: optional, pointer per row or nil
	has     // `Has[T]`: bool per archetype
	ref     // `Ref[T]`: required, pointer per row, tick-aware read (T5)
	mut_    // `Mut[T]`: required, pointer per row, explicit change marking (T5)
	with    // `With[T]`: required, no data
	without // `Without[T]`: excluded
	added   // `Added[T]`: required, row filter on ticks (T5)
	changed // `Changed[T]`: required, row filter on ticks (T5)
	or_     // `Or[S]`: any of the alternatives
}

// Term is one query field after classification.
pub struct Term {
pub:
	kind  TermKind
	id    ComponentId
	write bool
	alts  []Term
}

// QueryTerm is implemented by every wrapper and filter type.
pub interface QueryTerm {
	term(mut w World, write bool) Term
}

// With matches entities that have `T`.
pub struct With[T] {}

// term describes this field to `Query[D]`.
pub fn (_ With[T]) term(mut w World, write bool) Term {
	return Term{
		kind: .with
		id:   w.component_id[T]()
	}
}

// Without matches entities that do not have `T`.
pub struct Without[T] {}

// term describes this field to `Query[D]`.
pub fn (_ Without[T]) term(mut w World, write bool) Term {
	return Term{
		kind: .without
		id:   w.component_id[T]()
	}
}

// Added matches rows whose `T` was added since the system last ran (T5).
pub struct Added[T] {}

// term describes this field to `Query[D]`.
pub fn (_ Added[T]) term(mut w World, write bool) Term {
	return Term{
		kind: .added
		id:   w.component_id[T]()
	}
}

// Changed matches rows whose `T` changed since the system last ran (T5).
pub struct Changed[T] {}

// term describes this field to `Query[D]`.
pub fn (_ Changed[T]) term(mut w World, write bool) Term {
	return Term{
		kind: .changed
		id:   w.component_id[T]()
	}
}

// Or matches when any field of `S` matches. `S` is a struct whose fields are
// filters: `either ecs.Or[struct { a ecs.With[A] b ecs.With[B] }]`, or a
// named struct.
pub struct Or[S] {}

// term describes this field to `Query[D]`.
pub fn (_ Or[S]) term(mut w World, write bool) Term {
	s := S{}
	mut alts := []Term{}
	$for f in S.fields {
		$if f.typ is QueryTerm {
			alts << s.$(f.name).term(mut w, false)
		}
	}
	return Term{
		kind: .or_
		alts: alts
	}
}

// Opt is an optional component. V cannot take the address of a `?&T` field
// or write a read-only one, so optional components use this wrapper instead
// of `?&T` (T3b finding). In the `mut:` section it gives write access.
pub struct Opt[T] {
	ptr &T = unsafe { nil }
}

// term describes this field to `Query[D]`.
pub fn (_ Opt[T]) term(mut w World, write bool) Term {
	return Term{
		kind:  .opt
		id:    w.component_id[T]()
		write: write
	}
}

// get returns the component, or none when the entity does not have it.
pub fn (o Opt[T]) get() ?&T {
	if o.ptr == unsafe { nil } {
		return none
	}
	return o.ptr
}

// Has reports whether the entity has `T`, without accessing it.
pub struct Has[T] {
pub:
	value bool
}

// term describes this field to `Query[D]`.
pub fn (_ Has[T]) term(mut w World, write bool) Term {
	return Term{
		kind: .has
		id:   w.component_id[T]()
	}
}

// Ref is a read-only component with access to its change ticks (T5).
pub struct Ref[T] {
	ptr &T = unsafe { nil }
}

// term describes this field to `Query[D]`.
pub fn (_ Ref[T]) term(mut w World, write bool) Term {
	return Term{
		kind: .ref
		id:   w.component_id[T]()
	}
}

// get returns the component.
pub fn (r Ref[T]) get() &T {
	return r.ptr
}

// Mut is a writable component that marks changes only on explicit writes
// (D9, T5). It always takes write access; put it in the `mut:` section.
pub struct Mut[T] {
	ptr &T = unsafe { nil }
}

// term describes this field to `Query[D]`.
pub fn (_ Mut[T]) term(mut w World, write bool) Term {
	return Term{
		kind:  .mut_
		id:    w.component_id[T]()
		write: true
	}
}

// get reads the component without marking it changed.
pub fn (m Mut[T]) get() &T {
	return m.ptr
}

// get_mut returns the component for writing. T5 adds change marking.
pub fn (mut m Mut[T]) get_mut() &T {
	return m.ptr
}
