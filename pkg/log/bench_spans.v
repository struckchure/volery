@[has_globals]
module log

import strings
import sync
import time

// Span totals for the bench mode (`VOLERY_BENCH_SECS`, see `volery.window`'s
// bench.v). In a build without the trace flags `trace_span` normally returns
// an empty span; while span totals are on it times the span instead and
// `end` adds the time to a total by span. The window runner turns this on
// for a bench run, resets the totals when the measurement starts and prints
// them as the `VOLERY_BENCH_STAGES` line. When off, `trace_span` pays one
// load of a global and `end` one compare.
//
// Times are inclusive: a schedule's total contains its systems', the
// frame's total contains everything inside `App.update`.

// BenchSpanLevel selects which spans are timed.
pub enum BenchSpanLevel {
	off
	// stages: the frame, schedules, extract, sub-apps and the render
	// stages; not the per-system spans.
	stages
	// systems: every span, one total per system as well.
	systems
}

struct BenchSpanTotal {
	key    string
	system bool
mut:
	ns    u64
	calls u64
}

struct BenchSpans {
mut:
	mu     &sync.Mutex = sync.new_mutex()
	index  map[u64]int
	totals []BenchSpanTotal
}

// bench_span_level is read on every `trace_span`; 0 is off.
__global bench_span_level = int(0)
__global bench_spans = BenchSpans{}

// set_bench_spans turns span totals on or off and clears them.
pub fn set_bench_spans(level BenchSpanLevel) {
	bench_span_level = int(level)
	reset_bench_spans()
}

// bench_spans_on reports whether span totals are being collected.
@[inline]
pub fn bench_spans_on() bool {
	return bench_span_level != 0
}

// reset_bench_spans zeroes the totals (the bench mode calls it when its
// warm-up ends).
pub fn reset_bench_spans() {
	bench_spans.mu.lock()
	for mut total in bench_spans.totals {
		total.ns = 0
		total.calls = 0
	}
	bench_spans.mu.unlock()
}

// bench_span opens a timed span called `name` outside the trace spans, for
// code that has no trace span of its own (a blocking call, one render
// pass). It is empty when span totals are off.
@[inline]
pub fn bench_span(name string) TraceSpan {
	if bench_span_level == 0 {
		return TraceSpan{}
	}
	return TraceSpan{
		name:        name
		bench_start: time.sys_mono_now()
	}
}

// bench_span_begin is `trace_span` while span totals are on.
fn bench_span_begin(name string, cat string, arg string) TraceSpan {
	if bench_span_level < int(BenchSpanLevel.systems) && bench_span_is_system(name, cat) {
		return TraceSpan{}
	}
	return TraceSpan{
		name:        name
		cat:         cat
		arg:         arg
		bench_start: time.sys_mono_now()
	}
}

// bench_span_is_system reports whether a span belongs to one system: its
// run (`cat` is `system`) or its deferred commands.
fn bench_span_is_system(name string, cat string) bool {
	return (cat.len == 6 && cat == 'system') || (name.len == 15 && name == 'system_commands')
}

// bench_span_key is the name a span's total is printed under: the system's
// name for a system, `<name>.<arg>` for spans with an argument (a
// schedule's label, a sub-app's name), else the span's name. Spaces become
// underscores so the line splits on spaces.
fn bench_span_key(name string, cat string, arg string) string {
	key := if cat == 'system' {
		name
	} else if name == 'system_commands' {
		'commands.${arg}'
	} else if arg != '' {
		'${name}.${arg}'
	} else {
		name
	}
	return key.replace(' ', '_')
}

// bench_span_end adds a finished span to its total.
//
// bench_span_record does the adding. Totals are found by
// the addresses of the span's strings (literals, labels and system names
// all outlive the run), so the hot path builds no string; two totals with
// the same key are merged when read.
fn bench_span_end(s TraceSpan) {
	bench_span_record(s, time.sys_mono_now() - s.bench_start)
}

fn bench_span_record(s TraceSpan, ns u64) {
	id := u64(s.name.str) * 31 + u64(s.arg.str)
	bench_spans.mu.lock()
	mut i := bench_spans.index[id] or { -1 }
	if i < 0 {
		i = bench_spans.totals.len
		bench_spans.totals << BenchSpanTotal{
			key:    bench_span_key(s.name, s.cat, s.arg)
			system: bench_span_is_system(s.name, s.cat)
		}
		bench_spans.index[id] = i
	}
	bench_spans.totals[i].ns += ns
	bench_spans.totals[i].calls++
	bench_spans.mu.unlock()
}

// bench_add adds `ns` to the total called `name`, for a time measured
// elsewhere (the GPU's time for a frame). `name` must be a literal or
// another string that outlives the run. Nothing happens when span totals
// are off.
pub fn bench_add(name string, ns u64) {
	if bench_span_level == 0 {
		return
	}
	bench_span_record(TraceSpan{
		name: name
	}, ns)
}

// BenchSpanTime is one span's total since the last reset.
pub struct BenchSpanTime {
pub:
	key string
	// system is true for a system's run or its deferred commands.
	system bool
	ns     u64
	calls  u64
}

// bench_span_times returns the totals in first-seen order, same keys
// merged, spans that never ran since the reset left out.
pub fn bench_span_times() []BenchSpanTime {
	bench_spans.mu.lock()
	defer {
		bench_spans.mu.unlock()
	}
	mut out := []BenchSpanTime{}
	mut at := map[string]int{}
	for span in bench_spans.totals {
		if span.calls == 0 {
			continue
		}
		if i := at[span.key] {
			out[i] = BenchSpanTime{
				...out[i]
				ns:    out[i].ns + span.ns
				calls: out[i].calls + span.calls
			}
			continue
		}
		at[span.key] = out.len
		out << BenchSpanTime{span.key, span.system, span.ns, span.calls}
	}
	return out
}

// bench_stages_line is the `VOLERY_BENCH_STAGES` line: every non-system
// span's mean time per frame in milliseconds, as `key=value` fields in
// first-seen order after `frames=<n>`.
pub fn bench_stages_line(times []BenchSpanTime, frames u64) string {
	mut sb := strings.new_builder(256)
	sb.write_string('VOLERY_BENCH_STAGES frames=${frames}')
	for span in times {
		if !span.system {
			sb.write_string(' ${span.key}=${bench_span_ms(span.ns, frames):.3f}')
		}
	}
	return sb.str()
}

// bench_systems_line is the `VOLERY_BENCH_SYSTEMS` line: the `top` systems
// by total time, largest first, in milliseconds per frame.
pub fn bench_systems_line(times []BenchSpanTime, frames u64, top int) string {
	mut systems := times.filter(it.system)
	systems.sort(a.ns > b.ns)
	mut sb := strings.new_builder(256)
	sb.write_string('VOLERY_BENCH_SYSTEMS frames=${frames} systems=${systems.len}')
	for i, span in systems {
		if i >= top {
			break
		}
		sb.write_string(' ${span.key}=${bench_span_ms(span.ns, frames):.3f}')
	}
	return sb.str()
}

fn bench_span_ms(ns u64, frames u64) f64 {
	return if frames > 0 { f64(ns) / 1e6 / f64(frames) } else { 0.0 }
}
