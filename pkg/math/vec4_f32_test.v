// Ports of glam 0.33.12's tests/vec4.rs for the SIMD-layout f32 Vec4 and
// BVec4A: `mod bvec4a` (:2222, `impl_bvec4_tests!(BVec4A, bvec4a)`) and
// `mod vec4` (:2234: test_align, test_as, test_vec3a and
// `impl_vec4_float_tests!(f32, vec4, Vec4, Vec3, Vec2, BVec4A)`). The macro's
// helpers are vec4_test.v's generic `check_*[T]` rewritten for Vec4 by script
// (Vec4T[T] -> Vec4, BVec4 -> BVec4A, T -> f32; README, T4a), with the same
// values and line citations. Not ported: as for vec4_test.v, plus glam's
// `test_m128` (SSE2 interop) and the `(f32, Vec3A)` tuple conversion.
module math

import volery.pkg.math.libm

struct AlignProbeV4 {
	b u8
	v Vec4
}

struct AlignProbeB4A {
	b u8
	v BVec4A
}

// --- impl_bvec4_tests for BVec4A (tests/vec4.rs:2222 `mod bvec4a`, macro at :6) ------------------------------------------

// tests/vec4.rs:8
fn test_bvec4a_mask_new() {
	// BVec4A::new is bvec4a; the lanes are all-ones or zero (glam's MASK).
	t := u32(0xffff_ffff)
	assert BVec4A{0, 0, 0, 0} == bvec4a(false, false, false, false)
	assert BVec4A{t, 0, 0, 0} == bvec4a(true, false, false, false)
	assert BVec4A{0, t, t, 0} == bvec4a(false, true, true, false)
	assert BVec4A{t, 0, t, t} == bvec4a(true, false, true, true)
	assert BVec4A{t, t, t, t} == bvec4a(true, true, true, true)
	assert BVec4A{} == bvec4a_false
}

// tests/vec4.rs:37
fn test_bvec4a_mask_from_array_bool() {
	assert bvec4a(false, false, false, false) == bvec4a_from_array([false, false, false, false]!)
	assert bvec4a(false, false, true, true) == bvec4a_from_array([false, false, true, true]!)
	assert bvec4a(true, true, false, false) == bvec4a_from_array([true, true, false, false]!)
	assert bvec4a(false, true, false, true) == bvec4a_from_array([false, true, false, true]!)
	assert bvec4a(true, false, true, false) == bvec4a_from_array([true, false, true, false]!)
	assert bvec4a(true, true, true, true) == bvec4a_from_array([true, true, true, true]!)
}

// tests/vec4.rs:64
fn test_bvec4a_mask_into_array_u32() {
	assert bvec4a(false, false, false, false).to_u32_array() == [u32(0), 0, 0, 0]!
	assert bvec4a(false, false, true, true).to_u32_array() == [u32(0), 0, u32_max, u32_max]!
	assert bvec4a(true, true, false, false).to_u32_array() == [u32_max, u32_max, 0, 0]!
	assert bvec4a(false, true, false, true).to_u32_array() == [u32(0), u32_max, 0, u32_max]!
	assert bvec4a(true, false, true, false).to_u32_array() == [u32_max, 0, u32_max, 0]!
	assert bvec4a(true, true, true, true).to_u32_array() == [u32_max, u32_max, u32_max, u32_max]!
}

// tests/vec4.rs:91
fn test_bvec4a_mask_into_array_bool() {
	assert bvec4a(false, false, false, false).to_array() == [false, false, false, false]!
	assert bvec4a(false, false, true, true).to_array() == [false, false, true, true]!
	assert bvec4a(true, true, false, false).to_array() == [true, true, false, false]!
	assert bvec4a(false, true, false, true).to_array() == [false, true, false, true]!
	assert bvec4a(true, false, true, false).to_array() == [true, false, true, false]!
	assert bvec4a(true, true, true, true).to_array() == [true, true, true, true]!
}

// tests/vec4.rs:118
fn test_bvec4a_mask_splat() {
	assert bvec4a_splat(false) == bvec4a(false, false, false, false)
	assert bvec4a_splat(true) == bvec4a(true, true, true, true)
}

// tests/vec4.rs:123
fn test_bvec4a_mask_bitmask() {
	assert bvec4a(false, false, false, false).bitmask() == 0b0000
	assert bvec4a(false, false, true, true).bitmask() == 0b1100
	assert bvec4a(true, true, false, false).bitmask() == 0b0011
	assert bvec4a(false, true, false, true).bitmask() == 0b1010
	assert bvec4a(true, false, true, false).bitmask() == 0b0101
	assert bvec4a(true, true, true, true).bitmask() == 0b1111
}

// tests/vec4.rs:132
fn test_bvec4a_mask_any() {
	assert bvec4a(false, false, false, false).any() == false
	assert bvec4a(true, false, false, false).any() == true
	assert bvec4a(false, true, false, false).any() == true
	assert bvec4a(false, false, true, false).any() == true
	assert bvec4a(false, false, false, true).any() == true
}

// tests/vec4.rs:140
fn test_bvec4a_mask_all() {
	assert bvec4a(true, true, true, true).all() == true
	assert bvec4a(false, true, true, true).all() == false
	assert bvec4a(true, false, true, true).all() == false
	assert bvec4a(true, true, false, true).all() == false
	assert bvec4a(true, true, true, false).all() == false
}

// tests/vec4.rs:148
fn test_bvec4a_mask_and() {
	assert bvec4a(false, false, false, false).bitand(bvec4a(false, false, false, false)).bitmask() == 0b0000
	assert bvec4a(true, true, true, true).bitand(bvec4a(true, true, true, true)).bitmask() == 0b1111
	assert bvec4a(true, false, true, false).bitand(bvec4a(false, true, false, true)).bitmask() == 0b0000
	assert bvec4a(true, false, true, true).bitand(bvec4a(true, true, true, false)).bitmask() == 0b0101
	mut mask := bvec4a(true, true, false, false)
	mask = mask.bitand(bvec4a(true, false, true, false))
	assert mask.bitmask() == 0b0001
}

// tests/vec4.rs:241
fn test_bvec4a_mask_or() {
	assert bvec4a(false, false, false, false).bitor(bvec4a(false, false, false, false)).bitmask() == 0b0000
	assert bvec4a(true, true, true, true).bitor(bvec4a(true, true, true, true)).bitmask() == 0b1111
	assert bvec4a(true, false, true, false).bitor(bvec4a(false, true, false, true)).bitmask() == 0b1111
	assert bvec4a(true, false, true, false).bitor(bvec4a(true, false, true, false)).bitmask() == 0b0101
	mut mask := bvec4a(true, true, false, false)
	mask = mask.bitor(bvec4a(true, false, true, false))
	assert mask.bitmask() == 0b0111
}

// tests/vec4.rs:334
fn test_bvec4a_mask_xor() {
	assert bvec4a(false, false, false, false).bitxor(bvec4a(false, false, false, false)).bitmask() == 0b0000
	assert bvec4a(true, true, true, true).bitxor(bvec4a(true, true, true, true)).bitmask() == 0b0000
	assert bvec4a(true, false, true, false).bitxor(bvec4a(false, true, false, true)).bitmask() == 0b1111
	assert bvec4a(true, false, true, false).bitxor(bvec4a(true, false, true, false)).bitmask() == 0b0000
	mut mask := bvec4a(true, true, false, false)
	mask = mask.bitxor(bvec4a(true, false, true, false))
	assert mask.bitmask() == 0b0110
}

