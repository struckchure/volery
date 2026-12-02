module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Number input tests: Bevy 0.20's (`number_input.rs` `mod tests`) first,
// then focused widget tests.

fn near_f64(a f64, b f64) bool {
	return fmath.abs(a - b) < 1e-6
}

fn test_length_meters_format() {
	length := LengthMeters{}
	value := NumberInputValue.f64(100.0)
	formatted := length.format_units(value, false)
	assert formatted == '100m'
}

fn test_length_meters_parse() {
	length := LengthMeters{}
	result := length.parse_units('100m', .f64) or { panic(err) }
	assert result.format == .f64, 'Expected F64 variant'
	assert near_f64(result.float_value, 100.0)
}

fn test_length_meters_convert_km_to_m() {
	length := LengthMeters{}
	result := length.parse_units('1km', .f64) or { panic(err) }
	assert result.format == .f64, 'Expected F64 variant'
	assert near_f64(result.float_value, 1000.0)
}

fn test_length_meters_convert_mm_to_m() {
	length := LengthMeters{}
	result := length.parse_units('1mm', .f64) or { panic(err) }
	assert result.format == .f64, 'Expected F64 variant'
	assert near_f64(result.float_value, 0.001)
}

fn test_angle_degrees_format() {
	angle := AngleDegrees{}
	value := NumberInputValue.f64(fmath.pi / 4.0) // 45 degrees in radians
	assert angle.format_units(value, false) == '45°'
	assert angle.format_units(value, true) == '45d'
}

fn test_angle_degrees_parse() {
	angle := AngleDegrees{}
	result := angle.parse_units('45d', .f64) or { panic(err) }
	assert result.format == .f64, 'Expected F64 variant'
	assert near_f64(result.float_value, fmath.pi / 4.0)
}

fn test_angle_degrees_convert_rad_to_deg() {
	angle := AngleDegrees{}
	result := angle.parse_units('1rad', .f64) or { panic(err) }
	assert result.format == .f64, 'Expected F64 variant'
	assert near_f64(result.float_value, 1.0)
}

fn test_angle_degrees_parse_deg_suffix() {
	angle := AngleDegrees{}
	result := angle.parse_units('90deg', .f64) or { panic(err) }
	assert result.format == .f64, 'Expected F64 variant'
	assert near_f64(result.float_value, fmath.pi / 2.0)
}

fn test_parse_negative_numbers() {
	length := LengthMeters{}
	result := length.parse_units('-100', .f64) or { panic(err) }
	assert result.format == .f64, 'Expected F64 variant'
	assert near_f64(result.float_value, -100.0)
	result2 := length.parse_units('-50.5cm', .f64) or { panic(err) }
	assert result2.format == .f64, 'Expected F64 variant'
	assert near_f64(result2.float_value, -0.505)
}

fn number_input_gradient() ui.BackgroundGradient {
	return ui.BackgroundGradient{[
		ui.Gradient(ui.LinearGradient{
			stops: [
				ui.color_stop(color.color_none, ui.percent(0)),
				ui.color_stop(color.color_none, ui.percent(50)),
				ui.color_stop(color.color_none, ui.percent(50)),
				ui.color_stop(color.color_none, ui.percent(100)),
			]
		}),
	]}
}

fn test_despawn_disabled_number_input_does_not_panic() {
	mut w := ecs.World.new()
	w.init_resource[UiTheme]()
	w.init_resource[input_focus.InputFocus]()
	text_id := w.spawn(picking.Hovered{})
	w.insert(text_id, number_input_gradient()) or { panic(err) }
	number_input := w.spawn(FeathersNumberInput{})
	w.insert(number_input, ui.InteractionDisabled{}) or { panic(err) }
	w.insert(text_id, ecs.ChildOf{number_input}) or { panic(err) }
	w.observe(number_input, ecs.observer(NumberInputOnInsertDisabled{}))
	w.observe(number_input, ecs.observer(NumberInputOnRemoveDisabled{}))
	w.despawn(number_input)
	w.flush()
}

