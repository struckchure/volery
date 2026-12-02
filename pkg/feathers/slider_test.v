module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Slider tests (Bevy's Feathers has none).

fn slider_app() &app.App {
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

// slider_stops returns the slider's gradient stops.
fn slider_stops(w &ecs.World, s ecs.Entity) []ui.ColorStop {
	g := w.get[ui.BackgroundGradient](s) or { return [] }
	if g.gradients.len != 1 {
		return []
	}
	first := g.gradients[0]
	if first is ui.LinearGradient {
		return first.stops
	}
	return []
}

fn slider_near(x f32, y f32) bool {
	d := x - y
	return d < 0.001 && d > -0.001
}

// slider_label returns the slider's value text.
fn slider_label(w &ecs.World, s ecs.Entity) string {
	tc := w.children(s)[0]
	return w.get[ui.Text](w.children(tc)[0]) or { return '' }.text
}

// spawn_gallery_slider spawns the gallery's slider: `@FeathersSlider { @max:
// 100.0 } SliderValue(20.0) SliderStep(10.) SliderPrecision(2)
// on(slider_self_update)`.
fn spawn_gallery_slider(mut a app.App) ecs.Entity {
	mut c := a.world_mut().commands()
	s := slider(mut c, max: 100)
		.insert(ui_widgets.SliderValue{20})
		.insert(ui_widgets.SliderStep{10})
		.insert(ui_widgets.SliderPrecision{2})
		.observe(ecs.observer(ui_widgets.SliderSelfUpdate{}))
		.id()
	a.world_mut().flush_commands()
	a.update()
	return s
}

fn test_slider_spawns_with_value_text() {
	mut a := slider_app()
	mut c := a.world_mut().commands()
	s := slider(mut c, min: 0, max: 1).id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	assert w.get[FeathersSlider](s) != none
	sl := w.get[ui_widgets.Slider](s)?
	assert sl.track_click == .drag
	assert sl.orientation == .horizontal
	assert w.get[ui_widgets.SliderValue](s)?.value == 0
	assert w.get[ui_widgets.SliderRange](s)?.end() == 1
	assert w.get[input_focus.TabIndex](s) != none
	cur := w.get[picking.EntityCursor](s)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.ew_resize))
	tc := w.children(s)[0]
	assert w.get[InheritableFont](tc)?.font == fonts_mono
	label_ent := w.children(tc)[0]
	assert w.get[SliderValueText](label_ent) != none
	assert w.get[text.TextLayout](label_ent)?.linebreak == .no_wrap
	assert w.get[text.TextFont](label_ent)?.font_size == size_small_font
	assert w.get[text.TextColor](label_ent)?.color == palette.white
	assert slider_label(w, s) == '0'
	// The bar is empty, in the theme's colours.
	stops := slider_stops(w, s)
	assert stops.len == 4
	assert stops[1].point == ui.percent(0)
	assert stops[2].point == ui.percent(0)
	assert stops[0].color == palette.accent
	assert stops[3].color == palette.gray_2
}

fn test_slider_props_value() {
	mut a := slider_app()
	mut c := a.world_mut().commands()
	s := slider(mut c, min: 10, max: 20, value: 15).id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	assert w.get[ui_widgets.SliderValue](s)?.value == 15
	assert slider_stops(w, s)[1].point == ui.percent(50)
	assert slider_label(w, s) == '15'
}

fn test_slider_value_moves_bar_and_text() {
	mut a := slider_app()
	s := spawn_gallery_slider(mut a)
	mut w := a.world_mut()
	stops := slider_stops(w, s)
	assert stops[1].point == ui.percent(20)
	assert stops[2].point == ui.percent(20)
	assert slider_label(w, s) == '20.00'
	// A value change goes through the self-update observer.
	w.trigger(ui_widgets.SetSliderValue{
		entity: s
		change: ui_widgets.SliderValueChange{
			kind:  .relative_step
			value: 1
		}
	})
	a.update()
	assert w.get[ui_widgets.SliderValue](s)?.value == 30
	assert slider_near(slider_stops(w, s)[1].point.value, 30)
	assert slider_label(w, s) == '30.00'
	// Values outside the range clamp the bar.
	w.insert(s, ui_widgets.SliderValue{150})!
	a.update()
	assert slider_stops(w, s)[2].point == ui.percent(100)
}

fn test_slider_styles_follow_state() {
	mut a := slider_app()
	s := spawn_gallery_slider(mut a)
	mut w := a.world_mut()
	w.insert(s, picking.Hovered{true})!
	a.update()
	mut stops := slider_stops(w, s)
	assert stops[0].color == palette.accent.lighter(0.05)
	assert stops[3].color == palette.gray_2.lighter(0.05)
	w.insert(s, ui.Pressed{})!
	a.update()
	stops = slider_stops(w, s)
	assert stops[3].color == palette.gray_2.lighter(0.1)
	w.remove[ui.Pressed](s)!
	a.update()
	assert slider_stops(w, s)[3].color == palette.gray_2.lighter(0.05)
	w.insert(s, ui.InteractionDisabled{})!
	a.update()
	assert w.get[InheritableThemeTextColor](s)?.token == tokens.slider_text_disabled
	cur := w.get[picking.EntityCursor](s)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.not_allowed))
	assert slider_stops(w, s)[3].color == palette.gray_2
	w.remove[ui.InteractionDisabled](s)!
	a.update()
	assert w.get[InheritableThemeTextColor](s)?.token == tokens.slider_text
}

fn test_slider_restyles_on_theme_change() {
	mut a := slider_app()
	s := spawn_gallery_slider(mut a)
	mut t := create_dark_theme()
	t.semantic_base[tokens.semantic_fill_field_default.name] = palette.white
	a.insert_resource(UiTheme{t})
	a.update()
	assert slider_stops(a.world(), s)[3].color == palette.white
}

fn test_format_slider_value() {
	assert format_slider_value(20, 2) == '20.00'
	assert format_slider_value(3, 0) == '3'
	assert format_slider_value(0.5, 0) == '0.5'
	assert format_slider_value(1.25, 1) == '1.25'
	assert format_slider_value(1.5, 2) == '1.50'
	assert format_slider_value(-2, 1) == '-2.0'
}
