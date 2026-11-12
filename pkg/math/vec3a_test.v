// Ports of glam 0.33.12's tests/vec3.rs for the SIMD-layout Vec3A and BVec3A:
// `mod bvec3a` (:2219, `impl_bvec3_tests!(BVec3A, bvec3a)`) and `mod vec3a`
// (:2301: test_align, test_mask_align16, test_min_max_from_vec4, test_to_vec3
// and `impl_vec3_float_tests!(f32, vec3a, Vec3A, BVec3A, Quat)`). The macro's
// helpers are vec3_test.v's generic `check_*[T]` rewritten for Vec3A by script
// (Vec3T[T] -> Vec3A, BVec3 -> BVec3A, T -> f32; README, T4a), with the same
// values and line citations. Not ported: as for vec3_test.v, plus glam's
// `test_m128` (SSE2 interop).
module math

import volery.pkg.math.libm

// A u8 before the field: the field's offset is its alignment.
struct AlignProbe3A {
	b u8
	v Vec3A
}

struct AlignProbeB3A {
	b u8
	v BVec3A
}

// --- impl_bvec3_tests for BVec3A (tests/vec3.rs:2219 `mod bvec3a`, macro at :6) ------------------------------------------

// tests/vec3.rs:8
fn test_bvec3a_mask_new() {
	// BVec3A::new is bvec3a; the lanes are all-ones or zero (glam's MASK).
	t := u32(0xffff_ffff)
	assert BVec3A{0, 0, 0} == bvec3a(false, false, false)
	assert BVec3A{t, 0, 0} == bvec3a(true, false, false)
	assert BVec3A{0, t, t} == bvec3a(false, true, true)
	assert BVec3A{0, t, 0} == bvec3a(false, true, false)
	assert BVec3A{t, 0, t} == bvec3a(true, false, true)
	assert BVec3A{t, t, t} == bvec3a(true, true, true)
	assert BVec3A{} == bvec3a_false
}

// tests/vec3.rs:22
fn test_bvec3a_mask_from_array_bool() {
	assert bvec3a(false, false, false) == bvec3a_from_array([false, false, false]!)
	assert bvec3a(true, false, false) == bvec3a_from_array([true, false, false]!)
	assert bvec3a(false, true, true) == bvec3a_from_array([false, true, true]!)
	assert bvec3a(false, true, false) == bvec3a_from_array([false, true, false]!)
	assert bvec3a(true, false, true) == bvec3a_from_array([true, false, true]!)
	assert bvec3a(true, true, true) == bvec3a_from_array([true, true, true]!)
}

// tests/vec3.rs:49
fn test_bvec3a_mask_into_array_u32() {
	assert bvec3a(false, false, false).to_u32_array() == [u32(0), 0, 0]!
	assert bvec3a(true, false, false).to_u32_array() == [u32_max, 0, 0]!
	assert bvec3a(false, true, true).to_u32_array() == [u32(0), u32_max, u32_max]!
	assert bvec3a(false, true, false).to_u32_array() == [u32(0), u32_max, 0]!
	assert bvec3a(true, false, true).to_u32_array() == [u32_max, 0, u32_max]!
	assert bvec3a(true, true, true).to_u32_array() == [u32_max, u32_max, u32_max]!
}

// tests/vec3.rs:76
fn test_bvec3a_mask_into_array_bool() {
	assert bvec3a(false, false, false).to_array() == [false, false, false]!
	assert bvec3a(true, false, false).to_array() == [true, false, false]!
	assert bvec3a(false, true, true).to_array() == [false, true, true]!
	assert bvec3a(false, true, false).to_array() == [false, true, false]!
	assert bvec3a(true, false, true).to_array() == [true, false, true]!
	assert bvec3a(true, true, true).to_array() == [true, true, true]!
}

// tests/vec3.rs:103
fn test_bvec3a_mask_splat() {
	assert bvec3a_splat(false) == bvec3a(false, false, false)
	assert bvec3a_splat(true) == bvec3a(true, true, true)
}

// tests/vec3.rs:108
fn test_bvec3a_mask_bitmask() {
	assert bvec3a(false, false, false).bitmask() == 0b000
	assert bvec3a(true, false, false).bitmask() == 0b001
	assert bvec3a(false, true, true).bitmask() == 0b110
	assert bvec3a(false, true, false).bitmask() == 0b010
	assert bvec3a(true, false, true).bitmask() == 0b101
	assert bvec3a(true, true, true).bitmask() == 0b111
}

// tests/vec3.rs:117
fn test_bvec3a_mask_any() {
	assert bvec3a(false, false, false).any() == false
	assert bvec3a(true, false, false).any() == true
	assert bvec3a(false, true, false).any() == true
	assert bvec3a(false, false, true).any() == true
}

// tests/vec3.rs:124
fn test_bvec3a_mask_all() {
	assert bvec3a(true, true, true).all() == true
	assert bvec3a(false, true, true).all() == false
	assert bvec3a(true, false, true).all() == false
	assert bvec3a(true, true, false).all() == false
}

// tests/vec3.rs:131
fn test_bvec3a_mask_and() {
	assert bvec3a(false, false, false).bitand(bvec3a(false, false, false)).bitmask() == 0b000
	assert bvec3a(true, true, true).bitand(bvec3a(true, true, true)).bitmask() == 0b111
	assert bvec3a(true, false, true).bitand(bvec3a(false, true, false)).bitmask() == 0b000
	assert bvec3a(true, false, true).bitand(bvec3a(true, true, true)).bitmask() == 0b101
	mut mask := bvec3a(true, true, false)
	mask = mask.bitand(bvec3a(true, false, false))
	assert mask.bitmask() == 0b001
}

// tests/vec3.rs:209
fn test_bvec3a_mask_or() {
	assert bvec3a(false, false, false).bitor(bvec3a(false, false, false)).bitmask() == 0b000
	assert bvec3a(true, true, true).bitor(bvec3a(true, true, true)).bitmask() == 0b111
	assert bvec3a(true, false, true).bitor(bvec3a(false, true, false)).bitmask() == 0b111
	assert bvec3a(true, false, true).bitor(bvec3a(true, false, true)).bitmask() == 0b101
	mut mask := bvec3a(true, true, false)
	mask = mask.bitor(bvec3a(true, false, false))
	assert mask.bitmask() == 0b011
}

// tests/vec3.rs:287
fn test_bvec3a_mask_xor() {
	assert bvec3a(false, false, false).bitxor(bvec3a(false, false, false)).bitmask() == 0b000
	assert bvec3a(true, true, true).bitxor(bvec3a(true, true, true)).bitmask() == 0b000
	assert bvec3a(true, false, true).bitxor(bvec3a(false, true, false)).bitmask() == 0b111
	assert bvec3a(true, false, true).bitxor(bvec3a(true, false, true)).bitmask() == 0b000
	mut mask := bvec3a(true, true, false)
	mask = mask.bitxor(bvec3a(true, false, false))
	assert mask.bitmask() == 0b010
}

// tests/vec3.rs:365
fn test_bvec3a_mask_not() {
	assert bvec3a(false, false, false).not().bitmask() == 0b111
	assert bvec3a(true, true, true).not().bitmask() == 0b000
	assert bvec3a(true, false, true).not().bitmask() == 0b010
	assert bvec3a(false, true, false).not().bitmask() == 0b101
}

// tests/vec3.rs:377 (Display only)
fn test_bvec3a_mask_fmt() {
	assert bvec3a(true, false, false).str() == '[true, false, false]'
}

// tests/vec3.rs:390
fn test_bvec3a_mask_eq() {
	a := bvec3a(true, false, true)
	b := bvec3a(true, false, true)
	c := bvec3a(false, true, true)
	assert a == b
	assert b == a
	assert a != c
	assert b != c
}

