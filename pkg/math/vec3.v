// 3-component vectors: glam 0.33's `Vec3`, `DVec3`, `IVec3` and `UVec3`
// (src/f32/vec3.rs, src/f64/dvec3.rs, src/i32/ivec3.rs, src/u32/uvec3.rs)
// as one generic. Methods glam defines only for some element types fail to
// compile on the others. Conventions: math/README.md.
module math

import strconv

// Vec3T is glam's 3-component vector over f32, f64, i32 or u32; use the
// aliases `Vec3`, `DVec3`, `IVec3`, `UVec3`.
pub struct Vec3T[T] {
pub mut:
	x T
	y T
	z T
}

// Vec3 is glam's `Vec3` (f32, 12 bytes).
pub type Vec3 = Vec3T[f32]

// DVec3 is glam's `DVec3` (f64).
pub type DVec3 = Vec3T[f64]

// IVec3 is glam's `IVec3` (i32).
pub type IVec3 = Vec3T[i32]

// UVec3 is glam's `UVec3` (u32).
pub type UVec3 = Vec3T[u32]

// --- constructors (module-level: V cannot call static methods on aliases) ---

// vec3 creates a Vec3.
pub fn vec3(x f32, y f32, z f32) Vec3 {
	return Vec3{x, y, z}
}

// dvec3 creates a DVec3.
pub fn dvec3(x f64, y f64, z f64) DVec3 {
	return DVec3{x, y, z}
}

// ivec3 creates an IVec3.
pub fn ivec3(x i32, y i32, z i32) IVec3 {
	return IVec3{x, y, z}
}

// uvec3 creates a UVec3.
pub fn uvec3(x u32, y u32, z u32) UVec3 {
	return UVec3{x, y, z}
}

// vec3_splat creates a Vec3 with all components `v`.
pub fn vec3_splat(v f32) Vec3 {
	return Vec3{v, v, v}
}

// dvec3_splat creates a DVec3 with all components `v`.
pub fn dvec3_splat(v f64) DVec3 {
	return DVec3{v, v, v}
}

// ivec3_splat creates an IVec3 with all components `v`.
pub fn ivec3_splat(v i32) IVec3 {
	return IVec3{v, v, v}
}

// uvec3_splat creates a UVec3 with all components `v`.
pub fn uvec3_splat(v u32) UVec3 {
	return UVec3{v, v, v}
}

// vec3_from_array creates a Vec3 from `[x, y, z]`.
pub fn vec3_from_array(a [3]f32) Vec3 {
	return Vec3{a[0], a[1], a[2]}
}

// dvec3_from_array creates a DVec3 from `[x, y, z]`.
pub fn dvec3_from_array(a [3]f64) DVec3 {
	return DVec3{a[0], a[1], a[2]}
}

// ivec3_from_array creates an IVec3 from `[x, y, z]`.
pub fn ivec3_from_array(a [3]i32) IVec3 {
	return IVec3{a[0], a[1], a[2]}
}

// uvec3_from_array creates a UVec3 from `[x, y, z]`.
pub fn uvec3_from_array(a [3]u32) UVec3 {
	return UVec3{a[0], a[1], a[2]}
}

// vec3_from_slice creates a Vec3 from the first three elements; panics if
// there are fewer, as glam does.
pub fn vec3_from_slice(s []f32) Vec3 {
	return vec3t_from_slice(s)
}

// dvec3_from_slice creates a DVec3 from the first three elements.
pub fn dvec3_from_slice(s []f64) DVec3 {
	return vec3t_from_slice(s)
}

// ivec3_from_slice creates an IVec3 from the first three elements.
pub fn ivec3_from_slice(s []i32) IVec3 {
	return vec3t_from_slice(s)
}

// uvec3_from_slice creates a UVec3 from the first three elements.
pub fn uvec3_from_slice(s []u32) UVec3 {
	return vec3t_from_slice(s)
}

fn vec3t_from_slice[T](s []T) Vec3T[T] {
	if s.len < 3 {
		panic('from_slice: expected at least 3 elements, got ${s.len}')
	}
	return Vec3T[T]{s[0], s[1], s[2]}
}

// vec3_select picks each component from `if_true` where `mask` is true and
// from `if_false` elsewhere.
pub fn vec3_select[T](mask BVec3, if_true Vec3T[T], if_false Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{if mask.x { if_true.x } else { if_false.x }, if mask.y {
		if_true.y
	} else {
		if_false.y
	}, if mask.z { if_true.z } else { if_false.z }}
}

// vec3t_from_homogeneous divides x, y and z by w (non-zero; `-d
// volery_math_assert` checks), as glam's `Vec3::from_homogeneous`.
pub fn vec3t_from_homogeneous[T](v Vec4T[T]) Vec3T[T] {
	$if T is $int {
		$compile_error('from_homogeneous is defined for float vectors only')
	}
	$if volery_math_assert ? {
		assert v.w != 0, 'from_homogeneous: expected w != 0'
	}
	return Vec3T[T]{v.x / v.w, v.y / v.w, v.z / v.w}
}

// vec3_from_homogeneous divides x, y and z of the SIMD-layout `Vec4` by w
// (glam's `Vec3::from_homogeneous`).
pub fn vec3_from_homogeneous(v Vec4) Vec3 {
	return vec3t_from_homogeneous(v.to_vec4t())
}

// dvec3_from_homogeneous divides x, y and z by w (glam's `DVec3::from_homogeneous`).
pub fn dvec3_from_homogeneous(v DVec4) DVec3 {
	return vec3t_from_homogeneous(v)
}

// vec3_sum adds all vectors in `vs` (glam's `Sum`); works for every alias.
pub fn vec3_sum[T](vs []Vec3T[T]) Vec3T[T] {
	mut acc := Vec3T[T]{}
	for v in vs {
		acc = acc + v
	}
	return acc
}

// vec3_product multiplies all vectors in `vs` component-wise (glam's
// `Product`); works for every alias.
pub fn vec3_product[T](vs []Vec3T[T]) Vec3T[T] {
	mut acc := Vec3T[T]{T(1), T(1), T(1)}
	for v in vs {
		acc = acc * v
	}
	return acc
}

// --- constants -----------------------------------------------------------------

pub const vec3_zero = Vec3{0, 0, 0}
pub const vec3_one = Vec3{1, 1, 1}
pub const vec3_neg_one = Vec3{-1, -1, -1}
pub const vec3_min = Vec3{f32_min, f32_min, f32_min}
pub const vec3_max = Vec3{f32_max, f32_max, f32_max}
pub const vec3_nan = Vec3{f32_nan, f32_nan, f32_nan}
pub const vec3_infinity = Vec3{f32_infinity, f32_infinity, f32_infinity}
pub const vec3_neg_infinity = Vec3{f32_neg_infinity, f32_neg_infinity, f32_neg_infinity}
pub const vec3_x = Vec3{1, 0, 0}
pub const vec3_y = Vec3{0, 1, 0}
pub const vec3_z = Vec3{0, 0, 1}
pub const vec3_neg_x = Vec3{-1, 0, 0}
pub const vec3_neg_y = Vec3{0, -1, 0}
pub const vec3_neg_z = Vec3{0, 0, -1}
pub const vec3_axes = [vec3_x, vec3_y, vec3_z]!

