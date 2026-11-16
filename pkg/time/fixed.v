module time

import time
import math.bits

// default_timestep is the fixed step: 15625 µs, 64 Hz.
pub const default_timestep = 15625 * time.microsecond

// Fixed is the context of the fixed-timestep clock: virtual time is
// accumulated as `overstep` and spent in whole timesteps (fixed.rs:69). Its
// zero value is Bevy's `Default` (64 Hz).
pub struct Fixed {
mut:
	timestep time.Duration = default_timestep
	overstep time.Duration
}

// new_fixed_time_from_duration creates a fixed clock with the given step
// (`Time::<Fixed>::from_duration`); panics on zero.
pub fn new_fixed_time_from_duration(timestep time.Duration) Time[Fixed] {
	mut t := Time[Fixed]{}
	t.set_timestep(timestep)
	return t
}

// new_fixed_time_from_seconds creates a fixed clock with a step in seconds
// (`Time::<Fixed>::from_seconds`).
pub fn new_fixed_time_from_seconds(seconds f64) Time[Fixed] {
	mut t := Time[Fixed]{}
	t.set_timestep_seconds(seconds)
	return t
}

// new_fixed_time_from_hz creates a fixed clock running at `hz`
// (`Time::<Fixed>::from_hz`).
pub fn new_fixed_time_from_hz(hz f64) Time[Fixed] {
	mut t := Time[Fixed]{}
	t.set_timestep_hz(hz)
	return t
}

// timestep returns the fixed step.
pub fn (t &Time[Fixed]) timestep() time.Duration {
	return t.context.timestep
}

// set_timestep sets the fixed step; panics on zero.
pub fn (mut t Time[Fixed]) set_timestep(timestep time.Duration) {
	if timestep == 0 {
		panic('attempted to set fixed timestep to zero')
	}
	t.context.timestep = timestep
}

// set_timestep_seconds sets the fixed step in seconds; panics unless it is
// positive and finite (and, as in Bevy, if it rounds to zero).
pub fn (mut t Time[Fixed]) set_timestep_seconds(seconds f64) {
	if bits.f64_bits(seconds) >> 63 != 0 {
		panic('seconds less than or equal to zero')
	}
	if !is_finite_f64(seconds) {
		panic('seconds is infinite')
	}
	t.set_timestep(duration_from_secs_f64(seconds))
}

// set_timestep_hz sets the fixed step as a frequency; panics unless it is
// positive and finite.
pub fn (mut t Time[Fixed]) set_timestep_hz(hz f64) {
	if bits.f64_bits(hz) >> 63 != 0 {
		panic('Hz less than or equal to zero')
	}
	if !is_finite_f64(hz) {
		panic('Hz is infinite')
	}
	t.set_timestep_seconds(1.0 / hz)
}

// overstep returns the accumulated time not yet spent in fixed steps.
pub fn (t &Time[Fixed]) overstep() time.Duration {
	return t.context.overstep
}

// accumulate_overstep adds `delta` to the overstep.
pub fn (mut t Time[Fixed]) accumulate_overstep(delta time.Duration) {
	t.context.overstep += delta
}

// discard_overstep removes up to `discard` from the overstep.
pub fn (mut t Time[Fixed]) discard_overstep(discard time.Duration) {
	t.context.overstep = saturating_sub(t.context.overstep, discard)
}

// overstep_fraction returns overstep / timestep as f32, the interpolation
// factor between the last two fixed steps.
pub fn (t &Time[Fixed]) overstep_fraction() f32 {
	return secs_f32(t.context.overstep) / secs_f32(t.context.timestep)
}

// overstep_fraction_f64 returns overstep / timestep as f64.
pub fn (t &Time[Fixed]) overstep_fraction_f64() f64 {
	return secs_f64(t.context.overstep) / secs_f64(t.context.timestep)
}

// expend spends one timestep of the overstep and advances the clock by it,
// or returns false if less than a timestep is left. Bevy keeps it private
// to the fixed loop; it is public here because Phase 2's loop lives in the
// App module.
pub fn (mut t Time[Fixed]) expend() bool {
	timestep := t.context.timestep
	new_value := checked_sub(t.context.overstep, timestep) or { return false }
	t.context.overstep = new_value
	t.advance_by(timestep)
	return true
}
