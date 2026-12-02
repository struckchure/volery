// feathers_gallery (Bevy's `examples/ui/widgets/feathers_gallery.rs`): shows
// off the various Feathers widgets.
//
// Changes from Bevy: the BSN scenes are built with Feathers' constructor
// functions and commands, and `Node { … }` patches of widgets are
// `feathers.patch_node`; the `on(...)` closures are observer structs. The
// closures that only log a message share one observer (`LogActivate`) that
// logs the entity's `DemoMessage`; the colour slider closures share one
// observer reading the slider's channel. `Months` rows are spawned from a
// list instead of mapped scenes. `ValueChange.source` is `entity`, and
// `palettes::tailwind` is `volery.pkg.color.palettes.tailwind`. Plane events
// are `ValueChange[math.Vec2T[f32]]` (the `math.Vec2` alias as a generic
// argument hits a compiler bug).
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.tailwind
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.feathers
import volery.pkg.feathers.palette as fpalette
import volery.pkg.feathers.tokens
import volery.pkg.image
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.ui_widgets
import volery.pkg.window

const gallery_log = vlog.target('feathers_gallery')

// DemoWidgetStates holds the state of various widgets shown in the demo.
struct DemoWidgetStates {
mut:
	rgb_color   color.Srgba
	hsl_color   color.Hsla
	okhsl_color color.Okhsla
	scalar_prop f32
	vec3_prop   math.Vec3
}

enum SwatchType {
	rgb
	hsl
	okhsl
}

struct HexColorInput {}

struct DemoDisabledButton {}

struct DemoDialogToggle {}

struct DemoScalarField {}

enum DemoVec3Field {
	x
	y
	z
}

// DemoMessage is the message `LogActivate` logs (Bevy's `info!` closures).
struct DemoMessage {
	msg string
}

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
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_plugins(feathers.FeathersPlugins{})
	a.insert_resource(feathers.UiTheme{feathers.create_dark_theme()})
	a.insert_resource(DemoWidgetStates{
		rgb_color:   tailwind.emerald_800.with_alpha(0.7)
		hsl_color:   tailwind.amber_800.to_hsla()
		okhsl_color: tailwind.amber_800.to_okhsla()
		scalar_prop: 7.0
		vec3_prop:   math.vec3(10.1, 7.124, 100.0)
	})
	a.add_systems(app.startup, ecs.system(Scene{}))
	a.add_systems(app.update, ecs.system(UpdateColors{}))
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
		align_items:     .start
		justify_content: .start
		display:         .flex
		flex_direction:  .row
		column_gap:      ui.px(8)
	})
		.insert(input_focus.TabGroup{})
		.insert(feathers.ThemeBackgroundColor{tokens.window_bg})
		.id()
	demo_column_1(mut c, root)
	demo_column_2(mut c, root)
	demo_column_3(mut c, root)
}

enum Months {
	jan
	feb
	mar
	apr
	may
	jun
	jul
	aug
	sep
	oct
	nov
	dec
}

const all_months = [Months.jan, .feb, .mar, .apr, .may, .jun, .jul, .aug, .sep, .oct, .nov, .dec]

fn (m Months) to_str() string {
	return match m {
		.jan { 'January' }
		.feb { 'February' }
		.mar { 'March' }
		.apr { 'April' }
		.may { 'May' }
		.jun { 'June' }
		.jul { 'July' }
		.aug { 'August' }
		.sep { 'September' }
		.oct { 'October' }
		.nov { 'November' }
		.dec { 'December' }
	}
}

// row spawns a flex row under `parent`.
fn row(mut c ecs.Commands, parent ecs.Entity, justify ui.JustifyContent, gap f32) ecs.Entity {
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		align_items:     .center
		justify_content: justify
		column_gap:      ui.px(gap)
	})
		.insert(ecs.ChildOf{parent})
		.id()
}

// column spawns one of the gallery's columns.
fn column(mut c ecs.Commands, parent ecs.Entity, width f32, min_width f32) ecs.Entity {
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .column
		align_items:     .stretch
		justify_content: .start
		padding:         ui.ui_rect_all(ui.px(8))
		row_gap:         ui.px(8)
		width:           ui.percent(width)
		min_width:       ui.px(min_width)
	})
		.insert(ecs.ChildOf{parent})
		.id()
}

fn grow(n ui.Node) ui.Node {
	return ui.Node{
		...n
		flex_grow: 1
	}
}

// demo_button spawns a growing button logging `message` when activated.
fn demo_button(mut c ecs.Commands, parent ecs.Entity, s string, props feathers.ButtonProps, message string) ecs.EntityCommands {
	return feathers.patch_node(feathers.button(mut c,
		caption: feathers.text_caption(s)
		variant: props.variant
		corners: props.corners
	), grow)
		.insert(ui.AccessibleLabel{s})
		.insert(DemoMessage{message})
		.insert(ecs.ChildOf{parent})
		.observe(ecs.observer(LogActivate{}))
}

// demo_menu_item spawns a menu item logging that it was clicked.
fn demo_menu_item(mut c ecs.Commands, parent ecs.Entity, n int) {
	feathers.menu_item(mut c, caption: feathers.text_caption('MenuItem ${n}'))
		.insert(DemoMessage{'Menu item ${n} clicked!'})
		.insert(ecs.ChildOf{parent})
		.observe(ecs.observer(LogActivate{}))
}

