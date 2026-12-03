module feathers

import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_render.quads
import volery.pkg.ui_widgets
import volery.pkg.window

// Colour wheel tests (Bevy's Feathers has none).

fn color_wheel_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	a.init_resource[ColorWheelChanges]()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

struct ColorWheelChanges {
mut:
	values []ColorWheelValue
	finals []bool
}

struct RecordColorWheelChange {
mut:
	ev      ecs.On[ui_widgets.ValueChange[ColorWheelValue]]
	changes ecs.ResMut[ColorWheelChanges]
}

fn (mut o RecordColorWheelChange) run() ! {
	mut ch := o.changes.get_mut()
	ch.values << o.ev.event().value
	ch.finals << o.ev.event().is_final
}

fn spawn_color_wheel(mut a app.App) ecs.Entity {
	mut c := a.world_mut().commands()
	e := color_wheel(mut c).observe(ecs.observer(RecordColorWheelChange{})).id()
	a.world_mut().flush_commands()
	return e
}

fn wheel_changes(a &app.App) ColorWheelChanges {
	return *a.world().resource[ColorWheelChanges]()
}

fn near_wheel(a f32, b f32) bool {
	d := a - b
	return d < 0.001 && d > -0.001
}

fn wheel_value_near(v ColorWheelValue, hue f32, whiteness f32, blackness f32) bool {
	return near_wheel(v.hue, hue) && near_wheel(v.whiteness, whiteness)
		&& near_wheel(v.blackness, blackness)
}

fn val_px(v ui.Val) f32 {
	assert v.kind == .px
	return v.value
}

fn test_color_wheel_constants_match_shader() {
	// `shaders/feathers/color_wheel.glsl` uses the same constants.
	assert color_wheel_ring_width == 12
	assert color_wheel_spacing == 4
	assert color_wheel_min_height == 100
	assert color_wheel_padding == 4
	assert color_wheel_min_diameter == 92
}

fn test_color_wheel_spawns_frame_inner_and_thumbs() {
	mut a := color_wheel_app()
	e := spawn_color_wheel(mut a)
	w := a.world()
	assert w.get[FeathersColorWheel](e) != none
	assert w.get[ColorWheelDragState](e) != none
	assert w.get[ColorWheelValue](e)? == ColorWheelValue{}
	assert w.get[ThemeBackgroundColor](e)?.token == tokens.color_plane_bg
	cur := w.get[picking.EntityCursor](e)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.crosshair))
	n := w.get[ui.Node](e)?
	assert n.min_height == ui.px(100)
	assert n.aspect_ratio or { 0 } == 1
	assert n.align_self == .flex_start
	assert n.padding == ui.ui_rect_all(ui.px(4))
	assert n.border_radius == ui.border_radius_all(ui.percent(50))
	inner := w.children(e)[0]
	assert w.get[ColorWheelInner](inner) != none
	thumbs := w.children(inner)
	assert thumbs.len == 2
	assert w.get[ColorWheelTriangleThumb](thumbs[0]) != none
	assert w.get[ColorWheelRingThumb](thumbs[1]) != none
	for t in thumbs {
		assert w.get[picking.Pickable](t)? == picking.pickable_ignore
		assert w.get[ui.BorderColor](t)?.right == palette.white
		assert w.get[ui.Outline](t)?.color == palette.black
		assert w.get[ui.Node](t)?.width == ui.px(10)
	}
}

fn test_color_wheel_value_conversions() {
	hwba := color.hwba_new(120, 0.25, 0.5, 1)
	v := ColorWheelValue.from_hwba(hwba)
	assert v == ColorWheelValue{120, 0.25, 0.5}
	assert v.to_hwba() == hwba
	assert v.to_hsla() == hwba.to_hsla()
	assert v.to_hsva() == hwba.to_hsva()
	hsla := color.hsla_hsl(200, 0.5, 0.4)
	from_hsla := ColorWheelValue.from_hsla(hsla)
	assert near_wheel(from_hsla.hue, 200)
	back := from_hsla.to_hsla()
	assert near_wheel(back.saturation, 0.5) && near_wheel(back.lightness, 0.4)
	hsva := hsla.to_hsva()
	assert ColorWheelValue.from_hsva(hsva) == ColorWheelValue.from_hwba(hsva.to_hwba())
}