// tests/vec4.rs:427
fn test_bvec4a_mask_not() {
	assert bvec4a(false, false, false, false).not().bitmask() == 0b1111
	assert bvec4a(true, true, true, true).not().bitmask() == 0b0000
	assert bvec4a(true, false, true, false).not().bitmask() == 0b1010
	assert bvec4a(false, true, false, true).not().bitmask() == 0b0101
}

// tests/vec4.rs:439 (Display only)
fn test_bvec4a_mask_fmt() {
	assert bvec4a(true, false, true, false).str() == '[true, false, true, false]'
}

// tests/vec4.rs:449
fn test_bvec4a_mask_eq() {
	a := bvec4a(true, false, true, false)
	b := bvec4a(true, false, true, false)
	c := bvec4a(false, true, true, false)
	assert a == b
	assert b == a
	assert a != c
	assert b != c
}

// tests/vec4.rs:460
fn test_bvec4a_mask_test() {
	a := bvec4a(true, false, true, false)
	assert a.test(0) == true
	assert a.test(1) == false
	assert a.test(2) == true
	assert a.test(3) == false
	b := bvec4a(false, true, false, true)
	assert b.test(0) == false
	assert b.test(1) == true
	assert b.test(2) == false
	assert b.test(3) == true
}

// tests/vec4.rs:476
fn test_bvec4a_mask_set() {
	mut a := bvec4a(false, true, false, true)
	a.set(0, true)
	assert a.test(0) == true
	a.set(1, false)
	assert a.test(1) == false
	a.set(2, true)
	assert a.test(2) == true
	a.set(3, false)
	assert a.test(3) == false
	mut b := bvec4a(true, false, true, false)
	b.set(0, false)
	assert b.test(0) == false
	b.set(1, true)
	assert b.test(1) == true
	b.set(2, false)
	assert b.test(2) == false
	b.set(3, true)
	assert b.test(3) == true
}

// tests/vec4.rs:2213
fn test_bvec4a_mask_align() {
	assert sizeof(BVec4A) == 16
	assert __offsetof(AlignProbeB4A, v) == 16
}

// --- mod vec4 (tests/vec4.rs:2234) ------------------------------------------------

// tests/vec4.rs:2238 test_align (glam's SIMD layout: 16 bytes, 16-byte aligned)
fn test_vec4_align() {
	assert sizeof(Vec4) == 16
	assert __offsetof(Vec4, x) == 0
	assert __offsetof(Vec4, y) == 4
	assert __offsetof(Vec4, z) == 8
	assert __offsetof(Vec4, w) == 12
	assert __offsetof(AlignProbeV4, v) == 16
}

// tests/vec4.rs test_as: the f32 and f64 / i32 / u32 rows (impl_as_from_vec,
// impl_as_from_dvec, impl_as_from_ivec, impl_as_from_uvec)
fn test_vec4_as() {
	assert dvec4(-1, -2, -3, -4) == vec4(-1, -2, -3, -4).as_dvec4()
	assert ivec4(-1, -2, -3, -4) == vec4(-1, -2, -3, -4).as_ivec4()
	assert uvec4(1, 2, 3, 4) == vec4(1, 2, 3, 4).as_uvec4()
	assert vec4(-1, -2, -3, -4) == dvec4(-1, -2, -3, -4).as_vec4()
	assert vec4(-1, -2, -3, -4) == ivec4(-1, -2, -3, -4).as_vec4()
	assert vec4(1, 2, 3, 4) == uvec4(1, 2, 3, 4).as_vec4()
	assert vec4(1, 2, 3, 4) == Vec4T[f32]{1, 2, 3, 4}.as_vec4()
	assert vec4(1, 2, 3, 4).to_vec4t() == Vec4T[f32]{1, 2, 3, 4}
	// Rust's `as` saturates; NaN becomes 0
	assert vec4(-1, 5e9, f32_nan, 2.9).as_uvec4() == uvec4(0, u32_max, 0, 2)
	// glam's From<BVec4> / From<BVec4A> for Vec4
	assert bvec4(true, false, true, false).as_vec4() == vec4(1, 0, 1, 0)
	assert bvec4a(true, false, true, false).as_vec4() == vec4(1, 0, 1, 0)
}

// tests/vec4.rs test_vec3a: `Vec4::from((Vec3A, f32))` is `Vec3A.extend`
fn test_vec4_vec3a() {
	assert vec4(1, 2, 3, 4) == vec3a(1, 2, 3).extend(4)
	assert vec4(1, 2, 3, 4).truncate() == vec3(1, 2, 3)
	assert vec3a_from_vec4(vec4(1, 2, 3, 4)) == vec3a(1, 2, 3)
	assert vec4(2, 4, 6, 2).project() == vec3(1, 2, 3)
	assert vec3_from_homogeneous(vec4(2, 4, 6, 2)) == vec3(1, 2, 3)
	assert vec3a_from_homogeneous(vec4(2, 4, 6, 2)) == vec3a(1, 2, 3)
	assert vec3a(1, 2, 3).to_homogeneous() == vec4(1, 2, 3, 1)
}

fn approx4s(a Vec4, b Vec4, eps f32) bool {
	return a.abs_diff_eq(b, eps)
}

// --- impl_vec4_float_tests for Vec4 (generated from vec4_test.v) --------------------

// tests/vec4.rs:534
fn check4s_const() {
	v0 := vec4_splat(f32(1))
	v1 := vec4(f32(1), f32(2), f32(3), f32(4))
	assert v0.to_array() == [f32(1), f32(1), f32(1), f32(1)]!
	assert v1.to_array() == [f32(1), f32(2), f32(3), f32(4)]!
}

// tests/vec4.rs:554
fn check4s_new() {
	v := vec4(f32(1), f32(2), f32(3), f32(4))
	assert v.x == f32(1)
	assert v.y == f32(2)
	assert v.z == f32(3)
	assert v.w == f32(4)
	a := [f32(1), f32(2), f32(3), f32(4)]!
	assert v.to_array() == a
	// From<(Vec3, w)> and From<(Vec2, z, w)> as `extend` (tests/vec4.rs:626)
	assert v == Vec3{f32(1), f32(2), f32(3)}.extend(f32(4)).as_vec4()
	assert v == Vec2{f32(1), f32(2)}.extend(f32(3)).extend(f32(4)).as_vec4()
	assert v.truncate().extend(v.w).as_vec4() == v
}

// tests/vec4.rs:670 test_zero, :676 test_splat, :681 test_map, :687 test_with
fn check4s_zero_splat_map_with() {
	assert Vec4{} == vec4(f32(0), f32(0), f32(0), f32(0))
	assert vec4_splat(f32(1)) == vec4(f32(1), f32(1), f32(1), f32(1))
	v := vec4(f32(1), f32(2), f32(3), f32(4))
	assert v.map(fn (n f32) f32 {
		return n + f32(3)
	}) == v + vec4_splat(f32(3))
	assert v.map(fn (_ f32) f32 {
		return f32(0)
	}) == Vec4{}
	assert vec4(f32(1), f32(0), f32(0), f32(0)) == Vec4{}.with_x(f32(1))
	assert vec4(f32(0), f32(1), f32(0), f32(0)) == Vec4{}.with_y(f32(1))
	assert vec4(f32(0), f32(0), f32(1), f32(0)) == Vec4{}.with_z(f32(1))
	assert vec4(f32(0), f32(0), f32(0), f32(1)) == Vec4{}.with_w(f32(1))
}

