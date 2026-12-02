// feathers_number_input (Bevy's `examples/ui/widgets/feathers_number_input.rs`):
// shows off the Feathers number input with limits, precision, steps, number
// formats, a sigil, disabling, wrapping and units.
//
// Changes from Bevy: the BSN scene is built with Feathers' constructor
// functions and commands; the `options` scenes are functions inserting the
// option components; `NumberInputValue::F32(v)` is `NumberInputValue.f32(v)`
// and `NumberInputRange::F32(a..=b)` is `NumberInputRange.f32(a, b)`; the
// `Node { … }` patch of the input is `feathers.patch_node`; the `on(...)`
// closures echoing each `ValueChange` back as a `NumberInputValue` are
// observer structs, one per number type.
import math as fmath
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
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.ui_widgets
import volery.pkg.window

// Options inserts a field's option components on the number input (Bevy's
// `options: impl Scene`).
type Options = fn (ec ecs.EntityCommands)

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
	a.add_plugins(feathers.FeathersPlugins{})
	a.insert_resource(feathers.UiTheme{feathers.create_dark_theme()})
	a.add_systems(app.startup, ecs.system(Scene{}))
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

fn no_options(_ ecs.EntityCommands) {}

fn demo_root(mut c ecs.Commands) {
	root := c.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .start
		justify_content: .start
		display:         .flex
		flex_direction:  .column
		flex_wrap:       .wrap
		padding:         ui.ui_rect_all(ui.px(8))
		row_gap:         ui.px(8)
	})
		.insert(input_focus.TabGroup{})
		.insert(feathers.ThemeBackgroundColor{tokens.window_bg})
		.id()
	demo_field_f32(mut c, root, 'none (bare)', 1.0, no_options)
	demo_field_f32(mut c, root, 'soft limit', 2.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.SoftLimit{feathers.NumberInputRange.f32(0.0, 10.0)})
	})
	demo_field_f32(mut c, root, 'hard limit', 3.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.HardLimit{feathers.NumberInputRange.f32(-100.0, 100.0)})
	})
	demo_field_f32(mut c, root, 'soft + hard', 4.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.SoftLimit{feathers.NumberInputRange.f32(0.0, 10.0)})
			.insert(feathers.HardLimit{feathers.NumberInputRange.f32(-100.0, 100.0)})
	})
	demo_field_f32(mut c, root, 'precision(0)', 5.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.NumberInputPrecision{0})
	})
	demo_field_f32(mut c, root, 'precision(2)', 6.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.NumberInputPrecision{2})
	})
	demo_field_f32(mut c, root, 'precision(4)', 7.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.NumberInputPrecision{4})
	})
	demo_field_f32(mut c, root, 'step(1.0)', 8.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.NumberInputStep{1.0})
	})
	demo_field_f64(mut c, root, 'f64: soft limit', 1.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.SoftLimit{feathers.NumberInputRange.f64(0.0, 10.0)})
	})
	demo_field_f64(mut c, root, 'f64: soft limit + precision(2)', 1.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.SoftLimit{feathers.NumberInputRange.f64(0.0, 10.0)})
			.insert(feathers.NumberInputPrecision{2})
	})
	demo_field_i32(mut c, root, 'i32: bare', 1, no_options)
	demo_field_i32(mut c, root, 'i32: soft limit', 1, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.SoftLimit{feathers.NumberInputRange.i32(0, 10)})
	})
	demo_field_f32_with_sigil(mut c, root, 'precision(2) + sigil', 6.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.NumberInputPrecision{2})
	})
	demo_field_f32(mut c, root, 'soft limit + disabled', 2.0, fn (ec ecs.EntityCommands) {
		ec.insert(ui.InteractionDisabled{})
			.insert(feathers.SoftLimit{feathers.NumberInputRange.f32(0.0, 10.0)})
	})
	demo_field_f32(mut c, root, 'hard limit + wrap', 0.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.HardLimit{feathers.NumberInputRange.f32(-180.0, 180.0)})
			.insert(feathers.NumberInputWrap.wrap)
	})
	demo_field_f32(mut c, root, 'in meters', 2.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.NumberInputUnits.new(feathers.LengthMeters{}))
	})
	demo_field_f32(mut c, root, 'in seconds', 2.0, fn (ec ecs.EntityCommands) {
		ec.insert(feathers.NumberInputUnits.new(feathers.TimeSeconds{}))
	})
	demo_field_f32(mut c, root, 'in degrees', f32(fmath.pi), fn (ec ecs.EntityCommands) {
		ec.insert(feathers.NumberInputUnits.new(feathers.AngleDegrees{}))
	})
}