// lazy_popup is the lazily constructed menu popup.
fn lazy_popup(mut c ecs.Commands) ecs.EntityCommands {
	p := feathers.menu_popup(mut c)
		.insert(
		// Override popover placement to right-align the popup
		ui_widgets.Popover{
			positions:     [
				ui_widgets.PopoverPlacement{
					side:  .bottom
					align: .end
					gap:   2
				},
				ui_widgets.PopoverPlacement{
					side:  .top
					align: .end
					gap:   2
				},
			]
			window_margin: 10
		})
	demo_menu_item(mut c, p.id(), 4)
	demo_menu_item(mut c, p.id(), 5)
	demo_menu_item(mut c, p.id(), 6)
	return p
}

fn demo_column_1(mut c ecs.Commands, parent ecs.Entity) {
	col := column(mut c, parent, 30, 200)
	// Buttons and menus
	r1 := row(mut c, col, .start, 8)
	demo_button(mut c, r1, 'Normal', feathers.ButtonProps{}, 'Normal button clicked!').insert(input_focus.AutoFocus{})
	demo_button(mut c, r1, 'Disabled', feathers.ButtonProps{}, 'Disabled button clicked!')
		.insert(ui.InteractionDisabled{})
		.insert(DemoDisabledButton{})
	demo_button(mut c, r1, 'Primary', feathers.ButtonProps{ variant: .primary }, 'Primary button clicked!')
	m := feathers.menu(mut c).insert(ecs.ChildOf{r1}).id()
	feathers.patch_node(feathers.menu_button(mut c, caption: feathers.text_caption('Menu')),
		grow)
		.insert(ui.AccessibleLabel{'Menu Example'})
		.insert(ecs.ChildOf{m})
	mp := feathers.menu_popup(mut c).insert(ecs.ChildOf{m}).id()
	demo_menu_item(mut c, mp, 1)
	demo_menu_item(mut c, mp, 2)
	feathers.menu_divider(mut c).insert(ecs.ChildOf{mp})
	demo_menu_item(mut c, mp, 3)
	lm := feathers.lazy_menu(mut c, popup: lazy_popup).insert(ecs.ChildOf{r1}).id()
	feathers.patch_node(feathers.menu_tool_button(mut c, caption: feathers.text_caption('Θ')),
		grow)
		.insert(ui.AccessibleLabel{'Menu Example'})
		.insert(ecs.ChildOf{lm})
	// Selects
	feathers.patch_node(feathers.select_box(mut c,
		options: feathers.list_rows_from_strings(['One', 'Two', 'Three'], 0)
	), grow)
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(LogSelectIndex{}))
	feathers.patch_node(feathers.select_box(mut c,
		options:     fn (mut cc ecs.Commands, p ecs.Entity) {
			for month in all_months {
				r := feathers.list_row(mut cc).insert(month).insert(ecs.ChildOf{p})
				if month == Months.jan {
					r.insert(ui.Selected{})
				}
				feathers.caption(mut cc, month.to_str()).insert(ecs.ChildOf{r.id()})
			}
		}
		max_visible: 6
	), grow)
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(LogSelectMonth{}))
	// Button group
	r2 := row(mut c, col, .start, 1)
	demo_button(mut c, r2, 'Left', feathers.ButtonProps{ corners: .left }, 'Left button clicked!')
	demo_button(mut c, r2, 'Center', feathers.ButtonProps{ corners: .none }, 'Center button clicked!')
	demo_button(mut c, r2, 'Right', feathers.ButtonProps{ variant: .primary, corners: .right },
		'Right button clicked!')
	// Cursor override and quit
	r3 := row(mut c, col, .start, 8)
	feathers.patch_node(feathers.button(mut c, caption: feathers.text_caption('Toggle override')),
		grow)
		.insert(ecs.ChildOf{r3})
		.observe(ecs.observer(ToggleOverrideCursor{}))
	feathers.patch_node(feathers.button(mut c, caption: feathers.text_caption('Quit…')),
		grow)
		.insert(ecs.ChildOf{r3})
		.observe(ecs.observer(SpawnQuitDialog{}))
	// Dialog toggle
	r4 := row(mut c, col, .start, 8)
	feathers.label(mut c, 'Dialog:').insert(ecs.ChildOf{r4})
	feathers.toggle_switch(mut c)
		.insert(DemoDialogToggle{})
		.insert(ecs.ChildOf{r4})
		.observe(ecs.observer(ToggleDemoDialog{}))
	// Checkboxes
	feathers.checkbox(mut c, caption: feathers.text_caption('Checkbox'))
		.insert(ui.Checked{})
		.insert(ui.AccessibleLabel{'Checkbox Example'})
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(DemoCheckboxChange{}))
	feathers.checkbox(mut c, caption: feathers.text_caption('Fast Click Checkbox'))
		.insert(ui_widgets.ActivateOnPress{})
		.insert(ui.AccessibleLabel{'Fast Click Checkbox Example'})
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(FastCheckboxChange{}))
	feathers.checkbox(mut c, caption: feathers.text_caption('Disabled'))
		.insert(ui.InteractionDisabled{})
		.insert(ui.AccessibleLabel{'Disabled Checkbox Example'})
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(WarnDisabledCheckbox{}))
	feathers.checkbox(mut c, caption: feathers.text_caption('Checked+Disabled'))
		.insert(ui.InteractionDisabled{})
		.insert(ui.Checked{})
		.insert(ui.AccessibleLabel{'Disabled and Checked Checkbox Example'})
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(WarnDisabledCheckbox{}))
	// Radio buttons
	r5 := row(mut c, col, .start, 8)
	rg := c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		row_gap:        ui.px(4)
	})
		.insert(ui_widgets.RadioGroup{})
		.insert(ecs.ChildOf{r5})
		.observe(ecs.observer(ui_widgets.RadioSelfUpdate{}))
		.id()
	feathers.radio(mut c, caption: feathers.text_caption('One')).insert(ui.Checked{}).insert(ecs.ChildOf{rg})
	feathers.radio(mut c, caption: feathers.text_caption('Two')).insert(ecs.ChildOf{rg})
	feathers.radio(mut c, caption: feathers.text_caption('Fast Click')).insert(ui_widgets.ActivateOnPress{}).insert(ecs.ChildOf{rg})
	feathers.radio(mut c, caption: feathers.text_caption('Disabled')).insert(ui.InteractionDisabled{}).insert(ecs.ChildOf{rg})
	// Toggle switches and a disclosure toggle
	r6 := row(mut c, col, .start, 8)
	feathers.toggle_switch(mut c).insert(ecs.ChildOf{r6}).observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{}))
	feathers.toggle_switch(mut c)
		.insert(ui_widgets.ActivateOnPress{})
		.insert(ecs.ChildOf{r6})
		.observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{}))
	feathers.toggle_switch(mut c)
		.insert(ui.InteractionDisabled{})
		.insert(ecs.ChildOf{r6})
		.observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{}))
	feathers.toggle_switch(mut c)
		.insert(ui.InteractionDisabled{})
		.insert(ui.Checked{})
		.insert(ecs.ChildOf{r6})
		.observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{}))
	feathers.disclosure_toggle(mut c).insert(ecs.ChildOf{r6}).observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{}))
	// Slider
	feathers.slider(mut c, max: 100)
		.insert(ui_widgets.SliderValue{20})
		.insert(ui_widgets.SliderStep{10})
		.insert(ui_widgets.SliderPrecision{2})
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(ui_widgets.SliderSelfUpdate{}))
	// Srgba
	r7 := row(mut c, col, .space_between, 4)
	feathers.label(mut c, 'Srgba').insert(ecs.ChildOf{r7})
	feathers.flex_spacer(mut c).insert(ecs.ChildOf{r7})
	hc := feathers.patch_node(feathers.text_input_container(mut c), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow: 0
			padding:   ui.UiRect{
				left: ui.px(4)
			}
		}
	}).insert(ecs.ChildOf{r7}).id()
	feathers.text_input(mut c, visible_width: 10, max_characters: 9)
		.insert(feathers.InheritableFont{
			font:      feathers.fonts_mono
			font_size: text.FontSize.px(20) // Bevy's default `FontSize`
			weight:    text.font_weight_normal
		})
		.insert(HexColorInput{})
		.insert(ecs.ChildOf{hc})
		.observe(ecs.observer(HandleHexColorChange{}))
	feathers.color_swatch(mut c, opaque_color_percentage: 30)
		.insert(SwatchType.rgb)
		.insert(ecs.ChildOf{r7})
	feathers.color_plane(mut c, plane: .red_blue)
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(RedBluePlaneChange{}))
	demo_color_slider(mut c, col, .red, 'Red Channel')
	demo_color_slider(mut c, col, .green, 'Green Channel')
	demo_color_slider(mut c, col, .blue, 'Blue Channel')
	demo_color_slider(mut c, col, .alpha, 'Alpha Channel')
	// Hsl
	r8 := swatch_row(mut c, col, 'Hsl')
	feathers.color_swatch(mut c).insert(SwatchType.hsl).insert(ecs.ChildOf{r8})
	demo_color_slider(mut c, col, .hsl_hue, 'Hue Channel')
	demo_color_slider(mut c, col, .hsl_saturation, 'Saturation Channel')
	demo_color_slider(mut c, col, .hsl_lightness, 'Lightness Channel')
	// Okhsl
	r9 := swatch_row(mut c, col, 'Okhsl')
	feathers.color_swatch(mut c).insert(SwatchType.okhsl).insert(ecs.ChildOf{r9})
	feathers.color_plane(mut c, plane: .okhsl_hue_lightness)
		.insert(ecs.ChildOf{col})
		.observe(ecs.observer(OkhslPlaneChange{}))
	demo_color_slider(mut c, col, .okhsl_hue, 'Okhsl Hue Channel')
	demo_color_slider(mut c, col, .okhsl_saturation, 'Okhsl Saturation Channel')
	demo_color_slider(mut c, col, .okhsl_lightness, 'Okhsl Lightness Channel')
}

