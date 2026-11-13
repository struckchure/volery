module ecs

// Access sets (Bevy's query/access.rs). `Access` lists the components a
// query or system reads and writes, plus "archetypal" ones it only checks
// for (`Has`). `FilteredAccess` adds the filters that decide which entities
// it can see, in disjunctive normal form: a list of clauses, each a set of
// required (`with`) and excluded (`without`) components. An entity is
// visible when it matches any clause. Two accesses conflict when one writes
// what the other touches, unless every pair of clauses is provably disjoint.

// ComponentIdSet is a set of component ids as a bitset (Bevy's
// `ComponentIdSet` over a `FixedBitSet`); it iterates in id order.
pub struct ComponentIdSet {
mut:
	words []u64
}

// ComponentIdSet.from returns the set of `ids`.
pub fn ComponentIdSet.from(ids []ComponentId) ComponentIdSet {
	mut s := ComponentIdSet{}
	for id in ids {
		s.insert(id)
	}
	return s
}

// insert adds `id`.
pub fn (mut s ComponentIdSet) insert(id ComponentId) {
	w := int(id) / 64
	for s.words.len <= w {
		s.words << 0
	}
	s.words[w] |= u64(1) << (u32(id) % 64)
}

// remove deletes `id` (ids past the end are ignored).
pub fn (mut s ComponentIdSet) remove(id ComponentId) {
	w := int(id) / 64
	if w < s.words.len {
		s.words[w] &= ~(u64(1) << (u32(id) % 64))
	}
}

// contains reports whether `id` is in the set.
pub fn (s &ComponentIdSet) contains(id ComponentId) bool {
	w := int(id) / 64
	return w < s.words.len && s.words[w] & (u64(1) << (u32(id) % 64)) != 0
}

// clear removes every id.
pub fn (mut s ComponentIdSet) clear() {
	s.words.clear()
}

// is_clear reports whether the set is empty.
pub fn (s &ComponentIdSet) is_clear() bool {
	return s.words.all(it == 0)
}

// len returns the number of ids.
pub fn (s &ComponentIdSet) len() int {
	mut n := 0
	for word in s.words {
		mut x := word
		for x != 0 {
			x &= x - 1
			n++
		}
	}
	return n
}

// iter returns the ids in order.
pub fn (s &ComponentIdSet) iter() []ComponentId {
	mut out := []ComponentId{}
	for wi, word in s.words {
		if word == 0 {
			continue
		}
		for bit in 0 .. 64 {
			if word & (u64(1) << u32(bit)) != 0 {
				out << ComponentId(u32(wi * 64 + bit))
			}
		}
	}
	return out
}

fn (s &ComponentIdSet) word(i int) u64 {
	return if i < s.words.len { s.words[i] } else { 0 }
}

// is_subset reports whether every id of `s` is in `other`.
pub fn (s &ComponentIdSet) is_subset(other &ComponentIdSet) bool {
	for i, w in s.words {
		if w & ~other.word(i) != 0 {
			return false
		}
	}
	return true
}

// is_disjoint reports whether `s` and `other` share no id.
pub fn (s &ComponentIdSet) is_disjoint(other &ComponentIdSet) bool {
	for i, w in s.words {
		if w & other.word(i) != 0 {
			return false
		}
	}
	return true
}

// union returns the ids of `s`, then those of `other` not in `s` (the
// order of Bevy's `union` iterator).
pub fn (s &ComponentIdSet) union(other &ComponentIdSet) []ComponentId {
	mut out := s.iter()
	for id in other.iter() {
		if !s.contains(id) {
			out << id
		}
	}
	return out
}

// intersection returns the ids in both sets, in order.
pub fn (s &ComponentIdSet) intersection(other &ComponentIdSet) []ComponentId {
	return s.iter().filter(other.contains(it))
}

