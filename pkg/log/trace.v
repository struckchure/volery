@[has_globals]
module log

import os
import strings
import sync
import sync.stdatomic
import time
import volery.internal.tracy

// Tracing (Bevy's `trace`, `trace_chrome` and `trace_tracy` features).
// Builds with `-d volery_trace`, `-d volery_trace_chrome` or
// `-d volery_trace_tracy` record every entered span; `start_chrome_trace`
// writes them as begin and end events to a Chrome trace file (Trace Event
// Format, readable by Perfetto and `chrome://tracing`), which `LogPlugin`
// starts in `-d volery_trace_chrome` builds. `-d volery_trace_tracy` also
// opens a Tracy zone per span and marks frames (`frame_mark`). Without these
// flags the functions here do nothing.

// TraceEvent is one begin or end event.
struct TraceEvent {
	begin bool
	tid   u64
	ts    i64 // nanoseconds since the trace started
	name  string
	cat   string
	arg   string // value of the `name` argument; empty for none
}

struct TraceState {
mut:
	path    string
	file    os.File
	open    bool
	written int // events written so far
	start   i64
	events  []TraceEvent
	tids    map[u64]int
}

__global trace_mu = sync.new_mutex()
__global trace_state = TraceState{}
__global trace_active = u64(0)

// trace_flush_at is the number of buffered events that triggers a write.
const trace_flush_at = 16384

// TraceSpan is an open trace span; close it with `end()`.
pub struct TraceSpan {
pub:
	name string
	cat  string
	arg  string
	tid  u64
	open bool
	zone tracy.Zone
	// bench_start is the span's start on the bench clock while span
	// totals are on (bench_spans.v), else 0.
	bench_start u64
}

// tracing reports whether spans are wanted: trace events are being
// recorded, or the bench mode is timing spans (bench_spans.v). Callers use
// it to skip building a span's arguments.
@[inline]
pub fn tracing() bool {
	$if volery_trace_tracy ? {
		return true
	} $else $if volery_trace ?|| volery_trace_chrome ? {
		return stdatomic.load_u64(&trace_active) != 0
	} $else {
		return bench_span_level != 0
	}
}

// trace_recording reports whether trace events are being recorded.
@[inline]
fn trace_recording() bool {
	$if volery_trace_tracy ? {
		return true
	} $else $if volery_trace ?|| volery_trace_chrome ? {
		return stdatomic.load_u64(&trace_active) != 0
	} $else {
		return false
	}
}

// trace_span opens a span named `name` in category `cat` (the span's
// target in tracing), with an optional `name` argument (Bevy's
// `info_span!("system", name = ...)`). It records nothing unless a trace is
// being written.
pub fn trace_span(name string, cat string, arg string) TraceSpan {
	$if volery_trace_tracy ? {
		zone := tracy.zone_begin(name, cat, arg)
		if stdatomic.load_u64(&trace_active) == 0 {
			return TraceSpan{
				zone: zone
			}
		}
		tid := sync.thread_id()
		record(true, tid, name, cat, arg)
		return TraceSpan{name, cat, arg, tid, true, zone, 0}
	} $else $if volery_trace ?|| volery_trace_chrome ? {
		if stdatomic.load_u64(&trace_active) == 0 {
			return TraceSpan{}
		}
		tid := sync.thread_id()
		record(true, tid, name, cat, arg)
		return TraceSpan{name, cat, arg, tid, true, tracy.Zone{}, 0}
	} $else {
		if bench_span_level != 0 {
			return bench_span_begin(name, cat, arg)
		}
		return TraceSpan{}
	}
}

// end closes the span.
pub fn (s TraceSpan) end() {
	$if volery_trace_tracy ? {
		tracy.zone_end(s.zone)
	}
	$if volery_trace ?|| volery_trace_chrome ?|| volery_trace_tracy ? {
		if s.open {
			record(false, s.tid, s.name, s.cat, s.arg)
		}
	}
	if s.bench_start != 0 {
		bench_span_end(s)
	}
}

// GpuApi names the GPU API of `gpu_context`.
pub enum GpuApi {
	opengl
	direct3d11
	metal
}

// gpu_context starts Tracy's GPU timeline (Bevy's `tracy_gpu.rs`);
// `gpu_now_ns` is the GPU clock now. Without Tracy it does nothing.
pub fn gpu_context(api GpuApi, gpu_now_ns i64) {
	$if volery_trace_tracy ? {
		tracy.gpu_context(match api {
			.opengl { tracy.GpuApi.opengl }
			.direct3d11 { tracy.GpuApi.direct3d11 }
			.metal { tracy.GpuApi.metal }
		}, gpu_now_ns)
	}
}

// gpu_zone records a finished GPU zone (GPU clock nanoseconds) on the
// timeline from `gpu_context`.
pub fn gpu_zone(name string, start_ns i64, end_ns i64) {
	$if volery_trace_tracy ? {
		tracy.gpu_zone(name, start_ns, end_ns)
	}
}

// frame_mark ends a frame for profilers that track frames (Tracy's
// `FrameMark`, which Bevy emits after each app update).
pub fn frame_mark() {
	$if volery_trace_tracy ? {
		tracy.frame_mark()
	}
}