pub const dvec3_zero = DVec3{0, 0, 0}
pub const dvec3_one = DVec3{1, 1, 1}
pub const dvec3_neg_one = DVec3{-1, -1, -1}
pub const dvec3_min = DVec3{f64_min, f64_min, f64_min}
pub const dvec3_max = DVec3{f64_max, f64_max, f64_max}
pub const dvec3_nan = DVec3{f64_nan, f64_nan, f64_nan}
pub const dvec3_infinity = DVec3{f64_infinity, f64_infinity, f64_infinity}
pub const dvec3_neg_infinity = DVec3{f64_neg_infinity, f64_neg_infinity, f64_neg_infinity}
pub const dvec3_x = DVec3{1, 0, 0}
pub const dvec3_y = DVec3{0, 1, 0}
pub const dvec3_z = DVec3{0, 0, 1}
pub const dvec3_neg_x = DVec3{-1, 0, 0}
pub const dvec3_neg_y = DVec3{0, -1, 0}
pub const dvec3_neg_z = DVec3{0, 0, -1}
pub const dvec3_axes = [dvec3_x, dvec3_y, dvec3_z]!

pub const ivec3_zero = IVec3{0, 0, 0}
pub const ivec3_one = IVec3{1, 1, 1}
pub const ivec3_neg_one = IVec3{-1, -1, -1}
pub const ivec3_min = IVec3{i32_min, i32_min, i32_min}
pub const ivec3_max = IVec3{i32_max, i32_max, i32_max}
pub const ivec3_x = IVec3{1, 0, 0}
pub const ivec3_y = IVec3{0, 1, 0}
pub const ivec3_z = IVec3{0, 0, 1}
pub const ivec3_neg_x = IVec3{-1, 0, 0}
pub const ivec3_neg_y = IVec3{0, -1, 0}
pub const ivec3_neg_z = IVec3{0, 0, -1}
pub const ivec3_axes = [ivec3_x, ivec3_y, ivec3_z]!

pub const uvec3_zero = UVec3{0, 0, 0}
pub const uvec3_one = UVec3{1, 1, 1}
pub const uvec3_min = UVec3{0, 0, 0}
pub const uvec3_max = UVec3{u32_max, u32_max, u32_max}
pub const uvec3_x = UVec3{1, 0, 0}
pub const uvec3_y = UVec3{0, 1, 0}
pub const uvec3_z = UVec3{0, 0, 1}
pub const uvec3_axes = [uvec3_x, uvec3_y, uvec3_z]!

// --- operators: same type only, component-wise as in glam --------------------

// + adds component-wise.
pub fn (a Vec3T[T]) + (b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{a.x + b.x, a.y + b.y, a.z + b.z}
}

// - subtracts component-wise.
pub fn (a Vec3T[T]) - (b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{a.x - b.x, a.y - b.y, a.z - b.z}
}

// * multiplies component-wise.
pub fn (a Vec3T[T]) * (b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{a.x * b.x, a.y * b.y, a.z * b.z}
}

// / divides component-wise; integer division by zero panics, as in Rust.
pub fn (a Vec3T[T]) / (b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{a.x / b.x, a.y / b.y, a.z / b.z}
}

// % is Rust's `%` component-wise: `fmod` for floats, truncating remainder
// for integers.
pub fn (a Vec3T[T]) % (b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_rem(a.x, b.x), s_rem(a.y, b.y), s_rem(a.z, b.z)}
}

// add_scalar adds `s` to each component (glam's `v + s`).
pub fn (a Vec3T[T]) add_scalar(s T) Vec3T[T] {
	return Vec3T[T]{a.x + s, a.y + s, a.z + s}
}

// sub_scalar subtracts `s` from each component (glam's `v - s`).
pub fn (a Vec3T[T]) sub_scalar(s T) Vec3T[T] {
	return Vec3T[T]{a.x - s, a.y - s, a.z - s}
}

// mul_scalar multiplies each component by `s` (glam's `v * s`, `s * v`).
pub fn (a Vec3T[T]) mul_scalar(s T) Vec3T[T] {
	return Vec3T[T]{a.x * s, a.y * s, a.z * s}
}

// div_scalar divides each component by `s` (glam's `v / s`).
pub fn (a Vec3T[T]) div_scalar(s T) Vec3T[T] {
	return Vec3T[T]{a.x / s, a.y / s, a.z / s}
}

// rem_scalar is glam's `v % s`.
pub fn (a Vec3T[T]) rem_scalar(s T) Vec3T[T] {
	return Vec3T[T]{s_rem(a.x, s), s_rem(a.y, s), s_rem(a.z, s)}
}

// neg negates each component (glam's unary `-`; V cannot overload it).
pub fn (a Vec3T[T]) neg() Vec3T[T] {
	$if T is u32 {
		$compile_error('neg is not defined for UVec3')
	}
	return Vec3T[T]{-a.x, -a.y, -a.z}
}

// get returns component `index` (0 to 2); other indices panic (glam's `v[i]`).
pub fn (a Vec3T[T]) get(index int) T {
	return match index {
		0 { a.x }
		1 { a.y }
		2 { a.z }
		else { panic('index out of bounds') }
	}
}

// set sets component `index` (0 to 2); other indices panic (glam's `v[i] = s`).
pub fn (mut a Vec3T[T]) set(index int, value T) {
	match index {
		0 { a.x = value }
		1 { a.y = value }
		2 { a.z = value }
		else { panic('index out of bounds') }
	}
}

// --- construction helpers and accessors ---------------------------------------

// map applies `f` to each component.
pub fn (a Vec3T[T]) map(f fn (T) T) Vec3T[T] {
	return Vec3T[T]{f(a.x), f(a.y), f(a.z)}
}

// to_array returns `[x, y, z]`.
pub fn (a Vec3T[T]) to_array() [3]T {
	return [a.x, a.y, a.z]!
}

// write_to_slice writes x, y and z to the first three elements of `s`;
// panics if there are fewer, as glam does.
pub fn (a Vec3T[T]) write_to_slice(mut s []T) {
	if s.len < 3 {
		panic('write_to_slice: expected at least 3 elements, got ${s.len}')
	}
	s[0] = a.x
	s[1] = a.y
	s[2] = a.z
}

// extend creates a 4D vector from x, y, z and `w`.
pub fn (a Vec3T[T]) extend(w T) Vec4T[T] {
	return Vec4T[T]{a.x, a.y, a.z, w}
}

// truncate drops z (glam's `truncate`, the `xy` swizzle).
pub fn (a Vec3T[T]) truncate() Vec2T[T] {
	return Vec2T[T]{a.x, a.y}
}

// to_homogeneous returns the point (x, y, z, 1).
pub fn (a Vec3T[T]) to_homogeneous() Vec4T[T] {
	$if T is $int {
		$compile_error('to_homogeneous is defined for float vectors only')
	}
	return a.extend(T(1))
}

// with_x returns the vector with x replaced.
pub fn (a Vec3T[T]) with_x(x T) Vec3T[T] {
	return Vec3T[T]{x, a.y, a.z}
}

// with_y returns the vector with y replaced.
pub fn (a Vec3T[T]) with_y(y T) Vec3T[T] {
	return Vec3T[T]{a.x, y, a.z}
}

// with_z returns the vector with z replaced.
pub fn (a Vec3T[T]) with_z(z T) Vec3T[T] {
	return Vec3T[T]{a.x, a.y, z}
}

// Swizzles that Bevy uses (spec §3.2); glam's full generated set is not
// reproduced.