// Values, ranges and formatting (Rust's `Display` and `parse`).

fn test_number_input_value_display_and_parse() {
	assert NumberInputValue{} == NumberInputValue.f32(0)
	assert NumberInputValue.f32(2.5).str() == '2.5'
	assert NumberInputValue.f32(0.1).str() == '0.1'
	assert NumberInputValue.f64(1e20).str() == '100000000000000000000'
	assert NumberInputValue.f64(-3).str() == '-3'
	assert NumberInputValue.i32(-7).str() == '-7'
	assert NumberInputValue.parse_from('1e3', .f32)! == NumberInputValue.f32(1000)
	assert NumberInputValue.parse_from('+.5', .f64)! == NumberInputValue.f64(0.5)
	assert NumberInputValue.parse_from('42', .i64)! == NumberInputValue.i64(42)
	assert NumberInputValue.parse_from('-2147483648', .i32)! == NumberInputValue.i32(-2147483648)
	if _ := NumberInputValue.parse_from('2147483648', .i32) {
		assert false, 'i32 overflow'
	}
	if _ := NumberInputValue.parse_from('1.5', .i32) {
		assert false, 'float as i32'
	}
	if _ := NumberInputValue.parse_from('1 0', .f32) {
		assert false, 'inner space'
	}
	if _ := NumberInputValue.parse_from('abc', .f64) {
		assert false, 'not a number'
	}
	if _ := LengthMeters{}.parse_units('5 parsecs', .f32) {
		assert false, 'unknown suffix'
	}
	assert TimeSeconds{}.parse_units('250ms', .f64)!.float_value == 0.25
	assert NumberInputValue.i32(2147483600).offset_by(1000) == NumberInputValue.i32(2147483647)
	assert NumberInputValue.i32(3).offset_by(1.6) == NumberInputValue.i32(5)
	assert NumberInputValue.i32(3).scale_by(2.5) == NumberInputValue.i32(8)
}

fn test_number_input_range_clamp_wrap_thumb() {
	r := NumberInputRange.f32(-180, 180)
	assert r.clamp(NumberInputValue.f32(200)) == NumberInputValue.f32(180)
	assert r.wrap(NumberInputValue.f32(190)) == NumberInputValue.f32(-170)
	assert r.wrap(NumberInputValue.f32(-190)) == NumberInputValue.f32(170)
	ri := NumberInputRange.i32(0, 10)
	assert ri.clamp(NumberInputValue.i32(-3)) == NumberInputValue.i32(0)
	assert ri.wrap(NumberInputValue.i32(12)) == NumberInputValue.i32(2)
	assert ri.wrap(NumberInputValue.i32(-1)) == NumberInputValue.i32(9)
	assert ri.thumb_position(NumberInputValue.i32(5)) == 0.5
	assert NumberInputRange{}.thumb_position(NumberInputValue.f32(3)) == 0.5
	// A mismatched format is left alone.
	assert ri.clamp(NumberInputValue.f32(20)) == NumberInputValue.f32(20)
	assert HardLimit.f32(0, 100).range == NumberInputRange.f32(0, 100)
	assert NumberInputPrecision{}.digits == 2
	assert NumberInputPrecision{2}.round(NumberInputValue.f32(1.23456)) == NumberInputValue.f32(1.23)
	assert NumberInputPrecision{-1}.round(NumberInputValue.f64(1234)) == NumberInputValue.f64(1230)
	assert NumberInputUnits.new(AngleDegrees{}).id == 'angle_degrees'
}

fn test_units_registry_resolve() {
	mut reg := UnitsRegistry{}
	reg.insert(LengthMeters{})
	assert reg.resolve(none).units_id() == 'none'
	u := NumberInputUnits.new_static('length_meters')
	assert reg.resolve(&u).units_id() == 'length_meters'
	unknown := NumberInputUnits{'parsecs'}
	assert reg.resolve(&unknown).units_id() == 'none'
}

