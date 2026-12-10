module ecs

// Change detection (D9, Bevy's change_detection/). Every component value
// has an `added` and a `changed` tick, stored in arrays parallel to its
// column. The world tick advances once per system run; each system keeps
// the tick of its previous run. Ticks compare with wrapping arithmetic, and
// `check_change_ticks` clamps very old ones so the comparison stays valid.
//
// Writes are marked two ways (V has no `DerefMut` to hook):
// - a plain field in the query's `mut:` section marks every row the
//   cursor yields;
// - an `ecs.Mut[T]` field marks only on `get_mut()`, `set_changed()` or
//   `set_if_neq()` with a different value; `get()` and `bypass()` do not.

// check_tick_threshold is how many ticks may pass between scans that clamp
// old ticks (Bevy's `CHECK_TICK_THRESHOLD`).
pub const check_tick_threshold = u32(518_400_000)

// max_change_age is the oldest a tick can get before it is clamped (Bevy's
// `MAX_CHANGE_AGE`).
pub const max_change_age = max_u32 - (2 * check_tick_threshold - 1)

// Tick is a point in the world's change-detection clock (Bevy's `Tick`).
pub struct Tick {
pub mut:
	tick u32
}

// Tick.new returns tick `t`.
pub fn Tick.new(t u32) Tick {
	return Tick{t}
}

// get returns the raw tick.
pub fn (t Tick) get() u32 {
	return t.tick
}

// relative_to returns how many ticks `t` is after `other`, wrapping.
pub fn (t Tick) relative_to(other Tick) Tick {
	return Tick{t.tick - other.tick}
}

// is_newer_than reports whether `t` happened after `last_run`, seen from
// `this_run` (both ages clamped to `max_change_age`, as Bevy does for
// determinism).
pub fn (t Tick) is_newer_than(last_run Tick, this_run Tick) bool {
	return tick_is_newer(t.tick, last_run.tick, this_run.tick)
}

// check_tick clamps `t` when it is older than `max_change_age` relative to
// `present`, returning whether it did.
pub fn (mut t Tick) check_tick(present Tick) bool {
	age := present.tick - t.tick
	if age > max_change_age {
		t.tick = present.tick - max_change_age
		return true
	}
	return false
}

// tick_is_newer is `Tick.is_newer_than` on raw ticks.
@[inline]
pub fn tick_is_newer(tick u32, last_run u32, this_run u32) bool {
	mut since_insert := this_run - tick
	if since_insert > max_change_age {
		since_insert = max_change_age
	}
	mut since_system := this_run - last_run
	if since_system > max_change_age {
		since_system = max_change_age
	}
	return since_system > since_insert
}

// ComponentTicks are a value's added and changed ticks.
pub struct ComponentTicks {
pub:
	added   u32
	changed u32
}

// is_added reports whether the value was added between the two runs.
pub fn (t ComponentTicks) is_added(last_run u32, this_run u32) bool {
	return tick_is_newer(t.added, last_run, this_run)
}

// is_changed reports whether the value changed between the two runs.
pub fn (t ComponentTicks) is_changed(last_run u32, this_run u32) bool {
	return tick_is_newer(t.changed, last_run, this_run)
}

// Ref is a read-only component with its change ticks (Bevy's `Ref`): read
// the value with `get()`, ask `is_added()` / `is_changed()`. As a query
// field it requires the component, like `&T`.
pub struct Ref[K] {
mut:
	value    &K   = unsafe { nil }
	added    &u32 = unsafe { nil }
	changed  &u32 = unsafe { nil }
	last_run u32
	this_run u32
}

// get returns the value.
pub fn (r &Ref[K]) get() &K {
	return r.value
}

// is_added reports whether the value was added since the reader last ran.
pub fn (r &Ref[K]) is_added() bool {
	return tick_is_newer(*r.added, r.last_run, r.this_run)
}

// is_changed reports whether the value changed since the reader last ran.
pub fn (r &Ref[K]) is_changed() bool {
	return tick_is_newer(*r.changed, r.last_run, r.this_run)
}

// last_changed returns the tick of the last change.
pub fn (r &Ref[K]) last_changed() Tick {
	return Tick{*r.changed}
}

// added returns the tick the value was added at.
pub fn (r &Ref[K]) added() Tick {
	return Tick{*r.added}
}

// advance_by moves the field `n` rows along its table.
pub fn (mut r Ref[K]) advance_by(n int) {
	unsafe {
		r.value = r.value + n
		r.added = r.added + n
		r.changed = r.changed + n
	}
}

// reset points the field at a value.
pub fn (mut r Ref[K]) reset(c ColumnView) {
	r.value = unsafe { &K(c.data) }
	r.added = c.added
	r.changed = c.changed
	r.last_run = c.last_run
	r.this_run = c.this_run
}

// query_term marks `Ref[K]` as a QueryTerm; it is never called.
pub fn (_ Ref[K]) query_term() {}

// term describes this field to `Query[Q]`.
pub fn (_ Ref[K]) term(mut w World, write bool) Term {
	return Term{
		kind: .ref
		id:   w.components.register_with(typeof[K]().idx, component_descriptor[K])
	}
}

// Mut is a writable component with its change ticks (Bevy's `Mut`). Unlike
// a plain `mut:` query field, it marks the value changed only when asked:
// `get_mut()`, `set_changed()`, or `set_if_neq()` with a different value.
// V will not assign through a call result, so bind first:
// `mut p := m.pos.get_mut()` then `p.x += 1`.
pub struct Mut[K] {
mut:
	value           &K   = unsafe { nil }
	added           &u32 = unsafe { nil }
	changed         &u32 = unsafe { nil }
	last_run        u32
	this_run        u32
	reference_write ReferenceWriteAccess
}