// xy returns (x, y).
pub fn (a Vec3T[T]) xy() Vec2T[T] {
	return Vec2T[T]{a.x, a.y}
}

// xz returns (x, z).
pub fn (a Vec3T[T]) xz() Vec2T[T] {
	return Vec2T[T]{a.x, a.z}
}

// yx returns (y, x).
pub fn (a Vec3T[T]) yx() Vec2T[T] {
	return Vec2T[T]{a.y, a.x}
}

// yz returns (y, z).
pub fn (a Vec3T[T]) yz() Vec2T[T] {
	return Vec2T[T]{a.y, a.z}
}

// zy returns (z, y).
pub fn (a Vec3T[T]) zy() Vec2T[T] {
	return Vec2T[T]{a.z, a.y}
}

// xyz returns the vector unchanged.
pub fn (a Vec3T[T]) xyz() Vec3T[T] {
	return a
}

// xzy returns (x, z, y).
pub fn (a Vec3T[T]) xzy() Vec3T[T] {
	return Vec3T[T]{a.x, a.z, a.y}
}

// yzx returns (y, z, x).
pub fn (a Vec3T[T]) yzx() Vec3T[T] {
	return Vec3T[T]{a.y, a.z, a.x}
}

// zxy returns (z, x, y).
pub fn (a Vec3T[T]) zxy() Vec3T[T] {
	return Vec3T[T]{a.z, a.x, a.y}
}

// --- reductions and comparisons ------------------------------------------------

// dot returns the dot product.
pub fn (a Vec3T[T]) dot(b Vec3T[T]) T {
	return (a.x * b.x) + (a.y * b.y) + (a.z * b.z)
}

// dot_into_vec returns the dot product in every component.
pub fn (a Vec3T[T]) dot_into_vec(b Vec3T[T]) Vec3T[T] {
	d := a.dot(b)
	return Vec3T[T]{d, d, d}
}

// cross returns the cross product (wrapping for integer vectors).
pub fn (a Vec3T[T]) cross(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{a.y * b.z - b.y * a.z, a.z * b.x - b.z * a.x, a.x * b.y - b.x * a.y}
}

// min returns the component-wise minimum (glam's scalar rule: `a < b ? a : b`,
// so a NaN in `a` yields `b`).
pub fn (a Vec3T[T]) min(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{if a.x < b.x { a.x } else { b.x }, if a.y < b.y { a.y } else { b.y }, if a.z < b.z {
		a.z
	} else {
		b.z
	}}
}

// max returns the component-wise maximum (`a > b ? a : b`).
pub fn (a Vec3T[T]) max(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{if a.x > b.x { a.x } else { b.x }, if a.y > b.y { a.y } else { b.y }, if a.z > b.z {
		a.z
	} else {
		b.z
	}}
}

// clamp clamps each component to [min, max]; `-d volery_math_assert`
// checks `min <= max`, as glam's `glam_assert` does.
pub fn (a Vec3T[T]) clamp(min Vec3T[T], max Vec3T[T]) Vec3T[T] {
	$if volery_math_assert ? {
		assert min.cmple(max).all(), 'clamp: expected min <= max'
	}
	return a.max(min).min(max)
}

// min_element returns the smallest component (glam: `min(x, min(y, z))`).
pub fn (a Vec3T[T]) min_element() T {
	yz := if a.y < a.z { a.y } else { a.z }
	return if a.x < yz { a.x } else { yz }
}

// max_element returns the largest component (glam: `max(x, max(y, z))`).
pub fn (a Vec3T[T]) max_element() T {
	yz := if a.y > a.z { a.y } else { a.z }
	return if a.x > yz { a.x } else { yz }
}

// min_position returns the index of the smallest component (first on ties).
pub fn (a Vec3T[T]) min_position() int {
	mut min := a.x
	mut index := 0
	if a.y < min {
		min = a.y
		index = 1
	}
	if a.z < min {
		index = 2
	}
	return index
}

// max_position returns the index of the largest component (first on ties).
pub fn (a Vec3T[T]) max_position() int {
	mut max := a.x
	mut index := 0
	if a.y > max {
		max = a.y
		index = 1
	}
	if a.z > max {
		index = 2
	}
	return index
}

// element_sum returns x + y + z.
pub fn (a Vec3T[T]) element_sum() T {
	return a.x + a.y + a.z
}

// element_product returns x * y * z.
pub fn (a Vec3T[T]) element_product() T {
	return a.x * a.y * a.z
}

// cmpeq compares component-wise with `==`.
pub fn (a Vec3T[T]) cmpeq(b Vec3T[T]) BVec3 {
	return BVec3{a.x == b.x, a.y == b.y, a.z == b.z}
}

// cmpne compares component-wise with `!=`.
pub fn (a Vec3T[T]) cmpne(b Vec3T[T]) BVec3 {
	return BVec3{a.x != b.x, a.y != b.y, a.z != b.z}
}

// cmpge compares component-wise with `>=`.
pub fn (a Vec3T[T]) cmpge(b Vec3T[T]) BVec3 {
	return BVec3{a.x >= b.x, a.y >= b.y, a.z >= b.z}
}

// cmpgt compares component-wise with `>`.
pub fn (a Vec3T[T]) cmpgt(b Vec3T[T]) BVec3 {
	return BVec3{a.x > b.x, a.y > b.y, a.z > b.z}
}

// cmple compares component-wise with `<=`.
pub fn (a Vec3T[T]) cmple(b Vec3T[T]) BVec3 {
	return BVec3{a.x <= b.x, a.y <= b.y, a.z <= b.z}
}

// cmplt compares component-wise with `<`.
pub fn (a Vec3T[T]) cmplt(b Vec3T[T]) BVec3 {
	return BVec3{a.x < b.x, a.y < b.y, a.z < b.z}
}

// length_squared returns x² + y² + z².
pub fn (a Vec3T[T]) length_squared() T {
	return a.dot(a)
}

// --- signed (f32, f64, i32) ------------------------------------------------------

// abs returns the absolute value of each component.
pub fn (a Vec3T[T]) abs() Vec3T[T] {
	return Vec3T[T]{s_abs(a.x), s_abs(a.y), s_abs(a.z)}
}

// signum returns the sign of each component (floats: ±1 by sign bit, NaN
// stays NaN; integers: -1, 0 or 1).
pub fn (a Vec3T[T]) signum() Vec3T[T] {
	return Vec3T[T]{s_signum(a.x), s_signum(a.y), s_signum(a.z)}
}

// is_negative_bitmask returns the sign of x, y and z in bits 0, 1 and 2
// (floats: the sign bit, so -0.0 counts).
pub fn (a Vec3T[T]) is_negative_bitmask() u32 {
	return u32(s_is_sign_negative(a.x)) | (u32(s_is_sign_negative(a.y)) << 1) | (u32(s_is_sign_negative(a.z)) << 2)
}

// is_negative_mask returns the sign of each component as a mask.
pub fn (a Vec3T[T]) is_negative_mask() BVec3 {
	return BVec3{s_is_sign_negative(a.x), s_is_sign_negative(a.y), s_is_sign_negative(a.z)}
}

// distance_squared returns the squared distance to `b`.
pub fn (a Vec3T[T]) distance_squared(b Vec3T[T]) T {
	$if T is u32 {
		$compile_error('distance_squared is not defined for UVec3')
	}
	return (a - b).length_squared()
}

