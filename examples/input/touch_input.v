// touch_input is Bevy's `examples/input/touch_input.rs`: prints touches
// that start, end or are canceled, and the active ones.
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

const log = vlog.target('touch_input')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(TouchSystem{}))
		.run()
}

struct TouchSystem {
mut:
	touches ecs.Res[input.Touches]
}

fn (mut s TouchSystem) run() ! {
	touches := s.touches.get()
	for touch in touches.iter_just_pressed() {
		log.info('just pressed touch with id: ${touch.id}, at: ${touch.position}')
	}
	for touch in touches.iter_just_released() {
		log.info('just released touch with id: ${touch.id}, at: ${touch.position}')
	}
	for touch in touches.iter_just_canceled() {
		log.info('canceled touch with id: ${touch.id}')
	}
	// You can iterate all current touches and retrieve their state like this:
	for touch in touches.iter() {
		log.info('active touch: ${touch}')
		log.info('  just_pressed: ${touches.just_pressed(touch.id)}')
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			sdl.at(1, sdl.ScriptTouch{ id: 1, phase: .started, x: 0.25, y: 0.5 }),
			sdl.at(2, sdl.ScriptTouch{ id: 1, phase: .moved, x: 0.5, y: 0.5 }),
			sdl.at(3, sdl.ScriptTouch{ id: 1, phase: .ended, x: 0.5, y: 0.5 }),
			sdl.at(4, sdl.ScriptTouch{ id: 2, phase: .started, x: 0.1, y: 0.1 }),
			sdl.at(5, sdl.ScriptTouch{ id: 2, phase: .canceled, x: 0.1, y: 0.1 }),
		]
		exit_after: 7
	}
}
