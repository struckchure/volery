// 2-component vectors: glam 0.33's `Vec2`, `DVec2`, `IVec2` and `UVec2`
// (src/f32/vec2.rs, src/f64/dvec2.rs, src/i32/ivec2.rs, src/u32/uvec2.rs)
// as one generic. Methods glam defines only for some element types fail to
// compile on the others. Conventions: math/README.md.
module math

import strconv

// Vec2T is glam's 2-component vector over f32, f64, i32 or u32; use the
// aliases `Vec2`, `DVec2`, `IVec2`, `UVec2`.
pub struct Vec2T[T] {
pub mut:
	x T
	y T
}

// Vec2 is glam's `Vec2` (f32, 8 bytes).
pub type Vec2 = Vec2T[f32]

// DVec2 is glam's `DVec2` (f64).
pub type DVec2 = Vec2T[f64]

// IVec2 is glam's `IVec2` (i32).
pub type IVec2 = Vec2T[i32]

// UVec2 is glam's `UVec2` (u32).
pub type UVec2 = Vec2T[u32]

// --- constructors (module-level: V cannot call static methods on aliases) ---

// vec2 creates a Vec2.
pub fn vec2(x f32, y f32) Vec2 {
	return Vec2{x, y}
}

// dvec2 creates a DVec2.
pub fn dvec2(x f64, y f64) DVec2 {
	return DVec2{x, y}
}

// ivec2 creates an IVec2.
pub fn ivec2(x i32, y i32) IVec2 {
	return IVec2{x, y}
}

// uvec2 creates a UVec2.
pub fn uvec2(x u32, y u32) UVec2 {
	return UVec2{x, y}
}

// vec2_splat creates a Vec2 with both components `v`.
pub fn vec2_splat(v f32) Vec2 {
	return Vec2{v, v}
}

// dvec2_splat creates a DVec2 with both components `v`.
pub fn dvec2_splat(v f64) DVec2 {
	return DVec2{v, v}
}

// ivec2_splat creates an IVec2 with both components `v`.
pub fn ivec2_splat(v i32) IVec2 {
	return IVec2{v, v}
}

// uvec2_splat creates a UVec2 with both components `v`.
pub fn uvec2_splat(v u32) UVec2 {
	return UVec2{v, v}
}

// vec2_from_array creates a Vec2 from `[x, y]`.
pub fn vec2_from_array(a [2]f32) Vec2 {
	return Vec2{a[0], a[1]}
}

// dvec2_from_array creates a DVec2 from `[x, y]`.
pub fn dvec2_from_array(a [2]f64) DVec2 {
	return DVec2{a[0], a[1]}
}

// ivec2_from_array creates an IVec2 from `[x, y]`.
pub fn ivec2_from_array(a [2]i32) IVec2 {
	return IVec2{a[0], a[1]}
}

// uvec2_from_array creates a UVec2 from `[x, y]`.
pub fn uvec2_from_array(a [2]u32) UVec2 {
	return UVec2{a[0], a[1]}
}

// vec2_from_slice creates a Vec2 from the first two elements; panics if
// there are fewer, as glam does.
pub fn vec2_from_slice(s []f32) Vec2 {
	return vec2t_from_slice(s)
}

// dvec2_from_slice creates a DVec2 from the first two elements.
pub fn dvec2_from_slice(s []f64) DVec2 {
	return vec2t_from_slice(s)
}

// ivec2_from_slice creates an IVec2 from the first two elements.
pub fn ivec2_from_slice(s []i32) IVec2 {
	return vec2t_from_slice(s)
}

// uvec2_from_slice creates a UVec2 from the first two elements.
pub fn uvec2_from_slice(s []u32) UVec2 {
	return vec2t_from_slice(s)
}

fn vec2t_from_slice[T](s []T) Vec2T[T] {
	if s.len < 2 {
		panic('from_slice: expected at least 2 elements, got ${s.len}')
	}
	return Vec2T[T]{s[0], s[1]}
}

// vec2_select picks each component from `if_true` where `mask` is true and
// from `if_false` elsewhere.
pub fn vec2_select[T](mask BVec2, if_true Vec2T[T], if_false Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{if mask.x { if_true.x } else { if_false.x }, if mask.y {
		if_true.y
	} else {
		if_false.y
	}}
}

// vec2_from_angle returns the unit Vec2 at `angle` radians from +X.
pub fn vec2_from_angle(angle f32) Vec2 {
	s, c := s_sin_cos(angle)
	return Vec2{c, s}
}

// dvec2_from_angle returns the unit DVec2 at `angle` radians from +X.
pub fn dvec2_from_angle(angle f64) DVec2 {
	s, c := s_sin_cos(angle)
	return DVec2{c, s}
}

// vec2_sum adds all vectors in `vs` (glam's `Sum`); works for every alias.
pub fn vec2_sum[T](vs []Vec2T[T]) Vec2T[T] {
	mut acc := Vec2T[T]{}
	for v in vs {
		acc = acc + v
	}
	return acc
}

// vec2_product multiplies all vectors in `vs` component-wise (glam's
// `Product`); works for every alias.
pub fn vec2_product[T](vs []Vec2T[T]) Vec2T[T] {
	mut acc := Vec2T[T]{T(1), T(1)}
	for v in vs {
		acc = acc * v
	}
	return acc
}

// --- constants -----------------------------------------------------------------

pub const vec2_zero = Vec2{0, 0}
pub const vec2_one = Vec2{1, 1}
pub const vec2_neg_one = Vec2{-1, -1}
pub const vec2_min = Vec2{f32_min, f32_min}
pub const vec2_max = Vec2{f32_max, f32_max}
pub const vec2_nan = Vec2{f32_nan, f32_nan}
pub const vec2_infinity = Vec2{f32_infinity, f32_infinity}
pub const vec2_neg_infinity = Vec2{f32_neg_infinity, f32_neg_infinity}
pub const vec2_x = Vec2{1, 0}
pub const vec2_y = Vec2{0, 1}
pub const vec2_neg_x = Vec2{-1, 0}
pub const vec2_neg_y = Vec2{0, -1}
pub const vec2_axes = [vec2_x, vec2_y]!

