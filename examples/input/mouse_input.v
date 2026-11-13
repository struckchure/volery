// mouse_input is Bevy's `examples/input/mouse_input.rs`: prints mouse
// button state, accumulated motion and scrolling.
//
// Not in Bevy: it runs a scripted input and exits, so its output can be
// checked headless. Run it with `VOLERY_INTERACTIVE=1` to use real devices.
import volery
import volery.app
import volery.ecs
import volery.input
import volery.log as vlog
import volery.math
import volery.sdl
import volery.window

const log = vlog.target('mouse_input')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(MouseClick{}), ecs.system(MouseMove{}))
		.run()
}

// This system prints messages when you press or release the left mouse
// button.
struct MouseClick {
mut:
	mouse_button_input ecs.Res[input.ButtonInput[input.MouseButton]]
}

fn (mut s MouseClick) run() ! {
	buttons := s.mouse_button_input.get()
	if buttons.pressed(.left) {
		log.info('left mouse currently pressed')
	}
	if buttons.just_pressed(.left) {
		log.info('left mouse just pressed')
	}
	if buttons.just_released(.left) {
		log.info('left mouse just released')
	}
}

// This system prints messages when you finish dragging or scrolling with
// your mouse.
struct MouseMove {
mut:
	accumulated_mouse_motion ecs.Res[input.AccumulatedMouseMotion]
	accumulated_mouse_scroll ecs.Res[input.AccumulatedMouseScroll]
}

fn (mut s MouseMove) run() ! {
	motion := s.accumulated_mouse_motion.get().delta
	if motion != math.vec2_zero {
		log.info('mouse moved (${motion.x}, ${motion.y})')
	}
	scroll := s.accumulated_mouse_scroll.get().delta
	if scroll != math.vec2_zero {
		log.info('mouse scrolled (${scroll.x}, ${scroll.y})')
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			sdl.at(1, sdl.ScriptMouseButton{ button: .left, down: true }),
			sdl.at(3, sdl.ScriptMouseButton{ button: .left }),
			sdl.at(4, sdl.ScriptMouseMotion{ x: 110, y: 95, dx: 10, dy: -5 }),
			sdl.at(5, sdl.ScriptMouseWheel{ y: 1 }),
		]
		exit_after: 7
	}
}
