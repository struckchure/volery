module time

import time

// Stopwatch tracks elapsed time while unpaused (stopwatch.rs:34). It holds
// no references, so it can live in noscan storage (D7).
pub struct Stopwatch {
mut:
	elapsed   time.Duration
	is_paused bool
}

// new_stopwatch returns a running stopwatch at zero (`Stopwatch::new`).
pub fn new_stopwatch() Stopwatch {
	return Stopwatch{}
}

// elapsed returns the time accumulated so far.
pub fn (s Stopwatch) elapsed() time.Duration {
	return s.elapsed
}

// elapsed_secs returns `elapsed` in seconds as f32.
pub fn (s Stopwatch) elapsed_secs() f32 {
	return secs_f32(s.elapsed)
}

// elapsed_secs_f64 returns `elapsed` in seconds as f64.
pub fn (s Stopwatch) elapsed_secs_f64() f64 {
	return secs_f64(s.elapsed)
}

// set_elapsed sets the accumulated time.
pub fn (mut s Stopwatch) set_elapsed(t time.Duration) {
	s.elapsed = t
}

// tick adds `delta` unless paused (saturating) and returns the stopwatch,
// so calls chain: `sw.tick(dt).elapsed()`.
pub fn (mut s Stopwatch) tick(delta time.Duration) Stopwatch {
	if !s.is_paused {
		s.elapsed = saturating_add(s.elapsed, delta)
	}
	return s
}

// pause stops accumulating time.
pub fn (mut s Stopwatch) pause() {
	s.is_paused = true
}

// unpause resumes accumulating time.
pub fn (mut s Stopwatch) unpause() {
	s.is_paused = false
}

// is_paused reports whether the stopwatch is paused.
pub fn (s Stopwatch) is_paused() bool {
	return s.is_paused
}

// reset sets the elapsed time to zero (the paused state is kept).
pub fn (mut s Stopwatch) reset() {
	s.elapsed = time.Duration(0)
}

// TimerMode is whether a Timer stops when it finishes or starts over
// (timer.rs:497).
pub enum TimerMode {
	once
	repeating
}

// Timer counts down a duration as it is ticked (timer.rs:34). Repeating
// timers carry the overflow into the next period and report how many
// periods finished in one tick. It holds no references, so it can live in
// noscan storage (D7).
pub struct Timer {
mut:
	stopwatch                Stopwatch
	duration                 time.Duration
	mode                     TimerMode
	finished                 bool
	times_finished_this_tick u32
}

// new_timer creates a timer (`Timer::new`).
pub fn new_timer(duration time.Duration, mode TimerMode) Timer {
	return Timer{
		duration: duration
		mode:     mode
	}
}

// timer_from_seconds creates a timer from seconds (`Timer::from_seconds`;
// the duration is `Duration::from_secs_f32(duration)`).
pub fn timer_from_seconds(duration f32, mode TimerMode) Timer {
	return Timer{
		duration: duration_from_secs_f32(duration)
		mode:     mode
	}
}

// is_finished reports whether the timer has reached its duration. A
// repeating timer is finished only on the tick it wraps.
pub fn (t Timer) is_finished() bool {
	return t.finished
}

// just_finished reports whether the last tick finished the timer at least once.
pub fn (t Timer) just_finished() bool {
	return t.times_finished_this_tick > 0
}

// elapsed returns the time since the timer started or last wrapped.
pub fn (t Timer) elapsed() time.Duration {
	return t.stopwatch.elapsed()
}

// elapsed_secs returns `elapsed` in seconds as f32.
pub fn (t Timer) elapsed_secs() f32 {
	return t.stopwatch.elapsed_secs()
}

// elapsed_secs_f64 returns `elapsed` in seconds as f64.
pub fn (t Timer) elapsed_secs_f64() f64 {
	return t.stopwatch.elapsed_secs_f64()
}

// set_elapsed sets the elapsed time; nothing else changes until the next tick.
pub fn (mut t Timer) set_elapsed(d time.Duration) {
	t.stopwatch.set_elapsed(d)
}

