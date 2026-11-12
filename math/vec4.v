// 4-component vectors: glam 0.33's `DVec4`, `IVec4` and `UVec4`
// (src/f64/dvec4.rs, src/i32/ivec4.rs, src/u32/uvec4.rs) as one generic,
// plus `Vec4T[f32]` with the API of glam's scalar-math `Vec4`
// (src/f32/scalar/vec4.rs). glam's f32 `Vec4` itself is the 16-byte
// SIMD-layout type in vec4_f32.v, which forwards to `Vec4T[f32]`. Methods glam
// defines only for some element types fail to compile on the others.
// Conventions: math/README.md.
module math

import strconv

// Vec4T is glam's 4-component vector over f32, f64, i32 or u32; use the
// aliases `DVec4`, `IVec4`, `UVec4` (glam's f32 `Vec4` is the SIMD-layout
// type, T4a).
pub struct Vec4T[T] {
pub mut:
	x T
	y T
	z T
	w T
}

// DVec4 is glam's `DVec4` (f64).
pub type DVec4 = Vec4T[f64]

// IVec4 is glam's `IVec4` (i32).
pub type IVec4 = Vec4T[i32]

// UVec4 is glam's `UVec4` (u32).
pub type UVec4 = Vec4T[u32]

// --- constructors (module-level: V cannot call static methods on aliases) ---

// dvec4 creates a DVec4.
pub fn dvec4(x f64, y f64, z f64, w f64) DVec4 {
	return DVec4{x, y, z, w}
}

// ivec4 creates an IVec4.
pub fn ivec4(x i32, y i32, z i32, w i32) IVec4 {
	return IVec4{x, y, z, w}
}

// uvec4 creates a UVec4.
pub fn uvec4(x u32, y u32, z u32, w u32) UVec4 {
	return UVec4{x, y, z, w}
}

// dvec4_splat creates a DVec4 with all components `v`.
pub fn dvec4_splat(v f64) DVec4 {
	return DVec4{v, v, v, v}
}

// ivec4_splat creates an IVec4 with all components `v`.
pub fn ivec4_splat(v i32) IVec4 {
	return IVec4{v, v, v, v}
}

// uvec4_splat creates a UVec4 with all components `v`.
pub fn uvec4_splat(v u32) UVec4 {
	return UVec4{v, v, v, v}
}

// dvec4_from_array creates a DVec4 from `[x, y, z, w]`.
pub fn dvec4_from_array(a [4]f64) DVec4 {
	return DVec4{a[0], a[1], a[2], a[3]}
}

// ivec4_from_array creates an IVec4 from `[x, y, z, w]`.
pub fn ivec4_from_array(a [4]i32) IVec4 {
	return IVec4{a[0], a[1], a[2], a[3]}
}

// uvec4_from_array creates a UVec4 from `[x, y, z, w]`.
pub fn uvec4_from_array(a [4]u32) UVec4 {
	return UVec4{a[0], a[1], a[2], a[3]}
}

// dvec4_from_slice creates a DVec4 from the first four elements; panics if
// there are fewer, as glam does.
pub fn dvec4_from_slice(s []f64) DVec4 {
	return vec4t_from_slice(s)
}

// ivec4_from_slice creates an IVec4 from the first four elements.
pub fn ivec4_from_slice(s []i32) IVec4 {
	return vec4t_from_slice(s)
}

// uvec4_from_slice creates a UVec4 from the first four elements.
pub fn uvec4_from_slice(s []u32) UVec4 {
	return vec4t_from_slice(s)
}

// vec4t_from_slice creates a Vec4T from the first four elements of `s`;
// panics if there are fewer. T4a's `vec4_from_slice` builds on it.
pub fn vec4t_from_slice[T](s []T) Vec4T[T] {
	if s.len < 4 {
		panic('from_slice: expected at least 4 elements, got ${s.len}')
	}
	return Vec4T[T]{s[0], s[1], s[2], s[3]}
}

// vec4t_select picks each component from `if_true` where `mask` is true and
// from `if_false` elsewhere.
pub fn vec4t_select[T](mask BVec4, if_true Vec4T[T], if_false Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{if mask.x { if_true.x } else { if_false.x }, if mask.y {
		if_true.y
	} else {
		if_false.y
	}, if mask.z { if_true.z } else { if_false.z }, if mask.w { if_true.w } else { if_false.w }}
}

// vec4t_sum adds all vectors in `vs` (glam's `Sum`); works for every alias.
pub fn vec4t_sum[T](vs []Vec4T[T]) Vec4T[T] {
	mut acc := Vec4T[T]{}
	for v in vs {
		acc = acc + v
	}
	return acc
}

// vec4t_product multiplies all vectors in `vs` component-wise (glam's
// `Product`); works for every alias.
pub fn vec4t_product[T](vs []Vec4T[T]) Vec4T[T] {
	mut acc := Vec4T[T]{T(1), T(1), T(1), T(1)}
	for v in vs {
		acc = acc * v
	}
	return acc
}

// --- constants -----------------------------------------------------------------

pub const dvec4_zero = DVec4{0, 0, 0, 0}
pub const dvec4_one = DVec4{1, 1, 1, 1}
pub const dvec4_neg_one = DVec4{-1, -1, -1, -1}
pub const dvec4_min = DVec4{f64_min, f64_min, f64_min, f64_min}
pub const dvec4_max = DVec4{f64_max, f64_max, f64_max, f64_max}
pub const dvec4_nan = DVec4{f64_nan, f64_nan, f64_nan, f64_nan}
pub const dvec4_infinity = DVec4{f64_infinity, f64_infinity, f64_infinity, f64_infinity}
pub const dvec4_neg_infinity = DVec4{f64_neg_infinity, f64_neg_infinity, f64_neg_infinity, f64_neg_infinity}
pub const dvec4_x = DVec4{1, 0, 0, 0}
pub const dvec4_y = DVec4{0, 1, 0, 0}
pub const dvec4_z = DVec4{0, 0, 1, 0}
pub const dvec4_w = DVec4{0, 0, 0, 1}
pub const dvec4_neg_x = DVec4{-1, 0, 0, 0}
pub const dvec4_neg_y = DVec4{0, -1, 0, 0}
pub const dvec4_neg_z = DVec4{0, 0, -1, 0}
pub const dvec4_neg_w = DVec4{0, 0, 0, -1}
pub const dvec4_axes = [dvec4_x, dvec4_y, dvec4_z, dvec4_w]!

