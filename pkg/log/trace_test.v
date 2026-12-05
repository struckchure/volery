module log

import os
import x.json2

// Run without a tracing flag and with `-d volery_trace_chrome` (or
// `-d volery_trace`; `-d volery_trace_tracy` needs `-cc cc`):
//
//	v -d volery_trace_chrome test pkg/log/trace_test.v
//	v test pkg/log/trace_test.v

fn trace_file(name string) string {
	return os.join_path(os.temp_dir(), 'volery_trace_test_${os.getpid()}_${name}.json')
}

fn read_events(path string) ![]map[string]json2.Any {
	text := os.read_file(path)!
	doc := json2.decode[json2.Any](text)!
	mut out := []map[string]json2.Any{}
	for e in doc.as_array() {
		out << e.as_map()
	}
	return out
}

fn test_disabled_build_records_nothing() {
	$if !volery_trace ?&& !volery_trace_chrome ?&& !volery_trace_tracy ? {
		assert !tracing()
		start_chrome_trace(trace_file('off')) or {
			assert err.msg().contains('-d volery_trace_chrome')
			s := trace_span('schedule', 'volery.ecs', 'Update')
			assert !s.open
			s.end()
			return
		}
		assert false, 'a trace started without -d volery_trace'
	}
}

fn test_spans_nest_and_close() {
	$if volery_trace ?|| volery_trace_chrome ? {
		reset()
		install(level: .info, read_env: false, sinks: [LogSink(&CaptureSink{})])!
		path := trace_file('nest')
		defer {
			os.rm(path) or {}
			reset()
		}
		assert start_chrome_trace(path)! == path
		assert tracing()
		frame := trace_span('frame', 'volery.app', '')
		sched := trace_span('schedule', 'volery.ecs', 'Update')
		sys := trace_span('my_system', 'system', '')
		sys.end()
		// A log span is recorded too, under its target.
		ls := target('volery.test').span('load')
		ls.exit()
		sched.end()
		// `frame` is left open: finish_trace closes it.
		_ = frame
		finish_trace()
		assert !tracing()
		events := read_events(path)!
		names := events.map('${it['ph']!.str()}:${it['name']!.str()}')
		assert names == ['B:frame', 'B:schedule', 'B:my_system', 'E:my_system', 'B:load', 'E:load',
			'E:schedule', 'E:frame']
		assert events[1]['args']!.as_map()['name']!.str() == 'Update'
		assert events[1]['cat']!.str() == 'volery.ecs'
		assert events[4]['cat']!.str() == 'volery.test'
		mut last := -1.0
		for e in events {
			assert e['pid']!.int() == 1
			assert e['tid']!.int() == 1
			ts := e['ts']!.f64()
			assert ts >= last
			last = ts
		}
	}
}

fn test_threads_get_their_own_ids() {
	$if volery_trace ?|| volery_trace_chrome ? {
		reset()
		install(level: .info, read_env: false, sinks: [LogSink(&CaptureSink{})])!
		path := trace_file('threads')
		defer {
			os.rm(path) or {}
			reset()
		}
		start_chrome_trace(path)!
		main_span := trace_span('main', 'test', '')
		t := spawn fn () {
			s := trace_span('worker "quoted"', 'test', 'a\\b')
			s.end()
		}()
		t.wait()
		main_span.end()
		finish_trace()
		events := read_events(path)!
		assert events.len == 4
		worker := events.filter(it['name']!.str() == 'worker "quoted"')
		assert worker.len == 2
		assert worker[0]['tid']!.int() != events[0]['tid']!.int()
		assert worker[0]['args']!.as_map()['name']!.str() == 'a\\b'
	}
}

fn test_second_trace_is_refused() {
	$if volery_trace ?|| volery_trace_chrome ? {
		reset()
		path := trace_file('twice')
		defer {
			finish_trace()
			os.rm(path) or {}
		}
		start_chrome_trace(path)!
		start_chrome_trace(path + '2') or {
			assert err.msg().contains('already')
			return
		}
		assert false
	}
}