pub const dvec2_zero = DVec2{0, 0}
pub const dvec2_one = DVec2{1, 1}
pub const dvec2_neg_one = DVec2{-1, -1}
pub const dvec2_min = DVec2{f64_min, f64_min}
pub const dvec2_max = DVec2{f64_max, f64_max}
pub const dvec2_nan = DVec2{f64_nan, f64_nan}
pub const dvec2_infinity = DVec2{f64_infinity, f64_infinity}
pub const dvec2_neg_infinity = DVec2{f64_neg_infinity, f64_neg_infinity}
pub const dvec2_x = DVec2{1, 0}
pub const dvec2_y = DVec2{0, 1}
pub const dvec2_neg_x = DVec2{-1, 0}
pub const dvec2_neg_y = DVec2{0, -1}
pub const dvec2_axes = [dvec2_x, dvec2_y]!

pub const ivec2_zero = IVec2{0, 0}
pub const ivec2_one = IVec2{1, 1}
pub const ivec2_neg_one = IVec2{-1, -1}
pub const ivec2_min = IVec2{i32_min, i32_min}
pub const ivec2_max = IVec2{i32_max, i32_max}
pub const ivec2_x = IVec2{1, 0}
pub const ivec2_y = IVec2{0, 1}
pub const ivec2_neg_x = IVec2{-1, 0}
pub const ivec2_neg_y = IVec2{0, -1}
pub const ivec2_axes = [ivec2_x, ivec2_y]!

pub const uvec2_zero = UVec2{0, 0}
pub const uvec2_one = UVec2{1, 1}
pub const uvec2_min = UVec2{0, 0}
pub const uvec2_max = UVec2{u32_max, u32_max}
pub const uvec2_x = UVec2{1, 0}
pub const uvec2_y = UVec2{0, 1}
pub const uvec2_axes = [uvec2_x, uvec2_y]!

// --- operators: same type only, component-wise as in glam --------------------

// + adds component-wise.
pub fn (a Vec2T[T]) + (b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{a.x + b.x, a.y + b.y}
}

// - subtracts component-wise.
pub fn (a Vec2T[T]) - (b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{a.x - b.x, a.y - b.y}
}

// * multiplies component-wise.
pub fn (a Vec2T[T]) * (b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{a.x * b.x, a.y * b.y}
}

// / divides component-wise; integer division by zero panics, as in Rust.
pub fn (a Vec2T[T]) / (b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{a.x / b.x, a.y / b.y}
}

// % is Rust's `%` component-wise: `fmod` for floats, truncating remainder
// for integers.
pub fn (a Vec2T[T]) % (b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_rem(a.x, b.x), s_rem(a.y, b.y)}
}

// add_scalar adds `s` to each component (glam's `v + s`).
pub fn (a Vec2T[T]) add_scalar(s T) Vec2T[T] {
	return Vec2T[T]{a.x + s, a.y + s}
}

// sub_scalar subtracts `s` from each component (glam's `v - s`).
pub fn (a Vec2T[T]) sub_scalar(s T) Vec2T[T] {
	return Vec2T[T]{a.x - s, a.y - s}
}

// mul_scalar multiplies each component by `s` (glam's `v * s`, `s * v`).
pub fn (a Vec2T[T]) mul_scalar(s T) Vec2T[T] {
	return Vec2T[T]{a.x * s, a.y * s}
}

// div_scalar divides each component by `s` (glam's `v / s`).
pub fn (a Vec2T[T]) div_scalar(s T) Vec2T[T] {
	return Vec2T[T]{a.x / s, a.y / s}
}

// rem_scalar is glam's `v % s`.
pub fn (a Vec2T[T]) rem_scalar(s T) Vec2T[T] {
	return Vec2T[T]{s_rem(a.x, s), s_rem(a.y, s)}
}

// neg negates each component (glam's unary `-`; V cannot overload it).
pub fn (a Vec2T[T]) neg() Vec2T[T] {
	$if T is u32 {
		$compile_error('neg is not defined for UVec2')
	}
	return Vec2T[T]{-a.x, -a.y}
}

// get returns component `index` (0 or 1); other indices panic (glam's `v[i]`).
pub fn (a Vec2T[T]) get(index int) T {
	return match index {
		0 { a.x }
		1 { a.y }
		else { panic('index out of bounds') }
	}
}

// set sets component `index` (0 or 1); other indices panic (glam's `v[i] = s`).
pub fn (mut a Vec2T[T]) set(index int, value T) {
	match index {
		0 { a.x = value }
		1 { a.y = value }
		else { panic('index out of bounds') }
	}
}

// --- construction helpers and accessors ---------------------------------------

// map applies `f` to each component.
pub fn (a Vec2T[T]) map(f fn (T) T) Vec2T[T] {
	return Vec2T[T]{f(a.x), f(a.y)}
}

// to_array returns `[x, y]`.
pub fn (a Vec2T[T]) to_array() [2]T {
	return [a.x, a.y]!
}

// write_to_slice writes x and y to the first two elements of `s`; panics
// if there are fewer, as glam does.
pub fn (a Vec2T[T]) write_to_slice(mut s []T) {
	if s.len < 2 {
		panic('write_to_slice: expected at least 2 elements, got ${s.len}')
	}
	s[0] = a.x
	s[1] = a.y
}

// extend creates a 3D vector from x, y and `z`.
pub fn (a Vec2T[T]) extend(z T) Vec3T[T] {
	return Vec3T[T]{a.x, a.y, z}
}

// with_x returns the vector with x replaced.
pub fn (a Vec2T[T]) with_x(x T) Vec2T[T] {
	return Vec2T[T]{x, a.y}
}

// with_y returns the vector with y replaced.
pub fn (a Vec2T[T]) with_y(y T) Vec2T[T] {
	return Vec2T[T]{a.x, y}
}