pub const ivec4_zero = IVec4{0, 0, 0, 0}
pub const ivec4_one = IVec4{1, 1, 1, 1}
pub const ivec4_neg_one = IVec4{-1, -1, -1, -1}
pub const ivec4_min = IVec4{i32_min, i32_min, i32_min, i32_min}
pub const ivec4_max = IVec4{i32_max, i32_max, i32_max, i32_max}
pub const ivec4_x = IVec4{1, 0, 0, 0}
pub const ivec4_y = IVec4{0, 1, 0, 0}
pub const ivec4_z = IVec4{0, 0, 1, 0}
pub const ivec4_w = IVec4{0, 0, 0, 1}
pub const ivec4_neg_x = IVec4{-1, 0, 0, 0}
pub const ivec4_neg_y = IVec4{0, -1, 0, 0}
pub const ivec4_neg_z = IVec4{0, 0, -1, 0}
pub const ivec4_neg_w = IVec4{0, 0, 0, -1}
pub const ivec4_axes = [ivec4_x, ivec4_y, ivec4_z, ivec4_w]!

pub const uvec4_zero = UVec4{0, 0, 0, 0}
pub const uvec4_one = UVec4{1, 1, 1, 1}
pub const uvec4_min = UVec4{0, 0, 0, 0}
pub const uvec4_max = UVec4{u32_max, u32_max, u32_max, u32_max}
pub const uvec4_x = UVec4{1, 0, 0, 0}
pub const uvec4_y = UVec4{0, 1, 0, 0}
pub const uvec4_z = UVec4{0, 0, 1, 0}
pub const uvec4_w = UVec4{0, 0, 0, 1}
pub const uvec4_axes = [uvec4_x, uvec4_y, uvec4_z, uvec4_w]!

// --- operators: same type only, component-wise as in glam --------------------

// + adds component-wise.
pub fn (a Vec4T[T]) + (b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{a.x + b.x, a.y + b.y, a.z + b.z, a.w + b.w}
}

// - subtracts component-wise.
pub fn (a Vec4T[T]) - (b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{a.x - b.x, a.y - b.y, a.z - b.z, a.w - b.w}
}

// * multiplies component-wise.
pub fn (a Vec4T[T]) * (b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{a.x * b.x, a.y * b.y, a.z * b.z, a.w * b.w}
}

// / divides component-wise; integer division by zero panics, as in Rust.
pub fn (a Vec4T[T]) / (b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{a.x / b.x, a.y / b.y, a.z / b.z, a.w / b.w}
}

// % is Rust's `%` component-wise: `fmod` for floats, truncating remainder
// for integers.
pub fn (a Vec4T[T]) % (b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_rem(a.x, b.x), s_rem(a.y, b.y), s_rem(a.z, b.z), s_rem(a.w, b.w)}
}

// add_scalar adds `s` to each component (glam's `v + s`).
pub fn (a Vec4T[T]) add_scalar(s T) Vec4T[T] {
	return Vec4T[T]{a.x + s, a.y + s, a.z + s, a.w + s}
}

// sub_scalar subtracts `s` from each component (glam's `v - s`).
pub fn (a Vec4T[T]) sub_scalar(s T) Vec4T[T] {
	return Vec4T[T]{a.x - s, a.y - s, a.z - s, a.w - s}
}

// mul_scalar multiplies each component by `s` (glam's `v * s`, `s * v`).
pub fn (a Vec4T[T]) mul_scalar(s T) Vec4T[T] {
	return Vec4T[T]{a.x * s, a.y * s, a.z * s, a.w * s}
}

// div_scalar divides each component by `s` (glam's `v / s`).
pub fn (a Vec4T[T]) div_scalar(s T) Vec4T[T] {
	return Vec4T[T]{a.x / s, a.y / s, a.z / s, a.w / s}
}

// rem_scalar is glam's `v % s`.
pub fn (a Vec4T[T]) rem_scalar(s T) Vec4T[T] {
	return Vec4T[T]{s_rem(a.x, s), s_rem(a.y, s), s_rem(a.z, s), s_rem(a.w, s)}
}

// neg negates each component (glam's unary `-`; V cannot overload it).
pub fn (a Vec4T[T]) neg() Vec4T[T] {
	$if T is u32 {
		$compile_error('neg is not defined for UVec4')
	}
	return Vec4T[T]{-a.x, -a.y, -a.z, -a.w}
}

// get returns component `index` (0 to 3); other indices panic (glam's `v[i]`).
pub fn (a Vec4T[T]) get(index int) T {
	return match index {
		0 { a.x }
		1 { a.y }
		2 { a.z }
		3 { a.w }
		else { panic('index out of bounds') }
	}
}

// set sets component `index` (0 to 3); other indices panic (glam's `v[i] = s`).
pub fn (mut a Vec4T[T]) set(index int, value T) {
	match index {
		0 { a.x = value }
		1 { a.y = value }
		2 { a.z = value }
		3 { a.w = value }
		else { panic('index out of bounds') }
	}
}

// --- construction helpers and accessors ---------------------------------------

// map applies `f` to each component.
pub fn (a Vec4T[T]) map(f fn (T) T) Vec4T[T] {
	return Vec4T[T]{f(a.x), f(a.y), f(a.z), f(a.w)}
}

// to_array returns `[x, y, z, w]`.
pub fn (a Vec4T[T]) to_array() [4]T {
	return [a.x, a.y, a.z, a.w]!
}

// write_to_slice writes x, y, z and w to the first four elements of `s`;
// panics if there are fewer, as glam does.
pub fn (a Vec4T[T]) write_to_slice(mut s []T) {
	if s.len < 4 {
		panic('write_to_slice: expected at least 4 elements, got ${s.len}')
	}
	s[0] = a.x
	s[1] = a.y
	s[2] = a.z
	s[3] = a.w
}

// truncate drops w (glam's `truncate`, the `xyz` swizzle).
pub fn (a Vec4T[T]) truncate() Vec3T[T] {
	return Vec3T[T]{a.x, a.y, a.z}
}

// project divides x, y and z by w, the perspective divide (glam's
// `project`, `Vec3::from_homogeneous`); w must be non-zero.
pub fn (a Vec4T[T]) project() Vec3T[T] {
	$if T is $int {
		$compile_error('project is defined for float vectors only')
	}
	return vec3t_from_homogeneous(a)
}

// with_x returns the vector with x replaced.
pub fn (a Vec4T[T]) with_x(x T) Vec4T[T] {
	return Vec4T[T]{x, a.y, a.z, a.w}
}

// with_y returns the vector with y replaced.
pub fn (a Vec4T[T]) with_y(y T) Vec4T[T] {
	return Vec4T[T]{a.x, y, a.z, a.w}
}

// with_z returns the vector with z replaced.
pub fn (a Vec4T[T]) with_z(z T) Vec4T[T] {
	return Vec4T[T]{a.x, a.y, z, a.w}
}

