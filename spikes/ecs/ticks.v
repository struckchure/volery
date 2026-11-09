// Change detection (D9, spec §3.7 Q4).
//
// - Every column keeps `added` and `changed` ticks per row.
// - The world's `change_tick` advances once per system run. A system sees a
//   change when the tick is newer than its previous run.
// - Plain `mut:` query fields mark every row `iter_mut` yields.
// - `Mut[T]` and `ResMut[T]` mark only on `get_mut()`, `set_if_neq()` and
//   `set_changed()`; `bypass()` writes without marking.
// - `Ref[T]` and `Res[T]` expose `is_added()`, `is_changed()` and
//   `last_changed()`.
module ecs

// increment_change_tick advances the world clock and returns the new tick.
pub fn (mut w World) increment_change_tick() u32 {
	w.change_tick++
	return w.change_tick
}

// is_newer reports whether `tick` happened after `last_run`, as seen from
// `this_run`. Bevy's formula (`Tick::is_newer_than`): wrapping subtraction
// keeps it correct when the u32 clock wraps.
@[inline]
pub fn is_newer(tick u32, last_run u32, this_run u32) bool {
	return this_run - last_run > this_run - tick
}

// Ref, Mut, Res and ResMut share this layout, so the query and the
// resource params fill them the same way: pointer at offset 0, then the
// two tick pointers and the system's ticks.
const tick_ref_added_offset = 8
const tick_ref_changed_offset = 16
const tick_ref_last_run_offset = 24
const tick_ref_this_run_offset = 28

// Ref is a read-only component with access to its change ticks.
pub struct Ref[T] {
	ptr      &T   = unsafe { nil }
	added    &u32 = unsafe { nil }
	changed  &u32 = unsafe { nil }
	last_run u32
	this_run u32
}

// term describes this field to `Query[D]`.
pub fn (_ Ref[T]) term(mut w World, write bool) Term {
	return Term{
		kind: .ref
		id:   w.component_id[T]()
	}
}

// reset points at row 0 of the column and its ticks.
@[inline]
pub fn (mut r Ref[T]) reset(c ColumnView) {
	r.ptr = unsafe { &T(c.data) }
	r.added = c.added
	r.changed = c.changed
	r.last_run = c.last_run
	r.this_run = c.this_run
}

// advance moves the value and tick pointers to the next row.
@[inline]
pub fn (mut r Ref[T]) advance() {
	unsafe {
		r.ptr = r.ptr + 1
		r.added = r.added + 1
		r.changed = r.changed + 1
	}
}

// get returns the component.
pub fn (r Ref[T]) get() &T {
	return r.ptr
}

// is_added reports whether the component was added since the system last ran.
pub fn (r Ref[T]) is_added() bool {
	return is_newer(*r.added, r.last_run, r.this_run)
}

// is_changed reports whether the component changed (or was added) since the
// system last ran.
pub fn (r Ref[T]) is_changed() bool {
	return is_newer(*r.changed, r.last_run, r.this_run)
}

// last_changed returns the tick of the last change.
pub fn (r Ref[T]) last_changed() u32 {
	return *r.changed
}

// Mut is a writable component that marks changes only on explicit writes.
// It always takes write access; put it in the `mut:` section.
pub struct Mut[T] {
	ptr      &T   = unsafe { nil }
	added    &u32 = unsafe { nil }
	changed  &u32 = unsafe { nil }
	last_run u32
	this_run u32
}

// term describes this field to `Query[D]`.
pub fn (_ Mut[T]) term(mut w World, write bool) Term {
	return Term{
		kind:  .mut_
		id:    w.component_id[T]()
		write: true
	}
}

// reset points at row 0 of the column and its ticks.
@[inline]
pub fn (mut m Mut[T]) reset(c ColumnView) {
	m.ptr = unsafe { &T(c.data) }
	m.added = c.added
	m.changed = c.changed
	m.last_run = c.last_run
	m.this_run = c.this_run
}

// advance moves the value and tick pointers to the next row.
@[inline]
pub fn (mut m Mut[T]) advance() {
	unsafe {
		m.ptr = m.ptr + 1
		m.added = m.added + 1
		m.changed = m.changed + 1
	}
}

// get reads the component without marking it changed.
pub fn (m Mut[T]) get() &T {
	return m.ptr
}

// get_mut marks the component changed and returns it for writing.
pub fn (mut m Mut[T]) get_mut() &T {
	unsafe {
		*m.changed = m.this_run
	}
	return m.ptr
}

// set_if_neq writes `value` and marks the change only if it differs.
// Returns whether it wrote.
pub fn (mut m Mut[T]) set_if_neq(value T) bool {
	if *m.ptr == value {
		return false
	}
	unsafe {
		*m.ptr = value
		*m.changed = m.this_run
	}
	return true
}

// set_changed marks the component changed without writing it.
pub fn (mut m Mut[T]) set_changed() {
	unsafe {
		*m.changed = m.this_run
	}
}

// bypass returns the component for writing without marking it changed.
pub fn (mut m Mut[T]) bypass() &T {
	return m.ptr
}

// is_added reports whether the component was added since the system last ran.
pub fn (m Mut[T]) is_added() bool {
	return is_newer(*m.added, m.last_run, m.this_run)
}

// is_changed reports whether the component changed since the system last ran.
pub fn (m Mut[T]) is_changed() bool {
	return is_newer(*m.changed, m.last_run, m.this_run)
}