// demo_field spawns a labelled row under `parent` and returns the row; the
// first field has a row gap (as in Bevy's `demo_field_f32`).
fn demo_field(mut c ecs.Commands, parent ecs.Entity, label_text string, row_gap ui.Val) ecs.Entity {
	field := c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		align_items:    .start
		width:          ui.px(200)
		row_gap:        row_gap
	})
		.insert(ecs.ChildOf{parent})
		.id()
	feathers.label(mut c, label_text).insert(ecs.ChildOf{field})
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		align_items:     .center
		align_self:      .stretch
		justify_content: .space_between
	})
		.insert(ecs.ChildOf{field})
		.id()
}

// finish_number_input applies the options and the `Node` patch, and adds
// the output label after the input.
fn finish_number_input(mut c ecs.Commands, ec ecs.EntityCommands, row ecs.Entity, options Options) {
	options(ec)
	feathers.patch_node(ec, fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow: 1.0
			max_width: ui.px(120)
		}
	})
	ec.insert(ecs.ChildOf{row})
	// #Output
	feathers.label(mut c, '-').insert(ecs.ChildOf{row})
}

fn demo_field_f32(mut c ecs.Commands, parent ecs.Entity, label_text string, value f32, options Options) {
	row := demo_field(mut c, parent, label_text, ui.px(4))
	ec := feathers.number_input(mut c)
		.insert(feathers.NumberInputValue.f32(value))
		.observe(ecs.observer(EchoF32{}))
	finish_number_input(mut c, ec, row, options)
}

fn demo_field_f32_with_sigil(mut c ecs.Commands, parent ecs.Entity, label_text string, value f32, options Options) {
	row := demo_field(mut c, parent, label_text, ui.px(0))
	ec := feathers.number_input(mut c,
		sigil_color: tokens.text_input_x_axis
		label_text:  'X'
	)
		.insert(feathers.NumberInputValue.f32(value))
		.observe(ecs.observer(EchoF32{}))
	finish_number_input(mut c, ec, row, options)
}

fn demo_field_f64(mut c ecs.Commands, parent ecs.Entity, label_text string, value f64, options Options) {
	row := demo_field(mut c, parent, label_text, ui.px(0))
	ec := feathers.number_input(mut c)
		.insert(feathers.NumberInputValue.f64(value))
		.observe(ecs.observer(EchoF64{}))
	finish_number_input(mut c, ec, row, options)
}

fn demo_field_i32(mut c ecs.Commands, parent ecs.Entity, label_text string, value i32, options Options) {
	row := demo_field(mut c, parent, label_text, ui.px(0))
	ec := feathers.number_input(mut c)
		.insert(feathers.NumberInputValue.i32(value))
		.observe(ecs.observer(EchoI32{}))
	finish_number_input(mut c, ec, row, options)
}

// EchoF32 writes an `f32` value change back to the input.
struct EchoF32 {
mut:
	ev       ecs.On[ui_widgets.ValueChange[f32]]
	commands ecs.Commands
}

fn (mut o EchoF32) run() ! {
	o.commands.entity(o.ev.entity()).insert(feathers.NumberInputValue.f32(o.ev.event().value))
}

// EchoF64 writes an `f64` value change back to the input.
struct EchoF64 {
mut:
	ev       ecs.On[ui_widgets.ValueChange[f64]]
	commands ecs.Commands
}

fn (mut o EchoF64) run() ! {
	o.commands.entity(o.ev.entity()).insert(feathers.NumberInputValue.f64(o.ev.event().value))
}

// EchoI32 writes an `i32` value change back to the input.
struct EchoI32 {
mut:
	ev       ecs.On[ui_widgets.ValueChange[i32]]
	commands ecs.Commands
}

fn (mut o EchoI32) run() ! {
	o.commands.entity(o.ev.entity()).insert(feathers.NumberInputValue.i32(o.ev.event().value))
}
