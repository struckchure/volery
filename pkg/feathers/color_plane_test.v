module feathers

import volery.pkg.app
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

// Colour plane tests (Bevy's Feathers has none).

fn color_plane_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	a.init_resource[ColorPlaneChanges]()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

struct ColorPlaneChanges {
mut:
	values []math.Vec2
	finals []bool
}

struct RecordColorPlaneChange {
mut:
	ev      ecs.On[ui_widgets.ValueChange[math.Vec2T[f32]]]
	changes ecs.ResMut[ColorPlaneChanges]
}

fn (mut o RecordColorPlaneChange) run() ! {
	mut ch := o.changes.get_mut()
	ch.values << o.ev.event().value
	ch.finals << o.ev.event().is_final
}

fn spawn_color_plane(mut a app.App, plane FeathersColorPlane) ecs.Entity {
	mut c := a.world_mut().commands()
	p := color_plane(mut c, plane: plane).observe(ecs.observer(RecordColorPlaneChange{})).id()
	a.world_mut().flush_commands()
	return p
}

fn color_plane_inner(w &ecs.World, p ecs.Entity) ecs.Entity {
	return w.children(p)[0]
}

fn plane_variant(w &ecs.World, p ecs.Entity) FeathersColorPlane {
	return *(w.get[FeathersColorPlane](p) or { panic('no plane') })
}

fn plane_changes(a &app.App) ColorPlaneChanges {
	return *a.world().resource[ColorPlaneChanges]()
}

fn test_color_plane_material_keys() {
	assert FeathersColorPlane.red_green.material_key() == 'feathers::color_plane_rg'
	assert FeathersColorPlane.red_blue.material_key() == 'feathers::color_plane_rb'
	assert FeathersColorPlane.green_blue.material_key() == 'feathers::color_plane_gb'
	assert FeathersColorPlane.hue_saturation.material_key() == 'feathers::color_plane_hs'
	assert FeathersColorPlane.hue_lightness.material_key() == 'feathers::color_plane_hl'
	assert FeathersColorPlane.okhsl_hue_saturation.material_key() == 'feathers::color_plane_okhs'
	assert FeathersColorPlane.okhsl_hue_lightness.material_key() == 'feathers::color_plane_okhl'
	assert FeathersColorPlane.okhsl_hue_lightness.shader_def() == 'PLANE_OKHL'
	assert FeathersColorPlane.red_green.shader_def() == 'PLANE_RG'
	assert all_color_planes.len == 7
}

fn test_color_plane_spawns_frame_inner_and_thumb() {
	mut a := color_plane_app()
	mut c := a.world_mut().commands()
	d := color_plane(mut c).id()
	a.world_mut().flush_commands()
	p := spawn_color_plane(mut a, .red_blue)
	w := a.world()
	assert plane_variant(w, d) == .hue_lightness, "Bevy's default plane"
	assert plane_variant(w, p) == .red_blue
	assert w.get[ColorPlaneValue](p)?.value == math.vec3(0, 0, 0)
	assert w.get[ColorPlaneDragState](p) != none
	assert w.get[ThemeBackgroundColor](p)?.token == tokens.color_plane_bg
	cur := w.get[picking.EntityCursor](p)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.crosshair))
	n := w.get[ui.Node](p)?
	assert n.min_height == ui.px(100)
	assert n.padding == ui.ui_rect_all(ui.px(4))
	inner := color_plane_inner(w, p)
	assert w.get[ColorPlaneInner](inner) != none
	assert w.get[ui.Node](inner)?.flex_grow == 1
	thumb := w.children(inner)[0]
	assert w.get[ColorPlaneThumb](thumb) != none
	assert w.get[picking.Pickable](thumb)? == picking.pickable_ignore
	assert w.get[ui.BorderColor](thumb)?.left == palette.white
	assert w.get[ui.Outline](thumb)?.color == palette.black
	tn := w.get[ui.Node](thumb)?
	assert tn.width == ui.px(10) && tn.position_type == .absolute
}

// The inner element gets the plane's material with the fixed channel
// (Bevy's `update_plane_color`).
fn test_color_plane_value_sets_material() {
	mut a := color_plane_app()
	p := spawn_color_plane(mut a, .red_blue)
	a.world_mut().insert(p, ColorPlaneValue{math.vec3(0.2, 0.4, 0.6)}) or { panic(err) }
	a.update()
	inner := color_plane_inner(a.world(), p)
	mut m := a.world().get[quads.MaterialNode](inner)?
	assert m.material == 'feathers::color_plane_rb'
	assert m.params == [f32(0.6), 0, 0, 0]!
	// A new fixed channel updates the existing material node.
	a.world_mut().insert(p, ColorPlaneValue{math.vec3(0.2, 0.4, 0.1)}) or { panic(err) }
	a.update()
	m = a.world().get[quads.MaterialNode](inner)?
	assert m.params[0] == f32(0.1)
	// So does a new plane.
	a.world_mut().insert(p, FeathersColorPlane.okhsl_hue_lightness) or { panic(err) }
	a.update()
	m = a.world().get[quads.MaterialNode](inner)?
	assert m.material == 'feathers::color_plane_okhl'
	assert m.params[0] == f32(0.1)
}

