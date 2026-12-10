module sdl

import volery.pkg.window

const bench_test_ms = u64(1_000_000)

fn test_bench_run_counts_after_the_warmup() {
	mut b := BenchRun{
		config: window.parse_bench_config('1', '0.5')
	}
	// 10 ms frames from t = 100 ms; each waits 2 ms for the display.
	mut now := 100 * bench_test_ms
	mut wait := u64(0)
	mut ticks := 0
	mut got := ?BenchResult(none)
	for ticks < 1000 {
		ticks++
		if r := b.tick(now, wait) {
			got = r
			break
		}
		now += 10 * bench_test_ms
		wait += 2 * bench_test_ms
	}
	r := got or { panic('no result') }
	// Warm-up ends on tick 51 (500 ms after the first), 100 more frames
	// fill one second.
	assert ticks == 151
	assert r.frames == 100
	assert r.secs > 0.999 && r.secs < 1.001
	assert r.wait_secs > 0.199 && r.wait_secs < 0.201
	assert r.fps() > 99.9 && r.fps() < 100.1
	assert r.frame_ms() > 9.99 && r.frame_ms() < 10.01
	assert r.work_ms() > 7.99 && r.work_ms() < 8.01
}

fn test_bench_result_line() {
	r := BenchResult{
		frames:    300
		secs:      3
		wait_secs: 0.6
	}
	assert r.line() == 'VOLERY_BENCH fps=100.00 frames=300 secs=3.000 wait_secs=0.600 frame_ms=10.000 work_ms=8.000'
}

fn test_bench_aborted_line() {
	mut b := BenchRun{
		config: window.parse_bench_config('5', '1')
	}
	b.tick(1000 * bench_test_ms, 0)
	assert b.aborted_line(1500 * bench_test_ms) == 'VOLERY_BENCH aborted=1 measured_frames=0 run_secs=0.500'
}

fn test_interactive_is_off_by_default() {
	// Neither VOLERY_INTERACTIVE nor VOLERY_BENCH_SECS is set in tests.
	assert !interactive()
}
