module render

import volery.internal.sokol_gfx as sg

// GPU timestamps for render diagnostics (Phase 14 T14b; Bevy's
// `DiagnosticsRecorder` timestamp queries). Every backend with a timer
// records `render/frame/elapsed_gpu`: a mark before the frame's first pass
// and one after its commit. GL and D3D11 also time each `time_span`
// (`render/<span>/elapsed_gpu`); Metal cannot, since Apple GPUs sample only
// at encoder boundaries and sokol owns the pass descriptors (D14).
// Results arrive a few frames late, as in Bevy.

const gpu_timer_slots = 1024
const gpu_timer_frames = 16
const gpu_timer_max_pending = 8

struct GpuMark {
	name  string
	start int
	end   int
}

// GpuSpan is one finished mark pair in GPU clock nanoseconds (for Tracy).
pub struct GpuSpan {
pub:
	name     string
	start_ns u64
	end_ns   u64
}

struct GpuFrame {
	frame int
mut:
	marks []GpuMark
}

// GpuTimer pairs timestamp marks per frame and turns finished frames into
// GPU times.
pub struct GpuTimer {
mut:
	handle  voidptr
	spans   bool
	next    int
	frame   int
	open    bool
	current GpuFrame
	starts  map[string]int // open span marks by name
	pending []GpuFrame
	// spans_out holds every finished span when `keep_spans` is set (Tracy).
	keep_spans bool
	spans_out  []GpuSpan
}

// GpuTimer.new makes a timer on the current device, or none when the
// backend has no timestamp queries.
pub fn GpuTimer.new() ?&GpuTimer {
	h := sg.timer_create(gpu_timer_slots)
	if h == unsafe { nil } {
		return none
	}
	return &GpuTimer{
		handle: h
		spans:  sg.timer_spans()
	}
}

// destroy frees the timer's queries.
pub fn (mut t GpuTimer) destroy() {
	sg.timer_flush()
	if t.handle != unsafe { nil } {
		sg.timer_destroy(t.handle)
		t.handle = unsafe { nil }
	}
}

fn (mut t GpuTimer) mark(after voidptr, hold bool) int {
	slot := t.next
	t.next = (t.next + 1) % gpu_timer_slots
	if !sg.timer_mark(t.handle, slot, after, hold) {
		return -1
	}
	return slot
}

// begin_frame marks the frame's start; call it before the frame's first
// pass. `after` is what the previous frame wrote last (see `end_frame`).
// A frame begun but never ended (no window drew) is dropped.
pub fn (mut t GpuTimer) begin_frame(after voidptr) {
	if t.open {
		sg.timer_frame_end(t.handle, t.frame)
		t.starts.clear()
	}
	t.frame = (t.frame + 1) % gpu_timer_frames
	sg.timer_frame_begin(t.handle, t.frame)
	t.current = GpuFrame{
		frame: t.frame
	}
	// Held: queued before the frame, submitted with it (`end_frame`), and
	// after the previous frame's last write, so neither the CPU encoding
	// this frame nor the previous frame's tail is counted.
	sg.timer_flush()
	t.starts['frame'] = t.mark(after, true)
	t.open = true
}

// begin_span marks the start of span `name` (GL and D3D11 only).
pub fn (mut t GpuTimer) begin_span(name string) {
	if t.open && t.spans {
		t.starts[name] = t.mark(unsafe { nil }, false)
	}
}

// end_span marks the end of span `name`.
pub fn (mut t GpuTimer) end_span(name string) {
	if !t.open || !t.spans {
		return
	}
	start := t.starts[name] or { return }
	t.starts.delete(name)
	end := t.mark(unsafe { nil }, false)
	if start >= 0 && end >= 0 {
		t.current.marks << GpuMark{name, start, end}
	}
}

// end_frame marks the frame's end (after its commit) and queues the frame
// for `collect`. `after` is a native texture or buffer the frame's last
// pass wrote (the window's depth texture): Metal orders the mark after it.
pub fn (mut t GpuTimer) end_frame(after voidptr) {
	if !t.open {
		return
	}
	start := t.starts['frame'] or { -1 }
	t.starts.clear()
	sg.timer_flush()
	end := t.mark(after, false)
	sg.timer_frame_end(t.handle, t.frame)
	t.open = false
	if start >= 0 && end >= 0 {
		t.current.marks << GpuMark{'frame', start, end}
	}
	t.pending << t.current
	if t.pending.len > gpu_timer_max_pending {
		t.pending.delete(0)
	}
}

// collect returns the GPU times (milliseconds) of the finished frames,
// oldest first: one entry per name and frame, spans of the same name in a
// frame summed. Frames whose marks failed are dropped.
pub fn (mut t GpuTimer) collect() []RenderStageTime {
	mut out := []RenderStageTime{}
	for t.pending.len > 0 {
		f := t.pending[0]
		mut times := []RenderStageTime{}
		mut state := sg.TimerRead.ready
		for m in f.marks {
			r0, a := sg.timer_read(t.handle, m.start, f.frame)
			r1, b := sg.timer_read(t.handle, m.end, f.frame)
			if r0 == .failed || r1 == .failed || (r0 == .ready && r1 == .ready && b < a) {
				state = .failed
				break
			}
			if r0 == .pending || r1 == .pending {
				state = .pending
				break
			}
			times = add_stage_time(times, RenderStageTime{m.name, f64(b - a) / 1_000_000.0})
			if t.keep_spans {
				t.spans_out << GpuSpan{m.name, a, b}
			}
		}
		if state == .pending {
			break
		}
		t.pending.delete(0)
		if state == .ready {
			out << times
		}
	}
	return out
}

fn add_stage_time(times []RenderStageTime, t RenderStageTime) []RenderStageTime {
	mut out := times.clone()
	for i, x in out {
		if x.stage == t.stage {
			out[i] = RenderStageTime{x.stage, x.ms + t.ms}
			return out
		}
	}
	out << t
	return out
}

// now_ns is the GPU clock now (0 when the backend cannot read it).
pub fn (t &GpuTimer) now_ns() u64 {
	return sg.timer_now(t.handle)
}

// take_spans returns the spans `collect` kept and clears them.
pub fn (mut t GpuTimer) take_spans() []GpuSpan {
	out := t.spans_out.clone()
	t.spans_out.clear()
	return out
}
