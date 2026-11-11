// glam 0.33's `Vec3A` (src/f32/scalar/vec3a.rs): a 3-component f32 vector
// with glam's SIMD layout, 16 bytes and 16-byte aligned (4 bytes of padding
// after z, an explicit private field here). It has `Vec3`'s API; comparisons
// return `BVec3A`. The methods forward to `Vec3T[f32]` through by-value
// conversions, so the maths has one source; under `-prod -nocache` the
// conversions compile away (T5b, math/README.md). The forwarding methods
// below the marker are generated from vec3.v's signatures, filtered to glam's
// `Vec3A` API (README, T4a).
module math

// Vec3A is glam's 16-byte-aligned 3-component f32 vector.
@[aligned: 16]
pub struct Vec3A {
pub mut:
	x f32
	y f32
	z f32
mut:
	// pad is glam's padding lane, always 0. Declaring it lets clang treat
	// the struct as four floats and vectorise loops over []Vec3A: with
	// implicit padding it moves each value through general registers, and
	// `+` and `dot` over 1M elements ran 1.5–2x slower (T5b, math/README.md).
	// It is private, so outside the module Vec3A is built with `vec3a(…)`
	// or named fields; `==` compares it, which is why it is never set.
	pad f32
}

fn (a Vec3A) t() Vec3 {
	return Vec3{a.x, a.y, a.z}
}

fn vec3a_from_t(v Vec3) Vec3A {
	return Vec3A{v.x, v.y, v.z, 0}
}

// --- constructors (module-level, as for every type) ------------------------

// vec3a creates a Vec3A.
pub fn vec3a(x f32, y f32, z f32) Vec3A {
	return Vec3A{x, y, z, 0}
}

// vec3a_splat creates a Vec3A with all components `v`.
pub fn vec3a_splat(v f32) Vec3A {
	return Vec3A{v, v, v, 0}
}

// vec3a_from_array creates a Vec3A from `[x, y, z]`.
pub fn vec3a_from_array(a [3]f32) Vec3A {
	return Vec3A{a[0], a[1], a[2], 0}
}

// vec3a_from_slice creates a Vec3A from the first three elements; panics if
// there are fewer, as glam does.
pub fn vec3a_from_slice(s []f32) Vec3A {
	return vec3a_from_t(vec3_from_slice(s))
}

// vec3a_from_vec4 drops w (glam's `Vec3A::from_vec4`).
pub fn vec3a_from_vec4(v Vec4) Vec3A {
	return Vec3A{v.x, v.y, v.z, 0}
}

// vec3a_from_homogeneous divides x, y and z by w (non-zero; `-d
// volery_math_assert` checks), as glam's `Vec3A::from_homogeneous`.
pub fn vec3a_from_homogeneous(v Vec4) Vec3A {
	return vec3a_from_t(vec3_from_homogeneous(v))
}

// vec3a_select picks each component from `if_true` where `mask` is true and
// from `if_false` elsewhere.
pub fn vec3a_select(mask BVec3A, if_true Vec3A, if_false Vec3A) Vec3A {
	return Vec3A{if mask.test(0) { if_true.x } else { if_false.x }, if mask.test(1) {
		if_true.y
	} else {
		if_false.y
	}, if mask.test(2) { if_true.z } else { if_false.z }, 0}
}

// vec3a_sum adds all vectors in `vs` (glam's `Sum`).
pub fn vec3a_sum(vs []Vec3A) Vec3A {
	mut acc := Vec3A{}
	for v in vs {
		acc = acc + v
	}
	return acc
}

// vec3a_product multiplies all vectors in `vs` component-wise (glam's `Product`).
pub fn vec3a_product(vs []Vec3A) Vec3A {
	mut acc := vec3a_one
	for v in vs {
		acc = acc * v
	}
	return acc
}

// --- constants -----------------------------------------------------------------

