module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Colour input tests (Bevy's Feathers has none): the button, the lazy popup,
// syncing the value to the controls, the controls' changes and the recent
// colours.

fn color_input_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	// Menus focus their items once visibility has propagated.
	a.add_plugins(camera.VisibilityPlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	a.init_resource[ColorInputChanges]()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

struct ColorInputChanges {
mut:
	values []color.Color
	finals []bool
}

struct RecordColorInputChange {
mut:
	ev      ecs.On[ui_widgets.ValueChange[color.Color]]
	changes ecs.ResMut[ColorInputChanges]
}

fn (mut o RecordColorInputChange) run() ! {
	o.changes.get_mut().values << o.ev.event().value
	o.changes.get_mut().finals << o.ev.event().is_final
}

struct ColorInputParts {
	root   ecs.Entity
	button ecs.Entity
	swatch ecs.Entity
}

fn spawn_color_input(mut a app.App, value color.Color) ColorInputParts {
	mut c := a.world_mut().commands()
	root := color_input(mut c, opaque_color_percentage: 30)
		.insert(ColorInputValue{value})
		.observe(ecs.observer(RecordColorInputChange{}))
		.id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	button := w.children(root)[0]
	return ColorInputParts{root, button, w.children(button)[0]}
}

fn color_input_changes(a &app.App) ColorInputChanges {
	return *a.world().resource[ColorInputChanges]()
}

// open_popup activates the button and returns the popup's references.
fn open_popup(mut a app.App, p ColorInputParts) PopupEntityRefs {
	mut w := a.world_mut()
	w.trigger(ui_widgets.Activate{p.button})
	a.update()
	return popup_refs(a.world(), p.root) or { panic('no popup') }
}

fn popup_refs(w &ecs.World, root ecs.Entity) ?PopupEntityRefs {
	for child in w.children(root) {
		if r := w.get[PopupEntityRefs](child) {
			return *r
		}
	}
	return none
}

fn ci_display(w &ecs.World, e ecs.Entity) ui.Display {
	n := w.get[ui.Node](e) or { panic('no node') }
	return n.display
}

fn ci_variant(w &ecs.World, e ecs.Entity) ButtonVariant {
	v := w.get[ButtonVariant](e) or { panic('no variant') }
	return *v
}

fn ci_slider(w &ecs.World, e ecs.Entity) f32 {
	return w.get[ui_widgets.SliderValue](e) or { panic('no slider value') }.value
}

fn ci_number(w &ecs.World, e ecs.Entity) f32 {
	return w.get[NumberInputValue](e) or { panic('no number value') }.as_f32()
}

fn ci_near(a f32, b f32) bool {
	d := a - b
	return d < 1e-4 && d > -1e-4
}

fn ci_visibility(w &ecs.World, e ecs.Entity) camera.Visibility {
	v := w.get[camera.Visibility](e) or { panic('no visibility') }
	return *v
}

fn ci_focused(w &ecs.World) ?ecs.Entity {
	f := w.get_resource[input_focus.InputFocus]() or { return none }
	return f.get()
}

fn ci_settings(w &ecs.World) ColorInputSettings {
	s := w.get_resource[ColorInputSettings]() or { panic('no settings') }
	return *s
}

fn ci_set_mode(mut w ecs.World, mode ColorInputMode) {
	mut s := w.resource_mut[ColorInputSettings]()
	s.get_mut().mode = mode
}

fn test_color_input_spawns_button_with_swatch() {
	mut a := color_input_app()
	p := spawn_color_input(mut a, color.Color(color.srgba_rgb(1, 0, 0)))
	w := a.world()
	assert w.get[FeathersColorInput](p.root) != none
	assert w.get[FeathersLazyMenu](p.root) != none
	assert w.get[ColorInputState](p.root) != none
	assert w.get[ButtonEntityRefs](p.root)?.swatch == p.swatch
	assert w.get[FeathersMenuToolButton](p.button) != none
	// Swatch, spacer and chevron.
	assert w.children(p.button).len == 3
	assert w.get[FeathersColorSwatch](p.swatch) != none
	n := w.get[ui.Node](p.swatch)?
	assert n.width == ui.px(18) && n.height == ui.px(18) && n.flex_grow == 0
	// The swatch follows the value; there is no popup yet.
	assert w.get[ColorSwatchValue](p.swatch)?.color == color.Color(color.srgba_rgb(1, 0, 0))
	assert popup_refs(w, p.root) == none
	// Default settings.
	assert ci_settings(w).mode == .wheel
	assert ci_settings(w).recent_colors.len == 0
}

fn test_color_input_popup_opens_lazily_with_synced_controls() {
	mut a := color_input_app()
	p := spawn_color_input(mut a, color.Color(color.srgba_rgb(1, 0, 0)))
	refs := open_popup(mut a, p)
	w := a.world()
	popup := w.children(p.root)[1]
	assert w.get[FeathersMenuPopup](popup) != none
	assert w.get[ui.Node](popup)?.width == ui.px(274)
	assert w.get[ui_widgets.Popover](popup)?.positions.len == 6
	assert w.children(popup).len == 8
	// Mode selector: the wheel is selected by default.
	assert w.get[ui.AccessibleLabel](refs.mode_wheel)?.label == 'Wheel'
	assert ci_variant(w, refs.mode_wheel) == .primary
	assert ci_variant(w, refs.mode_rgb) == .normal
	assert ci_variant(w, refs.mode_hsl) == .normal
	// Wheel mode shows the wheel and the HSL sliders.
	assert ci_display(w, refs.wheel) == .flex
	assert ci_display(w, refs.rg_plane) == .none
	assert ci_display(w, refs.hs_plane) == .none
	assert ci_display(w, refs.rgb_group) == .none
	assert ci_display(w, refs.hsl_group) == .grid
	assert ci_display(w, refs.hex_input_container) == .none
	assert w.get[ui.Node](refs.swatch)?.grid_column == ui.grid_placement_span(3)
	// Controls show red.
	assert w.get[ColorWheelValue](refs.wheel)?.hue == 0
	assert ci_near(ci_slider(w, refs.h_slider), 0)
	assert ci_near(ci_slider(w, refs.s_slider), 1)
	assert ci_near(ci_slider(w, refs.l_slider), 0.5)
	assert ci_near(ci_slider(w, refs.a_slider), 1)
	assert ci_near(ci_number(w, refs.s_input), 100)
	assert ci_near(ci_number(w, refs.l_input), 50)
	assert ci_near(ci_number(w, refs.a_input), 255)
	assert w.get[SliderBaseColor](refs.r_slider)?.color.to_srgba() == color.srgba_rgb(1, 0,
		0)
	assert w.get[ColorSwatchValue](refs.swatch)?.color.to_srgba() == color.srgba_rgb(1, 0,
		0)
	assert w.get[ColorSlider](refs.h_slider)?.channel == .hsl_hue
	assert w.get[NumberInputChannel](refs.h_input)?.channel == .hsl_hue
	assert w.get[FeathersColorSwatchGrid](refs.recent)?.size == math.UVec2{12, 2}
	assert w.children(refs.recent).len == 24
	assert last_hex_insert(w, refs.hex_input) == '#FF0000'
}

// last_hex_insert returns the text of the last queued insert edit (headless
// tests have no fonts, so edits stay queued).
fn last_hex_insert(w &ecs.World, ti ecs.Entity) string {
	et := w.get[text.EditableText](ti) or { panic('no editable text') }
	for i := et.pending_edits.len - 1; i >= 0; i-- {
		if et.pending_edits[i].kind == .insert {
			return et.pending_edits[i].text
		}
	}
	return ''
}

fn test_color_input_value_syncs_controls() {
	mut a := color_input_app()
	p := spawn_color_input(mut a, color.Color(color.srgba_rgb(1, 0, 0)))
	refs := open_popup(mut a, p)
	mut w := a.world_mut()
	w.insert(p.root, ColorInputValue{color.Color(color.srgba_rgb(0, 0, 1))})!
	a.update()
	assert w.get[ColorSwatchValue](p.swatch)?.color == color.Color(color.srgba_rgb(0, 0, 1))
	assert ci_near(w.get[ColorWheelValue](refs.wheel)?.hue, 240)
	assert ci_near(ci_slider(w, refs.h_slider), 240)
	assert ci_near(ci_number(w, refs.h_input), 240)
	// In wheel mode HSL is the source: the hex input shows the RGB colour,
	// which is only synced when switching to RGB, as in Bevy.
	assert last_hex_insert(w, refs.hex_input) == '#FF0000'
	ci_set_mode(mut w, .rg_plane)
	a.update()
	assert last_hex_insert(w, refs.hex_input) == '#0000FF'
}

fn test_color_input_mode_switch() {
	mut a := color_input_app()
	p := spawn_color_input(mut a, color.Color(color.srgba_rgb(0.2, 0.4, 0.6)))
	refs := open_popup(mut a, p)
	mut w := a.world_mut()
	w.trigger(ui_widgets.Activate{refs.mode_rgb})
	a.update()
	assert ci_settings(w).mode == .rg_plane
	assert ci_variant(w, refs.mode_rgb) == .primary
	assert ci_variant(w, refs.mode_wheel) == .normal
	assert ci_display(w, refs.wheel) == .none
	assert ci_display(w, refs.rg_plane) == .flex
	assert ci_display(w, refs.rgb_group) == .grid
	assert ci_display(w, refs.hsl_group) == .none
	assert ci_display(w, refs.hex_input_container) == .flex
	assert w.get[ui.Node](refs.swatch)?.grid_column == ui.GridPlacement{}
	assert ci_visibility(w, refs.wheel) == .hidden
	assert ci_visibility(w, refs.rg_plane) == .inherited
	assert ci_focused(w)? == refs.mode_rgb
	st := w.get[ColorInputState](p.root)?
	assert st.source == .rgb
	// The RGB source came from the HSL one.
	assert ci_near(st.rgb.red, 0.2) && ci_near(st.rgb.green, 0.4) && ci_near(st.rgb.blue, 0.6)
	plane := w.get[ColorPlaneValue](refs.rg_plane)?.value
	assert ci_near(plane.x, 0.2) && ci_near(plane.y, 0.4) && ci_near(plane.z, 0.6)
	assert ci_near(ci_number(w, refs.g_input), 102)
	// And back to HSL.
	w.trigger(ui_widgets.Activate{refs.mode_hsl})
	a.update()
	assert ci_settings(w).mode == .hs_plane
	assert ci_display(w, refs.hs_plane) == .flex
	assert ci_display(w, refs.hsl_group) == .grid
	assert w.get[ColorInputState](p.root)?.source == .hsl
}

fn test_color_input_controls_emit_value_change() {
	mut a := color_input_app()
	p := spawn_color_input(mut a, color.Color(color.srgba_rgb(1, 0, 0)))
	refs := open_popup(mut a, p)
	mut w := a.world_mut()
	// HSL slider (wheel mode: HSL source).
	w.trigger(ui_widgets.ValueChange[f32]{refs.l_slider, 0.25, false})
	w.flush()
	mut ch := color_input_changes(a)
	assert ch.values.len == 1
	assert ch.values[0] == color.Color(color.Hsla{0, 1, 0.25, 1})
	assert ch.finals == [false]
	// Number input, in display units.
	w.trigger(ui_widgets.ValueChange[f32]{refs.s_input, 50, true})
	w.flush()
	ch = color_input_changes(a)
	assert ch.values[1] == color.Color(color.Hsla{0, 0.5, 0.25, 1})
	// Alpha follows the source space.
	w.trigger(ui_widgets.ValueChange[f32]{refs.a_input, 51, true})
	w.flush()
	ch = color_input_changes(a)
	assert ch.values[2] == color.Color(color.Hsla{0, 0.5, 0.25, 0.2})
	// H/S plane.
	w.trigger(ui_widgets.ValueChange[math.Vec2T[f32]]{refs.hs_plane, math.vec2(0.5, 0.75), true})
	w.flush()
	ch = color_input_changes(a)
	assert ch.values[3] == color.Color(color.Hsla{180, 0.75, 0.25, 0.2})
	// Wheel keeps the alpha.
	w.trigger(ui_widgets.ValueChange[ColorWheelValue]{refs.wheel, ColorWheelValue.from_hsla(color.Hsla{120, 1, 0.5, 1}), false})
	w.flush()
	ch = color_input_changes(a)
	got := ch.values[4]
	if got is color.Hsla {
		assert ci_near(got.hue, 120) && ci_near(got.saturation, 1)
		assert ci_near(got.lightness, 0.5) && ci_near(got.alpha, 0.2)
	} else {
		assert false, 'wheel change is not HSL'
	}
	// R/G plane and RGB sliders edit the RGB colour.
	w.trigger(ui_widgets.ValueChange[math.Vec2T[f32]]{refs.rg_plane, math.vec2(0.25, 0.5), true})
	w.flush()
	ch = color_input_changes(a)
	assert ch.values[5] == color.Color(color.srgba_new(0.25, 0.5, 0, 1))
	w.trigger(ui_widgets.ValueChange[f32]{refs.b_slider, 0.75, true})
	w.flush()
	ch = color_input_changes(a)
	assert ch.values[6] == color.Color(color.srgba_new(0.25, 0.5, 0.75, 1))
	// Hex input on Enter: only a valid, different colour.
	mut et := w.get_mut[text.EditableText](refs.hex_input) or { panic('no editable text') }
	et.get_mut().editor.set_text('#00ff0080')
	w.trigger(input_focus.FocusedInput[input.KeyboardInput]{
		entity: refs.hex_input
		input:  input.KeyboardInput{
			key_code:    .enter
			logical_key: input.Key.named(.enter)
			state:       .pressed
		}
	})
	w.flush()
	ch = color_input_changes(a)
	assert ch.values.len == 8
	assert ch.values[7] == color.Color(color.srgba_hex('#00ff0080')!)
	assert ch.finals[7]
	// The same colour on focus loss changes nothing; an invalid one is ignored.
	w.trigger(input_focus.FocusLost{refs.hex_input})
	w.flush()
	mut et2 := w.get_mut[text.EditableText](refs.hex_input) or { panic('no editable text') }
	et2.get_mut().editor.set_text('nope')
	w.trigger(input_focus.FocusLost{refs.hex_input})
	w.flush()
	assert color_input_changes(a).values.len == 8
	// A recent colour selection is re-emitted from the colour input.
	w.trigger(ui_widgets.ValueChange[color.Color]{refs.recent, color.color_black, true})
	w.flush()
	ch = color_input_changes(a)
	// The grid's own event reaches the root's recorder too only through the
	// re-emission.
	assert ch.values.last() == color.color_black
	assert ch.finals.last()
}

fn test_color_input_self_update() {
	mut a := color_input_app()
	p := spawn_color_input(mut a, color.Color(color.srgba_rgb(1, 0, 0)))
	mut c := a.world_mut().commands()
	c.entity(p.root).observe(ecs.observer(ColorInputSelfUpdate{}))
	mut w := a.world_mut()
	w.flush_commands()
	green := color.Color(color.srgba_rgb(0, 1, 0))
	w.trigger(ui_widgets.ValueChange[color.Color]{p.root, green, true})
	a.update()
	assert w.get[ColorInputValue](p.root)?.color == green
	assert w.get[ColorSwatchValue](p.swatch)?.color == green
}

fn test_add_recent_color() {
	mut s := ColorInputSettings{}
	for i in 0 .. 30 {
		s.add_recent_color(color.Color(color.srgba_gray(f32(i) / 30)))
	}
	assert s.recent_colors.len == 24
	assert s.recent_colors[0] == color.Color(color.srgba_gray(29.0 / 30))
	// A duplicate moves to the head.
	dup := s.recent_colors[5]
	s.add_recent_color(dup)
	assert s.recent_colors.len == 24
	assert s.recent_colors[0] == dup
	assert s.recent_colors.filter(it == dup).len == 1
}

fn test_color_input_records_recent_color_on_close() {
	mut a := color_input_app()
	red := color.Color(color.srgba_rgb(1, 0, 0))
	p := spawn_color_input(mut a, red)
	refs := open_popup(mut a, p)
	mut w := a.world_mut()
	// Closing the popup (toggling the menu) despawns it and records the
	// colour.
	w.trigger(ui_widgets.Activate{p.button})
	a.update()
	assert !w.contains(refs.wheel)
	assert popup_refs(w, p.root) == none
	assert ci_settings(w).recent_colors == [red]
	// Reopening shows it in the grid, selected.
	refs2 := open_popup(mut a, p)
	cells := w.children(refs2.recent)
	assert cells.len == 24
	assert w.get[ui.Checked](cells[0]) != none
	assert w.get[ui.InteractionDisabled](cells[1]) != none
	// The mode is sticky across popups.
	ci_set_mode(mut w, .hs_plane)
	a.update()
	assert ci_display(w, refs2.hs_plane) == .flex
	w.trigger(ui_widgets.Activate{p.button})
	a.update()
	refs3 := open_popup(mut a, p)
	assert ci_display(w, refs3.hs_plane) == .flex
	assert ci_display(w, refs3.wheel) == .none
}
