// volery.time: Bevy 0.20's `bevy_time` without the App parts
// (crates/bevy_time): the `Time[T]` clock with its `Real`, `Virtual` and
// `Fixed` contexts, `Timer`, `TimerMode`, `Stopwatch`, and the update logic
// of `time_system` and the fixed loop as plain functions Phase 2 calls from
// its systems. Durations are vlib's `time.Duration` (i64 nanoseconds),
// instants `volery.platform.Instant`. Parity notes are in README.md.
module time

import time

// Empty is the context of the generic clock that most systems read
// (Bevy's `Time<()>`, the default type parameter). Bevy's `Time` is
// `Time[Empty]` here.
pub struct Empty {}

// default_wrap_period is how often `elapsed_wrapped` wraps: one hour.
pub const default_wrap_period = 3600 * time.second

// Time is a clock with context `T`: `Empty`, `Real`, `Virtual` or `Fixed`
// (time.rs:192). The zero value is Bevy's `Default` for every context.
// Methods that only some contexts have fail to compile on the others.
pub struct Time[T] {
mut:
	context                  T
	wrap_period              time.Duration = default_wrap_period
	delta                    time.Duration
	delta_secs               f32
	delta_secs_f64           f64
	elapsed                  time.Duration
	elapsed_secs             f32
	elapsed_secs_f64         f64
	elapsed_wrapped          time.Duration
	elapsed_secs_wrapped     f32
	elapsed_secs_wrapped_f64 f64
}

// new_time_with creates a clock with the given context (`Time::new_with`).
pub fn new_time_with[T](context T) Time[T] {
	return Time[T]{
		context: context
	}
}

// advance_by advances the clock by `delta` and updates every cached value.
pub fn (mut t Time[T]) advance_by(delta time.Duration) {
	t.delta = delta
	t.delta_secs = secs_f32(delta)
	t.delta_secs_f64 = secs_f64(delta)
	t.elapsed += delta
	t.elapsed_secs = secs_f32(t.elapsed)
	t.elapsed_secs_f64 = secs_f64(t.elapsed)
	t.elapsed_wrapped = duration_rem(t.elapsed, t.wrap_period)
	t.elapsed_secs_wrapped = secs_f32(t.elapsed_wrapped)
	t.elapsed_secs_wrapped_f64 = secs_f64(t.elapsed_wrapped)
}

// advance_to advances the clock to the total time `elapsed`; panics if that
// is earlier than now.
pub fn (mut t Time[T]) advance_to(elapsed time.Duration) {
	if elapsed < t.elapsed {
		panic('tried to move time backwards to an earlier elapsed moment')
	}
	t.advance_by(elapsed - t.elapsed)
}

// wrap_period returns how often `elapsed_wrapped` wraps.
pub fn (t &Time[T]) wrap_period() time.Duration {
	return t.wrap_period
}

// set_wrap_period sets how often `elapsed_wrapped` wraps (from the next
// update); panics on zero.
pub fn (mut t Time[T]) set_wrap_period(wrap_period time.Duration) {
	if wrap_period == 0 {
		panic('division by zero')
	}
	t.wrap_period = wrap_period
}

// delta returns the time advanced by the last update.
pub fn (t &Time[T]) delta() time.Duration {
	return t.delta
}

// delta_secs returns `delta` in seconds as f32.
pub fn (t &Time[T]) delta_secs() f32 {
	return t.delta_secs
}

// delta_secs_f64 returns `delta` in seconds as f64.
pub fn (t &Time[T]) delta_secs_f64() f64 {
	return t.delta_secs_f64
}

// elapsed returns the total time since the clock started.
pub fn (t &Time[T]) elapsed() time.Duration {
	return t.elapsed
}

// elapsed_secs returns `elapsed` in seconds as f32 (loses precision after
// hours; prefer `elapsed_secs_wrapped` for shaders).
pub fn (t &Time[T]) elapsed_secs() f32 {
	return t.elapsed_secs
}

// elapsed_secs_f64 returns `elapsed` in seconds as f64.
pub fn (t &Time[T]) elapsed_secs_f64() f64 {
	return t.elapsed_secs_f64
}

// elapsed_wrapped returns `elapsed` modulo the wrap period.
pub fn (t &Time[T]) elapsed_wrapped() time.Duration {
	return t.elapsed_wrapped
}

// elapsed_secs_wrapped returns `elapsed_wrapped` in seconds as f32.
pub fn (t &Time[T]) elapsed_secs_wrapped() f32 {
	return t.elapsed_secs_wrapped
}

// elapsed_secs_wrapped_f64 returns `elapsed_wrapped` in seconds as f64.
pub fn (t &Time[T]) elapsed_secs_wrapped_f64() f64 {
	return t.elapsed_secs_wrapped_f64
}

// context returns the context (`Time::context`).
pub fn (t &Time[T]) context() T {
	return t.context
}

// as_generic returns a copy of the clock with the `Empty` context (Bevy's
// `as_generic`, used to publish `Time<()>`).
pub fn (t &Time[T]) as_generic() Time[Empty] {
	return Time[Empty]{
		wrap_period:              t.wrap_period
		delta:                    t.delta
		delta_secs:               t.delta_secs
		delta_secs_f64:           t.delta_secs_f64
		elapsed:                  t.elapsed
		elapsed_secs:             t.elapsed_secs
		elapsed_secs_f64:         t.elapsed_secs_f64
		elapsed_wrapped:          t.elapsed_wrapped
		elapsed_secs_wrapped:     t.elapsed_secs_wrapped
		elapsed_secs_wrapped_f64: t.elapsed_secs_wrapped_f64
	}
}

// duration_rem is Bevy's `duration_rem` (time.rs), including its `as u32`
// cast of the quotient.
fn duration_rem(dividend time.Duration, divisor time.Duration) time.Duration {
	quotient := u32(u64(dividend) / u64(divisor))
	return dividend - time.Duration(i64(quotient) * i64(divisor))
}