// Widget tests.

struct NumberInputChanges {
mut:
	f32_values []f32
	f64_values []f64
	i32_values []i32
	finals     []bool
}

struct RecordNumberInputF32 {
mut:
	ev      ecs.On[ui_widgets.ValueChange[f32]]
	changes ecs.ResMut[NumberInputChanges]
}

fn (mut o RecordNumberInputF32) run() ! {
	mut ch := o.changes.get_mut()
	ch.f32_values << o.ev.event().value
	ch.finals << o.ev.event().is_final
}

struct RecordNumberInputF64 {
mut:
	ev      ecs.On[ui_widgets.ValueChange[f64]]
	changes ecs.ResMut[NumberInputChanges]
}

fn (mut o RecordNumberInputF64) run() ! {
	mut ch := o.changes.get_mut()
	ch.f64_values << o.ev.event().value
	ch.finals << o.ev.event().is_final
}

struct RecordNumberInputI32 {
mut:
	ev      ecs.On[ui_widgets.ValueChange[i32]]
	changes ecs.ResMut[NumberInputChanges]
}

fn (mut o RecordNumberInputI32) run() ! {
	mut ch := o.changes.get_mut()
	ch.i32_values << o.ev.event().value
	ch.finals << o.ev.event().is_final
}

fn number_input_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	a.init_resource[NumberInputChanges]()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

// spawn_number_input spawns a number input with `value`, recording its
// value changes, and runs an update; it returns the root and text input.
fn spawn_number_input(mut a app.App, props NumberInputProps, value NumberInputValue, extra fn (ec ecs.EntityCommands)) (ecs.Entity, ecs.Entity) {
	mut c := a.world_mut().commands()
	ec := number_input(mut c, props)
		.insert(value)
		.observe(ecs.observer(RecordNumberInputF32{}))
		.observe(ecs.observer(RecordNumberInputF64{}))
		.observe(ecs.observer(RecordNumberInputI32{}))
	extra(ec)
	root := ec.id()
	a.world_mut().flush_commands()
	a.update()
	return root, number_input_text(a.world(), root)
}

fn no_extra(_ ecs.EntityCommands) {}

fn number_input_text(w &ecs.World, root ecs.Entity) ecs.Entity {
	for ch in w.children(root) {
		if w.get[DragState](ch) != none {
			return ch
		}
	}
	panic('no text input')
}

fn number_input_changes(a &app.App) NumberInputChanges {
	return *a.world().resource[NumberInputChanges]()
}

// last_inserted returns the text of the last queued insert edit (headless
// tests have no fonts, so edits stay queued).
fn last_inserted(w &ecs.World, ti ecs.Entity) string {
	et := w.get[text.EditableText](ti) or { panic('no editable text') }
	for i := et.pending_edits.len - 1; i >= 0; i-- {
		if et.pending_edits[i].kind == .insert {
			return et.pending_edits[i].text
		}
	}
	return ''
}

fn ni_read_write_mode(w &ecs.World, e ecs.Entity) text.TextReadWriteMode {
	m := w.get[text.TextReadWriteMode](e) or { return .static }
	return *m
}

fn ni_drag_mode(w &ecs.World, e ecs.Entity) EditMode {
	d := w.get[DragState](e) or { panic('no drag state') }
	return d.mode
}

fn ni_cursor_is(w &ecs.World, e ecs.Entity, icon window.SystemCursorIcon) bool {
	cur := w.get[picking.EntityCursor](e) or { return false }
	return cur.eq_cursor_icon(window.CursorIcon(icon))
}

fn ni_display(w &ecs.World, e ecs.Entity) ui.Display {
	n := w.get[ui.Node](e) or { panic('no node') }
	return n.display
}