// div_euclid is Rust's Euclidean division, component-wise.
pub fn (a Vec3T[T]) div_euclid(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_div_euclid(a.x, b.x), s_div_euclid(a.y, b.y), s_div_euclid(a.z, b.z)}
}

// rem_euclid is Rust's Euclidean remainder (never negative), component-wise.
pub fn (a Vec3T[T]) rem_euclid(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_rem_euclid(a.x, b.x), s_rem_euclid(a.y, b.y), s_rem_euclid(a.z, b.z)}
}

// --- float only -----------------------------------------------------------------

// copysign returns each component with the sign of the matching one in `b`.
pub fn (a Vec3T[T]) copysign(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_copysign(a.x, b.x), s_copysign(a.y, b.y), s_copysign(a.z, b.z)}
}

// is_finite reports whether every component is finite.
pub fn (a Vec3T[T]) is_finite() bool {
	return s_is_finite(a.x) && s_is_finite(a.y) && s_is_finite(a.z)
}

// is_finite_mask reports per component whether it is finite.
pub fn (a Vec3T[T]) is_finite_mask() BVec3 {
	return BVec3{s_is_finite(a.x), s_is_finite(a.y), s_is_finite(a.z)}
}

// is_nan reports whether any component is NaN.
pub fn (a Vec3T[T]) is_nan() bool {
	return s_is_nan(a.x) || s_is_nan(a.y) || s_is_nan(a.z)
}

// is_nan_mask reports per component whether it is NaN.
pub fn (a Vec3T[T]) is_nan_mask() BVec3 {
	return BVec3{s_is_nan(a.x), s_is_nan(a.y), s_is_nan(a.z)}
}

// length returns the Euclidean length.
pub fn (a Vec3T[T]) length() T {
	return s_sqrt(a.dot(a))
}

// length_recip returns 1 / length.
pub fn (a Vec3T[T]) length_recip() T {
	return T(1) / a.length()
}

// distance returns the distance to `b`.
pub fn (a Vec3T[T]) distance(b Vec3T[T]) T {
	return (a - b).length()
}

// normalize returns the vector scaled to length 1. A zero, infinite or NaN
// vector gives a non-finite result (`-d volery_math_assert` asserts).
pub fn (a Vec3T[T]) normalize() Vec3T[T] {
	n := a.mul_scalar(a.length_recip())
	$if volery_math_assert ? {
		assert n.is_finite(), 'normalize: result is not finite'
	}
	return n
}

// try_normalize returns the normalized vector, or none when the length is
// zero, infinite or NaN.
pub fn (a Vec3T[T]) try_normalize() ?Vec3T[T] {
	rcp := a.length_recip()
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp)
	}
	return none
}

// normalize_or returns the normalized vector, or `fallback`.
pub fn (a Vec3T[T]) normalize_or(fallback Vec3T[T]) Vec3T[T] {
	rcp := a.length_recip()
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp)
	}
	return fallback
}

// normalize_or_zero returns the normalized vector, or zero.
pub fn (a Vec3T[T]) normalize_or_zero() Vec3T[T] {
	return a.normalize_or(Vec3T[T]{})
}

// normalize_and_length returns the normalized vector and the original
// length, or (+X, 0) when it cannot be normalized.
pub fn (a Vec3T[T]) normalize_and_length() (Vec3T[T], T) {
	length := a.length()
	rcp := T(1) / length
	if s_is_finite(rcp) && rcp > 0 {
		return a.mul_scalar(rcp), length
	}
	return Vec3T[T]{T(1), T(0), T(0)}, T(0)
}

// is_normalized reports whether the length is 1 within 2e-4 (on the squared length).
pub fn (a Vec3T[T]) is_normalized() bool {
	return s_abs(a.length_squared() - T(1)) <= T(2e-4)
}

// project_onto returns the projection of the vector onto `b` (non-zero).
pub fn (a Vec3T[T]) project_onto(b Vec3T[T]) Vec3T[T] {
	b_len_sq := b.dot(b)
	$if volery_math_assert ? {
		assert b_len_sq != 0
	}
	return b.mul_scalar(a.dot(b) / b_len_sq)
}

// reject_from returns the vector minus its projection onto `b` (non-zero).
pub fn (a Vec3T[T]) reject_from(b Vec3T[T]) Vec3T[T] {
	return a - a.project_onto(b)
}

// project_onto_normalized projects onto the unit vector `b`.
pub fn (a Vec3T[T]) project_onto_normalized(b Vec3T[T]) Vec3T[T] {
	$if volery_math_assert ? {
		assert b.is_normalized()
	}
	return b.mul_scalar(a.dot(b))
}

// reject_from_normalized rejects from the unit vector `b`.
pub fn (a Vec3T[T]) reject_from_normalized(b Vec3T[T]) Vec3T[T] {
	return a - a.project_onto_normalized(b)
}

// round rounds each component, half away from zero.
pub fn (a Vec3T[T]) round() Vec3T[T] {
	return Vec3T[T]{s_round(a.x), s_round(a.y), s_round(a.z)}
}

// floor rounds each component toward negative infinity.
pub fn (a Vec3T[T]) floor() Vec3T[T] {
	return Vec3T[T]{s_floor(a.x), s_floor(a.y), s_floor(a.z)}
}

// ceil rounds each component toward positive infinity.
pub fn (a Vec3T[T]) ceil() Vec3T[T] {
	return Vec3T[T]{s_ceil(a.x), s_ceil(a.y), s_ceil(a.z)}
}

// trunc rounds each component toward zero.
pub fn (a Vec3T[T]) trunc() Vec3T[T] {
	return Vec3T[T]{s_trunc(a.x), s_trunc(a.y), s_trunc(a.z)}
}

// step returns 0 where `b` is less than the component and 1 elsewhere
// (glam's `step(self, rhs)`: `select(rhs < self, 0, 1)`).
pub fn (a Vec3T[T]) step(b Vec3T[T]) Vec3T[T] {
	return vec3_select(b.cmplt(a), Vec3T[T]{}, Vec3T[T]{T(1), T(1), T(1)})
}

// smoothstep is the Hermite interpolation between `edge0` and `edge1`.
pub fn (a Vec3T[T]) smoothstep(edge0 Vec3T[T], edge1 Vec3T[T]) Vec3T[T] {
	$if volery_math_assert ? {
		assert edge0.cmplt(edge1).all()
	}
	t := ((a - edge0) / (edge1 - edge0)).saturate()
	return t * t * (Vec3T[T]{T(3), T(3), T(3)} - Vec3T[T]{T(2), T(2), T(2)} * t)
}

// saturate clamps each component to [0, 1].
pub fn (a Vec3T[T]) saturate() Vec3T[T] {
	return a.clamp(Vec3T[T]{}, Vec3T[T]{T(1), T(1), T(1)})
}

// fract returns `a - trunc(a)` (Rust's `fract`: negative for negative input).
pub fn (a Vec3T[T]) fract() Vec3T[T] {
	return a - a.trunc()
}

// fract_gl returns `a - floor(a)` (GLSL's `fract`: always in [0, 1)).
pub fn (a Vec3T[T]) fract_gl() Vec3T[T] {
	return a - a.floor()
}

// exp returns e^x per component.
pub fn (a Vec3T[T]) exp() Vec3T[T] {
	return Vec3T[T]{s_exp(a.x), s_exp(a.y), s_exp(a.z)}
}