// tests/vec4.rs:694
fn check4s_accessors() {
	mut a := Vec4{}
	a.x = f32(1)
	a.y = f32(2)
	a.z = f32(3)
	a.w = f32(4)
	assert a == vec4(f32(1), f32(2), f32(3), f32(4))
	mut b := Vec4{}
	b.set(0, f32(1))
	b.set(1, f32(2))
	b.set(2, f32(3))
	b.set(3, f32(4))
	assert b.get(0) == f32(1)
	assert b.get(1) == f32(2)
	assert b.get(2) == f32(3)
	assert b.get(3) == f32(4)
	assert b == vec4(f32(1), f32(2), f32(3), f32(4))
}

// tests/vec4.rs:718 test_dot_unsigned, :735 test_length_squared_unsigned
fn check4s_dot_length_unsigned() {
	x := vec4(f32(1), f32(0), f32(0), f32(0))
	y := vec4(f32(0), f32(1), f32(0), f32(0))
	z := vec4(f32(0), f32(0), f32(1), f32(0))
	w := vec4(f32(0), f32(0), f32(0), f32(1))
	assert x.dot(x) == f32(1)
	assert x.dot(y) == f32(0)
	assert y.dot(z) == f32(0)
	assert z.dot(w) == f32(0)
	assert vec4(f32(0), f32(5), f32(3), f32(6)).dot_into_vec(vec4(f32(7), f32(2), f32(4), f32(1))) == vec4_splat(f32(28))
	assert x.mul_scalar(f32(2)).length_squared() == f32(4)
	assert z.mul_scalar(f32(4)).length_squared() == f32(16)
	assert w.mul_scalar(f32(8)).length_squared() == f32(64)
	assert vec4(f32(2), f32(3), f32(4), f32(5)).length_squared() == f32(2 * 2 + 3 * 3 + 4 * 4 + 5 * 5)
}

// tests/vec4.rs:748
fn check4s_ops() {
	a := vec4(f32(2), f32(4), f32(8), f32(10))
	assert a + a == vec4(f32(4), f32(8), f32(16), f32(20))
	assert vec4_splat(f32(0)) + a == vec4(f32(2), f32(4), f32(8), f32(10))
	assert a - a == vec4(f32(0), f32(0), f32(0), f32(0))
	assert vec4_splat(f32(10)) - a == vec4(f32(8), f32(6), f32(2), f32(0))
	assert a * a == vec4(f32(4), f32(16), f32(64), f32(100))
	assert a.mul_scalar(f32(2)) == vec4(f32(4), f32(8), f32(16), f32(20))
	assert vec4_splat(f32(2)) * a == vec4(f32(4), f32(8), f32(16), f32(20))
	assert a / a == vec4(f32(1), f32(1), f32(1), f32(1))
	assert a.div_scalar(f32(2)) == vec4(f32(1), f32(2), f32(4), f32(5))
	// glam's `1.6 as $t` is 16 / 10 in the vector's own arithmetic
	assert vec4_splat(f32(16)) / a == vec4(f32(8), f32(4), f32(2), f32(16) / f32(10))
	assert a % a == vec4(f32(0), f32(0), f32(0), f32(0))
	assert a % a.sub_scalar(f32(1)) == vec4(f32(0), f32(1), f32(1), f32(1))
	assert a.rem_scalar(f32(1)) == vec4(f32(0), f32(0), f32(0), f32(0))
	assert a.rem_scalar(f32(3)) == vec4(f32(2), f32(1), f32(2), f32(1))
	assert vec4_splat(f32(17)) % a == vec4(f32(1), f32(1), f32(1), f32(7))
	assert a.rem_scalar(f32(8)) == vec4(f32(2), f32(4), f32(0), f32(2))
}

// tests/vec4.rs:824
fn check4s_assign_ops() {
	a := vec4(f32(1), f32(2), f32(3), f32(4))
	mut b := a
	b = b.add_scalar(f32(2))
	assert b == vec4(f32(3), f32(4), f32(5), f32(6))
	b = b.sub_scalar(f32(2))
	assert b == vec4(f32(1), f32(2), f32(3), f32(4))
	b = b.mul_scalar(f32(2))
	assert b == vec4(f32(2), f32(4), f32(6), f32(8))
	b = b.div_scalar(f32(2))
	assert b == vec4(f32(1), f32(2), f32(3), f32(4))
	b = b.rem_scalar(f32(2))
	assert b == vec4(f32(1), f32(0), f32(1), f32(0))
	b = a
	b += a
	assert b == vec4(f32(2), f32(4), f32(6), f32(8))
	b -= a
	assert b == vec4(f32(1), f32(2), f32(3), f32(4))
	b *= a
	assert b == vec4(f32(1), f32(4), f32(9), f32(16))
	b /= a
	assert b == vec4(f32(1), f32(2), f32(3), f32(4))
	b = b.mul_scalar(f32(2))
	assert b == vec4(f32(2), f32(4), f32(6), f32(8))
	b = b.div_scalar(f32(2))
	assert b == vec4(f32(1), f32(2), f32(3), f32(4))
	b = b % b.add_scalar(f32(1))
	assert b == vec4(f32(1), f32(2), f32(3), f32(4))
	b = b % b
	assert b == vec4(f32(0), f32(0), f32(0), f32(0))
}

// tests/vec4.rs:899 test_min_max, :908 test_min_position_max_position,
// :989 test_sum_product
fn check4s_min_max_and_positions() {
	a := vec4(f32(4), f32(6), f32(2), f32(8))
	b := vec4(f32(5), f32(3), f32(7), f32(1))
	assert a.min(b) == vec4(f32(4), f32(3), f32(2), f32(1))
	assert b.min(a) == vec4(f32(4), f32(3), f32(2), f32(1))
	assert a.max(b) == vec4(f32(5), f32(6), f32(7), f32(8))
	assert b.max(a) == vec4(f32(5), f32(6), f32(7), f32(8))
	p := vec4(f32(1), f32(2), f32(3), f32(4))
	q := vec4(f32(1), f32(1), f32(1), f32(1))
	r := vec4(f32(4), f32(3), f32(2), f32(1))
	s := vec4(f32(1), f32(2), f32(0), f32(1))
	t := vec4(f32(1), f32(0), f32(2), f32(1))
	assert p.min_position() == 0
	assert q.min_position() == 0
	assert r.min_position() == 3
	assert s.min_position() == 2
	assert t.min_position() == 1
	assert p.max_position() == 3
	assert q.max_position() == 0
	assert r.max_position() == 0
	assert s.max_position() == 1
	assert t.max_position() == 2
	d := vec4(f32(2), f32(3), f32(4), f32(5))
	assert d.element_sum() == f32(14)
	assert d.element_product() == f32(120)
}