fn swatch_row(mut c ecs.Commands, parent ecs.Entity, s string) ecs.Entity {
	r := c.spawn(ui.Node{
		display:         .flex
		align_items:     .center
		flex_direction:  .row
		justify_content: .space_between
	})
		.insert(ecs.ChildOf{parent})
		.id()
	feathers.label(mut c, s).insert(ecs.ChildOf{r})
	return r
}

fn demo_color_slider(mut c ecs.Commands, parent ecs.Entity, channel feathers.ColorChannel, accessible string) {
	feathers.color_slider(mut c, value: 0.5, channel: channel)
		.insert(ui.AccessibleLabel{accessible})
		.insert(ecs.ChildOf{parent})
		.observe(ecs.observer(DemoColorSliderChange{}))
}

fn tool_button_text(mut c ecs.Commands, parent ecs.Entity, s string, variant feathers.ButtonVariant) {
	feathers.tool_button(mut c, variant: variant, caption: feathers.text_caption(s)).insert(ecs.ChildOf{parent})
}

fn number_grow(ec ecs.EntityCommands, max_width ?ui.Val) ecs.EntityCommands {
	return feathers.patch_node(ec, fn [max_width] (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow: 1
			max_width: max_width or { n.max_width }
		}
	})
}

fn vec3_row(mut c ecs.Commands, parent ecs.Entity) ecs.Entity {
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		column_gap:      ui.px(6)
		align_items:     .center
		justify_content: .space_between
	})
		.insert(ecs.ChildOf{parent})
		.id()
}

