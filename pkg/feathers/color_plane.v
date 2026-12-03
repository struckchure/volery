module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_render.quads
import volery.pkg.ui_widgets

// The Feathers colour plane, ported from Bevy 0.20
// `bevy_feathers/src/controls/color_plane.rs`.
//
// Bevy's `ColorPlaneMaterial` asset (the plane as bind group data selecting a
// shader def, the fixed channel as uniform) is one registered UI material
// per plane, keyed `feathers::color_plane_<plane>` (`material_key`), with the
// fixed channel in `quads.MaterialNode.params[0]`.

const color_plane_thumb_size = f32(10)

// FeathersColorPlane is a colour plane, a 2D picker selecting two components
// of a colour space; the variant says which (Bevy's `FeathersColorPlane`).
//
// The control emits `ui_widgets.ValueChange[math.Vec2T[f32]]` with the x and y
// values, from 0 to 1 (spell the event `math.Vec2T[f32]`, not `math.Vec2`:
// the alias is a different event type to observers, and as a generic argument
// outside this module it hits a compiler bug). It takes a `ColorPlaneValue` (`math.Vec3`) whose `z`
// is the fixed channel of the background gradient. The y component is
// inverted, so that upward movement increases the value. The control does no
// colour space conversions, other than the shader's for the gradient, which
// avoids gimbal lock in cylindrical spaces such as HSL.
pub enum FeathersColorPlane {
	red_green            // red horizontally, green vertically
	red_blue             // red horizontally, blue vertically
	green_blue           // green horizontally, blue vertically
	hue_saturation       // hue horizontally, saturation vertically
	hue_lightness        // hue horizontally, lightness vertically (Bevy's default)
	okhsl_hue_saturation // Okhsl hue horizontally, saturation vertically
	okhsl_hue_lightness  // Okhsl hue horizontally, lightness vertically
}

// all_color_planes lists every plane, in declaration order.
pub const all_color_planes = [FeathersColorPlane.red_green, .red_blue, .green_blue, .hue_saturation,
	.hue_lightness, .okhsl_hue_saturation, .okhsl_hue_lightness]!

// plane_suffix is the plane's short name, `rg` … `okhl`.
fn (p FeathersColorPlane) plane_suffix() string {
	return match p {
		.red_green { 'rg' }
		.red_blue { 'rb' }
		.green_blue { 'gb' }
		.hue_saturation { 'hs' }
		.hue_lightness { 'hl' }
		.okhsl_hue_saturation { 'okhs' }
		.okhsl_hue_lightness { 'okhl' }
	}
}

// material_key returns the key of the plane's UI material,
// `feathers::color_plane_<rg|rb|gb|hs|hl|okhs|okhl>`.
pub fn (p FeathersColorPlane) material_key() string {
	return 'feathers::color_plane_${p.plane_suffix()}'
}

// shader_def returns the shader def selecting the plane in
// `shaders/feathers/color_plane.glsl` (Bevy's `specialize`).
pub fn (p FeathersColorPlane) shader_def() string {
	return 'PLANE_${p.plane_suffix().to_upper()}'
}

// ColorPlaneValue holds the two components of the selected colour, placing
// the thumb, and the `z` value, the fixed channel of the background gradient
// (Bevy's `ColorPlaneValue`).
pub struct ColorPlaneValue {
pub mut:
	value math.Vec3
}

// ColorPlaneInner marks the inner element of the plane (Bevy's
// `ColorPlaneInner`).
struct ColorPlaneInner {}

// ColorPlaneThumb marks the thumb (Bevy's `ColorPlaneThumb`).
struct ColorPlaneThumb {}

// ColorPlaneDragState says whether the plane is being dragged (Bevy's
// `ColorPlaneDragState`).
struct ColorPlaneDragState {
mut:
	dragging bool
}

// ColorPlaneProps are the props of `color_plane` (Bevy writes the plane as
// the scene component's variant, `@FeathersColorPlane::RedBlue`).
@[params]
pub struct ColorPlaneProps {
pub:
	plane FeathersColorPlane = .hue_lightness
}