// The inner element gets the wheel material with the hue and the target's
// scale factor, and the thumbs sit at the hue on the ring and at the
// whiteness and blackness in the triangle (Bevy's `update_wheel_color`).
fn test_color_wheel_material_and_thumbs() {
	mut a := color_wheel_app()
	e := spawn_color_wheel(mut a)
	mut w := a.world_mut()
	inner := w.children(e)[0]
	thumbs := w.children(inner)
	w.insert(inner, ui.ComputedNode{ size: math.vec2(200, 200) }) or { panic(err) }
	a.update()
	mut m := a.world().get[quads.MaterialNode](inner)?
	assert m.material == color_wheel_material
	assert m.params == [f32(0), 1, 0, 0]!
	// Hue 0: the triangle's hue corner is 80 px right of the centre (100 -
	// ring width - 2 spacing), the ring thumb 94 px ((200 - 12) / 2).
	mut tri := a.world().get[ui.UiTransform](thumbs[0])?.translation
	mut ring := a.world().get[ui.UiTransform](thumbs[1])?.translation
	assert near_wheel(val_px(tri.x), 180 - 5) && near_wheel(val_px(tri.y), 100 - 5)
	assert near_wheel(val_px(ring.x), 194 - 5) && near_wheel(val_px(ring.y), 100 - 5)
	// Hue 90 (downwards on screen) with full whiteness, at scale factor 2.
	w.insert(e, ColorWheelValue{90, 1, 0}) or { panic(err) }
	w.insert(inner, ui.ComputedUiRenderTargetInfo{ scale_factor: 2 }) or { panic(err) }
	a.update()
	m = a.world().get[quads.MaterialNode](inner)?
	assert m.params == [f32(90), 2, 0, 0]!
	tri = a.world().get[ui.UiTransform](thumbs[0])?.translation
	ring = a.world().get[ui.UiTransform](thumbs[1])?.translation
	assert near_wheel(val_px(ring.x), 100 - 5) && near_wheel(val_px(ring.y), 194 - 5)
	// The white corner is 120 degrees on from the hue: at 210 degrees.
	white := math.vec2_from_angle(deg_to_rad(210)).mul_scalar(80)
	assert near_wheel(val_px(tri.x), 100 + white.x - 5)
	assert near_wheel(val_px(tri.y), 100 + white.y - 5)
	// Small nodes are measured as the minimum diameter.
	w.insert(inner, ui.ComputedNode{ size: math.vec2(50, 50) }) or { panic(err) }
	w.insert(e, ColorWheelValue{0, 0, 0}) or { panic(err) }
	a.update()
	ring = a.world().get[ui.UiTransform](thumbs[1])?.translation
	assert near_wheel(val_px(ring.x), 25 + (92 - 12) * 0.5 - 5)
}

// The segment under a point and its value (Bevy's `get_segment_value`).
fn test_color_wheel_segment_value() {
	current := ColorWheelValue{0, 0.2, 0.2}
	// Ring, at 45 degrees.
	mut seg, mut v := color_wheel_segment_value(current, math.vec2(66.47, 66.47), 200,
		none) or { panic('none') }
	assert seg == .ring
	assert wheel_value_near(v, 45, 0.2, 0.2)
	// Triangle centre: a third of white and of black.
	seg, v = color_wheel_segment_value(current, math.vec2(0, 0), 200, none) or { panic('none') }
	assert seg == .triangle
	assert wheel_value_near(v, 0, 1.0 / 3.0, 1.0 / 3.0)
	// The hue corner itself.
	seg, v = color_wheel_segment_value(current, math.vec2(80, 0), 200, none) or { panic('none') }
	assert wheel_value_near(v, 0, 0, 0)
	// Outside the wheel.
	assert color_wheel_segment_value(current, math.vec2(150, 0), 200, none) == none
	// A drag in the triangle is clamped into it, wherever the pointer is.
	seg, v = color_wheel_segment_value(current, math.vec2(-150, 0), 200, ColorWheelSegment.triangle) or {
		panic('none')
	}
	assert seg == .triangle
	assert near_wheel(v.whiteness + v.blackness, 1)
	assert near_wheel(v.whiteness, 0.5)
	// A drag on the ring at the centre keeps the hue.
	seg, v = color_wheel_segment_value(ColorWheelValue{30, 0, 0}, math.vec2(0, 0), 200,
		ColorWheelSegment.ring) or { panic('none') }
	assert seg == .ring && v.hue == 30
	assert color_wheel_segment_value(current, math.vec2(0, 0), 0, none) == none
}