// tests/vec3.rs:401
fn test_bvec3a_mask_test() {
	a := bvec3a(true, false, true)
	assert a.test(0) == true
	assert a.test(1) == false
	assert a.test(2) == true
	b := bvec3a(false, true, false)
	assert b.test(0) == false
	assert b.test(1) == true
	assert b.test(2) == false
}

// tests/vec3.rs:415
fn test_bvec3a_mask_set() {
	mut a := bvec3a(false, true, false)
	a.set(0, true)
	assert a.test(0) == true
	a.set(1, false)
	assert a.test(1) == false
	a.set(2, true)
	assert a.test(2) == true
	mut b := bvec3a(true, false, true)
	b.set(0, false)
	assert b.test(0) == false
	b.set(1, true)
	assert b.test(1) == true
	b.set(2, false)
	assert b.test(2) == false
}

// --- mod vec3a (tests/vec3.rs:2301) ------------------------------------------------

// tests/vec3.rs:2304 test_align, plus the field offsets (z at 8, 4 bytes of
// padding after it, as glam's `#[repr(C, align(16))]`).
fn test_vec3a_align() {
	assert sizeof(Vec3A) == 16
	assert __offsetof(Vec3A, x) == 0
	assert __offsetof(Vec3A, y) == 4
	assert __offsetof(Vec3A, z) == 8
	assert __offsetof(AlignProbe3A, v) == 16
	arr := [Vec3A{}, Vec3A{}]
	assert u64(voidptr(&arr[1])) - u64(voidptr(&arr[0])) == 16
}

// tests/vec3.rs:2222 test_mask_align
fn test_bvec3a_mask_align() {
	assert sizeof(BVec3A) == 16
	assert __offsetof(AlignProbeB3A, v) == 16
}

// tests/vec3.rs:2310
fn test_mask_align16() {
	a := vec4_zero
	mut b := vec3a_from_vec4(a)
	b.x = 1
	b.y = 1
	b.z = 1
	assert !b.cmpeq(vec3a_zero).any()
	assert b.cmpeq(vec3a_splat(1)).all()
}

// tests/vec3.rs:2357
fn test_min_max_from_vec4() {
	v1 := vec3a_from_vec4(vec4(1, 2, 3, 4))
	assert v1.max_element() == 3
	v2 := vec3a_from_vec4(vec4(4, 3, 2, 1))
	assert v2.min_element() == 2
}

// tests/vec3.rs:2365, and glam's `From<Vec3> for Vec3A` / `Vec3::to_vec3a`
fn test_to_vec3() {
	v := vec3a(1, 2, 3)
	assert v.to_vec3() == vec3(1, 2, 3)
	assert vec3(1, 2, 3).to_vec3a() == v
	assert dvec3(1, 2, 3).as_vec3a() == v
	assert ivec3(1, 2, 3).as_vec3a() == v
	assert uvec3(1, 2, 3).as_vec3a() == v
	assert bvec3(true, false, true).as_vec3a() == vec3a(1, 0, 1)
	assert bvec3a(true, false, true).as_vec3a() == vec3a(1, 0, 1)
	assert v.as_dvec3() == dvec3(1, 2, 3)
	assert v.as_ivec3() == ivec3(1, 2, 3)
	assert v.as_uvec3() == uvec3(1, 2, 3)
}

fn approx3a(a Vec3A, b Vec3A, eps f32) bool {
	return a.abs_diff_eq(b, eps)
}

// --- impl_vec3_float_tests for Vec3A (generated from vec3_test.v) -------------------

// tests/vec3.rs:469
fn check3a_const() {
	v0 := vec3a_splat(f32(1))
	v1 := vec3a(f32(1), f32(2), f32(3))
	assert v0.to_array() == [f32(1), f32(1), f32(1)]!
	assert v1.to_array() == [f32(1), f32(2), f32(3)]!
}

// tests/vec3.rs:488
fn check3a_new() {
	v := vec3a(f32(1), f32(2), f32(3))
	assert v.x == f32(1)
	assert v.y == f32(2)
	assert v.z == f32(3)
	a := [f32(1), f32(2), f32(3)]!
	assert v.to_array() == a
	assert vec3a(f32(1), f32(0), f32(0)) == Vec3A{f32(1), f32(0), f32(0), 0}
}

// tests/vec3.rs:563 test_zero, :569 test_splat, :574 test_map, :580 test_with
fn check3a_zero_splat_map_with() {
	assert Vec3A{} == vec3a(f32(0), f32(0), f32(0))
	assert vec3a_splat(f32(1)) == vec3a(f32(1), f32(1), f32(1))
	v := vec3a(f32(1), f32(2), f32(3))
	assert v.map(fn (n f32) f32 {
		return n + f32(3)
	}) == v + vec3a_splat(f32(3))
	assert v.map(fn (_ f32) f32 {
		return f32(0)
	}) == Vec3A{}
	assert vec3a(f32(1), f32(0), f32(0)) == Vec3A{}.with_x(f32(1))
	assert vec3a(f32(0), f32(1), f32(0)) == Vec3A{}.with_y(f32(1))
	assert vec3a(f32(0), f32(0), f32(1)) == Vec3A{}.with_z(f32(1))
}

// tests/vec3.rs:586
fn check3a_accessors() {
	mut a := Vec3A{}
	a.x = f32(1)
	a.y = f32(2)
	a.z = f32(3)
	assert a == vec3a(f32(1), f32(2), f32(3))
	mut b := Vec3A{}
	b.set(0, f32(1))
	b.set(1, f32(2))
	b.set(2, f32(3))
	assert b.get(0) == f32(1)
	assert b.get(1) == f32(2)
	assert b.get(2) == f32(3)
	assert b == vec3a(f32(1), f32(2), f32(3))
}

// tests/vec3.rs:606 test_dot_unsigned, :618 test_length_squared_unsigned
fn check3a_dot_length_unsigned() {
	x := vec3a(f32(1), f32(0), f32(0))
	y := vec3a(f32(0), f32(1), f32(0))
	z := vec3a(f32(0), f32(0), f32(1))
	assert x.dot(x) == f32(1)
	assert x.dot(y) == f32(0)
	assert vec3a(f32(0), f32(4), f32(6)).dot_into_vec(vec3a(f32(3), f32(2), f32(1))) == vec3a_splat(f32(14))
	assert x.mul_scalar(f32(2)).length_squared() == f32(4)
	assert z.mul_scalar(f32(4)).length_squared() == f32(16)
}

// tests/vec3.rs:625
fn check3a_cross() {
	x := vec3a(f32(1), f32(0), f32(0))
	y := vec3a(f32(0), f32(1), f32(0))
	z := vec3a(f32(0), f32(0), f32(1))
	assert y == z.cross(x)
	assert z == x.cross(y)
}

// tests/vec3.rs:633
fn check3a_ops() {
	a := vec3a(f32(2), f32(4), f32(8))
	assert a + a == vec3a(f32(4), f32(8), f32(16))
	assert vec3a_splat(f32(0)) + a == vec3a(f32(2), f32(4), f32(8))
	assert a - a == vec3a(f32(0), f32(0), f32(0))
	assert vec3a_splat(f32(16)) - a == vec3a(f32(14), f32(12), f32(8))
	assert a * a == vec3a(f32(4), f32(16), f32(64))
	assert a.mul_scalar(f32(2)) == vec3a(f32(4), f32(8), f32(16))
	assert vec3a_splat(f32(2)) * a == vec3a(f32(4), f32(8), f32(16))
	assert a / a == vec3a(f32(1), f32(1), f32(1))
	assert a.div_scalar(f32(2)) == vec3a(f32(1), f32(2), f32(4))
	assert vec3a_splat(f32(8)) / a == vec3a(f32(4), f32(2), f32(1))
	assert a % a == vec3a(f32(0), f32(0), f32(0))
	assert a % a.sub_scalar(f32(1)) == vec3a(f32(0), f32(1), f32(1))
	assert a.rem_scalar(f32(1)) == vec3a(f32(0), f32(0), f32(0))
	assert a.rem_scalar(f32(3)) == vec3a(f32(2), f32(1), f32(2))
	assert vec3a_splat(f32(17)) % a == vec3a(f32(1), f32(1), f32(1))
	assert a.rem_scalar(f32(8)) == vec3a(f32(2), f32(4), f32(0))
}