fn demo_column_2(mut c ecs.Commands, parent ecs.Entity) {
	col := column(mut c, parent, 30, 200)
	p := feathers.pane(mut c).insert(ecs.ChildOf{col}).id()
	ph := feathers.pane_header(mut c).insert(ecs.ChildOf{p}).id()
	tool_button_text(mut c, ph, 'Θ', .primary)
	feathers.pane_header_divider(mut c).insert(ecs.ChildOf{ph})
	tool_button_text(mut c, ph, '¼', .plain)
	tool_button_text(mut c, ph, '½', .plain)
	tool_button_text(mut c, ph, '¾', .plain)
	feathers.pane_header_divider(mut c).insert(ecs.ChildOf{ph})
	feathers.tool_button(mut c,
		variant: .plain
		caption: feathers.icon_caption(feathers.icons_chevron_down)
	).insert(ecs.ChildOf{ph})
	feathers.flex_spacer(mut c).insert(ecs.ChildOf{ph})
	feathers.tool_button(mut c, variant: .plain, caption: feathers.icon_caption(feathers.icons_x)).insert(ecs.ChildOf{ph})
	pb := feathers.pane_body(mut c).insert(ecs.ChildOf{p}).id()
	feathers.label_dim(mut c, 'A standard editor pane').insert(ecs.ChildOf{pb})
	sp := feathers.subpane(mut c).insert(ecs.ChildOf{pb}).id()
	sh := feathers.subpane_header(mut c).insert(ecs.ChildOf{sp}).id()
	feathers.caption(mut c, 'Left').insert(ecs.ChildOf{sh})
	feathers.caption(mut c, 'Center').insert(ecs.ChildOf{sh})
	feathers.caption(mut c, 'Right').insert(ecs.ChildOf{sh})
	sb := feathers.subpane_body(mut c).insert(ecs.ChildOf{sp}).id()
	feathers.label_dim(mut c, 'A standard sub-pane').insert(ecs.ChildOf{sb})
	g := feathers.group(mut c).insert(ecs.ChildOf{sb}).id()
	gh := feathers.group_header(mut c).insert(ecs.ChildOf{g}).id()
	feathers.caption(mut c, 'Group').insert(ecs.ChildOf{gh})
	gb := feathers.group_body(mut c).insert(ecs.ChildOf{g}).id()
	feathers.label(mut c, 'A standard group').insert(ecs.ChildOf{gb})
	feathers.label_small(mut c, 'Scalar property').insert(ecs.ChildOf{gb})
	number_grow(feathers.number_input(mut c), ui.px(100))
		.insert(DemoScalarField{})
		.insert(feathers.NumberInputPrecision{2})
		.insert(feathers.HardLimit.f32(0, 100))
		.insert(ecs.ChildOf{gb})
		.observe(ecs.observer(ScalarFieldChange{}))
	feathers.label_small(mut c, 'Scalar property (copy)').insert(ecs.ChildOf{gb})
	number_grow(feathers.number_input(mut c), ui.px(100))
		.insert(DemoScalarField{})
		.insert(feathers.NumberInputPrecision{4})
		.insert(ecs.ChildOf{gb})
		.observe(ecs.observer(ScalarFieldChange{}))
	feathers.label_small(mut c, 'Vec3 property').insert(ecs.ChildOf{gb})
	v3 := vec3_row(mut c, gb)
	number_grow(feathers.number_input(mut c, sigil_color: tokens.text_input_x_axis, label_text: 'X'),
		none)
		.insert(feathers.NumberInputPrecision{2})
		.insert(DemoVec3Field.x)
		.insert(ui.border_color_all(fpalette.x_axis))
		.insert(ecs.ChildOf{v3})
		.observe(ecs.observer(Vec3FieldChange{}))
	number_grow(feathers.number_input(mut c, sigil_color: tokens.text_input_y_axis, label_text: 'Y'),
		none)
		.insert(feathers.NumberInputPrecision{2})
		.insert(DemoVec3Field.y)
		.insert(ecs.ChildOf{v3})
		.observe(ecs.observer(Vec3FieldChange{}))
	number_grow(feathers.number_input(mut c, sigil_color: tokens.text_input_z_axis, label_text: 'Z'),
		none)
		.insert(feathers.NumberInputPrecision{2})
		.insert(DemoVec3Field.z)
		.insert(ecs.ChildOf{v3})
		.observe(ecs.observer(Vec3FieldChange{}))
	feathers.label_small(mut c, 'Color property').insert(ecs.ChildOf{gb})
	cp := vec3_row(mut c, gb)
	axes := [tokens.text_input_x_axis, tokens.text_input_y_axis, tokens.text_input_z_axis,
		tokens.text_input_w_axis]
	for i, name in ['R', 'G', 'B', 'A'] {
		ec := number_grow(feathers.number_input(mut c, sigil_color: axes[i], label_text: name),
			none)
			.insert(ui.InteractionDisabled{})
			.insert(feathers.NumberInputPrecision{2})
			.insert(feathers.HardLimit{feathers.NumberInputRange.f32(0, 1)})
			.insert(ecs.ChildOf{cp})
		if i == 0 {
			ec.insert(ui.border_color_all(fpalette.x_axis))
		}
	}
	// List
	lsp := feathers.subpane(mut c).insert(ecs.ChildOf{col}).id()
	lsh := feathers.subpane_header(mut c).insert(ecs.ChildOf{lsp}).id()
	feathers.caption(mut c, 'List').insert(ecs.ChildOf{lsh})
	lsb := feathers.subpane_body(mut c).insert(ecs.ChildOf{lsp}).id()
	feathers.patch_node(feathers.list_view(mut c, rows: list_rows), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			max_height: ui.px(130)
		}
	})
		.insert(ecs.ChildOf{lsb})
		.observe(ecs.observer(ui_widgets.ListboxUpdateSelection{}))
}