pub const vec3a_zero = Vec3A{0, 0, 0, 0}
pub const vec3a_one = Vec3A{1, 1, 1, 0}
pub const vec3a_neg_one = Vec3A{-1, -1, -1, 0}
pub const vec3a_min = Vec3A{f32_min, f32_min, f32_min, 0}
pub const vec3a_max = Vec3A{f32_max, f32_max, f32_max, 0}
pub const vec3a_nan = Vec3A{f32_nan, f32_nan, f32_nan, 0}
pub const vec3a_infinity = Vec3A{f32_infinity, f32_infinity, f32_infinity, 0}
pub const vec3a_neg_infinity = Vec3A{f32_neg_infinity, f32_neg_infinity, f32_neg_infinity, 0}
pub const vec3a_x = Vec3A{1, 0, 0, 0}
pub const vec3a_y = Vec3A{0, 1, 0, 0}
pub const vec3a_z = Vec3A{0, 0, 1, 0}
pub const vec3a_neg_x = Vec3A{-1, 0, 0, 0}
pub const vec3a_neg_y = Vec3A{0, -1, 0, 0}
pub const vec3a_neg_z = Vec3A{0, 0, -1, 0}
pub const vec3a_axes = [vec3a_x, vec3a_y, vec3a_z]!

// --- methods whose types differ from Vec3's ------------------------------------

// set sets component `index` (0 to 2); other indices panic (glam's `v[i] = s`).
pub fn (mut a Vec3A) set(index int, value f32) {
	match index {
		0 { a.x = value }
		1 { a.y = value }
		2 { a.z = value }
		else { panic('index out of bounds') }
	}
}

// extend creates a Vec4 from x, y, z and `w`.
pub fn (a Vec3A) extend(w f32) Vec4 {
	return Vec4{a.x, a.y, a.z, w}
}

// truncate drops z (glam's `truncate`, the `xy` swizzle).
pub fn (a Vec3A) truncate() Vec2 {
	return Vec2{a.x, a.y}
}

// to_homogeneous returns the point (x, y, z, 1) as a Vec4.
pub fn (a Vec3A) to_homogeneous() Vec4 {
	return a.extend(1)
}

// to_vec3 converts to Vec3 (glam's `Vec3A::to_vec3`, `Vec3::from(Vec3A)`).
pub fn (a Vec3A) to_vec3() Vec3 {
	return a.t()
}

// str formats like glam's `Display`: `[1, 2, 3]`.
pub fn (a Vec3A) str() string {
	return a.t().str()
}

// --- generated: forwarding to Vec3T[f32] -----------------------------------------

// + adds component-wise.
pub fn (a Vec3A) + (b Vec3A) Vec3A {
	return vec3a_from_t(a.t() + b.t())
}

// - subtracts component-wise.
pub fn (a Vec3A) - (b Vec3A) Vec3A {
	return vec3a_from_t(a.t() - b.t())
}

// * multiplies component-wise.
pub fn (a Vec3A) * (b Vec3A) Vec3A {
	return vec3a_from_t(a.t() * b.t())
}

// / divides component-wise; integer division by zero panics, as in Rust.
pub fn (a Vec3A) / (b Vec3A) Vec3A {
	return vec3a_from_t(a.t() / b.t())
}

// % is Rust's `%` component-wise: `fmod` for floats, truncating remainder
// for integers.
pub fn (a Vec3A) % (b Vec3A) Vec3A {
	return vec3a_from_t(a.t() % b.t())
}

// add_scalar adds `s` to each component (glam's `v + s`).
pub fn (a Vec3A) add_scalar(s f32) Vec3A {
	return vec3a_from_t(a.t().add_scalar(s))
}

// sub_scalar subtracts `s` from each component (glam's `v - s`).
pub fn (a Vec3A) sub_scalar(s f32) Vec3A {
	return vec3a_from_t(a.t().sub_scalar(s))
}

// mul_scalar multiplies each component by `s` (glam's `v * s`, `s * v`).
pub fn (a Vec3A) mul_scalar(s f32) Vec3A {
	return vec3a_from_t(a.t().mul_scalar(s))
}