// tests/vec3.rs:709
fn check3a_assign_ops() {
	a := vec3a(f32(1), f32(2), f32(3))
	mut b := a
	b = b.add_scalar(f32(2))
	assert b == vec3a(f32(3), f32(4), f32(5))
	b = b.sub_scalar(f32(2))
	assert b == vec3a(f32(1), f32(2), f32(3))
	b = b.mul_scalar(f32(2))
	assert b == vec3a(f32(2), f32(4), f32(6))
	b = b.div_scalar(f32(2))
	assert b == vec3a(f32(1), f32(2), f32(3))
	b = b.rem_scalar(f32(2))
	assert b == vec3a(f32(1), f32(0), f32(1))
	b = a
	b += a
	assert b == vec3a(f32(2), f32(4), f32(6))
	b -= a
	assert b == vec3a(f32(1), f32(2), f32(3))
	b *= a
	assert b == vec3a(f32(1), f32(4), f32(9))
	b /= a
	assert b == vec3a(f32(1), f32(2), f32(3))
	b = b.mul_scalar(f32(2))
	assert b == vec3a(f32(2), f32(4), f32(6))
	b = b.div_scalar(f32(2))
	assert b == vec3a(f32(1), f32(2), f32(3))
	b = b % b.add_scalar(f32(1))
	assert b == vec3a(f32(1), f32(2), f32(3))
	b = b % b
	assert b == vec3a(f32(0), f32(0), f32(0))
}

// tests/vec3.rs:784 test_min_max, :793 test_min_position_max_position,
// :836 test_sum_product
fn check3a_min_max_and_positions() {
	a := vec3a(f32(3), f32(5), f32(1))
	b := vec3a(f32(4), f32(2), f32(6))
	assert a.min(b) == vec3a(f32(3), f32(2), f32(1))
	assert b.min(a) == vec3a(f32(3), f32(2), f32(1))
	assert a.max(b) == vec3a(f32(4), f32(5), f32(6))
	assert b.max(a) == vec3a(f32(4), f32(5), f32(6))
	p := vec3a(f32(1), f32(2), f32(3))
	q := vec3a(f32(1), f32(1), f32(1))
	r := vec3a(f32(3), f32(2), f32(1))
	s := vec3a(f32(1), f32(2), f32(1))
	t := vec3a(f32(1), f32(0), f32(1))
	assert p.min_position() == 0
	assert q.min_position() == 0
	assert r.min_position() == 2
	assert s.min_position() == 0
	assert t.min_position() == 1
	assert p.max_position() == 2
	assert q.max_position() == 0
	assert r.max_position() == 0
	assert s.max_position() == 1
	assert t.max_position() == 0
	d := vec3a(f32(2), f32(3), f32(5))
	assert d.element_sum() == f32(10)
	assert d.element_product() == f32(30)
}

// tests/vec3.rs:811 test_clamp, :827 test_hmin_hmax
fn check3a_clamp_hmin_hmax() {
	min := vec3a(f32(1), f32(3), f32(3))
	max := vec3a(f32(6), f32(8), f32(8))
	assert vec3a(f32(0), f32(0), f32(0)).clamp(min, max) == vec3a(f32(1), f32(3), f32(3))
	assert vec3a(f32(2), f32(2), f32(2)).clamp(min, max) == vec3a(f32(2), f32(3), f32(3))
	assert vec3a(f32(4), f32(5), f32(5)).clamp(min, max) == vec3a(f32(4), f32(5), f32(5))
	assert vec3a(f32(6), f32(6), f32(6)).clamp(min, max) == vec3a(f32(6), f32(6), f32(6))
	assert vec3a(f32(7), f32(7), f32(7)).clamp(min, max) == vec3a(f32(6), f32(7), f32(7))
	assert vec3a(f32(9), f32(9), f32(9)).clamp(min, max) == vec3a(f32(6), f32(8), f32(8))
	assert vec3a(f32(1), f32(2), f32(3)).min_element() == f32(1)
	assert vec3a(f32(3), f32(1), f32(2)).min_element() == f32(1)
	assert vec3a(f32(2), f32(3), f32(1)).min_element() == f32(1)
	assert vec3a(f32(1), f32(2), f32(3)).max_element() == f32(3)
	assert vec3a(f32(3), f32(1), f32(2)).max_element() == f32(3)
	assert vec3a(f32(2), f32(3), f32(1)).max_element() == f32(3)
}

// tests/vec3.rs:842 test_eq, :852 test_cmp
fn check3a_eq_cmp() {
	a := vec3a(f32(1), f32(1), f32(1))
	b := vec3a(f32(1), f32(2), f32(3))
	assert a.cmpeq(a).all()
	assert b.cmpeq(b).all()
	assert a.cmpne(b).any()
	assert b.cmpne(a).any()
	assert b.cmpeq(a).any()
	assert !BVec3A{}.any()
	assert !BVec3A{}.all()
	assert BVec3A{}.bitmask() == 0x0
	p := vec3a(f32(1), f32(1), f32(1))
	q := vec3a(f32(2), f32(2), f32(2))
	c := vec3a(f32(1), f32(1), f32(2))
	d := vec3a(f32(2), f32(1), f32(1))
	assert p.cmplt(p).bitmask() == 0x0
	assert p.cmplt(q).bitmask() == 0x7
	assert p.cmplt(c).bitmask() == 0x4
	assert c.cmple(p).bitmask() == 0x3
	assert p.cmplt(d).bitmask() == 0x1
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
	assert p == p
}

// tests/vec3.rs:878 test_extend_truncate, :886 test_select, :907
// test_to_from_slice, :922 test_sum, :928 test_product
fn check3a_select_extend_slice_sum() {
	a := vec3a(f32(1), f32(2), f32(3))
	b4 := a.extend(f32(4))
	assert b4 == Vec4{f32(1), f32(2), f32(3), f32(4)}
	assert b4.x == f32(1) && b4.w == f32(4)
	assert Vec3A{b4.x, b4.y, b4.z, 0}.truncate() == Vec2{f32(1), f32(2)}
	assert a.truncate().extend(f32(3)).to_vec3a() == a
	b := vec3a(f32(4), f32(5), f32(6))
	assert vec3a_select(bvec3a(true, true, true), a, b) == vec3a(f32(1), f32(2), f32(3))
	assert vec3a_select(bvec3a(true, false, true), a, b) == vec3a(f32(1), f32(5), f32(3))
	assert vec3a_select(bvec3a(false, true, false), a, b) == vec3a(f32(4), f32(2), f32(6))
	assert vec3a_select(bvec3a(false, false, false), a, b) == vec3a(f32(4), f32(5), f32(6))
	mut s := []f32{len: 3}
	a.write_to_slice(mut s)
	assert vec3a_from_slice(s) == a
	mut big := []f32{len: 17}
	a.write_to_slice(mut big)
	assert vec3a_from_slice(big[..3]) == a
	assert big[3..] == []f32{len: 14}
	one := vec3a_splat(f32(1))
	assert vec3a_sum([one, one]) == one + one
	two := vec3a_splat(f32(2))
	assert vec3a_product([two, two]) == two * two
}