// with_w returns the vector with w replaced.
pub fn (a Vec4T[T]) with_w(w T) Vec4T[T] {
	return Vec4T[T]{a.x, a.y, a.z, w}
}

// Swizzles that Bevy uses (spec §3.2); glam's full generated set is not
// reproduced.

// xy returns (x, y).
pub fn (a Vec4T[T]) xy() Vec2T[T] {
	return Vec2T[T]{a.x, a.y}
}

// xz returns (x, z).
pub fn (a Vec4T[T]) xz() Vec2T[T] {
	return Vec2T[T]{a.x, a.z}
}

// xw returns (x, w).
pub fn (a Vec4T[T]) xw() Vec2T[T] {
	return Vec2T[T]{a.x, a.w}
}

// yx returns (y, x).
pub fn (a Vec4T[T]) yx() Vec2T[T] {
	return Vec2T[T]{a.y, a.x}
}

// yz returns (y, z).
pub fn (a Vec4T[T]) yz() Vec2T[T] {
	return Vec2T[T]{a.y, a.z}
}

// zy returns (z, y).
pub fn (a Vec4T[T]) zy() Vec2T[T] {
	return Vec2T[T]{a.z, a.y}
}

// zw returns (z, w).
pub fn (a Vec4T[T]) zw() Vec2T[T] {
	return Vec2T[T]{a.z, a.w}
}

// xyz returns (x, y, z).
pub fn (a Vec4T[T]) xyz() Vec3T[T] {
	return Vec3T[T]{a.x, a.y, a.z}
}

// xzy returns (x, z, y).
pub fn (a Vec4T[T]) xzy() Vec3T[T] {
	return Vec3T[T]{a.x, a.z, a.y}
}

// yzx returns (y, z, x).
pub fn (a Vec4T[T]) yzx() Vec3T[T] {
	return Vec3T[T]{a.y, a.z, a.x}
}

// zxy returns (z, x, y).
pub fn (a Vec4T[T]) zxy() Vec3T[T] {
	return Vec3T[T]{a.z, a.x, a.y}
}

// --- reductions and comparisons ------------------------------------------------

// dot returns the dot product.
pub fn (a Vec4T[T]) dot(b Vec4T[T]) T {
	return (a.x * b.x) + (a.y * b.y) + (a.z * b.z) + (a.w * b.w)
}

// dot_into_vec returns the dot product in every component.
pub fn (a Vec4T[T]) dot_into_vec(b Vec4T[T]) Vec4T[T] {
	d := a.dot(b)
	return Vec4T[T]{d, d, d, d}
}

// min returns the component-wise minimum (glam's scalar rule: `a < b ? a : b`,
// so a NaN in `a` yields `b`).
pub fn (a Vec4T[T]) min(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_min2(a.x, b.x), s_min2(a.y, b.y), s_min2(a.z, b.z), s_min2(a.w, b.w)}
}

// max returns the component-wise maximum (`a > b ? a : b`).
pub fn (a Vec4T[T]) max(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_max2(a.x, b.x), s_max2(a.y, b.y), s_max2(a.z, b.z), s_max2(a.w, b.w)}
}

// clamp clamps each component to [min, max]; `-d volery_math_assert`
// checks `min <= max`, as glam's `glam_assert` does.
pub fn (a Vec4T[T]) clamp(min Vec4T[T], max Vec4T[T]) Vec4T[T] {
	$if volery_math_assert ? {
		assert min.cmple(max).all(), 'clamp: expected min <= max'
	}
	return a.max(min).min(max)
}

// min_element returns the smallest component (glam: `min(x, min(y, min(z, w)))`).
pub fn (a Vec4T[T]) min_element() T {
	return s_min2(a.x, s_min2(a.y, s_min2(a.z, a.w)))
}

// max_element returns the largest component (glam: `max(x, max(y, max(z, w)))`).
pub fn (a Vec4T[T]) max_element() T {
	return s_max2(a.x, s_max2(a.y, s_max2(a.z, a.w)))
}

// min_position returns the index of the smallest component (first on ties).
pub fn (a Vec4T[T]) min_position() int {
	mut min := a.x
	mut index := 0
	if a.y < min {
		min = a.y
		index = 1
	}
	if a.z < min {
		min = a.z
		index = 2
	}
	if a.w < min {
		index = 3
	}
	return index
}

// max_position returns the index of the largest component (first on ties).
pub fn (a Vec4T[T]) max_position() int {
	mut max := a.x
	mut index := 0
	if a.y > max {
		max = a.y
		index = 1
	}
	if a.z > max {
		max = a.z
		index = 2
	}
	if a.w > max {
		index = 3
	}
	return index
}

// element_sum returns x + y + z + w.
pub fn (a Vec4T[T]) element_sum() T {
	return a.x + a.y + a.z + a.w
}

// element_product returns x * y * z * w.
pub fn (a Vec4T[T]) element_product() T {
	return a.x * a.y * a.z * a.w
}

// cmpeq compares component-wise with `==`.
pub fn (a Vec4T[T]) cmpeq(b Vec4T[T]) BVec4 {
	return BVec4{a.x == b.x, a.y == b.y, a.z == b.z, a.w == b.w}
}

// cmpne compares component-wise with `!=`.
pub fn (a Vec4T[T]) cmpne(b Vec4T[T]) BVec4 {
	return BVec4{a.x != b.x, a.y != b.y, a.z != b.z, a.w != b.w}
}

// cmpge compares component-wise with `>=`.
pub fn (a Vec4T[T]) cmpge(b Vec4T[T]) BVec4 {
	return BVec4{a.x >= b.x, a.y >= b.y, a.z >= b.z, a.w >= b.w}
}

// cmpgt compares component-wise with `>`.
pub fn (a Vec4T[T]) cmpgt(b Vec4T[T]) BVec4 {
	return BVec4{a.x > b.x, a.y > b.y, a.z > b.z, a.w > b.w}
}

// cmple compares component-wise with `<=`.
pub fn (a Vec4T[T]) cmple(b Vec4T[T]) BVec4 {
	return BVec4{a.x <= b.x, a.y <= b.y, a.z <= b.z, a.w <= b.w}
}

// cmplt compares component-wise with `<`.
pub fn (a Vec4T[T]) cmplt(b Vec4T[T]) BVec4 {
	return BVec4{a.x < b.x, a.y < b.y, a.z < b.z, a.w < b.w}
}

// length_squared returns x² + y² + z² + w².
pub fn (a Vec4T[T]) length_squared() T {
	return a.dot(a)
}

// --- signed (f32, f64, i32) ------------------------------------------------------

