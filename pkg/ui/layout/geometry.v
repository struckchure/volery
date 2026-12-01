module layout

import math

// Geometry primitives, ported from Taffy 0.14 `geometry.rs` and `util/math.rs`
// (https://github.com/DioxusLabs/taffy, MIT).
//
// Taffy's `Option<f32>` is represented as an `f32` whose missing value is NaN
// (`none_f32`). `Size<f32>` and `Size<Option<f32>>` are therefore the same V
// type, as are the `Rect` and `Point` variants. The `maybe_*` helpers below
// reproduce Taffy's `MaybeMath` semantics for every operand combination: a
// missing left-hand side stays missing and a missing right-hand side is
// ignored.

// none_f32 marks a missing value (Taffy's `None`).
pub const none_f32 = f32(math.nan())

const inf_f32 = f32(math.inf(1))

const neg_inf_f32 = f32(math.inf(-1))

// is_some reports whether `v` holds a value (is not `none_f32`).
@[inline]
pub fn is_some(v f32) bool {
	return v == v
}

// is_none reports whether `v` is missing (`none_f32`).
@[inline]
pub fn is_none(v f32) bool {
	return v != v
}

// or_f32 returns `v` when it is set, else `alt` (Rust's `Option::or` / `unwrap_or`).
@[inline]
pub fn or_f32(v f32, alt f32) f32 {
	return if v == v { v } else { alt }
}

// f32_max is Rust's `f32::max`: a NaN operand yields the other operand.
@[inline]
pub fn f32_max(a f32, b f32) f32 {
	if a != a {
		return b
	}
	if b != b {
		return a
	}
	return if a > b { a } else { b }
}

// f32_min is Rust's `f32::min`: a NaN operand yields the other operand.
@[inline]
pub fn f32_min(a f32, b f32) f32 {
	if a != a {
		return b
	}
	if b != b {
		return a
	}
	return if a < b { a } else { b }
}

// maybe_min is Taffy's `MaybeMath::maybe_min`.
@[inline]
pub fn maybe_min(a f32, b f32) f32 {
	if a != a || b != b {
		return a
	}
	return if a < b { a } else { b }
}

// maybe_max is Taffy's `MaybeMath::maybe_max`.
@[inline]
pub fn maybe_max(a f32, b f32) f32 {
	if a != a || b != b {
		return a
	}
	return if a > b { a } else { b }
}

// maybe_clamp is Taffy's `MaybeMath::maybe_clamp`: `a.min(max).max(min)`.
@[inline]
pub fn maybe_clamp(a f32, min f32, max f32) f32 {
	if a != a {
		return a
	}
	mut v := a
	if max == max && max < v {
		v = max
	}
	if min == min && min > v {
		v = min
	}
	return v
}

// maybe_add is Taffy's `MaybeMath::maybe_add`.
@[inline]
pub fn maybe_add(a f32, b f32) f32 {
	if b != b {
		return a
	}
	return a + b
}

// maybe_sub is Taffy's `MaybeMath::maybe_sub`.
@[inline]
pub fn maybe_sub(a f32, b f32) f32 {
	if b != b {
		return a
	}
	return a - b
}

// round_f32 is Taffy's rounding: `(value + 0.5).floor()`.
@[inline]
fn round_f32(value f32) f32 {
	return f32(math.floor(f64(value) + 0.5))
}

// is_normal is Rust's `f32::is_normal`.
@[inline]
fn is_normal(v f32) bool {
	bits := math.f32_bits(v)
	exp := (bits >> 23) & 0xff
	return exp != 0 && exp != 0xff
}

// AbsoluteAxis is a horizontal or vertical axis.
pub enum AbsoluteAxis {
	horizontal
	vertical
}

// other_axis returns the perpendicular axis.
pub fn (a AbsoluteAxis) other_axis() AbsoluteAxis {
	return if a == .horizontal { .vertical } else { .horizontal }
}

// Size is a width and height. Either may be `none_f32` (Taffy's `Size<Option<f32>>`).
pub struct Size {
pub mut:
	width  f32
	height f32
}

// size_none is a size with neither axis set (Taffy's `Size::NONE`).
pub const size_none = Size{none_f32, none_f32}

// size_zero is a zero size.
pub const size_zero = Size{0, 0}

// get_abs returns the size in `axis`.
@[inline]
pub fn (s Size) get_abs(axis AbsoluteAxis) f32 {
	return if axis == .horizontal { s.width } else { s.height }
}

// main returns the size along the main axis of `dir`.
@[inline]
pub fn (s Size) main(dir FlexDirection) f32 {
	return if dir.is_row() { s.width } else { s.height }
}

// cross returns the size along the cross axis of `dir`.
@[inline]
pub fn (s Size) cross(dir FlexDirection) f32 {
	return if dir.is_row() { s.height } else { s.width }
}

