module main

import time
import volery.pkg.time as vtime
import volery.pkg.platform
import volery.pkg.log as vlog

// Bevy crates/bevy_time/src/virt.rs tests. Bevy calls the private
// `advance_with_raw_delta`; these tests feed the same raw delta through the
// public path, `update_virtual_time` with a real clock whose last delta is it.

fn advance_raw(mut t vtime.Time[vtime.Virtual], raw time.Duration) {
	mut real := vtime.new_real_time(platform.instant_from_nanos(0))
	real.update_with_duration(0)
	real.update_with_duration(raw)
	assert real.delta() == raw
	mut current := vtime.Time[vtime.Empty]{}
	vtime.update_virtual_time(mut current, mut t, real)
	assert current.delta() == t.delta()
}

const f32_epsilon = f32(1.1920929e-07)

fn vms(n i64) time.Duration {
	return n * time.millisecond
}

fn absf(x f32) f32 {
	return if x < 0 { -x } else { x }
}

// virt.rs:295
fn test_default() {
	t := vtime.Time[vtime.Virtual]{}
	assert !t.is_paused()
	assert t.relative_speed() == 1.0
	assert t.max_delta() == vtime.default_max_delta
	assert t.delta() == 0
	assert t.elapsed() == 0
}

// virt.rs:306
fn test_advance() {
	mut t := vtime.Time[vtime.Virtual]{}
	advance_raw(mut t, vms(125))
	assert t.delta() == vms(125)
	assert t.elapsed() == vms(125)
	advance_raw(mut t, vms(125))
	assert t.delta() == vms(125)
	assert t.elapsed() == vms(250)
	advance_raw(mut t, vms(125))
	assert t.delta() == vms(125)
	assert t.elapsed() == vms(375)
	advance_raw(mut t, vms(125))
	assert t.delta() == vms(125)
	assert t.elapsed() == vms(500)
}

// virt.rs:331
fn test_relative_speed() {
	mut t := vtime.Time[vtime.Virtual]{}
	t.set_max_delta(time.second)
	advance_raw(mut t, vms(250))
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 1.0
	assert t.delta() == vms(250)
	assert t.elapsed() == vms(250)
	t.set_relative_speed_f64(2.0)
	assert t.relative_speed() == 2.0
	assert t.effective_speed() == 1.0
	advance_raw(mut t, vms(250))
	assert t.relative_speed() == 2.0
	assert t.effective_speed() == 2.0
	assert t.delta() == vms(500)
	assert t.elapsed() == vms(750)
	t.set_relative_speed_f64(0.5)
	assert t.relative_speed() == 0.5
	assert t.effective_speed() == 2.0
	advance_raw(mut t, vms(250))
	assert t.relative_speed() == 0.5
	assert t.effective_speed() == 0.5
	assert t.delta() == vms(125)
	assert t.elapsed() == vms(875)
}

// virt.rs:368
fn test_pause() {
	mut t := vtime.Time[vtime.Virtual]{}
	advance_raw(mut t, vms(250))
	assert !t.is_paused()
	assert !t.was_paused()
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 1.0
	assert t.delta() == vms(250)
	assert t.elapsed() == vms(250)
	t.pause()
	assert t.is_paused()
	assert !t.was_paused()
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 1.0
	advance_raw(mut t, vms(250))
	assert t.is_paused()
	assert t.was_paused()
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 0.0
	assert t.delta() == 0
	assert t.elapsed() == vms(250)
	t.unpause()
	assert !t.is_paused()
	assert t.was_paused()
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 0.0
	advance_raw(mut t, vms(250))
	assert !t.is_paused()
	assert !t.was_paused()
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 1.0
	assert t.delta() == vms(250)
	assert t.elapsed() == vms(500)
}

// virt.rs:414
fn test_max_delta() {
	mut t := vtime.Time[vtime.Virtual]{}
	t.set_max_delta(vms(500))
	advance_raw(mut t, vms(250))
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 1.0
	assert t.delta() == vms(250)
	assert t.elapsed() == vms(250)
	advance_raw(mut t, vms(500))
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 1.0
	assert t.delta() == vms(500)
	assert t.elapsed() == vms(750)
	advance_raw(mut t, vms(750))
	assert t.relative_speed() == 1.0
	assert absf(t.effective_speed() - f32(500.0) / f32(750.0)) < f32_epsilon
	assert t.delta() == vms(500)
	assert t.elapsed() == vms(1250)
	t.set_max_delta(time.second)
	assert t.max_delta() == time.second
	advance_raw(mut t, vms(750))
	assert t.relative_speed() == 1.0
	assert t.effective_speed() == 1.0
	assert t.delta() == vms(750)
	assert t.elapsed() == vms(2000)
	advance_raw(mut t, vms(1250))
	assert t.relative_speed() == 1.0
	assert absf(t.effective_speed() - f32(1000.0) / f32(1250.0)) < f32_epsilon
	assert t.delta() == vms(1000)
	assert t.elapsed() == vms(3000)
}

// virt.rs:459
fn test_max_delta_clamps_after_relative_speed() {
	mut t := vtime.Time[vtime.Virtual]{}
	t.set_relative_speed_f64(2000.0)
	t.set_max_delta(time.second)
	advance_raw(mut t, vms(16))
	assert t.delta() == t.max_delta()
	// 62.5 = max_delta / raw_delta = 1000 / 16
	assert t.effective_speed() == 62.5
}

// virt.rs:472
fn test_dont_overclamp_at_low_speed() {
	mut t := vtime.Time[vtime.Virtual]{}
	t.set_relative_speed_f64(0.01)
	t.set_max_delta(vms(10))
	delta := vms(16)
	advance_raw(mut t, delta)
	assert t.delta() == delta / 100
}

// Not in Bevy: `update_virtual_time` publishes virtual time as the generic clock.
fn test_update_virtual_time_publishes_generic() {
	mut real := vtime.new_real_time(platform.instant_from_nanos(0))
	real.update_with_duration(0)
	real.update_with_duration(vms(100))
	mut virt := vtime.Time[vtime.Virtual]{}
	virt.set_relative_speed(2.0)
	mut current := vtime.Time[vtime.Empty]{}
	vtime.update_virtual_time(mut current, mut virt, real)
	assert virt.delta() == vms(200)
	assert current.delta() == vms(200)
	assert current.elapsed() == virt.elapsed()
}

// Bevy virt.rs:256 logs the clamp with `debug!`; ours goes through
// volery.pkg.log at debug level under this module's target.
fn test_clamp_is_logged_at_debug() {
	mut sink := &vlog.CaptureSink{}
	vlog.install(level: .debug, sinks: [sink], read_env: false)!
	defer {
		vlog.reset()
	}
	mut t := vtime.Time[vtime.Virtual]{}
	advance_raw(mut t, vms(500))
	assert t.delta() == vtime.default_max_delta
	msgs := sink.records.filter(it.level == .debug && it.target == 'volery.pkg.time')
	assert msgs.len == 1, '${sink.records}'
	assert msgs[0].message.starts_with('delta time larger than maximum delta')
}