// xy returns the vector unchanged (glam swizzle).
pub fn (a Vec2T[T]) xy() Vec2T[T] {
	return a
}

// yx returns the components swapped (glam swizzle).
pub fn (a Vec2T[T]) yx() Vec2T[T] {
	return Vec2T[T]{a.y, a.x}
}

// --- reductions and comparisons ------------------------------------------------

// dot returns the dot product.
pub fn (a Vec2T[T]) dot(b Vec2T[T]) T {
	return (a.x * b.x) + (a.y * b.y)
}

// dot_into_vec returns the dot product in every component.
pub fn (a Vec2T[T]) dot_into_vec(b Vec2T[T]) Vec2T[T] {
	d := a.dot(b)
	return Vec2T[T]{d, d}
}

// min returns the component-wise minimum (glam's scalar rule: `a < b ? a : b`,
// so a NaN in `a` yields `b`).
pub fn (a Vec2T[T]) min(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{if a.x < b.x { a.x } else { b.x }, if a.y < b.y { a.y } else { b.y }}
}

// max returns the component-wise maximum (`a > b ? a : b`).
pub fn (a Vec2T[T]) max(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{if a.x > b.x { a.x } else { b.x }, if a.y > b.y { a.y } else { b.y }}
}

// clamp clamps each component to [min, max]; `-d volery_math_assert`
// checks `min <= max`, as glam's `glam_assert` does.
pub fn (a Vec2T[T]) clamp(min Vec2T[T], max Vec2T[T]) Vec2T[T] {
	$if volery_math_assert ? {
		assert min.cmple(max).all(), 'clamp: expected min <= max'
	}
	return a.max(min).min(max)
}

// min_element returns the smallest component.
pub fn (a Vec2T[T]) min_element() T {
	return if a.x < a.y { a.x } else { a.y }
}

// max_element returns the largest component.
pub fn (a Vec2T[T]) max_element() T {
	return if a.x > a.y { a.x } else { a.y }
}

// min_position returns the index of the smallest component (first on ties).
pub fn (a Vec2T[T]) min_position() int {
	return if a.x <= a.y { 0 } else { 1 }
}

// max_position returns the index of the largest component (first on ties).
pub fn (a Vec2T[T]) max_position() int {
	return if a.x >= a.y { 0 } else { 1 }
}

// element_sum returns x + y.
pub fn (a Vec2T[T]) element_sum() T {
	return a.x + a.y
}

// element_product returns x * y.
pub fn (a Vec2T[T]) element_product() T {
	return a.x * a.y
}

// cmpeq compares component-wise with `==`.
pub fn (a Vec2T[T]) cmpeq(b Vec2T[T]) BVec2 {
	return BVec2{a.x == b.x, a.y == b.y}
}

// cmpne compares component-wise with `!=`.
pub fn (a Vec2T[T]) cmpne(b Vec2T[T]) BVec2 {
	return BVec2{a.x != b.x, a.y != b.y}
}

// cmpge compares component-wise with `>=`.
pub fn (a Vec2T[T]) cmpge(b Vec2T[T]) BVec2 {
	return BVec2{a.x >= b.x, a.y >= b.y}
}

// cmpgt compares component-wise with `>`.
pub fn (a Vec2T[T]) cmpgt(b Vec2T[T]) BVec2 {
	return BVec2{a.x > b.x, a.y > b.y}
}

// cmple compares component-wise with `<=`.
pub fn (a Vec2T[T]) cmple(b Vec2T[T]) BVec2 {
	return BVec2{a.x <= b.x, a.y <= b.y}
}

// cmplt compares component-wise with `<`.
pub fn (a Vec2T[T]) cmplt(b Vec2T[T]) BVec2 {
	return BVec2{a.x < b.x, a.y < b.y}
}

// length_squared returns x² + y².
pub fn (a Vec2T[T]) length_squared() T {
	return a.dot(a)
}

// --- signed (f32, f64, i32) ------------------------------------------------------

// abs returns the absolute value of each component.
pub fn (a Vec2T[T]) abs() Vec2T[T] {
	return Vec2T[T]{s_abs(a.x), s_abs(a.y)}
}

// signum returns the sign of each component (floats: ±1 by sign bit, NaN
// stays NaN; integers: -1, 0 or 1).
pub fn (a Vec2T[T]) signum() Vec2T[T] {
	return Vec2T[T]{s_signum(a.x), s_signum(a.y)}
}

// is_negative_bitmask returns the sign of x in bit 0 and of y in bit 1
// (floats: the sign bit, so -0.0 counts).
pub fn (a Vec2T[T]) is_negative_bitmask() u32 {
	return u32(s_is_sign_negative(a.x)) | (u32(s_is_sign_negative(a.y)) << 1)
}

// is_negative_mask returns the sign of each component as a mask.
pub fn (a Vec2T[T]) is_negative_mask() BVec2 {
	return BVec2{s_is_sign_negative(a.x), s_is_sign_negative(a.y)}
}

// distance_squared returns the squared distance to `b`.
pub fn (a Vec2T[T]) distance_squared(b Vec2T[T]) T {
	$if T is u32 {
		$compile_error('distance_squared is not defined for UVec2')
	}
	return (a - b).length_squared()
}

// div_euclid is Rust's Euclidean division, component-wise.
pub fn (a Vec2T[T]) div_euclid(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_div_euclid(a.x, b.x), s_div_euclid(a.y, b.y)}
}

// rem_euclid is Rust's Euclidean remainder (never negative), component-wise.
pub fn (a Vec2T[T]) rem_euclid(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_rem_euclid(a.x, b.x), s_rem_euclid(a.y, b.y)}
}

// perp returns the vector rotated 90° counter-clockwise: (-y, x).
pub fn (a Vec2T[T]) perp() Vec2T[T] {
	$if T is u32 {
		$compile_error('perp is not defined for UVec2')
	}
	return Vec2T[T]{-a.y, a.x}
}

