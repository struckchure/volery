// mouse_grab (Bevy's `examples/input/mouse_grab.rs`): a left click hides and
// locks the cursor, Escape releases it.
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.sdl
import volery.pkg.window

const log = vlog.target('mouse_grab')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(GrabMouse{}))
		.run()
}

struct CursorItem {
mut:
	options &window.CursorOptions
}

// This system grabs the mouse when the left mouse button is pressed
// and releases it when the escape key is pressed.
struct GrabMouse {
mut:
	cursor_options ecs.Single[CursorItem]
	mouse          ecs.Res[input.ButtonInput[input.MouseButton]]
	key            ecs.Res[input.ButtonInput[input.KeyCode]]
}

fn (mut s GrabMouse) run() ! {
	item := s.cursor_options.get()
	mut options := item.options
	if s.mouse.get().just_pressed(.left) {
		options.visible = false
		options.grab_mode = .locked
		log.info('cursor hidden and locked')
	}
	if s.key.get().just_pressed(.escape) {
		options.visible = true
		options.grab_mode = .@none
		log.info('cursor shown and released')
	}
}

fn script() sdl.ScriptedInput {
	mut steps := [
		sdl.at(1, sdl.ScriptMouseButton{ button: .left, down: true }),
		sdl.at(2, sdl.ScriptMouseButton{ button: .left }),
	]
	steps << sdl.key_press(4, .escape)
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 7
	}
}