fn record(begin bool, tid u64, name string, cat string, arg string) {
	now := time.sys_mono_now()
	trace_mu.lock()
	if !trace_state.open {
		trace_mu.unlock()
		return
	}
	trace_state.events << TraceEvent{begin, tid, i64(now) - trace_state.start, name, cat, arg}
	if trace_state.events.len >= trace_flush_at {
		flush_locked()
	}
	trace_mu.unlock()
}

// start_chrome_trace starts writing trace events to `path`. An empty path
// uses `TRACE_CHROME`, then `./trace-<unix microseconds>.json`, as Bevy's
// chrome layer does. It fails when a trace is already being written or the
// file cannot be created, and in builds without a tracing flag.
pub fn start_chrome_trace(path string) !string {
	$if volery_trace ?|| volery_trace_chrome ?|| volery_trace_tracy ? {
		mut p := path
		if p == '' {
			p = os.getenv('TRACE_CHROME')
		}
		if p == '' {
			p = 'trace-${time.now().unix_micro()}.json'
		}
		trace_mu.lock()
		defer {
			trace_mu.unlock()
		}
		if trace_state.open {
			return error('a chrome trace is already being written to `${trace_state.path}`')
		}
		f := os.create(p) or { return error('cannot create chrome trace `${p}`: ${err.msg()}') }
		trace_state = TraceState{
			path:  p
			file:  f
			open:  true
			start: i64(time.sys_mono_now())
		}
		trace_state.file.write_string('[\n') or {}
		stdatomic.store_u64(&trace_active, 1)
		return p
	} $else {
		return error('chrome traces need a build with `-d volery_trace_chrome` (or `-d volery_trace`)')
	}
}

// flush_trace writes the buffered events (Bevy's `FlushGuard`, flushed
// explicitly instead of on drop).
pub fn flush_trace() {
	trace_mu.lock()
	if trace_state.open {
		flush_locked()
	}
	trace_mu.unlock()
}

// finish_trace writes the remaining events, closes the JSON array and the
// file, and stops recording. Spans still open are closed in the file at
// the moment of the call, so viewers show them. Calling it with no trace
// running does nothing.
pub fn finish_trace() {
	stdatomic.store_u64(&trace_active, 0)
	trace_mu.lock()
	defer {
		trace_mu.unlock()
	}
	if !trace_state.open {
		return
	}
	close_open_spans_locked()
	flush_locked()
	trace_state.file.write_string('\n]\n') or {}
	trace_state.file.close()
	trace_state.open = false
	trace_state.events = []
}

// trace_path returns the file the current trace is written to, or '' when
// none is.
pub fn trace_path() string {
	trace_mu.lock()
	defer {
		trace_mu.unlock()
	}
	return if trace_state.open { trace_state.path } else { '' }
}

fn close_open_spans_locked() {
	now := i64(time.sys_mono_now()) - trace_state.start
	mut open := map[u64][]TraceEvent{}
	for e in trace_state.events {
		if e.begin {
			open[e.tid] << e
		} else if mut stack := open[e.tid] {
			if stack.len > 0 {
				stack.delete_last()
				open[e.tid] = stack
			}
		}
	}
	for tid, stack in open {
		for i := stack.len - 1; i >= 0; i-- {
			e := stack[i]
			trace_state.events << TraceEvent{false, tid, now, e.name, e.cat, e.arg}
		}
	}
}

fn flush_locked() {
	if trace_state.events.len == 0 {
		return
	}
	mut sb := strings.new_builder(trace_state.events.len * 96)
	for e in trace_state.events {
		if trace_state.written > 0 {
			sb.write_string(',\n')
		}
		tid := trace_state.tids[e.tid] or {
			n := trace_state.tids.len + 1
			trace_state.tids[e.tid] = n
			n
		}
		write_event(mut sb, e, tid)
		trace_state.written++
	}
	trace_state.file.write_string(sb.str()) or {}
	trace_state.file.flush()
	trace_state.events.clear()
}

// write_event writes one event as tracing-chrome does: `ph` B or E, pid 1,
// a small thread id, `ts` in microseconds.
fn write_event(mut sb strings.Builder, e TraceEvent, tid int) {
	sb.write_string('{"ph":"')
	sb.write_string(if e.begin { 'B' } else { 'E' })
	sb.write_string('","pid":1,"tid":')
	sb.write_string(tid.str())
	sb.write_string(',"ts":')
	us := e.ts / 1000
	frac := e.ts % 1000
	sb.write_string(us.str())
	sb.write_u8(`.`)
	sb.write_string('${frac:03}')
	sb.write_string(',"name":')
	write_json_string(mut sb, e.name)
	sb.write_string(',"cat":')
	write_json_string(mut sb, e.cat)
	if e.arg != '' {
		sb.write_string(',"args":{"name":')
		write_json_string(mut sb, e.arg)
		sb.write_u8(`}`)
	}
	sb.write_u8(`}`)
}

fn write_json_string(mut sb strings.Builder, s string) {
	sb.write_u8(`"`)
	for c in s {
		match c {
			`"` { sb.write_string('\\"') }
			`\\` { sb.write_string('\\\\') }
			`\n` { sb.write_string('\\n') }
			`\r` { sb.write_string('\\r') }
			`\t` { sb.write_string('\\t') }
			else {
				if c < 0x20 {
					sb.write_string('\\u00')
					sb.write_u8('0123456789abcdef'[c >> 4])
					sb.write_u8('0123456789abcdef'[c & 0xf])
				} else {
					sb.write_u8(c)
				}
			}
		}
	}
	sb.write_u8(`"`)
}
