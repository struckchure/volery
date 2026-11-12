// Tests for volery.pkg.log (T14). bevy_log has no unit tests, so these check the
// rules spec §3.7 and Bevy's `LogPlugin` (bevy_log/src/lib.rs) define,
// through a capture sink.
module log

import os
import time

const t = target('volery.test')

fn capture(cfg_filter string) &CaptureSink {
	reset()
	mut sink := &CaptureSink{}
	install(filter: cfg_filter, sinks: [sink], read_env: false) or { panic(err) }
	return sink
}

// --- filter rules (bevy_log/src/lib.rs:422-450, EnvFilter syntax) -----------

fn test_default_level_is_info() {
	mut sink := capture('')
	t.error('e')
	t.warn('w')
	t.info('i')
	t.debug('d')
	t.trace('tr')
	assert sink.messages() == ['e', 'w', 'i']
}

fn test_directive_forms() {
	assert parse_directive('warn')! == Directive{'', .warn}
	assert parse_directive('WARN')! == Directive{'', .warn}
	assert parse_directive(' volery.pkg.render = debug ')! == Directive{'volery.pkg.render', .debug}
	assert parse_directive('volery.pkg.render')! == Directive{'volery.pkg.render', .trace}
	assert parse_directive('volery.pkg.render=off')! == Directive{'volery.pkg.render', .off}
	assert parse_directive('a=0')! == Directive{'a', .off}
	assert parse_directive('a=5')! == Directive{'a', .trace}
	for bad in ['', 'a=loud', '=info', 'a[span]=info', 'a{f}=info'] {
		parse_directive(bad) or {
			assert err is FilterError
			continue
		}
		assert false, 'expected `${bad}` to be rejected'
	}
}

fn test_most_specific_target_wins() {
	f := parse_filter('warn,volery=info,volery.pkg.render=trace,volery.pkg.render.mesh=error')!
	assert f.level_for('other') == .warn
	assert f.level_for('volery.pkg.ecs') == .info
	assert f.level_for('volery.pkg.render') == .trace
	assert f.level_for('volery.pkg.render.graph') == .trace
	assert f.level_for('volery.pkg.render.mesh') == .error
	assert f.enabled('volery.pkg.render', .trace)
	assert !f.enabled('volery.pkg.render.mesh', .warn)
	assert f.max_level() == .trace
}

fn test_later_directive_replaces_same_target() {
	f := parse_filter('info,a=warn,a=trace,debug')!
	assert f.default_level == .debug
	assert f.directives == [Directive{'a', .trace}]
}

fn test_level_then_filter_then_env_wins_per_target() {
	// Bevy: "{level},{filter}" first, then RUST_LOG's directives appended,
	// so the environment overrides per target. Volery appends VOLERY_LOG
	// after RUST_LOG, so it wins over both.
	r := build_filter(.info, 'volery.pkg.render=warn,volery.pkg.ecs=error', 'volery.pkg.render=debug,trace',
		'volery.pkg.render=error')
	assert r.warnings.len == 0
	assert r.filter.default_level == .trace
	assert r.filter.level_for('volery.pkg.render') == .error
	assert r.filter.level_for('volery.pkg.ecs') == .error
}

fn test_bad_env_value_is_reported_and_ignored() {
	// Bevy: an env value with any malformed directive falls back to the
	// configured filter, after printing the error on stderr.
	r := build_filter(.info, 'a=warn', 'a=trace,b=loud', '')
	assert r.filter.level_for('a') == .warn
	assert r.filter.level_for('b') == .info
	assert r.warnings.len == 1
	assert r.warnings[0].contains('RUST_LOG')
	assert r.warnings[0].contains('b=loud')
	// VOLERY_LOG is judged on its own: a bad RUST_LOG does not drop it.
	r2 := build_filter(.info, '', 'x=nope', 'a=debug')
	assert r2.filter.level_for('a') == .debug
	assert r2.warnings.len == 1
}

fn test_bad_configured_directive_is_skipped() {
	// The configured "{level},{filter}" is parsed leniently (EnvFilter's
	// parse_lossy): each bad directive is reported, the rest apply.
	r := build_filter(.warn, 'a=debug,b=loud,c', '', '')
	assert r.filter.default_level == .warn
	assert r.filter.level_for('a') == .debug
	assert r.filter.level_for('c') == .trace
	assert r.filter.level_for('b') == .warn
	assert r.warnings.len == 1 && r.warnings[0].contains('b=loud')
}

