// drag_and_drop is Bevy's `examples/app/drag_and_drop.rs`: prints files
// dragged onto the window.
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

const log = vlog.target('drag_and_drop')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.system(FileDragAndDropSystem{}))
		.run()
}

struct FileDragAndDropSystem {
mut:
	drag_and_drop_reader ecs.MessageReader[window.FileDragAndDrop]
}

fn (mut s FileDragAndDropSystem) run() ! {
	for drag_and_drop in s.drag_and_drop_reader.read() {
		log.info('${drag_and_drop}')
	}
}

fn script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [
			sdl.at(1, sdl.ScriptDrop{ path: 'assets/data/volery_test.png' }),
		]
		exit_after: 3
	}
}
