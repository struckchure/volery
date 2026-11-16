module time

import time
import volery.pkg.log as vlog

// `@MOD` is the short name (`time`), so the full path is spelled out.
const log = vlog.target('volery.time')

// default_max_delta is the largest step virtual time takes per update: 250 ms.
pub const default_max_delta = 250 * time.millisecond

// Virtual is the context of game time: it can be paused, sped up or slowed
// down, and each step is clamped to `max_delta` (virt.rs:75). Its zero
// value is Bevy's `Default`.
pub struct Virtual {
mut:
	max_delta       time.Duration = default_max_delta
	paused          bool
	relative_speed  f64 = 1.0
	effective_speed f64 = 1.0
}

// new_virtual_time_from_max_delta creates a virtual clock with the given
// maximum step (`Time::<Virtual>::from_max_delta`); panics on zero.
pub fn new_virtual_time_from_max_delta(max_delta time.Duration) Time[Virtual] {
	mut t := Time[Virtual]{}
	t.set_max_delta(max_delta)
	return t
}

// max_delta returns the largest step one update can take.
pub fn (t &Time[Virtual]) max_delta() time.Duration {
	return t.context.max_delta
}

// set_max_delta sets the largest step one update can take; panics on zero.
pub fn (mut t Time[Virtual]) set_max_delta(max_delta time.Duration) {
	if max_delta == 0 {
		panic('tried to set max delta to zero')
	}
	t.context.max_delta = max_delta
}

// relative_speed returns the requested speed as f32 (1 is real time).
pub fn (t &Time[Virtual]) relative_speed() f32 {
	return f32(t.context.relative_speed)
}

// relative_speed_f64 returns the requested speed as f64.
pub fn (t &Time[Virtual]) relative_speed_f64() f64 {
	return t.context.relative_speed
}

// effective_speed returns the speed the last update actually ran at, as
// f32: 0 if paused, less than requested if `max_delta` clamped it.
pub fn (t &Time[Virtual]) effective_speed() f32 {
	return f32(t.context.effective_speed)
}

// effective_speed_f64 returns the speed the last update actually ran at.
pub fn (t &Time[Virtual]) effective_speed_f64() f64 {
	return t.context.effective_speed
}

// set_relative_speed sets the speed relative to real time; panics if it is
// negative or not finite.
pub fn (mut t Time[Virtual]) set_relative_speed(ratio f32) {
	t.set_relative_speed_f64(f64(ratio))
}

// set_relative_speed_f64 sets the speed relative to real time; panics if it
// is negative or not finite.
pub fn (mut t Time[Virtual]) set_relative_speed_f64(ratio f64) {
	if !is_finite_f64(ratio) {
		panic('tried to go infinitely fast')
	}
	if ratio < 0 {
		panic('tried to go back in time')
	}
	t.context.relative_speed = ratio
}

// toggle pauses a running clock or unpauses a paused one.
pub fn (mut t Time[Virtual]) toggle() {
	t.context.paused = !t.context.paused
}

// pause stops the clock from the next update.
pub fn (mut t Time[Virtual]) pause() {
	t.context.paused = true
}

// unpause restarts the clock from the next update.
pub fn (mut t Time[Virtual]) unpause() {
	t.context.paused = false
}

// is_paused reports whether the clock is set to pause (from the next update).
pub fn (t &Time[Virtual]) is_paused() bool {
	return t.context.paused
}

// was_paused reports whether the last update ran paused (effective speed 0).
pub fn (t &Time[Virtual]) was_paused() bool {
	return t.context.effective_speed == 0.0
}

// advance_with_raw_delta scales `raw_delta` by the speed (0 when paused)
// and clamps it to `max_delta` (virt.rs:242-267).
fn (mut t Time[Virtual]) advance_with_raw_delta(raw_delta time.Duration) {
	max_delta := t.context.max_delta
	speed := if t.context.paused { 0.0 } else { t.context.relative_speed }
	// At normal speed the delta is used as is, avoiding rounding.
	scaled := if speed != 1.0 { mul_f64(raw_delta, speed) } else { raw_delta }
	mut effective_speed := speed
	mut delta := scaled
	if scaled > max_delta {
		// Bevy logs this with `debug!` (virt.rs).
		if log.enabled(.debug) {
			log.debug('delta time larger than maximum delta, clamping delta to ${max_delta} and skipping ${time.Duration(scaled - max_delta)}')
		}
		effective_speed = secs_f64(max_delta) / secs_f64(raw_delta)
		delta = max_delta
	}
	t.context.effective_speed = effective_speed
	t.advance_by(delta)
}

// update_virtual_time advances `virt` by the real clock's last delta and
// publishes it as the generic clock (virt.rs `update_virtual_time`).
pub fn update_virtual_time(mut current Time[Empty], mut virt Time[Virtual], real Time[Real]) {
	virt.advance_with_raw_delta(real.delta())
	current = virt.as_generic()
}