// exp2 returns 2^x per component.
pub fn (a Vec3T[T]) exp2() Vec3T[T] {
	return Vec3T[T]{s_exp2(a.x), s_exp2(a.y), s_exp2(a.z)}
}

// ln returns the natural logarithm per component.
pub fn (a Vec3T[T]) ln() Vec3T[T] {
	return Vec3T[T]{s_ln(a.x), s_ln(a.y), s_ln(a.z)}
}

// log2 returns the base-2 logarithm per component.
pub fn (a Vec3T[T]) log2() Vec3T[T] {
	return Vec3T[T]{s_log2(a.x), s_log2(a.y), s_log2(a.z)}
}

// powf raises each component to `n`.
pub fn (a Vec3T[T]) powf(n T) Vec3T[T] {
	return Vec3T[T]{s_powf(a.x, n), s_powf(a.y, n), s_powf(a.z, n)}
}

// sqrt returns the square root per component.
pub fn (a Vec3T[T]) sqrt() Vec3T[T] {
	return Vec3T[T]{s_sqrt(a.x), s_sqrt(a.y), s_sqrt(a.z)}
}

// cos returns the cosine per component.
pub fn (a Vec3T[T]) cos() Vec3T[T] {
	return Vec3T[T]{s_cos(a.x), s_cos(a.y), s_cos(a.z)}
}

// sin returns the sine per component.
pub fn (a Vec3T[T]) sin() Vec3T[T] {
	return Vec3T[T]{s_sin(a.x), s_sin(a.y), s_sin(a.z)}
}

// sin_cos returns the sine and cosine per component.
pub fn (a Vec3T[T]) sin_cos() (Vec3T[T], Vec3T[T]) {
	sx, cx := s_sin_cos(a.x)
	sy, cy := s_sin_cos(a.y)
	sz, cz := s_sin_cos(a.z)
	return Vec3T[T]{sx, sy, sz}, Vec3T[T]{cx, cy, cz}
}

// recip returns 1 / x per component.
pub fn (a Vec3T[T]) recip() Vec3T[T] {
	return Vec3T[T]{T(1) / a.x, T(1) / a.y, T(1) / a.z}
}

// lerp returns `a * (1 - s) + b * s`.
pub fn (a Vec3T[T]) lerp(b Vec3T[T], s T) Vec3T[T] {
	return a.mul_scalar(T(1) - s) + b.mul_scalar(s)
}

// lerp_monotonic returns `a + (b - a) * s`, monotonic in `s`.
pub fn (a Vec3T[T]) lerp_monotonic(b Vec3T[T], s T) Vec3T[T] {
	return a + (b - a).mul_scalar(s)
}

// move_towards moves toward `b` by at most `d`.
pub fn (a Vec3T[T]) move_towards(b Vec3T[T], d T) Vec3T[T] {
	diff := b - a
	len := diff.length()
	if len <= d || len <= T(1e-4) {
		return b
	}
	return a + diff.div_scalar(len).mul_scalar(d)
}

// midpoint returns `(a + b) * 0.5`.
pub fn (a Vec3T[T]) midpoint(b Vec3T[T]) Vec3T[T] {
	return (a + b).mul_scalar(T(0.5))
}

// abs_diff_eq reports whether every component differs by at most `max_abs_diff`.
pub fn (a Vec3T[T]) abs_diff_eq(b Vec3T[T], max_abs_diff T) bool {
	return (a - b).abs().cmple(Vec3T[T]{max_abs_diff, max_abs_diff, max_abs_diff}).all()
}