// Swizzles Bevy uses (spec §3.2); glam's generated tests/swizzles_*.rs
// exercise the full set.
fn check3a_swizzles() {
	a := vec3a(f32(1), f32(2), f32(3))
	assert a.xy() == Vec2{f32(1), f32(2)}
	assert a.xz() == Vec2{f32(1), f32(3)}
	assert a.yx() == Vec2{f32(2), f32(1)}
	assert a.yz() == Vec2{f32(2), f32(3)}
	assert a.zy() == Vec2{f32(3), f32(2)}
	assert a.xyz() == a
	assert a.xzy() == vec3a(f32(1), f32(3), f32(2))
	assert a.yzx() == vec3a(f32(2), f32(3), f32(1))
	assert a.zxy() == vec3a(f32(3), f32(1), f32(2))
}

fn check3a_signed() {
	one := vec3a_splat(f32(1))
	zero := Vec3A{}
	// test_neg (tests/vec3.rs:940)
	assert vec3a(f32(1), f32(2), f32(3)).neg() == vec3a(f32(-1), f32(-2), f32(-3))
	// test_is_negative_bitmask (:958)
	assert zero.is_negative_bitmask() == 0b000
	assert one.is_negative_bitmask() == 0b000
	assert one.neg().is_negative_bitmask() == 0b111
	assert vec3a(f32(-1), f32(2), f32(3)).is_negative_bitmask() == 0b001
	assert vec3a(f32(8), f32(3), f32(1)).is_negative_bitmask() == 0b000
	assert vec3a(f32(1), f32(5), f32(-3)).is_negative_bitmask() == 0b100
	assert vec3a(f32(3), f32(-4), f32(1)).is_negative_bitmask() == 0b010
	assert vec3a(f32(-2), f32(6), f32(-5)).is_negative_bitmask() == 0b101
	// test_is_negative_mask (:984)
	assert zero.is_negative_mask() == bvec3a(false, false, false)
	assert one.is_negative_mask() == bvec3a(false, false, false)
	assert one.neg().is_negative_mask() == bvec3a(true, true, true)
	assert vec3a(f32(-1), f32(2), f32(3)).is_negative_mask() == bvec3a(true, false, false)
	assert vec3a(f32(8), f32(3), f32(1)).is_negative_mask() == bvec3a(false, false, false)
	assert vec3a(f32(1), f32(5), f32(-3)).is_negative_mask() == bvec3a(false, false, true)
	assert vec3a(f32(3), f32(-4), f32(1)).is_negative_mask() == bvec3a(false, true, false)
	assert vec3a(f32(-2), f32(6), f32(-5)).is_negative_mask() == bvec3a(true, false, true)
	// test_abs (:1019)
	assert zero.abs() == zero
	assert one.abs() == one
	assert one.neg().abs() == one
	// test_dot_signed (:1025)
	x := vec3a(f32(1), f32(0), f32(0))
	y := vec3a(f32(0), f32(1), f32(0))
	z := vec3a(f32(0), f32(0), f32(1))
	assert x.dot(x) == f32(1)
	assert x.dot(y) == f32(0)
	assert z.dot(z.neg()) == f32(-1)
	// test_length_squared_signed (:1034)
	assert y.mul_scalar(f32(-3)).length_squared() == f32(9)
	assert vec3a(f32(2), f32(3), f32(4)).length_squared() == f32(2 * 2 + 3 * 3 + 4 * 4)
	assert x.distance_squared(y) == f32(2)
	assert x.mul_scalar(f32(2)).distance_squared(z.mul_scalar(f32(-3))) == f32(13)
	// test_div_euclid (:1047), test_rem_euclid (:1057)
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

// impl_vec_float_normalize_tests (support/macros.rs), as for vec2
fn check3a_normalize() {
	nan := nan_of[f32]()
	inf := inf_of[f32]()
	max := s_max_value[f32]()
	min_positive := min_positive_of[f32]()
	fx := fn (x f32) Vec3A {
		return Vec3A{x, f32(0), f32(0), 0}
	}
	y := Vec3A{f32(0), f32(1), f32(0), 0}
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
	mut bads := []Vec3A{}
	bads << fx(f32(0))
	bads << fx(min_positive)
	bads << fx(inf)
	bads << fx(nan)
	bads << fx(max)
	bads << Vec3A{max, max, f32(0), 0}
	for bad in bads {
		assert bad.try_normalize() == none
		// test_normalize_or, test_normalize_or_zero
		assert bad.normalize_or(y) == y
		assert bad.normalize_or_zero() == Vec3A{}
		// test_normalize_and_length
		n, l := bad.normalize_and_length()
		assert n == Vec3A{f32(1), f32(0), f32(0), 0} && l == f32(0)
	}
	assert fx(f32(-42)).normalize_or(y) == fx(f32(-1))
	assert fx(f32(-42)).normalize_or_zero() == fx(f32(-1))
	n, l := fx(f32(-42)).normalize_and_length()
	assert n == fx(f32(-1)) && l == f32(42)
	n2, l2 := fx(s_sqrt(max)).normalize_and_length()
	assert n2 == fx(f32(1)) && l2 == s_sqrt(max)
}

// tests/vec3.rs:1267 test_nan, :1272 test_funcs, :1305 test_project_reject,
// :1328 test_project_reject_tiny, :1337 test_min_max_nan, :1378
// test_min_max_element_nan, :1400 test_clamp_nan, :1462 test_signum, :1500
// test_float_is_negative_bitmask, :1512 test_float_is_negative_mask
fn check3a_float_basics() {
	nan := nan_of[f32]()
	inf := inf_of[f32]()
	nanv := vec3a_splat(nan)
	assert nanv.is_nan()
	assert !nanv.is_finite()
	// test_funcs
	x := vec3a(f32(1), f32(0), f32(0))
	y := vec3a(f32(0), f32(1), f32(0))
	z := vec3a(f32(0), f32(0), f32(1))
	assert y == z.cross(x)
	assert z == x.cross(y)
	assert x.mul_scalar(f32(-2)).length() == f32(2)
	assert y.mul_scalar(f32(3)).length() == f32(3)
	assert z.mul_scalar(f32(-4)).length() == f32(4)
	assert x.distance(y) == s_sqrt(f32(2))
	assert x.mul_scalar(f32(3)).distance(y.mul_scalar(f32(-4))) == f32(5)
	assert z.mul_scalar(f32(-5)).distance(y.mul_scalar(f32(12))) == f32(13)
	assert x.mul_scalar(f32(2)).normalize() == x
	assert vec3a(f32(1), f32(2), f32(3)).dot(vec3a(f32(4), f32(5), f32(6))) == f32(1 * 4 + 2 * 5 + 3 * 6)
	l := s_sqrt(f32(2) * f32(2) + f32(3) * f32(3) + f32(4) * f32(4))
	assert vec3a(f32(2), f32(3), f32(4)).length() == l
	assert vec3a(f32(2), f32(3), f32(4)).length_recip() == f32(1) / l
	assert vec3a(f32(2), f32(3), f32(4)).normalize().is_normalized()
	assert approx3a(vec3a(f32(2), f32(3), f32(4)).div_scalar(l), vec3a(f32(2), f32(3), f32(4)).normalize(),
		glam_eps[f32]())
	assert vec3a(f32(2), f32(4), f32(8)).recip() == vec3a(f32(0.5), f32(0.25), f32(0.125))
	// test_project_reject
	assert vec3a(f32(1), f32(0), f32(1)).project_onto(vec3a(f32(0), f32(0), f32(2))) == z
	assert vec3a(f32(1), f32(0), f32(1)).reject_from(vec3a(f32(0), f32(0), f32(2))) == x
	assert vec3a(f32(1), f32(0), f32(1)).project_onto_normalized(z) == z
	assert vec3a(f32(1), f32(0), f32(1)).reject_from_normalized(z) == x
	// test_project_reject_tiny
	tiny := vec3a_splat(f32(1.0e-20))
	p := tiny.project_onto(tiny)
	assert p.is_finite(), p.str()
	assert approx3a(p, tiny, f32(1.0e-6))
	// test_min_max_nan and test_min_max_element_nan: glam's scalar-math rules
	zero := Vec3A{}
	assert !nanv.min(zero).is_nan_mask().all()
	assert zero.min(nanv).is_nan_mask().all()
	assert nanv.min(nanv).is_nan_mask().all()
	assert !nanv.max(zero).is_nan_mask().all()
	assert zero.max(nanv).is_nan_mask().all()
	assert nanv.max(nanv).is_nan_mask().all()
	v := vec3a(f32(3), f32(2), nan)
	assert s_is_nan(v.min_element())
	assert s_is_nan(v.max_element())
	// test_clamp_nan (scalar-math rules)
	one := vec3a_splat(f32(1))
	assert nanv.clamp(one.neg(), one) == one.neg()
	assert nanv.clamp(nanv, one) == one
	assert nanv.clamp(one.neg(), nanv).is_nan_mask().all()
	// test_signum
	assert zero.signum() == one
	assert zero.neg().signum() == one.neg()
	assert one.signum() == one
	assert one.neg().signum() == one.neg()
	assert vec3a_splat(inf).signum() == one
	assert vec3a_splat(-inf).signum() == one.neg()
	assert nanv.signum().is_nan_mask().all()
	// test_float_is_negative_bitmask, test_float_is_negative_mask
	assert zero.is_negative_bitmask() == 0b000
	assert zero.neg().is_negative_bitmask() == 0b111
	assert vec3a(f32(-1), f32(2), f32(3)).is_negative_bitmask() == 0b001
	assert vec3a(f32(1), f32(5), f32(-3)).is_negative_bitmask() == 0b100
	assert vec3a(f32(-2), f32(6), f32(-5)).is_negative_bitmask() == 0b101
	assert zero.neg().is_negative_mask() == bvec3a(true, true, true)
	assert vec3a(f32(3), f32(-4), f32(1)).is_negative_mask() == bvec3a(false, true, false)
}

// tests/vec3.rs:1472
fn check3a_copysign() {
	inf := inf_of[f32]()
	zero := Vec3A{}
	one := vec3a_splat(f32(1))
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
	assert vec3a_splat(inf).copysign(one) == vec3a_splat(inf)
	assert vec3a_splat(inf).copysign(one.neg()) == vec3a_splat(-inf)
	assert vec3a_splat(-inf).copysign(one) == vec3a_splat(inf)
	assert vec3a_splat(-inf).copysign(one.neg()) == vec3a_splat(-inf)
	nanv := vec3a_splat(nan_of[f32]())
	assert nanv.copysign(one).is_nan_mask().all()
	assert nanv.copysign(one.neg()).is_nan_mask().all()
}

// tests/vec3.rs:1551 test_round, :1575 test_floor, :1591 test_fract_gl, :1603
// test_fract, :1615 test_ceil, :1631 test_trunc
fn check3a_rounding() {
	nan := nan_of[f32]()
	inf := inf_of[f32]()
	assert vec3a(f32(1.35), f32(0), f32(0)).round().x == f32(1)
	assert vec3a(f32(0), f32(1.5), f32(0)).round().y == f32(2)
	assert vec3a(f32(0), f32(0), f32(-15.5)).round().z == f32(-16)
	assert vec3a(f32(0), f32(0), f32(0)).round().z == f32(0)
	assert vec3a(f32(0), f32(21.1), f32(0)).round().y == f32(21)
	assert vec3a(f32(0), f32(11.123), f32(0)).round().y == f32(11)
	assert vec3a(f32(0), f32(11.499), f32(0)).round().y == f32(11)
	assert vec3a(f32(0.5), f32(-0.5), f32(2.5)).round() == vec3a(f32(1), f32(-1), f32(3))
	assert vec3a(f32(-2.5), f32(3.5), f32(-3.5)).round() == vec3a(f32(-3), f32(4), f32(-4))
	assert vec3a(-inf, inf, f32(0)).round() == vec3a(-inf, inf, f32(0))
	assert s_is_nan(vec3a(nan, f32(0), f32(0)).round().x)
	assert vec3a(f32(1.35), f32(1.5), f32(-1.5)).floor() == vec3a(f32(1), f32(1), f32(-2))
	assert vec3a(inf, -inf, f32(0)).floor() == vec3a(inf, -inf, f32(0))
	assert s_is_nan(vec3a(nan, f32(0), f32(0)).floor().x)
	assert vec3a(f32(-2000000.123), f32(10000000.123), f32(1000.9)).floor() == vec3a(f32(-2000001),
		f32(10000000), f32(1000))
	assert approx3a(vec3a(f32(1.35), f32(1.5), f32(-1.5)).fract_gl(), vec3a(f32(0.35), f32(0.5), f32(0.5)),
		glam_eps[f32]())
	assert approx3a(vec3a(f32(-200000.123), f32(1000000.123), f32(1000.9)).fract_gl(), vec3a(f32(0.877),
		f32(0.123), f32(0.9)), f32(0.002))
	assert approx3a(vec3a(f32(1.35), f32(1.5), f32(-1.5)).fract(), vec3a(f32(0.35), f32(0.5), f32(-0.5)),
		glam_eps[f32]())
	assert approx3a(vec3a(f32(-200000.123), f32(1000000.123), f32(1000.9)).fract(), vec3a(f32(-0.123),
		f32(0.123), f32(0.9)), f32(0.002))
	assert vec3a(f32(1.35), f32(1.5), f32(-1.5)).ceil() == vec3a(f32(2), f32(2), f32(-1))
	assert vec3a(inf, -inf, f32(0)).ceil() == vec3a(inf, -inf, f32(0))
	assert s_is_nan(vec3a(nan, f32(0), f32(0)).ceil().x)
	assert vec3a(f32(-2000000.123), f32(1000000.123), f32(1000.9)).ceil() == vec3a(f32(-2000000),
		f32(1000001), f32(1001))
	assert vec3a(f32(1.35), f32(1.5), f32(-1.5)).trunc() == vec3a(f32(1), f32(1), f32(-1))
	assert vec3a(inf, -inf, f32(0)).trunc() == vec3a(inf, -inf, f32(0))
	assert s_is_nan(vec3a(f32(0), nan, f32(0)).trunc().y)
	assert vec3a(f32(-0.0), f32(-2000000.123), f32(10000000.123)).trunc() == vec3a(f32(-0.0),
		f32(-2000000), f32(10000000))
}

// tests/vec3.rs:1647 test_lerp, :1655 test_lerp_big_difference, :1662
// test_lerp_monotonic, :1759 test_move_towards, :1864 test_midpoint
fn check3a_lerp_move() {
	e := glam_eps[f32]()
	v0 := vec3a_splat(f32(-1))
	v1 := vec3a_splat(f32(1))
	assert approx3a(v0, v0.lerp(v1, f32(0)), e)
	assert approx3a(v1, v0.lerp(v1, f32(1)), e)
	assert approx3a(Vec3A{}, v0.lerp(v1, f32(0.5)), e)
	big := vec3a_splat(f32(-1e30))
	sixteen := vec3a_splat(f32(16))
	assert approx3a(big, big.lerp(sixteen, f32(0)), e)
	assert approx3a(sixteen, big.lerp(sixteen, f32(1)), e)
	assert approx3a(v0, v0.lerp_monotonic(v1, f32(0)), e)
	assert approx3a(v1, v0.lerp_monotonic(v1, f32(1)), e)
	assert approx3a(Vec3A{}, v0.lerp_monotonic(v1, f32(0.5)), e)
	a := vec3a_splat(f32(0.1))
	assert a == a.lerp_monotonic(a, f32(0.25))
	b := vec3a_splat(f32(0.1000001))
	mut prev := a.lerp_monotonic(b, f32(0))
	for i in 1 .. 101 {
		s := f32(i) / f32(100)
		v := a.lerp_monotonic(b, s)
		assert v.cmpge(prev).all(), 'not monotonic at s = ${s}'
		prev = v
	}
	assert approx3a(vec3a_splat(f32(-3)), v0.lerp_monotonic(v1, f32(-1)), e)
	assert approx3a(vec3a_splat(f32(3)), v0.lerp_monotonic(v1, f32(2)), e)
	assert Vec3A{} == big.lerp_monotonic(sixteen, f32(1))
	max := vec3a_splat(s_max_value[f32]())
	assert Vec3A{} == max.lerp(max.neg(), f32(0.5))
	overflowed := max.lerp_monotonic(max.neg(), f32(0.5))
	assert !overflowed.is_finite()
	assert !overflowed.is_nan()
	assert max.lerp_monotonic(max.neg(), f32(0)).is_nan()
	assert approx3a(v0, v0.move_towards(v1, f32(0)), e)
	assert approx3a(v1, v0.move_towards(v1, v0.distance(v1)), e)
	assert approx3a(v1, v0.move_towards(v1, v0.distance(v1) + f32(1)), e)
	v2_ := vec3a(f32(-1.5), f32(0), f32(1))
	assert approx3a(Vec3A{}, v0.midpoint(v1), e)
	assert approx3a(vec3a(f32(-0.25), f32(0.5), f32(1)), v1.midpoint(v2_), e)
}

// tests/vec3.rs:1703 test_slerp, :1724 test_slerp_extrapolate, :1734
// test_slerp_parallel, :1753 test_slerp_zero_length_no_glam_assert
fn check3a_slerp() {
	e := glam_eps[f32]()
	frac_1_sqrt_2 := f32(0.707106781186547524400844362104849039)
	x := vec3a(f32(1), f32(0), f32(0))
	y := vec3a(f32(0), f32(1), f32(0))
	v0 := vec3a(f32(1), f32(2), f32(3))
	v1 := vec3a(f32(4), f32(5), f32(6))
	assert approx3a(v0.slerp(v1, f32(0)), v0, e)
	assert approx3a(v0.slerp(v1, f32(1)), v1, e)
	assert approx1(v0.slerp(v1, f32(0.5)).length(), (v0.length() + v1.length()) / f32(2), f32(5e-7))
	assert approx1(v0.angle_between(v0.slerp(v1, f32(0.5))) * f32(2), v0.angle_between(v1),
		f32(1e-5))
	assert approx3a(vec3a(f32(5), f32(0), f32(0)).slerp(vec3a(f32(0), f32(5), f32(0)), f32(0.5)), vec3a(f32(5), f32(5),
		f32(0)).mul_scalar(frac_1_sqrt_2), f32(1e-5))
	// test_slerp_extrapolate
	assert approx3a(y.slerp(x, f32(-1)), x.neg(), f32(1e-6))
	assert approx3a(y.slerp(x, f32(2)), y.neg(), f32(1e-6))
	assert approx3a(y.slerp(x.mul_scalar(f32(1.5)), f32(-1)), x.neg().mul_scalar(f32(0.5)), f32(1e-6))
	assert approx3a(y.slerp(x.mul_scalar(f32(1.5)), f32(2)), y.neg().mul_scalar(f32(2)), f32(1e-6))
	// test_slerp_parallel
	one := vec3a_splat(f32(1))
	assert approx3a(one.slerp(vec3a_splat(f32(2)), f32(0.5)), vec3a_splat(f32(1.5)), e)
	assert approx3a(vec3a_splat(f32(2)).slerp(one, f32(0.5)), vec3a_splat(f32(1.5)), e)
	assert approx3a(y.slerp(y.neg(), f32(0.5)), x, e)
	assert approx3a(y.mul_scalar(f32(1.5)).slerp(y.neg().mul_scalar(f32(0.5)), f32(0.5)), x, e)
	assert approx3a(y.mul_scalar(f32(0.5)).slerp(y.neg().mul_scalar(f32(1.5)), f32(0.5)), x, e)
	// test_slerp_zero_length_no_glam_assert
	zero := Vec3A{}
	assert approx3a(zero.slerp(zero, f32(0.5)), zero, e)
	assert approx3a(zero.slerp(one, f32(0.5)), vec3a_splat(f32(0.5)), e)
	assert approx3a(one.slerp(zero, f32(0.5)), vec3a_splat(f32(0.5)), e)
}

// tests/vec3.rs:1767 test_rotate_axis
fn check3a_rotate_axis() {
	e := glam_eps[f32]()
	pi := f32(3.14159265358979323846264338327950288)
	h := s_sqrt(f32(2)) / f32(2)
	x := vec3a(f32(1), f32(0), f32(0))
	y := vec3a(f32(0), f32(1), f32(0))
	z := vec3a(f32(0), f32(0), f32(1))
	assert approx3a(y, y.rotate_x(f32(0)), e)
	assert approx3a(z, y.rotate_x(pi / f32(2)), e)
	assert approx3a(vec3a(f32(0), h, h), y.rotate_x(pi / f32(4)), e)
	assert approx3a(quatt_from_rotation_x[f32](pi / f32(4)).mul_vec3(y.to_vec3()).to_vec3a(), y.rotate_x(pi / f32(4)), e)
	assert approx3a(x, x.rotate_y(f32(0)), e)
	assert approx3a(z.neg(), x.rotate_y(pi / f32(2)), e)
	assert approx3a(vec3a(h, f32(0), -h), x.rotate_y(pi / f32(4)), e)
	assert approx3a(quatt_from_rotation_y[f32](pi / f32(4)).mul_vec3(y.to_vec3()).to_vec3a(), y.rotate_y(pi / f32(4)), e)
	assert approx3a(x, x.rotate_z(f32(0)), e)
	assert approx3a(y, x.rotate_z(pi / f32(2)), e)
	assert approx3a(vec3a(-h, h, f32(0)), y.rotate_z(pi / f32(4)), e)
	assert approx3a(quatt_from_rotation_z[f32](pi / f32(4)).mul_vec3(y.to_vec3()).to_vec3a(), y.rotate_z(pi / f32(4)), e)
	axis := vec3a_splat(f32(1)).normalize()
	assert approx3a(x.neg(), x.neg().rotate_axis(axis, f32(0)), e)
	assert approx3a(y, x.rotate_axis(axis, pi * f32(2) / f32(3)), e)
	assert approx3a(quatt_from_axis_angle[f32](axis.to_vec3(), pi * f32(2) / f32(3)).mul_vec3(x.to_vec3()).to_vec3a(), x.rotate_axis(axis,
		pi * f32(2) / f32(3)), e)
	// rotate_axis around a coordinate axis agrees with rotate_x/y/z
	assert approx3a(y.rotate_x(pi / f32(4)), y.rotate_axis(x, pi / f32(4)), e)
	assert approx3a(y.rotate_y(pi / f32(4)), y.rotate_axis(y, pi / f32(4)), e)
	assert approx3a(y.rotate_z(pi / f32(4)), y.rotate_axis(z, pi / f32(4)), e)
}

// tests/vec3.rs:1814
fn check3a_rotate_towards() {
	e := glam_eps[f32]()
	pi := f32(3.14159265358979323846264338327950288)
	h := s_sqrt(f32(2)) / f32(2)
	x := vec3a(f32(1), f32(0), f32(0))
	y := vec3a(f32(0), f32(1), f32(0))
	z := vec3a(f32(0), f32(0), f32(1))
	ny := y.neg()
	// Self
	assert approx3a(x, x.rotate_towards(x, pi / f32(2)), e)
	assert approx3a(y.mul_scalar(f32(2)), y.mul_scalar(f32(2)).rotate_towards(y, pi / f32(2)), e)
	assert approx3a(z, z.rotate_towards(z, pi / f32(2)), e)
	// Positive angle
	assert approx3a(x, x.rotate_towards(ny, f32(0)), e)
	assert approx3a(vec3a(h, -h, f32(0)), x.rotate_towards(ny, pi / f32(4)), e)
	assert approx3a(vec3a(h, f32(0), h), x.rotate_towards(z, pi / f32(4)), e)
	assert approx3a(ny, x.rotate_towards(ny, pi / f32(2)), e)
	assert approx3a(ny, x.rotate_towards(ny, pi), e)
	// Negative angle
	assert approx3a(vec3a(h, h, f32(0)), x.rotate_towards(ny, -pi / f32(4)), e)
	assert approx3a(y, x.rotate_towards(ny, -pi / f32(2)), e)
	assert approx3a(y, x.rotate_towards(ny, -pi), f32(2e-7))
	// Not normalized
	assert approx3a(ny.mul_scalar(f32(2)), x.mul_scalar(f32(2)).rotate_towards(ny, pi / f32(2)),
		f32(2e-7))
	assert approx3a(ny, x.rotate_towards(ny.mul_scalar(f32(2)), pi / f32(2)), e)
	// Parallel
	assert approx3a(y, x.rotate_towards(x.neg(), pi / f32(2)), e)
}

// tests/vec3.rs:1872 test_is_finite, :1885 test_powf, :1892-1964 transcendentals,
// :1966 test_step, :1979 test_smoothstep, :1990 test_saturate, :2127 test_mul_add
fn check3a_finite_and_transcendentals() {
	nan := nan_of[f32]()
	inf := inf_of[f32]()
	assert vec3a(f32(0), f32(0), f32(0)).is_finite()
	assert vec3a(f32(-1e-10), f32(1), f32(1e10)).is_finite()
	assert !vec3a(inf, f32(0), f32(0)).is_finite()
	assert !vec3a(f32(0), nan, f32(0)).is_finite()
	assert !vec3a(f32(0), f32(0), -inf).is_finite()
	assert !vec3a_splat(nan).is_finite()
	assert !vec3a_splat(inf).is_finite()
	assert !vec3a_splat(-inf).is_finite()
	assert vec3a(f32(-1), f32(2), f32(3)).is_finite_mask().all()
	assert !vec3a(inf, f32(1), f32(2)).is_finite_mask().all()
	assert vec3a(inf, f32(1), nan).is_finite_mask() == bvec3a(false, true, false)
	assert vec3a(f32(1), nan, f32(2)).is_nan_mask() == bvec3a(false, true, false)
	assert vec3a(f32(2), f32(4), f32(8)).powf(f32(2)) == vec3a(f32(4), f32(16), f32(64))
	e := glam_eps[f32]()
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).exp(), vec3a(s_exp(f32(1)), s_exp(f32(2)), s_exp(f32(3))),
		e)
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).exp2(), vec3a(s_exp2(f32(1)), s_exp2(f32(2)), s_exp2(f32(3))),
		f32(1e-5))
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).ln(), vec3a(s_ln(f32(1)), s_ln(f32(2)), s_ln(f32(3))),
		f32(1e-5))
	assert vec3a_splat(f32(-1)).ln().is_nan()
	assert Vec3A{}.ln() == vec3a_splat(-inf)
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).log2(), vec3a(s_log2(f32(1)), s_log2(f32(2)), s_log2(f32(3))),
		f32(1e-5))
	assert vec3a_splat(f32(-1)).log2().is_nan()
	assert Vec3A{}.log2() == vec3a_splat(-inf)
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).sqrt(), vec3a(s_sqrt(f32(1)), s_sqrt(f32(2)), s_sqrt(f32(3))),
		f32(1e-5))
	assert vec3a_splat(f32(-1)).sqrt().is_nan()
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).sin(), vec3a(s_sin(f32(1)), s_sin(f32(2)), s_sin(f32(3))),
		f32(1e-5))
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).cos(), vec3a(s_cos(f32(1)), s_cos(f32(2)), s_cos(f32(3))),
		f32(1e-5))
	sv, cv := vec3a(f32(1), f32(2), f32(3)).sin_cos()
	assert approx3a(sv, vec3a(s_sin(f32(1)), s_sin(f32(2)), s_sin(f32(3))), f32(1e-5))
	assert approx3a(cv, vec3a(s_cos(f32(1)), s_cos(f32(2)), s_cos(f32(3))), f32(1e-5))
	// test_step: glam compares with FloatExt::step, `value < self ? 0 : 1`.
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).step(vec3a_splat(f32(2.5))), vec3a(f32(1), f32(1), f32(0)), f32(1e-5))
	t := vec3a(f32(0), f32(0.25), f32(1))
	assert approx3a(vec3a(f32(-2), f32(0), f32(4)).smoothstep(vec3a_splat(f32(-1)), vec3a_splat(f32(3))), t * t * (vec3a_splat(f32(3)) - vec3a_splat(f32(2)) * t),
		f32(1e-5))
	assert approx3a(vec3a(f32(1), f32(2), f32(3)).saturate(), vec3a(f32(1), f32(1), f32(1)), f32(1e-5))
	assert vec3a(f32(1), f32(1), f32(1)).mul_add(vec3a(f32(0.5), f32(2), f32(-4)), vec3a_splat(f32(-1))) == vec3a(f32(-0.5),
		f32(1), f32(-5))
}

