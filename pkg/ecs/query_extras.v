module ecs

// Query extras (Bevy's `iter_combinations`, `sort`).

// Pair is two items of one query.
pub struct Pair[Q] {
pub:
	a Q
	b Q
}

// iter_combinations returns every unordered pair of distinct items (Bevy's
// `iter_combinations::<2>`), in iteration order. Items are read-only.
pub fn (mut q Query[Q]) iter_combinations() []Pair[Q] {
	items := q.iter().collect()
	mut out := []Pair[Q]{cap: items.len * (items.len - 1) / 2}
	for i in 0 .. items.len {
		for j in i + 1 .. items.len {
			out << Pair[Q]{items[i], items[j]}
		}
	}
	return out
}

// iter_combinations_mut is `iter_combinations` for writing; plain `mut:`
// fields of every item are marked changed.
pub fn (mut q Query[Q]) iter_combinations_mut() []Pair[Q] {
	items := q.iter_mut().collect()
	mut out := []Pair[Q]{cap: items.len * (items.len - 1) / 2}
	for i in 0 .. items.len {
		for j in i + 1 .. items.len {
			out << Pair[Q]{items[i], items[j]}
		}
	}
	return out
}

// sort_by returns the items sorted with `cmp` (Bevy's `sort_by`; `cmp`
// returns <0, 0, >0). Items are read-only.
pub fn (mut q Query[Q]) sort_by(cmp fn (a &Q, b &Q) int) []Q {
	mut items := q.iter().collect()
	items.sort_with_compare(fn [cmp] [Q](a &Q, b &Q) int {
		return cmp(a, b)
	})
	return items
}

// sort_by_mut is `sort_by` for writing.
pub fn (mut q Query[Q]) sort_by_mut(cmp fn (a &Q, b &Q) int) []Q {
	mut items := q.iter_mut().collect()
	items.sort_with_compare(fn [cmp] [Q](a &Q, b &Q) int {
		return cmp(a, b)
	})
	return items
}

// entities_with returns every entity with component `K` and a pointer to
// it, walking archetypes without building a query plan (cheap for one-off
// scans such as state-scoped despawning).
pub fn (mut w World) entities_with[K]() []EntityWithItem[K] {
	mut out := []EntityWithItem[K]{}
	id := w.components.component_id[K]() or { return out }
	for e in w.entities_with_id(id) {
		if p := w.get_by_id(e, id) {
			out << EntityWithItem[K]{e, unsafe { &K(p) }}
		}
	}
	return out
}

// entities_with_id returns every entity with component `id`, by walking
// the archetypes (no query plan).
pub fn (w &World) entities_with_id(id ComponentId) []Entity {
	mut out := []Entity{}
	for a in w.archetypes.all() {
		if a.contains(id) {
			for ae in a.entities() {
				out << ae.entity
			}
		}
	}
	return out
}

// EntityWithItem is an entity and its component `K`.
pub struct EntityWithItem[K] {
pub:
	entity    Entity
	component &K
}