// div_scalar divides each component by `s` (glam's `v / s`).
pub fn (a Vec3A) div_scalar(s f32) Vec3A {
	return vec3a_from_t(a.t().div_scalar(s))
}

// rem_scalar is glam's `v % s`.
pub fn (a Vec3A) rem_scalar(s f32) Vec3A {
	return vec3a_from_t(a.t().rem_scalar(s))
}

// neg negates each component (glam's unary `-`; V cannot overload it).
pub fn (a Vec3A) neg() Vec3A {
	return vec3a_from_t(a.t().neg())
}

// get returns component `index` (0 to 2); other indices panic (glam's `v[i]`).
pub fn (a Vec3A) get(index int) f32 {
	return a.t().get(index)
}

// map applies `f` to each component.
pub fn (a Vec3A) map(f fn (f32) f32) Vec3A {
	return vec3a_from_t(a.t().map(f))
}

// to_array returns `[x, y, z]`.
pub fn (a Vec3A) to_array() [3]f32 {
	return a.t().to_array()
}

// write_to_slice writes x, y and z to the first three elements of `s`;
// panics if there are fewer, as glam does.
pub fn (a Vec3A) write_to_slice(mut s []f32) {
	a.t().write_to_slice(mut s)
}

// with_x returns the vector with x replaced.
pub fn (a Vec3A) with_x(x f32) Vec3A {
	return vec3a_from_t(a.t().with_x(x))
}

// with_y returns the vector with y replaced.
pub fn (a Vec3A) with_y(y f32) Vec3A {
	return vec3a_from_t(a.t().with_y(y))
}

// with_z returns the vector with z replaced.
pub fn (a Vec3A) with_z(z f32) Vec3A {
	return vec3a_from_t(a.t().with_z(z))
}

// xy returns (x, y).
pub fn (a Vec3A) xy() Vec2 {
	return a.t().xy()
}

// xz returns (x, z).
pub fn (a Vec3A) xz() Vec2 {
	return a.t().xz()
}

// yx returns (y, x).
pub fn (a Vec3A) yx() Vec2 {
	return a.t().yx()
}

// yz returns (y, z).
pub fn (a Vec3A) yz() Vec2 {
	return a.t().yz()
}

// zy returns (z, y).
pub fn (a Vec3A) zy() Vec2 {
	return a.t().zy()
}

// xyz returns the vector unchanged.
pub fn (a Vec3A) xyz() Vec3A {
	return vec3a_from_t(a.t().xyz())
}

// xzy returns (x, z, y).
pub fn (a Vec3A) xzy() Vec3A {
	return vec3a_from_t(a.t().xzy())
}

// yzx returns (y, z, x).
pub fn (a Vec3A) yzx() Vec3A {
	return vec3a_from_t(a.t().yzx())
}

// zxy returns (z, x, y).
pub fn (a Vec3A) zxy() Vec3A {
	return vec3a_from_t(a.t().zxy())
}

// dot returns the dot product.
pub fn (a Vec3A) dot(b Vec3A) f32 {
	return a.t().dot(b.t())
}

// dot_into_vec returns the dot product in every component.
pub fn (a Vec3A) dot_into_vec(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().dot_into_vec(b.t()))
}

// cross returns the cross product (wrapping for integer vectors).
pub fn (a Vec3A) cross(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().cross(b.t()))
}

// min returns the component-wise minimum (glam's scalar rule: `a < b ? a : b`,
// so a NaN in `a` yields `b`).
pub fn (a Vec3A) min(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().min(b.t()))
}

// max returns the component-wise maximum (`a > b ? a : b`).
pub fn (a Vec3A) max(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().max(b.t()))
}

// clamp clamps each component to [min, max]; `-d volery_math_assert`
// checks `min <= max`, as glam's `glam_assert` does.
pub fn (a Vec3A) clamp(min Vec3A, max Vec3A) Vec3A {
	return vec3a_from_t(a.t().clamp(min.t(), max.t()))
}

