module time

import time
import math.bits

// Durations are vlib's `time.Duration` (i64 nanoseconds; spec §3.8). Bevy
// uses Rust's `core::time::Duration` (u64 seconds + u32 nanoseconds). These
// helpers reproduce the Rust conversions Bevy relies on bit for bit, so
// cached seconds and float-built durations match Bevy's exactly.

const nanos_per_sec = i64(1_000_000_000)

// secs_f32 is Rust's `Duration::as_secs_f32`: `secs as f32 + nanos as f32 / 1e9`.
pub fn secs_f32(d time.Duration) f32 {
	n := i64(d)
	return f32(n / nanos_per_sec) + f32(n % nanos_per_sec) / f32(nanos_per_sec)
}

// secs_f64 is Rust's `Duration::as_secs_f64`: `secs as f64 + nanos as f64 / 1e9`.
pub fn secs_f64(d time.Duration) f64 {
	n := i64(d)
	return f64(n / nanos_per_sec) + f64(n % nanos_per_sec) / f64(nanos_per_sec)
}

// duration_from_secs_f32 is Rust's `Duration::from_secs_f32`: the exact
// value of `secs` rounded to the nearest nanosecond, ties to even. Panics
// on a negative, NaN or too large value, as Rust does.
pub fn duration_from_secs_f32(secs f32) time.Duration {
	// f32 -> f64 is exact, and Rust rounds the exact value either way.
	return duration_from_secs_f64(f64(secs))
}

// duration_from_secs_f64 is Rust's `Duration::from_secs_f64`: the exact
// value of `secs` rounded to the nearest nanosecond, ties to even. Panics
// on a negative, NaN or too large value (the range here is ±292 years of
// nanoseconds, smaller than Rust's).
pub fn duration_from_secs_f64(secs f64) time.Duration {
	if secs != secs {
		panic('cannot convert float seconds to Duration: value is either too big or NaN')
	}
	if secs < 0 {
		panic('cannot convert float seconds to Duration: value is negative')
	}
	b := bits.f64_bits(secs)
	exp_field := int((b >> 52) & 0x7ff)
	frac := b & ((u64(1) << 52) - 1)
	if exp_field == 0x7ff {
		panic('cannot convert float seconds to Duration: value is either too big or NaN')
	}
	mut mant := frac
	mut e := -1074
	if exp_field != 0 {
		mant = frac | (u64(1) << 52)
		e = exp_field - 1075
	}
	if mant == 0 {
		return time.Duration(0)
	}
	max_ns := u64(max_i64)
	if e >= 0 {
		// secs = mant * 2^e is a whole number of seconds.
		if e > 11 {
			panic('cannot convert float seconds to Duration: value is either too big or NaN')
		}
		whole := mant << u64(e)
		if whole > max_ns / u64(nanos_per_sec) {
			panic('cannot convert float seconds to Duration: value is either too big or NaN')
		}
		return time.Duration(i64(whole * u64(nanos_per_sec)))
	}
	// ns = mant * 1e9 / 2^s, with P = mant * 1e9 < 2^83 held as (hi, lo).
	s := -e
	if s >= 128 {
		return time.Duration(0) // P < 2^84 is below half of 2^s: rounds to 0
	}
	hi, lo := bits.mul_64(mant, u64(nanos_per_sec))
	// q = P >> s, r = P mod 2^s, half = 2^(s-1)
	mut q_hi := u64(0)
	mut q_lo := u64(0)
	mut r_hi := u64(0)
	mut r_lo := u64(0)
	if s >= 64 {
		q_lo = hi >> u64(s - 64)
		r_hi = if s == 64 { u64(0) } else { hi & ((u64(1) << u64(s - 64)) - 1) }
		r_lo = lo
	} else {
		q_lo = (lo >> u64(s)) | (hi << u64(64 - s))
		q_hi = hi >> u64(s)
		r_lo = lo & ((u64(1) << u64(s)) - 1)
	}
	mut half_hi := u64(0)
	mut half_lo := u64(0)
	if s - 1 >= 64 {
		half_hi = u64(1) << u64(s - 1 - 64)
	} else {
		half_lo = u64(1) << u64(s - 1)
	}
	above := r_hi > half_hi || (r_hi == half_hi && r_lo > half_lo)
	tie := r_hi == half_hi && r_lo == half_lo
	if above || (tie && q_lo & 1 == 1) {
		q_lo++
		if q_lo == 0 {
			q_hi++
		}
	}
	if q_hi != 0 || q_lo > max_ns {
		panic('cannot convert float seconds to Duration: value is either too big or NaN')
	}
	return time.Duration(i64(q_lo))
}

// mul_f64 is Rust's `Duration::mul_f64`: `from_secs_f64(rhs * d.as_secs_f64())`.
pub fn mul_f64(d time.Duration, rhs f64) time.Duration {
	return duration_from_secs_f64(rhs * secs_f64(d))
}

// saturating_add adds, clamping at the largest Duration.
pub fn saturating_add(a time.Duration, b time.Duration) time.Duration {
	x := i64(a)
	y := i64(b)
	if y > 0 && x > max_i64 - y {
		return time.Duration(max_i64)
	}
	return time.Duration(x + y)
}

// saturating_sub subtracts, clamping at zero (Rust's unsigned Duration).
pub fn saturating_sub(a time.Duration, b time.Duration) time.Duration {
	if b >= a {
		return time.Duration(0)
	}
	return a - b
}

// checked_sub subtracts, or returns none if the result would be negative.
pub fn checked_sub(a time.Duration, b time.Duration) ?time.Duration {
	if b > a {
		return none
	}
	return a - b
}

// sub_duration subtracts and panics if the result would be negative, as
// Rust's `Duration - Duration` does.
fn sub_duration(a time.Duration, b time.Duration) time.Duration {
	return checked_sub(a, b) or { panic('overflow when subtracting durations') }
}

// is_finite_f64 reports whether x is neither infinite nor NaN.
fn is_finite_f64(x f64) bool {
	return (bits.f64_bits(x) >> 52) & 0x7ff != 0x7ff
}
