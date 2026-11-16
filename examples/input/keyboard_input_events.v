// keyboard_input_events (Bevy's `examples/input/keyboard_input_events.rs`):
// prints every keyboard input message.
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.sdl
import volery.pkg.window

const log = vlog.target('keyboard_input_events')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(PrintKeyboardEvents{}))
		.run()
}

// This system prints out all keyboard inputs as they come in.
struct PrintKeyboardEvents {
mut:
	keyboard_inputs ecs.MessageReader[input.KeyboardInput]
}

fn (mut s PrintKeyboardEvents) run() ! {
	for keyboard_input in s.keyboard_inputs.read() {
		log.info('${keyboard_input}')
	}
}

fn script() sdl.ScriptedInput {
	mut steps := sdl.key_press(1, .key_a)
	steps << sdl.key_press(3, .enter)
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 6
	}
}