fn ni_stops(w &ecs.World, ti ecs.Entity) []ui.ColorStop {
	g := w.get[ui.BackgroundGradient](ti) or { panic('no gradient') }
	first := g.gradients[0]
	if first is ui.LinearGradient {
		return first.stops
	}
	panic('not linear')
}

fn test_number_input_spawn_structure() {
	mut a := number_input_app()
	root, ti := spawn_number_input(mut a, NumberInputProps{
		sigil_color: tokens.text_input_x_axis
		label_text:  'X'
	}, NumberInputValue.f32(1.5), no_extra)
	w := a.world()
	th := UiTheme{create_dark_theme()}
	assert w.get[FeathersNumberInput](root) != none
	assert w.get[FeathersTextInputContainer](root) != none
	assert w.get[ThemeBorderColor](root)?.token == tokens.text_input_x_axis
	assert w.get[ui.BorderColor](root)?.left == th.color(tokens.text_input_x_axis)
	n := w.get[ui.Node](root)?
	assert n.border.left == ui.px(4)
	assert n.padding.left == ui.px(0)
	assert n.padding.right == ui.px(0)
	assert n.column_gap == ui.px(0)
	assert n.height == size_row_height
	children := w.children(root)
	assert children.len == 2
	// The label.
	lbl := children[0]
	assert w.get[ThemeBackgroundColor](lbl)?.token == tokens.text_input_label_bg
	lt := w.children(lbl)[0]
	assert w.get[ui.Text](lt)?.text == 'X'
	assert w.get[ThemeTextColor](lt)?.token == tokens.text_input_text
	// The text input.
	assert ti == children[1]
	assert w.get[FeathersTextInput](ti) != none
	assert w.get[text.EditableText](ti)?.max_characters? == 30
	assert w.get[picking.Hovered](ti) != none
	tn := w.get[ui.Node](ti)?
	assert tn.flex_grow == 1
	assert tn.border_radius == RoundedCorners.right.to_border_radius(4)
	assert w.get[text.LineHeight](ti)? == text.LineHeight.px(24)
	assert w.get[text.TextLayout](ti)?.justify == .center
	assert ni_cursor_is(w, ti, .col_resize)
	assert ni_drag_mode(w, ti) == .idle
	// The scrubber and chevrons.
	tch := w.children(ti)
	assert tch.len == 3
	assert w.get[ui.Node](tch[0])?.position_type == .absolute
	assert w.get[NumberInputDecrement](tch[1]) != none
	assert w.get[NumberInputIncrement](tch[2]) != none
	assert ni_display(w, tch[1]) == .none
	assert ni_display(w, tch[2]) == .none
	assert w.get[ThemedIcon](w.children(tch[1])[0]) != none
	// Initialised: the text and the slide bar colours.
	assert last_inserted(w, ti) == '1.5'
	stops := ni_stops(w, ti)
	assert stops[0].color == th.color(tokens.slider_bar)
	assert stops[3].color == th.color(tokens.slider_bg)
	assert stops[1].point == ui.percent(0), 'no soft limit, no bar'
	// Without a label there is no sigil border.
	root2, ti2 := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(0),
		no_extra)
	w2 := a.world()
	assert w2.get[ui.Node](root2)?.border.left == ui.px(0)
	assert w2.children(root2).len == 1
	assert w2.get[ui.Node](ti2)?.border_radius == RoundedCorners.all.to_border_radius(4)
	assert w2.get[ThemeBorderColor](root2)?.token == tokens.text_input_label_bg
}

