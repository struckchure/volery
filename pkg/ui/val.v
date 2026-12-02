module ui

import volery.pkg.math

// Lengths and rectangles of UI geometry, ported from Bevy 0.20 `bevy_ui/src/geometry.rs`
// (and `BorderRect` from `bevy_sprite`).

// ValKind is the unit of a `Val`.
pub enum ValKind {
	auto
	px
	percent
	vw
	vh
	vmin
	vmax
	em
	rem
}

// Val is a UI length (Bevy's `Val`): `auto`, logical pixels, a percentage of the
// parent, a percentage of the viewport, or a multiple of the font size.
pub struct Val {
pub:
	kind  ValKind
	value f32
}

// val_auto is `Val::Auto`.
pub const val_auto = Val{.auto, 0}

// val_zero is `Val::ZERO` (zero pixels).
pub const val_zero = Val{.px, 0}

// val_max is `Val::MAX`.
pub const val_max = Val{.px, max_f32}

const max_f32 = f32(3.40282347e+38)

// px returns a length in logical pixels.
@[inline]
pub fn px(v f32) Val {
	return Val{.px, v}
}

// percent returns a percentage (100 is the whole) of the parent's size.
@[inline]
pub fn percent(v f32) Val {
	return Val{.percent, v}
}

// vw returns a percentage of the viewport width.
@[inline]
pub fn vw(v f32) Val {
	return Val{.vw, v}
}

// vh returns a percentage of the viewport height.
@[inline]
pub fn vh(v f32) Val {
	return Val{.vh, v}
}

// vmin returns a percentage of the viewport's smaller side.
@[inline]
pub fn vmin(v f32) Val {
	return Val{.vmin, v}
}

// vmax returns a percentage of the viewport's larger side.
@[inline]
pub fn vmax(v f32) Val {
	return Val{.vmax, v}
}

// em returns a multiple of the node's font size.
@[inline]
pub fn em(v f32) Val {
	return Val{.em, v}
}

// rem returns a multiple of the root font size (`RemSize`).
@[inline]
pub fn rem(v f32) Val {
	return Val{.rem, v}
}

// resolve converts to physical pixels; `auto` has no value.
pub fn (v Val) resolve(scale_factor f32, physical_base_value f32, physical_target_size math.Vec2, em_size f32, rem_size f32) ?f32 {
	return match v.kind {
		.percent { physical_base_value * v.value / 100 }
		.px { v.value * scale_factor }
		.vw { physical_target_size.x * v.value / 100 }
		.vh { physical_target_size.y * v.value / 100 }
		.vmin { min_f32(physical_target_size.x, physical_target_size.y) * v.value / 100 }
		.vmax { max_f32_(physical_target_size.x, physical_target_size.y) * v.value / 100 }
		.em { v.value * em_size * scale_factor }
		.rem { v.value * rem_size * scale_factor }
		.auto { none }
	}
}