// tests/vec4.rs:926 test_clamp, :942 test_hmin_hmax
fn check4s_clamp_hmin_hmax() {
	min := vec4(f32(1), f32(1), f32(3), f32(3))
	max := vec4(f32(6), f32(6), f32(8), f32(8))
	assert vec4(f32(0), f32(0), f32(0), f32(0)).clamp(min, max) == vec4(f32(1), f32(1), f32(3), f32(3))
	assert vec4(f32(2), f32(2), f32(2), f32(2)).clamp(min, max) == vec4(f32(2), f32(2), f32(3), f32(3))
	assert vec4(f32(4), f32(4), f32(5), f32(5)).clamp(min, max) == vec4(f32(4), f32(4), f32(5), f32(5))
	assert vec4(f32(6), f32(6), f32(6), f32(6)).clamp(min, max) == vec4(f32(6), f32(6), f32(6), f32(6))
	assert vec4(f32(7), f32(7), f32(7), f32(7)).clamp(min, max) == vec4(f32(6), f32(6), f32(7), f32(7))
	assert vec4(f32(9), f32(9), f32(9), f32(9)).clamp(min, max) == vec4(f32(6), f32(6), f32(8), f32(8))
	assert vec4(f32(1), f32(2), f32(3), f32(4)).min_element() == f32(1)
	assert vec4(f32(4), f32(1), f32(2), f32(3)).min_element() == f32(1)
	assert vec4(f32(3), f32(4), f32(1), f32(2)).min_element() == f32(1)
	assert vec4(f32(2), f32(3), f32(4), f32(1)).min_element() == f32(1)
	assert vec4(f32(1), f32(2), f32(3), f32(4)).max_element() == f32(4)
	assert vec4(f32(4), f32(1), f32(2), f32(3)).max_element() == f32(4)
	assert vec4(f32(3), f32(4), f32(1), f32(2)).max_element() == f32(4)
	assert vec4(f32(2), f32(3), f32(4), f32(1)).max_element() == f32(4)
	assert vec4(f32(1), f32(2), f32(3), f32(4)).truncate().max_element() == f32(3)
	assert vec4(f32(4), f32(3), f32(2), f32(1)).truncate().min_element() == f32(2)
}

// tests/vec4.rs:995 test_eq, :1005 test_cmp
fn check4s_eq_cmp() {
	a := vec4(f32(1), f32(1), f32(1), f32(1))
	b := vec4(f32(1), f32(2), f32(3), f32(4))
	assert a.cmpeq(a).all()
	assert b.cmpeq(b).all()
	assert a.cmpne(b).any()
	assert b.cmpne(a).any()
	assert b.cmpeq(a).any()
	assert !BVec4A{}.any()
	assert !BVec4A{}.all()
	assert BVec4A{}.bitmask() == 0x0
	p := vec4(f32(1), f32(1), f32(1), f32(1))
	q := vec4(f32(2), f32(2), f32(2), f32(2))
	c := vec4(f32(1), f32(1), f32(2), f32(2))
	d := vec4(f32(2), f32(1), f32(1), f32(2))
	assert p.cmplt(p).bitmask() == 0x0
	assert p.cmplt(q).bitmask() == 0xf
	assert p.cmplt(c).bitmask() == 0xc
	assert c.cmple(p).bitmask() == 0x3
	assert p.cmplt(d).bitmask() == 0x9
	assert p.cmplt(q).all()
	assert p.cmplt(c).any()
	assert p.cmple(q).all()
	assert p.cmple(p).all()
	assert q.cmpgt(p).all()
	assert q.cmpge(p).all()
	assert q.cmpge(q).all()
	assert !p.cmpge(c).all()
	assert c.cmple(c).all()
	assert c.cmpge(c).all()
	assert p.cmpeq(p).all()
	assert !p.cmpeq(q).all()
	assert p.cmpeq(c).any()
	assert !p.cmpne(p).all()
	assert p.cmpne(q).all()
	assert p.cmpne(c).any()
	assert p == p
}

// tests/vec4.rs:1037 test_select, :1058 test_slice, :1071 test_to_from_slice,
// :1083 test_sum, :1089 test_product
fn check4s_select_slice_sum() {
	a := vec4(f32(1), f32(2), f32(3), f32(4))
	b := vec4(f32(5), f32(6), f32(7), f32(8))
	assert vec4_select(bvec4a(true, true, true, true), a, b) == vec4(f32(1), f32(2), f32(3), f32(4))
	assert vec4_select(bvec4a(true, false, true, false), a, b) == vec4(f32(1), f32(6), f32(3), f32(8))
	assert vec4_select(bvec4a(false, true, false, true), a, b) == vec4(f32(5), f32(2), f32(7), f32(4))
	assert vec4_select(bvec4a(false, false, false, false), a, b) == vec4(f32(5), f32(6), f32(7), f32(8))
	arr := [f32(1), f32(2), f32(3), f32(4)]
	assert vec4_from_slice(arr) == a
	mut d := []f32{len: 4}
	a.write_to_slice(mut d)
	assert d == arr
	mut s := []f32{len: 4}
	a.write_to_slice(mut s)
	assert vec4_from_slice(s) == a
	mut big := []f32{len: 17}
	a.write_to_slice(mut big)
	assert vec4_from_slice(big[..4]) == a
	assert big[4..] == []f32{len: 13}
	one := vec4_splat(f32(1))
	assert vec4_sum([one, one]) == one + one
	two := vec4_splat(f32(2))
	assert vec4_product([two, two]) == two * two
}

// Swizzles Bevy uses (spec §3.2) and `truncate`; glam's generated
// tests/swizzles_*.rs exercise the full set.
fn check4s_swizzles() {
	a := vec4(f32(1), f32(2), f32(3), f32(4))
	assert a.xy() == Vec2{f32(1), f32(2)}
	assert a.xz() == Vec2{f32(1), f32(3)}
	assert a.xw() == Vec2{f32(1), f32(4)}
	assert a.yx() == Vec2{f32(2), f32(1)}
	assert a.yz() == Vec2{f32(2), f32(3)}
	assert a.zy() == Vec2{f32(3), f32(2)}
	assert a.zw() == Vec2{f32(3), f32(4)}
	assert a.xyz() == Vec3{f32(1), f32(2), f32(3)}
	assert a.xzy() == Vec3{f32(1), f32(3), f32(2)}
	assert a.yzx() == Vec3{f32(2), f32(3), f32(1)}
	assert a.zxy() == Vec3{f32(3), f32(1), f32(2)}
	assert a.truncate() == a.xyz()
}