fn test_number_input_value_sets_text() {
	mut a := number_input_app()
	root, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(2),
		fn (ec ecs.EntityCommands) {
			ec.insert(HardLimit.f32(0, 100)).insert(SoftLimit.f32(0, 10))
		})
	mut w := a.world_mut()
	assert last_inserted(w, ti) == '2'
	assert ni_stops(w, ti)[1].point == ui.percent(20)
	w.insert(root, NumberInputValue.f32(5)) or { panic(err) }
	assert last_inserted(w, ti) == '5'
	assert ni_stops(w, ti)[1].point == ui.percent(50)
	// The hard limit clamps the displayed value; the bar stays in 0..100%.
	w.insert(root, NumberInputValue.f32(150)) or { panic(err) }
	assert last_inserted(w, ti) == '100'
	assert ni_stops(w, ti)[2].point == ui.percent(100)
	// Units.
	w.insert(root, NumberInputUnits.new(AngleDegrees{})) or { panic(err) }
	w.insert(root, NumberInputValue.f32(f32(fmath.pi / 2))) or { panic(err) }
	assert last_inserted(w, ti) == '90°'
}

fn enter_key(ti ecs.Entity) input_focus.FocusedInput[input.KeyboardInput] {
	return input_focus.FocusedInput[input.KeyboardInput]{
		entity: ti
		input:  input.KeyboardInput{
			key_code:    .enter
			logical_key: input.Key.named(.enter)
			state:       .pressed
		}
	}
}

fn type_text(mut w ecs.World, ti ecs.Entity, s string) {
	mut m := w.get_mut[text.EditableText](ti) or { panic('no editable text') }
	m.get_mut().editor.set_text(s)
}

fn test_number_input_typing_and_enter_emits_value_change() {
	mut a := number_input_app()
	root, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(1),
		fn (ec ecs.EntityCommands) {
			ec.insert(HardLimit.f32(0, 10))
		})
	mut w := a.world_mut()
	type_text(mut w, ti, ' 4.5 ')
	w.trigger(enter_key(ti))
	w.flush()
	mut ch := number_input_changes(a)
	assert ch.f32_values == [f32(4.5)]
	assert ch.finals == [true]
	assert ni_drag_mode(w, ti) == .idle
	assert ni_read_write_mode(w, ti) == .static
	// The hard limit clamps.
	type_text(mut w, ti, '42')
	w.trigger(enter_key(ti))
	w.flush()
	assert number_input_changes(a).f32_values == [f32(4.5), 10]
	// Wrapping.
	w.insert(root, HardLimit.f32(-180, 180)) or { panic(err) }
	w.insert(root, NumberInputWrap.wrap) or { panic(err) }
	type_text(mut w, ti, '190')
	w.trigger(enter_key(ti))
	w.flush()
	assert number_input_changes(a).f32_values[2] == -170
	// Invalid or empty text emits nothing; other keys are ignored.
	type_text(mut w, ti, 'abc')
	w.trigger(enter_key(ti))
	type_text(mut w, ti, '  ')
	w.trigger(enter_key(ti))
	type_text(mut w, ti, '7')
	w.trigger(input_focus.FocusedInput[input.KeyboardInput]{
		entity: ti
		input:  input.KeyboardInput{
			key_code:    .key_a
			logical_key: input.Key.named(.character)
			state:       .pressed
		}
	})
	w.flush()
	assert number_input_changes(a).f32_values.len == 3
	// Losing the focus emits the typed value too.
	w.trigger(input_focus.FocusLost{
		entity: ti
	})
	w.flush()
	assert number_input_changes(a).f32_values[3] == 7
	// Units convert typed suffixes.
	w.remove[HardLimit](root) or { panic(err) }
	w.insert(root, NumberInputUnits.new(LengthMeters{})) or { panic(err) }
	type_text(mut w, ti, '2km')
	w.trigger(enter_key(ti))
	w.flush()
	assert number_input_changes(a).f32_values[4] == 2000
}

