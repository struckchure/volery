module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_render.quads
import volery.pkg.ui_widgets

// The Feathers colour wheel, ported from Bevy 0.20
// `bevy_feathers/src/controls/color_wheel.rs`.
//
// Bevy's `ColorWheelMaterial` asset (uniform `{ hue, scale }`) is the
// registered UI material `color_wheel_material` with
// `quads.MaterialNode.params` = [hue in degrees, scale factor, 0, 0].

// Constants must be the same as in `shaders/feathers/color_wheel.glsl`
const color_wheel_ring_width = f32(12)
const color_wheel_spacing = f32(4)
const color_wheel_min_height = f32(100)
const color_wheel_padding = f32(4)
const color_wheel_min_diameter = color_wheel_min_height - 2 * color_wheel_padding

const color_wheel_thumb_size = f32(10)

const color_wheel_tau = f32(2 * fmath.pi)

// color_wheel_material is the key of the colour wheel UI material.
pub const color_wheel_material = 'feathers::color_wheel'

// FeathersColorWheel marks a "triangle-in-ring" colour wheel, a 2D picker
// selecting all three components of an HWB colour: a hue ring around a
// triangle whose corners are maximum whiteness, maximum blackness, and zero
// whiteness and blackness (Bevy's `FeathersColorWheel`).
//
// The control emits `ui_widgets.ValueChange[ColorWheelValue]` with the hue,
// whiteness and blackness of the selection. It does no colour space
// conversions, except for display.
pub struct FeathersColorWheel {}

// required adds the drag state (Bevy's `#[require(ColorWheelDragState)]`).
pub fn (w FeathersColorWheel) required() []ecs.Required {
	return [ecs.require(ColorWheelDragState{})]
}

// ColorWheelValue is the selected hue on the ring and the whiteness and
// blackness selected in the triangle (Bevy's `ColorWheelValue`); it is also
// the value of the wheel's `ValueChange`.
pub struct ColorWheelValue {
pub mut:
	hue       f32 // in degrees, in [0, 360)
	whiteness f32 // in [0, 1]
	blackness f32 // in [0, 1]
}

// ColorWheelValue.from_hwba returns the value of an `Hwba` colour (Bevy's
// `ColorWheelValue::from_hwba`).
pub fn ColorWheelValue.from_hwba(hwba color.Hwba) ColorWheelValue {
	return ColorWheelValue{
		hue:       hwba.hue
		whiteness: hwba.whiteness
		blackness: hwba.blackness
	}
}

// ColorWheelValue.from_hsla returns the value of an `Hsla` colour (Bevy's
// `ColorWheelValue::from_hsla`).
pub fn ColorWheelValue.from_hsla(hsla color.Hsla) ColorWheelValue {
	return ColorWheelValue.from_hwba(hsla.to_hwba())
}

// ColorWheelValue.from_hsva returns the value of an `Hsva` colour (Bevy's
// `ColorWheelValue::from_hsva`).
pub fn ColorWheelValue.from_hsva(hsva color.Hsva) ColorWheelValue {
	return ColorWheelValue.from_hwba(hsva.to_hwba())
}

// to_hwba returns the value as an opaque `Hwba` colour (Bevy's
// `ColorWheelValue::to_hwba`).
pub fn (v ColorWheelValue) to_hwba() color.Hwba {
	return color.hwba_hwb(v.hue, v.whiteness, v.blackness)
}

// to_hsla returns the value as an opaque `Hsla` colour (Bevy's
// `ColorWheelValue::to_hsla`).
pub fn (v ColorWheelValue) to_hsla() color.Hsla {
	return v.to_hwba().to_hsla()
}

// to_hsva returns the value as an opaque `Hsva` colour (Bevy's
// `ColorWheelValue::to_hsva`).
pub fn (v ColorWheelValue) to_hsva() color.Hsva {
	return v.to_hwba().to_hsva()
}

// ColorWheelInner marks the inner element of the wheel (Bevy's
// `ColorWheelInner`).
struct ColorWheelInner {}

// ColorWheelTriangleThumb marks the triangle's thumb (Bevy's
// `ColorWheelTriangleThumb`).
struct ColorWheelTriangleThumb {}

// ColorWheelRingThumb marks the ring's thumb (Bevy's `ColorWheelRingThumb`).
struct ColorWheelRingThumb {}

// ColorWheelSegment is the part of the wheel a press or drag interacts with
// (Bevy's `ColorWheelSegment`).
enum ColorWheelSegment {
	ring
	triangle
}

