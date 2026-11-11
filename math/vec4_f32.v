// glam 0.33's f32 `Vec4` (src/f32/scalar/vec4.rs for the maths): a 4-component
// f32 vector with glam's SIMD layout, 16 bytes and 16-byte aligned.
// Comparisons return `BVec4A`. The methods forward to `Vec4T[f32]` through
// by-value conversions, so the maths has one source; under `-prod` the
// conversions compile away. The forwarding methods below the marker are
// generated from vec4.v's signatures, filtered to glam's `Vec4` API (README, T4a).
module math

// Vec4 is glam's 16-byte-aligned 4-component f32 vector.
@[aligned: 16]
pub struct Vec4 {
pub mut:
	x f32
	y f32
	z f32
	w f32
}

fn (a Vec4) t() Vec4T[f32] {
	return Vec4T[f32]{a.x, a.y, a.z, a.w}
}

fn vec4_from_t(v Vec4T[f32]) Vec4 {
	return Vec4{v.x, v.y, v.z, v.w}
}

// to_vec4t converts to the generic `Vec4T[f32]`, for generic code and for
// the `Mat4T[f32]` results (`mul_vec4`) until T4b; `Vec4T[f32].as_vec4()`
// converts back.
pub fn (a Vec4) to_vec4t() Vec4T[f32] {
	return a.t()
}

// --- constructors (module-level, as for every type) ------------------------

// vec4 creates a Vec4.
pub fn vec4(x f32, y f32, z f32, w f32) Vec4 {
	return Vec4{x, y, z, w}
}

// vec4_splat creates a Vec4 with all components `v`.
pub fn vec4_splat(v f32) Vec4 {
	return Vec4{v, v, v, v}
}

// vec4_from_array creates a Vec4 from `[x, y, z, w]`.
pub fn vec4_from_array(a [4]f32) Vec4 {
	return Vec4{a[0], a[1], a[2], a[3]}
}

// vec4_from_slice creates a Vec4 from the first four elements; panics if
// there are fewer, as glam does.
pub fn vec4_from_slice(s []f32) Vec4 {
	return vec4_from_t(vec4t_from_slice(s))
}

// vec4_select picks each component from `if_true` where `mask` is true and
// from `if_false` elsewhere.
pub fn vec4_select(mask BVec4A, if_true Vec4, if_false Vec4) Vec4 {
	return Vec4{if mask.test(0) { if_true.x } else { if_false.x }, if mask.test(1) {
		if_true.y
	} else {
		if_false.y
	}, if mask.test(2) { if_true.z } else { if_false.z }, if mask.test(3) {
		if_true.w
	} else {
		if_false.w
	}}
}

// vec4_sum adds all vectors in `vs` (glam's `Sum`).
pub fn vec4_sum(vs []Vec4) Vec4 {
	mut acc := Vec4{}
	for v in vs {
		acc = acc + v
	}
	return acc
}

// vec4_product multiplies all vectors in `vs` component-wise (glam's `Product`).
pub fn vec4_product(vs []Vec4) Vec4 {
	mut acc := vec4_one
	for v in vs {
		acc = acc * v
	}
	return acc
}

// --- constants -----------------------------------------------------------------

pub const vec4_zero = Vec4{0, 0, 0, 0}
pub const vec4_one = Vec4{1, 1, 1, 1}
pub const vec4_neg_one = Vec4{-1, -1, -1, -1}
pub const vec4_min = Vec4{f32_min, f32_min, f32_min, f32_min}
pub const vec4_max = Vec4{f32_max, f32_max, f32_max, f32_max}
pub const vec4_nan = Vec4{f32_nan, f32_nan, f32_nan, f32_nan}
pub const vec4_infinity = Vec4{f32_infinity, f32_infinity, f32_infinity, f32_infinity}
pub const vec4_neg_infinity = Vec4{f32_neg_infinity, f32_neg_infinity, f32_neg_infinity, f32_neg_infinity}
pub const vec4_x = Vec4{1, 0, 0, 0}
pub const vec4_y = Vec4{0, 1, 0, 0}
pub const vec4_z = Vec4{0, 0, 1, 0}
pub const vec4_w = Vec4{0, 0, 0, 1}
pub const vec4_neg_x = Vec4{-1, 0, 0, 0}
pub const vec4_neg_y = Vec4{0, -1, 0, 0}
pub const vec4_neg_z = Vec4{0, 0, -1, 0}
pub const vec4_neg_w = Vec4{0, 0, 0, -1}
pub const vec4_axes = [vec4_x, vec4_y, vec4_z, vec4_w]!

