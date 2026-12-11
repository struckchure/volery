@[has_globals]
module window

import os
import time

// Bench mode: with `VOLERY_BENCH_SECS=<n>` set, a windowed app warms up for
// `VOLERY_BENCH_WARMUP` seconds (default 5), counts frames for n seconds,
// prints one `VOLERY_BENCH ...` line to stderr and exits with status 0. The
// window backend's runner does the counting (`volery.sdl`); the render side
// reports how long it waited for the display, so the line can give the work
// time per frame. The shared state lives here because both sides import
// this module and neither imports the other.
//
// In bench mode windows present without vsync, the app updates
// continuously with or without focus, input scripts are off, and an
// `AppExit` the app writes itself (an example's bounded probe run) is
// ignored until the measurement is done. See `tools/bench.vsh`.
//
// A second line, `VOLERY_BENCH_STAGES frames=<n> <key>=<ms> ...`, says where
// the frame went: the mean milliseconds per frame of each schedule
// (`schedule.<label>`), of extraction (`extract.<sub-app>`), of the render
// stages (`prepare_view`, `main_pass`, each post-processing stage,
// `render_views`, `swapchain_pass`, `commit`), of the waits (`drawable_wait`
// for the display, `frame_wait` for the GPU to finish an older frame) and
// of the GPU itself (`gpu`, Metal only). Times are inclusive: `frame` is
// all of `App.update`, a schedule contains its systems. Then `hidden` and
// `unfocused`, the shares of frames with an occluded window and without a
// focused one, and on macOS the process's CPU counters per frame: `cpu_ms`
// (all threads), `minstr` and `mcycles` (millions of instructions and
// cycles), `ghz` (mean clock) and `pcore` (share on performance cores).
// macOS holds a window it does not show to the refresh rate, and a process
// that mostly waits is run on the slower cores at a low clock: `work_ms` of
// such a run is two to four times a visible one's, `minstr` is the same.
// `VOLERY_BENCH_SYSTEMS=<n>` adds a `VOLERY_BENCH_SYSTEMS` line with the n
// slowest systems (1 lists 16). The spans are `volery.log`'s bench_spans.v.

// BenchConfig is the bench mode's settings; `secs == 0` means off.
pub struct BenchConfig {
pub:
	secs   f64
	warmup f64 = 5
}

// enabled reports whether bench mode is on.
pub fn (c BenchConfig) enabled() bool {
	return c.secs > 0
}

// parse_bench_config reads the values of `VOLERY_BENCH_SECS` and
// `VOLERY_BENCH_WARMUP`. An empty, zero or negative `secs` is off; an empty
// or negative `warmup` is the 5 s default.
pub fn parse_bench_config(secs string, warmup string) BenchConfig {
	s := secs.f64()
	if !(s > 0) {
		return BenchConfig{}
	}
	w := warmup.f64()
	return BenchConfig{
		secs:   s
		warmup: if warmup.trim_space() == '' || w < 0 { 5 } else { w }
	}
}

struct BenchState {
mut:
	loaded  bool
	on      bool
	config  BenchConfig
	wait_ns u64
}

__global bench_state = BenchState{}

// bench_config returns the bench settings from the environment, read once.
pub fn bench_config() BenchConfig {
	if !bench_state.loaded {
		bench_state.config = parse_bench_config(os.getenv('VOLERY_BENCH_SECS'), os.getenv('VOLERY_BENCH_WARMUP'))
		bench_state.on = bench_state.config.enabled()
		bench_state.loaded = true
	}
	return bench_state.config
}

// bench_enabled reports whether bench mode is on: after the first call, one
// load of a global.
@[inline]
pub fn bench_enabled() bool {
	if !bench_state.loaded {
		bench_config()
	}
	return bench_state.on
}

// bench_now is the monotonic clock of the bench counters, in nanoseconds.
@[inline]
pub fn bench_now() u64 {
	return time.sys_mono_now()
}

// bench_add_display_wait adds the time since `start` (a `bench_now` value)
// to the time spent waiting for the display. The render side calls it
// around the calls that can block on presentation (the next Metal
// drawable, a GL buffer swap, a D3D11 present), in bench mode only.
pub fn bench_add_display_wait(start u64) {
	bench_state.wait_ns += time.sys_mono_now() - start
}

// bench_display_wait is the total time spent waiting for the display so
// far, in nanoseconds.
pub fn bench_display_wait() u64 {
	return bench_state.wait_ns
}
