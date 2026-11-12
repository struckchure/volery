module ecs

// SparseSetMap is Bevy's typed `SparseSet<I, V>` (storage/sparse_set.rs):
// values packed densely, plus a sparse array from index to dense position.
// Keys are `u32` indices (an entity's `index_u32()`, a `ComponentId`, …).
// Named `SparseSetMap` because `SparseSet` is the `@[volery.ecs.SparseSet]`
// attribute.
pub struct SparseSetMap[J] {
mut:
	dense   []J
	indices []u32
	sparse  []u32 // index → dense position + 1 (0 = absent)
}

// insert sets the value for `index`, replacing any previous one.
pub fn (mut s SparseSetMap[J]) insert(index u32, value J) {
	i := int(index)
	if i < s.sparse.len && s.sparse[i] != 0 {
		s.dense[s.sparse[i] - 1] = value
		return
	}
	for s.sparse.len <= i {
		s.sparse << 0
	}
	s.dense << value
	s.indices << index
	s.sparse[i] = u32(s.dense.len)
}

// contains reports whether `index` has a value.
pub fn (s &SparseSetMap[J]) contains(index u32) bool {
	i := int(index)
	return i < s.sparse.len && s.sparse[i] != 0
}

// get returns the value for `index`, if any.
pub fn (s &SparseSetMap[J]) get(index u32) ?J {
	i := int(index)
	if i < s.sparse.len && s.sparse[i] != 0 {
		return s.dense[s.sparse[i] - 1]
	}
	return none
}

// get_mut returns a pointer to the value for `index`, if any.
pub fn (mut s SparseSetMap[J]) get_mut(index u32) ?&J {
	i := int(index)
	if i < s.sparse.len && s.sparse[i] != 0 {
		return &s.dense[s.sparse[i] - 1]
	}
	return none
}

// remove deletes the value for `index` (swap-removing it from the dense
// array) and returns it.
pub fn (mut s SparseSetMap[J]) remove(index u32) ?J {
	i := int(index)
	if i >= s.sparse.len || s.sparse[i] == 0 {
		return none
	}
	pos := int(s.sparse[i] - 1)
	value := s.dense[pos]
	last := s.dense.len - 1
	if pos != last {
		s.dense[pos] = s.dense[last]
		s.indices[pos] = s.indices[last]
		s.sparse[s.indices[pos]] = u32(pos + 1)
	}
	s.dense.delete_last()
	s.indices.delete_last()
	s.sparse[i] = 0
	return value
}

// len returns the number of values.
pub fn (s &SparseSetMap[J]) len() int {
	return s.dense.len
}

// is_empty reports whether there are no values.
pub fn (s &SparseSetMap[J]) is_empty() bool {
	return s.dense.len == 0
}

// values returns the values in dense (insertion, then swap) order.
pub fn (s &SparseSetMap[J]) values() []J {
	return s.dense
}

// indices returns the keys in dense order.
pub fn (s &SparseSetMap[J]) indices() []u32 {
	return s.indices
}

// ComponentSparseSet stores one `@[volery.ecs.SparseSet]` component for every
// entity that has it (Bevy's `ComponentSparseSet`): values and ticks in a
// dense `Column`, the owning entities alongside, and a sparse array from
// entity index to dense row. The sparse array is noscan memory (D7).
@[heap]
pub struct ComponentSparseSet {
pub:
	id ComponentId
mut:
	dense    Column
	entities []Entity
	sparse   []u32 // entity index → dense row + 1 (0 = absent)
	cap      int
}

fn new_component_sparse_set(info ComponentInfo) &ComponentSparseSet {
	return &ComponentSparseSet{
		id:    info.id
		dense: new_column(info)
	}
}

// len returns the number of entities with the component.
pub fn (s &ComponentSparseSet) len() int {
	return s.entities.len
}

// is_empty reports whether no entity has the component.
pub fn (s &ComponentSparseSet) is_empty() bool {
	return s.entities.len == 0
}

// contains reports whether `e` has the component (by index, as Bevy).
pub fn (s &ComponentSparseSet) contains(e Entity) bool {
	i := int(e.index_u32())
	return i < s.sparse.len && s.sparse[i] != 0
}