// perp_dot returns `perp().dot(b)`, the 2D cross product.
pub fn (a Vec2T[T]) perp_dot(b Vec2T[T]) T {
	$if T is u32 {
		$compile_error('perp_dot is not defined for UVec2')
	}
	return (a.x * b.y) - (a.y * b.x)
}

// rotate rotates by `b` treated as a complex number (cos, sin) times its length.
pub fn (a Vec2T[T]) rotate(b Vec2T[T]) Vec2T[T] {
	$if T is u32 {
		$compile_error('rotate is not defined for UVec2')
	}
	return Vec2T[T]{a.x * b.x - a.y * b.y, a.y * b.x + a.x * b.y}
}

// --- float only -----------------------------------------------------------------

// copysign returns each component with the sign of the matching one in `b`.
pub fn (a Vec2T[T]) copysign(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_copysign(a.x, b.x), s_copysign(a.y, b.y)}
}

// is_finite reports whether both components are finite.
pub fn (a Vec2T[T]) is_finite() bool {
	return s_is_finite(a.x) && s_is_finite(a.y)
}

// is_finite_mask reports per component whether it is finite.
pub fn (a Vec2T[T]) is_finite_mask() BVec2 {
	return BVec2{s_is_finite(a.x), s_is_finite(a.y)}
}

// is_nan reports whether any component is NaN.
pub fn (a Vec2T[T]) is_nan() bool {
	return s_is_nan(a.x) || s_is_nan(a.y)
}

// is_nan_mask reports per component whether it is NaN.
pub fn (a Vec2T[T]) is_nan_mask() BVec2 {
	return BVec2{s_is_nan(a.x), s_is_nan(a.y)}
}

// length returns the Euclidean length.
pub fn (a Vec2T[T]) length() T {
	return s_sqrt(a.dot(a))
}

// length_recip returns 1 / length.
pub fn (a Vec2T[T]) length_recip() T {
	return T(1) / a.length()
}

// distance returns the distance to `b`.
pub fn (a Vec2T[T]) distance(b Vec2T[T]) T {
	return (a - b).length()
}

// normalize returns the vector scaled to length 1. A zero, infinite or NaN
// vector gives a non-finite result (`-d volery_math_assert` asserts).
pub fn (a Vec2T[T]) normalize() Vec2T[T] {
	n := a.mul_scalar(a.length_recip())
	$if volery_math_assert ? {
		assert n.is_finite(), 'normalize: result is not finite'
	}
	return n
}

// try_normalize returns the normalized vector, or none when the length is
// zero, infinite or NaN.
pub fn (a Vec2T[T]) try_normalize() ?Vec2T[T] {
	rcp := a.length_recip()
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp)
	}
	return none
}

// normalize_or returns the normalized vector, or `fallback`.
pub fn (a Vec2T[T]) normalize_or(fallback Vec2T[T]) Vec2T[T] {
	rcp := a.length_recip()
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp)
	}
	return fallback
}

// normalize_or_zero returns the normalized vector, or zero.
pub fn (a Vec2T[T]) normalize_or_zero() Vec2T[T] {
	return a.normalize_or(Vec2T[T]{})
}

// normalize_and_length returns the normalized vector and the original
// length, or (+X, 0) when it cannot be normalized.
pub fn (a Vec2T[T]) normalize_and_length() (Vec2T[T], T) {
	length := a.length()
	rcp := T(1) / length
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp), length
	}
	return Vec2T[T]{T(1), T(0)}, T(0)
}

// is_normalized reports whether the length is 1 within 2e-4 (on the squared length).
pub fn (a Vec2T[T]) is_normalized() bool {
	return s_abs(a.length_squared() - T(1)) <= T(2e-4)
}

// project_onto returns the projection of the vector onto `b` (non-zero).
pub fn (a Vec2T[T]) project_onto(b Vec2T[T]) Vec2T[T] {
	b_len_sq := b.dot(b)
	$if volery_math_assert ? {
		assert b_len_sq != 0
	}
	return b.mul_scalar(a.dot(b) / b_len_sq)
}

// reject_from returns the vector minus its projection onto `b` (non-zero).
pub fn (a Vec2T[T]) reject_from(b Vec2T[T]) Vec2T[T] {
	return a - a.project_onto(b)
}

// project_onto_normalized projects onto the unit vector `b`.
pub fn (a Vec2T[T]) project_onto_normalized(b Vec2T[T]) Vec2T[T] {
	$if volery_math_assert ? {
		assert b.is_normalized()
	}
	return b.mul_scalar(a.dot(b))
}

// reject_from_normalized rejects from the unit vector `b`.
pub fn (a Vec2T[T]) reject_from_normalized(b Vec2T[T]) Vec2T[T] {
	return a - a.project_onto_normalized(b)
}

// round rounds each component, half away from zero.
pub fn (a Vec2T[T]) round() Vec2T[T] {
	return Vec2T[T]{s_round(a.x), s_round(a.y)}
}

// floor rounds each component toward negative infinity.
pub fn (a Vec2T[T]) floor() Vec2T[T] {
	return Vec2T[T]{s_floor(a.x), s_floor(a.y)}
}

// ceil rounds each component toward positive infinity.
pub fn (a Vec2T[T]) ceil() Vec2T[T] {
	return Vec2T[T]{s_ceil(a.x), s_ceil(a.y)}
}

// trunc rounds each component toward zero.
pub fn (a Vec2T[T]) trunc() Vec2T[T] {
	return Vec2T[T]{s_trunc(a.x), s_trunc(a.y)}
}

// step returns 0 where `b` is less than the component and 1 elsewhere
// (glam's `step(self, rhs)`: `select(rhs < self, 0, 1)`).
pub fn (a Vec2T[T]) step(b Vec2T[T]) Vec2T[T] {
	return vec2_select(b.cmplt(a), Vec2T[T]{}, Vec2T[T]{T(1), T(1)})
}