// abs returns the absolute value of each component.
pub fn (a Vec4T[T]) abs() Vec4T[T] {
	return Vec4T[T]{s_abs(a.x), s_abs(a.y), s_abs(a.z), s_abs(a.w)}
}

// signum returns the sign of each component (floats: ±1 by sign bit, NaN
// stays NaN; integers: -1, 0 or 1).
pub fn (a Vec4T[T]) signum() Vec4T[T] {
	return Vec4T[T]{s_signum(a.x), s_signum(a.y), s_signum(a.z), s_signum(a.w)}
}

// is_negative_bitmask returns the sign of x, y, z and w in bits 0 to 3
// (floats: the sign bit, so -0.0 counts).
pub fn (a Vec4T[T]) is_negative_bitmask() u32 {
	return u32(s_is_sign_negative(a.x)) | (u32(s_is_sign_negative(a.y)) << 1) | (u32(s_is_sign_negative(a.z)) << 2) | (u32(s_is_sign_negative(a.w)) << 3)
}

// is_negative_mask returns the sign of each component as a mask.
pub fn (a Vec4T[T]) is_negative_mask() BVec4 {
	return BVec4{s_is_sign_negative(a.x), s_is_sign_negative(a.y), s_is_sign_negative(a.z), s_is_sign_negative(a.w)}
}

// distance_squared returns the squared distance to `b`.
pub fn (a Vec4T[T]) distance_squared(b Vec4T[T]) T {
	$if T is u32 {
		$compile_error('distance_squared is not defined for UVec4')
	}
	return (a - b).length_squared()
}

// div_euclid is Rust's Euclidean division, component-wise.
pub fn (a Vec4T[T]) div_euclid(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_div_euclid(a.x, b.x), s_div_euclid(a.y, b.y), s_div_euclid(a.z, b.z), s_div_euclid(a.w, b.w)}
}

// rem_euclid is Rust's Euclidean remainder (never negative), component-wise.
pub fn (a Vec4T[T]) rem_euclid(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_rem_euclid(a.x, b.x), s_rem_euclid(a.y, b.y), s_rem_euclid(a.z, b.z), s_rem_euclid(a.w, b.w)}
}

// --- float only -----------------------------------------------------------------

// copysign returns each component with the sign of the matching one in `b`.
pub fn (a Vec4T[T]) copysign(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_copysign(a.x, b.x), s_copysign(a.y, b.y), s_copysign(a.z, b.z), s_copysign(a.w, b.w)}
}

// is_finite reports whether every component is finite.
pub fn (a Vec4T[T]) is_finite() bool {
	return s_is_finite(a.x) && s_is_finite(a.y) && s_is_finite(a.z) && s_is_finite(a.w)
}

// is_finite_mask reports per component whether it is finite.
pub fn (a Vec4T[T]) is_finite_mask() BVec4 {
	return BVec4{s_is_finite(a.x), s_is_finite(a.y), s_is_finite(a.z), s_is_finite(a.w)}
}

// is_nan reports whether any component is NaN.
pub fn (a Vec4T[T]) is_nan() bool {
	return s_is_nan(a.x) || s_is_nan(a.y) || s_is_nan(a.z) || s_is_nan(a.w)
}

// is_nan_mask reports per component whether it is NaN.
pub fn (a Vec4T[T]) is_nan_mask() BVec4 {
	return BVec4{s_is_nan(a.x), s_is_nan(a.y), s_is_nan(a.z), s_is_nan(a.w)}
}

// length returns the Euclidean length.
pub fn (a Vec4T[T]) length() T {
	return s_sqrt(a.dot(a))
}

// length_recip returns 1 / length.
pub fn (a Vec4T[T]) length_recip() T {
	return T(1) / a.length()
}

// distance returns the distance to `b`.
pub fn (a Vec4T[T]) distance(b Vec4T[T]) T {
	return (a - b).length()
}

// normalize returns the vector scaled to length 1. A zero, infinite or NaN
// vector gives a non-finite result (`-d volery_math_assert` asserts).
pub fn (a Vec4T[T]) normalize() Vec4T[T] {
	n := a.mul_scalar(a.length_recip())
	$if volery_math_assert ? {
		assert n.is_finite(), 'normalize: result is not finite'
	}
	return n
}

// try_normalize returns the normalized vector, or none when the length is
// zero, infinite or NaN.
pub fn (a Vec4T[T]) try_normalize() ?Vec4T[T] {
	rcp := a.length_recip()
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp)
	}
	return none
}

// normalize_or returns the normalized vector, or `fallback`.
pub fn (a Vec4T[T]) normalize_or(fallback Vec4T[T]) Vec4T[T] {
	rcp := a.length_recip()
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp)
	}
	return fallback
}

// normalize_or_zero returns the normalized vector, or zero.
pub fn (a Vec4T[T]) normalize_or_zero() Vec4T[T] {
	return a.normalize_or(Vec4T[T]{})
}

// normalize_and_length returns the normalized vector and the original
// length, or (+X, 0) when it cannot be normalized.
pub fn (a Vec4T[T]) normalize_and_length() (Vec4T[T], T) {
	length := a.length()
	rcp := T(1) / length
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp), length
	}
	return Vec4T[T]{T(1), T(0), T(0), T(0)}, T(0)
}

// is_normalized reports whether the length is 1 within 2e-4 (on the squared length).
pub fn (a Vec4T[T]) is_normalized() bool {
	return s_abs(a.length_squared() - T(1)) <= T(2e-4)
}

// project_onto returns the projection of the vector onto `b` (non-zero).
pub fn (a Vec4T[T]) project_onto(b Vec4T[T]) Vec4T[T] {
	b_len_sq := b.dot(b)
	$if volery_math_assert ? {
		assert b_len_sq != 0
	}
	return b.mul_scalar(a.dot(b) / b_len_sq)
}

// reject_from returns the vector minus its projection onto `b` (non-zero).
pub fn (a Vec4T[T]) reject_from(b Vec4T[T]) Vec4T[T] {
	return a - a.project_onto(b)
}

// project_onto_normalized projects onto the unit vector `b`.
pub fn (a Vec4T[T]) project_onto_normalized(b Vec4T[T]) Vec4T[T] {
	$if volery_math_assert ? {
		assert b.is_normalized()
	}
	return b.mul_scalar(a.dot(b))
}

// reject_from_normalized rejects from the unit vector `b`.
pub fn (a Vec4T[T]) reject_from_normalized(b Vec4T[T]) Vec4T[T] {
	return a - a.project_onto_normalized(b)
}

// round rounds each component, half away from zero.
pub fn (a Vec4T[T]) round() Vec4T[T] {
	return Vec4T[T]{s_round(a.x), s_round(a.y), s_round(a.z), s_round(a.w)}
}