// tests/vec3.rs:2003 test_angle_between, :2017 test_angle_to, :2140
// test_reflect, :2148 test_refract
fn check3a_angles() {
	frac_pi_2 := f32(1.57079632679489661923132169163975144)
	frac_pi_3 := f32(1.04719755119659774615421446109316763)
	pi := f32(3.14159265358979323846264338327950288)
	e := glam_eps[f32]()
	x := vec3a(f32(1), f32(0), f32(0))
	y := vec3a(f32(0), f32(1), f32(0))
	z := vec3a(f32(0), f32(0), f32(1))
	assert approx1(vec3a(f32(1), f32(0), f32(1)).angle_between(vec3a(f32(1), f32(1), f32(0))), frac_pi_3,
		f32(1e-6))
	assert approx1(vec3a(f32(10), f32(0), f32(10)).angle_between(vec3a(f32(5), f32(5), f32(0))), frac_pi_3,
		f32(1e-6))
	assert approx1(vec3a(f32(-1), f32(0), f32(-1)).angle_between(vec3a(f32(1), f32(-1), f32(0))), f32(2) * frac_pi_3,
		f32(1e-6))
	// test_angle_to
	assert approx1(x.angle_to(y, z), frac_pi_2, f32(1e-6))
	assert approx3a(y, x.rotate_axis(z, x.angle_to(y, z)), f32(1e-6))
	assert approx3a(x, y.rotate_axis(z, y.angle_to(x, z)), f32(1e-6))
	assert approx1(x.angle_to(y, z.neg()), -frac_pi_2, f32(1e-6))
	assert approx1(x.angle_to(x, z), f32(0), f32(1e-6))
	assert approx1(x.angle_to(x.neg(), z), pi, f32(1e-6))
	assert approx1(vec3a(f32(5), f32(0), f32(0)).angle_to(vec3a(f32(0), f32(5), f32(0)), z), frac_pi_2,
		f32(1e-6))
	// test_reflect
	assert approx3a(vec3a(f32(1), f32(-1), f32(1)).reflect(y), vec3a_splat(f32(1)), e)
	// test_refract
	incident := vec3a_splat(f32(-1)).normalize()
	normal := vec3a_splat(f32(1)).normalize()
	assert approx3a(incident.refract(normal, f32(0.5)), incident, e)
	incident2 := vec3a(f32(1), f32(-1), f32(0)).normalize()
	assert approx3a(incident2.refract(y, f32(1.5)), Vec3A{}, e)
}