// --- methods whose types differ from Vec4T's -----------------------------------

// set sets component `index` (0 to 3); other indices panic (glam's `v[i] = s`).
pub fn (mut a Vec4) set(index int, value f32) {
	match index {
		0 { a.x = value }
		1 { a.y = value }
		2 { a.z = value }
		3 { a.w = value }
		else { panic('index out of bounds') }
	}
}

// truncate drops w (glam's `truncate`, the `xyz` swizzle).
pub fn (a Vec4) truncate() Vec3 {
	return Vec3{a.x, a.y, a.z}
}

// project divides x, y and z by w, the perspective divide (glam's `project`,
// `Vec3::from_homogeneous`); w must be non-zero.
pub fn (a Vec4) project() Vec3 {
	return vec3_from_homogeneous(a)
}

// str formats like glam's `Display`: `[1, 2, 3, 4]`.
pub fn (a Vec4) str() string {
	return a.t().str()
}

// --- generated: forwarding to Vec4T[f32] -----------------------------------------

// + adds component-wise.
pub fn (a Vec4) + (b Vec4) Vec4 {
	return vec4_from_t(a.t() + b.t())
}

// - subtracts component-wise.
pub fn (a Vec4) - (b Vec4) Vec4 {
	return vec4_from_t(a.t() - b.t())
}

// * multiplies component-wise.
pub fn (a Vec4) * (b Vec4) Vec4 {
	return vec4_from_t(a.t() * b.t())
}

// / divides component-wise; integer division by zero panics, as in Rust.
pub fn (a Vec4) / (b Vec4) Vec4 {
	return vec4_from_t(a.t() / b.t())
}

// % is Rust's `%` component-wise: `fmod` for floats, truncating remainder
// for integers.
pub fn (a Vec4) % (b Vec4) Vec4 {
	return vec4_from_t(a.t() % b.t())
}

// add_scalar adds `s` to each component (glam's `v + s`).
pub fn (a Vec4) add_scalar(s f32) Vec4 {
	return vec4_from_t(a.t().add_scalar(s))
}

// sub_scalar subtracts `s` from each component (glam's `v - s`).
pub fn (a Vec4) sub_scalar(s f32) Vec4 {
	return vec4_from_t(a.t().sub_scalar(s))
}

// mul_scalar multiplies each component by `s` (glam's `v * s`, `s * v`).
pub fn (a Vec4) mul_scalar(s f32) Vec4 {
	return vec4_from_t(a.t().mul_scalar(s))
}

// div_scalar divides each component by `s` (glam's `v / s`).
pub fn (a Vec4) div_scalar(s f32) Vec4 {
	return vec4_from_t(a.t().div_scalar(s))
}

// rem_scalar is glam's `v % s`.
pub fn (a Vec4) rem_scalar(s f32) Vec4 {
	return vec4_from_t(a.t().rem_scalar(s))
}

// neg negates each component (glam's unary `-`; V cannot overload it).
pub fn (a Vec4) neg() Vec4 {
	return vec4_from_t(a.t().neg())
}

// get returns component `index` (0 to 3); other indices panic (glam's `v[i]`).
pub fn (a Vec4) get(index int) f32 {
	return a.t().get(index)
}

// map applies `f` to each component.
pub fn (a Vec4) map(f fn (f32) f32) Vec4 {
	return vec4_from_t(a.t().map(f))
}

// to_array returns `[x, y, z, w]`.
pub fn (a Vec4) to_array() [4]f32 {
	return a.t().to_array()
}

