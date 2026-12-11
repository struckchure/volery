module log

// The bench mode's span totals (bench_spans.v), in a build without the
// trace flags.

fn bench_time(times []BenchSpanTime, key string) ?BenchSpanTime {
	for t in times {
		if t.key == key {
			return t
		}
	}
	return none
}

fn test_spans_are_empty_while_off() {
	$if !volery_trace ?&& !volery_trace_chrome ?&& !volery_trace_tracy ? {
		set_bench_spans(.off)
		assert !bench_spans_on()
		assert !tracing()
		s := trace_span('schedule', 'volery.ecs', 'Update')
		assert s.bench_start == 0
		s.end()
		b := bench_span('commit')
		assert b.bench_start == 0
		b.end()
		bench_add('gpu', 5)
		assert bench_span_times().len == 0
	}
}

fn test_stage_level_times_stages_not_systems() {
	$if !volery_trace ?&& !volery_trace_chrome ?&& !volery_trace_tracy ? {
		set_bench_spans(.stages)
		defer {
			set_bench_spans(.off)
		}
		assert tracing()
		for _ in 0 .. 3 {
			s := trace_span('schedule', 'volery.ecs', 'Update')
			sys := trace_span('game.Move', 'system', '')
			sys.end()
			cmds := trace_span('system_commands', 'volery.ecs', 'game.Move')
			cmds.end()
			s.end()
		}
		sub := trace_span('sub app', 'volery.app', 'RenderApp')
		sub.end()
		bench_add('gpu', 2_000_000)
		times := bench_span_times()
		assert times.map(it.key) == ['schedule.Update', 'sub_app.RenderApp', 'gpu']
		update := bench_time(times, 'schedule.Update')?
		assert update.calls == 3
		assert !update.system
		gpu := bench_time(times, 'gpu')?
		assert gpu.ns == 2_000_000
		line := bench_stages_line(times, 2)
		assert line.starts_with('VOLERY_BENCH_STAGES frames=2 schedule.Update=')
		assert line.ends_with(' gpu=1.000')
	}
}

fn test_system_level_times_every_system() {
	$if !volery_trace ?&& !volery_trace_chrome ?&& !volery_trace_tracy ? {
		set_bench_spans(.systems)
		defer {
			set_bench_spans(.off)
		}
		a := trace_span('game.Move', 'system', '')
		a.end()
		c := trace_span('system_commands', 'volery.ecs', 'game.Move')
		c.end()
		bench_add('game.Slow', 3_000_000)
		times := bench_span_times()
		move := bench_time(times, 'game.Move')?
		assert move.system
		cmds := bench_time(times, 'commands.game.Move')?
		assert cmds.system
		assert !bench_stages_line(times, 1).contains('game.Move')
		assert bench_stages_line(times, 1).contains('game.Slow=3.000')
		assert bench_systems_line(times, 1, 1).starts_with('VOLERY_BENCH_SYSTEMS frames=1 systems=2 ')
		// Only the top one is listed.
		assert bench_systems_line(times, 1, 1).count('=') == 3
	}
}

fn test_reset_keeps_keys_and_drops_times() {
	$if !volery_trace ?&& !volery_trace_chrome ?&& !volery_trace_tracy ? {
		set_bench_spans(.stages)
		defer {
			set_bench_spans(.off)
		}
		a := bench_span('commit')
		a.end()
		assert bench_span_times().len == 1
		reset_bench_spans()
		assert bench_span_times().len == 0
		b := bench_span('commit')
		b.end()
		times := bench_span_times()
		assert times.len == 1
		assert times[0].calls == 1
	}
}

fn test_same_key_from_two_strings_is_one_total() {
	$if !volery_trace ?&& !volery_trace_chrome ?&& !volery_trace_tracy ? {
		set_bench_spans(.stages)
		defer {
			set_bench_spans(.off)
		}
		one := 'Up' + 'date'
		two := 'Upd' + 'ate'
		a := trace_span('schedule', 'volery.ecs', one)
		a.end()
		b := trace_span('schedule', 'volery.ecs', two)
		b.end()
		times := bench_span_times()
		assert times.len == 1
		assert times[0].key == 'schedule.Update'
		assert times[0].calls == 2
	}
}