// color_plane spawns a colour plane (Bevy's `FeathersColorPlane` scene): a
// frame, the inner element drawn by the plane's material, and the thumb.
pub fn color_plane(mut c ecs.Commands, props ColorPlaneProps) ecs.EntityCommands {
	p := c.spawn(ui.Node{
		display:       .flex
		min_height:    ui.px(100)
		align_self:    .stretch
		padding:       ui.ui_rect_all(ui.px(4))
		border_radius: ui.border_radius_all(ui.px(5))
	})
		.insert(props.plane)
		.insert(
		// Bevy's `#[require(ColorPlaneDragState)]` on the enum
		ColorPlaneDragState{})
		.insert(ColorPlaneValue{})
		.insert(ThemeBackgroundColor{tokens.color_plane_bg})
		.insert(pointer_cursor(.crosshair))
	inner := c.spawn(ui.Node{
		align_self: .stretch
		flex_grow:  1
	})
		.insert(ColorPlaneInner{})
		.insert(ecs.ChildOf{p.id()})
	c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.percent(0)
		top:           ui.percent(0)
		width:         ui.px(color_plane_thumb_size)
		height:        ui.px(color_plane_thumb_size)
		border:        ui.ui_rect_all(ui.px(1))
		border_radius: ui.border_radius_all(ui.val_max)
	})
		.insert(ColorPlaneThumb{})
		.insert(ui.border_color_all(palette.white))
		.insert(ui.Outline{
			width:  ui.px(1)
			offset: ui.px(0)
			color:  palette.black
		})
		.insert(picking.pickable_ignore)
		.insert(ui.UiTransform{
			translation: ui.Val2{ui.percent(-50), ui.percent(-50)}
		})
		.insert(ecs.ChildOf{inner.id()})
	return p
}

struct PlaneColorChanged {
	plane ecs.Changed[FeathersColorPlane]
	value ecs.Changed[ColorPlaneValue]
}

struct PlaneColorItem {
	entity  ecs.Entity
	plane   &FeathersColorPlane
	value   &ColorPlaneValue
	changed ecs.Or[PlaneColorChanged]
}

struct FeathersMaterialNodeItem {
mut:
	material ecs.Mut[quads.MaterialNode]
}

// UpdatePlaneColor sets the inner element's material to the plane's, with
// the fixed channel (Bevy's `update_plane_color`).
struct UpdatePlaneColor {
mut:
	q_color_plane   ecs.Query[PlaneColorItem]
	q_children      ecs.Query[FeathersChildrenItem]
	q_material_node ecs.Query[FeathersMaterialNodeItem]
	commands        ecs.Commands
}

fn (mut s UpdatePlaneColor) run() ! {
	for it in s.q_color_plane.iter() {
		// Find the inner entity
		kids := s.q_children.get(it.entity) or { continue }
		if kids.children.entities.len == 0 {
			continue
		}
		inner_ent := kids.children.entities[0]
		key := (*it.plane).material_key()
		fixed := it.value.value.z
		if mut m := s.q_material_node.get_mut(inner_ent) {
			// Node component exists, update it
			cur := m.material.get()
			if cur.material != key || cur.params[0] != fixed {
				mut dst := m.material.get_mut()
				dst.material = key
				dst.params[0] = fixed
			}
		} else {
			// Insert new node component
			s.commands.entity(inner_ent).insert(quads.MaterialNode{
				material: key
				params:   [fixed, f32(0), 0, 0]!
			})
		}
	}
}

struct PlaneThumbItem {
	entity ecs.Entity
	value  &ColorPlaneValue
	plane  ecs.With[FeathersColorPlane]
}

struct FeathersUiTransformItem {
mut:
	transform ecs.Mut[ui.UiTransform]
}

// UpdatePlaneThumbPosition places the thumb at the value (Bevy's
// `update_plane_thumb_position`).
struct UpdatePlaneThumbPosition {
mut:
	q_color_plane   ecs.Query[PlaneThumbItem]
	q_children      ecs.Query[FeathersChildrenItem]
	q_computed_node ecs.Query[FeathersComputedNodeItem]
	q_transform     ecs.Query[FeathersUiTransformItem]
}

