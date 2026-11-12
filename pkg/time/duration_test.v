module main

import time
import volery.pkg.time as vtime
import math.bits

// The Rust `Duration` conversions Bevy relies on, checked against the
// examples in Rust's std documentation (core::time::Duration).

fn dur(s i64, ns i64) time.Duration {
	return time.Duration(s * 1_000_000_000 + ns)
}

fn test_from_secs_f64_matches_rust_examples() {
	assert vtime.duration_from_secs_f64(0.0) == dur(0, 0)
	assert vtime.duration_from_secs_f64(1e-20) == dur(0, 0)
	assert vtime.duration_from_secs_f64(4.2e-7) == dur(0, 420)
	assert vtime.duration_from_secs_f64(2.7) == dur(2, 700_000_000)
	assert vtime.duration_from_secs_f64(bits.f64_from_bits(1)) == dur(0, 0) // subnormal
	// conversion rounds to nearest
	assert vtime.duration_from_secs_f64(0.999e-9) == dur(0, 1)
	// Rust's 3e10 example exceeds the i64-nanosecond range (±292 years).
}

fn test_from_secs_f32_matches_rust_examples() {
	assert vtime.duration_from_secs_f32(0.0) == dur(0, 0)
	assert vtime.duration_from_secs_f32(1e-20) == dur(0, 0)
	assert vtime.duration_from_secs_f32(4.2e-7) == dur(0, 420)
	assert vtime.duration_from_secs_f32(2.7) == dur(2, 700_000_048)
	assert vtime.duration_from_secs_f32(bits.f32_from_bits(1)) == dur(0, 0) // subnormal
	assert vtime.duration_from_secs_f32(0.999e-9) == dur(0, 1)
	// 0.01f32 is 0.00999999977648…: rounds to 10 ms (Bevy's precise timer test)
	assert vtime.duration_from_secs_f32(0.01) == 10 * time.millisecond
}

fn test_from_secs_rounds_ties_to_even() {
	// 1e9 = 2^9 * 1953125, so m * 2^-10 s is m * 976562.5 ns exactly: odd m
	// lands on a tie, which rounds to the even neighbour.
	assert vtime.duration_from_secs_f64(pow2(-10)) == dur(0, 976_562) // .5 down to even
	assert vtime.duration_from_secs_f64(3.0 * pow2(-10)) == dur(0, 2_929_688) // .5 up to even
	assert vtime.duration_from_secs_f64(2.0 * pow2(-10)) == dur(0, 1_953_125) // exact
	// Just below and above a tie round normally.
	assert vtime.duration_from_secs_f64(bits.f64_from_bits(bits.f64_bits(pow2(-10)) - 1)) == dur(0, 976_562)
	assert vtime.duration_from_secs_f64(bits.f64_from_bits(bits.f64_bits(pow2(-10)) + 1)) == dur(0, 976_563)
	// 2^-30 s = 0.931322574615478515625 ns -> 1; 2^-32 s = 0.2328 ns -> 0
	assert vtime.duration_from_secs_f64(pow2(-30)) == dur(0, 1)
	assert vtime.duration_from_secs_f64(pow2(-32)) == dur(0, 0)
	// 1024.0 takes the whole-seconds path; 1024.5 = 2049 * 2^-1 the shift path.
	assert vtime.duration_from_secs_f64(1024.0) == dur(1024, 0)
	assert vtime.duration_from_secs_f64(1024.5) == dur(1024, 500_000_000)
}

fn pow2(e int) f64 {
	return bits.f64_from_bits(u64(1023 + e) << 52)
}

fn test_as_secs_matches_rust() {
	assert vtime.secs_f32(dur(2, 700_000_000)) == f32(2.7)
	assert vtime.secs_f64(dur(2, 700_000_000)) == 2.7
	assert vtime.secs_f32(250 * time.millisecond) == 0.25
	assert vtime.secs_f64(dur(0, 1)) == 1e-9
}

fn test_mul_f64_matches_rust_examples() {
	assert vtime.mul_f64(dur(2, 700_000_000), 3.14) == dur(8, 478_000_000)
	assert vtime.mul_f64(dur(2, 700_000_000), 3.14e5) == dur(847_800, 0)
}

fn test_saturating_and_checked() {
	assert vtime.saturating_sub(time.second, 2 * time.second) == 0
	assert vtime.saturating_sub(2 * time.second, time.second) == time.second
	assert vtime.checked_sub(time.second, 2 * time.second) == none
	assert vtime.checked_sub(2 * time.second, time.second)? == time.second
	assert vtime.saturating_add(time.Duration(max_i64), time.second) == time.Duration(max_i64)
}