// floor rounds each component toward negative infinity.
pub fn (a Vec4T[T]) floor() Vec4T[T] {
	return Vec4T[T]{s_floor(a.x), s_floor(a.y), s_floor(a.z), s_floor(a.w)}
}

// ceil rounds each component toward positive infinity.
pub fn (a Vec4T[T]) ceil() Vec4T[T] {
	return Vec4T[T]{s_ceil(a.x), s_ceil(a.y), s_ceil(a.z), s_ceil(a.w)}
}

// trunc rounds each component toward zero.
pub fn (a Vec4T[T]) trunc() Vec4T[T] {
	return Vec4T[T]{s_trunc(a.x), s_trunc(a.y), s_trunc(a.z), s_trunc(a.w)}
}

// step returns 0 where `b` is less than the component and 1 elsewhere
// (glam's `step(self, rhs)`: `select(rhs < self, 0, 1)`).
pub fn (a Vec4T[T]) step(b Vec4T[T]) Vec4T[T] {
	return vec4t_select(b.cmplt(a), Vec4T[T]{}, Vec4T[T]{T(1), T(1), T(1), T(1)})
}

// smoothstep is the Hermite interpolation between `edge0` and `edge1`.
pub fn (a Vec4T[T]) smoothstep(edge0 Vec4T[T], edge1 Vec4T[T]) Vec4T[T] {
	$if volery_math_assert ? {
		assert edge0.cmplt(edge1).all()
	}
	t := ((a - edge0) / (edge1 - edge0)).saturate()
	three := Vec4T[T]{T(3), T(3), T(3), T(3)}
	two := Vec4T[T]{T(2), T(2), T(2), T(2)}
	return t * t * (three - two * t)
}

// saturate clamps each component to [0, 1].
pub fn (a Vec4T[T]) saturate() Vec4T[T] {
	return a.clamp(Vec4T[T]{}, Vec4T[T]{T(1), T(1), T(1), T(1)})
}

// fract returns `a - trunc(a)` (Rust's `fract`: negative for negative input).
pub fn (a Vec4T[T]) fract() Vec4T[T] {
	return a - a.trunc()
}

// fract_gl returns `a - floor(a)` (GLSL's `fract`: always in [0, 1)).
pub fn (a Vec4T[T]) fract_gl() Vec4T[T] {
	return a - a.floor()
}

// exp returns e^x per component.
pub fn (a Vec4T[T]) exp() Vec4T[T] {
	return Vec4T[T]{s_exp(a.x), s_exp(a.y), s_exp(a.z), s_exp(a.w)}
}

// exp2 returns 2^x per component.
pub fn (a Vec4T[T]) exp2() Vec4T[T] {
	return Vec4T[T]{s_exp2(a.x), s_exp2(a.y), s_exp2(a.z), s_exp2(a.w)}
}

// ln returns the natural logarithm per component.
pub fn (a Vec4T[T]) ln() Vec4T[T] {
	return Vec4T[T]{s_ln(a.x), s_ln(a.y), s_ln(a.z), s_ln(a.w)}
}

// log2 returns the base-2 logarithm per component.
pub fn (a Vec4T[T]) log2() Vec4T[T] {
	return Vec4T[T]{s_log2(a.x), s_log2(a.y), s_log2(a.z), s_log2(a.w)}
}

// powf raises each component to `n`.
pub fn (a Vec4T[T]) powf(n T) Vec4T[T] {
	return Vec4T[T]{s_powf(a.x, n), s_powf(a.y, n), s_powf(a.z, n), s_powf(a.w, n)}
}

// sqrt returns the square root per component.
pub fn (a Vec4T[T]) sqrt() Vec4T[T] {
	return Vec4T[T]{s_sqrt(a.x), s_sqrt(a.y), s_sqrt(a.z), s_sqrt(a.w)}
}

// cos returns the cosine per component.
pub fn (a Vec4T[T]) cos() Vec4T[T] {
	return Vec4T[T]{s_cos(a.x), s_cos(a.y), s_cos(a.z), s_cos(a.w)}
}

// sin returns the sine per component.
pub fn (a Vec4T[T]) sin() Vec4T[T] {
	return Vec4T[T]{s_sin(a.x), s_sin(a.y), s_sin(a.z), s_sin(a.w)}
}

// sin_cos returns the sine and cosine per component.
pub fn (a Vec4T[T]) sin_cos() (Vec4T[T], Vec4T[T]) {
	sx, cx := s_sin_cos(a.x)
	sy, cy := s_sin_cos(a.y)
	sz, cz := s_sin_cos(a.z)
	sw, cw := s_sin_cos(a.w)
	return Vec4T[T]{sx, sy, sz, sw}, Vec4T[T]{cx, cy, cz, cw}
}

// recip returns 1 / x per component.
pub fn (a Vec4T[T]) recip() Vec4T[T] {
	return Vec4T[T]{T(1) / a.x, T(1) / a.y, T(1) / a.z, T(1) / a.w}
}

// lerp returns `a * (1 - s) + b * s`.
pub fn (a Vec4T[T]) lerp(b Vec4T[T], s T) Vec4T[T] {
	return a.mul_scalar(T(1) - s) + b.mul_scalar(s)
}

// lerp_monotonic returns `a + (b - a) * s`, monotonic in `s`.
pub fn (a Vec4T[T]) lerp_monotonic(b Vec4T[T], s T) Vec4T[T] {
	return a + (b - a).mul_scalar(s)
}

// move_towards moves toward `b` by at most `d`.
pub fn (a Vec4T[T]) move_towards(b Vec4T[T], d T) Vec4T[T] {
	diff := b - a
	len := diff.length()
	if len <= d || len <= T(1e-4) {
		return b
	}
	return a + diff.div_scalar(len).mul_scalar(d)
}

// midpoint returns `(a + b) * 0.5`.
pub fn (a Vec4T[T]) midpoint(b Vec4T[T]) Vec4T[T] {
	return (a + b).mul_scalar(T(0.5))
}

// abs_diff_eq reports whether every component differs by at most `max_abs_diff`.
pub fn (a Vec4T[T]) abs_diff_eq(b Vec4T[T], max_abs_diff T) bool {
	m := max_abs_diff
	return (a - b).abs().cmple(Vec4T[T]{m, m, m, m}).all()
}

