// gamepad_input (Bevy's `examples/input/gamepad_input.rs`): logs the South
// button, the right analog trigger and the left stick's X axis of every
// gamepad. Scripted runs plug in a virtual gamepad, press South, pull the
// trigger and push the stick, then exit; `VOLERY_INTERACTIVE=1` reads real
// gamepads.
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.sdl
import volery.pkg.window

const log = vlog.target('gamepad_input')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(GamepadSystem{}))
		.run()
}

struct PadItem {
	entity  ecs.Entity
	gamepad &input.Gamepad
}

struct GamepadSystem {
mut:
	gamepads ecs.Query[PadItem]
}

fn (mut s GamepadSystem) run() ! {
	for p in s.gamepads.iter() {
		if p.gamepad.just_pressed(.south) {
			log.info('${p.entity} just pressed South')
		} else if p.gamepad.just_released(.south) {
			log.info('${p.entity} just released South')
		}
		right_trigger := p.gamepad.get(input.GamepadButton.right_trigger2) or { 0 }
		if right_trigger > 0.01 || right_trigger < -0.01 {
			log.info('${p.entity} RightTrigger2 value is ${right_trigger}')
		}
		left_stick_x := p.gamepad.get(input.GamepadAxis.left_stick_x) or { 0 }
		if left_stick_x > 0.01 || left_stick_x < -0.01 {
			log.info('${p.entity} LeftStickX value is ${left_stick_x}')
		}
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			sdl.at(1, sdl.ScriptGamepadConnect{}),
			sdl.at(3, sdl.ScriptGamepadButton{ button: .south, down: true }),
			sdl.at(4, sdl.ScriptGamepadButton{ button: .south }),
			sdl.at(5, sdl.ScriptGamepadAxis{ input: input.GamepadButton.right_trigger2, value: 0.5 }),
			sdl.at(6, sdl.ScriptGamepadAxis{ input: input.GamepadButton.right_trigger2, value: 0 }),
			sdl.at(7, sdl.ScriptGamepadAxis{ input: input.GamepadAxis.left_stick_x, value: -0.75 }),
			sdl.at(8, sdl.ScriptGamepadAxis{ input: input.GamepadAxis.left_stick_x, value: 0 }),
		]
		exit_after: 11
	}
}
