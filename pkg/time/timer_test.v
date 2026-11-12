module main

import time
import volery.pkg.time as vtime

// Bevy crates/bevy_time/src/timer.rs tests.

fn fs(x f32) time.Duration {
	return vtime.duration_from_secs_f32(x)
}

// timer.rs:510
fn test_non_repeating_timer() {
	mut t := vtime.timer_from_seconds(10.0, .once)
	// Tick once, check all attributes
	t.tick(fs(0.25))
	assert t.elapsed_secs() == 0.25
	assert t.elapsed_secs_f64() == 0.25
	assert t.duration() == fs(10.0)
	assert !t.is_finished()
	assert !t.just_finished()
	assert t.times_finished_this_tick() == 0
	assert t.mode() == .once
	assert t.fraction() == 0.025
	assert t.fraction_remaining() == 0.975
	// Ticking while paused changes nothing
	t.pause()
	t.tick(fs(500.0))
	assert t.elapsed_secs() == 0.25
	assert t.duration() == fs(10.0)
	assert !t.is_finished()
	assert !t.just_finished()
	assert t.times_finished_this_tick() == 0
	assert t.mode() == .once
	assert t.fraction() == 0.025
	assert t.fraction_remaining() == 0.975
	// Tick past the end: elapsed stops at the duration
	t.unpause()
	t.tick(fs(500.0))
	assert t.elapsed_secs() == 10.0
	assert t.elapsed_secs_f64() == 10.0
	assert t.is_finished()
	assert t.just_finished()
	assert t.times_finished_this_tick() == 1
	assert t.fraction() == 1.0
	assert t.fraction_remaining() == 0.0
	// Ticking a finished timer only changes just_finished
	t.tick(fs(1.0))
	assert t.elapsed_secs() == 10.0
	assert t.elapsed_secs_f64() == 10.0
	assert t.is_finished()
	assert !t.just_finished()
	assert t.times_finished_this_tick() == 0
	assert t.fraction() == 1.0
	assert t.fraction_remaining() == 0.0
}

// timer.rs:556
fn test_repeating_timer() {
	mut t := vtime.timer_from_seconds(2.0, .repeating)
	// Tick once, check all attributes
	t.tick(fs(0.75))
	assert t.elapsed_secs() == 0.75
	assert t.elapsed_secs_f64() == 0.75
	assert t.duration() == fs(2.0)
	assert !t.is_finished()
	assert !t.just_finished()
	assert t.times_finished_this_tick() == 0
	assert t.mode() == .repeating
	assert t.fraction() == 0.375
	assert t.fraction_remaining() == 0.625
	// Tick past the end: elapsed wraps
	t.tick(fs(1.5))
	assert t.elapsed_secs() == 0.25
	assert t.elapsed_secs_f64() == 0.25
	assert t.is_finished()
	assert t.just_finished()
	assert t.times_finished_this_tick() == 1
	assert t.fraction() == 0.125
	assert t.fraction_remaining() == 0.875
	// Ticking again clears finished and just_finished for repeating timers
	t.tick(fs(1.0))
	assert t.elapsed_secs() == 1.25
	assert t.elapsed_secs_f64() == 1.25
	assert !t.is_finished()
	assert !t.just_finished()
	assert t.times_finished_this_tick() == 0
	assert t.fraction() == 0.625
	assert t.fraction_remaining() == 0.375
}

// timer.rs:590
fn test_times_finished_repeating() {
	mut t := vtime.timer_from_seconds(1.0, .repeating)
	assert t.times_finished_this_tick() == 0
	t.tick(fs(3.5))
	assert t.times_finished_this_tick() == 3
	assert t.elapsed_secs() == 0.5
	assert t.elapsed_secs_f64() == 0.5
	assert t.is_finished()
	assert t.just_finished()
	t.tick(fs(0.2))
	assert t.times_finished_this_tick() == 0
}

// timer.rs:604
fn test_times_finished_this_tick() {
	mut t := vtime.timer_from_seconds(1.0, .once)
	assert t.times_finished_this_tick() == 0
	t.tick(fs(1.5))
	assert t.times_finished_this_tick() == 1
	t.tick(fs(0.5))
	assert t.times_finished_this_tick() == 0
}

