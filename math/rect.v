// Bevy 0.20's axis-aligned rectangles (bevy_math/src/rects/rect.rs,
// irect.rs, urect.rs): `Rect` over f32, `IRect` over i32, `URect` over u32,
// each stored as its `min` and `max` corners. Conventions: math/README.md.
module math

// Rect is an axis-aligned rectangle in f32 coordinates (Bevy's `Rect`).
// `min` and `max` are the corners; `is_empty` holds when min ≥ max on an axis.
pub struct Rect {
pub mut:
	min Vec2
	max Vec2
}

// IRect is an axis-aligned rectangle in i32 coordinates (Bevy's `IRect`).
pub struct IRect {
pub mut:
	min IVec2
	max IVec2
}

// URect is an axis-aligned rectangle in u32 coordinates (Bevy's `URect`).
pub struct URect {
pub mut:
	min UVec2
	max UVec2
}

// rect_empty is the empty rectangle: min at +∞, max at -∞, so a union with
// anything gives that thing.
pub const rect_empty = Rect{
	min: vec2_infinity
	max: vec2_neg_infinity
}

// irect_empty is the empty rectangle: min at i32::MAX, max at i32::MIN.
pub const irect_empty = IRect{
	min: ivec2_max
	max: ivec2_min
}

// urect_empty is the empty rectangle: min at u32::MAX, max at 0.
pub const urect_empty = URect{
	min: uvec2_max
	max: uvec2_min
}

// rust_min_f32 is Rust's `f32::min`: the smaller value, ignoring a NaN.
fn rust_min_f32(a f32, b f32) f32 {
	if s_is_nan(a) {
		return b
	}
	if s_is_nan(b) {
		return a
	}
	return if a < b { a } else { b }
}

// rust_max_f32 is Rust's `f32::max`: the larger value, ignoring a NaN.
fn rust_max_f32(a f32, b f32) f32 {
	if s_is_nan(a) {
		return b
	}
	if s_is_nan(b) {
		return a
	}
	return if a > b { a } else { b }
}

// --- Rect ------------------------------------------------------------------------

// rect creates a rectangle from two opposite corners (x0, y0) and (x1, y1),
// in any order (Bevy's `Rect::new`).
pub fn rect(x0 f32, y0 f32, x1 f32, y1 f32) Rect {
	return rect_from_corners(Vec2{x0, y0}, Vec2{x1, y1})
}

// rect_from_corners creates a rectangle from two opposite corners in any order.
pub fn rect_from_corners(p0 Vec2, p1 Vec2) Rect {
	return Rect{
		min: Vec2{rust_min_f32(p0.x, p1.x), rust_min_f32(p0.y, p1.y)}
		max: Vec2{rust_max_f32(p0.x, p1.x), rust_max_f32(p0.y, p1.y)}
	}
}

// rect_from_center_size creates a rectangle from its center and size; panics
// if a size component is negative, as Bevy's `assert!` does.
pub fn rect_from_center_size(origin Vec2, size Vec2) Rect {
	if !(0 <= size.x && 0 <= size.y) {
		panic('Rect size must be positive')
	}
	return rect_from_center_half_size(origin, Vec2{f32(0.5) * size.x, f32(0.5) * size.y})
}

// rect_from_center_half_size creates a rectangle from its center and half
// size; panics if a half-size component is negative.
pub fn rect_from_center_half_size(origin Vec2, half_size Vec2) Rect {
	if !(0 <= half_size.x && 0 <= half_size.y) {
		panic('Rect half_size must be positive')
	}
	return Rect{
		min: Vec2{origin.x - half_size.x, origin.y - half_size.y}
		max: Vec2{origin.x + half_size.x, origin.y + half_size.y}
	}
}

// is_empty reports whether the rectangle has no area (min ≥ max on an axis).
pub fn (r Rect) is_empty() bool {
	return r.min.x >= r.max.x || r.min.y >= r.max.y
}

// width returns max.x - min.x.
pub fn (r Rect) width() f32 {
	return r.max.x - r.min.x
}

// height returns max.y - min.y.
pub fn (r Rect) height() f32 {
	return r.max.y - r.min.y
}

// size returns (width, height).
pub fn (r Rect) size() Vec2 {
	return Vec2{r.max.x - r.min.x, r.max.y - r.min.y}
}

// half_size returns half of (width, height).
pub fn (r Rect) half_size() Vec2 {
	size := r.size()
	return Vec2{f32(0.5) * size.x, f32(0.5) * size.y}
}