// min_element returns the smallest component (glam: `min(x, min(y, z))`).
pub fn (a Vec3A) min_element() f32 {
	return a.t().min_element()
}

// max_element returns the largest component (glam: `max(x, max(y, z))`).
pub fn (a Vec3A) max_element() f32 {
	return a.t().max_element()
}

// min_position returns the index of the smallest component (first on ties).
pub fn (a Vec3A) min_position() int {
	return a.t().min_position()
}

// max_position returns the index of the largest component (first on ties).
pub fn (a Vec3A) max_position() int {
	return a.t().max_position()
}

// element_sum returns x + y + z.
pub fn (a Vec3A) element_sum() f32 {
	return a.t().element_sum()
}

// element_product returns x * y * z.
pub fn (a Vec3A) element_product() f32 {
	return a.t().element_product()
}

// cmpeq compares component-wise with `==`.
pub fn (a Vec3A) cmpeq(b Vec3A) BVec3A {
	return bvec3a_from_bool(a.t().cmpeq(b.t()))
}

// cmpne compares component-wise with `!=`.
pub fn (a Vec3A) cmpne(b Vec3A) BVec3A {
	return bvec3a_from_bool(a.t().cmpne(b.t()))
}

// cmpge compares component-wise with `>=`.
pub fn (a Vec3A) cmpge(b Vec3A) BVec3A {
	return bvec3a_from_bool(a.t().cmpge(b.t()))
}

// cmpgt compares component-wise with `>`.
pub fn (a Vec3A) cmpgt(b Vec3A) BVec3A {
	return bvec3a_from_bool(a.t().cmpgt(b.t()))
}

// cmple compares component-wise with `<=`.
pub fn (a Vec3A) cmple(b Vec3A) BVec3A {
	return bvec3a_from_bool(a.t().cmple(b.t()))
}

// cmplt compares component-wise with `<`.
pub fn (a Vec3A) cmplt(b Vec3A) BVec3A {
	return bvec3a_from_bool(a.t().cmplt(b.t()))
}

// length_squared returns x² + y² + z².
pub fn (a Vec3A) length_squared() f32 {
	return a.t().length_squared()
}

// abs returns the absolute value of each component.
pub fn (a Vec3A) abs() Vec3A {
	return vec3a_from_t(a.t().abs())
}

// signum returns the sign of each component (floats: ±1 by sign bit, NaN
// stays NaN; integers: -1, 0 or 1).
pub fn (a Vec3A) signum() Vec3A {
	return vec3a_from_t(a.t().signum())
}

// is_negative_bitmask returns the sign of x, y and z in bits 0, 1 and 2
// (floats: the sign bit, so -0.0 counts).
pub fn (a Vec3A) is_negative_bitmask() u32 {
	return a.t().is_negative_bitmask()
}

// is_negative_mask returns the sign of each component as a mask.
pub fn (a Vec3A) is_negative_mask() BVec3A {
	return bvec3a_from_bool(a.t().is_negative_mask())
}

// distance_squared returns the squared distance to `b`.
pub fn (a Vec3A) distance_squared(b Vec3A) f32 {
	return a.t().distance_squared(b.t())
}

// div_euclid is Rust's Euclidean division, component-wise.
pub fn (a Vec3A) div_euclid(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().div_euclid(b.t()))
}

// rem_euclid is Rust's Euclidean remainder (never negative), component-wise.
pub fn (a Vec3A) rem_euclid(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().rem_euclid(b.t()))
}

// copysign returns each component with the sign of the matching one in `b`.
pub fn (a Vec3A) copysign(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().copysign(b.t()))
}

// is_finite reports whether every component is finite.
pub fn (a Vec3A) is_finite() bool {
	return a.t().is_finite()
}

// is_finite_mask reports per component whether it is finite.
pub fn (a Vec3A) is_finite_mask() BVec3A {
	return bvec3a_from_bool(a.t().is_finite_mask())
}

// is_nan reports whether any component is NaN.
pub fn (a Vec3A) is_nan() bool {
	return a.t().is_nan()
}

