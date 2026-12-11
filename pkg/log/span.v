module log

import sync
import volery.internal.tracy

// Span is an entered span (tracing's `info_span!(...).entered()`). While it
// is open, records logged on the same thread carry its name, and the stderr
// sink prints the span path before the target. Close it with `exit()`,
// usually through `defer`:
//
//	s := log.span('extract')
//	defer { s.exit() }
pub struct Span {
pub:
	target string
	name   string
	thread u64
	// entered is false when the filter dropped the span; exit() then does
	// nothing.
	entered bool
	// traced is true when the span was recorded in a trace (`-d
	// volery_trace` with a trace running).
	traced bool
	// zone is the span's Tracy zone (`-d volery_trace_tracy`).
	zone tracy.Zone
}

// span enters a span named `name` at the info level (Bevy's `info_span!`).
pub fn (t Target) span(name string) Span {
	return t.span_at(.info, name)
}

// span_at enters a span named `name` at `level`. A span the filter drops is
// not entered and does not appear in the path, as in tracing.
pub fn (t Target) span_at(level Level, name string) Span {
	tid := sync.thread_id()
	if !t.enabled(level) {
		return Span{t.name, name, tid, false, false, tracy.Zone{}}
	}
	log_mu.lock()
	mut stack := log_state.spans[tid] or { []string{} }
	stack << name
	log_state.spans[tid] = stack
	log_mu.unlock()
	traced := trace_recording()
	mut zone := tracy.Zone{}
	if traced {
		$if volery_trace_tracy ? {
			zone = tracy.zone_begin(name, t.name, '')
		}
		record(true, tid, name, t.name, '')
	}
	return Span{t.name, name, tid, true, traced, zone}
}

// exit leaves the span. Spans normally close innermost first; one closed out
// of order is removed from wherever it is in the thread's path.
pub fn (s Span) exit() {
	if !s.entered {
		return
	}
	if s.traced {
		$if volery_trace_tracy ? {
			tracy.zone_end(s.zone)
		}
		record(false, s.thread, s.name, s.target, '')
	}
	log_mu.lock()
	defer {
		log_mu.unlock()
	}
	mut stack := log_state.spans[s.thread] or { return }
	for i := stack.len - 1; i >= 0; i-- {
		if stack[i] == s.name {
			stack.delete(i)
			break
		}
	}
	if stack.len == 0 {
		log_state.spans.delete(s.thread)
	} else {
		log_state.spans[s.thread] = stack
	}
}

// span_path returns the names of the spans the calling thread is in,
// outermost first.
pub fn span_path() []string {
	log_mu.lock()
	defer {
		log_mu.unlock()
	}
	return log_state.spans[sync.thread_id()] or { []string{} }.clone()
}