fn check4s_signed() {
	one := vec4_splat(f32(1))
	zero := Vec4{}
	// test_neg (tests/vec4.rs:1101)
	assert vec4(f32(1), f32(2), f32(3), f32(4)).neg() == vec4(f32(-1), f32(-2), f32(-3), f32(-4))
	// test_is_negative_bitmask (:1119)
	assert zero.is_negative_bitmask() == 0b0000
	assert one.is_negative_bitmask() == 0b0000
	assert one.neg().is_negative_bitmask() == 0b1111
	assert vec4(f32(-1), f32(2), f32(3), f32(-4)).is_negative_bitmask() == 0b1001
	assert vec4(f32(1), f32(5), f32(-3), f32(7)).is_negative_bitmask() == 0b0100
	assert vec4(f32(3), f32(-4), f32(1), f32(6)).is_negative_bitmask() == 0b0010
	assert vec4(f32(2), f32(-6), f32(5), f32(-3)).is_negative_bitmask() == 0b1010
	// test_is_negative_mask (:1141)
	assert zero.is_negative_mask() == bvec4a(false, false, false, false)
	assert one.is_negative_mask() == bvec4a(false, false, false, false)
	assert one.neg().is_negative_mask() == bvec4a(true, true, true, true)
	assert vec4(f32(-1), f32(2), f32(3), f32(-4)).is_negative_mask() == bvec4a(true, false, false, true)
	assert vec4(f32(1), f32(5), f32(-3), f32(7)).is_negative_mask() == bvec4a(false, false, true, false)
	assert vec4(f32(3), f32(-4), f32(1), f32(6)).is_negative_mask() == bvec4a(false, true, false, false)
	assert vec4(f32(2), f32(-6), f32(5), f32(-3)).is_negative_mask() == bvec4a(false, true, false, true)
	// test_abs (:1172)
	assert zero.abs() == zero
	assert one.abs() == one
	assert one.neg().abs() == one
	// test_dot_signed (:1178)
	x := vec4(f32(1), f32(0), f32(0), f32(0))
	y := vec4(f32(0), f32(1), f32(0), f32(0))
	z := vec4(f32(0), f32(0), f32(1), f32(0))
	w := vec4(f32(0), f32(0), f32(0), f32(1))
	assert x.dot(x) == f32(1)
	assert x.dot(y) == f32(0)
	assert x.dot(z.neg()) == f32(0)
	assert w.dot(w.neg()) == f32(-1)
	// test_length_squared_signed (:1189)
	assert x.mul_scalar(f32(2)).length_squared() == f32(4)
	assert y.mul_scalar(f32(-3)).length_squared() == f32(9)
	assert z.mul_scalar(f32(4)).length_squared() == f32(16)
	assert w.mul_scalar(f32(8)).length_squared() == f32(64)
	assert vec4(f32(2), f32(3), f32(4), f32(5)).length_squared() == f32(2 * 2 + 3 * 3 + 4 * 4 + 5 * 5)
	assert x.distance_squared(y) == f32(2)
	assert x.mul_scalar(f32(2)).distance_squared(z.mul_scalar(f32(-3))) == f32(13)
	// test_div_euclid (:1206), test_rem_euclid (:1216)
	two := one + one
	three := two + one
	four := three + one
	assert three.div_euclid(two) == one
	assert three.neg().div_euclid(two) == two.neg()
	assert three.div_euclid(two.neg()) == one.neg()
	assert three.neg().div_euclid(two.neg()) == two
	assert four.rem_euclid(three) == one
	assert four.neg().rem_euclid(three) == two
	assert four.rem_euclid(three.neg()) == one
	assert four.neg().rem_euclid(three.neg()) == two
}

// impl_vec_float_normalize_tests (support/macros.rs), as for vec2 and vec3
fn check4s_normalize() {
	nan := nan_of[f32]()
	inf := inf_of[f32]()
	max := s_max_value[f32]()
	min_positive := min_positive_of[f32]()
	fx := fn (x f32) Vec4 {
		return Vec4{x, f32(0), f32(0), f32(0)}
	}
	y := Vec4{f32(0), f32(1), f32(0), f32(0)}
	assert fx(f32(-42)).normalize() == fx(f32(-1))
	assert fx(s_sqrt(max)).normalize() == fx(f32(1))
	// test_normalize_no_glam_assert
	assert !fx(f32(0)).normalize().is_finite()
	assert !fx(min_positive).normalize().is_finite()
	assert !fx(inf).normalize().is_finite()
	assert !fx(nan).normalize().is_finite()
	// test_try_normalize
	assert (fx(f32(-42)).try_normalize() or { panic('none') }) == fx(f32(-1))
	assert (fx(s_sqrt(max)).try_normalize() or { panic('none') }) == fx(f32(1))
	// An array literal built from a local closure returning a generic struct
	// loses its element type inside a generic function (V bug, pinned in
	// spikes/v_capabilities/compile_test.v), so the list is typed explicitly.
	mut bads := []Vec4{}
	bads << fx(f32(0))
	bads << fx(min_positive)
	bads << fx(inf)
	bads << fx(nan)
	bads << fx(max)
	bads << Vec4{max, max, f32(0), f32(0)}
	for bad in bads {
		assert bad.try_normalize() == none
		// test_normalize_or, test_normalize_or_zero
		assert bad.normalize_or(y) == y
		assert bad.normalize_or_zero() == Vec4{}
		// test_normalize_and_length
		n, l := bad.normalize_and_length()
		assert n == Vec4{f32(1), f32(0), f32(0), f32(0)} && l == f32(0)
	}
	assert fx(f32(-42)).normalize_or(y) == fx(f32(-1))
	assert fx(f32(-42)).normalize_or_zero() == fx(f32(-1))
	n, l := fx(f32(-42)).normalize_and_length()
	assert n == fx(f32(-1)) && l == f32(42)
	n2, l2 := fx(s_sqrt(max)).normalize_and_length()
	assert n2 == fx(f32(1)) && l2 == s_sqrt(max)
}

