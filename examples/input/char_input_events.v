// char_input_events is Bevy's `examples/input/char_input_events.rs`: prints
// the character of every pressed key that types one.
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

const log = vlog.target('char_input_events')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(PrintCharEvents{}))
		.run()
}

// This system prints out all char events as they come in.
struct PrintCharEvents {
mut:
	keyboard_inputs ecs.MessageReader[input.KeyboardInput]
}

fn (mut s PrintCharEvents) run() ! {
	for event in s.keyboard_inputs.read() {
		// Only check for characters when the key is pressed.
		if !event.state.is_pressed() {
			continue
		}
		if event.logical_key.is_character() {
			log.info("${event}: '${event.logical_key.text}'")
		}
	}
}

fn script() sdl.ScriptedInput {
	mut steps := sdl.key_press(1, .key_h)
	steps << sdl.key_press(3, .key_i)
	steps << sdl.key_press(5, .enter)
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 8
	}
}