// clamp_length scales the vector so its length lies in [min, max].
pub fn (a Vec3T[T]) clamp_length(min T, max T) Vec3T[T] {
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
pub fn (a Vec3T[T]) clamp_length_max(max T) Vec3T[T] {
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
pub fn (a Vec3T[T]) clamp_length_min(min T) Vec3T[T] {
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
pub fn (a Vec3T[T]) mul_add(m Vec3T[T], b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_mul_add(a.x, m.x, b.x), s_mul_add(a.y, m.y, b.y), s_mul_add(a.z, m.z, b.z)}
}

// reflect reflects off a plane with the unit `normal`.
pub fn (a Vec3T[T]) reflect(normal Vec3T[T]) Vec3T[T] {
	$if volery_math_assert ? {
		assert normal.is_normalized()
	}
	return a - normal.mul_scalar(T(2) * a.dot(normal))
}

// refract refracts the unit vector through a surface with unit `normal`
// and ratio of indices `eta`; zero on total internal reflection.
pub fn (a Vec3T[T]) refract(normal Vec3T[T], eta T) Vec3T[T] {
	$if volery_math_assert ? {
		assert a.is_normalized() && normal.is_normalized()
	}
	n_dot_i := normal.dot(a)
	k := T(1) - eta * eta * (T(1) - n_dot_i * n_dot_i)
	if k >= 0 {
		return a.mul_scalar(eta) - normal.mul_scalar(eta * n_dot_i + s_sqrt(k))
	}
	return Vec3T[T]{}
}

// angle_between returns the unsigned angle to `b` in radians, in [0, π]
// (both non-zero).
pub fn (a Vec3T[T]) angle_between(b Vec3T[T]) T {
	$if volery_math_assert ? {
		assert a.length_squared() != 0 && b.length_squared() != 0
	}
	return s_acos_approx(a.dot(b) / s_sqrt(a.length_squared() * b.length_squared()))
}

// angle_to returns the signed angle to `b` around the unit `axis`, in
// [-π, π], following the right-hand rule (glam's `angle_to`).
pub fn (a Vec3T[T]) angle_to(b Vec3T[T], axis Vec3T[T]) T {
	$if volery_math_assert ? {
		assert axis.is_normalized()
		assert a.length_squared() != 0 && b.length_squared() != 0
	}
	return s_atan2(a.cross(b).dot(axis), a.dot(b))
}

// rotate_x rotates around the x axis by `angle` radians.
pub fn (a Vec3T[T]) rotate_x(angle T) Vec3T[T] {
	$if T is $int {
		$compile_error('rotate_x is defined for float vectors only')
	}
	sina, cosa := s_sin_cos(angle)
	return Vec3T[T]{a.x, a.y * cosa - a.z * sina, a.y * sina + a.z * cosa}
}

// rotate_y rotates around the y axis by `angle` radians.
pub fn (a Vec3T[T]) rotate_y(angle T) Vec3T[T] {
	$if T is $int {
		$compile_error('rotate_y is defined for float vectors only')
	}
	sina, cosa := s_sin_cos(angle)
	return Vec3T[T]{a.x * cosa + a.z * sina, a.y, a.x * -sina + a.z * cosa}
}

// rotate_z rotates around the z axis by `angle` radians.
pub fn (a Vec3T[T]) rotate_z(angle T) Vec3T[T] {
	$if T is $int {
		$compile_error('rotate_z is defined for float vectors only')
	}
	sina, cosa := s_sin_cos(angle)
	return Vec3T[T]{a.x * cosa - a.y * sina, a.x * sina + a.y * cosa, a.z}
}

// rotate_axis rotates around the unit `axis` by `angle` radians (glam:
// `Quat::from_axis_angle(axis, angle) * self`).
pub fn (a Vec3T[T]) rotate_axis(axis Vec3T[T], angle T) Vec3T[T] {
	$if volery_math_assert ? {
		assert axis.is_normalized()
	}
	return quatt_from_axis_angle[T](axis, angle).mul_vec3(a)
}

// rotate_towards rotates toward `b` by at most `max_angle` radians; a
// negative `max_angle` rotates away, no further than π (both non-zero).
pub fn (a Vec3T[T]) rotate_towards(b Vec3T[T], max_angle T) Vec3T[T] {
	angle_between := a.angle_between(b)
	pi := T(3.14159265358979323846264338327950288)
	lo := angle_between - pi
	// Rust's `max_angle.clamp(lo, angle_between)`: NaN stays NaN.
	angle := if max_angle < lo {
		lo
	} else if max_angle > angle_between {
		angle_between
	} else {
		max_angle
	}
	axis := a.cross(b).try_normalize() or { a.any_orthogonal_vector().normalize() }
	return quatt_from_axis_angle[T](axis, angle).mul_vec3(a)
}

// any_orthogonal_vector returns some vector orthogonal to this one (finite
// and non-zero); not necessarily of unit length.
pub fn (a Vec3T[T]) any_orthogonal_vector() Vec3T[T] {
	$if T is $int {
		$compile_error('any_orthogonal_vector is defined for float vectors only')
	}
	if s_abs(a.x) > s_abs(a.y) {
		return Vec3T[T]{-a.z, T(0), a.x}
	}
	return Vec3T[T]{T(0), a.z, -a.y}
}

// any_orthonormal_vector returns some unit vector orthogonal to this unit
// vector (Pixar's "Building an Orthonormal Basis, Revisited").
pub fn (a Vec3T[T]) any_orthonormal_vector() Vec3T[T] {
	$if volery_math_assert ? {
		assert a.is_normalized()
	}
	sign := s_signum(a.z)
	k := T(-1) / (sign + a.z)
	b := a.x * a.y * k
	return Vec3T[T]{b, sign + a.y * a.y * k, -a.y}
}

// any_orthonormal_pair returns two unit vectors that form a right-handed
// orthonormal basis with this unit vector.
pub fn (a Vec3T[T]) any_orthonormal_pair() (Vec3T[T], Vec3T[T]) {
	$if volery_math_assert ? {
		assert a.is_normalized()
	}
	sign := s_signum(a.z)
	k := T(-1) / (sign + a.z)
	b := a.x * a.y * k
	return Vec3T[T]{T(1) + sign * a.x * a.x * k, sign * b, -sign * a.x}, Vec3T[T]{b, sign +
		a.y * a.y * k, -a.y}
}

// slerp spherically interpolates toward `b` by `s`, interpolating the
// lengths too; `s` outside [0, 1] extrapolates (both non-zero).
pub fn (a Vec3T[T]) slerp(b Vec3T[T], s T) Vec3T[T] {
	$if volery_math_assert ? {
		assert a.length_squared() != 0 && b.length_squared() != 0
	}
	self_length := a.length()
	rhs_length := b.length()
	// Cosine of the angle between the vectors, or NaN if either is zero.
	dot := a.dot(b) / (self_length * rhs_length)
	// Near 1 or -1, or NaN, the sine weights break down.
	if s_abs(dot) < T(1) - T(3e-7) {
		theta := s_acos_approx(dot)
		sin_theta := s_sin(theta)
		t1 := s_sin(theta * (T(1) - s))
		t2 := s_sin(theta * s)
		// The monotone form keeps equal lengths exact.
		result_length := self_length + (rhs_length - self_length) * s
		return (a.mul_scalar(result_length / self_length).mul_scalar(t1) +
			b.mul_scalar(result_length / rhs_length).mul_scalar(t2)).mul_scalar(T(1) / sin_theta)
	}
	if dot < 0 {
		// Nearly opposite: rotate around some orthogonal axis.
		axis := a.any_orthogonal_vector().normalize()
		pi := T(3.14159265358979323846264338327950288)
		result_length := self_length + (rhs_length - self_length) * s
		return quatt_from_axis_angle[T](axis, pi * s).mul_vec3(a).mul_scalar(result_length / self_length)
	}
	// Nearly parallel, or the dot product was NaN.
	return a.lerp(b, s)
}

// --- conversions (Rust's `as`: float to integer truncates and saturates) --------

// as_vec3 converts to Vec3.
pub fn (a Vec3T[T]) as_vec3() Vec3 {
	return Vec3{s_as[T, f32](a.x), s_as[T, f32](a.y), s_as[T, f32](a.z)}
}

// as_dvec3 converts to DVec3.
pub fn (a Vec3T[T]) as_dvec3() DVec3 {
	return DVec3{s_as[T, f64](a.x), s_as[T, f64](a.y), s_as[T, f64](a.z)}
}

// as_ivec3 converts to IVec3.
pub fn (a Vec3T[T]) as_ivec3() IVec3 {
	return IVec3{s_as[T, i32](a.x), s_as[T, i32](a.y), s_as[T, i32](a.z)}
}

// as_uvec3 converts to UVec3.
pub fn (a Vec3T[T]) as_uvec3() UVec3 {
	return UVec3{s_as[T, u32](a.x), s_as[T, u32](a.y), s_as[T, u32](a.z)}
}

// as_vec3a converts to the SIMD-layout Vec3A (glam's `as_vec3a` on `DVec3`,
// `IVec3`, `UVec3`; `Vec3` has `to_vec3a`).
pub fn (a Vec3T[T]) as_vec3a() Vec3A {
	return Vec3A{s_as[T, f32](a.x), s_as[T, f32](a.y), s_as[T, f32](a.z), 0}
}

// to_vec3a converts a Vec3 to the SIMD-layout Vec3A (glam's
// `Vec3::to_vec3a`, `Vec3A::from(Vec3)`); f32 only, like glam's.
pub fn (a Vec3T[T]) to_vec3a() Vec3A {
	$if T is f32 {
		return Vec3A{a.x, a.y, a.z, 0}
	} $else {
		$compile_error('to_vec3a is defined for Vec3 only (use as_vec3a)')
	}
}

// try_into_ivec3 converts a UVec3 to IVec3, failing if a component exceeds
// i32's range (glam's `IVec3::try_from(UVec3)`).
pub fn (a Vec3T[T]) try_into_ivec3() !IVec3 {
	$if T is u32 {
		if a.x > u32(i32_max) || a.y > u32(i32_max) || a.z > u32(i32_max) {
			return error('try_into_ivec3: component out of range for i32')
		}
		return IVec3{i32(a.x), i32(a.y), i32(a.z)}
	} $else {
		$compile_error('try_into_ivec3 is defined for UVec3 only')
	}
}

// try_into_uvec3 converts an IVec3 to UVec3, failing on a negative
// component (glam's `UVec3::try_from(IVec3)`).
pub fn (a Vec3T[T]) try_into_uvec3() !UVec3 {
	$if T is i32 {
		if a.x < 0 || a.y < 0 || a.z < 0 {
			return error('try_into_uvec3: negative component')
		}
		return UVec3{u32(a.x), u32(a.y), u32(a.z)}
	} $else {
		$compile_error('try_into_uvec3 is defined for IVec3 only')
	}
}

// --- integer only (i32, u32) -------------------------------------------------------

// manhattan_distance returns |Δx| + |Δy| + |Δz| as u32 (wrapping on overflow).
pub fn (a Vec3T[T]) manhattan_distance(b Vec3T[T]) u32 {
	return s_abs_diff(a.x, b.x) + s_abs_diff(a.y, b.y) + s_abs_diff(a.z, b.z)
}

// checked_manhattan_distance returns |Δx| + |Δy| + |Δz|, or none on u32 overflow.
pub fn (a Vec3T[T]) checked_manhattan_distance(b Vec3T[T]) ?u32 {
	d := s_checked_add(s_abs_diff(a.x, b.x), s_abs_diff(a.y, b.y))?
	return s_checked_add(d, s_abs_diff(a.z, b.z))
}

// chebyshev_distance returns max(|Δx|, |Δy|, |Δz|) as u32.
pub fn (a Vec3T[T]) chebyshev_distance(b Vec3T[T]) u32 {
	dx := s_abs_diff(a.x, b.x)
	dy := s_abs_diff(a.y, b.y)
	dz := s_abs_diff(a.z, b.z)
	dxy := if dx > dy { dx } else { dy }
	return if dxy > dz { dxy } else { dz }
}

// checked_add adds component-wise, or returns none on overflow.
pub fn (a Vec3T[T]) checked_add(b Vec3T[T]) ?Vec3T[T] {
	return Vec3T[T]{s_checked_add(a.x, b.x)?, s_checked_add(a.y, b.y)?, s_checked_add(a.z,
		b.z)?}
}

// checked_sub subtracts component-wise, or returns none on overflow.
pub fn (a Vec3T[T]) checked_sub(b Vec3T[T]) ?Vec3T[T] {
	return Vec3T[T]{s_checked_sub(a.x, b.x)?, s_checked_sub(a.y, b.y)?, s_checked_sub(a.z,
		b.z)?}
}

// checked_mul multiplies component-wise, or returns none on overflow.
pub fn (a Vec3T[T]) checked_mul(b Vec3T[T]) ?Vec3T[T] {
	return Vec3T[T]{s_checked_mul(a.x, b.x)?, s_checked_mul(a.y, b.y)?, s_checked_mul(a.z,
		b.z)?}
}

// checked_div divides component-wise, or returns none on division by zero
// or overflow.
pub fn (a Vec3T[T]) checked_div(b Vec3T[T]) ?Vec3T[T] {
	return Vec3T[T]{s_checked_div(a.x, b.x)?, s_checked_div(a.y, b.y)?, s_checked_div(a.z,
		b.z)?}
}

// wrapping_add adds component-wise, wrapping on overflow.
pub fn (a Vec3T[T]) wrapping_add(b Vec3T[T]) Vec3T[T] {
	$if T is $float {
		$compile_error('wrapping_add is defined for integer vectors only')
	}
	return a + b
}

// wrapping_sub subtracts component-wise, wrapping on overflow.
pub fn (a Vec3T[T]) wrapping_sub(b Vec3T[T]) Vec3T[T] {
	$if T is $float {
		$compile_error('wrapping_sub is defined for integer vectors only')
	}
	return a - b
}

// wrapping_mul multiplies component-wise, wrapping on overflow.
pub fn (a Vec3T[T]) wrapping_mul(b Vec3T[T]) Vec3T[T] {
	$if T is $float {
		$compile_error('wrapping_mul is defined for integer vectors only')
	}
	return a * b
}

// wrapping_div divides component-wise (i32::MIN / -1 wraps to i32::MIN);
// division by zero panics.
pub fn (a Vec3T[T]) wrapping_div(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_wrapping_div(a.x, b.x), s_wrapping_div(a.y, b.y), s_wrapping_div(a.z,
		b.z)}
}

// saturating_add adds component-wise, clamping at the type's bounds.
pub fn (a Vec3T[T]) saturating_add(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_saturating_add(a.x, b.x), s_saturating_add(a.y, b.y), s_saturating_add(a.z,
		b.z)}
}