// difference returns the ids of `s` not in `other`, in order.
pub fn (s &ComponentIdSet) difference(other &ComponentIdSet) []ComponentId {
	return s.iter().filter(!other.contains(it))
}

// union_with adds every id of `other`.
pub fn (mut s ComponentIdSet) union_with(other &ComponentIdSet) {
	for s.words.len < other.words.len {
		s.words << 0
	}
	for i, w in other.words {
		s.words[i] |= w
	}
}

// intersect_with keeps only the ids also in `other`.
pub fn (mut s ComponentIdSet) intersect_with(other &ComponentIdSet) {
	for i in 0 .. s.words.len {
		s.words[i] &= other.word(i)
	}
}

// difference_with removes every id of `other`.
pub fn (mut s ComponentIdSet) difference_with(other &ComponentIdSet) {
	for i in 0 .. s.words.len {
		s.words[i] &= ~other.word(i)
	}
}

// == compares the ids, ignoring trailing empty words.
pub fn (a ComponentIdSet) == (b ComponentIdSet) bool {
	n := if a.words.len > b.words.len { a.words.len } else { b.words.len }
	for i in 0 .. n {
		if a.word(i) != b.word(i) {
			return false
		}
	}
	return true
}

// str prints the ids.
pub fn (s ComponentIdSet) str() string {
	return s.iter().str()
}

// AccessConflicts is the result of a conflict check: nothing, every
// component (`all`, for world access), or a list of ids.
pub struct AccessConflicts {
pub:
	all bool
	ids []ComponentId
}

// is_empty reports whether there is no conflict.
pub fn (c &AccessConflicts) is_empty() bool {
	return !c.all && c.ids.len == 0
}

// Access is the component part of an access set.
pub struct Access {
pub mut:
	reads      ComponentIdSet
	writes     ComponentIdSet
	archetypal ComponentIdSet
	read_all   bool // `ecs.WorldAccess` read-only (T7b)
	write_all  bool // `ecs.WorldAccess` in `mut:` (T7b)
}

// add_read records a read of `id`.
pub fn (mut a Access) add_read(id ComponentId) {
	a.reads.insert(id)
}

// add_write records a write of `id` (a write is also a read).
pub fn (mut a Access) add_write(id ComponentId) {
	a.reads.insert(id)
	a.writes.insert(id)
}

// add_archetypal records that `id` is only checked for presence.
pub fn (mut a Access) add_archetypal(id ComponentId) {
	a.archetypal.insert(id)
}

// read_all marks every component read.
pub fn (mut a Access) read_all() {
	a.read_all = true
}

// write_all marks every component written.
pub fn (mut a Access) write_all() {
	a.read_all = true
	a.write_all = true
}

// has_read reports whether `id` is read (or written).
pub fn (a &Access) has_read(id ComponentId) bool {
	return a.read_all || a.reads.contains(id)
}

// has_write reports whether `id` is written.
pub fn (a &Access) has_write(id ComponentId) bool {
	return a.write_all || a.writes.contains(id)
}

// has_archetypal reports whether `id` is checked for presence only.
pub fn (a &Access) has_archetypal(id ComponentId) bool {
	return a.archetypal.contains(id)
}

// has_any_read reports whether anything is read.
pub fn (a &Access) has_any_read() bool {
	return a.read_all || !a.reads.is_clear()
}

// has_any_write reports whether anything is written.
pub fn (a &Access) has_any_write() bool {
	return a.write_all || !a.writes.is_clear()
}

// extend adds every access of `other`.
pub fn (mut a Access) extend(other Access) {
	a.reads.union_with(&other.reads)
	a.writes.union_with(&other.writes)
	a.archetypal.union_with(&other.archetypal)
	a.read_all = a.read_all || other.read_all
	a.write_all = a.write_all || other.write_all
}

// is_compatible reports whether two accesses can run together: neither
// writes what the other reads or writes.
pub fn (a &Access) is_compatible(other &Access) bool {
	return a.get_conflicts(other).is_empty()
}

