// clear_color (Bevy's `examples/window/clear_color.rs`): the window is cleared
// to a custom colour, and pressing Space changes it.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.window

const log = vlog.target('clear_color')

fn main() {
	mut a := app.App.new()
	a.insert_resource(camera.ClearColor{color.srgb(0.5, 0.5, 0.9)})
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{
			script: sdl.ScriptedInput{
				steps:      sdl.key_press(2, .space)
				exit_after: 5
			}
		})
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(ChangeClearColor{}))
		.run()
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
}

struct ChangeClearColor {
mut:
	input       ecs.Res[input.ButtonInput[input.KeyCode]]
	clear_color ecs.ResMut[camera.ClearColor]
}

fn (mut s ChangeClearColor) run() ! {
	if s.input.get().just_pressed(.space) {
		s.clear_color.get_mut().color = color.Color(css.purple)
		log.info('clear colour changed to purple')
	}
}