// set_main sets the size along the main axis of `dir`.
@[inline]
pub fn (mut s Size) set_main(dir FlexDirection, v f32) {
	if dir.is_row() {
		s.width = v
	} else {
		s.height = v
	}
}

// set_cross sets the size along the cross axis of `dir`.
@[inline]
pub fn (mut s Size) set_cross(dir FlexDirection, v f32) {
	if dir.is_row() {
		s.height = v
	} else {
		s.width = v
	}
}

// with_main returns a copy with the main axis of `dir` replaced.
@[inline]
pub fn (s Size) with_main(dir FlexDirection, v f32) Size {
	return if dir.is_row() { Size{v, s.height} } else { Size{s.width, v} }
}

// with_cross returns a copy with the cross axis of `dir` replaced.
@[inline]
pub fn (s Size) with_cross(dir FlexDirection, v f32) Size {
	return if dir.is_row() { Size{s.width, v} } else { Size{v, s.height} }
}

// add adds two sizes component-wise.
@[inline]
pub fn (a Size) + (b Size) Size {
	return Size{a.width + b.width, a.height + b.height}
}

// sub subtracts two sizes component-wise.
@[inline]
pub fn (a Size) - (b Size) Size {
	return Size{a.width - b.width, a.height - b.height}
}

// or fills missing axes from `alt`.
@[inline]
pub fn (s Size) or(alt Size) Size {
	return Size{or_f32(s.width, alt.width), or_f32(s.height, alt.height)}
}

// maybe_min applies `maybe_min` per axis.
@[inline]
pub fn (s Size) maybe_min(o Size) Size {
	return Size{maybe_min(s.width, o.width), maybe_min(s.height, o.height)}
}

// maybe_max applies `maybe_max` per axis.
@[inline]
pub fn (s Size) maybe_max(o Size) Size {
	return Size{maybe_max(s.width, o.width), maybe_max(s.height, o.height)}
}

// maybe_clamp applies `maybe_clamp` per axis.
@[inline]
pub fn (s Size) maybe_clamp(min Size, max Size) Size {
	return Size{maybe_clamp(s.width, min.width, max.width), maybe_clamp(s.height, min.height,
		max.height)}
}

// maybe_add applies `maybe_add` per axis.
@[inline]
pub fn (s Size) maybe_add(o Size) Size {
	return Size{maybe_add(s.width, o.width), maybe_add(s.height, o.height)}
}

// maybe_sub applies `maybe_sub` per axis.
@[inline]
pub fn (s Size) maybe_sub(o Size) Size {
	return Size{maybe_sub(s.width, o.width), maybe_sub(s.height, o.height)}
}

// f32_max applies Rust's `f32::max` per axis.
@[inline]
pub fn (s Size) f32_max(o Size) Size {
	return Size{f32_max(s.width, o.width), f32_max(s.height, o.height)}
}

// both_axis_defined reports whether both axes are set.
@[inline]
pub fn (s Size) both_axis_defined() bool {
	return s.width == s.width && s.height == s.height
}

// maybe_apply_aspect_ratio fills a missing axis from the other one through `ratio`
// (width / height). A `none_f32` ratio leaves the size unchanged.
@[inline]
pub fn (s Size) maybe_apply_aspect_ratio(ratio f32) Size {
	if ratio != ratio {
		return s
	}
	if s.width == s.width && s.height != s.height {
		return Size{s.width, s.width / ratio}
	}
	if s.width != s.width && s.height == s.height {
		return Size{s.height * ratio, s.height}
	}
	return s
}

// size_from_cross returns a size with only the cross axis of `dir` set.
@[inline]
fn size_from_cross(dir FlexDirection, v f32) Size {
	return if dir.is_row() { Size{none_f32, v} } else { Size{v, none_f32} }
}

// Point is a 2D position. Either coordinate may be `none_f32`.
pub struct Point {
pub mut:
	x f32
	y f32
}

// main returns the coordinate along the main axis of `dir`.
@[inline]
pub fn (p Point) main(dir FlexDirection) f32 {
	return if dir.is_row() { p.x } else { p.y }
}

// cross returns the coordinate along the cross axis of `dir`.
@[inline]
pub fn (p Point) cross(dir FlexDirection) f32 {
	return if dir.is_row() { p.y } else { p.x }
}

// Rect holds one value per edge. Values may be `none_f32`.
pub struct Rect {
pub mut:
	left   f32
	right  f32
	top    f32
	bottom f32
}

// rect_zero is a rect with every edge zero.
pub const rect_zero = Rect{0, 0, 0, 0}

// add adds two rects edge-wise.
@[inline]
pub fn (a Rect) + (b Rect) Rect {
	return Rect{a.left + b.left, a.right + b.right, a.top + b.top, a.bottom + b.bottom}
}