fn wheel_pointer(x f32, y f32) picking.Pointer {
	return picking.Pointer{
		position: math.vec2(x, y)
	}
}

// Presses and drags emit `ValueChange[ColorWheelValue]` on the wheel; a drag
// keeps the segment the press landed in (Bevy's `on_pointer_press` and
// `on_drag*`).
fn test_color_wheel_pointer_emits_value_change() {
	mut a := color_wheel_app()
	e := spawn_color_wheel(mut a)
	mut w := a.world_mut()
	inner := w.children(e)[0]
	// A 200 px inner element centred at (100, 100).
	w.insert(inner, ui.ComputedNode{ size: math.vec2(200, 200) }) or { panic(err) }
	w.insert(inner, ui.UiGlobalTransform{
		affine: math.affine2_from_translation(math.vec2(100, 100))
	}) or { panic(err) }
	// A press on the ring, below the centre: hue 90.
	w.trigger(picking.PointerPress{
		entity:  inner
		pointer: wheel_pointer(100, 194)
	})
	mut ch := wheel_changes(a)
	assert ch.values.len == 1
	assert wheel_value_near(ch.values[0], 90, 0, 0)
	assert !ch.finals[0]
	// Dragging stays on the ring, even through the triangle.
	w.trigger(picking.PointerDragStart{
		entity: inner
	})
	w.trigger(picking.PointerDrag{
		entity:  inner
		pointer: wheel_pointer(100, 60)
	})
	w.trigger(picking.PointerDragEnd{
		entity:  inner
		pointer: wheel_pointer(6, 100)
	})
	ch = wheel_changes(a)
	assert ch.values.len == 3
	assert wheel_value_near(ch.values[1], 270, 0, 0)
	assert wheel_value_near(ch.values[2], 180, 0, 0)
	assert ch.finals[2]
	st := w.get[ColorWheelDragState](e) or { panic('none') }
	assert !st.dragging
	assert st.segment == none
	// A press in the triangle centre.
	w.trigger(picking.PointerPress{
		entity:  inner
		pointer: wheel_pointer(100, 100)
	})
	ch = wheel_changes(a)
	assert wheel_value_near(ch.values[3], 0, 1.0 / 3.0, 1.0 / 3.0)
	// A press outside the wheel emits nothing, nor does the drag after it.
	w.trigger(picking.PointerPress{
		entity:  inner
		pointer: wheel_pointer(0, 0)
	})
	w.trigger(picking.PointerDragStart{
		entity: inner
	})
	w.trigger(picking.PointerDrag{
		entity:  inner
		pointer: wheel_pointer(100, 100)
	})
	assert wheel_changes(a).values.len == 4
	w.trigger(picking.PointerCancel{
		entity: inner
	})
	assert !(w.get[ColorWheelDragState](e) or { panic('none') }).dragging
	// A disabled wheel doesn't emit.
	w.insert(e, ui.InteractionDisabled{}) or { panic(err) }
	w.trigger(picking.PointerPress{
		entity:  inner
		pointer: wheel_pointer(100, 100)
	})
	assert wheel_changes(a).values.len == 4
}