// ColorWheelDragState is the state of a drag: a drag starting in the ring
// only changes the hue, one starting in the triangle only whiteness and
// blackness (Bevy's `ColorWheelDragState`).
struct ColorWheelDragState {
mut:
	segment  ?ColorWheelSegment // the segment the last press landed in
	dragging bool               // whether a drag is in progress
}

// color_wheel spawns a colour wheel (Bevy's `FeathersColorWheel` scene): a
// round frame, the inner element drawn by the wheel material, and the
// triangle and ring thumbs.
pub fn color_wheel(mut c ecs.Commands) ecs.EntityCommands {
	wheel := c.spawn(ui.Node{
		display:       .flex
		min_height:    ui.px(color_wheel_min_height)
		aspect_ratio:  1
		flex_grow:     0
		flex_shrink:   1
		align_self:    .flex_start
		padding:       ui.ui_rect_all(ui.px(color_wheel_padding))
		border_radius: ui.border_radius_all(ui.percent(50))
	})
		.insert(FeathersColorWheel{})
		.insert(ColorWheelValue{})
		.insert(ThemeBackgroundColor{tokens.color_plane_bg})
		.insert(pointer_cursor(.crosshair))
	inner := c.spawn(ui.Node{
		align_self: .stretch
		flex_grow:  1
	})
		.insert(ColorWheelInner{})
		.insert(ecs.ChildOf{wheel.id()})
	color_wheel_thumb(mut c).insert(ColorWheelTriangleThumb{}).insert(ecs.ChildOf{inner.id()})
	color_wheel_thumb(mut c).insert(ColorWheelRingThumb{}).insert(ecs.ChildOf{inner.id()})
	return wheel
}

fn color_wheel_thumb(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.percent(0)
		top:           ui.percent(0)
		width:         ui.px(color_wheel_thumb_size)
		height:        ui.px(color_wheel_thumb_size)
		border:        ui.ui_rect_all(ui.px(1))
		border_radius: ui.border_radius_all(ui.val_max)
	})
		.insert(ui.border_color_all(palette.white))
		.insert(ui.Outline{
			width:  ui.px(1)
			offset: ui.px(0)
			color:  palette.black
		})
		.insert(picking.pickable_ignore)
}

// triangle_corners returns the positions of the triangle's corners for a
// hue, relative to the centre (Bevy's `triangle_corners`): the hue point,
// the white point and the black point.
fn triangle_corners(hue_angle f32, triangle_radius f32) (math.Vec2, math.Vec2, math.Vec2) {
	return math.vec2_from_angle(hue_angle).mul_scalar(triangle_radius), math.vec2_from_angle(hue_angle +
		color_wheel_tau / 3).mul_scalar(triangle_radius), math.vec2_from_angle(hue_angle - color_wheel_tau / 3).mul_scalar(triangle_radius)
}

fn deg_to_rad(d f32) f32 {
	return d * f32(fmath.pi / 180)
}

// color_wheel_thumb_positions returns the centres of the triangle and ring
// thumbs, in logical pixels from the inner node's top-left corner, for an
// inner node of `size` logical pixels (the layout part of Bevy's
// `update_wheel_color`); `none` for an empty node.
fn color_wheel_thumb_positions(value ColorWheelValue, size math.Vec2) ?(math.Vec2, math.Vec2) {
	// Ensure square aspect ratio.
	mut min_side := size.min_element()
	if min_side <= 0 {
		return none
	}
	if min_side < color_wheel_min_diameter {
		min_side = color_wheel_min_diameter
	}
	center := size.mul_scalar(0.5)
	// Position the triangle thumb relative to the corners.
	hue_angle := deg_to_rad(value.hue)
	triangle_radius := min_side * 0.5 - (color_wheel_ring_width + 2 * color_wheel_spacing)
	hue_point, white_point, black_point := triangle_corners(hue_angle, triangle_radius)
	offset := hue_point + (white_point - hue_point).mul_scalar(value.whiteness) +
		(black_point - hue_point).mul_scalar(value.blackness)
	// Position ring thumb centred in the ring width and at the hue value.
	ring_offset := math.vec2_from_angle(hue_angle).mul_scalar((min_side - color_wheel_ring_width) * 0.5)
	return center + offset, center + ring_offset
}

struct WheelColorItem {
	entity ecs.Entity
	value  &ColorWheelValue
	wheel  ecs.With[FeathersColorWheel]
}

