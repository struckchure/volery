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

fn test_bench_state_fields() {
	b := BenchRun{
		frames:           200
		hidden_frames:    50
		unfocused_frames: 200
	}
	assert b.state_fields() == ' hidden=0.25 unfocused=1.00'
	assert BenchRun{}.state_fields() == ''
}

fn test_bench_cpu_fields() {
	a := BenchCpu{
		ok:           true
		cpu_ns:       1_000_000
		instructions: 10_000_000
		cycles:       5_000_000
		p_cycles:     1_000_000
	}
	b := BenchCpu{
		ok:           true
		cpu_ns:       201_000_000
		instructions: 1_210_000_000
		cycles:       605_000_000
		p_cycles:     301_000_000
	}
	// 100 frames: 2 ms of CPU, 12 M instructions and 6 M cycles each, at
	// 3 GHz, half of it on performance cores.
	assert bench_cpu_fields(a, b, 100) == ' cpu_ms=2.000 minstr=12.000 mcycles=6.000 ghz=3.00 pcore=0.50'
	// No counters on this platform, or nothing measured: no fields.
	assert bench_cpu_fields(BenchCpu{}, b, 100) == ''
	assert bench_cpu_fields(a, b, 0) == ''
}

fn test_bench_cpu_counters_advance() {
	$if macos {
		a := bench_cpu_now()
		assert a.ok
		mut sum := u64(0)
		for i in 0 .. 200_000 {
			sum += u64(i) * 3
		}
		assert sum > 0
		b := bench_cpu_now()
		assert b.instructions > a.instructions
		assert b.cycles > a.cycles
	} $else {
		assert !bench_cpu_now().ok
	}
}