fn test_number_input_other_formats_emit_their_type() {
	mut a := number_input_app()
	_, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f64(1), no_extra)
	mut w := a.world_mut()
	type_text(mut w, ti, '0.25')
	w.trigger(enter_key(ti))
	w.flush()
	assert number_input_changes(a).f64_values == [0.25]
	_, ti2 := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.i32(3), no_extra)
	mut w2 := a.world_mut()
	type_text(mut w2, ti2, '-12')
	w2.trigger(enter_key(ti2))
	w2.flush()
	assert number_input_changes(a).i32_values == [i32(-12)]
	assert number_input_changes(a).f32_values.len == 0
}

fn scrub_pointer(x f32) picking.Pointer {
	return picking.Pointer{
		position: math.vec2(x, 0)
	}
}

fn test_number_input_drag_scrubs_value() {
	mut a := number_input_app()
	_, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(2),
		fn (ec ecs.EntityCommands) {
			ec.insert(SoftLimit.f32(0, 10))
		})
	mut w := a.world_mut()
	scrubber := w.children(ti)[0]
	// A 100 px scrubber: 0.1 per pixel over the soft range.
	w.insert(scrubber, ui.ComputedNode{
		size:                 math.vec2(100, 20)
		inverse_scale_factor: 1
	}) or { panic(err) }
	w.trigger(picking.PointerPress{
		entity: scrubber
	})
	w.flush()
	assert ni_drag_mode(w, ti) == .scrubbing
	assert ni_read_write_mode(w, ti) == .static
	w.trigger(picking.PointerDragStart{
		entity: scrubber
	})
	w.flush()
	th := UiTheme{create_dark_theme()}
	assert ni_stops(w, ti)[0].color == th.color(tokens.slider_bar_pressed)
	w.trigger(picking.PointerDrag{
		entity:   scrubber
		distance: math.vec2(5, 0)
		delta:    math.vec2(5, 0)
	})
	w.trigger(picking.PointerDrag{
		entity:   scrubber
		distance: math.vec2(105, 0)
		delta:    math.vec2(100, 0)
	})
	w.trigger(picking.PointerDragEnd{
		entity:   scrubber
		distance: math.vec2(105, 0)
	})
	w.flush()
	ch := number_input_changes(a)
	assert ch.f32_values.len == 3
	assert fmath.abs(ch.f32_values[0] - 2.5) < 1e-5
	assert ch.f32_values[1] == 10, 'confined to the soft limit'
	assert ch.f32_values[2] == 10
	assert ch.finals == [false, false, true]
	assert ni_stops(w, ti)[0].color == th.color(tokens.slider_bar)
}

fn test_number_input_drag_rounds_to_precision() {
	mut a := number_input_app()
	_, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(0),
		fn (ec ecs.EntityCommands) {
			ec.insert(NumberInputPrecision{0})
		})
	mut w := a.world_mut()
	scrubber := w.children(ti)[0]
	w.trigger(picking.PointerPress{
		entity: scrubber
	})
	w.trigger(picking.PointerDragStart{
		entity: scrubber
	})
	// Precision 0: one unit per pixel, rounded.
	w.trigger(picking.PointerDrag{
		entity:   scrubber
		distance: math.vec2(3.4, 0)
		delta:    math.vec2(3.4, 0)
	})
	w.flush()
	assert number_input_changes(a).f32_values == [f32(3)]
}

fn test_number_input_click_switches_to_editing() {
	mut a := number_input_app()
	_, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(1),
		fn (ec ecs.EntityCommands) {
			ec.insert(NumberInputUnits.new(AngleDegrees{}))
		})
	mut w := a.world_mut()
	scrubber := w.children(ti)[0]
	w.trigger(picking.PointerPress{
		entity: scrubber
	})
	w.trigger(picking.PointerRelease{
		entity: scrubber
		button: .primary
	})
	w.flush()
	assert ni_drag_mode(w, ti) == .editing
	assert ni_read_write_mode(w, ti) == .editable
	assert ni_cursor_is(w, ti, .text)
	// The editing format uses the easy-to-type suffix, then the caret moves.
	et := w.get[text.EditableText](ti)?
	assert et.pending_edits.last().kind == .move_to_point
	assert last_inserted(w, ti).ends_with('d')
	// While editing, presses go through to the text input.
	w.trigger(picking.PointerPress{
		entity: scrubber
	})
	w.flush()
	assert ni_drag_mode(w, ti) == .editing
	// Losing the focus ends editing.
	w.trigger(input_focus.FocusLost{
		entity: ti
	})
	w.flush()
	assert ni_drag_mode(w, ti) == .idle
	assert ni_cursor_is(w, ti, .col_resize)
}

