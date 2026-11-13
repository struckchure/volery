// mouse_grab is Bevy's `examples/input/mouse_grab.rs`: a left click hides
// and locks the cursor, Escape releases it.
//
// Not in Bevy: it logs each change and runs a scripted input (click, then
// Escape) and exits, so its output can be checked headless. Run it with
// `VOLERY_INTERACTIVE=1` to use the real mouse.
import volery
import volery.app
import volery.ecs
import volery.input
import volery.log as vlog
import volery.sdl
import volery.window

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
