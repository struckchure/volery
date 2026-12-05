module render

import volery.pkg.app
import volery.pkg.diagnostic
import volery.pkg.ecs

fn test_time_spans_sum_per_stage_and_reset() {
	mut rec := &RenderDiagnosticsRecorder{}
	ctx := &RenderContext{
		diagnostics: rec
	}
	for _ in 0 .. 2 {
		s := ctx.time_span('main_pass')
		s.end()
	}
	ctx.time_span('prepare_view').end()
	got := rec.take()
	assert got.map(it.stage) == ['main_pass', 'prepare_view']
	assert got.all(it.ms >= 0)
	assert rec.take().len == 0
	// Without the plugin nothing is recorded.
	plain := &RenderContext{}
	plain.time_span('main_pass').end()
}

fn test_sync_registers_and_measures() {
	mut rec := &RenderDiagnosticsRecorder{}
	mut a := app.App.new()
	a.add_plugins(diagnostic.DiagnosticsPlugin{})
	a.insert_resource(RenderDiagnosticsMutex{rec})
	a.add_systems(app.pre_update, ecs.system(SyncRenderDiagnostics{}))
	ctx := &RenderContext{
		diagnostics: rec
	}
	ctx.time_span('bloom').end()
	a.update()
	store := a.world().resource[diagnostic.DiagnosticsStore]()
	d := store.get(render_diagnostic_path('bloom')) or { panic('not registered') }
	assert d.path.as_str() == 'render/bloom/elapsed_cpu'
	assert d.suffix == 'ms'
	assert d.history_len() == 1
}

struct FakeGpuThing {}

fn test_render_asset_path() {
	assert RenderAssetDiagnosticPlugin[FakeGpuThing]{
		name: 'meshes'
	}.path().as_str() == 'render_asset/meshes'
	assert RenderAssetDiagnosticPlugin[FakeGpuThing]{}.path().as_str().starts_with('render_asset/')
}