// write_to_slice writes x, y, z and w to the first four elements of `s`;
// panics if there are fewer, as glam does.
pub fn (a Vec4) write_to_slice(mut s []f32) {
	a.t().write_to_slice(mut s)
}

// with_x returns the vector with x replaced.
pub fn (a Vec4) with_x(x f32) Vec4 {
	return vec4_from_t(a.t().with_x(x))
}

// with_y returns the vector with y replaced.
pub fn (a Vec4) with_y(y f32) Vec4 {
	return vec4_from_t(a.t().with_y(y))
}

// with_z returns the vector with z replaced.
pub fn (a Vec4) with_z(z f32) Vec4 {
	return vec4_from_t(a.t().with_z(z))
}

// with_w returns the vector with w replaced.
pub fn (a Vec4) with_w(w f32) Vec4 {
	return vec4_from_t(a.t().with_w(w))
}

// xy returns (x, y).
pub fn (a Vec4) xy() Vec2 {
	return a.t().xy()
}

// xz returns (x, z).
pub fn (a Vec4) xz() Vec2 {
	return a.t().xz()
}

// xw returns (x, w).
pub fn (a Vec4) xw() Vec2 {
	return a.t().xw()
}

// yx returns (y, x).
pub fn (a Vec4) yx() Vec2 {
	return a.t().yx()
}

// yz returns (y, z).
pub fn (a Vec4) yz() Vec2 {
	return a.t().yz()
}

// zy returns (z, y).
pub fn (a Vec4) zy() Vec2 {
	return a.t().zy()
}

// zw returns (z, w).
pub fn (a Vec4) zw() Vec2 {
	return a.t().zw()
}

// xyz returns (x, y, z).
pub fn (a Vec4) xyz() Vec3 {
	return a.t().xyz()
}

// xzy returns (x, z, y).
pub fn (a Vec4) xzy() Vec3 {
	return a.t().xzy()
}

// yzx returns (y, z, x).
pub fn (a Vec4) yzx() Vec3 {
	return a.t().yzx()
}

// zxy returns (z, x, y).
pub fn (a Vec4) zxy() Vec3 {
	return a.t().zxy()
}

// dot returns the dot product.
pub fn (a Vec4) dot(b Vec4) f32 {
	return a.t().dot(b.t())
}

// dot_into_vec returns the dot product in every component.
pub fn (a Vec4) dot_into_vec(b Vec4) Vec4 {
	return vec4_from_t(a.t().dot_into_vec(b.t()))
}

// min returns the component-wise minimum (glam's scalar rule: `a < b ? a : b`,
// so a NaN in `a` yields `b`).
pub fn (a Vec4) min(b Vec4) Vec4 {
	return vec4_from_t(a.t().min(b.t()))
}

// max returns the component-wise maximum (`a > b ? a : b`).
pub fn (a Vec4) max(b Vec4) Vec4 {
	return vec4_from_t(a.t().max(b.t()))
}

// clamp clamps each component to [min, max]; `-d volery_math_assert`
// checks `min <= max`, as glam's `glam_assert` does.
pub fn (a Vec4) clamp(min Vec4, max Vec4) Vec4 {
	return vec4_from_t(a.t().clamp(min.t(), max.t()))
}

// min_element returns the smallest component (glam: `min(x, min(y, min(z, w)))`).
pub fn (a Vec4) min_element() f32 {
	return a.t().min_element()
}

// max_element returns the largest component (glam: `max(x, max(y, max(z, w)))`).
pub fn (a Vec4) max_element() f32 {
	return a.t().max_element()
}

// min_position returns the index of the smallest component (first on ties).
pub fn (a Vec4) min_position() int {
	return a.t().min_position()
}

// max_position returns the index of the largest component (first on ties).
pub fn (a Vec4) max_position() int {
	return a.t().max_position()
}

// element_sum returns x + y + z + w.
pub fn (a Vec4) element_sum() f32 {
	return a.t().element_sum()
}

// element_product returns x * y * z * w.
pub fn (a Vec4) element_product() f32 {
	return a.t().element_product()
}