// clamp_length scales the vector so its length lies in [min, max].
pub fn (a Vec4T[T]) clamp_length(min T, max T) Vec4T[T] {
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
pub fn (a Vec4T[T]) clamp_length_max(max T) Vec4T[T] {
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
pub fn (a Vec4T[T]) clamp_length_min(min T) Vec4T[T] {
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
pub fn (a Vec4T[T]) mul_add(m Vec4T[T], b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_mul_add(a.x, m.x, b.x), s_mul_add(a.y, m.y, b.y), s_mul_add(a.z, m.z, b.z), s_mul_add(a.w, m.w, b.w)}
}

// reflect reflects off a plane with the unit `normal`.
pub fn (a Vec4T[T]) reflect(normal Vec4T[T]) Vec4T[T] {
	$if volery_math_assert ? {
		assert normal.is_normalized()
	}
	return a - normal.mul_scalar(T(2) * a.dot(normal))
}

// refract refracts the unit vector through a surface with unit `normal`
// and ratio of indices `eta`; zero on total internal reflection.
pub fn (a Vec4T[T]) refract(normal Vec4T[T], eta T) Vec4T[T] {
	$if volery_math_assert ? {
		assert a.is_normalized() && normal.is_normalized()
	}
	n_dot_i := normal.dot(a)
	k := T(1) - eta * eta * (T(1) - n_dot_i * n_dot_i)
	if k >= 0 {
		return a.mul_scalar(eta) - normal.mul_scalar(eta * n_dot_i + s_sqrt(k))
	}
	return Vec4T[T]{}
}

// --- conversions (Rust's `as`: float to integer truncates and saturates) --------

// as_vec4 converts to the SIMD-layout Vec4 (glam's `as_vec4`; on
// `Vec4T[f32]` it is the conversion from the generic form).
pub fn (a Vec4T[T]) as_vec4() Vec4 {
	return Vec4{s_as[T, f32](a.x), s_as[T, f32](a.y), s_as[T, f32](a.z), s_as[T, f32](a.w)}
}

// as_dvec4 converts to DVec4.
pub fn (a Vec4T[T]) as_dvec4() DVec4 {
	return DVec4{s_as[T, f64](a.x), s_as[T, f64](a.y), s_as[T, f64](a.z), s_as[T, f64](a.w)}
}

// as_ivec4 converts to IVec4.
pub fn (a Vec4T[T]) as_ivec4() IVec4 {
	return IVec4{s_as[T, i32](a.x), s_as[T, i32](a.y), s_as[T, i32](a.z), s_as[T, i32](a.w)}
}

// as_uvec4 converts to UVec4.
pub fn (a Vec4T[T]) as_uvec4() UVec4 {
	return UVec4{s_as[T, u32](a.x), s_as[T, u32](a.y), s_as[T, u32](a.z), s_as[T, u32](a.w)}
}

// try_into_ivec4 converts a UVec4 to IVec4, failing if a component exceeds
// i32's range (glam's `IVec4::try_from(UVec4)`).
pub fn (a Vec4T[T]) try_into_ivec4() !IVec4 {
	$if T is u32 {
		lim := u32(i32_max)
		if a.x > lim || a.y > lim || a.z > lim || a.w > lim {
			return error('try_into_ivec4: component out of range for i32')
		}
		return IVec4{i32(a.x), i32(a.y), i32(a.z), i32(a.w)}
	} $else {
		$compile_error('try_into_ivec4 is defined for UVec4 only')
	}
}

// try_into_uvec4 converts an IVec4 to UVec4, failing on a negative
// component (glam's `UVec4::try_from(IVec4)`).
pub fn (a Vec4T[T]) try_into_uvec4() !UVec4 {
	$if T is i32 {
		if a.x < 0 || a.y < 0 || a.z < 0 || a.w < 0 {
			return error('try_into_uvec4: negative component')
		}
		return UVec4{u32(a.x), u32(a.y), u32(a.z), u32(a.w)}
	} $else {
		$compile_error('try_into_uvec4 is defined for IVec4 only')
	}
}

// --- integer only (i32, u32) -------------------------------------------------------

// manhattan_distance returns the sum of |Δ| per component as u32 (wrapping
// on overflow).
pub fn (a Vec4T[T]) manhattan_distance(b Vec4T[T]) u32 {
	return s_abs_diff(a.x, b.x) + s_abs_diff(a.y, b.y) + s_abs_diff(a.z, b.z) + s_abs_diff(a.w,
		b.w)
}

// checked_manhattan_distance returns the sum of |Δ| per component, or none
// on u32 overflow.
pub fn (a Vec4T[T]) checked_manhattan_distance(b Vec4T[T]) ?u32 {
	mut d := s_checked_add(s_abs_diff(a.x, b.x), s_abs_diff(a.y, b.y))?
	d = s_checked_add(d, s_abs_diff(a.z, b.z))?
	return s_checked_add(d, s_abs_diff(a.w, b.w))
}

// chebyshev_distance returns the largest |Δ| of any component as u32.
pub fn (a Vec4T[T]) chebyshev_distance(b Vec4T[T]) u32 {
	return s_max2(s_max2(s_abs_diff(a.x, b.x), s_abs_diff(a.y, b.y)), s_max2(s_abs_diff(a.z,
		b.z), s_abs_diff(a.w, b.w)))
}

// checked_add adds component-wise, or returns none on overflow.
pub fn (a Vec4T[T]) checked_add(b Vec4T[T]) ?Vec4T[T] {
	return Vec4T[T]{s_checked_add(a.x, b.x)?, s_checked_add(a.y, b.y)?, s_checked_add(a.z,
		b.z)?, s_checked_add(a.w, b.w)?}
}

// checked_sub subtracts component-wise, or returns none on overflow.
pub fn (a Vec4T[T]) checked_sub(b Vec4T[T]) ?Vec4T[T] {
	return Vec4T[T]{s_checked_sub(a.x, b.x)?, s_checked_sub(a.y, b.y)?, s_checked_sub(a.z,
		b.z)?, s_checked_sub(a.w, b.w)?}
}

// checked_mul multiplies component-wise, or returns none on overflow.
pub fn (a Vec4T[T]) checked_mul(b Vec4T[T]) ?Vec4T[T] {
	return Vec4T[T]{s_checked_mul(a.x, b.x)?, s_checked_mul(a.y, b.y)?, s_checked_mul(a.z,
		b.z)?, s_checked_mul(a.w, b.w)?}
}

// checked_div divides component-wise, or returns none on division by zero
// or overflow.
pub fn (a Vec4T[T]) checked_div(b Vec4T[T]) ?Vec4T[T] {
	return Vec4T[T]{s_checked_div(a.x, b.x)?, s_checked_div(a.y, b.y)?, s_checked_div(a.z,
		b.z)?, s_checked_div(a.w, b.w)?}
}

// wrapping_add adds component-wise, wrapping on overflow.
pub fn (a Vec4T[T]) wrapping_add(b Vec4T[T]) Vec4T[T] {
	$if T is $float {
		$compile_error('wrapping_add is defined for integer vectors only')
	}
	return a + b
}

// wrapping_sub subtracts component-wise, wrapping on overflow.
pub fn (a Vec4T[T]) wrapping_sub(b Vec4T[T]) Vec4T[T] {
	$if T is $float {
		$compile_error('wrapping_sub is defined for integer vectors only')
	}
	return a - b
}

// wrapping_mul multiplies component-wise, wrapping on overflow.
pub fn (a Vec4T[T]) wrapping_mul(b Vec4T[T]) Vec4T[T] {
	$if T is $float {
		$compile_error('wrapping_mul is defined for integer vectors only')
	}
	return a * b
}

// wrapping_div divides component-wise (i32::MIN / -1 wraps to i32::MIN);
// division by zero panics.
pub fn (a Vec4T[T]) wrapping_div(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_wrapping_div(a.x, b.x), s_wrapping_div(a.y, b.y), s_wrapping_div(a.z,
		b.z), s_wrapping_div(a.w, b.w)}
}

// saturating_add adds component-wise, clamping at the type's bounds.
pub fn (a Vec4T[T]) saturating_add(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_saturating_add(a.x, b.x), s_saturating_add(a.y, b.y), s_saturating_add(a.z,
		b.z), s_saturating_add(a.w, b.w)}
}