fn list_rows(mut c ecs.Commands, parent ecs.Entity) {
	names := ['First World', 'Second Nature', 'Third Degree', 'Fourth Wall', 'Fifth Column',
		'Sixth Sense', 'Seventh Heaven', 'Eighth Wonder', 'Ninth Inning', 'Tenth Amendment',
		'Eleventh Hour', 'Twelfth Night']
	for i, name in names {
		r := feathers.list_row(mut c).insert(ecs.ChildOf{parent})
		if i == 1 {
			r.insert(ui.Selected{})
		} else if i == 3 {
			r.insert(ui.InteractionDisabled{})
		}
		feathers.caption(mut c, name).insert(ecs.ChildOf{r.id()})
	}
}

fn demo_column_3(mut c ecs.Commands, parent ecs.Entity) {
	col := column(mut c, parent, 15, 100)
	for item in [ColorInputDemo{'Armor Tint', tailwind.amber_600},
		ColorInputDemo{'Skin Color', tailwind.blue_800}] {
		r := swatch_row(mut c, col, item.label)
		feathers.color_input(mut c)
			.insert(feathers.ColorInputValue{color.Color(item.value)})
			.insert(ecs.ChildOf{r})
			.observe(ecs.observer(feathers.ColorInputSelfUpdate{}))
	}
}

struct ColorInputDemo {
	label string
	value color.Srgba
}

// Observers (Bevy's `on(...)` closures).

struct MessageItem {
	message &DemoMessage
}

// LogActivate logs the activated entity's `DemoMessage`.
struct LogActivate {
mut:
	ev ecs.On[ui_widgets.Activate]
	q  ecs.Query[MessageItem]
}

fn (mut o LogActivate) run() ! {
	it := o.q.get(o.ev.entity()) or { return }
	gallery_log.info(it.message.msg)
}

struct OptionIndexItem {
	option &feathers.OptionIndex
}

struct LogSelectIndex {
mut:
	ev        ecs.On[ui_widgets.ValueChange[ecs.Entity]]
	q_options ecs.Query[OptionIndexItem]
}

fn (mut o LogSelectIndex) run() ! {
	option := o.q_options.get(o.ev.event().value) or {
		gallery_log.info('Select changed, not sure')
		return
	}
	gallery_log.info('Select changed to index ${option.option.index}')
}

struct MonthItem {
	month &Months
}

fn month_of(m &Months) Months {
	return *m
}

struct LogSelectMonth {
mut:
	ev       ecs.On[ui_widgets.ValueChange[ecs.Entity]]
	q_months ecs.Query[MonthItem]
}

fn (mut o LogSelectMonth) run() ! {
	it := o.q_months.get(o.ev.event().value) or { return }
	gallery_log.info('Select changed to ${month_of(it.month)}')
}

struct ToggleOverrideCursor {
mut:
	ev  ecs.On[ui_widgets.Activate]
	ovr ecs.ResMut[picking.OverrideCursor]
}

fn (mut o ToggleOverrideCursor) run() ! {
	mut ovr := o.ovr.get_mut()
	if ovr.cursor != none {
		ovr.cursor = none
	} else {
		ovr.cursor = picking.EntityCursor{
			cursor: window.CursorIcon(window.SystemCursorIcon.wait)
		}
	}
	gallery_log.info('Override cursor button clicked!')
}