fn test_install_reads_rust_log_then_volery_log() {
	os.setenv('RUST_LOG', 'volery.test=trace,other=error', true)
	os.setenv('VOLERY_LOG', 'volery.test=warn', true)
	defer {
		os.unsetenv('RUST_LOG')
		os.unsetenv('VOLERY_LOG')
	}
	reset()
	mut sink := &CaptureSink{}
	install(sinks: [sink])!
	f := current_filter()
	assert f.level_for('volery.test') == .warn
	assert f.level_for('other') == .error
	t.info('dropped')
	t.warn('kept')
	assert sink.messages() == ['kept']
}

fn test_filter_str_round_trips() {
	f := parse_filter('debug,a=warn,bb=off')!
	assert parse_filter(f.str())! == f
}

// --- install, reset ---------------------------------------------------------

fn test_nothing_is_logged_without_a_logger() {
	reset()
	assert !is_installed()
	assert !t.enabled(.error)
	t.error('nowhere') // must not crash
}

fn test_installing_twice_is_an_error_not_a_panic() {
	mut first := capture('')
	mut second := &CaptureSink{}
	install(sinks: [second], read_env: false) or {
		assert err is LogError
		assert err.msg().contains('already installed')
		t.info('still first')
		assert first.messages() == ['still first']
		assert second.records.len == 0
		return
	}
	assert false, 'second install must fail'
}

fn test_reset_allows_a_new_logger() {
	mut a := capture('')
	t.info('to a')
	mut b := capture('')
	t.info('to b')
	assert a.messages() == ['to a']
	assert b.messages() == ['to b']
}

fn test_records_carry_level_target_and_time() {
	mut sink := capture('')
	before := time.utc()
	target('volery.other').warn('x')
	r := sink.records[0]
	assert r.level == .warn
	assert r.target == 'volery.other'
	assert r.spans.len == 0
	assert r.time.unix_micro() >= before.unix_micro()
}

fn test_every_sink_receives_each_record() {
	reset()
	mut a := &CaptureSink{}
	mut b := &CaptureSink{}
	install(sinks: [a, b], read_env: false)!
	t.info('both')
	assert a.messages() == ['both']
	assert b.messages() == ['both']
}

// --- spans -------------------------------------------------------------------

fn test_spans_nest_and_records_carry_the_path() {
	mut sink := capture('')
	t.info('outside')
	outer := t.span('extract')
	t.info('one')
	inner := t.span('meshes')
	t.info('two')
	assert span_path() == ['extract', 'meshes']
	inner.exit()
	t.info('three')
	outer.exit()
	t.info('after')
	assert sink.records.map(it.spans) == [[]string{}, ['extract'], ['extract', 'meshes'], ['extract'],
		[]string{}]
	assert span_path().len == 0
}

fn test_span_with_defer() {
	mut sink := capture('')
	work := fn () {
		s := t.span('work')
		defer {
			s.exit()
		}
		t.info('inside')
	}
	work()
	t.info('outside')
	assert sink.records[0].spans == ['work']
	assert sink.records[1].spans.len == 0
}

fn test_filtered_span_is_not_entered() {
	mut sink := capture('info')
	s := t.span_at(.debug, 'hidden')
	t.info('x')
	s.exit()
	assert sink.records[0].spans.len == 0
}

fn test_out_of_order_exit_removes_that_span() {
	_ := capture('')
	a := t.span('a')
	b := t.span('b')
	a.exit()
	assert span_path() == ['b']
	b.exit()
	assert span_path().len == 0
}

fn test_spans_are_per_thread() {
	mut sink := capture('')
	s := t.span('main-thread')
	h := spawn fn () {
		t.info('from worker')
	}()
	h.wait()
	t.info('from main')
	s.exit()
	by_msg := sink.records.map('${it.message}:${it.spans}')
	assert '${by_msg}'.contains('from worker:[]')
	assert '${by_msg}'.contains("from main:['main-thread']")
}

fn test_stderr_layout_prints_the_span_path() {
	rec := LogRecord{
		level:   .info
		target:  'volery.pkg.render'
		message: 'hello'
		spans:   ['extract', 'meshes']
		time:    time.new(
			year:       2026
			month:      11
			day:        11
			hour:       9
			minute:     30
			second:     0
			nanosecond: 123456000
		)
	}
	assert format_record(&rec, false) == '2026-11-11T09:30:00.123456Z  INFO extract:meshes: volery.pkg.render: hello'
	plain := LogRecord{
		...rec
		level: .error
		spans: []
	}
	assert format_record(&plain, false) == '2026-11-11T09:30:00.123456Z ERROR volery.pkg.render: hello'
	colored := format_record(&rec, true)
	assert colored.contains('\e[32m INFO\e[0m')
	assert colored.contains('\e[1mextract\e[0m:\e[1mmeshes\e[0m:')
}

