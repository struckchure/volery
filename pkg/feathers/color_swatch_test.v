module feathers

import volery.pkg.app
import volery.pkg.color
import volery.pkg.feathers.palette
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.ui
import volery.pkg.ui_render.quads
import volery.pkg.ui_widgets
import volery.pkg.window

// Colour swatch tests (Bevy's Feathers has none).

fn color_swatch_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

fn test_color_swatch_spawns_alpha_pattern_and_foreground() {
	mut a := color_swatch_app()
	mut c := a.world_mut().commands()
	s := color_swatch(mut c).id()
	a.world_mut().flush_commands()
	w := a.world()
	assert w.get[FeathersColorSwatch](s) != none
	assert w.get[AlphaPattern](s) != none
	assert w.get[quads.MaterialNode](s)?.material == alpha_pattern_material
	n := w.get[ui.Node](s)?
	assert n.height == size_row_height
	assert n.min_width == size_row_height
	assert n.border_radius == RoundedCorners.all.to_border_radius(5)
	kids := w.children(s)
	assert kids.len == 1, 'no opaque foreground without opaque_color_percentage'
	assert w.get[ColorSwatchFg](kids[0]) != none
	assert w.get[ui.BackgroundColor](kids[0])?.color == palette.accent.with_alpha(0.5)
	fg := w.get[ui.Node](kids[0])?
	assert fg.position_type == .absolute
	assert fg.left == ui.px(0) && fg.right == ui.px(0)
}

fn test_color_swatch_opaque_part() {
	mut a := color_swatch_app()
	mut c := a.world_mut().commands()
	s := color_swatch(mut c, opaque_color_percentage: 30, corners: .none, border_radius: 2).id()
	a.world_mut().flush_commands()
	w := a.world()
	assert w.get[ui.Node](s)?.border_radius == RoundedCorners.none.to_border_radius(2)
	kids := w.children(s)
	assert kids.len == 2
	opaque := w.get[ui.Node](kids[1])?
	assert opaque.left == ui.percent(70)
	assert opaque.border_radius == RoundedCorners.right.to_border_radius(2)
	assert w.get[ColorSwatchFg](kids[1]) != none
	assert w.get[ui.ZIndex](kids[1])?.z == 1
	assert w.get[ui.BackgroundColor](kids[1])?.color == palette.accent
}

// `ColorSwatchValue` reaches the foreground (translucent) and the opaque
// part (alpha 1) in PostUpdate (Bevy's `update_swatch_color`).
fn test_color_swatch_value_updates_foreground() {
	mut a := color_swatch_app()
	mut c := a.world_mut().commands()
	translucent := color.srgba(1, 0, 0, 0.25)
	s := color_swatch(mut c, opaque_color_percentage: 50)
		.insert(ColorSwatchValue{translucent})
		.id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	kids := w.children(s)
	assert w.get[ui.BackgroundColor](kids[0])?.color == translucent
	assert w.get[ui.BackgroundColor](kids[1])?.color == color.srgba(1, 0, 0, 1)
	// A new value is copied again.
	mut w2 := a.world_mut()
	w2.insert(s, ColorSwatchValue{color.hsl(120, 1, 0.5)}) or { panic(err) }
	a.update()
	w3 := a.world()
	assert w3.get[ui.BackgroundColor](kids[0])?.color == color.hsl(120, 1, 0.5)
	assert w3.get[ui.BackgroundColor](kids[1])?.color == color.hsl(120, 1, 0.5)
}
