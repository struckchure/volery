// Entities and archetype tables. The spike has one table per archetype and
// no sparse sets; Phase 2 adds those. Column memory follows D7: plain-value
// components in `malloc_noscan` memory, reference-holding ones in scanned
// memory, chosen from `isreftype(T)` at registration.
module ecs

// Entity is an index plus a generation, as in Bevy.
pub struct Entity {
pub:
	index      u32
	generation u32
}

// str formats an entity as `index` v `generation`, e.g. `3v1`.
pub fn (e Entity) str() string {
	return '${e.index}v${e.generation}'
}

const no_archetype = u32(0xffff_ffff)

struct EntityLocation {
mut:
	archetype u32 = no_archetype
	row       u32
}

// Entities is a flat structure-of-arrays table. Freed indices are reused
// last in, first out; Bevy's 128-free delay is a Phase 2 parity detail.
struct Entities {
mut:
	generations []u32
	locations   []EntityLocation
	free        []u32
}

fn (mut es Entities) alloc() Entity {
	if es.free.len > 0 {
		index := es.free.pop()
		return Entity{index, es.generations[index]}
	}
	index := u32(es.generations.len)
	es.generations << 0
	es.locations << EntityLocation{}
	return Entity{index, 0}
}

fn (es &Entities) contains(e Entity) bool {
	return e.index < u32(es.generations.len) && es.generations[e.index] == e.generation
		&& es.locations[e.index].archetype != no_archetype
}

fn (mut es Entities) release(e Entity) {
	es.generations[e.index]++
	es.locations[e.index] = EntityLocation{}
	es.free << e.index
}

// Column is untyped component storage: `size` bytes per row, no length or
// capacity of its own (the archetype tracks both). Change ticks sit in two
// separate u32 arrays, so `Changed[T]` scans 4 bytes per row and read-only
// iteration never touches them (D9).
struct Column {
	id      ComponentId
	size    int
	scanned bool
mut:
	data    &u8  = unsafe { nil }
	added   &u32 = unsafe { nil }
	changed &u32 = unsafe { nil }
}

@[inline]
fn (c &Column) ptr(row u32) voidptr {
	return unsafe { c.data + int(row) * c.size }
}

fn (mut c Column) grow(len int, new_cap int) {
	bytes := new_cap * c.size
	fresh := if c.scanned {
		unsafe { malloc(bytes) }
	} else {
		unsafe { malloc_noscan(bytes) }
	}
	added := unsafe { &u32(malloc_noscan(new_cap * 4)) }
	changed := unsafe { &u32(malloc_noscan(new_cap * 4)) }
	unsafe {
		if c.data != nil {
			vmemcpy(fresh, c.data, len * c.size)
			vmemcpy(added, c.added, len * 4)
			vmemcpy(changed, c.changed, len * 4)
			free(c.data)
			free(c.added)
			free(c.changed)
		}
	}
	c.data = fresh
	c.added = added
	c.changed = changed
}

@[inline]
fn (mut c Column) set_ticks(row u32, added u32, changed u32) {
	unsafe {
		c.added[row] = added
		c.changed[row] = changed
	}
}

// Archetype holds every entity with exactly one set of components, one
// column per component, sorted by component id.
@[heap]
struct Archetype {
	id         u32
	components []ComponentId
mut:
	columns  []Column
	entities []Entity
	cap      int
	edges    map[int]u32 // bundle or component type → archetype after adding it
}

fn (a &Archetype) len() int {
	return a.entities.len
}

// column_index finds the column of a component, or -1.
fn (a &Archetype) column_index(id ComponentId) int {
	for i, c in a.components {
		if c == id {
			return i
		}
		if c > id {
			break
		}
	}
	return -1
}

fn (a &Archetype) has(id ComponentId) bool {
	return a.column_index(id) >= 0
}

// push_row adds an entity with uninitialised component bytes and returns
// its row. The caller writes every column.
fn (mut a Archetype) push_row(e Entity) u32 {
	if a.entities.len == a.cap {
		new_cap := if a.cap == 0 { 64 } else { a.cap * 2 }
		for mut c in a.columns {
			c.grow(a.entities.len, new_cap)
		}
		a.cap = new_cap
	}
	a.entities << e
	return u32(a.entities.len - 1)
}

// swap_remove removes a row by moving the last row into it. Returns the
// entity that moved, if any, so the caller can fix its location.
fn (mut a Archetype) swap_remove(row u32) ?Entity {
	last := u32(a.entities.len - 1)
	for c in a.columns {
		unsafe {
			if row != last {
				vmemcpy(c.ptr(row), c.ptr(last), c.size)
				c.added[row] = c.added[last]
				c.changed[row] = c.changed[last]
			}
			if c.scanned {
				// Clear the vacated slot so the GC does not keep its
				// references alive.
				vmemset(c.ptr(last), 0, c.size)
			}
		}
	}
	if row == last {
		a.entities.delete_last()
		return none
	}
	moved := a.entities[last]
	a.entities[row] = moved
	a.entities.delete_last()
	return moved
}