// get_conflicts returns the components one access writes and the other
// touches (Bevy's `get_conflicts`).
pub fn (a &Access) get_conflicts(other &Access) AccessConflicts {
	if a.write_all {
		if other.has_any_read() {
			return AccessConflicts{
				all: true
			}
		}
		return AccessConflicts{}
	}
	if other.write_all {
		if a.has_any_read() {
			return AccessConflicts{
				all: true
			}
		}
		return AccessConflicts{}
	}
	if a.read_all {
		return AccessConflicts{
			ids: other.writes.iter()
		}
	}
	if other.read_all {
		return AccessConflicts{
			ids: a.writes.iter()
		}
	}
	mut ids := ComponentIdSet{}
	for id in a.writes.iter() {
		if other.reads.contains(id) {
			ids.insert(id)
		}
	}
	for id in other.writes.iter() {
		if a.reads.contains(id) {
			ids.insert(id)
		}
	}
	return AccessConflicts{
		ids: ids.iter()
	}
}

// AccessFilters is one clause: entities with every `with` component and
// none of the `without` ones.
pub struct AccessFilters {
pub mut:
	with    ComponentIdSet
	without ComponentIdSet
}

// is_ruled_out_by reports whether no entity can match both clauses.
pub fn (f &AccessFilters) is_ruled_out_by(other &AccessFilters) bool {
	return !f.with.is_disjoint(&other.without) || !f.without.is_disjoint(&other.with)
}

// FilteredAccess is an `Access` plus the entity filter, as clauses.
pub struct FilteredAccess {
pub mut:
	access      Access
	required    ComponentIdSet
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
	f.required.insert(id)
	f.and_with(id)
}

// add_write records a write of `id` that also requires it (`&T` in `mut:`).
pub fn (mut f FilteredAccess) add_write(id ComponentId) {
	f.access.add_write(id)
	f.required.insert(id)
	f.and_with(id)
}

// and_with requires `id` in every clause.
pub fn (mut f FilteredAccess) and_with(id ComponentId) {
	for mut c in f.filter_sets {
		c.with.insert(id)
	}
}

// and_without excludes `id` in every clause.
pub fn (mut f FilteredAccess) and_without(id ComponentId) {
	for mut c in f.filter_sets {
		c.without.insert(id)
	}
}

// append_or adds copies of `other`'s clauses as alternatives (Bevy's
// `append_or`).
pub fn (mut f FilteredAccess) append_or(other FilteredAccess) {
	for c in other.filter_sets {
		f.filter_sets << AccessFilters{
			with:    ComponentIdSet{
				words: c.with.words.clone()
			}
			without: ComponentIdSet{
				words: c.without.words.clone()
			}
		}
	}
}

// extend_access adds `other`'s component access, not its filters.
pub fn (mut f FilteredAccess) extend_access(other FilteredAccess) {
	f.access.extend(other.access)
}