// cmpeq compares component-wise with `==`.
pub fn (a Vec4) cmpeq(b Vec4) BVec4A {
	return bvec4a_from_bool(a.t().cmpeq(b.t()))
}

// cmpne compares component-wise with `!=`.
pub fn (a Vec4) cmpne(b Vec4) BVec4A {
	return bvec4a_from_bool(a.t().cmpne(b.t()))
}

// cmpge compares component-wise with `>=`.
pub fn (a Vec4) cmpge(b Vec4) BVec4A {
	return bvec4a_from_bool(a.t().cmpge(b.t()))
}

// cmpgt compares component-wise with `>`.
pub fn (a Vec4) cmpgt(b Vec4) BVec4A {
	return bvec4a_from_bool(a.t().cmpgt(b.t()))
}

// cmple compares component-wise with `<=`.
pub fn (a Vec4) cmple(b Vec4) BVec4A {
	return bvec4a_from_bool(a.t().cmple(b.t()))
}

// cmplt compares component-wise with `<`.
pub fn (a Vec4) cmplt(b Vec4) BVec4A {
	return bvec4a_from_bool(a.t().cmplt(b.t()))
}

// length_squared returns x² + y² + z² + w².
pub fn (a Vec4) length_squared() f32 {
	return a.t().length_squared()
}

// abs returns the absolute value of each component.
pub fn (a Vec4) abs() Vec4 {
	return vec4_from_t(a.t().abs())
}

// signum returns the sign of each component (floats: ±1 by sign bit, NaN
// stays NaN; integers: -1, 0 or 1).
pub fn (a Vec4) signum() Vec4 {
	return vec4_from_t(a.t().signum())
}

// is_negative_bitmask returns the sign of x, y, z and w in bits 0 to 3
// (floats: the sign bit, so -0.0 counts).
pub fn (a Vec4) is_negative_bitmask() u32 {
	return a.t().is_negative_bitmask()
}

// is_negative_mask returns the sign of each component as a mask.
pub fn (a Vec4) is_negative_mask() BVec4A {
	return bvec4a_from_bool(a.t().is_negative_mask())
}

// distance_squared returns the squared distance to `b`.
pub fn (a Vec4) distance_squared(b Vec4) f32 {
	return a.t().distance_squared(b.t())
}

// div_euclid is Rust's Euclidean division, component-wise.
pub fn (a Vec4) div_euclid(b Vec4) Vec4 {
	return vec4_from_t(a.t().div_euclid(b.t()))
}

// rem_euclid is Rust's Euclidean remainder (never negative), component-wise.
pub fn (a Vec4) rem_euclid(b Vec4) Vec4 {
	return vec4_from_t(a.t().rem_euclid(b.t()))
}

// copysign returns each component with the sign of the matching one in `b`.
pub fn (a Vec4) copysign(b Vec4) Vec4 {
	return vec4_from_t(a.t().copysign(b.t()))
}

// is_finite reports whether every component is finite.
pub fn (a Vec4) is_finite() bool {
	return a.t().is_finite()
}

// is_finite_mask reports per component whether it is finite.
pub fn (a Vec4) is_finite_mask() BVec4A {
	return bvec4a_from_bool(a.t().is_finite_mask())
}

// is_nan reports whether any component is NaN.
pub fn (a Vec4) is_nan() bool {
	return a.t().is_nan()
}

// is_nan_mask reports per component whether it is NaN.
pub fn (a Vec4) is_nan_mask() BVec4A {
	return bvec4a_from_bool(a.t().is_nan_mask())
}

// length returns the Euclidean length.
pub fn (a Vec4) length() f32 {
	return a.t().length()
}

// length_recip returns 1 / length.
pub fn (a Vec4) length_recip() f32 {
	return a.t().length_recip()
}

// distance returns the distance to `b`.
pub fn (a Vec4) distance(b Vec4) f32 {
	return a.t().distance(b.t())
}

// normalize returns the vector scaled to length 1. A zero, infinite or NaN
// vector gives a non-finite result (`-d volery_math_assert` asserts).
pub fn (a Vec4) normalize() Vec4 {
	return vec4_from_t(a.t().normalize())
}