// smoothstep is the Hermite interpolation between `edge0` and `edge1`.
pub fn (a Vec2T[T]) smoothstep(edge0 Vec2T[T], edge1 Vec2T[T]) Vec2T[T] {
	$if volery_math_assert ? {
		assert edge0.cmplt(edge1).all()
	}
	t := ((a - edge0) / (edge1 - edge0)).saturate()
	return t * t * (Vec2T[T]{T(3), T(3)} - Vec2T[T]{T(2), T(2)} * t)
}

// saturate clamps each component to [0, 1].
pub fn (a Vec2T[T]) saturate() Vec2T[T] {
	return a.clamp(Vec2T[T]{}, Vec2T[T]{T(1), T(1)})
}

// fract returns `a - trunc(a)` (Rust's `fract`: negative for negative input).
pub fn (a Vec2T[T]) fract() Vec2T[T] {
	return a - a.trunc()
}

// fract_gl returns `a - floor(a)` (GLSL's `fract`: always in [0, 1)).
pub fn (a Vec2T[T]) fract_gl() Vec2T[T] {
	return a - a.floor()
}

// exp returns e^x per component.
pub fn (a Vec2T[T]) exp() Vec2T[T] {
	return Vec2T[T]{s_exp(a.x), s_exp(a.y)}
}

// exp2 returns 2^x per component.
pub fn (a Vec2T[T]) exp2() Vec2T[T] {
	return Vec2T[T]{s_exp2(a.x), s_exp2(a.y)}
}

// ln returns the natural logarithm per component.
pub fn (a Vec2T[T]) ln() Vec2T[T] {
	return Vec2T[T]{s_ln(a.x), s_ln(a.y)}
}

// log2 returns the base-2 logarithm per component.
pub fn (a Vec2T[T]) log2() Vec2T[T] {
	return Vec2T[T]{s_log2(a.x), s_log2(a.y)}
}

// powf raises each component to `n`.
pub fn (a Vec2T[T]) powf(n T) Vec2T[T] {
	return Vec2T[T]{s_powf(a.x, n), s_powf(a.y, n)}
}

// sqrt returns the square root per component.
pub fn (a Vec2T[T]) sqrt() Vec2T[T] {
	return Vec2T[T]{s_sqrt(a.x), s_sqrt(a.y)}
}

// cos returns the cosine per component.
pub fn (a Vec2T[T]) cos() Vec2T[T] {
	return Vec2T[T]{s_cos(a.x), s_cos(a.y)}
}

// sin returns the sine per component.
pub fn (a Vec2T[T]) sin() Vec2T[T] {
	return Vec2T[T]{s_sin(a.x), s_sin(a.y)}
}

// sin_cos returns the sine and cosine per component.
pub fn (a Vec2T[T]) sin_cos() (Vec2T[T], Vec2T[T]) {
	sx, cx := s_sin_cos(a.x)
	sy, cy := s_sin_cos(a.y)
	return Vec2T[T]{sx, sy}, Vec2T[T]{cx, cy}
}

// recip returns 1 / x per component.
pub fn (a Vec2T[T]) recip() Vec2T[T] {
	return Vec2T[T]{T(1) / a.x, T(1) / a.y}
}

// lerp returns `a * (1 - s) + b * s`.
pub fn (a Vec2T[T]) lerp(b Vec2T[T], s T) Vec2T[T] {
	return a.mul_scalar(T(1) - s) + b.mul_scalar(s)
}

// lerp_monotonic returns `a + (b - a) * s`, monotonic in `s`.
pub fn (a Vec2T[T]) lerp_monotonic(b Vec2T[T], s T) Vec2T[T] {
	return a + (b - a).mul_scalar(s)
}

// move_towards moves toward `b` by at most `d`.
pub fn (a Vec2T[T]) move_towards(b Vec2T[T], d T) Vec2T[T] {
	diff := b - a
	len := diff.length()
	if len <= d || len <= T(1e-4) {
		return b
	}
	return a + diff.div_scalar(len).mul_scalar(d)
}

// midpoint returns `(a + b) * 0.5`.
pub fn (a Vec2T[T]) midpoint(b Vec2T[T]) Vec2T[T] {
	return (a + b).mul_scalar(T(0.5))
}

// abs_diff_eq reports whether every component differs by at most `max_abs_diff`.
pub fn (a Vec2T[T]) abs_diff_eq(b Vec2T[T], max_abs_diff T) bool {
	return (a - b).abs().cmple(Vec2T[T]{max_abs_diff, max_abs_diff}).all()
}

// clamp_length scales the vector so its length lies in [min, max].
pub fn (a Vec2T[T]) clamp_length(min T, max T) Vec2T[T] {
	$if volery_math_assert ? {
		assert 0 <= min && min <= max
	}
	length_sq := a.length_squared()
	if length_sq < min * min {
		return a.div_scalar(s_sqrt(length_sq)).mul_scalar(min)
	} else if length_sq > max * max {
		return a.div_scalar(s_sqrt(length_sq)).mul_scalar(max)
	}
	return a
}

// clamp_length_max scales the vector down to length `max` if longer.
pub fn (a Vec2T[T]) clamp_length_max(max T) Vec2T[T] {
	$if volery_math_assert ? {
		assert 0 <= max
	}
	length_sq := a.length_squared()
	if length_sq > max * max {
		return a.div_scalar(s_sqrt(length_sq)).mul_scalar(max)
	}
	return a
}

// clamp_length_min scales the vector up to length `min` if shorter.
pub fn (a Vec2T[T]) clamp_length_min(min T) Vec2T[T] {
	$if volery_math_assert ? {
		assert 0 <= min
	}
	length_sq := a.length_squared()
	if length_sq < min * min {
		return a.div_scalar(s_sqrt(length_sq)).mul_scalar(min)
	}
	return a
}

// mul_add returns `a * m + b` per component with one rounding (fused).
pub fn (a Vec2T[T]) mul_add(m Vec2T[T], b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_mul_add(a.x, m.x, b.x), s_mul_add(a.y, m.y, b.y)}
}