// center returns the center point.
pub fn (r Rect) center() Vec2 {
	return Vec2{f32(0.5) * (r.min.x + r.max.x), f32(0.5) * (r.min.y + r.max.y)}
}

// translate returns the rectangle moved by `offset`.
pub fn (r Rect) translate(offset Vec2) Rect {
	return Rect{
		min: Vec2{r.min.x + offset.x, r.min.y + offset.y}
		max: Vec2{r.max.x + offset.x, r.max.y + offset.y}
	}
}

// contains reports whether `point` is inside the rectangle or on its edge.
pub fn (r Rect) contains(point Vec2) bool {
	return r.min.x <= point.x && point.x <= r.max.x && r.min.y <= point.y && point.y <= r.max.y
}

// clamp_point returns the point inside the rectangle closest to `point`.
pub fn (r Rect) clamp_point(point Vec2) Vec2 {
	return point.clamp(r.min, r.max)
}

// union returns the smallest rectangle containing both.
pub fn (r Rect) union(other Rect) Rect {
	min_x := rust_min_f32(r.min.x, other.min.x)
	min_y := rust_min_f32(r.min.y, other.min.y)
	max_x := rust_max_f32(r.max.x, other.max.x)
	max_y := rust_max_f32(r.max.y, other.max.y)
	return Rect{
		min: Vec2{min_x, min_y}
		max: Vec2{max_x, max_y}
	}
}

// union_point returns the smallest rectangle containing the rectangle and `other`.
pub fn (r Rect) union_point(other Vec2) Rect {
	min_x := rust_min_f32(r.min.x, other.x)
	min_y := rust_min_f32(r.min.y, other.y)
	max_x := rust_max_f32(r.max.x, other.x)
	max_y := rust_max_f32(r.max.y, other.y)
	return Rect{
		min: Vec2{min_x, min_y}
		max: Vec2{max_x, max_y}
	}
}

// intersect returns the overlap; empty (zero width or height) when the
// rectangles are disjoint.
pub fn (r Rect) intersect(other Rect) Rect {
	min_x := rust_max_f32(r.min.x, other.min.x)
	min_y := rust_max_f32(r.min.y, other.min.y)
	max_x := rust_min_f32(r.max.x, other.max.x)
	max_y := rust_min_f32(r.max.y, other.max.y)
	// Collapse min over max so width() and height() are never negative.
	collapsed_min_x := rust_min_f32(min_x, max_x)
	collapsed_min_y := rust_min_f32(min_y, max_y)
	return Rect{
		min: Vec2{collapsed_min_x, collapsed_min_y}
		max: Vec2{max_x, max_y}
	}
}

// inflate grows the rectangle by `expansion` on every side (shrinks if
// negative, collapsing to zero size rather than inverting).
pub fn (r Rect) inflate(expansion f32) Rect {
	min_x := r.min.x - expansion
	min_y := r.min.y - expansion
	max_x := r.max.x + expansion
	max_y := r.max.y + expansion
	// Collapse min over max so width() and height() are never negative.
	collapsed_min_x := rust_min_f32(min_x, max_x)
	collapsed_min_y := rust_min_f32(min_y, max_y)
	return Rect{
		min: Vec2{collapsed_min_x, collapsed_min_y}
		max: Vec2{max_x, max_y}
	}
}

// normalize expresses the rectangle in coordinates relative to `other`,
// where `other` spans [0, 1] on both axes.
pub fn (r Rect) normalize(other Rect) Rect {
	outer_size := other.size()
	min_x := (r.min.x - other.min.x) / outer_size.x
	min_y := (r.min.y - other.min.y) / outer_size.y
	max_x := (r.max.x - other.min.x) / outer_size.x
	max_y := (r.max.y - other.min.y) / outer_size.y
	return Rect{
		min: Vec2{min_x, min_y}
		max: Vec2{max_x, max_y}
	}
}

// area returns width × height.
pub fn (r Rect) area() f32 {
	return r.width() * r.height()
}

// as_irect converts with Rust's `as` (truncating, saturating).
pub fn (r Rect) as_irect() IRect {
	return irect_from_corners(r.min.as_ivec2(), r.max.as_ivec2())
}

// as_urect converts with Rust's `as` (truncating, saturating at 0).
pub fn (r Rect) as_urect() URect {
	return urect_from_corners(r.min.as_uvec2(), r.max.as_uvec2())
}