// saturating_sub subtracts component-wise, clamping at the type's bounds.
pub fn (a Vec3T[T]) saturating_sub(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_saturating_sub(a.x, b.x), s_saturating_sub(a.y, b.y), s_saturating_sub(a.z,
		b.z)}
}

// saturating_mul multiplies component-wise, clamping at the type's bounds.
pub fn (a Vec3T[T]) saturating_mul(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_saturating_mul(a.x, b.x), s_saturating_mul(a.y, b.y), s_saturating_mul(a.z,
		b.z)}
}

// saturating_div divides component-wise (i32::MIN / -1 gives i32::MAX).
pub fn (a Vec3T[T]) saturating_div(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{s_saturating_div(a.x, b.x), s_saturating_div(a.y, b.y), s_saturating_div(a.z,
		b.z)}
}

// checked_add_unsigned adds a UVec3 to an IVec3, or returns none on overflow.
pub fn (a Vec3T[T]) checked_add_unsigned(b UVec3) ?Vec3T[T] {
	$if T is i32 {
		return Vec3T[T]{checked_add_unsigned(a.x, b.x)?, checked_add_unsigned(a.y, b.y)?, checked_add_unsigned(a.z,
			b.z)?}
	} $else {
		$compile_error('checked_add_unsigned is defined for IVec3 only')
	}
}

// checked_sub_unsigned subtracts a UVec3 from an IVec3, or returns none on overflow.
pub fn (a Vec3T[T]) checked_sub_unsigned(b UVec3) ?Vec3T[T] {
	$if T is i32 {
		return Vec3T[T]{checked_sub_unsigned(a.x, b.x)?, checked_sub_unsigned(a.y, b.y)?, checked_sub_unsigned(a.z,
			b.z)?}
	} $else {
		$compile_error('checked_sub_unsigned is defined for IVec3 only')
	}
}

// wrapping_add_unsigned adds a UVec3 to an IVec3, wrapping on overflow.
pub fn (a Vec3T[T]) wrapping_add_unsigned(b UVec3) Vec3T[T] {
	$if T is i32 {
		return Vec3T[T]{i32(u32(a.x) + b.x), i32(u32(a.y) + b.y), i32(u32(a.z) + b.z)}
	} $else {
		$compile_error('wrapping_add_unsigned is defined for IVec3 only')
	}
}

// wrapping_sub_unsigned subtracts a UVec3 from an IVec3, wrapping on overflow.
pub fn (a Vec3T[T]) wrapping_sub_unsigned(b UVec3) Vec3T[T] {
	$if T is i32 {
		return Vec3T[T]{i32(u32(a.x) - b.x), i32(u32(a.y) - b.y), i32(u32(a.z) - b.z)}
	} $else {
		$compile_error('wrapping_sub_unsigned is defined for IVec3 only')
	}
}

// saturating_add_unsigned adds a UVec3 to an IVec3, clamping at i32::MAX.
pub fn (a Vec3T[T]) saturating_add_unsigned(b UVec3) Vec3T[T] {
	$if T is i32 {
		return Vec3T[T]{saturating_add_unsigned(a.x, b.x), saturating_add_unsigned(a.y, b.y), saturating_add_unsigned(a.z,
			b.z)}
	} $else {
		$compile_error('saturating_add_unsigned is defined for IVec3 only')
	}
}

// saturating_sub_unsigned subtracts a UVec3 from an IVec3, clamping at i32::MIN.
pub fn (a Vec3T[T]) saturating_sub_unsigned(b UVec3) Vec3T[T] {
	$if T is i32 {
		return Vec3T[T]{saturating_sub_unsigned(a.x, b.x), saturating_sub_unsigned(a.y, b.y), saturating_sub_unsigned(a.z,
			b.z)}
	} $else {
		$compile_error('saturating_sub_unsigned is defined for IVec3 only')
	}
}

