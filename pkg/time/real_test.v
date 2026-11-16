module main

import time
import volery.pkg.time as vtime
import volery.pkg.platform

// Bevy crates/bevy_time/src/real.rs tests.

// real.rs:149: waits until instant_now() has increased.
fn wait() {
	start := platform.instant_now()
	for !(start < platform.instant_now()) {
	}
}

// real.rs:155
fn test_update() {
	startup := platform.instant_now()
	mut t := vtime.new_real_time(startup)
	assert t.startup() == startup
	assert t.first_update() == none
	assert t.last_update() == none
	assert t.delta() == 0
	assert t.elapsed() == 0
	wait()
	t.update()
	assert t.first_update() != none
	assert t.last_update() != none
	assert t.delta() == 0
	assert t.elapsed() == 0
	wait()
	t.update()
	assert t.first_update() != none
	assert t.last_update() != none
	assert t.last_update()? != t.first_update()?
	assert t.delta() != 0
	assert t.elapsed() == t.delta()
	wait()
	prev_elapsed := t.elapsed()
	t.update()
	assert t.delta() != 0
	assert t.elapsed() == prev_elapsed + t.delta()
}

// real.rs:191
fn test_update_with_instant() {
	startup := platform.instant_now()
	mut t := vtime.new_real_time(startup)
	wait()
	first_update := platform.instant_now()
	t.update_with_instant(first_update)
	assert t.startup() == startup
	assert t.first_update()? == first_update
	assert t.last_update()? == first_update
	assert t.delta() == 0
	assert t.elapsed() == 0
	wait()
	second_update := platform.instant_now()
	t.update_with_instant(second_update)
	assert t.first_update()? == first_update
	assert t.last_update()? == second_update
	assert t.delta() == second_update.duration_since(first_update)
	assert t.elapsed() == second_update.duration_since(first_update)
	wait()
	third_update := platform.instant_now()
	t.update_with_instant(third_update)
	assert t.first_update()? == first_update
	assert t.last_update()? == third_update
	assert t.delta() == third_update.duration_since(second_update)
	assert t.elapsed() == third_update.duration_since(first_update)
}

// real.rs:225
fn test_update_with_duration() {
	startup := platform.instant_now()
	mut t := vtime.new_real_time(startup)
	t.update_with_duration(time.second)
	assert t.startup() == startup
	assert t.first_update()? == startup.add(time.second)
	assert t.last_update()? == startup.add(time.second)
	assert t.delta() == 0
	assert t.elapsed() == 0
	t.update_with_duration(time.second)
	assert t.first_update()? == startup.add(time.second)
	assert t.last_update()? == startup.add(2 * time.second)
	assert t.delta() == time.second
	assert t.elapsed() == time.second
	t.update_with_duration(time.second)
	assert t.first_update()? == startup.add(time.second)
	assert t.last_update()? == startup.add(3 * time.second)
	assert t.delta() == time.second
	assert t.elapsed() == 2 * time.second
}

// Not in Bevy: the zero value records startup as now, as Bevy's `Default`.
fn test_default_startup_is_now() {
	before := platform.instant_now()
	t := vtime.Time[vtime.Real]{}
	after := platform.instant_now()
	assert !(t.startup() < before)
	assert !(after < t.startup())
}