struct FeathersRenderTargetItem {
	info &ui.ComputedUiRenderTargetInfo
}

// UpdateWheelColor sets the inner element's material values and places the
// thumbs (Bevy's `update_wheel_color`). Bevy skips the thumbs unless the
// value or the layout changed; Volery recomputes them and writes only
// changes.
struct UpdateWheelColor {
mut:
	q_color_wheel   ecs.Query[WheelColorItem]
	q_children      ecs.Query[FeathersChildrenItem]
	q_info          ecs.Query[FeathersRenderTargetItem]
	q_material_node ecs.Query[FeathersMaterialNodeItem]
	q_computed_node ecs.Query[FeathersComputedNodeItem]
	q_transform     ecs.Query[FeathersUiTransformItem]
	commands        ecs.Commands
}

fn (mut s UpdateWheelColor) run() ! {
	for it in s.q_color_wheel.iter() {
		// Find the inner entity
		kids := s.q_children.get(it.entity) or { continue }
		if kids.children.entities.len == 0 {
			continue
		}
		inner_ent := kids.children.entities[0]
		// Scale computed for the current frame in `UiSystems.propagate`
		info := s.q_info.get(inner_ent) or { continue }
		scale := info.info.scale_factor
		hue := it.value.hue
		if mut m := s.q_material_node.get_mut(inner_ent) {
			// Node component exists, update it
			cur := m.material.get()
			if cur.material != color_wheel_material || cur.params[0] != hue
				|| cur.params[1] != scale {
				mut dst := m.material.get_mut()
				dst.material = color_wheel_material
				dst.params[0] = hue
				dst.params[1] = scale
			}
		} else {
			// Insert new node component
			s.commands.entity(inner_ent).insert(quads.MaterialNode{
				material: color_wheel_material
				params:   [hue, scale, 0, 0]!
			})
		}
		inner_node := s.q_computed_node.get(inner_ent) or { continue }
		inner_kids := s.q_children.get(inner_ent) or { continue }
		// Get size in logical pixels to account for screen scaling.
		size := inner_node.node.size.mul_scalar(inner_node.node.inverse_scale_factor)
		triangle_pos, ring_pos := color_wheel_thumb_positions(*it.value, size) or { continue }
		ents := inner_kids.children.entities
		if ents.len > 0 {
			position_thumb(mut s.q_transform, ents[0], triangle_pos)
		}
		if ents.len > 1 {
			position_thumb(mut s.q_transform, ents[1], ring_pos)
		}
	}
}

// position_thumb centres a thumb on `position`, in logical pixels from the
// inner node's top-left corner (Bevy's `position_thumb`).
fn position_thumb(mut q ecs.Query[FeathersUiTransformItem], thumb_ent ecs.Entity, position math.Vec2) {
	mut t := q.get_mut(thumb_ent) or { return }
	translation := ui.Val2{ui.px(position.x - color_wheel_thumb_size * 0.5), ui.px(position.y - color_wheel_thumb_size * 0.5)}
	if t.transform.get().translation != translation {
		t.transform.get_mut().translation = translation
	}
}

// get_segment_value returns the segment a pointer position (logical pixels)
// hits and the value the wheel would take there (Bevy's
// `get_segment_value`). With `drag_segment`, the value is computed for that
// segment wherever the pointer is.
fn get_segment_value(current ColorWheelValue, inner &FeathersInnerNodeItem, pointer_position math.Vec2, ui_scale f32, drag_segment ?ColorWheelSegment) ?(ColorWheelSegment, ColorWheelValue) {
	inverse_transform := inner.transform.try_inverse()?
	inverse_scale := inner.node.inverse_scale_factor
	local := inverse_transform.transform_point2(pointer_position.mul_scalar(inner.target.scale_factor / ui_scale)).mul_scalar(inverse_scale)
	return color_wheel_segment_value(current, local, inner.node.size.min_element() * inverse_scale,
		drag_segment)
}

