// mouse_input_events is Bevy's `examples/input/mouse_input_events.rs`:
// prints every mouse message and gesture.
//
// Not in Bevy: it runs a scripted input and exits, so its output can be
// checked headless. Run it with `VOLERY_INTERACTIVE=1` to use real devices.
import volery
import volery.app
import volery.ecs
import volery.input
import volery.log as vlog
import volery.sdl
import volery.window

const log = vlog.target('mouse_input_events')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(PrintMouseEvents{}))
		.run()
}

// This system prints out all mouse messages as they come in.
struct PrintMouseEvents {
mut:
	mouse_button_input_reader ecs.MessageReader[input.MouseButtonInput]
	mouse_motion_reader       ecs.MessageReader[input.MouseMotion]
	cursor_moved_reader       ecs.MessageReader[window.CursorMoved]
	mouse_wheel_reader        ecs.MessageReader[input.MouseWheel]
	pinch_gesture_reader      ecs.MessageReader[input.PinchGesture]
	rotation_gesture_reader   ecs.MessageReader[input.RotationGesture]
	double_tap_gesture_reader ecs.MessageReader[input.DoubleTapGesture]
}

fn (mut s PrintMouseEvents) run() ! {
	for e in s.mouse_button_input_reader.read() {
		log.info('${e}')
	}
	for e in s.mouse_motion_reader.read() {
		log.info('${e}')
	}
	for e in s.cursor_moved_reader.read() {
		log.info('${e}')
	}
	for e in s.mouse_wheel_reader.read() {
		log.info('${e}')
	}
	for e in s.pinch_gesture_reader.read() {
		log.info('${e}')
	}
	for e in s.rotation_gesture_reader.read() {
		log.info('${e}')
	}
	for e in s.double_tap_gesture_reader.read() {
		log.info('${e}')
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			sdl.at(1, sdl.ScriptMouseMotion{ x: 100, y: 80, dx: 4, dy: 2 }),
			sdl.at(2, sdl.ScriptMouseButton{ button: .right, down: true }),
			sdl.at(3, sdl.ScriptMouseButton{ button: .right }),
			sdl.at(4, sdl.ScriptMouseWheel{ y: -2 }),
		]
		exit_after: 6
	}
}