// is_nan_mask reports per component whether it is NaN.
pub fn (a Vec3A) is_nan_mask() BVec3A {
	return bvec3a_from_bool(a.t().is_nan_mask())
}

// length returns the Euclidean length.
pub fn (a Vec3A) length() f32 {
	return a.t().length()
}

// length_recip returns 1 / length.
pub fn (a Vec3A) length_recip() f32 {
	return a.t().length_recip()
}

// distance returns the distance to `b`.
pub fn (a Vec3A) distance(b Vec3A) f32 {
	return a.t().distance(b.t())
}

// normalize returns the vector scaled to length 1. A zero, infinite or NaN
// vector gives a non-finite result (`-d volery_math_assert` asserts).
pub fn (a Vec3A) normalize() Vec3A {
	return vec3a_from_t(a.t().normalize())
}

// try_normalize returns the normalized vector, or none when the length is
// zero, infinite or NaN.
pub fn (a Vec3A) try_normalize() ?Vec3A {
	r := a.t().try_normalize() or { return none }
	return vec3a_from_t(r)
}

// normalize_or returns the normalized vector, or `fallback`.
pub fn (a Vec3A) normalize_or(fallback Vec3A) Vec3A {
	return vec3a_from_t(a.t().normalize_or(fallback.t()))
}

// normalize_or_zero returns the normalized vector, or zero.
pub fn (a Vec3A) normalize_or_zero() Vec3A {
	return vec3a_from_t(a.t().normalize_or_zero())
}

// normalize_and_length returns the normalized vector and the original
// length, or (+X, 0) when it cannot be normalized.
pub fn (a Vec3A) normalize_and_length() (Vec3A, f32) {
	r, s := a.t().normalize_and_length()
	return vec3a_from_t(r), s
}

// is_normalized reports whether the length is 1 within 2e-4 (on the squared length).
pub fn (a Vec3A) is_normalized() bool {
	return a.t().is_normalized()
}

// project_onto returns the projection of the vector onto `b` (non-zero).
pub fn (a Vec3A) project_onto(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().project_onto(b.t()))
}

// reject_from returns the vector minus its projection onto `b` (non-zero).
pub fn (a Vec3A) reject_from(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().reject_from(b.t()))
}

// project_onto_normalized projects onto the unit vector `b`.
pub fn (a Vec3A) project_onto_normalized(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().project_onto_normalized(b.t()))
}

// reject_from_normalized rejects from the unit vector `b`.
pub fn (a Vec3A) reject_from_normalized(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().reject_from_normalized(b.t()))
}

// round rounds each component, half away from zero.
pub fn (a Vec3A) round() Vec3A {
	return vec3a_from_t(a.t().round())
}

// floor rounds each component toward negative infinity.
pub fn (a Vec3A) floor() Vec3A {
	return vec3a_from_t(a.t().floor())
}

// ceil rounds each component toward positive infinity.
pub fn (a Vec3A) ceil() Vec3A {
	return vec3a_from_t(a.t().ceil())
}

// trunc rounds each component toward zero.
pub fn (a Vec3A) trunc() Vec3A {
	return vec3a_from_t(a.t().trunc())
}

// step returns 0 where `b` is less than the component and 1 elsewhere
// (glam's `step(self, rhs)`: `select(rhs < self, 0, 1)`).
pub fn (a Vec3A) step(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().step(b.t()))
}

// smoothstep is the Hermite interpolation between `edge0` and `edge1`.
pub fn (a Vec3A) smoothstep(edge0 Vec3A, edge1 Vec3A) Vec3A {
	return vec3a_from_t(a.t().smoothstep(edge0.t(), edge1.t()))
}

// saturate clamps each component to [0, 1].
pub fn (a Vec3A) saturate() Vec3A {
	return vec3a_from_t(a.t().saturate())
}

// fract returns `a - trunc(a)` (Rust's `fract`: negative for negative input).
pub fn (a Vec3A) fract() Vec3A {
	return vec3a_from_t(a.t().fract())
}