// color_wheel_segment_value is `get_segment_value` for a point `local`
// relative to the inner node's centre, in logical pixels, on an inner node
// whose smaller side is `min_side` logical pixels.
fn color_wheel_segment_value(current ColorWheelValue, local math.Vec2, min_side_ f32, drag_segment ?ColorWheelSegment) ?(ColorWheelSegment, ColorWheelValue) {
	if min_side_ <= 0 {
		return none
	}
	min_side := if min_side_ < color_wheel_min_diameter {
		color_wheel_min_diameter
	} else {
		min_side_
	}
	pos := local.div_scalar(min_side)
	radial := pos.length()
	triangle_radius := 0.5 - (color_wheel_ring_width + 2 * color_wheel_spacing) / min_side
	// Select segment based on distance from center, with SPACING pixels of
	// wiggle room.
	spacing := color_wheel_spacing / min_side
	segment := if s := drag_segment {
		s
	} else if radial <= triangle_radius + spacing {
		ColorWheelSegment.triangle
	} else if radial <= 0.5 + spacing {
		ColorWheelSegment.ring
	} else {
		return none
	}
	value := match segment {
		.ring {
			// Keep the current hue when radial is 0.
			if radial > 0 {
				mut angle := f32(fmath.atan2(pos.y, pos.x))
				angle = f32(fmath.fmod(angle, color_wheel_tau))
				if angle < 0 {
					angle += color_wheel_tau
				}
				ColorWheelValue{
					...current
					hue: angle * f32(180 / fmath.pi)
				}
			} else {
				current
			}
		}
		.triangle {
			hue_angle := deg_to_rad(current.hue)
			hue_point, white_point, black_point := triangle_corners(hue_angle, triangle_radius)
			area := perp_dot(white_point - hue_point, black_point - hue_point)
			mut whiteness := perp_dot(pos - hue_point, black_point - hue_point) / area
			mut blackness := perp_dot(white_point - hue_point, pos - hue_point) / area
			// Clamp positions outside the triangle
			whiteness = clamp_unit(whiteness)
			blackness = clamp_unit(blackness)
			wb := whiteness + blackness
			if wb > 1 {
				whiteness /= wb
				blackness /= wb
			}
			ColorWheelValue{
				hue:       current.hue
				whiteness: whiteness
				blackness: blackness
			}
		}
	}
	return segment, value
}

fn perp_dot(a math.Vec2, b math.Vec2) f32 {
	return a.x * b.y - a.y * b.x
}

// emit_color_wheel_value_change triggers `ValueChange[ColorWheelValue]` on
// the wheel (Bevy's `emit_color_wheel_value_change`).
fn emit_color_wheel_value_change(mut commands ecs.Commands, source ecs.Entity, value ColorWheelValue, is_final bool) {
	commands.trigger(ui_widgets.ValueChange[ColorWheelValue]{
		entity:   source
		value:    value
		is_final: is_final
	})
}

struct ColorWheelInnerItem {
	node      &ui.ComputedNode
	target    &ui.ComputedUiRenderTargetInfo
	transform &ui.UiGlobalTransform
	parent    &ecs.ChildOf
	inner     ecs.With[ColorWheelInner]
}

fn (it ColorWheelInnerItem) geometry() FeathersInnerNodeItem {
	return FeathersInnerNodeItem{
		node:      it.node
		target:    it.target
		transform: it.transform
		parent:    it.parent
	}
}

struct ColorWheelInnerParent {
	parent &ecs.ChildOf
	inner  ecs.With[ColorWheelInner]
}

struct ColorWheelParentItem {
	value    &ColorWheelValue
	wheel    ecs.With[FeathersColorWheel]
	disabled ecs.Has[ui.InteractionDisabled]
mut:
	state ecs.Mut[ColorWheelDragState]
}

struct ColorWheelOnPointerPress {
mut:
	ev            ecs.On[picking.PointerPress]
	q_color_wheel ecs.Query[ColorWheelParentItem]
	q_inner       ecs.Query[ColorWheelInnerItem]
	ui_scale      ecs.Res[ui.UiScale] @[optional]
	commands      ecs.Commands
}

// run records the pressed segment and emits its value (Bevy's
// `on_pointer_press`).
fn (mut o ColorWheelOnPointerPress) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	parent := inner.parent.parent
	mut wheel := o.q_color_wheel.get_mut(parent) or { return }
	o.ev.propagate(false)
	if wheel.disabled.value {
		return
	}
	segment, new_value := get_segment_value(*wheel.value, inner.geometry(), o.ev.event().pointer.position,
		feathers_ui_scale(o.ui_scale), none) or {
		wheel.state.get_mut().segment = none
		return
	}
	wheel.state.get_mut().segment = segment
	emit_color_wheel_value_change(mut o.commands, parent, new_value, false)
}

struct ColorWheelOnDragStart {
mut:
	ev            ecs.On[picking.PointerDragStart]
	q_color_wheel ecs.Query[ColorWheelParentItem]
	q_inner       ecs.Query[ColorWheelInnerParent]
}