// extend combines `other` with this access as a conjunction: component
// access is the union, clauses are the pairwise unions (Bevy's `extend`).
pub fn (mut f FilteredAccess) extend(other FilteredAccess) {
	f.access.extend(other.access)
	f.required.union_with(&other.required)
	mut sets := []AccessFilters{}
	for a in f.filter_sets {
		for b in other.filter_sets {
			mut c := AccessFilters{
				with:    ComponentIdSet{
					words: a.with.words.clone()
				}
				without: ComponentIdSet{
					words: a.without.words.clone()
				}
			}
			c.with.union_with(&b.with)
			c.without.union_with(&b.without)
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
	return f.access.has_archetypal(id)
		|| f.filter_sets.any(it.with.contains(id) || it.without.contains(id))
}

// with_filters returns the components any clause requires, in id order
// (Bevy's `with_filters`).
pub fn (f &FilteredAccess) with_filters() []ComponentId {
	mut out := ComponentIdSet{}
	for c in f.filter_sets {
		out.union_with(&c.with)
	}
	return out.iter()
}

// without_filters returns the components any clause excludes, in id order.
pub fn (f &FilteredAccess) without_filters() []ComponentId {
	mut out := ComponentIdSet{}
	for c in f.filter_sets {
		out.union_with(&c.without)
	}
	return out.iter()
}

// is_compatible reports whether two filtered accesses can run together:
// their component access is compatible, or no entity can match both
// (every pair of clauses rules the other out).
pub fn (f &FilteredAccess) is_compatible(other &FilteredAccess) bool {
	if f.access.is_compatible(&other.access) {
		return true
	}
	return f.disjoint_from(other)
}

fn (f &FilteredAccess) disjoint_from(other &FilteredAccess) bool {
	for a in f.filter_sets {
		for b in other.filter_sets {
			if !a.is_ruled_out_by(&b) {
				return false
			}
		}
	}
	return true
}

// get_conflicts returns the conflicting components, or none when the two
// accesses are compatible.
pub fn (f &FilteredAccess) get_conflicts(other &FilteredAccess) AccessConflicts {
	if f.disjoint_from(other) {
		return AccessConflicts{}
	}
	return f.access.get_conflicts(&other.access)
}

// == compares the access and the clauses (clauses in order).
pub fn (a FilteredAccess) == (b FilteredAccess) bool {
	if a.access.reads != b.access.reads || a.access.writes != b.access.writes
		|| a.access.archetypal != b.access.archetypal || a.access.read_all != b.access.read_all
		|| a.access.write_all != b.access.write_all || a.filter_sets.len != b.filter_sets.len {
		return false
	}
	for i, c in a.filter_sets {
		if c.with != b.filter_sets[i].with || c.without != b.filter_sets[i].without {
			return false
		}
	}
	return true
}

// FilteredAccessSet is the combined access of a system: the union of its
// params' accesses plus each filtered access, for checking a new param
// against the ones already declared (Bevy's `FilteredAccessSet`).
pub struct FilteredAccessSet {
pub mut:
	combined          Access
	filtered_accesses []FilteredAccess
}

// add adds a param's filtered access.
pub fn (mut s FilteredAccessSet) add(f FilteredAccess) {
	s.combined.extend(f.access)
	s.filtered_accesses << f
}

// add_unfiltered_component_read adds a read of `id` seen by every entity
// (a resource read, for instance).
pub fn (mut s FilteredAccessSet) add_unfiltered_component_read(id ComponentId) {
	mut f := FilteredAccess{}
	f.access.add_read(id)
	s.add(f)
}

// add_unfiltered_component_write adds a write of `id` seen by every entity.
pub fn (mut s FilteredAccessSet) add_unfiltered_component_write(id ComponentId) {
	mut f := FilteredAccess{}
	f.access.add_write(id)
	s.add(f)
}

// get_conflicts_single returns the components `f` conflicts on with any
// access in the set.
pub fn (s &FilteredAccessSet) get_conflicts_single(f &FilteredAccess) AccessConflicts {
	if s.combined.is_compatible(&f.access) {
		return AccessConflicts{}
	}
	mut ids := ComponentIdSet{}
	for other in s.filtered_accesses {
		c := other.get_conflicts(f)
		if c.all {
			return c
		}
		for id in c.ids {
			ids.insert(id)
		}
	}
	return AccessConflicts{
		ids: ids.iter()
	}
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
		.has, .allow {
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
		.and_ {
			for alt in t.alts {
				term_access(mut f, alt)
			}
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

// modify_access excludes each disabling component the access does not
// mention (Bevy's `DefaultQueryFilters::modify_access`).
pub fn (f &DefaultQueryFilters) modify_access(mut access FilteredAccess) {
	for id in f.disabling {
		if !access.contains(id) {
			access.and_without(id)
		}
	}
}
