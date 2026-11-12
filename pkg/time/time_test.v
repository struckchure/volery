module main

import time
import volery.pkg.time as vtime

// Bevy crates/bevy_time/src/time.rs tests. `test_advance_to_backwards_panics`
// (:481) is a `should_panic` test: V tests cannot catch a panic, and
// `advance_to` panics with Bevy's message.

fn ms(n i64) time.Duration {
	return n * time.millisecond
}

fn secs(n i64) time.Duration {
	return n * time.second
}

// time.rs:400
fn test_initial_state() {
	t := vtime.Time[vtime.Empty]{}
	assert t.wrap_period() == vtime.default_wrap_period
	assert t.delta() == 0
	assert t.delta_secs() == 0.0
	assert t.delta_secs_f64() == 0.0
	assert t.elapsed() == 0
	assert t.elapsed_secs() == 0.0
	assert t.elapsed_secs_f64() == 0.0
	assert t.elapsed_wrapped() == 0
	assert t.elapsed_secs_wrapped() == 0.0
	assert t.elapsed_secs_wrapped_f64() == 0.0
}

// time.rs:416
fn test_advance_by() {
	mut t := vtime.Time[vtime.Empty]{}
	t.advance_by(ms(250))
	assert t.delta() == ms(250)
	assert t.delta_secs() == 0.25
	assert t.delta_secs_f64() == 0.25
	assert t.elapsed() == ms(250)
	assert t.elapsed_secs() == 0.25
	assert t.elapsed_secs_f64() == 0.25
	t.advance_by(ms(500))
	assert t.delta() == ms(500)
	assert t.delta_secs() == 0.5
	assert t.delta_secs_f64() == 0.5
	assert t.elapsed() == ms(750)
	assert t.elapsed_secs() == 0.75
	assert t.elapsed_secs_f64() == 0.75
	t.advance_by(0)
	assert t.delta() == 0
	assert t.delta_secs() == 0.0
	assert t.delta_secs_f64() == 0.0
	assert t.elapsed() == ms(750)
	assert t.elapsed_secs() == 0.75
	assert t.elapsed_secs_f64() == 0.75
}

// time.rs:448
fn test_advance_to() {
	mut t := vtime.Time[vtime.Empty]{}
	t.advance_to(ms(250))
	assert t.delta() == ms(250)
	assert t.delta_secs() == 0.25
	assert t.delta_secs_f64() == 0.25
	assert t.elapsed() == ms(250)
	assert t.elapsed_secs() == 0.25
	assert t.elapsed_secs_f64() == 0.25
	t.advance_to(ms(750))
	assert t.delta() == ms(500)
	assert t.delta_secs() == 0.5
	assert t.delta_secs_f64() == 0.5
	assert t.elapsed() == ms(750)
	assert t.elapsed_secs() == 0.75
	assert t.elapsed_secs_f64() == 0.75
	t.advance_to(ms(750))
	assert t.delta() == 0
	assert t.delta_secs() == 0.0
	assert t.delta_secs_f64() == 0.0
	assert t.elapsed() == ms(750)
	assert t.elapsed_secs() == 0.75
	assert t.elapsed_secs_f64() == 0.75
}

// time.rs:490
fn test_wrapping() {
	mut t := vtime.Time[vtime.Empty]{}
	t.set_wrap_period(secs(3))
	t.advance_by(secs(2))
	assert t.elapsed_wrapped() == secs(2)
	assert t.elapsed_secs_wrapped() == 2.0
	assert t.elapsed_secs_wrapped_f64() == 2.0
	t.advance_by(secs(2))
	assert t.elapsed_wrapped() == secs(1)
	assert t.elapsed_secs_wrapped() == 1.0
	assert t.elapsed_secs_wrapped_f64() == 1.0
	t.advance_by(secs(2))
	assert t.elapsed_wrapped() == 0
	assert t.elapsed_secs_wrapped() == 0.0
	assert t.elapsed_secs_wrapped_f64() == 0.0
	t.advance_by(secs(3) + ms(250))
	assert t.elapsed_wrapped() == ms(250)
	assert t.elapsed_secs_wrapped() == 0.25
	assert t.elapsed_secs_wrapped_f64() == 0.25
}

// time.rs:520
fn test_wrapping_change() {
	mut t := vtime.Time[vtime.Empty]{}
	t.set_wrap_period(secs(5))
	t.advance_by(secs(8))
	assert t.elapsed_wrapped() == secs(3)
	assert t.elapsed_secs_wrapped() == 3.0
	assert t.elapsed_secs_wrapped_f64() == 3.0
	t.set_wrap_period(secs(2))
	assert t.elapsed_wrapped() == secs(3)
	assert t.elapsed_secs_wrapped() == 3.0
	assert t.elapsed_secs_wrapped_f64() == 3.0
	t.advance_by(0)
	// Time wraps modulo the full `elapsed()`, not what is left in
	// `elapsed_wrapped()`.
	assert t.elapsed_wrapped() == 0
	assert t.elapsed_secs_wrapped() == 0.0
	assert t.elapsed_secs_wrapped_f64() == 0.0
}

struct Lap {
	n int
}

// Not in Bevy: `as_generic` copies every value; `new_time_with` keeps a
// custom context.
fn test_as_generic_and_context() {
	mut t := vtime.new_time_with(Lap{7})
	t.advance_by(ms(30))
	g := t.as_generic()
	assert g.delta() == ms(30)
	assert g.elapsed() == ms(30)
	assert g.elapsed_secs_f64() == t.elapsed_secs_f64()
	assert g.wrap_period() == t.wrap_period()
	assert t.context().n == 7
}