// run starts a drag (Bevy's `on_drag_start`).
fn (mut o ColorWheelOnDragStart) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	mut wheel := o.q_color_wheel.get_mut(inner.parent.parent) or { return }
	o.ev.propagate(false)
	if !wheel.disabled.value {
		wheel.state.get_mut().dragging = true
	}
}

struct ColorWheelOnDrag {
mut:
	ev            ecs.On[picking.PointerDrag]
	q_color_wheel ecs.Query[ColorWheelParentItem]
	q_inner       ecs.Query[ColorWheelInnerItem]
	ui_scale      ecs.Res[ui.UiScale] @[optional]
	commands      ecs.Commands
}

// run emits the dragged segment's value under the pointer (Bevy's
// `on_drag`).
fn (mut o ColorWheelOnDrag) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	parent := inner.parent.parent
	wheel := o.q_color_wheel.get(parent) or { return }
	o.ev.propagate(false)
	state := wheel.state.get()
	if !state.dragging || wheel.disabled.value {
		return
	}
	segment := state.segment or { return }
	_, new_value := get_segment_value(*wheel.value, inner.geometry(), o.ev.event().pointer.position,
		feathers_ui_scale(o.ui_scale), segment) or { return }
	emit_color_wheel_value_change(mut o.commands, parent, new_value, false)
}

struct ColorWheelOnDragEnd {
mut:
	ev            ecs.On[picking.PointerDragEnd]
	q_color_wheel ecs.Query[ColorWheelParentItem]
	q_inner       ecs.Query[ColorWheelInnerItem]
	ui_scale      ecs.Res[ui.UiScale] @[optional]
	commands      ecs.Commands
}

// run emits the final value and ends the drag (Bevy's `on_drag_end`).
fn (mut o ColorWheelOnDragEnd) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	parent := inner.parent.parent
	mut wheel := o.q_color_wheel.get_mut(parent) or { return }
	o.ev.propagate(false)
	state := wheel.state.get()
	if state.dragging && !wheel.disabled.value {
		if segment := state.segment {
			emit_final_wheel_value(mut o.commands, parent, *wheel.value, inner.geometry(),
				o.ev.event().pointer.position, feathers_ui_scale(o.ui_scale), segment)
		}
	}
	mut st := wheel.state.get_mut()
	st.segment = none
	st.dragging = false
}

fn emit_final_wheel_value(mut commands ecs.Commands, parent ecs.Entity, current ColorWheelValue, inner &FeathersInnerNodeItem, pointer_position math.Vec2, ui_scale f32, segment ColorWheelSegment) {
	_, new_value := get_segment_value(current, inner, pointer_position, ui_scale, segment) or {
		return
	}
	emit_color_wheel_value_change(mut commands, parent, new_value, true)
}

struct ColorWheelOnDragCancel {
mut:
	ev            ecs.On[picking.PointerCancel]
	q_color_wheel ecs.Query[ColorWheelParentItem]
	q_inner       ecs.Query[ColorWheelInnerParent]
}

// run ends a cancelled drag (Bevy's `on_drag_cancel`).
fn (mut o ColorWheelOnDragCancel) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	mut wheel := o.q_color_wheel.get_mut(inner.parent.parent) or { return }
	mut st := wheel.state.get_mut()
	st.segment = none
	st.dragging = false
}

// ColorWheelPlugin registers the wheel material, system and observers
// (Bevy's `ColorWheelPlugin`).
pub struct ColorWheelPlugin {}

// build registers the material, `UpdateWheelColor` after propagation and
// before layout (so thumbs stay inside the ring and triangle on the next
// frame when scale or layout change), and the pointer observers.
pub fn (p ColorWheelPlugin) build(mut a app.App) {
	a.add_plugins(quads.UiMaterialPlugin{
		key:           color_wheel_material
		shader_module: 'feathers::color_wheel'
	})
	a.add_systems(app.post_update, ecs.system(UpdateWheelColor{}).after(ecs.set(ui.UiSystems.propagate)).before(ecs.set(ui.UiSystems.layout)))
	a.add_observer(ecs.observer(ColorWheelOnPointerPress{}))
	a.add_observer(ecs.observer(ColorWheelOnDragStart{}))
	a.add_observer(ecs.observer(ColorWheelOnDrag{}))
	a.add_observer(ecs.observer(ColorWheelOnDragEnd{}))
	a.add_observer(ecs.observer(ColorWheelOnDragCancel{}))
}
