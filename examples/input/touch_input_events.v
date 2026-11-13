// touch_input_events is Bevy's `examples/input/touch_input_events.rs`:
// prints every touch message.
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

const log = vlog.target('touch_input_events')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(TouchEvents{}))
		.run()
}

struct TouchEvents {
mut:
	touch_inputs ecs.MessageReader[input.TouchInput]
}

fn (mut s TouchEvents) run() ! {
	for touch_input in s.touch_inputs.read() {
		log.info('${touch_input}')
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			sdl.at(1, sdl.ScriptTouch{ id: 7, phase: .started, x: 0.5, y: 0.25 }),
			sdl.at(2, sdl.ScriptTouch{ id: 7, phase: .moved, x: 0.75, y: 0.25 }),
			sdl.at(3, sdl.ScriptTouch{ id: 7, phase: .ended, x: 0.75, y: 0.25 }),
		]
		exit_after: 5
	}
}
