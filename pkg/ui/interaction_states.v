module ui

import volery.pkg.math

// Interaction states, ported from Bevy 0.20 `bevy_ui/src/interaction_states.rs`.
// Widgets set them (the headless `Button` in `volery.pkg.ui_widgets` sets
// `Pressed`); hover comes from picking (`volery.pkg.picking.Hovered`), whose UI
// backend is `picking_backend.v`. The accessibility updates Bevy's hooks make
// arrive with the accessibility tree (Phase 9 T9i).

// InteractionDisabled stops a widget from being pressed or changed (Bevy's
// `InteractionDisabled`).
pub struct InteractionDisabled {}

// Pressed marks a widget held down by a pointer (Bevy's `Pressed`).
pub struct Pressed {}

// Checkable marks a widget that can be checked (Bevy's `Checkable`).
pub struct Checkable {}

// Checked marks a checked widget (Bevy's `Checked`).
pub struct Checked {}

// Selectable marks a widget that can be selected (Bevy's `Selectable`).
pub struct Selectable {}

// Selected marks a selected widget (Bevy's `Selected`).
pub struct Selected {}

// contains_point reports whether `point` (physical pixels) lies inside the node
// drawn with `transform`, rounded corners included (Bevy's
// `ComputedNode::contains_point`).
pub fn (n &ComputedNode) contains_point(transform &UiGlobalTransform, point math.Vec2) bool {
	inverse := transform.try_inverse() or { return false }
	local := inverse.transform_point2(point)
	tb := if local.x < 0 {
		[n.border_radius.top_left, n.border_radius.bottom_left]
	} else {
		[n.border_radius.top_right, n.border_radius.bottom_right]
	}
	r := if local.y < 0 { tb[0] } else { tb[1] }
	corner_to_point := math.vec2(f32_abs(local.x), f32_abs(local.y)) - n.size.mul_scalar(0.5)
	inside_straight_edge := corner_to_point.max_element() < 0
	if !inside_straight_edge || r.x <= 0 || r.y <= 0 {
		return inside_straight_edge
	}
	q := corner_to_point + r
	if q.x <= 0 || q.y <= 0 {
		return true
	}
	d := math.vec2(q.x / r.x, q.y / r.y)
	return d.length_squared() < 1
}

// normalize_point maps `point` (physical pixels) into the node's normalized
// space: its centre at the origin and its corners at ±0.5; `none` for an
// empty node or a singular transform (Bevy's `ComputedNode::normalize_point`).
pub fn (n &ComputedNode) normalize_point(transform &UiGlobalTransform, point math.Vec2) ?math.Vec2 {
	if n.size.x <= 0 || n.size.y <= 0 {
		return none
	}
	inverse := transform.try_inverse()?
	return inverse.transform_point2(point) / n.size
}

fn f32_abs(x f32) f32 {
	return if x < 0 { -x } else { x }
}
