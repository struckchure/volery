module window

fn test_bench_config_is_off_without_seconds() {
	assert !parse_bench_config('', '').enabled()
	assert !parse_bench_config('0', '3').enabled()
	assert !parse_bench_config('-2', '').enabled()
	assert !parse_bench_config('abc', '').enabled()
}

fn test_bench_config_reads_seconds_and_warmup() {
	c := parse_bench_config('8', '')
	assert c.enabled()
	assert c.secs == 8
	assert c.warmup == 5
	d := parse_bench_config('2.5', '0')
	assert d.secs == 2.5
	assert d.warmup == 0
	assert parse_bench_config('3', '-1').warmup == 5
	assert parse_bench_config('3', '1.5').warmup == 1.5
}

fn test_bench_display_wait_accumulates() {
	before := bench_display_wait()
	bench_add_display_wait(bench_now() - 1000)
	assert bench_display_wait() - before >= 1000
}

fn test_bench_mode_is_off_by_default() {
	// The test environment does not set VOLERY_BENCH_SECS.
	assert !bench_enabled()
	assert !bench_config().enabled()
}