// tests/vec3.rs:2056 test_clamp_length, :2076 test_clamp_length_max, :2090
// test_clamp_length_min
fn check3a_clamp_length() {
	assert vec3a(f32(12), f32(16), f32(0)).clamp_length(f32(7), f32(10)) == vec3a(f32(6), f32(8), f32(0))
	assert vec3a(f32(2), f32(1), f32(0)).clamp_length(f32(0.5), f32(5)) == vec3a(f32(2), f32(1), f32(0))
	assert vec3a(f32(0.6), f32(0.8), f32(0)).clamp_length(f32(10), f32(20)) == vec3a(f32(6), f32(8), f32(0))
	assert vec3a(f32(12), f32(16), f32(0)).clamp_length_max(f32(10)) == vec3a(f32(6), f32(8), f32(0))
	assert vec3a(f32(2), f32(1), f32(0)).clamp_length_max(f32(5)) == vec3a(f32(2), f32(1), f32(0))
	assert vec3a(f32(2), f32(1), f32(0)).clamp_length_min(f32(0.5)) == vec3a(f32(2), f32(1), f32(0))
	assert vec3a(f32(0.6), f32(0.8), f32(0)).clamp_length_min(f32(10)) == vec3a(f32(6), f32(8), f32(0))
}

// tests/vec3.rs:2104 test_any_ortho, over vec3_float_test_vectors
// (support/macros.rs:233)
fn check3a_any_ortho() {
	eps := f32(2) * eps_of[f32]()
	mut vs := []Vec3A{}
	vs << vec3a(f32(1), f32(0), f32(0))
	vs << vec3a(f32(0), f32(1), f32(0))
	vs << vec3a(f32(0), f32(0), f32(1))
	vs << vec3a(f32(-1), f32(0), f32(0))
	vs << vec3a(f32(0), f32(-1), f32(0))
	vs << vec3a(f32(0), f32(0), f32(-1))
	vs << vec3a(f32(1), f32(1e-3), f32(0))
	vs << vec3a(f32(1), f32(1e-4), f32(0))
	vs << vec3a(f32(1), f32(1e-5), f32(0))
	vs << vec3a(f32(1), f32(1e-6), f32(0))
	vs << vec3a(f32(1), f32(1e-7), f32(0))
	vs << vec3a(f32(1), f32(1e-14), f32(0))
	vs << vec3a(f32(1), f32(1e-15), f32(0))
	vs << vec3a(f32(1), f32(1e-16), f32(0))
	vs << vec3a(f32(0.1), f32(0.2), f32(0.3))
	vs << vec3a(f32(0.2), f32(0.3), f32(0.4))
	vs << vec3a(f32(4), f32(-5), f32(6))
	vs << vec3a(f32(-2), f32(0.5), f32(-1))
	// Pathological cases from Pixar's "Building an Orthonormal Basis, Revisited"
	vs << vec3a(f32(0.00038527316), f32(0.00038460016), f32(-0.99999988079))
	vs << vec3a(f32(-0.00019813581), f32(-0.00008946839), f32(-0.99999988079))
	for v in vs {
		orthogonal := v.any_orthogonal_vector()
		assert orthogonal != Vec3A{} && orthogonal.is_finite()
		assert s_abs(v.dot(orthogonal)) < eps
		n := v.normalize()
		orthonormal := n.any_orthonormal_vector()
		assert orthonormal.is_normalized()
		assert s_abs(n.dot(orthonormal)) < eps
		a, b := n.any_orthonormal_pair()
		assert a.is_normalized() && s_abs(n.dot(a)) < eps
		assert b.is_normalized() && s_abs(n.dot(b)) < eps
		// Right-handed: a × b = n (glam's documented contract).
		assert approx3a(a.cross(b), n, f32(4) * eps)
	}
}

