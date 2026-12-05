module platform

import time

// Instant is a point on the monotonic clock, in nanoseconds since an
// unspecified start (Bevy re-exports `std::time::Instant`). Only
// differences between instants are meaningful.
pub struct Instant {
	ns u64
}

// ElapsedFn returns the nanoseconds elapsed since an arbitrary start,
// monotonically increasing (Bevy's `Instant::set_elapsed` getter).
pub type ElapsedFn = fn () u64

struct ElapsedGetter {
mut:
	f ?ElapsedFn
}

const elapsed_getter = &ElapsedGetter{}

// set_elapsed makes `instant_now` read `getter` instead of the OS clock
// (Bevy's `Instant::set_elapsed` in `no_std` builds). `-freestanding`
// programs have no OS clock and must call it before the first frame.
pub fn set_elapsed(getter ElapsedFn) {
	mut g := unsafe { elapsed_getter }
	g.f = getter
}

// instant_now returns the current monotonic time (`Instant::now()`): the
// `set_elapsed` getter when there is one, else vlib's `time.sys_mono_now()`
// (`clock_gettime(CLOCK_MONOTONIC)` on Linux, `mach_absolute_time` on macOS,
// `QueryPerformanceCounter` on Windows). `-freestanding` builds have only
// the getter.
pub fn instant_now() Instant {
	if f := elapsed_getter.f {
		return Instant{f()}
	}
	$if freestanding {
		panic('An elapsed time getter has not been provided to `Instant`. Please use `platform.set_elapsed(...)` before calling `platform.instant_now()`')
	} $else {
		return Instant{time.sys_mono_now()}
	}
}

// instant_from_nanos makes an Instant from a raw monotonic reading; for
// tests and for clocks fed by another thread (Bevy's `TimeSender`).
pub fn instant_from_nanos(ns u64) Instant {
	return Instant{ns}
}

// nanos returns the raw monotonic reading.
pub fn (i Instant) nanos() u64 {
	return i.ns
}

// duration_since returns the time from `earlier` to `i`, or zero if
// `earlier` is later (Rust's `duration_since`, saturating since Rust 1.60).
pub fn (i Instant) duration_since(earlier Instant) time.Duration {
	return i.saturating_duration_since(earlier)
}

// checked_duration_since returns the time from `earlier` to `i`, or none if
// `earlier` is later.
pub fn (i Instant) checked_duration_since(earlier Instant) ?time.Duration {
	if earlier.ns > i.ns {
		return none
	}
	return time.Duration(i64(i.ns - earlier.ns))
}

// saturating_duration_since returns the time from `earlier` to `i`, or zero.
pub fn (i Instant) saturating_duration_since(earlier Instant) time.Duration {
	if earlier.ns > i.ns {
		return time.Duration(0)
	}
	return time.Duration(i64(i.ns - earlier.ns))
}

// elapsed returns the time since `i`.
pub fn (i Instant) elapsed() time.Duration {
	return instant_now().saturating_duration_since(i)
}

// checked_add returns `i + d`, or none if the result is not representable.
// A negative `d` moves backwards.
pub fn (i Instant) checked_add(d time.Duration) ?Instant {
	n := i64(d)
	if n >= 0 {
		if u64(n) > max_u64 - i.ns {
			return none
		}
		return Instant{i.ns + u64(n)}
	}
	back := u64(-(n + 1)) + 1
	if back > i.ns {
		return none
	}
	return Instant{i.ns - back}
}

// checked_sub returns `i - d`, or none if the result is not representable.
pub fn (i Instant) checked_sub(d time.Duration) ?Instant {
	n := i64(d)
	if n >= 0 {
		if u64(n) > i.ns {
			return none
		}
		return Instant{i.ns - u64(n)}
	}
	fwd := u64(-(n + 1)) + 1
	if fwd > max_u64 - i.ns {
		return none
	}
	return Instant{i.ns + fwd}
}

// add returns `i + d`; panics on overflow, as Rust's `Instant + Duration`.
pub fn (i Instant) add(d time.Duration) Instant {
	return i.checked_add(d) or { panic('overflow when adding duration to instant') }
}

// sub returns `i - d`; panics on overflow, as Rust's `Instant - Duration`.
pub fn (i Instant) sub(d time.Duration) Instant {
	return i.checked_sub(d) or { panic('overflow when subtracting duration from instant') }
}

// < orders instants by time.
pub fn (a Instant) < (b Instant) bool {
	return a.ns < b.ns
}