// reflect reflects off a plane with the unit `normal`.
pub fn (a Vec2T[T]) reflect(normal Vec2T[T]) Vec2T[T] {
	$if volery_math_assert ? {
		assert normal.is_normalized()
	}
	return a - normal.mul_scalar(T(2) * a.dot(normal))
}

// refract refracts the unit vector through a surface with unit `normal`
// and ratio of indices `eta`; zero on total internal reflection.
pub fn (a Vec2T[T]) refract(normal Vec2T[T], eta T) Vec2T[T] {
	$if volery_math_assert ? {
		assert a.is_normalized() && normal.is_normalized()
	}
	n_dot_i := normal.dot(a)
	k := T(1) - eta * eta * (T(1) - n_dot_i * n_dot_i)
	if k >= 0 {
		return a.mul_scalar(eta) - normal.mul_scalar(eta * n_dot_i + s_sqrt(k))
	}
	return Vec2T[T]{}
}

// to_angle returns the angle from +X in radians, in (-π, π].
pub fn (a Vec2T[T]) to_angle() T {
	return s_atan2(a.y, a.x)
}

// angle_to returns the signed angle to `b` in radians (both non-zero).
pub fn (a Vec2T[T]) angle_to(b Vec2T[T]) T {
	$if volery_math_assert ? {
		assert a.length_squared() > 0 && b.length_squared() > 0
	}
	angle := s_acos_approx(a.dot(b) / s_sqrt(a.length_squared() * b.length_squared()))
	return angle * s_signum(a.perp_dot(b))
}

// rotate_angle rotates by `angle` radians.
pub fn (a Vec2T[T]) rotate_angle(angle T) Vec2T[T] {
	return a.rotate(vec2t_from_angle[T](angle))
}

// rotate_towards rotates toward `b` by at most `max_angle` radians; a
// negative `max_angle` rotates away, no further than π.
pub fn (a Vec2T[T]) rotate_towards(b Vec2T[T], max_angle T) Vec2T[T] {
	angle_to := a.angle_to(b)
	abs_a := s_abs(angle_to)
	pi := T(3.14159265358979323846264338327950288)
	lo := abs_a - pi
	clamped := if max_angle < lo {
		lo
	} else if max_angle > abs_a {
		abs_a
	} else {
		max_angle
	}
	return vec2t_from_angle[T](clamped * s_signum(angle_to)).rotate(a)
}

fn vec2t_from_angle[T](angle T) Vec2T[T] {
	s, c := s_sin_cos(angle)
	return Vec2T[T]{c, s}
}

// --- conversions (Rust's `as`: float to integer truncates and saturates) --------

// as_vec2 converts to Vec2.
pub fn (a Vec2T[T]) as_vec2() Vec2 {
	return Vec2{s_as[T, f32](a.x), s_as[T, f32](a.y)}
}

// as_dvec2 converts to DVec2.
pub fn (a Vec2T[T]) as_dvec2() DVec2 {
	return DVec2{s_as[T, f64](a.x), s_as[T, f64](a.y)}
}

// as_ivec2 converts to IVec2.
pub fn (a Vec2T[T]) as_ivec2() IVec2 {
	return IVec2{s_as[T, i32](a.x), s_as[T, i32](a.y)}
}

// as_uvec2 converts to UVec2.
pub fn (a Vec2T[T]) as_uvec2() UVec2 {
	return UVec2{s_as[T, u32](a.x), s_as[T, u32](a.y)}
}

// try_into_ivec2 converts a UVec2 to IVec2, failing if a component exceeds
// i32's range (glam's `IVec2::try_from(UVec2)`).
pub fn (a Vec2T[T]) try_into_ivec2() !IVec2 {
	$if T is u32 {
		if a.x > u32(i32_max) || a.y > u32(i32_max) {
			return error('try_into_ivec2: component out of range for i32')
		}
		return IVec2{i32(a.x), i32(a.y)}
	} $else {
		$compile_error('try_into_ivec2 is defined for UVec2 only')
	}
}

// try_into_uvec2 converts an IVec2 to UVec2, failing on a negative
// component (glam's `UVec2::try_from(IVec2)`).
pub fn (a Vec2T[T]) try_into_uvec2() !UVec2 {
	$if T is i32 {
		if a.x < 0 || a.y < 0 {
			return error('try_into_uvec2: negative component')
		}
		return UVec2{u32(a.x), u32(a.y)}
	} $else {
		$compile_error('try_into_uvec2 is defined for IVec2 only')
	}
}

// --- integer only (i32, u32) -------------------------------------------------------

// manhattan_distance returns |Δx| + |Δy| as u32 (wrapping on overflow).
pub fn (a Vec2T[T]) manhattan_distance(b Vec2T[T]) u32 {
	return s_abs_diff(a.x, b.x) + s_abs_diff(a.y, b.y)
}

// checked_manhattan_distance returns |Δx| + |Δy|, or none on u32 overflow.
pub fn (a Vec2T[T]) checked_manhattan_distance(b Vec2T[T]) ?u32 {
	return s_checked_add(s_abs_diff(a.x, b.x), s_abs_diff(a.y, b.y))
}

// chebyshev_distance returns max(|Δx|, |Δy|) as u32.
pub fn (a Vec2T[T]) chebyshev_distance(b Vec2T[T]) u32 {
	dx := s_abs_diff(a.x, b.x)
	dy := s_abs_diff(a.y, b.y)
	return if dx > dy { dx } else { dy }
}

// checked_add adds component-wise, or returns none on overflow.
pub fn (a Vec2T[T]) checked_add(b Vec2T[T]) ?Vec2T[T] {
	return Vec2T[T]{s_checked_add(a.x, b.x)?, s_checked_add(a.y, b.y)?}
}

// checked_sub subtracts component-wise, or returns none on overflow.
pub fn (a Vec2T[T]) checked_sub(b Vec2T[T]) ?Vec2T[T] {
	return Vec2T[T]{s_checked_sub(a.x, b.x)?, s_checked_sub(a.y, b.y)?}
}