// The thumb sits at x, and at y measured upwards (Bevy's
// `update_plane_thumb_position`).
fn test_color_plane_value_moves_thumb() {
	mut a := color_plane_app()
	p := spawn_color_plane(mut a, .hue_saturation)
	mut w := a.world_mut()
	inner := color_plane_inner(w, p)
	thumb := w.children(inner)[0]
	w.insert(inner, ui.ComputedNode{ size: math.vec2(200, 100) }) or { panic(err) }
	w.insert(p, ColorPlaneValue{math.vec3(0.25, 0.75, 0.5)}) or { panic(err) }
	a.update()
	assert a.world().get[ui.UiTransform](thumb)?.translation == ui.Val2{ui.px(50 - 5), ui.px(25 - 5)}
	// Physical pixels are scaled to logical ones.
	a.world_mut().insert(inner, ui.ComputedNode{
		size:                 math.vec2(400, 200)
		inverse_scale_factor: 0.5
	}) or { panic(err) }
	a.world_mut().insert(p, ColorPlaneValue{math.vec3(1, 0, 0.5)}) or { panic(err) }
	a.update()
	assert a.world().get[ui.UiTransform](thumb)?.translation == ui.Val2{ui.px(200 - 5), ui.px(100 - 5)}
}

fn plane_pointer(x f32, y f32) picking.Pointer {
	return picking.Pointer{
		position: math.vec2(x, y)
	}
}

fn vec2_near(a math.Vec2, b math.Vec2) bool {
	return near_plane(a.x, b.x) && near_plane(a.y, b.y)
}

fn near_plane(a f32, b f32) bool {
	d := a - b
	return d < 0.0001 && d > -0.0001
}

// Presses and drags on the inner element emit `ValueChange[math.Vec2T[f32]]` on the
// plane, with y increasing upwards and values clamped to 0..1 (Bevy's
// `on_pointer_press`, `on_drag*` and `emit_color_plane_value_change`).
fn test_color_plane_pointer_emits_value_change() {
	mut a := color_plane_app()
	p := spawn_color_plane(mut a, .red_green)
	mut w := a.world_mut()
	inner := color_plane_inner(w, p)
	// A 100 px square inner element centred at (50, 50).
	w.insert(inner, ui.ComputedNode{ size: math.vec2(100, 100) }) or { panic(err) }
	w.insert(inner, ui.UiGlobalTransform{
		affine: math.affine2_from_translation(math.vec2(50, 50))
	}) or { panic(err) }
	w.trigger(picking.PointerPress{
		entity:  inner
		pointer: plane_pointer(75, 25)
	})
	mut ch := plane_changes(a)
	assert ch.values.len == 1
	assert vec2_near(ch.values[0], math.vec2(0.75, 0.75))
	assert !ch.finals[0]
	// No drag events are handled before the drag starts.
	w.trigger(picking.PointerDrag{
		entity:  inner
		pointer: plane_pointer(10, 10)
	})
	assert plane_changes(a).values.len == 1
	w.trigger(picking.PointerDragStart{
		entity: inner
	})
	w.trigger(picking.PointerDrag{
		entity:  inner
		pointer: plane_pointer(-20, 120)
	})
	w.trigger(picking.PointerDragEnd{
		entity:  inner
		pointer: plane_pointer(100, 0)
	})
	ch = plane_changes(a)
	assert ch.values.len == 3
	assert vec2_near(ch.values[1], math.vec2(0, 0)), 'clamped'
	assert !ch.finals[1]
	assert vec2_near(ch.values[2], math.vec2(1, 1))
	assert ch.finals[2]
	assert !(w.get[ColorPlaneDragState](p) or { panic('none') }).dragging
	// A cancelled drag stops emitting.
	w.trigger(picking.PointerDragStart{
		entity: inner
	})
	w.trigger(picking.PointerCancel{
		entity: inner
	})
	w.trigger(picking.PointerDrag{
		entity:  inner
		pointer: plane_pointer(50, 50)
	})
	assert plane_changes(a).values.len == 3
	// A disabled plane doesn't emit.
	w.insert(p, ui.InteractionDisabled{}) or { panic(err) }
	w.trigger(picking.PointerPress{
		entity:  inner
		pointer: plane_pointer(50, 50)
	})
	assert plane_changes(a).values.len == 3
	// The UI scale and the target's scale factor convert the pointer position
	// (logical pixels) to physical pixels.
	w.remove[ui.InteractionDisabled](p) or { panic(err) }
	w.insert(inner, ui.ComputedUiRenderTargetInfo{ scale_factor: 2 }) or { panic(err) }
	w.trigger(picking.PointerPress{
		entity:  inner
		pointer: plane_pointer(25, 25)
	})
	ch = plane_changes(a)
	assert vec2_near(ch.values[3], math.vec2(0.5, 0.5))
}
