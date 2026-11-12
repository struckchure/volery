module main

import time
import volery.pkg.time as vtime
import volery.pkg.platform

// One test per behaviour row of spec docs/phases/phase-01-foundation-libraries.md
// §3.8, run through the same functions Phase 2's `time_system` and fixed
// loop will call (`update_time`, `run_fixed_steps`).

struct Clocks {
mut:
	current vtime.Time[vtime.Empty]
	real    vtime.Time[vtime.Real]
	virt    vtime.Time[vtime.Virtual]
	fixed   vtime.Time[vtime.Fixed]
}

fn new_clocks() Clocks {
	return Clocks{
		real: vtime.new_real_time(platform.instant_from_nanos(1_000_000))
	}
}

fn (mut c Clocks) frame(strategy vtime.TimeUpdateStrategy) {
	vtime.update_time(mut c.current, mut c.real, mut c.virt, c.fixed, strategy, none)
}

// Row: the first `Real` update has delta 0.
fn test_row_first_real_update_has_zero_delta() {
	mut c := new_clocks()
	c.frame(vtime.ManualDuration{16 * time.millisecond})
	assert c.real.delta() == 0
	assert c.virt.delta() == 0
	assert c.current.delta() == 0
	c.frame(vtime.ManualDuration{16 * time.millisecond})
	assert c.real.delta() == 16 * time.millisecond
	assert c.current.delta() == 16 * time.millisecond
	// Automatic, with an instant sent from the render world.
	mut a := new_clocks()
	vtime.update_time(mut a.current, mut a.real, mut a.virt, a.fixed, vtime.Automatic{}, platform.instant_from_nanos(5_000_000))
	assert a.real.delta() == 0
	vtime.update_time(mut a.current, mut a.real, mut a.virt, a.fixed, vtime.Automatic{}, platform.instant_from_nanos(9_000_000))
	assert a.real.delta() == 4 * time.millisecond
}

// Row: `Virtual` clamps each step to `max_delta` = 250 ms.
fn test_row_virtual_clamps_to_max_delta() {
	mut c := new_clocks()
	assert c.virt.max_delta() == 250 * time.millisecond
	c.frame(vtime.ManualDuration{0})
	c.frame(vtime.ManualDuration{time.second}) // a one-second hitch
	assert c.real.delta() == time.second
	assert c.virt.delta() == 250 * time.millisecond
	assert c.current.delta() == 250 * time.millisecond
	assert c.virt.effective_speed() == 0.25
}

// Row: `Virtual` scales by `relative_speed`, and by 0 when paused.
fn test_row_pause_and_speed() {
	mut c := new_clocks()
	c.frame(vtime.ManualDuration{0})
	c.virt.set_relative_speed(0.5)
	c.frame(vtime.ManualDuration{100 * time.millisecond})
	assert c.current.delta() == 50 * time.millisecond
	c.virt.pause()
	c.frame(vtime.ManualDuration{100 * time.millisecond})
	assert c.current.delta() == 0
	assert c.virt.was_paused()
	assert c.real.delta() == 100 * time.millisecond
	c.virt.unpause()
	c.virt.set_relative_speed(2.0)
	c.frame(vtime.ManualDuration{100 * time.millisecond})
	assert c.current.delta() == 200 * time.millisecond
	assert c.virt.elapsed() == 250 * time.millisecond
}

// Row: `Fixed` defaults to 64 Hz and accumulates `overstep`; the loop runs
// zero or more steps per frame and publishes fixed time inside the steps.
fn test_row_fixed_64hz_with_overstep() {
	mut c := new_clocks()
	assert c.fixed.timestep() == 15625 * time.microsecond
	c.frame(vtime.ManualDuration{0})
	mut steps := []time.Duration{}
	mut record := &steps
	step := fn [mut record] (t vtime.Time[vtime.Empty]) {
		record << t.elapsed()
	}
	// 10 ms: no step yet, 10 ms overstep.
	c.frame(vtime.ManualDuration{10 * time.millisecond})
	vtime.run_fixed_steps(mut c.current, mut c.fixed, c.virt, step)
	assert steps.len == 0
	assert c.fixed.overstep() == 10 * time.millisecond
	// +40 ms = 50 ms: three steps (46.875 ms), 3.125 ms overstep.
	c.frame(vtime.ManualDuration{40 * time.millisecond})
	vtime.run_fixed_steps(mut c.current, mut c.fixed, c.virt, step)
	assert steps == [15625 * time.microsecond, 31250 * time.microsecond, 46875 * time.microsecond]
	assert c.fixed.overstep() == 3125 * time.microsecond
	assert c.fixed.overstep_fraction() == 0.2
	// After the loop the generic clock is virtual time again.
	assert c.current.elapsed() == 50 * time.millisecond
	// A 1 s hitch is clamped to 250 ms of virtual time: at most 16 steps.
	steps.clear()
	c.frame(vtime.ManualDuration{time.second})
	vtime.run_fixed_steps(mut c.current, mut c.fixed, c.virt, step)
	assert steps.len == 16
	// FixedTimesteps(n) runs the fixed loop exactly n times per frame.
	mut f := new_clocks()
	f.frame(vtime.FixedTimesteps{3})
	f.frame(vtime.FixedTimesteps{3})
	steps.clear()
	vtime.run_fixed_steps(mut f.current, mut f.fixed, f.virt, step)
	assert steps.len == 3
	assert f.fixed.overstep() == 0
}

// Row: `elapsed_wrapped` wraps every hour.
fn test_row_elapsed_wrapped_wraps_hourly() {
	mut t := vtime.Time[vtime.Empty]{}
	assert t.wrap_period() == time.hour
	t.advance_by(59 * time.minute)
	assert t.elapsed_wrapped() == 59 * time.minute
	t.advance_by(2 * time.minute)
	assert t.elapsed() == 61 * time.minute
	assert t.elapsed_wrapped() == time.minute
	assert t.elapsed_secs_wrapped() == 60.0
	t.advance_by(2 * time.hour)
	assert t.elapsed_wrapped() == time.minute
}

// Row: repeating `Timer`s carry overflow and report how many times they
// finished in one tick.
fn test_row_repeating_timer_overflow() {
	mut t := vtime.new_timer(100 * time.millisecond, .repeating)
	t.tick(350 * time.millisecond)
	assert t.just_finished()
	assert t.times_finished_this_tick() == 3
	assert t.elapsed() == 50 * time.millisecond // the overflow carries
	t.tick(60 * time.millisecond)
	assert t.times_finished_this_tick() == 1
	assert t.elapsed() == 10 * time.millisecond
	t.tick(10 * time.millisecond)
	assert t.times_finished_this_tick() == 0
	assert !t.is_finished()
}

// Spec §3.8 / D7: Timer and Stopwatch hold no references.
fn test_timer_and_stopwatch_hold_no_references() {
	assert !isreftype(vtime.Timer)
	assert !isreftype(vtime.Stopwatch)
	assert !isreftype(vtime.Time[vtime.Fixed])
	assert !isreftype(vtime.Time[vtime.Virtual])
	assert !isreftype(vtime.Time[vtime.Real])
}

// ManualInstant sets the real clock to the given instant each frame.
fn test_manual_instant_strategy() {
	mut c := new_clocks()
	c.frame(vtime.ManualInstant{platform.instant_from_nanos(2_000_000)})
	c.frame(vtime.ManualInstant{platform.instant_from_nanos(2_000_000)})
	assert c.real.delta() == 0
	c.frame(vtime.ManualInstant{platform.instant_from_nanos(7_000_000)})
	assert c.real.delta() == 5 * time.millisecond
}