@[inline]
fn min_f32(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

@[inline]
fn max_f32_(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

@[inline]
fn clamp_f32(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

// Val2 is a 2D length (Bevy's `Val2`).
pub struct Val2 {
pub mut:
	x Val = val_zero
	y Val = val_zero
}

// resolve converts to physical pixels against `base_size`; `auto` is zero.
pub fn (v Val2) resolve(scale_factor f32, base_size math.Vec2, viewport_size math.Vec2, em_size f32, rem_size f32) math.Vec2 {
	return math.vec2(v.x.resolve(scale_factor, base_size.x, viewport_size, em_size, rem_size) or {
		0
	}, v.y.resolve(scale_factor, base_size.y, viewport_size, em_size, rem_size) or { 0 })
}

// UiRect is a length per edge (Bevy's `UiRect`). Fields default to zero.
pub struct UiRect {
pub mut:
	left   Val = val_zero
	right  Val = val_zero
	top    Val = val_zero
	bottom Val = val_zero
}

// ui_rect_all returns a rect with every edge `v`.
pub fn ui_rect_all(v Val) UiRect {
	return UiRect{v, v, v, v}
}

// ui_rect_axes returns a rect with `horizontal` left and right, `vertical` top and bottom.
pub fn ui_rect_axes(horizontal Val, vertical Val) UiRect {
	return UiRect{horizontal, horizontal, vertical, vertical}
}

// ui_rect_horizontal returns a rect with `v` left and right, zero elsewhere.
pub fn ui_rect_horizontal(v Val) UiRect {
	return UiRect{
		left:  v
		right: v
	}
}

// ui_rect_vertical returns a rect with `v` top and bottom, zero elsewhere.
pub fn ui_rect_vertical(v Val) UiRect {
	return UiRect{
		top:    v
		bottom: v
	}
}

// BorderRect is an inset per edge in physical pixels (Bevy's `bevy_sprite::BorderRect`:
// `min_inset` is left/top, `max_inset` right/bottom).
pub struct BorderRect {
pub mut:
	min_inset math.Vec2
	max_inset math.Vec2
}

// + adds two border rects.
pub fn (a BorderRect) + (b BorderRect) BorderRect {
	return BorderRect{a.min_inset + b.min_inset, a.max_inset + b.max_inset}
}

// CornerRadius is the radius of one corner: `x` alone (y `auto`) gives a circular
// corner, both give an elliptical one.
pub struct CornerRadius {
pub mut:
	x Val = val_auto
	y Val = val_auto
}

// corner_radius_zero is a right-angled corner.
pub const corner_radius_zero = CornerRadius{val_zero, val_auto}

// corner_radius_max is a fully rounded corner.
pub const corner_radius_max = CornerRadius{val_max, val_auto}

// resolve returns the corner's radii in physical pixels, clamped to half the size.
pub fn (c CornerRadius) resolve(scale_factor f32, size math.Vec2, viewport_size math.Vec2, em_size f32, rem_size f32) math.Vec2 {
	if c.x.kind == .auto && c.y.kind == .auto {
		return math.vec2(0, 0)
	}
	if c.x.kind == .auto || c.y.kind == .auto {
		radius := if c.x.kind == .auto { c.y } else { c.x }
		m := min_f32(size.x, size.y)
		r := clamp_f32(radius.resolve(scale_factor, m, viewport_size, em_size, rem_size) or {
			0
		}, 0, 0.5 * m)
		return math.vec2(r, r)
	}
	rx := c.x.resolve(scale_factor, size.x, viewport_size, em_size, rem_size) or { 0 }
	ry := c.y.resolve(scale_factor, size.y, viewport_size, em_size, rem_size) or { 0 }
	return math.vec2(clamp_f32(rx, 0, 0.5 * size.x), clamp_f32(ry, 0, 0.5 * size.y))
}

// BorderRadius is the radius of each corner of a node (Bevy's `BorderRadius`).
pub struct BorderRadius {
pub mut:
	top_left     CornerRadius = corner_radius_zero
	top_right    CornerRadius = corner_radius_zero
	bottom_right CornerRadius = corner_radius_zero
	bottom_left  CornerRadius = corner_radius_zero
}

// border_radius_all returns a radius of `v` on every corner.
pub fn border_radius_all(v Val) BorderRadius {
	c := CornerRadius{v, val_auto}
	return BorderRadius{c, c, c, c}
}

// ResolvedBorderRadius holds each corner's radii in physical pixels.
pub struct ResolvedBorderRadius {
pub mut:
	top_left     math.Vec2
	top_right    math.Vec2
	bottom_right math.Vec2
	bottom_left  math.Vec2
}

// resolve resolves every corner against the node size.
pub fn (b BorderRadius) resolve(scale_factor f32, node_size math.Vec2, viewport_size math.Vec2, em_size f32, rem_size f32) ResolvedBorderRadius {
	return ResolvedBorderRadius{
		top_left:     b.top_left.resolve(scale_factor, node_size, viewport_size, em_size,
			rem_size)
		top_right:    b.top_right.resolve(scale_factor, node_size, viewport_size, em_size,
			rem_size)
		bottom_right: b.bottom_right.resolve(scale_factor, node_size, viewport_size,
			em_size, rem_size)
		bottom_left:  b.bottom_left.resolve(scale_factor, node_size, viewport_size, em_size,
			rem_size)
	}
}
