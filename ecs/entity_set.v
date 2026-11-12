module ecs

// EntityHashMap maps entities to values (Bevy's `EntityHashMap`, a hash map
// keyed by `Entity` with an identity-like hasher). Keys are `to_bits()`.
pub struct EntityHashMap[V] {
mut:
	m map[u64]V
}

// insert sets the value for `e`, returning the previous value if any.
pub fn (mut h EntityHashMap[V]) insert(e Entity, value V) ?V {
	key := e.to_bits()
	if key in h.m {
		prev := h.m[key]
		h.m[key] = value
		return prev
	}
	h.m[key] = value
	return none
}

// get returns the value for `e`, if any.
pub fn (h &EntityHashMap[V]) get(e Entity) ?V {
	key := e.to_bits()
	if key in h.m {
		return h.m[key]
	}
	return none
}

// contains_key reports whether `e` has a value.
pub fn (h &EntityHashMap[V]) contains_key(e Entity) bool {
	return e.to_bits() in h.m
}

// remove deletes the value for `e`, returning it if there was one.
pub fn (mut h EntityHashMap[V]) remove(e Entity) ?V {
	key := e.to_bits()
	if key in h.m {
		prev := h.m[key]
		h.m.delete(key)
		return prev
	}
	return none
}

// len returns the number of entries.
pub fn (h &EntityHashMap[V]) len() int {
	return h.m.len
}

// is_empty reports whether the map has no entries.
pub fn (h &EntityHashMap[V]) is_empty() bool {
	return h.m.len == 0
}

// clear removes every entry.
pub fn (mut h EntityHashMap[V]) clear() {
	h.m.clear()
}

// keys returns the entities with values, in insertion order.
pub fn (h &EntityHashMap[V]) keys() []Entity {
	return h.m.keys().map(Entity.from_bits(it))
}

// EntityHashSet is a set of entities (Bevy's `EntityHashSet`).
pub struct EntityHashSet {
mut:
	m map[u64]bool
}

// insert adds `e`, returning false if it was already present.
pub fn (mut s EntityHashSet) insert(e Entity) bool {
	key := e.to_bits()
	if key in s.m {
		return false
	}
	s.m[key] = true
	return true
}

// contains reports whether `e` is in the set.
pub fn (s &EntityHashSet) contains(e Entity) bool {
	return e.to_bits() in s.m
}

// remove deletes `e`, returning whether it was present.
pub fn (mut s EntityHashSet) remove(e Entity) bool {
	key := e.to_bits()
	if key in s.m {
		s.m.delete(key)
		return true
	}
	return false
}

// len returns the number of entities in the set.
pub fn (s &EntityHashSet) len() int {
	return s.m.len
}

// is_empty reports whether the set is empty.
pub fn (s &EntityHashSet) is_empty() bool {
	return s.m.len == 0
}

// clear removes every entity.
pub fn (mut s EntityHashSet) clear() {
	s.m.clear()
}

// to_array returns the entities in insertion order.
pub fn (s &EntityHashSet) to_array() []Entity {
	return s.m.keys().map(Entity.from_bits(it))
}