// dense_row returns the row holding `e`'s value.
pub fn (s &ComponentSparseSet) dense_row(e Entity) ?u32 {
	i := int(e.index_u32())
	if i < s.sparse.len && s.sparse[i] != 0 {
		return s.sparse[i] - 1
	}
	return none
}

// get returns a pointer to `e`'s value.
pub fn (s &ComponentSparseSet) get(e Entity) ?voidptr {
	row := s.dense_row(e)?
	return s.dense.ptr(row)
}

// column returns the dense column (values and ticks).
pub fn (s &ComponentSparseSet) column() &Column {
	return &s.dense
}

// insert writes `e`'s value: a new row with both ticks at `tick`, or, if
// `e` already has the component, a replacement marked changed.
pub fn (mut s ComponentSparseSet) insert(e Entity, value voidptr, tick u32) {
	if row := s.dense_row(e) {
		s.dense.replace(row, value, tick)
		return
	}
	if s.entities.len == s.cap {
		new_cap := if s.cap == 0 { 4 } else { s.cap * 2 }
		s.dense.realloc(s.entities.len, new_cap)
		s.cap = new_cap
	}
	row := u32(s.entities.len)
	s.entities << e
	s.dense.initialize(row, value, tick)
	i := int(e.index_u32())
	for s.sparse.len <= i {
		s.sparse << 0
	}
	s.sparse[i] = row + 1
}

// insert_with_ticks is `insert` for a value moving in with its own ticks.
pub fn (mut s ComponentSparseSet) insert_with_ticks(e Entity, value voidptr, added u32, changed u32) {
	s.insert(e, value, added)
	if row := s.dense_row(e) {
		s.dense.set_ticks(row, added, changed)
	}
}

// remove deletes `e`'s value, returning whether it had one.
pub fn (mut s ComponentSparseSet) remove(e Entity) bool {
	row := s.dense_row(e) or { return false }
	last := u32(s.entities.len - 1)
	s.dense.swap_remove_row(row, last)
	if row != last {
		moved := s.entities[last]
		s.entities[row] = moved
		s.sparse[moved.index_u32()] = row + 1
	}
	s.entities.delete_last()
	s.sparse[e.index_u32()] = 0
	return true
}

// clear removes every value.
pub fn (mut s ComponentSparseSet) clear() {
	if s.dense.scanned && s.entities.len > 0 {
		unsafe { vmemset(s.dense.data, 0, s.entities.len * s.dense.size) }
	}
	s.entities.clear()
	s.sparse.clear()
}

// SparseSets holds the sparse set of every `@[volery.ecs.SparseSet]` component,
// indexed by component id.
pub struct SparseSets {
mut:
	sets  []&ComponentSparseSet
	index []int // component id → position in `sets` + 1 (0 = none)
}

// len returns the number of sparse sets.
pub fn (ss &SparseSets) len() int {
	return ss.sets.len
}

// is_empty reports whether there are no sparse sets.
pub fn (ss &SparseSets) is_empty() bool {
	return ss.sets.len == 0
}

// get returns the sparse set of component `id`, if it has one.
pub fn (ss &SparseSets) get(id ComponentId) ?&ComponentSparseSet {
	i := int(id)
	if i < ss.index.len && ss.index[i] != 0 {
		return ss.sets[ss.index[i] - 1]
	}
	return none
}

// get_or_insert returns the sparse set of `info`'s component, creating it
// on first use.
pub fn (mut ss SparseSets) get_or_insert(info ComponentInfo) &ComponentSparseSet {
	if s := ss.get(info.id) {
		return s
	}
	i := int(info.id)
	for ss.index.len <= i {
		ss.index << 0
	}
	ss.sets << new_component_sparse_set(info)
	ss.index[i] = ss.sets.len
	return ss.sets.last()
}

// sets returns every sparse set, in creation order.
pub fn (ss &SparseSets) sets() []&ComponentSparseSet {
	return ss.sets
}

// clear_entities empties every sparse set.
pub fn (mut ss SparseSets) clear_entities() {
	for mut s in ss.sets {
		s.clear()
	}
}