// str formats as `Rect { min: [x, y], max: [x, y] }`.
pub fn (r Rect) str() string {
	return 'Rect { min: ${r.min}, max: ${r.max} }'
}

// --- IRect -----------------------------------------------------------------------

// irect creates a rectangle from two opposite corners in any order (Bevy's
// `IRect::new`).
pub fn irect(x0 i32, y0 i32, x1 i32, y1 i32) IRect {
	return irect_from_corners(IVec2{x0, y0}, IVec2{x1, y1})
}

// irect_from_corners creates a rectangle from two opposite corners in any order.
pub fn irect_from_corners(p0 IVec2, p1 IVec2) IRect {
	return IRect{
		min: p0.min(p1)
		max: p0.max(p1)
	}
}

// irect_from_center_size creates a rectangle from its center and size; an
// odd size is rounded down (size / 2 on each side). Debug builds panic on a
// negative size, as Bevy's `debug_assert!` does.
pub fn irect_from_center_size(origin IVec2, size IVec2) IRect {
	$if !prod {
		if !size.cmpge(ivec2_zero).all() {
			panic('IRect size must be positive')
		}
	}
	half_size := size.div_scalar(2)
	return irect_from_center_half_size(origin, half_size)
}

// irect_from_center_half_size creates a rectangle from its center and half
// size; panics on a negative half size.
pub fn irect_from_center_half_size(origin IVec2, half_size IVec2) IRect {
	if !half_size.cmpge(ivec2_zero).all() {
		panic('IRect half_size must be positive')
	}
	return IRect{
		min: origin - half_size
		max: origin + half_size
	}
}

// is_empty reports whether the rectangle has no area (min ≥ max on an axis).
pub fn (r IRect) is_empty() bool {
	return r.min.cmpge(r.max).any()
}

// width returns max.x - min.x.
pub fn (r IRect) width() i32 {
	return r.max.x - r.min.x
}

// height returns max.y - min.y.
pub fn (r IRect) height() i32 {
	return r.max.y - r.min.y
}

// size returns (width, height).
pub fn (r IRect) size() IVec2 {
	return r.max - r.min
}

// half_size returns size / 2, rounded toward zero.
pub fn (r IRect) half_size() IVec2 {
	return r.size().div_scalar(2)
}

// center returns (min + max) / 2, rounded toward zero.
pub fn (r IRect) center() IVec2 {
	return (r.min + r.max).div_scalar(2)
}

// contains reports whether `point` is inside the rectangle or on its edge.
pub fn (r IRect) contains(point IVec2) bool {
	return point.cmpge(r.min).bitand(point.cmple(r.max)).all()
}

// union returns the smallest rectangle containing both.
pub fn (r IRect) union(other IRect) IRect {
	return IRect{
		min: r.min.min(other.min)
		max: r.max.max(other.max)
	}
}

// union_point returns the smallest rectangle containing the rectangle and `other`.
pub fn (r IRect) union_point(other IVec2) IRect {
	return IRect{
		min: r.min.min(other)
		max: r.max.max(other)
	}
}

// intersect returns the overlap; empty when the rectangles are disjoint.
pub fn (r IRect) intersect(other IRect) IRect {
	mut res := IRect{
		min: r.min.max(other.min)
		max: r.max.min(other.max)
	}
	// Collapse min over max so width() and height() are never negative.
	res.min = res.min.min(res.max)
	return res
}

// inflate grows the rectangle by `expansion` on every side (shrinks if
// negative, collapsing to zero size rather than inverting).
pub fn (r IRect) inflate(expansion i32) IRect {
	mut res := IRect{
		min: r.min.sub_scalar(expansion)
		max: r.max.add_scalar(expansion)
	}
	// Collapse min over max so width() and height() are never negative.
	res.min = res.min.min(res.max)
	return res
}

// as_rect converts to f32 coordinates.
pub fn (r IRect) as_rect() Rect {
	return rect_from_corners(r.min.as_vec2(), r.max.as_vec2())
}

// as_urect converts with Rust's `as` (negative components wrap, as Rust's
// `i32 as u32` does).
pub fn (r IRect) as_urect() URect {
	return urect_from_corners(r.min.as_uvec2(), r.max.as_uvec2())
}

// str formats as `IRect { min: [x, y], max: [x, y] }`.
pub fn (r IRect) str() string {
	return 'IRect { min: ${r.min}, max: ${r.max} }'
}

// --- URect -----------------------------------------------------------------------