struct DisabledButtonItem {
	entity ecs.Entity
	_      ecs.With[DemoDisabledButton]
}

struct DemoCheckboxChange {
mut:
	ev       ecs.On[ui_widgets.ValueChange[bool]]
	query    ecs.Query[DisabledButtonItem]
	commands ecs.Commands
}

fn (mut o DemoCheckboxChange) run() ! {
	gallery_log.info('Checkbox clicked!')
	change := o.ev.event()
	b := o.query.single() or { return }
	if change.value {
		o.commands.entity(b.entity).insert(ui.InteractionDisabled{})
		o.commands.entity(change.entity).insert(ui.Checked{})
	} else {
		o.commands.entity(b.entity).remove[ui.InteractionDisabled]()
		o.commands.entity(change.entity).remove[ui.Checked]()
	}
}

struct FastCheckboxChange {
mut:
	ev       ecs.On[ui_widgets.ValueChange[bool]]
	commands ecs.Commands
}

fn (mut o FastCheckboxChange) run() ! {
	gallery_log.info('Checkbox clicked!')
	change := o.ev.event()
	if change.value {
		o.commands.entity(change.entity).insert(ui.Checked{})
	} else {
		o.commands.entity(change.entity).remove[ui.Checked]()
	}
}

struct WarnDisabledCheckbox {
mut:
	ev ecs.On[ui_widgets.ValueChange[bool]]
}

fn (mut o WarnDisabledCheckbox) run() ! {
	gallery_log.warn('Disabled checkbox clicked!')
}

struct RedBluePlaneChange {
mut:
	ev    ecs.On[ui_widgets.ValueChange[math.Vec2T[f32]]]
	color ecs.ResMut[DemoWidgetStates]
}

fn (mut o RedBluePlaneChange) run() ! {
	v := o.ev.event().value
	mut st := o.color.get_mut()
	st.rgb_color.red = v.x
	st.rgb_color.blue = v.y
}

struct OkhslPlaneChange {
mut:
	ev    ecs.On[ui_widgets.ValueChange[math.Vec2T[f32]]]
	color ecs.ResMut[DemoWidgetStates]
}

fn (mut o OkhslPlaneChange) run() ! {
	v := o.ev.event().value
	mut st := o.color.get_mut()
	st.okhsl_color.hue = v.x * 360.0
	st.okhsl_color.lightness = 1.0 - v.y
}

struct ColorSliderItem {
	slider &feathers.ColorSlider
}

fn slider_channel(s &feathers.ColorSlider) feathers.ColorChannel {
	return s.channel
}

// DemoColorSliderChange writes a colour slider's value to its channel of
// the demo colours (Bevy's per-slider closures).
struct DemoColorSliderChange {
mut:
	ev       ecs.On[ui_widgets.ValueChange[f32]]
	q_slider ecs.Query[ColorSliderItem]
	color    ecs.ResMut[DemoWidgetStates]
}

fn (mut o DemoColorSliderChange) run() ! {
	change := o.ev.event()
	it := o.q_slider.get(change.entity) or { return }
	mut st := o.color.get_mut()
	v := change.value
	match slider_channel(it.slider) {
		.red { st.rgb_color.red = v }
		.green { st.rgb_color.green = v }
		.blue { st.rgb_color.blue = v }
		.alpha { st.rgb_color.alpha = v }
		.hsl_hue { st.hsl_color.hue = v }
		.hsl_saturation { st.hsl_color.saturation = v }
		.hsl_lightness { st.hsl_color.lightness = v }
		.okhsl_hue { st.okhsl_color.hue = v }
		.okhsl_saturation { st.okhsl_color.saturation = v }
		.okhsl_lightness { st.okhsl_color.lightness = v }
	}
}

struct ScalarFieldChange {
mut:
	ev     ecs.On[ui_widgets.ValueChange[f32]]
	states ecs.ResMut[DemoWidgetStates]
}

fn (mut o ScalarFieldChange) run() ! {
	o.states.get_mut().scalar_prop = o.ev.event().value
}

struct Vec3FieldItem {
	axis &DemoVec3Field
}

fn axis_of(a &DemoVec3Field) DemoVec3Field {
	return *a
}

struct Vec3FieldChange {
mut:
	ev     ecs.On[ui_widgets.ValueChange[f32]]
	q_axis ecs.Query[Vec3FieldItem]
	states ecs.ResMut[DemoWidgetStates]
}

fn (mut o Vec3FieldChange) run() ! {
	change := o.ev.event()
	it := o.q_axis.get(change.entity) or { return }
	mut st := o.states.get_mut()
	match axis_of(it.axis) {
		.x { st.vec3_prop.x = change.value }
		.y { st.vec3_prop.y = change.value }
		.z { st.vec3_prop.z = change.value }
	}
}

struct SliderUpdateItem {
	entity ecs.Entity
	slider &feathers.ColorSlider
mut:
	base ecs.Mut[feathers.SliderBaseColor]
}

struct SwatchUpdateItem {
	entity      ecs.Entity
	swatch_type &SwatchType
	_           ecs.With[feathers.FeathersColorSwatch]
}

fn swatch_type_of(t &SwatchType) SwatchType {
	return *t
}

