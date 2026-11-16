// log_diagnostics (Bevy's `examples/diagnostics/log_diagnostics.rs`, adapted):
// frame-time and entity-count diagnostics logged every second of (fixed 1/60 s)
// real time. Values depend on the fixed frame time only.
import time
import volery.pkg.app
import volery.pkg.diagnostic
import volery.pkg.log.plugin as log_plugin
import volery.pkg.time as vtime

fn main() {
	mut a := app.App.new()
	a.add_plugins(log_plugin.LogPlugin{})
		.add_plugins(app.FrameCountPlugin{})
		.add_plugins(vtime.TimePlugin{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		.add_plugins(diagnostic.FrameTimeDiagnosticsPlugin{})
		.add_plugins(diagnostic.EntityCountDiagnosticsPlugin{})
		.add_plugins(diagnostic.LogDiagnosticsPlugin{})
	for _ in 0 .. 130 {
		a.update()
	}
}
