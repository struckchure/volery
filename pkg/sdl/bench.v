module sdl

import volery.pkg.window

// The runner's side of the bench mode (`VOLERY_BENCH_SECS`, see
// `volery.window`'s bench.v): count the updates of the measured span and
// print the result line.

// bench_top_systems is how many systems the `VOLERY_BENCH_SYSTEMS` line
// lists unless the variable of the same name asks for another number.
const bench_top_systems = 16

// BenchRun counts frames: a warm-up from the first update, then
// `config.secs` seconds of measurement.
struct BenchRun {
	config window.BenchConfig
mut:
	started       bool
	measuring     bool
	start         u64
	measure_start u64
	wait_start    u64
	frames        u64
	// cpu_start is the process's CPU counters when the warm-up ended.
	cpu_start BenchCpu
	// top_systems is how many systems the systems line lists.
	top_systems int = bench_top_systems
	// hidden_frames counts the measured updates with an occluded window,
	// unfocused_frames those with no focused window (see `state_fields`).
	hidden_frames    u64
	unfocused_frames u64
}

// state_fields says how much of the run the windows were out of sight, as
// `key=value` fields: `hidden` is the share of frames with an occluded
// window, `unfocused` the share with no focused window. Both should be 0.00
// for figures to compare: macOS holds a window it does not show to one
// frame per refresh, and a process that mostly waits is run on the slower
// cores at a low clock, so its work takes two to four times as long. A
// window that was never shown (the user is in another Space) gets no
// occlusion event and reports only `unfocused`.
fn (b &BenchRun) state_fields() string {
	if b.frames == 0 {
		return ''
	}
	n := f64(b.frames)
	return ' hidden=${f64(b.hidden_frames) / n:.2f} unfocused=${f64(b.unfocused_frames) / n:.2f}'
}

// BenchResult is one finished measurement.
pub struct BenchResult {
pub:
	frames u64
	// secs is the measured span; wait_secs the part of it spent waiting
	// for the display.
	secs      f64
	wait_secs f64
}

// fps is the frame rate over the measured span.
pub fn (r BenchResult) fps() f64 {
	return if r.secs > 0 { f64(r.frames) / r.secs } else { 0 }
}

// frame_ms is the mean time per frame in milliseconds.
pub fn (r BenchResult) frame_ms() f64 {
	return if r.frames > 0 { r.secs * 1000 / f64(r.frames) } else { 0 }
}

// work_ms is the mean time per frame without the wait for the display.
pub fn (r BenchResult) work_ms() f64 {
	return if r.frames > 0 { (r.secs - r.wait_secs) * 1000 / f64(r.frames) } else { 0 }
}

// line is the machine-readable result: `VOLERY_BENCH` and `key=value`
// fields separated by single spaces.
pub fn (r BenchResult) line() string {
	return 'VOLERY_BENCH fps=${r.fps():.2f} frames=${r.frames} secs=${r.secs:.3f} wait_secs=${r.wait_secs:.3f} frame_ms=${r.frame_ms():.3f} work_ms=${r.work_ms():.3f}'
}

// tick is called after every update with the clock and the total display
// wait so far (both in nanoseconds). It returns the result once the
// measured span is over. The update that ends the warm-up is not counted;
// every later one is, so `frames` updates took `secs` seconds.
fn (mut b BenchRun) tick(now u64, wait u64) ?BenchResult {
	if !b.started {
		b.started = true
		b.start = now
	}
	if !b.measuring {
		if f64(now - b.start) / 1e9 >= b.config.warmup {
			b.measuring = true
			b.measure_start = now
			b.wait_start = wait
			b.frames = 0
		}
		return none
	}
	b.frames++
	secs := f64(now - b.measure_start) / 1e9
	if secs < b.config.secs {
		return none
	}
	return BenchResult{
		frames:    b.frames
		secs:      secs
		wait_secs: f64(wait - b.wait_start) / 1e9
	}
}

// aborted_line reports a bench run the app ended before the measurement
// was done (an error exit, or its last window closed).
fn (b &BenchRun) aborted_line(now u64) string {
	secs := if b.started { f64(now - b.start) / 1e9 } else { 0.0 }
	return 'VOLERY_BENCH aborted=1 measured_frames=${b.frames} run_secs=${secs:.3f}'
}
