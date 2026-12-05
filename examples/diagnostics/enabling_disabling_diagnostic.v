// enabling_disabling_diagnostic (Bevy's
// `examples/diagnostics/enabling_disabling_diagnostic.rs`): every diagnostic
// is toggled every 10 seconds; disabled ones are neither measured nor
// logged.
import time
import volery
import volery.pkg.app
import volery.pkg.diagnostic
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.time as vtime

const log = vlog.target('enabling_disabling_diagnostic')

struct Toggle {
mut:
	store ecs.ResMut[diagnostic.DiagnosticsStore]
}

fn (mut s Toggle) run() ! {
	mut store := s.store.get_mut()
	for mut diag in store.iter_mut() {
		log.info('toggling diagnostic ${diag.path}')
		diag.is_enabled = !diag.is_enabled
	}
}

// Not in Bevy: stop after 25 seconds of (fixed 1/60 s) time, so the log
// shows the diagnostics on, off and on again.
struct ExitAfter {
mut:
	frames int
	exits  ecs.MessageWriter[app.AppExit]
}

fn (mut s ExitAfter) run() ! {
	s.frames++
	if s.frames == 25 * 60 {
		s.exits.write(app.AppExit.success())
	}
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(diagnostic.FrameTimeDiagnosticsPlugin{})
		.add_plugins(diagnostic.LogDiagnosticsPlugin{
			wait_duration: 5 * time.second
		})
		.insert_resource(
		// Not in Bevy: fixed time steps and a 5 s log interval, for a short,
		// repeatable log.
		vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		.add_systems(app.update, ecs.system(Toggle{}).run_if(vtime.on_timer(10 * time.second)))
		.add_systems(app.update, ecs.system(ExitAfter{}))
		.run()
}