// fract_gl returns `a - floor(a)` (GLSL's `fract`: always in [0, 1)).
pub fn (a Vec3A) fract_gl() Vec3A {
	return vec3a_from_t(a.t().fract_gl())
}

// exp returns e^x per component.
pub fn (a Vec3A) exp() Vec3A {
	return vec3a_from_t(a.t().exp())
}

// exp2 returns 2^x per component.
pub fn (a Vec3A) exp2() Vec3A {
	return vec3a_from_t(a.t().exp2())
}

// ln returns the natural logarithm per component.
pub fn (a Vec3A) ln() Vec3A {
	return vec3a_from_t(a.t().ln())
}

// log2 returns the base-2 logarithm per component.
pub fn (a Vec3A) log2() Vec3A {
	return vec3a_from_t(a.t().log2())
}

// powf raises each component to `n`.
pub fn (a Vec3A) powf(n f32) Vec3A {
	return vec3a_from_t(a.t().powf(n))
}

// sqrt returns the square root per component.
pub fn (a Vec3A) sqrt() Vec3A {
	return vec3a_from_t(a.t().sqrt())
}

// cos returns the cosine per component.
pub fn (a Vec3A) cos() Vec3A {
	return vec3a_from_t(a.t().cos())
}

// sin returns the sine per component.
pub fn (a Vec3A) sin() Vec3A {
	return vec3a_from_t(a.t().sin())
}

// sin_cos returns the sine and cosine per component.
pub fn (a Vec3A) sin_cos() (Vec3A, Vec3A) {
	r0, r1 := a.t().sin_cos()
	return vec3a_from_t(r0), vec3a_from_t(r1)
}

// recip returns 1 / x per component.
pub fn (a Vec3A) recip() Vec3A {
	return vec3a_from_t(a.t().recip())
}

// lerp returns `a * (1 - s) + b * s`.
pub fn (a Vec3A) lerp(b Vec3A, s f32) Vec3A {
	return vec3a_from_t(a.t().lerp(b.t(), s))
}

// lerp_monotonic returns `a + (b - a) * s`, monotonic in `s`.
pub fn (a Vec3A) lerp_monotonic(b Vec3A, s f32) Vec3A {
	return vec3a_from_t(a.t().lerp_monotonic(b.t(), s))
}

// move_towards moves toward `b` by at most `d`.
pub fn (a Vec3A) move_towards(b Vec3A, d f32) Vec3A {
	return vec3a_from_t(a.t().move_towards(b.t(), d))
}

// midpoint returns `(a + b) * 0.5`.
pub fn (a Vec3A) midpoint(b Vec3A) Vec3A {
	return vec3a_from_t(a.t().midpoint(b.t()))
}

// abs_diff_eq reports whether every component differs by at most `max_abs_diff`.
pub fn (a Vec3A) abs_diff_eq(b Vec3A, max_abs_diff f32) bool {
	return a.t().abs_diff_eq(b.t(), max_abs_diff)
}

// clamp_length scales the vector so its length lies in [min, max].
pub fn (a Vec3A) clamp_length(min f32, max f32) Vec3A {
	return vec3a_from_t(a.t().clamp_length(min, max))
}

// clamp_length_max scales the vector down to length `max` if longer.
pub fn (a Vec3A) clamp_length_max(max f32) Vec3A {
	return vec3a_from_t(a.t().clamp_length_max(max))
}

// clamp_length_min scales the vector up to length `min` if shorter.
pub fn (a Vec3A) clamp_length_min(min f32) Vec3A {
	return vec3a_from_t(a.t().clamp_length_min(min))
}

// mul_add returns `a * m + b` per component with one rounding (fused).
pub fn (a Vec3A) mul_add(m Vec3A, b Vec3A) Vec3A {
	return vec3a_from_t(a.t().mul_add(m.t(), b.t()))
}