// tests/vec4.rs:1429 test_nan, :1434 test_funcs, :1471 test_project_reject,
// :1494 test_min_max_nan, :1535 test_min_max_element_nan, :1557
// test_clamp_nan, :1619 test_signum, :1657 test_float_is_negative_bitmask,
// :1684 test_float_is_negative_mask
fn check4s_float_basics() {
	nan := nan_of[f32]()
	inf := inf_of[f32]()
	nanv := vec4_splat(nan)
	assert nanv.is_nan()
	assert !nanv.is_finite()
	// test_funcs
	x := vec4(f32(1), f32(0), f32(0), f32(0))
	y := vec4(f32(0), f32(1), f32(0), f32(0))
	z := vec4(f32(0), f32(0), f32(1), f32(0))
	w := vec4(f32(0), f32(0), f32(0), f32(1))
	assert x.mul_scalar(f32(-2)).length() == f32(2)
	assert y.mul_scalar(f32(3)).length() == f32(3)
	assert z.mul_scalar(f32(-4)).length() == f32(4)
	assert w.mul_scalar(f32(-5)).length() == f32(5)
	assert w.distance(y) == s_sqrt(f32(2))
	assert x.mul_scalar(f32(3)).distance(y.mul_scalar(f32(-4))) == f32(5)
	assert w.mul_scalar(f32(-5)).distance(y.mul_scalar(f32(12))) == f32(13)
	assert x.mul_scalar(f32(2)).normalize() == x
	v1 := vec4(f32(1), f32(2), f32(3), f32(4))
	v2 := vec4(f32(5), f32(6), f32(7), f32(8))
	assert v1.dot(v2) == f32(1 * 5 + 2 * 6 + 3 * 7 + 4 * 8)
	assert vec4_splat(v1.dot(v2)) == v1.dot_into_vec(v2)
	l := s_sqrt(f32(2) * f32(2) + f32(3) * f32(3) + f32(4) * f32(4) + f32(5) * f32(5))
	assert vec4(f32(2), f32(3), f32(4), f32(5)).length() == l
	assert vec4(f32(2), f32(3), f32(4), f32(5)).length_recip() == f32(1) / l
	assert vec4(f32(2), f32(3), f32(4), f32(5)).normalize().is_normalized()
	assert approx4s(vec4(f32(2), f32(3), f32(4), f32(5)).div_scalar(l), vec4(f32(2), f32(3), f32(4),
		f32(5)).normalize(), glam_eps[f32]())
	assert vec4(f32(2), f32(4), f32(8), f32(16)).recip() == vec4(f32(0.5), f32(0.25), f32(0.125), f32(0.0625))
	// test_project_reject
	assert vec4(f32(0), f32(1), f32(0), f32(1)).project_onto(vec4(f32(0), f32(0), f32(0), f32(2))) == w
	assert vec4(f32(0), f32(1), f32(0), f32(1)).reject_from(vec4(f32(0), f32(0), f32(0), f32(2))) == y
	assert vec4(f32(0), f32(1), f32(0), f32(1)).project_onto_normalized(w) == w
	assert vec4(f32(0), f32(1), f32(0), f32(1)).reject_from_normalized(w) == y
	// test_min_max_nan and test_min_max_element_nan: glam's scalar-math rules
	zero := Vec4{}
	assert !nanv.min(zero).is_nan_mask().all()
	assert zero.min(nanv).is_nan_mask().all()
	assert nanv.min(nanv).is_nan_mask().all()
	assert !nanv.max(zero).is_nan_mask().all()
	assert zero.max(nanv).is_nan_mask().all()
	assert nanv.max(nanv).is_nan_mask().all()
	v := vec4(f32(4), f32(3), f32(2), nan)
	assert s_is_nan(v.min_element())
	assert s_is_nan(v.max_element())
	// test_clamp_nan (scalar-math rules)
	one := vec4_splat(f32(1))
	assert nanv.clamp(one.neg(), one) == one.neg()
	assert nanv.clamp(nanv, one) == one
	assert nanv.clamp(one.neg(), nanv).is_nan_mask().all()
	// test_signum
	assert zero.signum() == one
	assert zero.neg().signum() == one.neg()
	assert one.signum() == one
	assert one.neg().signum() == one.neg()
	assert vec4_splat(inf).signum() == one
	assert vec4_splat(-inf).signum() == one.neg()
	assert nanv.signum().is_nan_mask().all()
	// test_float_is_negative_bitmask, test_float_is_negative_mask
	assert zero.is_negative_bitmask() == 0b0000
	assert zero.neg().is_negative_bitmask() == 0b1111
	assert one.is_negative_bitmask() == 0b0000
	assert one.neg().is_negative_bitmask() == 0b1111
	assert vec4(f32(-1), f32(2), f32(3), f32(-4)).is_negative_bitmask() == 0b1001
	assert vec4(f32(8), f32(3), f32(1), f32(-0.0)).is_negative_bitmask() == 0b1000
	assert vec4(f32(1), f32(5), f32(-3), f32(7)).is_negative_bitmask() == 0b0100
	assert vec4(f32(3), f32(-4), f32(1), f32(6)).is_negative_bitmask() == 0b0010
	assert vec4(f32(2), f32(-6), f32(5), f32(-3)).is_negative_bitmask() == 0b1010
	assert zero.is_negative_mask() == bvec4a(false, false, false, false)
	assert zero.neg().is_negative_mask() == bvec4a(true, true, true, true)
	assert vec4(f32(-1), f32(2), f32(3), f32(-4)).is_negative_mask() == bvec4a(true, false, false, true)
	assert vec4(f32(8), f32(3), f32(1), f32(-0.0)).is_negative_mask() == bvec4a(false, false, false, true)
	assert vec4(f32(1), f32(5), f32(-3), f32(7)).is_negative_mask() == bvec4a(false, false, true, false)
	assert vec4(f32(3), f32(-4), f32(1), f32(6)).is_negative_mask() == bvec4a(false, true, false, false)
	assert vec4(f32(2), f32(-6), f32(5), f32(-3)).is_negative_mask() == bvec4a(false, true, false, true)
}

// tests/vec4.rs:1629
fn check4s_copysign() {
	inf := inf_of[f32]()
	zero := Vec4{}
	one := vec4_splat(f32(1))
	assert zero.copysign(zero.neg()) == zero.neg()
	assert zero.neg().copysign(zero.neg()) == zero.neg()
	assert zero.copysign(zero) == zero
	assert zero.neg().copysign(zero) == zero
	assert one.copysign(zero.neg()) == one.neg()
	assert one.neg().copysign(zero.neg()) == one.neg()
	assert one.copysign(zero) == one
	assert one.neg().copysign(zero) == one
	assert zero.copysign(one.neg()) == zero.neg()
	assert zero.neg().copysign(one.neg()) == zero.neg()
	assert zero.copysign(one) == zero
	assert zero.neg().copysign(one) == zero
	assert one.copysign(one.neg()) == one.neg()
	assert one.neg().copysign(one.neg()) == one.neg()
	assert one.copysign(one) == one
	assert one.neg().copysign(one) == one
	assert vec4_splat(inf).copysign(one) == vec4_splat(inf)
	assert vec4_splat(inf).copysign(one.neg()) == vec4_splat(-inf)
	assert vec4_splat(-inf).copysign(one) == vec4_splat(inf)
	assert vec4_splat(-inf).copysign(one.neg()) == vec4_splat(-inf)
	nanv := vec4_splat(nan_of[f32]())
	assert nanv.copysign(one).is_nan_mask().all()
	assert nanv.copysign(one.neg()).is_nan_mask().all()
}