// urect creates a rectangle from two opposite corners in any order (Bevy's
// `URect::new`).
pub fn urect(x0 u32, y0 u32, x1 u32, y1 u32) URect {
	return urect_from_corners(UVec2{x0, y0}, UVec2{x1, y1})
}

// urect_from_corners creates a rectangle from two opposite corners in any order.
pub fn urect_from_corners(p0 UVec2, p1 UVec2) URect {
	return URect{
		min: p0.min(p1)
		max: p0.max(p1)
	}
}

// urect_from_center_size creates a rectangle from its center and size (odd
// sizes round down); panics if `origin < size / 2` on an axis, which would
// put `min` below zero.
pub fn urect_from_center_size(origin UVec2, size UVec2) URect {
	if !origin.cmpge(size.div_scalar(2)).all() {
		panic('Origin must always be greater than or equal to (size / 2) otherwise the rectangle is undefined! Origin was ${origin} and size was ${size}')
	}
	half_size := size.div_scalar(2)
	return urect_from_center_half_size(origin, half_size)
}

// urect_from_center_half_size creates a rectangle from its center and half
// size; panics if `origin < half_size` on an axis.
pub fn urect_from_center_half_size(origin UVec2, half_size UVec2) URect {
	if !origin.cmpge(half_size).all() {
		panic('Origin must always be greater than or equal to half_size otherwise the rectangle is undefined! Origin was ${origin} and half_size was ${half_size}')
	}
	return URect{
		min: origin - half_size
		max: origin + half_size
	}
}

// is_empty reports whether the rectangle has no area (min ≥ max on an axis).
pub fn (r URect) is_empty() bool {
	return r.min.cmpge(r.max).any()
}

// width returns max.x - min.x.
pub fn (r URect) width() u32 {
	return r.max.x - r.min.x
}

// height returns max.y - min.y.
pub fn (r URect) height() u32 {
	return r.max.y - r.min.y
}

// size returns (width, height).
pub fn (r URect) size() UVec2 {
	return r.max - r.min
}

// half_size returns size / 2, rounded down.
pub fn (r URect) half_size() UVec2 {
	return r.size().div_scalar(2)
}

// center returns (min + max) / 2, rounded down.
pub fn (r URect) center() UVec2 {
	return (r.min + r.max).div_scalar(2)
}

// contains reports whether `point` is inside the rectangle or on its edge.
pub fn (r URect) contains(point UVec2) bool {
	return point.cmpge(r.min).bitand(point.cmple(r.max)).all()
}

// union returns the smallest rectangle containing both.
pub fn (r URect) union(other URect) URect {
	return URect{
		min: r.min.min(other.min)
		max: r.max.max(other.max)
	}
}

// union_point returns the smallest rectangle containing the rectangle and `other`.
pub fn (r URect) union_point(other UVec2) URect {
	return URect{
		min: r.min.min(other)
		max: r.max.max(other)
	}
}

// intersect returns the overlap; empty when the rectangles are disjoint.
pub fn (r URect) intersect(other URect) URect {
	mut res := URect{
		min: r.min.max(other.min)
		max: r.max.min(other.max)
	}
	// Collapse min over max so width() and height() are never negative.
	res.min = res.min.min(res.max)
	return res
}

// inflate grows the rectangle by `expansion` on every side (shrinks if
// negative), saturating at 0 and u32::MAX and collapsing rather than
// inverting.
pub fn (r URect) inflate(expansion i32) URect {
	mut res := URect{
		min: UVec2{saturating_add_signed(r.min.x, -expansion), saturating_add_signed(r.min.y,
			-expansion)}
		max: UVec2{saturating_add_signed(r.max.x, expansion), saturating_add_signed(r.max.y,
			expansion)}
	}
	// Collapse min over max so width() and height() are never negative.
	res.min = res.min.min(res.max)
	return res
}

// as_rect converts to f32 coordinates.
pub fn (r URect) as_rect() Rect {
	return rect_from_corners(r.min.as_vec2(), r.max.as_vec2())
}

// as_irect converts with Rust's `as` (values above i32::MAX wrap, as Rust's
// `u32 as i32` does).
pub fn (r URect) as_irect() IRect {
	return irect_from_corners(r.min.as_ivec2(), r.max.as_ivec2())
}

// str formats as `URect { min: [x, y], max: [x, y] }`.
pub fn (r URect) str() string {
	return 'URect { min: ${r.min}, max: ${r.max} }'
}