// horizontal_axis_sum is `left + right`.
@[inline]
pub fn (r Rect) horizontal_axis_sum() f32 {
	return r.left + r.right
}

// vertical_axis_sum is `top + bottom`.
@[inline]
pub fn (r Rect) vertical_axis_sum() f32 {
	return r.top + r.bottom
}

// sum_axes returns the horizontal and vertical sums as a size.
@[inline]
pub fn (r Rect) sum_axes() Size {
	return Size{r.left + r.right, r.top + r.bottom}
}

// main_axis_sum is the sum of the edges on the main axis of `dir`.
@[inline]
pub fn (r Rect) main_axis_sum(dir FlexDirection) f32 {
	return if dir.is_row() { r.left + r.right } else { r.top + r.bottom }
}

// cross_axis_sum is the sum of the edges on the cross axis of `dir`.
@[inline]
pub fn (r Rect) cross_axis_sum(dir FlexDirection) f32 {
	return if dir.is_row() { r.top + r.bottom } else { r.left + r.right }
}

// main_start is the main-start edge of `dir`.
@[inline]
pub fn (r Rect) main_start(dir FlexDirection) f32 {
	return if dir.is_row() { r.left } else { r.top }
}

// main_end is the main-end edge of `dir`.
@[inline]
pub fn (r Rect) main_end(dir FlexDirection) f32 {
	return if dir.is_row() { r.right } else { r.bottom }
}

// cross_start is the cross-start edge of `dir`.
@[inline]
pub fn (r Rect) cross_start(dir FlexDirection) f32 {
	return if dir.is_row() { r.top } else { r.left }
}

// cross_end is the cross-end edge of `dir`.
@[inline]
pub fn (r Rect) cross_end(dir FlexDirection) f32 {
	return if dir.is_row() { r.bottom } else { r.right }
}

// unwrap_or_zero replaces missing edges with zero.
@[inline]
pub fn (r Rect) unwrap_or_zero() Rect {
	return Rect{or_f32(r.left, 0), or_f32(r.right, 0), or_f32(r.top, 0), or_f32(r.bottom, 0)}
}

// union returns the smallest rect containing both rects.
@[inline]
pub fn (a Rect) union(b Rect) Rect {
	return Rect{
		left:   f32_min(a.left, b.left)
		right:  f32_max(a.right, b.right)
		top:    f32_min(a.top, b.top)
		bottom: f32_max(a.bottom, b.bottom)
	}
}

// RectBool holds a flag per edge.
pub struct RectBool {
pub mut:
	left   bool
	right  bool
	top    bool
	bottom bool
}

// main_start is the main-start edge flag of `dir`.
@[inline]
pub fn (r RectBool) main_start(dir FlexDirection) bool {
	return if dir.is_row() { r.left } else { r.top }
}

// main_end is the main-end edge flag of `dir`.
@[inline]
pub fn (r RectBool) main_end(dir FlexDirection) bool {
	return if dir.is_row() { r.right } else { r.bottom }
}

// cross_start is the cross-start edge flag of `dir`.
@[inline]
pub fn (r RectBool) cross_start(dir FlexDirection) bool {
	return if dir.is_row() { r.top } else { r.left }
}

// cross_end is the cross-end edge flag of `dir`.
@[inline]
pub fn (r RectBool) cross_end(dir FlexDirection) bool {
	return if dir.is_row() { r.bottom } else { r.right }
}

// SizeBool holds a flag per axis.
pub struct SizeBool {
pub mut:
	width  bool
	height bool
}

// with_main returns a copy with the main axis of `dir` replaced.
@[inline]
fn (s SizeBool) with_main(dir FlexDirection, v bool) SizeBool {
	return if dir.is_row() { SizeBool{v, s.height} } else { SizeBool{s.width, v} }
}

// with_cross returns a copy with the cross axis of `dir` replaced.
@[inline]
fn (s SizeBool) with_cross(dir FlexDirection, v bool) SizeBool {
	return if dir.is_row() { SizeBool{s.width, v} } else { SizeBool{v, s.height} }
}

// main returns the main axis flag of `dir`.
@[inline]
fn (s SizeBool) main(dir FlexDirection) bool {
	return if dir.is_row() { s.width } else { s.height }
}

// cross returns the cross axis flag of `dir`.
@[inline]
fn (s SizeBool) cross(dir FlexDirection) bool {
	return if dir.is_row() { s.height } else { s.width }
}

// LineBool is a start and end flag (Taffy's `Line<bool>`).
pub struct LineBool {
pub mut:
	start bool
	end   bool
}

// line_true has both ends set.
pub const line_true = LineBool{true, true}

// line_false has neither end set.
pub const line_false = LineBool{false, false}