// tests/vec4.rs:1723 test_round, :1747 test_floor, :1763 test_fract_gl, :1775
// test_fract, :1787 test_ceil, :1803 test_trunc
fn check4s_rounding() {
	nan := nan_of[f32]()
	inf := inf_of[f32]()
	assert vec4(f32(1.35), f32(0), f32(0), f32(0)).round().x == f32(1)
	assert vec4(f32(0), f32(1.5), f32(0), f32(0)).round().y == f32(2)
	assert vec4(f32(0), f32(0), f32(-15.5), f32(0)).round().z == f32(-16)
	assert vec4(f32(0), f32(0), f32(0), f32(0)).round().z == f32(0)
	assert vec4(f32(0), f32(21.1), f32(0), f32(0)).round().y == f32(21)
	assert vec4(f32(0), f32(0), f32(0), f32(11.123)).round().w == f32(11)
	assert vec4(f32(0), f32(0), f32(11.501), f32(0)).round().z == f32(12)
	assert vec4(f32(0.5), f32(-0.5), f32(2.5), f32(-2.5)).round() == vec4(f32(1), f32(-1), f32(3), f32(-3))
	assert vec4(f32(3.5), f32(-3.5), f32(4.5), f32(-4.5)).round() == vec4(f32(4), f32(-4), f32(5), f32(-5))
	assert vec4(-inf, inf, f32(1), f32(-1)).round() == vec4(-inf, inf, f32(1), f32(-1))
	assert s_is_nan(vec4(nan, f32(0), f32(0), f32(1)).round().x)
	assert vec4(f32(1.35), f32(1.5), f32(-1.5), f32(1.999)).floor() == vec4(f32(1), f32(1), f32(-2), f32(1))
	assert vec4(inf, -inf, f32(0), f32(0)).floor() == vec4(inf, -inf, f32(0), f32(0))
	assert s_is_nan(vec4(f32(0), nan, f32(0), f32(0)).floor().y)
	assert vec4(f32(-0.0), f32(-2000000.123), f32(10000000.123), f32(1000.9)).floor() == vec4(f32(-0.0),
		f32(-2000001), f32(10000000), f32(1000))
	assert approx4s(vec4(f32(1.35), f32(1.5), f32(-1.5), f32(1.999)).fract_gl(), vec4(f32(0.35), f32(0.5),
		f32(0.5), f32(0.999)), glam_eps[f32]())
	assert approx4s(vec4(f32(-0.0), f32(-200000.123), f32(1000000.123), f32(1000.9)).fract_gl(),
		vec4(f32(0), f32(0.877), f32(0.123), f32(0.9)), f32(0.002))
	assert approx4s(vec4(f32(1.35), f32(1.5), f32(-1.5), f32(1.999)).fract(), vec4(f32(0.35), f32(0.5),
		f32(-0.5), f32(0.999)), glam_eps[f32]())
	assert approx4s(vec4(f32(-0.0), f32(-200000.123), f32(1000000.123), f32(1000.9)).fract(),
		vec4(f32(0), f32(-0.123), f32(0.123), f32(0.9)), f32(0.002))
	assert vec4(f32(1.35), f32(1.5), f32(-1.5), f32(1234.1234)).ceil() == vec4(f32(2), f32(2), f32(-1), f32(1235))
	assert vec4(inf, -inf, f32(0), f32(0)).ceil() == vec4(inf, -inf, f32(0), f32(0))
	assert s_is_nan(vec4(f32(0), f32(0), nan, f32(0)).ceil().z)
	assert vec4(f32(-1234.1234), f32(-2000000.123), f32(1000000.123), f32(1000.9)).ceil() == vec4(f32(-1234),
		f32(-2000000), f32(1000001), f32(1001))
	assert vec4(f32(1.35), f32(1.5), f32(-1.5), f32(1.999)).trunc() == vec4(f32(1), f32(1), f32(-1), f32(1))
	assert vec4(inf, -inf, f32(0), f32(0)).trunc() == vec4(inf, -inf, f32(0), f32(0))
	assert s_is_nan(vec4(f32(0), nan, f32(0), f32(0)).trunc().y)
	assert vec4(f32(-0.0), f32(-2000000.123), f32(10000000.123), f32(1000.9)).trunc() == vec4(f32(-0.0),
		f32(-2000000), f32(10000000), f32(1000))
}

// tests/vec4.rs:1819 test_lerp, :1827 test_lerp_big_difference, :1834
// test_lerp_monotonic, :1878 test_move_towards, :1886 test_midpoint
fn check4s_lerp_move() {
	e := glam_eps[f32]()
	v0 := vec4_splat(f32(-1))
	v1 := vec4_splat(f32(1))
	assert approx4s(v0, v0.lerp(v1, f32(0)), e)
	assert approx4s(v1, v0.lerp(v1, f32(1)), e)
	assert approx4s(Vec4{}, v0.lerp(v1, f32(0.5)), e)
	big := vec4_splat(f32(-1e30))
	sixteen := vec4_splat(f32(16))
	assert approx4s(big, big.lerp(sixteen, f32(0)), e)
	assert approx4s(sixteen, big.lerp(sixteen, f32(1)), e)
	assert approx4s(v0, v0.lerp_monotonic(v1, f32(0)), e)
	assert approx4s(v1, v0.lerp_monotonic(v1, f32(1)), e)
	assert approx4s(Vec4{}, v0.lerp_monotonic(v1, f32(0.5)), e)
	a := vec4_splat(f32(0.1))
	assert a == a.lerp_monotonic(a, f32(0.25))
	b := vec4_splat(f32(0.1000001))
	mut prev := a.lerp_monotonic(b, f32(0))
	for i in 1 .. 101 {
		s := f32(i) / f32(100)
		v := a.lerp_monotonic(b, s)
		assert v.cmpge(prev).all(), 'not monotonic at s = ${s}'
		prev = v
	}
	assert approx4s(vec4_splat(f32(-3)), v0.lerp_monotonic(v1, f32(-1)), e)
	assert approx4s(vec4_splat(f32(3)), v0.lerp_monotonic(v1, f32(2)), e)
	assert Vec4{} == big.lerp_monotonic(sixteen, f32(1))
	max := vec4_splat(s_max_value[f32]())
	assert Vec4{} == max.lerp(max.neg(), f32(0.5))
	overflowed := max.lerp_monotonic(max.neg(), f32(0.5))
	assert !overflowed.is_finite()
	assert !overflowed.is_nan()
	assert max.lerp_monotonic(max.neg(), f32(0)).is_nan()
	assert approx4s(v0, v0.move_towards(v1, f32(0)), e)
	assert approx4s(v1, v0.move_towards(v1, v0.distance(v1)), e)
	assert approx4s(v1, v0.move_towards(v1, v0.distance(v1) + f32(1)), e)
	v2_ := vec4(f32(-1.5), f32(0), f32(1), f32(0.5))
	assert approx4s(Vec4{}, v0.midpoint(v1), e)
	assert approx4s(vec4(f32(-0.25), f32(0.5), f32(1), f32(0.75)), v1.midpoint(v2_), e)
}