// Mut.new builds a `Mut` from a value and its ticks (Bevy's `Mut::new`).
pub fn Mut.new[K](value &K, added &u32, changed &u32, last_run u32, this_run u32) Mut[K] {
	return Mut[K]{
		value:    value
		added:    added
		changed:  changed
		last_run: last_run
		this_run: this_run
	}
}

// get returns the value without marking it.
pub fn (m &Mut[K]) get() &K {
	return m.value
}

// get_mut returns the value for writing and marks it changed.
pub fn (mut m Mut[K]) get_mut() &K {
	m.reference_write.mark()
	unsafe {
		*m.changed = m.this_run
	}
	return m.value
}

// bypass returns the value for writing without marking it (Bevy's
// `bypass_change_detection`).
pub fn (mut m Mut[K]) bypass() &K {
	m.reference_write.mark()
	return m.value
}

// set_changed marks the value changed.
pub fn (mut m Mut[K]) set_changed() {
	m.reference_write.mark()
	unsafe {
		*m.changed = m.this_run
	}
}

// set_if_neq writes `value` and marks the value changed only if it differs
// from the current one; it returns whether it did.
pub fn (mut m Mut[K]) set_if_neq(value K) bool {
	if *m.value == value {
		return false
	}
	m.reference_write.mark()
	unsafe {
		*m.value = value
		*m.changed = m.this_run
	}
	return true
}

// is_added reports whether the value was added since the writer last ran.
pub fn (m &Mut[K]) is_added() bool {
	return tick_is_newer(*m.added, m.last_run, m.this_run)
}

// is_changed reports whether the value changed since the writer last ran.
pub fn (m &Mut[K]) is_changed() bool {
	return tick_is_newer(*m.changed, m.last_run, m.this_run)
}

// last_changed returns the tick of the last change.
pub fn (m &Mut[K]) last_changed() Tick {
	return Tick{*m.changed}
}

// added returns the tick the value was added at.
pub fn (m &Mut[K]) added() Tick {
	return Tick{*m.added}
}

// advance_by moves the field `n` rows along its table.
pub fn (mut m Mut[K]) advance_by(n int) {
	m.reference_write.row += n
	unsafe {
		m.value = m.value + n
		m.added = m.added + n
		m.changed = m.changed + n
	}
}

// reset points the field at a value.
pub fn (mut m Mut[K]) reset(c ColumnView) {
	m.value = unsafe { &K(c.data) }
	m.added = c.added
	m.changed = c.changed
	m.last_run = c.last_run
	m.this_run = c.this_run
	m.reference_write = c.reference_write
}

// query_term marks `Mut[K]` as a QueryTerm; it is never called.
pub fn (_ Mut[K]) query_term() {}

// term describes this field to `Query[Q]`: a write access.
pub fn (_ Mut[K]) term(mut w World, write bool) Term {
	return Term{
		kind:  .mut_
		id:    w.components.register_with(typeof[K]().idx, component_descriptor[K])
		write: true
	}
}

// last_change_tick returns the tick the world's change trackers were last
// cleared at; world-level reads count changes since then.
pub fn (w &World) last_change_tick() Tick {
	return Tick{w.last_change_tick}
}

// set_last_change_tick sets the tick world-level reads count changes from.
pub fn (mut w World) set_last_change_tick(t Tick) {
	w.last_change_tick = t.tick
}

// set_change_tick sets the world's change tick (for tests of wraparound).
pub fn (mut w World) set_change_tick(t Tick) {
	w.change_tick = t.tick
}

// read_change_tick returns the world's current change tick.
pub fn (w &World) read_change_tick() Tick {
	return Tick{w.change_tick}
}

// increment_change_tick advances the change tick and returns the old one.
pub fn (mut w World) increment_change_tick() Tick {
	old := w.change_tick
	w.change_tick++
	return Tick{old}
}

// clear_trackers starts a new change-detection frame for world-level
// reads: changes before now no longer count (Bevy's `clear_trackers`).
pub fn (mut w World) clear_trackers() {
	w.clear_removed()
	w.last_change_tick = w.increment_change_tick().tick
}

// check_change_ticks clamps every tick older than `max_change_age`, so
// the wrapping comparison stays valid (Bevy runs it every
// `check_tick_threshold` ticks).
pub fn (mut w World) check_change_ticks() {
	present := w.change_tick
	for t in w.tables.tables {
		for c in t.columns {
			clamp_ticks(c.added, t.entities.len, present)
			clamp_ticks(c.changed, t.entities.len, present)
		}
	}
	for s in w.sparse_sets.sets {
		clamp_ticks(s.dense.added, s.entities.len, present)
		clamp_ticks(s.dense.changed, s.entities.len, present)
	}
	w.last_check_tick = present
}

// maybe_check_change_ticks runs `check_change_ticks` once
// `check_tick_threshold` ticks have passed since the last scan.
pub fn (mut w World) maybe_check_change_ticks() {
	if w.change_tick - w.last_check_tick >= check_tick_threshold {
		w.check_change_ticks()
	}
}

@[direct_array_access]
fn clamp_ticks(ticks &u32, len int, present u32) {
	if ticks == unsafe { nil } {
		return
	}
	for i in 0 .. len {
		unsafe {
			if present - ticks[i] > max_change_age {
				ticks[i] = present - max_change_age
			}
		}
	}
}
