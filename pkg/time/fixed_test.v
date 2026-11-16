module main

import time
import volery.pkg.time as vtime

// Bevy crates/bevy_time/src/fixed.rs tests.

// fixed.rs:265
fn test_set_timestep() {
	mut t := vtime.Time[vtime.Fixed]{}
	assert t.timestep() == vtime.default_timestep
	t.set_timestep(500 * time.millisecond)
	assert t.timestep() == 500 * time.millisecond
	t.set_timestep_seconds(0.25)
	assert t.timestep() == 250 * time.millisecond
	t.set_timestep_hz(8.0)
	assert t.timestep() == 125 * time.millisecond
}

// fixed.rs:281
fn test_expend() {
	mut t := vtime.new_fixed_time_from_seconds(2.0)
	assert t.delta() == 0
	assert t.elapsed() == 0
	t.accumulate_overstep(time.second)
	assert t.delta() == 0
	assert t.elapsed() == 0
	assert t.overstep() == time.second
	assert t.overstep_fraction() == 0.5
	assert t.overstep_fraction_f64() == 0.5
	assert !t.expend()
	assert t.delta() == 0
	assert t.elapsed() == 0
	assert t.overstep() == time.second
	assert t.overstep_fraction() == 0.5
	assert t.overstep_fraction_f64() == 0.5
	t.accumulate_overstep(time.second)
	assert t.delta() == 0
	assert t.elapsed() == 0
	assert t.overstep() == 2 * time.second
	assert t.overstep_fraction() == 1.0
	assert t.overstep_fraction_f64() == 1.0
	assert t.expend()
	assert t.delta() == 2 * time.second
	assert t.elapsed() == 2 * time.second
	assert t.overstep() == 0
	assert t.overstep_fraction() == 0.0
	assert t.overstep_fraction_f64() == 0.0
	assert !t.expend()
	assert t.delta() == 2 * time.second
	assert t.elapsed() == 2 * time.second
	assert t.overstep() == 0
	assert t.overstep_fraction() == 0.0
	assert t.overstep_fraction_f64() == 0.0
	t.accumulate_overstep(time.second)
	assert t.delta() == 2 * time.second
	assert t.elapsed() == 2 * time.second
	assert t.overstep() == time.second
	assert t.overstep_fraction() == 0.5
	assert t.overstep_fraction_f64() == 0.5
	assert !t.expend()
	assert t.delta() == 2 * time.second
	assert t.elapsed() == 2 * time.second
	assert t.overstep() == time.second
	assert t.overstep_fraction() == 0.5
	assert t.overstep_fraction_f64() == 0.5
}

// fixed.rs:345
fn test_expend_multiple() {
	mut t := vtime.new_fixed_time_from_seconds(2.0)
	t.accumulate_overstep(7 * time.second)
	assert t.overstep() == 7 * time.second
	assert t.expend()
	assert t.elapsed() == 2 * time.second
	assert t.overstep() == 5 * time.second
	assert t.expend()
	assert t.elapsed() == 4 * time.second
	assert t.overstep() == 3 * time.second
	assert t.expend()
	assert t.elapsed() == 6 * time.second
	assert t.overstep() == time.second
	assert !t.expend()
	assert t.elapsed() == 6 * time.second
	assert t.overstep() == time.second
}

// Not in Bevy: the other constructors and `discard_overstep`.
fn test_constructors_and_discard() {
	assert vtime.new_fixed_time_from_duration(10 * time.millisecond).timestep() == 10 * time.millisecond
	assert vtime.new_fixed_time_from_hz(64.0).timestep() == vtime.default_timestep
	mut t := vtime.Time[vtime.Fixed]{}
	t.accumulate_overstep(20 * time.millisecond)
	t.discard_overstep(5 * time.millisecond)
	assert t.overstep() == 15 * time.millisecond
	t.discard_overstep(time.second)
	assert t.overstep() == 0
}