// tests/vec4.rs:1894 test_is_finite, :1905 test_powf, :1912-2031
// transcendentals, :2032 test_step, :2046 test_smoothstep, :2057
// test_saturate, :2119 test_mul_add
fn check4s_finite_and_transcendentals() {
	nan := nan_of[f32]()
	inf := inf_of[f32]()
	assert vec4(f32(0), f32(0), f32(0), f32(0)).is_finite()
	assert vec4(f32(-1e-10), f32(1), f32(1e10), f32(42)).is_finite()
	assert !vec4(inf, f32(0), f32(0), f32(0)).is_finite()
	assert !vec4(f32(0), nan, f32(0), f32(0)).is_finite()
	assert !vec4(f32(0), f32(0), -inf, f32(0)).is_finite()
	assert !vec4(f32(0), f32(0), f32(0), nan).is_finite()
	assert !vec4_splat(inf).is_finite()
	assert !vec4_splat(-inf).is_finite()
	assert vec4(f32(-1), f32(2), f32(3), f32(4)).is_finite_mask().all()
	assert vec4(inf, f32(1), nan, f32(2)).is_finite_mask() == bvec4a(false, true, false, true)
	assert vec4(f32(1), nan, f32(2), nan).is_nan_mask() == bvec4a(false, true, false, true)
	assert vec4(f32(2), f32(4), f32(8), f32(16)).powf(f32(2)) == vec4(f32(4), f32(16), f32(64), f32(256))
	a := vec4(f32(1), f32(2), f32(3), f32(4))
	assert approx4s(a.exp(), vec4(s_exp(f32(1)), s_exp(f32(2)), s_exp(f32(3)), s_exp(f32(4))), f32(1e-5))
	assert approx4s(a.exp2(), vec4(s_exp2(f32(1)), s_exp2(f32(2)), s_exp2(f32(3)), s_exp2(f32(4))),
		f32(1e-5))
	assert approx4s(a.ln(), vec4(s_ln(f32(1)), s_ln(f32(2)), s_ln(f32(3)), s_ln(f32(4))), f32(1e-5))
	assert vec4_splat(f32(-1)).ln().is_nan()
	assert Vec4{}.ln() == vec4_splat(-inf)
	assert approx4s(a.log2(), vec4(s_log2(f32(1)), s_log2(f32(2)), s_log2(f32(3)), s_log2(f32(4))),
		f32(1e-5))
	assert vec4_splat(f32(-1)).log2().is_nan()
	assert Vec4{}.log2() == vec4_splat(-inf)
	assert approx4s(a.sqrt(), vec4(s_sqrt(f32(1)), s_sqrt(f32(2)), s_sqrt(f32(3)), s_sqrt(f32(4))),
		f32(1e-5))
	assert vec4_splat(f32(-1)).sqrt().is_nan()
	assert approx4s(a.sin(), vec4(s_sin(f32(1)), s_sin(f32(2)), s_sin(f32(3)), s_sin(f32(4))), f32(1e-5))
	assert approx4s(a.cos(), vec4(s_cos(f32(1)), s_cos(f32(2)), s_cos(f32(3)), s_cos(f32(4))), f32(1e-5))
	sv, cv := a.sin_cos()
	assert approx4s(sv, vec4(s_sin(f32(1)), s_sin(f32(2)), s_sin(f32(3)), s_sin(f32(4))), f32(1e-5))
	assert approx4s(cv, vec4(s_cos(f32(1)), s_cos(f32(2)), s_cos(f32(3)), s_cos(f32(4))), f32(1e-5))
	// test_step: glam compares with FloatExt::step, `value < self ? 0 : 1`.
	assert approx4s(a.step(vec4_splat(f32(2.5))), vec4(f32(1), f32(1), f32(0), f32(0)), f32(1e-5))
	t := vec4(f32(0), f32(0.25), f32(0.75), f32(1))
	assert approx4s(vec4(f32(-2), f32(0), f32(2), f32(4)).smoothstep(vec4_splat(f32(-1)), vec4_splat(f32(3))), t * t * (vec4_splat(f32(3)) - vec4_splat(f32(2)) * t),
		f32(1e-5))
	assert approx4s(a.saturate(), vec4_splat(f32(1)), f32(1e-5))
	assert vec4(f32(1), f32(1), f32(1), f32(1)).mul_add(vec4(f32(0.5), f32(2), f32(-4), f32(0)), vec4_splat(f32(-1))) == vec4(f32(-0.5),
		f32(1), f32(-5), f32(-1))
}

// tests/vec4.rs:2071 test_clamp_length, :2091 test_clamp_length_max, :2105
// test_clamp_length_min, :2134 test_reflect, :2142 test_refract, :2155
// test_homogeneous
fn check4s_clamp_length_reflect_project() {
	e := glam_eps[f32]()
	z := f32(0)
	assert vec4(f32(12), f32(16), z, z).clamp_length(f32(7), f32(10)) == vec4(f32(6), f32(8), z, z)
	assert vec4(f32(2), f32(1), z, z).clamp_length(f32(0.5), f32(5)) == vec4(f32(2), f32(1), z, z)
	assert vec4(f32(0.6), f32(0.8), z, z).clamp_length(f32(10), f32(20)) == vec4(f32(6), f32(8), z, z)
	assert vec4(f32(12), f32(16), z, z).clamp_length_max(f32(10)) == vec4(f32(6), f32(8), z, z)
	assert vec4(f32(2), f32(1), z, z).clamp_length_max(f32(5)) == vec4(f32(2), f32(1), z, z)
	assert vec4(f32(2), f32(1), z, z).clamp_length_min(f32(0.5)) == vec4(f32(2), f32(1), z, z)
	assert vec4(f32(0.6), f32(0.8), z, z).clamp_length_min(f32(10)) == vec4(f32(6), f32(8), z, z)
	// test_reflect
	y := vec4(z, f32(1), z, z)
	assert approx4s(vec4(f32(1), f32(-1), f32(1), f32(1)).reflect(y), vec4_splat(f32(1)), e)
	// test_refract
	incident := vec4_splat(f32(-1)).normalize()
	normal := vec4_splat(f32(1)).normalize()
	assert approx4s(incident.refract(normal, f32(0.5)), incident, e)
	incident2 := vec4(f32(1), f32(-1), z, z).normalize()
	assert approx4s(incident2.refract(y, f32(1.5)), Vec4{}, e)
	// test_homogeneous
	v := vec4(f32(1), f32(2), f32(3), f32(1))
	assert approx4s(v, v.project().to_homogeneous().as_vec4(), e)
	assert vec4(f32(2), f32(4), f32(6), f32(2)).project() == Vec3{f32(1), f32(2), f32(3)}
	assert v.project() == vec3_from_homogeneous(v)
}

fn test_vec4_const() {
	check4s_const()
}

fn test_vec4_new() {
	check4s_new()
}

fn test_vec4_zero_splat_map_with() {
	check4s_zero_splat_map_with()
}

fn test_vec4_accessors() {
	check4s_accessors()
}

fn test_vec4_dot_length_unsigned() {
	check4s_dot_length_unsigned()
}

fn test_vec4_ops() {
	check4s_ops()
}

fn test_vec4_assign_ops() {
	check4s_assign_ops()
}

fn test_vec4_min_max_and_positions() {
	check4s_min_max_and_positions()
}

fn test_vec4_clamp_hmin_hmax() {
	check4s_clamp_hmin_hmax()
}

fn test_vec4_eq_cmp() {
	check4s_eq_cmp()
}

fn test_vec4_select_slice_sum() {
	check4s_select_slice_sum()
}

fn test_vec4_swizzles() {
	check4s_swizzles()
}

fn test_vec4_signed() {
	check4s_signed()
}

fn test_vec4_normalize() {
	check4s_normalize()
}

fn test_vec4_float_basics() {
	check4s_float_basics()
}

fn test_vec4_copysign() {
	check4s_copysign()
}

fn test_vec4_rounding() {
	check4s_rounding()
}

fn test_vec4_lerp_move() {
	check4s_lerp_move()
}

fn test_vec4_finite_and_transcendentals() {
	check4s_finite_and_transcendentals()
}

fn test_vec4_clamp_length_reflect_project() {
	check4s_clamp_length_reflect_project()
}

// --- helpers (copied from vec4_test.v; V compiles each _test.v on its own) ---

fn nan_of[T]() T {
	$if T is f32 {
		return f32_nan
	} $else {
		return f64_nan
	}
}

fn inf_of[T]() T {
	$if T is f32 {
		return f32_infinity
	} $else {
		return f64_infinity
	}
}

fn min_positive_of[T]() T {
	$if T is f32 {
		return f32_min_positive
	} $else {
		return f64_min_positive
	}
}

// glam's `assert_approx_eq!` defaults to `f32::EPSILON` for every float type
// (support/macros.rs:35).
fn glam_eps[T]() T {
	return T(f32_epsilon)
}

fn libm_bits(x f32) u32 {
	return libm.f32_to_bits(x)
}
