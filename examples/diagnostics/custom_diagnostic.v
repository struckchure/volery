// custom_diagnostic (Bevy's `examples/diagnostics/custom_diagnostic.rs`):
// registers a diagnostic and measures it from a system through the
// `Diagnostics` param; `LogDiagnosticsPlugin` prints it every second.
import time
import volery
import volery.pkg.app
import volery.pkg.diagnostic
import volery.pkg.ecs
import volery.pkg.time as vtime

// All diagnostics should have a unique DiagnosticPath.
const system_iteration_count = diagnostic.DiagnosticPath.new('system_iteration_count')

struct MySystem {
mut:
	diagnostics diagnostic.Diagnostics
}

fn (mut s MySystem) run() ! {
	// Add a measurement of 10.0 for our diagnostic each time this system runs.
	s.diagnostics.add_measurement(system_iteration_count, 10.0)
}

// Not in Bevy: stop after three seconds of (fixed 1/60 s) time.
struct ExitAfter {
mut:
	frames int
	exits  ecs.MessageWriter[app.AppExit]
}

fn (mut s ExitAfter) run() ! {
	s.frames++
	if s.frames == 3 * 60 + 1 {
		s.exits.write(app.AppExit.success())
	}
}

fn main() {
	mut a := app.App.new()
	// The diagnostics plugins need to be added after DefaultPlugins.
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(diagnostic.LogDiagnosticsPlugin{})
		.insert_resource(
		// Not in Bevy: fixed time steps, so the log comes every 60 frames.
		vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	// Diagnostics must be registered before they can be measured.
	diagnostic.register_diagnostic(mut a, diagnostic.Diagnostic.new(system_iteration_count).with_suffix(' iterations'))
	a.add_systems(app.update, ecs.system(MySystem{}))
		.add_systems(app.update, ecs.system(ExitAfter{}))
		.run()
}