// try_normalize returns the normalized vector, or none when the length is
// zero, infinite or NaN.
pub fn (a Vec4) try_normalize() ?Vec4 {
	r := a.t().try_normalize() or { return none }
	return vec4_from_t(r)
}

// normalize_or returns the normalized vector, or `fallback`.
pub fn (a Vec4) normalize_or(fallback Vec4) Vec4 {
	return vec4_from_t(a.t().normalize_or(fallback.t()))
}

// normalize_or_zero returns the normalized vector, or zero.
pub fn (a Vec4) normalize_or_zero() Vec4 {
	return vec4_from_t(a.t().normalize_or_zero())
}

// normalize_and_length returns the normalized vector and the original
// length, or (+X, 0) when it cannot be normalized.
pub fn (a Vec4) normalize_and_length() (Vec4, f32) {
	r, s := a.t().normalize_and_length()
	return vec4_from_t(r), s
}

// is_normalized reports whether the length is 1 within 2e-4 (on the squared length).
pub fn (a Vec4) is_normalized() bool {
	return a.t().is_normalized()
}

// project_onto returns the projection of the vector onto `b` (non-zero).
pub fn (a Vec4) project_onto(b Vec4) Vec4 {
	return vec4_from_t(a.t().project_onto(b.t()))
}

// reject_from returns the vector minus its projection onto `b` (non-zero).
pub fn (a Vec4) reject_from(b Vec4) Vec4 {
	return vec4_from_t(a.t().reject_from(b.t()))
}

// project_onto_normalized projects onto the unit vector `b`.
pub fn (a Vec4) project_onto_normalized(b Vec4) Vec4 {
	return vec4_from_t(a.t().project_onto_normalized(b.t()))
}

// reject_from_normalized rejects from the unit vector `b`.
pub fn (a Vec4) reject_from_normalized(b Vec4) Vec4 {
	return vec4_from_t(a.t().reject_from_normalized(b.t()))
}

// round rounds each component, half away from zero.
pub fn (a Vec4) round() Vec4 {
	return vec4_from_t(a.t().round())
}

// floor rounds each component toward negative infinity.
pub fn (a Vec4) floor() Vec4 {
	return vec4_from_t(a.t().floor())
}

// ceil rounds each component toward positive infinity.
pub fn (a Vec4) ceil() Vec4 {
	return vec4_from_t(a.t().ceil())
}

// trunc rounds each component toward zero.
pub fn (a Vec4) trunc() Vec4 {
	return vec4_from_t(a.t().trunc())
}

// step returns 0 where `b` is less than the component and 1 elsewhere
// (glam's `step(self, rhs)`: `select(rhs < self, 0, 1)`).
pub fn (a Vec4) step(b Vec4) Vec4 {
	return vec4_from_t(a.t().step(b.t()))
}

// smoothstep is the Hermite interpolation between `edge0` and `edge1`.
pub fn (a Vec4) smoothstep(edge0 Vec4, edge1 Vec4) Vec4 {
	return vec4_from_t(a.t().smoothstep(edge0.t(), edge1.t()))
}

// saturate clamps each component to [0, 1].
pub fn (a Vec4) saturate() Vec4 {
	return vec4_from_t(a.t().saturate())
}

// fract returns `a - trunc(a)` (Rust's `fract`: negative for negative input).
pub fn (a Vec4) fract() Vec4 {
	return vec4_from_t(a.t().fract())
}

// fract_gl returns `a - floor(a)` (GLSL's `fract`: always in [0, 1)).
pub fn (a Vec4) fract_gl() Vec4 {
	return vec4_from_t(a.t().fract_gl())
}

// exp returns e^x per component.
pub fn (a Vec4) exp() Vec4 {
	return vec4_from_t(a.t().exp())
}

// exp2 returns 2^x per component.
pub fn (a Vec4) exp2() Vec4 {
	return vec4_from_t(a.t().exp2())
}

// ln returns the natural logarithm per component.
pub fn (a Vec4) ln() Vec4 {
	return vec4_from_t(a.t().ln())
}