fn (mut s UpdatePlaneThumbPosition) run() ! {
	for it in s.q_color_plane.iter() {
		kids := s.q_children.get(it.entity) or { continue }
		if kids.children.entities.len == 0 {
			continue
		}
		inner_ent := kids.children.entities[0]
		inner_kids := s.q_children.get(inner_ent) or { continue }
		if inner_kids.children.entities.len == 0 {
			continue
		}
		thumb_ent := inner_kids.children.entities[0]
		inner_node := s.q_computed_node.get(inner_ent) or { continue }
		mut thumb := s.q_transform.get_mut(thumb_ent) or { continue }
		inner_size := inner_node.node.size.mul_scalar(inner_node.node.inverse_scale_factor)
		if inner_size.x > 0 && inner_size.y > 0 {
			// `ColorPlaneValue` is in channel space, where y increases upward,
			// while the transform is in screen space (+y down), so the y
			// component is inverted.
			v := it.value.value
			translation := ui.Val2{ui.px(v.x * inner_size.x - color_plane_thumb_size * 0.5), ui.px((1 - v.y) * inner_size.y - color_plane_thumb_size * 0.5)}
			if thumb.transform.get().translation != translation {
				thumb.transform.get_mut().translation = translation
			}
		}
	}
}

// FeathersInnerNodeItem is the geometry of a colour plane's or colour wheel's
// inner element, and its parent.
struct FeathersInnerNodeItem {
	node      &ui.ComputedNode
	target    &ui.ComputedUiRenderTargetInfo
	transform &ui.UiGlobalTransform
	parent    &ecs.ChildOf
}

// feathers_ui_scale returns the `UiScale` factor, or 1 without the resource.
fn feathers_ui_scale(r ecs.Res[ui.UiScale]) f32 {
	s := r.opt() or { return 1 }
	return s.scale
}

// color_plane_value_at returns the plane value at `pointer_position`
// (logical pixels), or `none` outside an empty node (the computation of
// Bevy's `emit_color_plane_value_change`).
fn color_plane_value_at(inner &FeathersInnerNodeItem, pointer_position math.Vec2, ui_scale f32) ?math.Vec2 {
	pos := inner.node.normalize_point(inner.transform, pointer_position.mul_scalar(inner.target.scale_factor / ui_scale))?
	x := clamp_unit(pos.x + 0.5)
	y := clamp_unit(pos.y + 0.5)
	// `normalize_point` is in screen space (+y down), while the plane's value
	// is in channel space, where y increases upward.
	return math.vec2(x, 1 - y)
}

fn clamp_unit(v f32) f32 {
	return if v < 0 {
		0
	} else if v > 1 {
		1
	} else {
		v
	}
}

// emit_color_plane_value_change triggers `ValueChange[math.Vec2T[f32]]` on the
// plane (Bevy's `emit_color_plane_value_change`).
fn emit_color_plane_value_change(mut commands ecs.Commands, source ecs.Entity, inner &FeathersInnerNodeItem, pointer_position math.Vec2, ui_scale f32, is_final bool) {
	value := color_plane_value_at(inner, pointer_position, ui_scale) or { return }
	// `math.Vec2T[f32]`, not the `math.Vec2` alias: as a generic argument the
	// alias emits an undefined C type in programs outside this module
	// (pinned compiler bug).
	commands.trigger(ui_widgets.ValueChange[math.Vec2T[f32]]{
		entity:   source
		value:    value
		is_final: is_final
	})
}

struct ColorPlaneInnerItem {
	node      &ui.ComputedNode
	target    &ui.ComputedUiRenderTargetInfo
	transform &ui.UiGlobalTransform
	parent    &ecs.ChildOf
	inner     ecs.With[ColorPlaneInner]
}

fn (it ColorPlaneInnerItem) geometry() FeathersInnerNodeItem {
	return FeathersInnerNodeItem{
		node:      it.node
		target:    it.target
		transform: it.transform
		parent:    it.parent
	}
}

struct ColorPlaneParentItem {
	plane ecs.With[FeathersColorPlane]
	// disabled is Bevy's `Has<InteractionDisabled>`.
	disabled ecs.Has[ui.InteractionDisabled]
mut:
	state ecs.Mut[ColorPlaneDragState]
}

struct ColorPlaneOnPointerPress {
mut:
	ev            ecs.On[picking.PointerPress]
	q_color_plane ecs.Query[ColorPlaneParentItem]
	q_inner       ecs.Query[ColorPlaneInnerItem]
	ui_scale      ecs.Res[ui.UiScale] @[optional]
	commands      ecs.Commands
}

// run emits the value under a press on the inner element (Bevy's
// `on_pointer_press`).
fn (mut o ColorPlaneOnPointerPress) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	plane := o.q_color_plane.get(inner.parent.parent) or { return }
	o.ev.propagate(false)
	if !plane.disabled.value {
		emit_color_plane_value_change(mut o.commands, inner.parent.parent, inner.geometry(),
			o.ev.event().pointer.position, feathers_ui_scale(o.ui_scale), false)
	}
}