fn test_number_input_disabled() {
	mut a := number_input_app()
	root, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(1),
		fn (ec ecs.EntityCommands) {
			ec.insert(ui.InteractionDisabled{})
		})
	mut w := a.world_mut()
	th := UiTheme{create_dark_theme()}
	assert ni_read_write_mode(w, ti) == .read_only
	assert w.get[ThemeTextColor](ti)?.token == tokens.text_input_text_disabled
	assert ni_cursor_is(w, ti, .not_allowed)
	assert ni_stops(w, ti)[0].color == th.color(tokens.slider_bar_disabled)
	// Presses and drags don't scrub.
	scrubber := w.children(ti)[0]
	w.trigger(picking.PointerPress{
		entity: scrubber
	})
	w.trigger(picking.PointerDragStart{
		entity: scrubber
	})
	w.trigger(picking.PointerDrag{
		entity:   scrubber
		distance: math.vec2(50, 0)
		delta:    math.vec2(50, 0)
	})
	w.flush()
	assert ni_drag_mode(w, ti) == .idle
	assert number_input_changes(a).f32_values.len == 0
	// Enabling restores the styles.
	w.remove[ui.InteractionDisabled](root) or { panic(err) }
	w.flush()
	assert ni_read_write_mode(w, ti) == .editable
	assert w.get[ThemeTextColor](ti)?.token == tokens.text_input_text
	assert ni_cursor_is(w, ti, .col_resize)
	assert ni_stops(w, ti)[0].color == th.color(tokens.slider_bar)
}

fn test_number_input_chevrons_follow_hover_and_limits() {
	mut a := number_input_app()
	root, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(0),
		fn (ec ecs.EntityCommands) {
			ec.insert(HardLimit.f32(0, 10))
		})
	mut w := a.world_mut()
	tch := w.children(ti)
	w.insert(ti, picking.Hovered{true}) or { panic(err) }
	w.flush()
	assert ni_display(w, tch[1]) == .none, 'at the minimum'
	assert ni_display(w, tch[2]) == .block
	th := UiTheme{create_dark_theme()}
	assert ni_stops(w, ti)[3].color == th.color(tokens.slider_bg_hover)
	w.insert(root, NumberInputValue.f32(5)) or { panic(err) }
	w.insert(ti, picking.Hovered{true}) or { panic(err) }
	assert ni_display(w, tch[1]) == .block
	w.insert(ti, picking.Hovered{false}) or { panic(err) }
	assert ni_display(w, tch[1]) == .none
	assert ni_display(w, tch[2]) == .none
	// A soft limit hides them.
	w.insert(root, SoftLimit.f32(0, 10)) or { panic(err) }
	w.insert(ti, picking.Hovered{true}) or { panic(err) }
	assert ni_display(w, tch[2]) == .none
}

fn test_number_input_theme_change_restyles_slidebar() {
	mut a := number_input_app()
	_, ti := spawn_number_input(mut a, NumberInputProps{}, NumberInputValue.f32(0), no_extra)
	mut t := create_dark_theme()
	t.token_assignments[tokens.slider_bar.name] = 'test.slider.bar'
	t.semantic_base['test.slider.bar'] = palette.white
	a.insert_resource(UiTheme{t})
	a.update()
	assert ni_stops(a.world(), ti)[0].color == palette.white
}