// reflect reflects off a plane with the unit `normal`.
pub fn (a Vec3A) reflect(normal Vec3A) Vec3A {
	return vec3a_from_t(a.t().reflect(normal.t()))
}

// refract refracts the unit vector through a surface with unit `normal`
// and ratio of indices `eta`; zero on total internal reflection.
pub fn (a Vec3A) refract(normal Vec3A, eta f32) Vec3A {
	return vec3a_from_t(a.t().refract(normal.t(), eta))
}

// angle_between returns the unsigned angle to `b` in radians, in [0, π]
// (both non-zero).
pub fn (a Vec3A) angle_between(b Vec3A) f32 {
	return a.t().angle_between(b.t())
}

// angle_to returns the signed angle to `b` around the unit `axis`, in
// [-π, π], following the right-hand rule (glam's `angle_to`).
pub fn (a Vec3A) angle_to(b Vec3A, axis Vec3A) f32 {
	return a.t().angle_to(b.t(), axis.t())
}

// rotate_x rotates around the x axis by `angle` radians.
pub fn (a Vec3A) rotate_x(angle f32) Vec3A {
	return vec3a_from_t(a.t().rotate_x(angle))
}

// rotate_y rotates around the y axis by `angle` radians.
pub fn (a Vec3A) rotate_y(angle f32) Vec3A {
	return vec3a_from_t(a.t().rotate_y(angle))
}

// rotate_z rotates around the z axis by `angle` radians.
pub fn (a Vec3A) rotate_z(angle f32) Vec3A {
	return vec3a_from_t(a.t().rotate_z(angle))
}

// rotate_axis rotates around the unit `axis` by `angle` radians (glam:
// `Quat::from_axis_angle(axis, angle) * self`).
pub fn (a Vec3A) rotate_axis(axis Vec3A, angle f32) Vec3A {
	return vec3a_from_t(a.t().rotate_axis(axis.t(), angle))
}

// rotate_towards rotates toward `b` by at most `max_angle` radians; a
// negative `max_angle` rotates away, no further than π (both non-zero).
pub fn (a Vec3A) rotate_towards(b Vec3A, max_angle f32) Vec3A {
	return vec3a_from_t(a.t().rotate_towards(b.t(), max_angle))
}

// any_orthogonal_vector returns some vector orthogonal to this one (finite
// and non-zero); not necessarily of unit length.
pub fn (a Vec3A) any_orthogonal_vector() Vec3A {
	return vec3a_from_t(a.t().any_orthogonal_vector())
}

// any_orthonormal_vector returns some unit vector orthogonal to this unit
// vector (Pixar's "Building an Orthonormal Basis, Revisited").
pub fn (a Vec3A) any_orthonormal_vector() Vec3A {
	return vec3a_from_t(a.t().any_orthonormal_vector())
}

// any_orthonormal_pair returns two unit vectors that form a right-handed
// orthonormal basis with this unit vector.
pub fn (a Vec3A) any_orthonormal_pair() (Vec3A, Vec3A) {
	r0, r1 := a.t().any_orthonormal_pair()
	return vec3a_from_t(r0), vec3a_from_t(r1)
}

// slerp spherically interpolates toward `b` by `s`, interpolating the
// lengths too; `s` outside [0, 1] extrapolates (both non-zero).
pub fn (a Vec3A) slerp(b Vec3A, s f32) Vec3A {
	return vec3a_from_t(a.t().slerp(b.t(), s))
}

// as_dvec3 converts to DVec3.
pub fn (a Vec3A) as_dvec3() DVec3 {
	return a.t().as_dvec3()
}

// as_ivec3 converts to IVec3.
pub fn (a Vec3A) as_ivec3() IVec3 {
	return a.t().as_ivec3()
}

// as_uvec3 converts to UVec3.
pub fn (a Vec3A) as_uvec3() UVec3 {
	return a.t().as_uvec3()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`): `[1.00, 2.00, 3.00]`.
pub fn (a Vec3A) str_prec(digits int) string {
	return a.t().str_prec(digits)
}
