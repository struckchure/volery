module render

import sync
import time
import volery.pkg.app
import volery.pkg.diagnostic
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.internal.sokol_gfx as sg

// Render diagnostics (Bevy's `bevy_render::diagnostic`): CPU time per render
// stage and render asset counts, measured in the render world and moved into
// the main world's `DiagnosticsStore`.
//
// GPU times (`render/<stage>/elapsed_gpu`) come from `GpuTimer` (Phase 14
// T14b): the whole frame on every backend with timestamp queries, each
// stage too on GL and D3D11 (not Metal; see gpu_timer.v). Render hooks are anonymous functions, so the stages
// (`prepare_view`, `main_pass` and each post-processing stage) stand in for
// Bevy's named passes, summed over the frame's views. Bevy's mesh and
// material slab allocator diagnostics have no counterpart (no slab
// allocators).

// RenderDiagnosticsRecorder collects the render world's timings until the
// main world takes them (Bevy's `DiagnosticsRecorder` and
// `RenderDiagnosticsMutex`).
pub struct RenderDiagnosticsRecorder {
mut:
	mu      &sync.Mutex = sync.new_mutex()
	elapsed map[string]f64 // milliseconds by stage
	order   []string
	gpu     &GpuTimer = unsafe { nil } // set on the first frame with a device
	gpu_off bool // the backend has no timer
	gpu_out []RenderStageTime
}

// begin_gpu_frame creates the timer on first use and marks the frame's
// start. Called before the frame's first pass.
fn (mut r RenderDiagnosticsRecorder) begin_gpu_frame(after voidptr) {
	r.mu.lock()
	defer {
		r.mu.unlock()
	}
	if r.gpu == unsafe { nil } {
		if r.gpu_off {
			return
		}
		r.gpu = GpuTimer.new() or {
			r.gpu_off = true
			return
		}
		$if volery_trace_tracy ? {
			// Tracy's GPU timeline (Bevy's `tracy_gpu.rs`, which skips Metal
			// over a wgpu freeze our timer does not have).
			now := r.gpu.now_ns()
			if now != 0 {
				r.gpu.keep_spans = true
				vlog.gpu_context(match sg.query_backend() {
					.metal_macos, .metal_ios, .metal_simulator { vlog.GpuApi.metal }
					.d3d11 { vlog.GpuApi.direct3d11 }
					else { vlog.GpuApi.opengl }
				}, i64(now))
			}
		}
	}
	r.gpu.begin_frame(after)
}

// end_gpu_frame marks the frame's end (after its commit) and keeps the
// GPU times of finished frames for the main world.
fn (mut r RenderDiagnosticsRecorder) end_gpu_frame(after voidptr) {
	r.mu.lock()
	defer {
		r.mu.unlock()
	}
	if r.gpu == unsafe { nil } {
		return
	}
	r.gpu.end_frame(after)
	r.gpu_out << r.gpu.collect()
	for sp in r.gpu.take_spans() {
		vlog.gpu_zone(sp.name, i64(sp.start_ns), i64(sp.end_ns))
	}
}

// take_gpu returns the GPU times collected since the last call, one entry
// per stage and frame.
pub fn (mut r RenderDiagnosticsRecorder) take_gpu() []RenderStageTime {
	r.mu.lock()
	defer {
		r.mu.unlock()
	}
	out := r.gpu_out.clone()
	r.gpu_out.clear()
	return out
}

fn (mut r RenderDiagnosticsRecorder) destroy_gpu() {
	r.mu.lock()
	defer {
		r.mu.unlock()
	}
	if r.gpu != unsafe { nil } {
		r.gpu.destroy()
		r.gpu = unsafe { nil }
	}
}

// RenderTimeSpan is an open CPU time span; close it with `end`.
pub struct RenderTimeSpan {
	recorder &RenderDiagnosticsRecorder = unsafe { nil }
	name     string
	start    u64
}

// time_span opens a CPU time span named `name` (Bevy's
// `RecordDiagnostics::time_span`); it records nothing without
// `RenderDiagnosticsPlugin`.
pub fn (ctx &RenderContext) time_span(name string) RenderTimeSpan {
	if ctx.diagnostics == unsafe { nil } {
		return RenderTimeSpan{}
	}
	mut r := unsafe { ctx.diagnostics }
	if r.gpu != unsafe { nil } {
		r.mu.lock()
		r.gpu.begin_span(name)
		r.mu.unlock()
	}
	return RenderTimeSpan{ctx.diagnostics, name, time.sys_mono_now()}
}

// end closes the span, adding its time to the stage's total this frame.
pub fn (s RenderTimeSpan) end() {
	if s.recorder == unsafe { nil } {
		return
	}
	ms := f64(time.sys_mono_now() - s.start) / f64(time.millisecond)
	mut r := unsafe { s.recorder }
	r.mu.lock()
	if s.name !in r.elapsed {
		r.order << s.name
		r.elapsed[s.name] = 0
	}
	r.elapsed[s.name] += ms
	if r.gpu != unsafe { nil } {
		r.gpu.end_span(s.name)
	}
	r.mu.unlock()
}

// take returns the recorded totals in first-seen order and clears them.
pub fn (mut r RenderDiagnosticsRecorder) take() []RenderStageTime {
	r.mu.lock()
	defer {
		r.mu.unlock()
	}
	mut out := []RenderStageTime{cap: r.order.len}
	for n in r.order {
		out << RenderStageTime{n, r.elapsed[n]}
	}
	r.elapsed.clear()
	r.order.clear()
	return out
}