struct ColorPlaneInnerParent {
	parent &ecs.ChildOf
	inner  ecs.With[ColorPlaneInner]
}

struct ColorPlaneOnDragStart {
mut:
	ev            ecs.On[picking.PointerDragStart]
	q_color_plane ecs.Query[ColorPlaneParentItem]
	q_inner       ecs.Query[ColorPlaneInnerParent]
}

// run starts a drag (Bevy's `on_drag_start`).
fn (mut o ColorPlaneOnDragStart) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	mut plane := o.q_color_plane.get_mut(inner.parent.parent) or { return }
	o.ev.propagate(false)
	if !plane.disabled.value {
		plane.state.get_mut().dragging = true
	}
}

struct ColorPlaneOnDrag {
mut:
	ev            ecs.On[picking.PointerDrag]
	q_color_plane ecs.Query[ColorPlaneParentItem]
	q_inner       ecs.Query[ColorPlaneInnerItem]
	ui_scale      ecs.Res[ui.UiScale] @[optional]
	commands      ecs.Commands
}

// run emits the value under the pointer while dragging (Bevy's `on_drag`).
fn (mut o ColorPlaneOnDrag) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	plane := o.q_color_plane.get(inner.parent.parent) or { return }
	o.ev.propagate(false)
	if plane.state.get().dragging && !plane.disabled.value {
		emit_color_plane_value_change(mut o.commands, inner.parent.parent, inner.geometry(),
			o.ev.event().pointer.position, feathers_ui_scale(o.ui_scale), false)
	}
}

struct ColorPlaneOnDragEnd {
mut:
	ev            ecs.On[picking.PointerDragEnd]
	q_color_plane ecs.Query[ColorPlaneParentItem]
	q_inner       ecs.Query[ColorPlaneInnerItem]
	ui_scale      ecs.Res[ui.UiScale] @[optional]
	commands      ecs.Commands
}

// run emits the final value and ends the drag (Bevy's `on_drag_end`).
fn (mut o ColorPlaneOnDragEnd) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	mut plane := o.q_color_plane.get_mut(inner.parent.parent) or { return }
	o.ev.propagate(false)
	if plane.state.get().dragging && !plane.disabled.value {
		emit_color_plane_value_change(mut o.commands, inner.parent.parent, inner.geometry(),
			o.ev.event().pointer.position, feathers_ui_scale(o.ui_scale), true)
	}
	plane.state.get_mut().dragging = false
}

struct ColorPlaneOnDragCancel {
mut:
	ev            ecs.On[picking.PointerCancel]
	q_color_plane ecs.Query[ColorPlaneParentItem]
	q_inner       ecs.Query[ColorPlaneInnerParent]
}

// run ends a cancelled drag (Bevy's `on_drag_cancel`).
fn (mut o ColorPlaneOnDragCancel) run() ! {
	inner := o.q_inner.get(o.ev.entity()) or { return }
	mut plane := o.q_color_plane.get_mut(inner.parent.parent) or { return }
	plane.state.get_mut().dragging = false
}

// ColorPlanePlugin registers the plane materials, systems and observers
// (Bevy's `ColorPlanePlugin`).
pub struct ColorPlanePlugin {}

// build registers one UI material per plane, the material and thumb
// systems before layout, and the pointer observers.
pub fn (p ColorPlanePlugin) build(mut a app.App) {
	for plane in all_color_planes {
		a.add_plugins(quads.UiMaterialPlugin{
			key:           plane.material_key()
			shader_module: 'feathers::color_plane'
			defs:          [plane.shader_def()]
		})
	}
	a.add_systems(app.post_update, ecs.chain([
		ecs.system(UpdatePlaneColor{}),
		ecs.system(UpdatePlaneThumbPosition{}),
	]).before(ecs.set(ui.UiSystems.layout)))
	a.add_observer(ecs.observer(ColorPlaneOnPointerPress{}))
	a.add_observer(ecs.observer(ColorPlaneOnDragStart{}))
	a.add_observer(ecs.observer(ColorPlaneOnDrag{}))
	a.add_observer(ecs.observer(ColorPlaneOnDragEnd{}))
	a.add_observer(ecs.observer(ColorPlaneOnDragCancel{}))
}