// tests/vec3.rs:2161 test_homogeneous
fn check3a_homogeneous() {
	v := vec3a(f32(1), f32(2), f32(3))
	assert v.to_homogeneous() == Vec4{f32(1), f32(2), f32(3), f32(1)}
	assert approx3a(v, vec3a_from_homogeneous(v.to_homogeneous()), glam_eps[f32]())
	assert vec3a_from_homogeneous(Vec4{f32(2), f32(4), f32(6), f32(2)}) == v
}

fn test_vec3a_const() {
	check3a_const()
}

fn test_vec3a_new() {
	check3a_new()
}

fn test_vec3a_zero_splat_map_with() {
	check3a_zero_splat_map_with()
}

fn test_vec3a_accessors() {
	check3a_accessors()
}

fn test_vec3a_dot_length_unsigned() {
	check3a_dot_length_unsigned()
}

fn test_vec3a_cross() {
	check3a_cross()
}

fn test_vec3a_ops() {
	check3a_ops()
}

fn test_vec3a_assign_ops() {
	check3a_assign_ops()
}

fn test_vec3a_min_max_and_positions() {
	check3a_min_max_and_positions()
}

fn test_vec3a_clamp_hmin_hmax() {
	check3a_clamp_hmin_hmax()
}

fn test_vec3a_eq_cmp() {
	check3a_eq_cmp()
}