// RenderStageTime is one stage's CPU time in a frame.
pub struct RenderStageTime {
pub:
	stage string
	ms    f64
}

// render_diagnostic_path returns `render/<stage>/elapsed_cpu` (Bevy's path
// layout).
pub fn render_diagnostic_path(stage string) diagnostic.DiagnosticPath {
	return diagnostic.DiagnosticPath.from_components(['render', stage, 'elapsed_cpu'])
}

// render_gpu_diagnostic_path returns `render/<stage>/elapsed_gpu`;
// `render/frame/elapsed_gpu` is the whole frame.
pub fn render_gpu_diagnostic_path(stage string) diagnostic.DiagnosticPath {
	return diagnostic.DiagnosticPath.from_components(['render', stage, 'elapsed_gpu'])
}

// RenderDiagnosticsMutex gives the main world the render world's recorder.
pub struct RenderDiagnosticsMutex {
pub:
	recorder &RenderDiagnosticsRecorder = unsafe { nil }
}

// RenderDiagnosticsPlugin records CPU time per render stage and GPU times
// where the backend has timestamp queries (Bevy's `RenderDiagnosticsPlugin`).
// Add it after `RenderPlugin`.
pub struct RenderDiagnosticsPlugin {}

// build shares a recorder between the render context and the main world.
pub fn (p RenderDiagnosticsPlugin) build(mut a app.App) {
	recorder := &RenderDiagnosticsRecorder{}
	a.insert_resource(RenderDiagnosticsMutex{recorder})
	if ptr := contexts[render_app.name] {
		mut ctx := unsafe { &RenderContext(ptr) }
		ctx.diagnostics = recorder
		mut sub := a.sub_app_mut(render_app)
		sub.add_systems(render_schedule, ecs.system(BeginGpuFrame{
			ctx: ptr
		}).in_set(ecs.set(RenderSystems.extract_commands)))
	}
	a.add_systems(app.pre_update, ecs.system(SyncRenderDiagnostics{}))
}

// BeginGpuFrame marks the GPU frame's start at the start of the render
// schedule, before any pass (on Metal, before sokol enqueues the frame).
struct BeginGpuFrame {
	ctx voidptr
mut:
	main ecs.MainThread
}

fn (mut s BeginGpuFrame) run() ! {
	ctx := unsafe { &RenderContext(s.ctx) }
	if ctx.diagnostics == unsafe { nil } || !ctx.device.ready {
		return
	}
	mut r := unsafe { ctx.diagnostics }
	r.begin_gpu_frame(ctx.device.frame_end_dependency(ctx.windows))
}

struct SyncRenderDiagnostics {
mut:
	mutex ecs.Res[RenderDiagnosticsMutex]
	store ecs.ResMut[diagnostic.DiagnosticsStore] @[optional]
}

// run moves the last frame's timings into the store, registering each
// stage's diagnostic the first time it appears (Bevy's `sync_diagnostics`).
fn (mut s SyncRenderDiagnostics) run() ! {
	mut rec := unsafe { s.mutex.get().recorder }
	if rec == unsafe { nil } {
		return
	}
	times := rec.take()
	gpu_times := rec.take_gpu()
	mut store := s.store.opt() or { return }
	now := diagnostic.now()
	for t in times {
		add_render_measurement(mut store, render_diagnostic_path(t.stage), now, t.ms)
	}
	for t in gpu_times {
		add_render_measurement(mut store, render_gpu_diagnostic_path(t.stage), now, t.ms)
	}
}

fn add_render_measurement(mut store diagnostic.DiagnosticsStore, path diagnostic.DiagnosticPath, now diagnostic.Instant, ms f64) {
	if store.get(path) == none {
		store.add(diagnostic.Diagnostic.new(path).with_suffix('ms'))
	}
	mut d := store.get_mut(path) or { return }
	if d.is_enabled {
		d.add_measurement(diagnostic.DiagnosticMeasurement{now, ms})
	}
}

// RenderAssetDiagnosticPlugin measures how many prepared render assets of
// type `G` exist (Bevy's `RenderAssetDiagnosticPlugin<A>`), as
// `render_asset/<name>`; `name` defaults to `G`'s type name.
pub struct RenderAssetDiagnosticPlugin[G] {
pub:
	name string
}

// is_unique returns false: one plugin per asset type.
pub fn (p RenderAssetDiagnosticPlugin[G]) is_unique() bool {
	return false
}

// path returns the plugin's diagnostic path.
pub fn (p RenderAssetDiagnosticPlugin[G]) path() diagnostic.DiagnosticPath {
	name := if p.name != '' { p.name } else { G.name }
	return diagnostic.DiagnosticPath.from_components(['render_asset', name])
}

// build registers the diagnostic and its system.
pub fn (p RenderAssetDiagnosticPlugin[G]) build(mut a app.App) {
	path := p.path()
	diagnostic.register_diagnostic(mut a, diagnostic.Diagnostic.new(path).with_suffix(' assets'))
	a.add_systems(app.pre_update, ecs.system(MeasureRenderAssets[G]{
		path: path
	}))
}

struct MeasureRenderAssets[G] {
	path diagnostic.DiagnosticPath
mut:
	diagnostics diagnostic.Diagnostics
}

fn (mut s MeasureRenderAssets[G]) run() ! {
	n := if store := render_assets_opt[G]() { store.len() } else { 0 }
	s.diagnostics.add_measurement(s.path, f64(n))
}