// saturating_sub subtracts component-wise, clamping at the type's bounds.
pub fn (a Vec4T[T]) saturating_sub(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_saturating_sub(a.x, b.x), s_saturating_sub(a.y, b.y), s_saturating_sub(a.z,
		b.z), s_saturating_sub(a.w, b.w)}
}

// saturating_mul multiplies component-wise, clamping at the type's bounds.
pub fn (a Vec4T[T]) saturating_mul(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_saturating_mul(a.x, b.x), s_saturating_mul(a.y, b.y), s_saturating_mul(a.z,
		b.z), s_saturating_mul(a.w, b.w)}
}

// saturating_div divides component-wise (i32::MIN / -1 gives i32::MAX).
pub fn (a Vec4T[T]) saturating_div(b Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{s_saturating_div(a.x, b.x), s_saturating_div(a.y, b.y), s_saturating_div(a.z,
		b.z), s_saturating_div(a.w, b.w)}
}

// checked_add_unsigned adds a UVec4 to an IVec4, or returns none on overflow.
pub fn (a Vec4T[T]) checked_add_unsigned(b UVec4) ?Vec4T[T] {
	$if T is i32 {
		return Vec4T[T]{checked_add_unsigned(a.x, b.x)?, checked_add_unsigned(a.y, b.y)?, checked_add_unsigned(a.z,
			b.z)?, checked_add_unsigned(a.w, b.w)?}
	} $else {
		$compile_error('checked_add_unsigned is defined for IVec4 only')
	}
}

// checked_sub_unsigned subtracts a UVec4 from an IVec4, or returns none on overflow.
pub fn (a Vec4T[T]) checked_sub_unsigned(b UVec4) ?Vec4T[T] {
	$if T is i32 {
		return Vec4T[T]{checked_sub_unsigned(a.x, b.x)?, checked_sub_unsigned(a.y, b.y)?, checked_sub_unsigned(a.z,
			b.z)?, checked_sub_unsigned(a.w, b.w)?}
	} $else {
		$compile_error('checked_sub_unsigned is defined for IVec4 only')
	}
}

// wrapping_add_unsigned adds a UVec4 to an IVec4, wrapping on overflow.
pub fn (a Vec4T[T]) wrapping_add_unsigned(b UVec4) Vec4T[T] {
	$if T is i32 {
		return Vec4T[T]{i32(u32(a.x) + b.x), i32(u32(a.y) + b.y), i32(u32(a.z) + b.z), i32(u32(a.w) +
			b.w)}
	} $else {
		$compile_error('wrapping_add_unsigned is defined for IVec4 only')
	}
}

// wrapping_sub_unsigned subtracts a UVec4 from an IVec4, wrapping on overflow.
pub fn (a Vec4T[T]) wrapping_sub_unsigned(b UVec4) Vec4T[T] {
	$if T is i32 {
		return Vec4T[T]{i32(u32(a.x) - b.x), i32(u32(a.y) - b.y), i32(u32(a.z) - b.z), i32(u32(a.w) - b.w)}
	} $else {
		$compile_error('wrapping_sub_unsigned is defined for IVec4 only')
	}
}

// saturating_add_unsigned adds a UVec4 to an IVec4, clamping at i32::MAX.
pub fn (a Vec4T[T]) saturating_add_unsigned(b UVec4) Vec4T[T] {
	$if T is i32 {
		return Vec4T[T]{saturating_add_unsigned(a.x, b.x), saturating_add_unsigned(a.y, b.y), saturating_add_unsigned(a.z,
			b.z), saturating_add_unsigned(a.w, b.w)}
	} $else {
		$compile_error('saturating_add_unsigned is defined for IVec4 only')
	}
}

// saturating_sub_unsigned subtracts a UVec4 from an IVec4, clamping at i32::MIN.
pub fn (a Vec4T[T]) saturating_sub_unsigned(b UVec4) Vec4T[T] {
	$if T is i32 {
		return Vec4T[T]{saturating_sub_unsigned(a.x, b.x), saturating_sub_unsigned(a.y, b.y), saturating_sub_unsigned(a.z,
			b.z), saturating_sub_unsigned(a.w, b.w)}
	} $else {
		$compile_error('saturating_sub_unsigned is defined for IVec4 only')
	}
}

// checked_add_signed adds an IVec4 to a UVec4, or returns none if a
// component leaves u32's range.
pub fn (a Vec4T[T]) checked_add_signed(b IVec4) ?Vec4T[T] {
	$if T is u32 {
		return Vec4T[T]{checked_add_signed(a.x, b.x)?, checked_add_signed(a.y, b.y)?, checked_add_signed(a.z,
			b.z)?, checked_add_signed(a.w, b.w)?}
	} $else {
		$compile_error('checked_add_signed is defined for UVec4 only')
	}
}

// wrapping_add_signed adds an IVec4 to a UVec4, wrapping on overflow.
pub fn (a Vec4T[T]) wrapping_add_signed(b IVec4) Vec4T[T] {
	$if T is u32 {
		return Vec4T[T]{a.x + u32(b.x), a.y + u32(b.y), a.z + u32(b.z), a.w + u32(b.w)}
	} $else {
		$compile_error('wrapping_add_signed is defined for UVec4 only')
	}
}

