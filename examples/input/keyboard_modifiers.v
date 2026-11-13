// keyboard_modifiers is Bevy's `examples/input/keyboard_modifiers.rs`:
// prints when Ctrl + Shift + A is pressed.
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

const log = vlog.target('keyboard_modifiers')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(KeyboardModifiers{}))
		.run()
}

// This system prints when `Ctrl + Shift + A` is pressed.
struct KeyboardModifiers {
mut:
	input ecs.Res[input.ButtonInput[input.KeyCode]]
}

fn (mut s KeyboardModifiers) run() ! {
	keys := s.input.get()
	shift := keys.any_pressed([input.KeyCode.shift_left, .shift_right])
	ctrl := keys.any_pressed([input.KeyCode.control_left, .control_right])
	if ctrl && shift && keys.just_pressed(.key_a) {
		log.info('Just pressed Ctrl + Shift + A!')
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			// A alone, then with Ctrl + Shift.
			sdl.at(1, sdl.ScriptKey{ code: .key_a, down: true }),
			sdl.at(2, sdl.ScriptKey{ code: .key_a }),
			sdl.at(3, sdl.ScriptKey{ code: .control_left, down: true }),
			sdl.at(3, sdl.ScriptKey{ code: .shift_left, down: true }),
			sdl.at(4, sdl.ScriptKey{ code: .key_a, down: true }),
			sdl.at(5, sdl.ScriptKey{ code: .key_a }),
			sdl.at(5, sdl.ScriptKey{ code: .shift_left }),
			sdl.at(5, sdl.ScriptKey{ code: .control_left }),
		]
		exit_after: 7
	}
}
