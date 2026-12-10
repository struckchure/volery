// volery.internal.tracy: the Tracy profiler's client (vendor/tracy,
// wolfpld/tracy v0.15.0, BSD-3, see its LICENSE) through its C API
// (`public/tracy/TracyC.h`), for `volery.pkg.log`'s Tracy output (Bevy's
// `trace_tracy` feature). Only `log` may import this module
// (docs/modules.md allowlist).
//
// Everything is behind `-d volery_trace_tracy`: other builds neither include
// the header nor link the client, and every function here does nothing.
// The client is C++ and is built by `v run tools/deps.vsh --tracy` into
// vendor/bin/tracy/<first 8 of commit>/libtracy.a (keep the directory in
// step with `tracy_lib` in tools/deps.vsh); programs built with the flag
// link the C++ runtime.
//
// Without a profiler attached the client keeps its events in memory until
// one connects, as Bevy's default `tracy-client` features do.
module tracy

$if volery_trace_tracy ? {
	#flag -I @DIR/../../vendor/tracy/public
	#flag -DTRACY_ENABLE
	#flag @DIR/../../vendor/bin/tracy/f2a4f252/libtracy.a
	#flag darwin -lc++
	#flag linux -lstdc++ -lpthread -ldl
	#flag windows -lstdc++ -lws2_32 -ldbghelp -ladvapi32 -luser32
	#include <tracy/TracyC.h>
}

struct C.___tracy_c_zone_context {
	id     u32
	active int
}

fn C.___tracy_alloc_srcloc_name(line u32, source &char, source_sz uint, function &char, function_sz uint, name &char, name_sz uint, color u32) u64
fn C.___tracy_emit_zone_begin_alloc(srcloc u64, active int) C.___tracy_c_zone_context
fn C.___tracy_emit_zone_end(ctx C.___tracy_c_zone_context)
fn C.___tracy_emit_zone_text(ctx C.___tracy_c_zone_context, txt &char, size uint)
fn C.___tracy_emit_frame_mark(name &char)
fn C.___tracy_set_thread_name(name &char)

struct C.___tracy_gpu_time_data {
	gpuTime i64
	queryId u16
	context u8
}

struct C.___tracy_gpu_zone_begin_data {
	srcloc  u64
	queryId u16
	context u8
}

struct C.___tracy_gpu_zone_end_data {
	queryId u16
	context u8
}

struct C.___tracy_gpu_new_context_data {
	gpuTime i64
	period  f32
	context u8
	flags   u8
	type    u8
}

fn C.___tracy_emit_gpu_new_context_serial(data C.___tracy_gpu_new_context_data)
fn C.___tracy_emit_gpu_zone_begin_alloc_serial(data C.___tracy_gpu_zone_begin_data)
fn C.___tracy_emit_gpu_zone_end_serial(data C.___tracy_gpu_zone_end_data)
fn C.___tracy_emit_gpu_time_serial(data C.___tracy_gpu_time_data)

// enabled reports whether this build sends zones to Tracy.
pub const enabled = $if volery_trace_tracy ? { true } $else { false }

// Zone is an open Tracy zone (TracyC's `TracyCZoneCtx`, kept as plain
// fields so builds without Tracy need no C type).
pub struct Zone {
pub:
	id     u32
	active int
}

// zone_begin opens a zone named `name` with source `file` (the span's
// target or category) on the calling thread; `text`, when not empty, is
// attached to it (the span's `name` argument). Zones must end on the
// thread that opened them, innermost first.
pub fn zone_begin(name string, file string, text string) Zone {
	$if volery_trace_tracy ? {
		srcloc := C.___tracy_alloc_srcloc_name(0, &char(file.str), uint(file.len), &char(name.str),
			uint(name.len), &char(name.str), uint(name.len), 0)
		ctx := C.___tracy_emit_zone_begin_alloc(srcloc, 1)
		if text != '' {
			C.___tracy_emit_zone_text(ctx, &char(text.str), uint(text.len))
		}
		return Zone{ctx.id, ctx.active}
	} $else {
		return Zone{}
	}
}

// zone_end closes a zone opened by `zone_begin`.
pub fn zone_end(z Zone) {
	$if volery_trace_tracy ? {
		C.___tracy_emit_zone_end(C.___tracy_c_zone_context{
			id:     z.id
			active: z.active
		})
	}
}

// frame_mark ends the main frame (TracyC's `TracyCFrameMark`).
pub fn frame_mark() {
	$if volery_trace_tracy ? {
		C.___tracy_emit_frame_mark(unsafe { nil })
	}
}

// set_thread_name names the calling thread in Tracy.
pub fn set_thread_name(name string) {
	$if volery_trace_tracy ? {
		C.___tracy_set_thread_name(&char(name.str))
	}
}

// GpuApi is the GPU context's API (Tracy's `GpuContextType`).
pub enum GpuApi as u8 {
	opengl     = 1
	direct3d11 = 5
	metal      = 6
}

struct GpuQueries {
mut:
	next u16
}

const gpu_queries = &GpuQueries{}

// gpu_context creates GPU context 0 (Bevy's `new_tracy_gpu_context`):
// `gpu_now_ns` is the GPU clock now, in the nanoseconds `gpu_zone` uses.
pub fn gpu_context(api GpuApi, gpu_now_ns i64) {
	$if volery_trace_tracy ? {
		C.___tracy_emit_gpu_new_context_serial(C.___tracy_gpu_new_context_data{
			gpuTime: gpu_now_ns
			period:  1.0
			context: 0
			flags:   0
			type:    u8(api)
		})
	}
}

// gpu_zone records a finished GPU zone on context 0, with times in the GPU
// clock's nanoseconds.
pub fn gpu_zone(name string, start_ns i64, end_ns i64) {
	$if volery_trace_tracy ? {
		file := 'gpu'
		srcloc := C.___tracy_alloc_srcloc_name(0, &char(file.str), uint(file.len), &char(name.str),
			uint(name.len), &char(name.str), uint(name.len), 0)
		mut queries := unsafe { gpu_queries }
		q := queries.next
		queries.next += 2
		C.___tracy_emit_gpu_zone_begin_alloc_serial(C.___tracy_gpu_zone_begin_data{
			srcloc:  srcloc
			queryId: q
			context: 0
		})
		C.___tracy_emit_gpu_zone_end_serial(C.___tracy_gpu_zone_end_data{
			queryId: q + 1
			context: 0
		})
		C.___tracy_emit_gpu_time_serial(C.___tracy_gpu_time_data{
			gpuTime: start_ns
			queryId: q
			context: 0
		})
		C.___tracy_emit_gpu_time_serial(C.___tracy_gpu_time_data{
			gpuTime: end_ns
			queryId: q + 1
			context: 0
		})
	}
}
