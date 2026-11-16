// keyboard_input (Bevy's `examples/input/keyboard_input.rs`): logs when 'A' (a
// physical key) and '?' (a logical key) are pressed, held and released.
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.sdl
import volery.pkg.window

const log = vlog.target('keyboard_input')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(KeyboardInputSystem{}))
		.run()
}

// This system prints 'A' key state
struct KeyboardInputSystem {
mut:
	keyboard_input ecs.Res[input.ButtonInput[input.KeyCode]]
	key_input      ecs.Res[input.ButtonInput[input.Key]]
}

fn (mut s KeyboardInputSystem) run() ! {
	keyboard_input := s.keyboard_input.get()
	if keyboard_input.pressed(.key_a) {
		log.info("'A' currently pressed")
	}
	if keyboard_input.just_pressed(.key_a) {
		log.info("'A' just pressed")
	}
	if keyboard_input.just_released(.key_a) {
		log.info("'A' just released")
	}
	// Uses the logical key: "?" is Shift + / on a US layout.
	key := input.Key.character('?')
	key_input := s.key_input.get()
	if key_input.pressed(key) {
		log.info("'?' currently pressed")
	}
	if key_input.just_pressed(key) {
		log.info("'?' just pressed")
	}
	if key_input.just_released(key) {
		log.info("'?' just released")
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			sdl.at(1, sdl.ScriptKey{ code: .key_a, down: true }),
			sdl.at(3, sdl.ScriptKey{ code: .key_a }),
			sdl.at(4, sdl.ScriptKey{ code: .shift_left, down: true }),
			sdl.at(4, sdl.ScriptKey{ code: .slash, down: true }),
			sdl.at(5, sdl.ScriptKey{ code: .slash }),
			sdl.at(5, sdl.ScriptKey{ code: .shift_left }),
		]
		exit_after: 7
	}
}