// duration returns the timer's duration.
pub fn (t Timer) duration() time.Duration {
	return t.duration
}

// set_duration sets the timer's duration.
pub fn (mut t Timer) set_duration(d time.Duration) {
	t.duration = d
}

// finish ticks the timer by the remaining time.
pub fn (mut t Timer) finish() {
	remaining := t.remaining()
	t.tick(remaining)
}

// almost_finish ticks the timer to 1 ns before it finishes.
pub fn (mut t Timer) almost_finish() {
	remaining := saturating_sub(t.remaining(), time.Duration(1))
	t.tick(remaining)
}

// mode returns whether the timer repeats.
pub fn (t Timer) mode() TimerMode {
	return t.mode
}

// set_mode changes the mode; a finished once-timer switched to repeating
// starts over.
pub fn (mut t Timer) set_mode(mode TimerMode) {
	if t.mode != .repeating && mode == .repeating && t.finished {
		t.stopwatch.reset()
		t.finished = t.just_finished()
	}
	t.mode = mode
}

// tick advances the timer by `delta` and returns it, so calls chain:
// `if timer.tick(time.delta()).just_finished() { … }` (timer.rs:280-319).
pub fn (mut t Timer) tick(delta time.Duration) Timer {
	if t.is_paused() {
		t.times_finished_this_tick = 0
		if t.mode == .repeating {
			t.finished = false
		}
		return t
	}
	if t.mode != .repeating && t.finished {
		t.times_finished_this_tick = 0
		return t
	}
	t.stopwatch.tick(delta)
	t.finished = t.elapsed() >= t.duration
	if t.finished {
		if t.mode == .repeating {
			elapsed := u64(i64(t.elapsed()))
			dur := u64(i64(t.duration))
			// A zero duration finishes u32::MAX times and keeps no remainder.
			t.times_finished_this_tick = if dur == 0 { max_u32 } else { u32(elapsed / dur) }
			t.set_elapsed(if dur == 0 {
				time.Duration(0)
			} else {
				time.Duration(i64(elapsed % dur))
			})
		} else {
			t.times_finished_this_tick = 1
			t.set_elapsed(t.duration)
		}
	} else {
		t.times_finished_this_tick = 0
	}
	return t
}

// pause stops the timer from advancing.
pub fn (mut t Timer) pause() {
	t.stopwatch.pause()
}

// unpause lets the timer advance again.
pub fn (mut t Timer) unpause() {
	t.stopwatch.unpause()
}

// is_paused reports whether the timer is paused.
pub fn (t Timer) is_paused() bool {
	return t.stopwatch.is_paused()
}

// reset starts the timer over (the paused state is kept).
pub fn (mut t Timer) reset() {
	t.stopwatch.reset()
	t.finished = false
	t.times_finished_this_tick = 0
}

// fraction returns elapsed / duration in [0, 1] (1 for a zero duration).
pub fn (t Timer) fraction() f32 {
	if t.duration == 0 {
		return 1.0
	}
	return secs_f32(t.elapsed()) / secs_f32(t.duration)
}

// fraction_remaining returns 1 - fraction.
pub fn (t Timer) fraction_remaining() f32 {
	return 1.0 - t.fraction()
}

// remaining_secs returns the remaining time in seconds as f32.
pub fn (t Timer) remaining_secs() f32 {
	return secs_f32(t.remaining())
}

// remaining returns duration - elapsed; panics if elapsed was set past the
// duration, as Rust's `Duration` subtraction does.
pub fn (t Timer) remaining() time.Duration {
	return sub_duration(t.duration, t.elapsed())
}

// times_finished_this_tick returns how many times the last tick finished the
// timer (repeating timers can finish several times; u32::MAX for a zero
// duration).
pub fn (t Timer) times_finished_this_tick() u32 {
	return t.times_finished_this_tick
}

// tick_timers ticks every timer in `timers` by `delta` (a plain loop over
// a flat array, for timer columns; docs/bevy/03 §4.4).
@[direct_array_access]
pub fn tick_timers(mut timers []Timer, delta time.Duration) {
	for i in 0 .. timers.len {
		timers[i].tick(delta)
	}
}