// checked_mul multiplies component-wise, or returns none on overflow.
pub fn (a Vec2T[T]) checked_mul(b Vec2T[T]) ?Vec2T[T] {
	return Vec2T[T]{s_checked_mul(a.x, b.x)?, s_checked_mul(a.y, b.y)?}
}

// checked_div divides component-wise, or returns none on division by zero
// or overflow.
pub fn (a Vec2T[T]) checked_div(b Vec2T[T]) ?Vec2T[T] {
	return Vec2T[T]{s_checked_div(a.x, b.x)?, s_checked_div(a.y, b.y)?}
}

// wrapping_add adds component-wise, wrapping on overflow.
pub fn (a Vec2T[T]) wrapping_add(b Vec2T[T]) Vec2T[T] {
	$if T is $float {
		$compile_error('wrapping_add is defined for integer vectors only')
	}
	return a + b
}

// wrapping_sub subtracts component-wise, wrapping on overflow.
pub fn (a Vec2T[T]) wrapping_sub(b Vec2T[T]) Vec2T[T] {
	$if T is $float {
		$compile_error('wrapping_sub is defined for integer vectors only')
	}
	return a - b
}

// wrapping_mul multiplies component-wise, wrapping on overflow.
pub fn (a Vec2T[T]) wrapping_mul(b Vec2T[T]) Vec2T[T] {
	$if T is $float {
		$compile_error('wrapping_mul is defined for integer vectors only')
	}
	return a * b
}

// wrapping_div divides component-wise (i32::MIN / -1 wraps to i32::MIN);
// division by zero panics.
pub fn (a Vec2T[T]) wrapping_div(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_wrapping_div(a.x, b.x), s_wrapping_div(a.y, b.y)}
}

// saturating_add adds component-wise, clamping at the type's bounds.
pub fn (a Vec2T[T]) saturating_add(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_saturating_add(a.x, b.x), s_saturating_add(a.y, b.y)}
}

// saturating_sub subtracts component-wise, clamping at the type's bounds.
pub fn (a Vec2T[T]) saturating_sub(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_saturating_sub(a.x, b.x), s_saturating_sub(a.y, b.y)}
}

// saturating_mul multiplies component-wise, clamping at the type's bounds.
pub fn (a Vec2T[T]) saturating_mul(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_saturating_mul(a.x, b.x), s_saturating_mul(a.y, b.y)}
}

// saturating_div divides component-wise (i32::MIN / -1 gives i32::MAX).
pub fn (a Vec2T[T]) saturating_div(b Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{s_saturating_div(a.x, b.x), s_saturating_div(a.y, b.y)}
}

// checked_add_unsigned adds a UVec2 to an IVec2, or returns none on overflow.
pub fn (a Vec2T[T]) checked_add_unsigned(b UVec2) ?Vec2T[T] {
	$if T is i32 {
		return Vec2T[T]{checked_add_unsigned(a.x, b.x)?, checked_add_unsigned(a.y, b.y)?}
	} $else {
		$compile_error('checked_add_unsigned is defined for IVec2 only')
	}
}

// checked_sub_unsigned subtracts a UVec2 from an IVec2, or returns none on overflow.
pub fn (a Vec2T[T]) checked_sub_unsigned(b UVec2) ?Vec2T[T] {
	$if T is i32 {
		return Vec2T[T]{checked_sub_unsigned(a.x, b.x)?, checked_sub_unsigned(a.y, b.y)?}
	} $else {
		$compile_error('checked_sub_unsigned is defined for IVec2 only')
	}
}

// wrapping_add_unsigned adds a UVec2 to an IVec2, wrapping on overflow.
pub fn (a Vec2T[T]) wrapping_add_unsigned(b UVec2) Vec2T[T] {
	$if T is i32 {
		return Vec2T[T]{i32(u32(a.x) + b.x), i32(u32(a.y) + b.y)}
	} $else {
		$compile_error('wrapping_add_unsigned is defined for IVec2 only')
	}
}

// wrapping_sub_unsigned subtracts a UVec2 from an IVec2, wrapping on overflow.
pub fn (a Vec2T[T]) wrapping_sub_unsigned(b UVec2) Vec2T[T] {
	$if T is i32 {
		return Vec2T[T]{i32(u32(a.x) - b.x), i32(u32(a.y) - b.y)}
	} $else {
		$compile_error('wrapping_sub_unsigned is defined for IVec2 only')
	}
}

// saturating_add_unsigned adds a UVec2 to an IVec2, clamping at i32::MAX.
pub fn (a Vec2T[T]) saturating_add_unsigned(b UVec2) Vec2T[T] {
	$if T is i32 {
		return Vec2T[T]{saturating_add_unsigned(a.x, b.x), saturating_add_unsigned(a.y, b.y)}
	} $else {
		$compile_error('saturating_add_unsigned is defined for IVec2 only')
	}
}

// saturating_sub_unsigned subtracts a UVec2 from an IVec2, clamping at i32::MIN.
pub fn (a Vec2T[T]) saturating_sub_unsigned(b UVec2) Vec2T[T] {
	$if T is i32 {
		return Vec2T[T]{saturating_sub_unsigned(a.x, b.x), saturating_sub_unsigned(a.y, b.y)}
	} $else {
		$compile_error('saturating_sub_unsigned is defined for IVec2 only')
	}
}

// checked_add_signed adds an IVec2 to a UVec2, or returns none if a
// component leaves u32's range.
pub fn (a Vec2T[T]) checked_add_signed(b IVec2) ?Vec2T[T] {
	$if T is u32 {
		return Vec2T[T]{checked_add_signed(a.x, b.x)?, checked_add_signed(a.y, b.y)?}
	} $else {
		$compile_error('checked_add_signed is defined for UVec2 only')
	}
}

// wrapping_add_signed adds an IVec2 to a UVec2, wrapping on overflow.
pub fn (a Vec2T[T]) wrapping_add_signed(b IVec2) Vec2T[T] {
	$if T is u32 {
		return Vec2T[T]{a.x + u32(b.x), a.y + u32(b.y)}
	} $else {
		$compile_error('wrapping_add_signed is defined for UVec2 only')
	}
}

