module render

import sync
import time
import volery.pkg.app
import volery.pkg.diagnostic
import volery.pkg.ecs

// Render diagnostics (Bevy's `bevy_render::diagnostic`): CPU time per render
// stage and render asset counts, measured in the render world and moved into
// the main world's `DiagnosticsStore`.
//
// Divergences: Bevy also records GPU time per pass with timestamp queries;
// sokol has none (D14, Phase 14), so only `render/<stage>/elapsed_cpu` is
// recorded. Render hooks are anonymous functions, so the stages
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

// RenderDiagnosticsMutex gives the main world the render world's recorder.
pub struct RenderDiagnosticsMutex {
pub:
	recorder &RenderDiagnosticsRecorder = unsafe { nil }
}

// RenderDiagnosticsPlugin records CPU time per render stage (Bevy's
// `RenderDiagnosticsPlugin`, without GPU timings). Add it after
// `RenderPlugin`.
pub struct RenderDiagnosticsPlugin {}

// build shares a recorder between the render context and the main world.
pub fn (p RenderDiagnosticsPlugin) build(mut a app.App) {
	recorder := &RenderDiagnosticsRecorder{}
	a.insert_resource(RenderDiagnosticsMutex{recorder})
	if ptr := contexts[render_app.name] {
		mut ctx := unsafe { &RenderContext(ptr) }
		ctx.diagnostics = recorder
	}
	a.add_systems(app.pre_update, ecs.system(SyncRenderDiagnostics{}))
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
	mut store := s.store.opt() or { return }
	now := diagnostic.now()
	for t in times {
		path := render_diagnostic_path(t.stage)
		if store.get(path) == none {
			store.add(diagnostic.Diagnostic.new(path).with_suffix('ms'))
		}
		mut d := store.get_mut(path) or { continue }
		if d.is_enabled {
			d.add_measurement(diagnostic.DiagnosticMeasurement{now, t.ms})
		}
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