fn test_vec3a_select_extend_slice_sum() {
	check3a_select_extend_slice_sum()
}

fn test_vec3a_swizzles() {
	check3a_swizzles()
}

fn test_vec3a_signed() {
	check3a_signed()
}

fn test_vec3a_normalize() {
	check3a_normalize()
}

fn test_vec3a_float_basics() {
	check3a_float_basics()
}

fn test_vec3a_copysign() {
	check3a_copysign()
}

fn test_vec3a_rounding() {
	check3a_rounding()
}

fn test_vec3a_lerp_move() {
	check3a_lerp_move()
}

fn test_vec3a_slerp() {
	check3a_slerp()
}

fn test_vec3a_rotate_axis() {
	check3a_rotate_axis()
}

fn test_vec3a_rotate_towards() {
	check3a_rotate_towards()
}

fn test_vec3a_finite_and_transcendentals() {
	check3a_finite_and_transcendentals()
}

fn test_vec3a_angles() {
	check3a_angles()
}

fn test_vec3a_clamp_length() {
	check3a_clamp_length()
}

fn test_vec3a_any_ortho() {
	check3a_any_ortho()
}

fn test_vec3a_homogeneous() {
	check3a_homogeneous()
}

// --- helpers (copied from vec3_test.v; V compiles each _test.v on its own) ---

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

fn eps_of[T]() T {
	$if T is f32 {
		return f32_epsilon
	} $else {
		return f64_epsilon
	}
}

// glam's `assert_approx_eq!` defaults to `f32::EPSILON` for every float type
// (support/macros.rs:35).
fn glam_eps[T]() T {
	return T(f32_epsilon)
}

fn approx3[T](a Vec3T[T], b Vec3T[T], eps T) bool {
	return a.abs_diff_eq(b, eps)
}

fn approx1[T](a T, b T, eps T) bool {
	d := a - b
	return (if d < 0 { -d } else { d }) <= eps
}

// impl_vec_float_normalize_tests (support/macros.rs), as for vec2

fn libm_bits(x f32) u32 {
	return libm.f32_to_bits(x)
}