// log2 returns the base-2 logarithm per component.
pub fn (a Vec4) log2() Vec4 {
	return vec4_from_t(a.t().log2())
}

// powf raises each component to `n`.
pub fn (a Vec4) powf(n f32) Vec4 {
	return vec4_from_t(a.t().powf(n))
}

// sqrt returns the square root per component.
pub fn (a Vec4) sqrt() Vec4 {
	return vec4_from_t(a.t().sqrt())
}

// cos returns the cosine per component.
pub fn (a Vec4) cos() Vec4 {
	return vec4_from_t(a.t().cos())
}

// sin returns the sine per component.
pub fn (a Vec4) sin() Vec4 {
	return vec4_from_t(a.t().sin())
}

// sin_cos returns the sine and cosine per component.
pub fn (a Vec4) sin_cos() (Vec4, Vec4) {
	r0, r1 := a.t().sin_cos()
	return vec4_from_t(r0), vec4_from_t(r1)
}

// recip returns 1 / x per component.
pub fn (a Vec4) recip() Vec4 {
	return vec4_from_t(a.t().recip())
}

// lerp returns `a * (1 - s) + b * s`.
pub fn (a Vec4) lerp(b Vec4, s f32) Vec4 {
	return vec4_from_t(a.t().lerp(b.t(), s))
}

// lerp_monotonic returns `a + (b - a) * s`, monotonic in `s`.
pub fn (a Vec4) lerp_monotonic(b Vec4, s f32) Vec4 {
	return vec4_from_t(a.t().lerp_monotonic(b.t(), s))
}

// move_towards moves toward `b` by at most `d`.
pub fn (a Vec4) move_towards(b Vec4, d f32) Vec4 {
	return vec4_from_t(a.t().move_towards(b.t(), d))
}

// midpoint returns `(a + b) * 0.5`.
pub fn (a Vec4) midpoint(b Vec4) Vec4 {
	return vec4_from_t(a.t().midpoint(b.t()))
}

// abs_diff_eq reports whether every component differs by at most `max_abs_diff`.
pub fn (a Vec4) abs_diff_eq(b Vec4, max_abs_diff f32) bool {
	return a.t().abs_diff_eq(b.t(), max_abs_diff)
}

// clamp_length scales the vector so its length lies in [min, max].
pub fn (a Vec4) clamp_length(min f32, max f32) Vec4 {
	return vec4_from_t(a.t().clamp_length(min, max))
}

// clamp_length_max scales the vector down to length `max` if longer.
pub fn (a Vec4) clamp_length_max(max f32) Vec4 {
	return vec4_from_t(a.t().clamp_length_max(max))
}

// clamp_length_min scales the vector up to length `min` if shorter.
pub fn (a Vec4) clamp_length_min(min f32) Vec4 {
	return vec4_from_t(a.t().clamp_length_min(min))
}

// mul_add returns `a * m + b` per component with one rounding (fused).
pub fn (a Vec4) mul_add(m Vec4, b Vec4) Vec4 {
	return vec4_from_t(a.t().mul_add(m.t(), b.t()))
}

// reflect reflects off a plane with the unit `normal`.
pub fn (a Vec4) reflect(normal Vec4) Vec4 {
	return vec4_from_t(a.t().reflect(normal.t()))
}

// refract refracts the unit vector through a surface with unit `normal`
// and ratio of indices `eta`; zero on total internal reflection.
pub fn (a Vec4) refract(normal Vec4, eta f32) Vec4 {
	return vec4_from_t(a.t().refract(normal.t(), eta))
}

// as_dvec4 converts to DVec4.
pub fn (a Vec4) as_dvec4() DVec4 {
	return a.t().as_dvec4()
}

// as_ivec4 converts to IVec4.
pub fn (a Vec4) as_ivec4() IVec4 {
	return a.t().as_ivec4()
}

// as_uvec4 converts to UVec4.
pub fn (a Vec4) as_uvec4() UVec4 {
	return a.t().as_uvec4()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Vec4) str_prec(digits int) string {
	return a.t().str_prec(digits)
}