// checked_add_signed adds an IVec3 to a UVec3, or returns none if a
// component leaves u32's range.
pub fn (a Vec3T[T]) checked_add_signed(b IVec3) ?Vec3T[T] {
	$if T is u32 {
		return Vec3T[T]{checked_add_signed(a.x, b.x)?, checked_add_signed(a.y, b.y)?, checked_add_signed(a.z,
			b.z)?}
	} $else {
		$compile_error('checked_add_signed is defined for UVec3 only')
	}
}

// wrapping_add_signed adds an IVec3 to a UVec3, wrapping on overflow.
pub fn (a Vec3T[T]) wrapping_add_signed(b IVec3) Vec3T[T] {
	$if T is u32 {
		return Vec3T[T]{a.x + u32(b.x), a.y + u32(b.y), a.z + u32(b.z)}
	} $else {
		$compile_error('wrapping_add_signed is defined for UVec3 only')
	}
}

// saturating_add_signed adds an IVec3 to a UVec3, clamping to u32's range.
pub fn (a Vec3T[T]) saturating_add_signed(b IVec3) Vec3T[T] {
	$if T is u32 {
		return Vec3T[T]{saturating_add_signed(a.x, b.x), saturating_add_signed(a.y, b.y), saturating_add_signed(a.z,
			b.z)}
	} $else {
		$compile_error('saturating_add_signed is defined for UVec3 only')
	}
}

// not is the bitwise NOT per component (glam's `!`).
pub fn (a Vec3T[T]) not() Vec3T[T] {
	$if T is $float {
		$compile_error('not is defined for integer vectors only')
	}
	return Vec3T[T]{~a.x, ~a.y, ~a.z}
}

// bitand is the bitwise AND per component (glam's `&`).
pub fn (a Vec3T[T]) bitand(b Vec3T[T]) Vec3T[T] {
	$if T is $float {
		$compile_error('bitand is defined for integer vectors only')
	}
	return Vec3T[T]{a.x & b.x, a.y & b.y, a.z & b.z}
}

// bitor is the bitwise OR per component (glam's `|`).
pub fn (a Vec3T[T]) bitor(b Vec3T[T]) Vec3T[T] {
	$if T is $float {
		$compile_error('bitor is defined for integer vectors only')
	}
	return Vec3T[T]{a.x | b.x, a.y | b.y, a.z | b.z}
}

// bitxor is the bitwise XOR per component (glam's `^`).
pub fn (a Vec3T[T]) bitxor(b Vec3T[T]) Vec3T[T] {
	$if T is $float {
		$compile_error('bitxor is defined for integer vectors only')
	}
	return Vec3T[T]{a.x ^ b.x, a.y ^ b.y, a.z ^ b.z}
}

// bitand_scalar is the bitwise AND with `s` (glam's `v & s`).
pub fn (a Vec3T[T]) bitand_scalar(s T) Vec3T[T] {
	return a.bitand(Vec3T[T]{s, s, s})
}

// bitor_scalar is the bitwise OR with `s` (glam's `v | s`).
pub fn (a Vec3T[T]) bitor_scalar(s T) Vec3T[T] {
	return a.bitor(Vec3T[T]{s, s, s})
}

// bitxor_scalar is the bitwise XOR with `s` (glam's `v ^ s`).
pub fn (a Vec3T[T]) bitxor_scalar(s T) Vec3T[T] {
	return a.bitxor(Vec3T[T]{s, s, s})
}

// shl_scalar shifts each component left by `n` (glam's `v << n`). The
// amount is masked to the type width, as Rust does in release builds.
pub fn (a Vec3T[T]) shl_scalar[U](n U) Vec3T[T] {
	$if T is $float {
		$compile_error('shl_scalar is defined for integer vectors only')
	}
	k := u32(n) & 31
	return Vec3T[T]{a.x << k, a.y << k, a.z << k}
}

// shr_scalar shifts each component right by `n` (arithmetic for IVec3).
pub fn (a Vec3T[T]) shr_scalar[U](n U) Vec3T[T] {
	$if T is $float {
		$compile_error('shr_scalar is defined for integer vectors only')
	}
	k := u32(n) & 31
	return Vec3T[T]{a.x >> k, a.y >> k, a.z >> k}
}

// shl_ivec3 shifts each component left by the matching IVec3 component.
pub fn (a Vec3T[T]) shl_ivec3(b IVec3) Vec3T[T] {
	$if T is $float {
		$compile_error('shl_ivec3 is defined for integer vectors only')
	}
	return Vec3T[T]{a.x << (u32(b.x) & 31), a.y << (u32(b.y) & 31), a.z << (u32(b.z) & 31)}
}

// shr_ivec3 shifts each component right by the matching IVec3 component.
pub fn (a Vec3T[T]) shr_ivec3(b IVec3) Vec3T[T] {
	$if T is $float {
		$compile_error('shr_ivec3 is defined for integer vectors only')
	}
	return Vec3T[T]{a.x >> (u32(b.x) & 31), a.y >> (u32(b.y) & 31), a.z >> (u32(b.z) & 31)}
}

// shl_uvec3 shifts each component left by the matching UVec3 component.
pub fn (a Vec3T[T]) shl_uvec3(b UVec3) Vec3T[T] {
	$if T is $float {
		$compile_error('shl_uvec3 is defined for integer vectors only')
	}
	return Vec3T[T]{a.x << (b.x & 31), a.y << (b.y & 31), a.z << (b.z & 31)}
}

// shr_uvec3 shifts each component right by the matching UVec3 component.
pub fn (a Vec3T[T]) shr_uvec3(b UVec3) Vec3T[T] {
	$if T is $float {
		$compile_error('shr_uvec3 is defined for integer vectors only')
	}
	return Vec3T[T]{a.x >> (b.x & 31), a.y >> (b.y & 31), a.z >> (b.z & 31)}
}

// --- formatting ----------------------------------------------------------------

// str formats like glam's `Display`: `[1, 2, 3]`, `[1.5, -2, 0.25]`.
pub fn (a Vec3T[T]) str() string {
	return '[${s_str(a.x)}, ${s_str(a.y)}, ${s_str(a.z)}]'
}

// V gives each alias its own generated `str()` (`math.Vec3([1, 2, 3])`), so
// the aliases forward to the generic one.

// str formats like glam's `Display`: `[1, 2, 3]`.
pub fn (a Vec3) str() string {
	return Vec3T[f32](a).str()
}

// str formats like glam's `Display`: `[1, 2, 3]`.
pub fn (a DVec3) str() string {
	return Vec3T[f64](a).str()
}

// str formats like glam's `Display`: `[1, 2, 3]`.
pub fn (a IVec3) str() string {
	return Vec3T[i32](a).str()
}

// str formats like glam's `Display`: `[1, 2, 3]`.
pub fn (a UVec3) str() string {
	return Vec3T[u32](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`): `[1.00, 2.00, 3.00]`.
pub fn (a Vec3T[T]) str_prec(digits int) string {
	$if T is $float {
		return '[${strconv.f64_to_str_lnd1(f64(a.x), digits)}, ${strconv.f64_to_str_lnd1(f64(a.y), digits)}, ${strconv.f64_to_str_lnd1(f64(a.z), digits)}]'
	} $else {
		return a.str()
	}
}