fn test_no_color_disables_colour() {
	os.setenv('NO_COLOR', '1', true)
	defer {
		os.unsetenv('NO_COLOR')
	}
	assert !stderr_sink().color
}

// --- *_once (bevy_log/src/once.rs) -----------------------------------------------

fn test_warn_once_fires_once() {
	mut sink := capture('')
	for _ in 0 .. 3 {
		t.warn_once('fallback font in use')
	}
	t.warn_once('another message')
	t.info_once('fallback font in use') // other level: its own flag
	assert sink.messages() == ['fallback font in use', 'another message', 'fallback font in use']
}

fn test_once_at_is_keyed_by_call_site() {
	mut sink := capture('')
	for i in 0 .. 3 {
		t.log_once_at(@FILE_LINE, .warn, 'frame ${i}')
	}
	for i in 0 .. 3 {
		t.log_once_at(@FILE_LINE, .warn, 'other site ${i}')
	}
	assert sink.messages() == ['frame 0', 'other site 0']
}

fn test_once_flag_is_spent_even_when_filtered() {
	// Bevy's once! sets its flag before the inner macro checks the filter.
	mut sink := capture('warn')
	t.info_once('quiet')
	reset_keep_once_for_test()
	sink = &CaptureSink{}
	install(filter: 'info', sinks: [sink], read_env: false)!
	t.info_once('quiet')
	assert sink.records.len == 0
}

// reset_keep_once_for_test uninstalls the logger but keeps the once flags.
fn reset_keep_once_for_test() {
	log_mu.lock()
	once := log_state.once.clone()
	log_state = LoggerState{
		once: once
	}
	log_mu.unlock()
}

fn test_once_is_thread_safe() {
	mut sink := capture('')
	mut hs := []thread{}
	for _ in 0 .. 8 {
		hs << spawn fn () {
			for _ in 0 .. 100 {
				t.warn_once('raced')
			}
		}()
	}
	hs.wait()
	assert sink.messages() == ['raced']
}

fn test_concurrent_logging_loses_nothing() {
	mut sink := capture('')
	mut hs := []thread{}
	for k in 0 .. 8 {
		hs << spawn fn (k int) {
			for i in 0 .. 250 {
				t.info('${k}-${i}')
			}
		}(k)
	}
	hs.wait()
	assert sink.records.len == 2000
}

// --- -d volery_log_max_info (fixture) --------------------------------------------

fn run_fixture(flags []string, env string) os.Result {
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	exe := os.join_path(os.vtmp_dir(), 'volery_log_fixture_${flags.len}')
	src := os.join_path(os.dir(@FILE), 'testdata', 'logprog.v')
	mut args := [@VEXE]
	args << flags
	args << ['-o', exe, src]
	b := os.exec(args)
	assert b.exit_code == 0, b.output
	mut run := ['env', 'NO_COLOR=1']
	if env != '' {
		run << env
	}
	run << exe
	return os.exec(run)
}

fn test_max_info_flag_removes_debug_and_trace() {
	full := run_fixture([], '')
	assert full.exit_code == 0
	for m in ['m-error', 'm-warn', 'm-info', 'm-debug', 'm-trace', 'debug-guard-ran'] {
		assert full.output.contains(m), full.output
	}
	assert full.output.contains('max_info=false')
	capped := run_fixture(['-d', 'volery_log_max_info'], '')
	assert capped.exit_code == 0
	for m in ['m-error', 'm-warn', 'm-info'] {
		assert capped.output.contains(m), capped.output
	}
	for m in ['m-debug', 'm-trace', 'debug-guard-ran'] {
		assert !capped.output.contains(m), capped.output
	}
	assert capped.output.contains('max_info=true')
}

fn test_bad_env_filter_is_printed_on_stderr() {
	r := run_fixture([], 'VOLERY_LOG=fixture=loud')
	assert r.exit_code == 0
	assert r.output.contains('volery.pkg.log: failed to parse filter from VOLERY_LOG'), r.output
	// The configured filter still applies.
	assert r.output.contains('m-trace'), r.output
}
