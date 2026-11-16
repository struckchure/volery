// drag_and_drop (Bevy's `examples/app/drag_and_drop.rs`): prints files dragged
// onto the window.
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.sdl
import volery.pkg.window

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
