module sdl

import volery.pkg.app
import volery.pkg.ecs
import volery.internal.sdl3
import volery.pkg.input
import volery.pkg.window

// The runner end to end on SDL's dummy video driver (no display): a
// scripted key press reaches `ButtonInput`, the window is created, and a
// scripted close request exits the app through `WindowPlugin`.

struct Seen {
mut:
	created bool
	pressed bool
	frames  int
}

struct Watch {
mut:
	seen    ecs.ResMut[Seen]
	keys    ecs.Res[input.ButtonInput[input.KeyCode]]
	created ecs.MessageReader[window.WindowCreated]
}

fn (mut s Watch) run() ! {
	mut seen := s.seen.get_mut()
	seen.frames++
	if s.created.read().len > 0 {
		seen.created = true
	}
	if s.keys.get().just_pressed(.space) {
		seen.pressed = true
	}
}

fn test_runner_scripted_close() {
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(SdlPlugin{
		script: ScriptedInput{
			steps:      [at(1, ScriptKey{
				code: .space
				down: true
			}), at(3, ScriptCloseRequested{})]
			exit_after: 20
		}
	})
	a.init_resource[Seen]()
	a.add_systems(app.update, ecs.system(Watch{}))
	exit := a.run()
	assert exit.is_success()
	seen := a.world().resource[Seen]()
	assert seen.created
	assert seen.pressed
	// Closing at frame 3 despawns the window at frame 4; the app exits
	// there, well before the script's 20 frames.
	assert seen.frames < 10
}

@[heap]
struct ShutdownSeen {
mut:
	ran         bool
	sdl_events  bool
	window_open bool
}

// Shutdown hooks run before the runner destroys windows and quits SDL,
// on the normal exit path (T10d; audio closes its device there).
fn test_runner_shuts_down_before_sdl_quits() {
	mut seen := &ShutdownSeen{}
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(SdlPlugin{
		script: ScriptedInput{
			exit_after: 3
		}
	})
	a.add_shutdown_hook('sdl_runner_test', fn [mut seen] (mut a app.App) {
		seen.ran = true
		seen.sdl_events = sdl3.was_init(sdl3.init_events) != 0
		seen.window_open = a.world().entities_with[window.Window]().len > 0
	})!
	exit := a.run()
	assert exit.is_success()
	assert seen.ran
	assert seen.sdl_events
	assert seen.window_open
	assert sdl3.was_init(sdl3.init_events) == 0
	assert a.is_shut_down()
}