struct PlaneUpdateItem {
	plane_type &feathers.FeathersColorPlane
mut:
	plane_value ecs.Mut[feathers.ColorPlaneValue]
}

fn plane_type_of(p &feathers.FeathersColorPlane) feathers.FeathersColorPlane {
	return *p
}

struct HexInputItem {
	entity ecs.Entity
	_      ecs.With[HexColorInput]
mut:
	editable_text ecs.Mut[text.EditableText]
}

struct ScalarInputItem {
	entity ecs.Entity
	_      ecs.With[DemoScalarField]
}

struct Vec3InputItem {
	entity ecs.Entity
	axis   &DemoVec3Field
}

// UpdateColors copies the demo state to the widgets when it changed (Bevy's
// `update_colors`).
struct UpdateColors {
	states ecs.Res[DemoWidgetStates]
	focus  ecs.Res[input_focus.InputFocus]
mut:
	sliders        ecs.Query[SliderUpdateItem]
	swatches       ecs.Query[SwatchUpdateItem]
	color_planes   ecs.Query[PlaneUpdateItem]
	q_text_input   ecs.Single[HexInputItem]
	q_scalar_input ecs.Query[ScalarInputItem]
	q_vec3_input   ecs.Query[Vec3InputItem]
	commands       ecs.Commands
}

// slider_state returns a colour slider's base colour and value.
fn slider_state(st &DemoWidgetStates, channel feathers.ColorChannel) (color.Color, f32) {
	match channel {
		.red { return color.Color(st.rgb_color), st.rgb_color.red }
		.green { return color.Color(st.rgb_color), st.rgb_color.green }
		.blue { return color.Color(st.rgb_color), st.rgb_color.blue }
		.hsl_hue { return color.Color(st.hsl_color), st.hsl_color.hue }
		.hsl_saturation { return color.Color(st.hsl_color), st.hsl_color.saturation }
		.hsl_lightness { return color.Color(st.hsl_color), st.hsl_color.lightness }
		.okhsl_hue { return color.Color(st.okhsl_color), st.okhsl_color.hue }
		.okhsl_saturation { return color.Color(st.okhsl_color), st.okhsl_color.saturation }
		.okhsl_lightness { return color.Color(st.okhsl_color), st.okhsl_color.lightness }
		.alpha { return color.Color(st.rgb_color), st.rgb_color.alpha }
	}
}

fn focused(f &input_focus.InputFocus) ?ecs.Entity {
	return f.get()
}

fn (mut s UpdateColors) run() ! {
	if !s.states.is_changed() {
		return
	}
	st := s.states.get()
	rgb := color.Color(st.rgb_color)
	hsl := color.Color(st.hsl_color)
	okhsl := color.Color(st.okhsl_color)
	for mut it in s.sliders.iter_mut() {
		base, value := slider_state(st, slider_channel(it.slider))
		mut bc := it.base.get_mut()
		bc.color = base
		s.commands.entity(it.entity).insert(ui_widgets.SliderValue{value})
	}
	for it in s.swatches.iter() {
		s.commands.entity(it.entity).insert(feathers.ColorSwatchValue{
			color: match swatch_type_of(it.swatch_type) {
				.rgb { rgb }
				.hsl { hsl }
				.okhsl { okhsl }
			}
		})
	}
	for mut it in s.color_planes.iter_mut() {
		mut pv := it.plane_value.get_mut()
		match plane_type_of(it.plane_type) {
			.okhsl_hue_lightness {
				pv.value = math.vec3(st.okhsl_color.hue / 360.0, st.okhsl_color.lightness,
					st.okhsl_color.saturation)
			}
			.okhsl_hue_saturation {
				pv.value = math.vec3(st.okhsl_color.hue / 360.0, st.okhsl_color.saturation,
					st.okhsl_color.lightness)
			}
			.hue_lightness {
				pv.value = math.vec3(st.hsl_color.hue / 360.0, st.hsl_color.lightness,
					st.hsl_color.saturation)
			}
			.hue_saturation {
				pv.value = math.vec3(st.hsl_color.hue / 360.0, st.hsl_color.saturation,
					st.hsl_color.lightness)
			}
			.red_blue {
				pv.value = math.vec3(st.rgb_color.red, st.rgb_color.blue, st.rgb_color.green)
			}
			.green_blue {
				pv.value = math.vec3(st.rgb_color.green, st.rgb_color.blue, st.rgb_color.red)
			}
			.red_green {
				pv.value = math.vec3(st.rgb_color.red, st.rgb_color.green, st.rgb_color.blue)
			}
		}
	}
	// Only update the hex input field when it's not focused, otherwise it
	// interferes with typing.
	mut hex := s.q_text_input.get()
	mut hex_focused := false
	if fe := focused(s.focus.get()) {
		hex_focused = fe == hex.entity
	}
	if !hex_focused {
		mut et := hex.editable_text.get_mut()
		et.queue_edit(text.TextEdit.new(.select_all, false))
		et.queue_edit(text.TextEdit.insert(st.rgb_color.to_hex()))
	}
	for it in s.q_scalar_input.iter() {
		s.commands.entity(it.entity).insert(feathers.NumberInputValue.f32(st.scalar_prop))
	}
	for it in s.q_vec3_input.iter() {
		new_value := match axis_of(it.axis) {
			.x { st.vec3_prop.x }
			.y { st.vec3_prop.y }
			.z { st.vec3_prop.z }
		}
		s.commands.entity(it.entity).insert(feathers.NumberInputValue.f32(new_value))
	}
}

