// feathers_counter (Bevy's `examples/ui/widgets/feathers_counter.rs`): a basic
// counter app using Feathers, two buttons changing a number.
//
// Changes from Bevy: the BSN scene is built with Feathers' constructor
// functions and commands; the `on(...)` closures are observer structs; the
// run condition `resource_changed::<Counter>` is `ecs.resource_changed`.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.feathers
import volery.pkg.feathers.tokens
import volery.pkg.image
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.log as vlog
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.ui_widgets
import volery.pkg.window

const counter_log = vlog.target('feathers_counter')

struct Counter {
mut:
	value int
}

struct CounterText {}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(input_focus.InputFocusPlugin{})
		.add_plugins(input_focus.InputDispatchPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	// Don't forget to add the plugin. Make sure you are using
	// FeathersPlugins with an `s`.
	a.add_plugins(feathers.FeathersPlugins{})
	// Configure feathers to use the dark theme
	a.insert_resource(feathers.UiTheme{feathers.create_dark_theme()})
	a.insert_resource(Counter{0})
	a.add_systems(app.startup, ecs.system(Scene{}))
	a.add_systems(app.update, ecs.system(UpdateCounterText{}).run_if(ecs.resource_changed[Counter]()))
	a.run()
}

struct Scene {
mut:
	commands ecs.Commands
}

fn (mut s Scene) run() ! {
	s.commands.spawn(camera.Camera2d{})
	demo_root(mut s.commands)
}

fn demo_root(mut c ecs.Commands) {
	root := c.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .center
		justify_content: .center
	})
		.insert(feathers.ThemeBackgroundColor{tokens.window_bg})
		.id()
	row := c.spawn(ui.Node{
		align_items:     .center
		justify_content: .center
	})
		.insert(ecs.ChildOf{root})
		.id()
	feathers.button(mut c, caption: feathers.text_caption('-1'))
		.observe(ecs.observer(Decrement{}))
		.insert(ecs.ChildOf{row})
	feathers.caption(mut c, '0')
		.insert(ui.Node{
			margin: ui.ui_rect_horizontal(ui.px(10))
		})
		.insert(CounterText{})
		.insert(ecs.ChildOf{row})
	feathers.button(mut c, caption: feathers.text_caption('+1'))
		.observe(ecs.observer(Increment{}))
		.insert(ecs.ChildOf{row})
}

struct Decrement {
mut:
	ev      ecs.On[ui_widgets.Activate]
	counter ecs.ResMut[Counter]
}

fn (mut o Decrement) run() ! {
	o.counter.get_mut().value -= 1
}

struct Increment {
mut:
	ev      ecs.On[ui_widgets.Activate]
	counter ecs.ResMut[Counter]
}

fn (mut o Increment) run() ! {
	o.counter.get_mut().value += 1
}

struct CounterTextItem {
	_ ecs.With[CounterText]
mut:
	t &ui.Text
}

struct UpdateCounterText {
	counter ecs.Res[Counter]
mut:
	counter_text ecs.Single[CounterTextItem]
}

fn (mut s UpdateCounterText) run() ! {
	counter_log.info('Counter updated')
	mut item := s.counter_text.get()
	item.t.text = '${s.counter.get().value}'
}
