module app

import time
import volery.pkg.platform

// RunOnce runs one update, then exits.
pub struct RunOnce {}

// RunLoop updates until an `AppExit` message, waiting so that each frame
// takes at least `wait`; with none, it updates as fast as it can.
pub struct RunLoop {
pub:
	wait ?time.Duration
}

// RunMode is how `ScheduleRunnerPlugin` runs the app (Bevy's `RunMode`).
pub type RunMode = RunLoop | RunOnce

// ScheduleRunnerPlugin runs a headless app (Bevy's `ScheduleRunnerPlugin`):
// once, or in a loop until an `AppExit` message, then shuts the app down
// (`App.shutdown`). The default is a loop with no wait.
pub struct ScheduleRunnerPlugin {
pub:
	run_mode RunMode = RunLoop{}
}

// ScheduleRunnerPlugin.run_once returns a runner that runs one update.
pub fn ScheduleRunnerPlugin.run_once() ScheduleRunnerPlugin {
	return ScheduleRunnerPlugin{
		run_mode: RunOnce{}
	}
}

// ScheduleRunnerPlugin.run_loop returns a runner that updates until an
// `AppExit` message, each frame taking at least `wait`.
pub fn ScheduleRunnerPlugin.run_loop(wait time.Duration) ScheduleRunnerPlugin {
	return ScheduleRunnerPlugin{
		run_mode: RunLoop{
			wait: wait
		}
	}
}

// build sets the app's runner.
pub fn (p ScheduleRunnerPlugin) build(mut a App) {
	mode := p.run_mode
	a.set_runner(fn [mode] (mut a App) AppExit {
		// Shut down on every return path.
		defer {
			a.shutdown()
		}
		if a.plugins_state() != .cleaned {
			for a.plugins_state() == .adding {
			}
			a.finish()
			a.cleanup()
		}
		match mode {
			RunOnce {
				a.update()
				return a.should_exit() or { AppExit.success() }
			}
			RunLoop {
				for {
					start := platform.instant_now()
					a.update()
					if exit := a.should_exit() {
						return exit
					}
					if wait := mode.wait {
						spent := platform.instant_now().duration_since(start)
						if spent < wait {
							$if !freestanding {
								// No OS to sleep on: a freestanding loop runs flat out.
								time.sleep(wait - spent)
							}
						}
					}
				}
			}
		}
		return AppExit.success()
	})
}