struct HexTextItem {
	editable_text &text.EditableText
	_             ecs.With[HexColorInput]
}

// HandleHexColorChange parses the hex input after each edit (Bevy's
// `handle_hex_color_change`).
struct HandleHexColorChange {
mut:
	ev           ecs.On[text.TextEditChange]
	q_text_input ecs.Single[HexTextItem]
	colors       ecs.ResMut[DemoWidgetStates]
}

fn (mut o HandleHexColorChange) run() ! {
	it := o.q_text_input.get()
	c := color.srgba_hex(it.editable_text.value()) or { return }
	if c != o.colors.get().rgb_color {
		o.colors.get_mut().rgb_color = c
	}
}

// SpawnQuitDialog spawns the quit dialog under the activated button (Bevy's
// `spawn_quit_dialog`).
struct SpawnQuitDialog {
mut:
	ev       ecs.On[ui_widgets.Activate]
	commands ecs.Commands
}

fn (mut o SpawnQuitDialog) run() ! {
	feathers.dialog(mut o.commands,
		width:    ui.px(320)
		contents: fn (mut c ecs.Commands, parent ecs.Entity) {
			h := feathers.dialog_header(mut c).insert(ecs.ChildOf{parent}).id()
			feathers.caption(mut c, 'Quit Feathers Gallery').insert(ecs.ChildOf{h})
			feathers.dialog_close(mut c).insert(ecs.ChildOf{h})
			b := feathers.dialog_body(mut c).insert(ecs.ChildOf{parent}).id()
			feathers.caption(mut c, 'Are you really sure you want to quit? I mean, really, really sure?').insert(ecs.ChildOf{b})
			f := feathers.dialog_footer(mut c).insert(ecs.ChildOf{parent}).id()
			feathers.button(mut c, caption: feathers.text_caption('Cancel'))
				.insert(ui.AccessibleLabel{'Cancel'})
				.insert(ecs.ChildOf{f})
				.observe(ecs.observer(RequestCloseOnActivate{}))
			feathers.button(mut c,
				caption: feathers.text_caption('Exit Application')
				variant: .primary
			)
				.insert(ui.AccessibleLabel{'Exit Application'})
				.insert(ecs.ChildOf{f})
				.observe(ecs.observer(ExitOnActivate{}))
		}
	)
		.insert(ecs.ChildOf{o.ev.entity()})
		.observe(ecs.observer(DespawnOnClose{}))
}

struct RequestCloseOnActivate {
mut:
	ev       ecs.On[ui_widgets.Activate]
	commands ecs.Commands
}

fn (mut o RequestCloseOnActivate) run() ! {
	o.commands.trigger(ui_widgets.RequestClose{o.ev.entity()})
}

struct ExitOnActivate {
mut:
	ev   ecs.On[ui_widgets.Activate]
	exit ecs.MessageWriter[app.AppExit]
}

fn (mut o ExitOnActivate) run() ! {
	o.exit.write(app.AppExit.success())
}

struct DespawnOnClose {
mut:
	ev       ecs.On[ui_widgets.RequestClose]
	commands ecs.Commands
}

fn (mut o DespawnOnClose) run() ! {
	o.commands.entity(o.ev.entity()).despawn()
}

struct FloatingDialogItem {
	entity ecs.Entity
	_      ecs.With[feathers.FeathersFloatingDialog]
}

// ToggleDemoDialog shows or hides the floating demo dialog (Bevy's
// `toggle_demo_dialog`).
struct ToggleDemoDialog {
mut:
	ev       ecs.On[ui_widgets.ValueChange[bool]]
	commands ecs.Commands
	dialogs  ecs.Query[FloatingDialogItem]
}

fn (mut o ToggleDemoDialog) run() ! {
	change := o.ev.event()
	toggle := change.entity
	if change.value {
		o.commands.entity(toggle).insert(ui.Checked{})
		// Spawn at the root rather than as a child of the toggle, so clicks on
		// the dialog don't bubble up to the toggle switch.
		feathers.floating_dialog(mut o.commands,
			title:    'Hello'
			width:    ui.px(280)
			contents: feathers.text_caption('Close this dialog to unset the toggle.')
		)
			.observe(
			// The dialog despawns itself on close; this just clears the toggle.
			ecs.observer(ClearDialogToggle{}))
	} else {
		o.commands.entity(toggle).remove[ui.Checked]()
		for d in o.dialogs.iter() {
			o.commands.entity(d.entity).despawn()
		}
	}
}

struct DialogToggleItem {
	entity ecs.Entity
	_      ecs.With[DemoDialogToggle]
}

struct ClearDialogToggle {
mut:
	ev       ecs.On[ui_widgets.RequestClose]
	commands ecs.Commands
	toggles  ecs.Query[DialogToggleItem]
}

fn (mut o ClearDialogToggle) run() ! {
	for t in o.toggles.iter() {
		o.commands.entity(t.entity).remove[ui.Checked]()
	}
}
