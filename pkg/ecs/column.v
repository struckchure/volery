module ecs

// Column is untyped storage for one component in one table: `size` bytes
// per row plus separate `added` and `changed` tick arrays (D9), so
// `Changed[T]` reads 4 bytes per row and read-only iteration never touches
// ticks. Length and capacity belong to the table. Memory follows D7: a
// component that holds references lives in GC-scanned memory, every other
// component and all tick arrays in `malloc_noscan` memory.
pub struct Column {
pub:
	id      ComponentId
	size    int
	scanned bool
mut:
	data    &u8  = unsafe { nil }
	added   &u32 = unsafe { nil }
	changed &u32 = unsafe { nil }
}

fn new_column(info ComponentInfo) Column {
	return Column{
		id:      info.id
		size:    info.size
		scanned: info.scanned
	}
}

// ptr returns the address of `row`'s value.
@[inline]
pub fn (c &Column) ptr(row u32) voidptr {
	return unsafe { c.data + int(row) * c.size }
}

// added_tick returns the tick `row`'s value was added at.
@[inline]
pub fn (c &Column) added_tick(row u32) u32 {
	return unsafe { c.added[row] }
}

// changed_tick returns the tick `row`'s value last changed at.
@[inline]
pub fn (c &Column) changed_tick(row u32) u32 {
	return unsafe { c.changed[row] }
}

// realloc moves the column to storage for `new_cap` rows, keeping the first
// `len`.
fn (mut c Column) realloc(len int, new_cap int) {
	bytes := new_cap * c.size
	// Zero-sized components still get one byte so `data` is never nil.
	alloc_bytes := if bytes == 0 { 1 } else { bytes }
	fresh := if c.scanned {
		unsafe { malloc(alloc_bytes) }
	} else {
		unsafe { malloc_noscan(alloc_bytes) }
	}
	added := unsafe { &u32(malloc_noscan(new_cap * 4)) }
	changed := unsafe { &u32(malloc_noscan(new_cap * 4)) }
	unsafe {
		if c.scanned {
			vmemset(fresh, 0, alloc_bytes)
		}
		if c.data != nil {
			vmemcpy(fresh, c.data, len * c.size)
			vmemcpy(added, c.added, len * 4)
			vmemcpy(changed, c.changed, len * 4)
		}
	}
	// The old blocks are left to the GC: a pointer to a moved value may
	// still be live in the caller (D7: explicit free is an optimisation).
	c.data = fresh
	c.added = added
	c.changed = changed
}

// initialize writes a value into an allocated row and sets both ticks.
@[inline]
pub fn (mut c Column) initialize(row u32, value voidptr, tick u32) {
	unsafe {
		vmemcpy(c.ptr(row), value, c.size)
		c.added[row] = tick
		c.changed[row] = tick
	}
}

// replace overwrites an existing row's value and marks it changed.
@[inline]
pub fn (mut c Column) replace(row u32, value voidptr, tick u32) {
	unsafe {
		vmemcpy(c.ptr(row), value, c.size)
		c.changed[row] = tick
	}
}

// set_ticks sets both ticks of a row.
@[inline]
pub fn (mut c Column) set_ticks(row u32, added u32, changed u32) {
	unsafe {
		c.added[row] = added
		c.changed[row] = changed
	}
}

// copy_row copies `src_row` of `src` (the same component) into `dst_row`,
// ticks included.
@[inline]
fn (mut c Column) copy_row(dst_row u32, src &Column, src_row u32) {
	unsafe {
		vmemcpy(c.ptr(dst_row), src.ptr(src_row), c.size)
		c.added[dst_row] = src.added[src_row]
		c.changed[dst_row] = src.changed[src_row]
	}
}

// swap_remove_row moves row `last` into `row` (when they differ) and clears
// the vacated slot of a scanned column, so the GC does not keep its
// references alive.
@[inline]
fn (mut c Column) swap_remove_row(row u32, last u32) {
	unsafe {
		if row != last {
			vmemcpy(c.ptr(row), c.ptr(last), c.size)
			c.added[row] = c.added[last]
			c.changed[row] = c.changed[last]
		}
		if c.scanned {
			vmemset(c.ptr(last), 0, c.size)
		}
	}
}