// saturating_add_signed adds an IVec4 to a UVec4, clamping to u32's range.
pub fn (a Vec4T[T]) saturating_add_signed(b IVec4) Vec4T[T] {
	$if T is u32 {
		return Vec4T[T]{saturating_add_signed(a.x, b.x), saturating_add_signed(a.y, b.y), saturating_add_signed(a.z,
			b.z), saturating_add_signed(a.w, b.w)}
	} $else {
		$compile_error('saturating_add_signed is defined for UVec4 only')
	}
}

// not is the bitwise NOT per component (glam's `!`).
pub fn (a Vec4T[T]) not() Vec4T[T] {
	$if T is $float {
		$compile_error('not is defined for integer vectors only')
	}
	return Vec4T[T]{~a.x, ~a.y, ~a.z, ~a.w}
}

// bitand is the bitwise AND per component (glam's `&`).
pub fn (a Vec4T[T]) bitand(b Vec4T[T]) Vec4T[T] {
	$if T is $float {
		$compile_error('bitand is defined for integer vectors only')
	}
	return Vec4T[T]{a.x & b.x, a.y & b.y, a.z & b.z, a.w & b.w}
}

// bitor is the bitwise OR per component (glam's `|`).
pub fn (a Vec4T[T]) bitor(b Vec4T[T]) Vec4T[T] {
	$if T is $float {
		$compile_error('bitor is defined for integer vectors only')
	}
	return Vec4T[T]{a.x | b.x, a.y | b.y, a.z | b.z, a.w | b.w}
}

// bitxor is the bitwise XOR per component (glam's `^`).
pub fn (a Vec4T[T]) bitxor(b Vec4T[T]) Vec4T[T] {
	$if T is $float {
		$compile_error('bitxor is defined for integer vectors only')
	}
	return Vec4T[T]{a.x ^ b.x, a.y ^ b.y, a.z ^ b.z, a.w ^ b.w}
}

// bitand_scalar is the bitwise AND with `s` (glam's `v & s`).
pub fn (a Vec4T[T]) bitand_scalar(s T) Vec4T[T] {
	return a.bitand(Vec4T[T]{s, s, s, s})
}

// bitor_scalar is the bitwise OR with `s` (glam's `v | s`).
pub fn (a Vec4T[T]) bitor_scalar(s T) Vec4T[T] {
	return a.bitor(Vec4T[T]{s, s, s, s})
}

// bitxor_scalar is the bitwise XOR with `s` (glam's `v ^ s`).
pub fn (a Vec4T[T]) bitxor_scalar(s T) Vec4T[T] {
	return a.bitxor(Vec4T[T]{s, s, s, s})
}

// shl_scalar shifts each component left by `n` (glam's `v << n`). The
// amount is masked to the type width, as Rust does in release builds.
pub fn (a Vec4T[T]) shl_scalar[U](n U) Vec4T[T] {
	$if T is $float {
		$compile_error('shl_scalar is defined for integer vectors only')
	}
	k := u32(n) & 31
	return Vec4T[T]{a.x << k, a.y << k, a.z << k, a.w << k}
}

// shr_scalar shifts each component right by `n` (arithmetic for IVec4).
pub fn (a Vec4T[T]) shr_scalar[U](n U) Vec4T[T] {
	$if T is $float {
		$compile_error('shr_scalar is defined for integer vectors only')
	}
	k := u32(n) & 31
	return Vec4T[T]{a.x >> k, a.y >> k, a.z >> k, a.w >> k}
}

// shl_ivec4 shifts each component left by the matching IVec4 component.
pub fn (a Vec4T[T]) shl_ivec4(b IVec4) Vec4T[T] {
	$if T is $float {
		$compile_error('shl_ivec4 is defined for integer vectors only')
	}
	return Vec4T[T]{a.x << (u32(b.x) & 31), a.y << (u32(b.y) & 31), a.z << (u32(b.z) & 31), a.w << (u32(b.w) & 31)}
}

// shr_ivec4 shifts each component right by the matching IVec4 component.
pub fn (a Vec4T[T]) shr_ivec4(b IVec4) Vec4T[T] {
	$if T is $float {
		$compile_error('shr_ivec4 is defined for integer vectors only')
	}
	return Vec4T[T]{a.x >> (u32(b.x) & 31), a.y >> (u32(b.y) & 31), a.z >> (u32(b.z) & 31), a.w >> (u32(b.w) & 31)}
}

// shl_uvec4 shifts each component left by the matching UVec4 component.
pub fn (a Vec4T[T]) shl_uvec4(b UVec4) Vec4T[T] {
	$if T is $float {
		$compile_error('shl_uvec4 is defined for integer vectors only')
	}
	return Vec4T[T]{a.x << (b.x & 31), a.y << (b.y & 31), a.z << (b.z & 31), a.w << (b.w & 31)}
}

// shr_uvec4 shifts each component right by the matching UVec4 component.
pub fn (a Vec4T[T]) shr_uvec4(b UVec4) Vec4T[T] {
	$if T is $float {
		$compile_error('shr_uvec4 is defined for integer vectors only')
	}
	return Vec4T[T]{a.x >> (b.x & 31), a.y >> (b.y & 31), a.z >> (b.z & 31), a.w >> (b.w & 31)}
}

// --- formatting ----------------------------------------------------------------

// str formats like glam's `Display`: `[1, 2, 3, 4]`, `[1.5, -2, 0.25, 0]`.
pub fn (a Vec4T[T]) str() string {
	return '[${s_str(a.x)}, ${s_str(a.y)}, ${s_str(a.z)}, ${s_str(a.w)}]'
}

// V gives each alias its own generated `str()` (`math.DVec4([1, 2, 3, 4])`),
// so the aliases forward to the generic one.

// str formats like glam's `Display`: `[1, 2, 3, 4]`.
pub fn (a DVec4) str() string {
	return Vec4T[f64](a).str()
}

// str formats like glam's `Display`: `[1, 2, 3, 4]`.
pub fn (a IVec4) str() string {
	return Vec4T[i32](a).str()
}

// str formats like glam's `Display`: `[1, 2, 3, 4]`.
pub fn (a UVec4) str() string {
	return Vec4T[u32](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Vec4T[T]) str_prec(digits int) string {
	$if T is $float {
		xs := strconv.f64_to_str_lnd1(f64(a.x), digits)
		ys := strconv.f64_to_str_lnd1(f64(a.y), digits)
		zs := strconv.f64_to_str_lnd1(f64(a.z), digits)
		ws := strconv.f64_to_str_lnd1(f64(a.w), digits)
		return '[${xs}, ${ys}, ${zs}, ${ws}]'
	} $else {
		return a.str()
	}
}
