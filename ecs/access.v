module ecs

// Access sets (Bevy's query/access.rs). `Access` lists the components a
// query or system reads and writes, plus "archetypal" ones it only checks
// for (`Has`). `FilteredAccess` adds the filters that decide which entities
// it can see, in disjunctive normal form: a list of clauses, each a set of
// required (`with`) and excluded (`without`) components. An entity is
// visible when it matches any clause. Two accesses conflict when one writes
// what the other touches, unless every pair of clauses is provably disjoint
// (T5b).

// Access is the component part of an access set.
pub struct Access {
pub mut:
	reads      []ComponentId
	writes     []ComponentId
	archetypal []ComponentId
	read_all   bool // `ecs.WorldAccess` read-only (T7b)
	write_all  bool // `ecs.WorldAccess` in `mut:` (T7b)
}

fn add_id(mut list []ComponentId, id ComponentId) {
	if id !in list {
		list << id
	}
}

// add_read records a read of `id`.
pub fn (mut a Access) add_read(id ComponentId) {
	add_id(mut a.reads, id)
}

// add_write records a write of `id` (a write is also a read).
pub fn (mut a Access) add_write(id ComponentId) {
	add_id(mut a.reads, id)
	add_id(mut a.writes, id)
}

// add_archetypal records that `id` is only checked for presence.
pub fn (mut a Access) add_archetypal(id ComponentId) {
	add_id(mut a.archetypal, id)
}

// has_read reports whether `id` is read (or written).
pub fn (a &Access) has_read(id ComponentId) bool {
	return a.read_all || id in a.reads
}

// has_write reports whether `id` is written.
pub fn (a &Access) has_write(id ComponentId) bool {
	return a.write_all || id in a.writes
}

// has_archetypal reports whether `id` is checked for presence only.
pub fn (a &Access) has_archetypal(id ComponentId) bool {
	return id in a.archetypal
}

// extend adds every access of `other`.
pub fn (mut a Access) extend(other Access) {
	for id in other.reads {
		add_id(mut a.reads, id)
	}
	for id in other.writes {
		add_id(mut a.writes, id)
	}
	for id in other.archetypal {
		add_id(mut a.archetypal, id)
	}
	a.read_all = a.read_all || other.read_all
	a.write_all = a.write_all || other.write_all
}

// AccessFilters is one clause: entities with every `with` component and
// none of the `without` ones.
pub struct AccessFilters {
pub mut:
	with    []ComponentId
	without []ComponentId
}

// is_ruled_out_by reports whether no entity can match both clauses.
pub fn (f &AccessFilters) is_ruled_out_by(other &AccessFilters) bool {
	return f.with.any(it in other.without) || f.without.any(it in other.with)
}

// FilteredAccess is an `Access` plus the entity filter, as clauses.
pub struct FilteredAccess {
pub mut:
	access      Access
	required    []ComponentId
	filter_sets []AccessFilters = [AccessFilters{}]
}

// FilteredAccess.matches_nothing returns an access with no clauses, the
// start of an `Or`.
pub fn FilteredAccess.matches_nothing() FilteredAccess {
	return FilteredAccess{
		filter_sets: []AccessFilters{}
	}
}

// add_read records a read of `id` that also requires it (`&T`).
pub fn (mut f FilteredAccess) add_read(id ComponentId) {
	f.access.add_read(id)
	add_id(mut f.required, id)
	f.and_with(id)
}

// add_write records a write of `id` that also requires it (`&T` in `mut:`).
pub fn (mut f FilteredAccess) add_write(id ComponentId) {
	f.access.add_write(id)
	add_id(mut f.required, id)
	f.and_with(id)
}

// and_with requires `id` in every clause.
pub fn (mut f FilteredAccess) and_with(id ComponentId) {
	for mut c in f.filter_sets {
		add_id(mut c.with, id)
	}
}

// and_without excludes `id` in every clause.
pub fn (mut f FilteredAccess) and_without(id ComponentId) {
	for mut c in f.filter_sets {
		add_id(mut c.without, id)
	}
}

// append_or adds `other`'s clauses as alternatives (Bevy's `append_or`).
pub fn (mut f FilteredAccess) append_or(other FilteredAccess) {
	f.filter_sets << other.filter_sets
}

// extend_access adds `other`'s component access, not its filters.
pub fn (mut f FilteredAccess) extend_access(other FilteredAccess) {
	f.access.extend(other.access)
}

// extend combines `other` with this access as a conjunction: component
// access is the union, clauses are the pairwise unions (Bevy's `extend`).
pub fn (mut f FilteredAccess) extend(other FilteredAccess) {
	f.access.extend(other.access)
	for id in other.required {
		add_id(mut f.required, id)
	}
	mut sets := []AccessFilters{}
	for a in f.filter_sets {
		for b in other.filter_sets {
			mut c := AccessFilters{
				with:    a.with.clone()
				without: a.without.clone()
			}
			for id in b.with {
				add_id(mut c.with, id)
			}
			for id in b.without {
				add_id(mut c.without, id)
			}
			sets << c
		}
	}
	f.filter_sets = sets
}

// contains reports whether `id` is mentioned as a filter or archetypal
// access: data fields, `With`, `Without` and `Has` count; an optional
// `?&T` does not (Bevy's `FilteredAccess::contains`). Default query filters
// skip components a query mentions.
pub fn (f &FilteredAccess) contains(id ComponentId) bool {
	return f.access.has_archetypal(id) || f.filter_sets.any(id in it.with || id in it.without)
}

// with_filters returns the components every clause requires, in the order
// they were added (for tests mirroring Bevy's `with_filters`).
pub fn (f &FilteredAccess) with_filters() []ComponentId {
	mut out := []ComponentId{}
	for c in f.filter_sets {
		for id in c.with {
			add_id(mut out, id)
		}
	}
	return out
}

// without_filters returns the components excluded by any clause.
pub fn (f &FilteredAccess) without_filters() []ComponentId {
	mut out := []ComponentId{}
	for c in f.filter_sets {
		for id in c.without {
			add_id(mut out, id)
		}
	}
	return out
}

// term_access adds term `t`'s access to `f`, as Bevy's
// `update_component_access` does for each `WorldQuery`.
fn term_access(mut f FilteredAccess, t Term) {
	match t.kind {
		.data, .ref, .mut_ {
			if t.write {
				f.add_write(t.id)
			} else {
				f.add_read(t.id)
			}
		}
		.opt {
			// `Option<&T>` reads `T` but neither requires nor filters it.
			if t.write {
				f.access.add_write(t.id)
			} else {
				f.access.add_read(t.id)
			}
		}
		.has {
			f.access.add_archetypal(t.id)
		}
		.with {
			f.and_with(t.id)
		}
		.without {
			f.and_without(t.id)
		}
		.added, .changed {
			// `Added` / `Changed` read the component's ticks (Bevy:
			// `add_component_read`); they are not `with` filters.
			f.access.add_read(t.id)
		}
		.or_ {
			mut either := FilteredAccess.matches_nothing()
			for alt in t.alts {
				mut sub := FilteredAccess{}
				term_access(mut sub, alt)
				either.append_or(sub)
				either.extend_access(sub)
			}
			f.extend(either)
		}
	}
}

// modify_access excludes each disabling component the
// access does not mention (Bevy's `modify_access`).
pub fn (f &DefaultQueryFilters) modify_access(mut access FilteredAccess) {
	for id in f.disabling {
		if !access.contains(id) {
			access.and_without(id)
		}
	}
}