// saturating_add_signed adds an IVec2 to a UVec2, clamping to u32's range.
pub fn (a Vec2T[T]) saturating_add_signed(b IVec2) Vec2T[T] {
	$if T is u32 {
		return Vec2T[T]{saturating_add_signed(a.x, b.x), saturating_add_signed(a.y, b.y)}
	} $else {
		$compile_error('saturating_add_signed is defined for UVec2 only')
	}
}

// not is the bitwise NOT per component (glam's `!`).
pub fn (a Vec2T[T]) not() Vec2T[T] {
	$if T is $float {
		$compile_error('not is defined for integer vectors only')
	}
	return Vec2T[T]{~a.x, ~a.y}
}

// bitand is the bitwise AND per component (glam's `&`).
pub fn (a Vec2T[T]) bitand(b Vec2T[T]) Vec2T[T] {
	$if T is $float {
		$compile_error('bitand is defined for integer vectors only')
	}
	return Vec2T[T]{a.x & b.x, a.y & b.y}
}

// bitor is the bitwise OR per component (glam's `|`).
pub fn (a Vec2T[T]) bitor(b Vec2T[T]) Vec2T[T] {
	$if T is $float {
		$compile_error('bitor is defined for integer vectors only')
	}
	return Vec2T[T]{a.x | b.x, a.y | b.y}
}

// bitxor is the bitwise XOR per component (glam's `^`).
pub fn (a Vec2T[T]) bitxor(b Vec2T[T]) Vec2T[T] {
	$if T is $float {
		$compile_error('bitxor is defined for integer vectors only')
	}
	return Vec2T[T]{a.x ^ b.x, a.y ^ b.y}
}

// bitand_scalar is the bitwise AND with `s` (glam's `v & s`).
pub fn (a Vec2T[T]) bitand_scalar(s T) Vec2T[T] {
	return a.bitand(Vec2T[T]{s, s})
}

// bitor_scalar is the bitwise OR with `s` (glam's `v | s`).
pub fn (a Vec2T[T]) bitor_scalar(s T) Vec2T[T] {
	return a.bitor(Vec2T[T]{s, s})
}

// bitxor_scalar is the bitwise XOR with `s` (glam's `v ^ s`).
pub fn (a Vec2T[T]) bitxor_scalar(s T) Vec2T[T] {
	return a.bitxor(Vec2T[T]{s, s})
}

// shl_scalar shifts each component left by `n` (glam's `v << n`). The
// amount is masked to the type width, as Rust does in release builds.
pub fn (a Vec2T[T]) shl_scalar[U](n U) Vec2T[T] {
	$if T is $float {
		$compile_error('shl_scalar is defined for integer vectors only')
	}
	k := u32(n) & 31
	return Vec2T[T]{a.x << k, a.y << k}
}

// shr_scalar shifts each component right by `n` (arithmetic for IVec2).
pub fn (a Vec2T[T]) shr_scalar[U](n U) Vec2T[T] {
	$if T is $float {
		$compile_error('shr_scalar is defined for integer vectors only')
	}
	k := u32(n) & 31
	return Vec2T[T]{a.x >> k, a.y >> k}
}

// shl_ivec2 shifts each component left by the matching IVec2 component.
pub fn (a Vec2T[T]) shl_ivec2(b IVec2) Vec2T[T] {
	$if T is $float {
		$compile_error('shl_ivec2 is defined for integer vectors only')
	}
	return Vec2T[T]{a.x << (u32(b.x) & 31), a.y << (u32(b.y) & 31)}
}

// shr_ivec2 shifts each component right by the matching IVec2 component.
pub fn (a Vec2T[T]) shr_ivec2(b IVec2) Vec2T[T] {
	$if T is $float {
		$compile_error('shr_ivec2 is defined for integer vectors only')
	}
	return Vec2T[T]{a.x >> (u32(b.x) & 31), a.y >> (u32(b.y) & 31)}
}

// shl_uvec2 shifts each component left by the matching UVec2 component.
pub fn (a Vec2T[T]) shl_uvec2(b UVec2) Vec2T[T] {
	$if T is $float {
		$compile_error('shl_uvec2 is defined for integer vectors only')
	}
	return Vec2T[T]{a.x << (b.x & 31), a.y << (b.y & 31)}
}

// shr_uvec2 shifts each component right by the matching UVec2 component.
pub fn (a Vec2T[T]) shr_uvec2(b UVec2) Vec2T[T] {
	$if T is $float {
		$compile_error('shr_uvec2 is defined for integer vectors only')
	}
	return Vec2T[T]{a.x >> (b.x & 31), a.y >> (b.y & 31)}
}

// --- formatting ----------------------------------------------------------------

// str formats like glam's `Display`: `[1, 2]`, `[1.5, -2]`.
pub fn (a Vec2T[T]) str() string {
	return '[${s_str(a.x)}, ${s_str(a.y)}]'
}

// V gives each alias its own generated `str()` (`math.Vec2([1, 2])`), so
// the aliases forward to the generic one.

// str formats like glam's `Display`: `[1, 2]`.
pub fn (a Vec2) str() string {
	return Vec2T[f32](a).str()
}

// str formats like glam's `Display`: `[1, 2]`.
pub fn (a DVec2) str() string {
	return Vec2T[f64](a).str()
}

// str formats like glam's `Display`: `[1, 2]`.
pub fn (a IVec2) str() string {
	return Vec2T[i32](a).str()
}

// str formats like glam's `Display`: `[1, 2]`.
pub fn (a UVec2) str() string {
	return Vec2T[u32](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`): `[1.00, 2.00]`.
pub fn (a Vec2T[T]) str_prec(digits int) string {
	$if T is $float {
		return '[${strconv.f64_to_str_lnd1(f64(a.x), digits)}, ${strconv.f64_to_str_lnd1(f64(a.y), digits)}]'
	} $else {
		return a.str()
	}
}
