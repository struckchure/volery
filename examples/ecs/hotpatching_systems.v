// hotpatching_systems (Bevy's `examples/ecs/hotpatching_systems.rs`):
// systems, observers and plain functions changed while the app runs.
//
// Run it with V's live reload and Volery's reload switch:
//
//	v -live -d volery_hot_reload run examples/ecs/hotpatching_systems.v
//
// Change the text in `UpdateText.run`, or the colour in `OnClick.run`, save
// the file, and the change is in the running app (click the text for the
// colour). `task_duration`, called from a thread, reloads too.
//
// Not as in Bevy: V reloads the bodies of `@[live]` functions and methods
// of `module main` (Bevy patches every system with subsecond), so each
// patchable function carries `@[live]`; `task_duration` stands in for
// `bevy::app::hotpatch::call`. `-d volery_hot_reload` also watches assets
// and `.glsl` shaders, so one build reloads assets, shaders and code.
// Limits: only bodies reload, not struct layouts, new systems or code in
// other modules; a body that fails to compile keeps the running version.
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.tailwind
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.mesh
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const logger = vlog.target('hotpatching_systems')

// TaskSender wakes the worker thread (Bevy's resource around a channel).
struct TaskSender {
	ch chan bool
}

fn main() {
	ch := chan bool{cap: 16}
	// This function is here to demonstrate how to make something hot
	// patchable outside of a system: a thread, as Bevy's example.
	spawn start_thread(ch)
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(sdl.SdlPlugin{})
	a.insert_resource(TaskSender{ch})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(UpdateText{}))
		.run()
	ch.close()
}

struct TextItem {
mut:
	text ecs.Mut[ui.Text]
}

struct UpdateText {
mut:
	text ecs.Single[TextItem]
}

// Anything in the body of a system can be changed. Changes to this string
// should be immediately visible in the example.
@[live]
fn (mut s UpdateText) run() ! {
	mut item := s.text.get()
	mut t := item.text.get_mut()
	if t.text != 'before' {
		unsafe {
			*t = ui.Text{'before'}
		}
	}
}

struct ColorItem {
mut:
	color ecs.Mut[text.TextColor]
}

struct OnClick {
mut:
	click  ecs.On[picking.PointerClick]
	color  ecs.Single[ColorItem]
	sender ecs.Res[TaskSender]
}

// Observers are also hot patchable. If you change this colour and click on
// the text, it will have the new colour.
@[live]
fn (mut o OnClick) run() ! {
	mut item := o.color.get()
	item.color.get_mut().color = color.Color(tailwind.red_600)
	o.sender.get().ch.try_push(true)
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	node := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .center
		justify_content: .center
		flex_direction:  .column
	})
		.id()
	label := s.commands.spawn(ui.Text{''})
		.insert(text.TextFont{
			font_size: text.FontSize{.px, 100}
		})
		.insert(text.TextColor{})
		.insert(ecs.ChildOf{node})
		.id()
	s.commands.entity(label).observe(ecs.observer(OnClick{}))
}

// task_duration is how long the worker sleeps; in Bevy's example the
// duration is the hot patchable part (`hotpatch::call(|| ...)`).
@[live]
fn task_duration() time.Duration {
	return 2 * time.second
}

fn start_thread(ch chan bool) {
	for {
		_ := <-ch or { break }
		start := time.now()
		// In this part, only the duration is hot patchable.
		time.sleep(task_duration())
		logger.info('done after ${time.since(start)}')
	}
}