// timer.rs:614
fn test_times_finished_this_tick_repeating_zero_duration() {
	mut t := vtime.timer_from_seconds(0.0, .repeating)
	assert t.times_finished_this_tick() == 0
	assert t.elapsed() == 0
	assert t.fraction() == 1.0
	t.tick(time.second)
	assert t.times_finished_this_tick() == max_u32
	assert t.elapsed() == 0
	assert t.fraction() == 1.0
	t.tick(2 * time.second)
	assert t.times_finished_this_tick() == max_u32
	assert t.elapsed() == 0
	assert t.fraction() == 1.0
	t.reset()
	assert t.times_finished_this_tick() == 0
	assert t.elapsed() == 0
	assert t.fraction() == 1.0
}

// timer.rs:634
fn test_times_finished_this_tick_precise() {
	mut t := vtime.timer_from_seconds(0.01, .repeating)
	duration := vtime.duration_from_secs_f64(0.333)
	// total duration: 0.333 => 33 times finished
	t.tick(duration)
	assert t.times_finished_this_tick() == 33
	// total duration: 0.666 => 33 times finished
	t.tick(duration)
	assert t.times_finished_this_tick() == 33
	// total duration: 0.999 => 33 times finished
	t.tick(duration)
	assert t.times_finished_this_tick() == 33
	// total duration: 1.332 => 34 times finished
	t.tick(duration)
	assert t.times_finished_this_tick() == 34
}

// timer.rs:653
fn test_almost_finished_repeating() {
	mut t := vtime.timer_from_seconds(10.0, .repeating)
	duration := time.Duration(1)
	t.almost_finish()
	assert !t.is_finished()
	assert t.times_finished_this_tick() == 0
	assert t.remaining() == time.Duration(1)
	t.tick(duration)
	assert t.is_finished()
	assert t.times_finished_this_tick() == 1
}

// timer.rs:668
fn test_paused() {
	mut t := vtime.timer_from_seconds(10.0, .once)
	t.tick(fs(10.0))
	assert t.just_finished()
	assert t.is_finished()
	// A paused timer changes just_finished to false after a tick
	t.pause()
	t.tick(fs(5.0))
	assert !t.just_finished()
	assert t.is_finished()
}

// timer.rs:682
fn test_paused_repeating() {
	mut t := vtime.timer_from_seconds(10.0, .repeating)
	t.tick(fs(10.0))
	assert t.just_finished()
	assert t.is_finished()
	// A paused repeating timer changes finished and just_finished to false
	t.pause()
	t.tick(fs(5.0))
	assert !t.just_finished()
	assert !t.is_finished()
}

// Not in Bevy: `tick` chains, `finish`, `set_mode`, `tick_timers`, Stopwatch.
fn test_timer_api_extras() {
	mut t := vtime.new_timer(time.second, .once)
	assert t.tick(time.second).just_finished()
	mut r := vtime.new_timer(time.second, .once)
	r.finish()
	assert r.is_finished() && r.remaining() == 0
	r.set_mode(.repeating)
	assert r.elapsed() == 0 && r.mode() == .repeating
	mut timers := [vtime.new_timer(time.second, .repeating), vtime.new_timer(2 * time.second, .once)]
	vtime.tick_timers(mut timers, 1500 * time.millisecond)
	assert timers[0].times_finished_this_tick() == 1
	assert timers[0].elapsed() == 500 * time.millisecond
	assert !timers[1].is_finished()
	mut sw := vtime.new_stopwatch()
	assert sw.tick(time.second).elapsed() == time.second
	sw.pause()
	sw.tick(time.second)
	assert sw.elapsed() == time.second && sw.is_paused()
	sw.unpause()
	sw.reset()
	assert sw.elapsed() == 0
	sw.set_elapsed(time.Duration(max_i64))
	assert sw.tick(time.second).elapsed() == time.Duration(max_i64)
}
