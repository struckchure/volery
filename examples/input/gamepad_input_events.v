// gamepad_input_events (Bevy's `examples/input/gamepad_input_events.rs`):
// logs gamepad connection, axis and button messages, and the same changes
// in order through `GamepadEvent`. Scripted runs plug in a virtual gamepad,
// press and release East, move the right stick and unplug it, then exit;
// `VOLERY_INTERACTIVE=1` reads real gamepads.
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.sdl
import volery.pkg.window

const log = vlog.target('gamepad_input_events')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.group([ecs.system(GamepadEvents{}),
			ecs.system(GamepadOrderedEvents{})]))
		.run()
}

// GamepadEvents logs each kind of message (Bevy's `gamepad_events`).
struct GamepadEvents {
mut:
	connection_events     ecs.MessageReader[input.GamepadConnectionEvent]
	axis_changed_events   ecs.MessageReader[input.GamepadAxisChangedEvent]
	button_changed_events ecs.MessageReader[input.GamepadButtonChangedEvent]
	button_input_events   ecs.MessageReader[input.GamepadButtonStateChangedEvent]
}

fn (mut s GamepadEvents) run() ! {
	for e in s.connection_events.read() {
		log.info(e.str())
	}
	for e in s.axis_changed_events.read() {
		log.info('${e.axis} of ${e.entity} is changed to ${e.value}')
	}
	for e in s.button_changed_events.read() {
		log.info('${e.button} of ${e.entity} is changed to ${e.value}')
	}
	for e in s.button_input_events.read() {
		log.info(e.str())
	}
}

// GamepadOrderedEvents logs every change in order (Bevy's
// `gamepad_ordered_events`).
struct GamepadOrderedEvents {
mut:
	gamepad_events ecs.MessageReader[input.GamepadEvent]
}

fn (mut s GamepadOrderedEvents) run() ! {
	for e in s.gamepad_events.read() {
		log.info(input.debug_gamepad_event(e))
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			sdl.at(1, sdl.ScriptGamepadConnect{}),
			sdl.at(3, sdl.ScriptGamepadButton{ button: .east, down: true }),
			sdl.at(4, sdl.ScriptGamepadButton{ button: .east }),
			sdl.at(5, sdl.ScriptGamepadAxis{ input: input.GamepadAxis.right_stick_y, value: 0.5 }),
			sdl.at(7, sdl.ScriptGamepadDisconnect{}),
		]
		exit_after: 10
	}
}
