// Ports of glam 0.33.12's tests/vec3.rs (and tests/support/macros.rs) for
// Vec3, DVec3, IVec3, UVec3 and BVec3. Each glam macro is a generic helper
// here, run for every alias the glam macro is instantiated for. Not ported:
// Rust reference forms (`&a + b`, tests/vec3.rs:653 `test_ops_propagated`,
// :743 `test_assign_ops_propagation`, :953 `test_neg_propagation`),
// `should_panic!` / `should_glam_assert!` cases (V tests cannot catch a panic),
// `Hash` (`test_mask_hash`, `impl_vec3_eq_hash_tests`), `{:?}` Debug
// formatting, tuple conversions and the integer widths Bevy does not enable.
// `mod bvec3a`, `mod vec3a`, `test_to_vec3a` and `as_vec3a` are in vec3a_test.v.
//
// V compiles each `_test.v` file on its own, so the small helpers shared with
// vec2_test.v (`nan_of`, `inf_of`, …) are repeated here.
module math

import os
import volery.pkg.math.libm

// --- impl_bvec3_tests (tests/vec3.rs:6) ------------------------------------------

// tests/vec3.rs:8
fn test_mask_new() {
	assert BVec3{false, false, false} == bvec3(false, false, false)
	assert BVec3{true, false, false} == bvec3(true, false, false)
	assert BVec3{false, true, true} == bvec3(false, true, true)
	assert BVec3{false, true, false} == bvec3(false, true, false)
	assert BVec3{true, false, true} == bvec3(true, false, true)
	assert BVec3{true, true, true} == bvec3(true, true, true)
	assert BVec3{} == bvec3_false
}

// tests/vec3.rs:22
fn test_mask_from_array_bool() {
	assert bvec3(false, false, false) == bvec3_from_array([false, false, false]!)
	assert bvec3(true, false, false) == bvec3_from_array([true, false, false]!)
	assert bvec3(false, true, true) == bvec3_from_array([false, true, true]!)
	assert bvec3(false, true, false) == bvec3_from_array([false, true, false]!)
	assert bvec3(true, false, true) == bvec3_from_array([true, false, true]!)
	assert bvec3(true, true, true) == bvec3_from_array([true, true, true]!)
}

// tests/vec3.rs:49
fn test_mask_into_array_u32() {
	assert bvec3(false, false, false).to_u32_array() == [u32(0), 0, 0]!
	assert bvec3(true, false, false).to_u32_array() == [u32_max, 0, 0]!
	assert bvec3(false, true, true).to_u32_array() == [u32(0), u32_max, u32_max]!
	assert bvec3(false, true, false).to_u32_array() == [u32(0), u32_max, 0]!
	assert bvec3(true, false, true).to_u32_array() == [u32_max, 0, u32_max]!
	assert bvec3(true, true, true).to_u32_array() == [u32_max, u32_max, u32_max]!
}

// tests/vec3.rs:76
fn test_mask_into_array_bool() {
	assert bvec3(false, false, false).to_array() == [false, false, false]!
	assert bvec3(true, false, false).to_array() == [true, false, false]!
	assert bvec3(false, true, true).to_array() == [false, true, true]!
	assert bvec3(false, true, false).to_array() == [false, true, false]!
	assert bvec3(true, false, true).to_array() == [true, false, true]!
	assert bvec3(true, true, true).to_array() == [true, true, true]!
}

// tests/vec3.rs:103
fn test_mask_splat() {
	assert bvec3_splat(false) == bvec3(false, false, false)
	assert bvec3_splat(true) == bvec3(true, true, true)
}

// tests/vec3.rs:108
fn test_mask_bitmask() {
	assert bvec3(false, false, false).bitmask() == 0b000
	assert bvec3(true, false, false).bitmask() == 0b001
	assert bvec3(false, true, true).bitmask() == 0b110
	assert bvec3(false, true, false).bitmask() == 0b010
	assert bvec3(true, false, true).bitmask() == 0b101
	assert bvec3(true, true, true).bitmask() == 0b111
}

// tests/vec3.rs:117
fn test_mask_any() {
	assert bvec3(false, false, false).any() == false
	assert bvec3(true, false, false).any() == true
	assert bvec3(false, true, false).any() == true
	assert bvec3(false, false, true).any() == true
}

// tests/vec3.rs:124
fn test_mask_all() {
	assert bvec3(true, true, true).all() == true
	assert bvec3(false, true, true).all() == false
	assert bvec3(true, false, true).all() == false
	assert bvec3(true, true, false).all() == false
}

// tests/vec3.rs:131
fn test_mask_and() {
	assert bvec3(false, false, false).bitand(bvec3(false, false, false)).bitmask() == 0b000
	assert bvec3(true, true, true).bitand(bvec3(true, true, true)).bitmask() == 0b111
	assert bvec3(true, false, true).bitand(bvec3(false, true, false)).bitmask() == 0b000
	assert bvec3(true, false, true).bitand(bvec3(true, true, true)).bitmask() == 0b101
	mut mask := bvec3(true, true, false)
	mask = mask.bitand(bvec3(true, false, false))
	assert mask.bitmask() == 0b001
}

// tests/vec3.rs:209
fn test_mask_or() {
	assert bvec3(false, false, false).bitor(bvec3(false, false, false)).bitmask() == 0b000
	assert bvec3(true, true, true).bitor(bvec3(true, true, true)).bitmask() == 0b111
	assert bvec3(true, false, true).bitor(bvec3(false, true, false)).bitmask() == 0b111
	assert bvec3(true, false, true).bitor(bvec3(true, false, true)).bitmask() == 0b101
	mut mask := bvec3(true, true, false)
	mask = mask.bitor(bvec3(true, false, false))
	assert mask.bitmask() == 0b011
}

// tests/vec3.rs:287
fn test_mask_xor() {
	assert bvec3(false, false, false).bitxor(bvec3(false, false, false)).bitmask() == 0b000
	assert bvec3(true, true, true).bitxor(bvec3(true, true, true)).bitmask() == 0b000
	assert bvec3(true, false, true).bitxor(bvec3(false, true, false)).bitmask() == 0b111
	assert bvec3(true, false, true).bitxor(bvec3(true, false, true)).bitmask() == 0b000
	mut mask := bvec3(true, true, false)
	mask = mask.bitxor(bvec3(true, false, false))
	assert mask.bitmask() == 0b010
}

// tests/vec3.rs:365
fn test_mask_not() {
	assert bvec3(false, false, false).not().bitmask() == 0b111
	assert bvec3(true, true, true).not().bitmask() == 0b000
	assert bvec3(true, false, true).not().bitmask() == 0b010
	assert bvec3(false, true, false).not().bitmask() == 0b101
}

// tests/vec3.rs:377 (Display only)
fn test_mask_fmt() {
	assert bvec3(true, false, false).str() == '[true, false, false]'
}

// tests/vec3.rs:390
fn test_mask_eq() {
	a := bvec3(true, false, true)
	b := bvec3(true, false, true)
	c := bvec3(false, true, true)
	assert a == b
	assert b == a
	assert a != c
	assert b != c
}

// tests/vec3.rs:401
fn test_mask_test() {
	a := bvec3(true, false, true)
	assert a.test(0) == true
	assert a.test(1) == false
	assert a.test(2) == true
	b := bvec3(false, true, false)
	assert b.test(0) == false
	assert b.test(1) == true
	assert b.test(2) == false
}

// tests/vec3.rs:415
fn test_mask_set() {
	mut a := bvec3(false, true, false)
	a.set(0, true)
	assert a.test(0) == true
	a.set(1, false)
	assert a.test(1) == false
	a.set(2, true)
	assert a.test(2) == true
	mut b := bvec3(true, false, true)
	b.set(0, false)
	assert b.test(0) == false
	b.set(1, true)
	assert b.test(1) == true
	b.set(2, false)
	assert b.test(2) == false
}

// tests/vec3.rs:2210
fn test_mask_align() {
	assert sizeof(BVec3) == 3
}

// --- impl_vec3_tests (tests/vec3.rs:467; all four element types) -----------------

fn v3[T](x T, y T, z T) Vec3T[T] {
	return Vec3T[T]{x, y, z}
}

fn s3[T](v T) Vec3T[T] {
	return Vec3T[T]{v, v, v}
}

// tests/vec3.rs:469
fn check_const[T]() {
	v0 := s3(T(1))
	v1 := v3(T(1), T(2), T(3))
	assert v0.to_array() == [T(1), T(1), T(1)]!
	assert v1.to_array() == [T(1), T(2), T(3)]!
}

fn test_const() {
	check_const[f32]()
	check_const[f64]()
	check_const[i32]()
	check_const[u32]()
	assert vec3_from_array([f32(1), 2, 3]!) == vec3(1, 2, 3)
	assert dvec3_from_array([f64(1), 2, 3]!) == dvec3(1, 2, 3)
	assert ivec3_from_array([i32(1), 2, 3]!) == ivec3(1, 2, 3)
	assert uvec3_from_array([u32(1), 2, 3]!) == uvec3(1, 2, 3)
	assert vec3_splat(1) == vec3(1, 1, 1) && dvec3_splat(1) == dvec3(1, 1, 1)
	assert ivec3_splat(1) == ivec3(1, 1, 1) && uvec3_splat(1) == uvec3(1, 1, 1)
}

// tests/vec3.rs:478
fn test_vec3_consts() {
	assert vec3_zero == vec3(0, 0, 0) && dvec3_zero == dvec3(0, 0, 0)
		&& ivec3_zero == ivec3(0, 0, 0) && uvec3_zero == uvec3(0, 0, 0)
	assert vec3_one == vec3(1, 1, 1) && dvec3_one == dvec3(1, 1, 1)
		&& ivec3_one == ivec3(1, 1, 1) && uvec3_one == uvec3(1, 1, 1)
	assert vec3_x == vec3(1, 0, 0) && dvec3_x == dvec3(1, 0, 0) && ivec3_x == ivec3(1, 0, 0)
		&& uvec3_x == uvec3(1, 0, 0)
	assert vec3_y == vec3(0, 1, 0) && dvec3_y == dvec3(0, 1, 0) && ivec3_y == ivec3(0, 1, 0)
		&& uvec3_y == uvec3(0, 1, 0)
	assert vec3_z == vec3(0, 0, 1) && dvec3_z == dvec3(0, 0, 1) && ivec3_z == ivec3(0, 0, 1)
		&& uvec3_z == uvec3(0, 0, 1)
	assert vec3_min == vec3(f32_min, f32_min, f32_min)
	assert dvec3_min == dvec3(f64_min, f64_min, f64_min)
	assert ivec3_min == ivec3(i32_min, i32_min, i32_min) && uvec3_min == uvec3(0, 0, 0)
	assert vec3_max == vec3(f32_max, f32_max, f32_max)
	assert dvec3_max == dvec3(f64_max, f64_max, f64_max)
	assert ivec3_max == ivec3(i32_max, i32_max, i32_max)
	assert uvec3_max == uvec3(u32_max, u32_max, u32_max)
	assert vec3_neg_one == vec3(-1, -1, -1) && ivec3_neg_one == ivec3(-1, -1, -1)
	assert vec3_neg_x == vec3(-1, 0, 0) && vec3_neg_y == vec3(0, -1, 0)
		&& vec3_neg_z == vec3(0, 0, -1)
	assert ivec3_neg_x == ivec3(-1, 0, 0) && ivec3_neg_y == ivec3(0, -1, 0)
		&& ivec3_neg_z == ivec3(0, 0, -1)
	assert vec3_axes == [vec3_x, vec3_y, vec3_z]!
	assert uvec3_axes == [uvec3_x, uvec3_y, uvec3_z]!
}

// tests/vec3.rs:488
fn check_new[T]() {
	v := v3(T(1), T(2), T(3))
	assert v.x == T(1)
	assert v.y == T(2)
	assert v.z == T(3)
	a := [T(1), T(2), T(3)]!
	assert v.to_array() == a
	assert v3(T(1), T(0), T(0)) == Vec3T[T]{T(1), T(0), T(0)}
}

fn test_new() {
	check_new[f32]()
	check_new[f64]()
	check_new[i32]()
	check_new[u32]()
	// From<BVec3> (tests/vec3.rs:514)
	assert vec3(1, 0, 0) == bvec3(true, false, false).as_vec3()
	assert dvec3(0, 1, 0) == bvec3(false, true, false).as_dvec3()
	assert ivec3(0, 0, 1) == bvec3(false, false, true).as_ivec3()
	assert uvec3(1, 0, 0) == bvec3(true, false, false).as_uvec3()
	assert vec3(1, 0, 0) == vec3_x && vec3(0, 1, 0) == vec3_y && vec3(0, 0, 1) == vec3_z
}

// tests/vec3.rs:544 (Display only)
fn test_fmt() {
	assert vec3(1, 2, 3).str() == '[1, 2, 3]'
	assert dvec3(1, 2, 3).str() == '[1, 2, 3]'
	assert ivec3(1, 2, 3).str() == '[1, 2, 3]'
	assert uvec3(1, 2, 3).str() == '[1, 2, 3]'
}

// tests/vec3.rs:563 test_zero, :569 test_splat, :574 test_map, :580 test_with
fn check_zero_splat_map_with[T]() {
	assert Vec3T[T]{} == v3(T(0), T(0), T(0))
	assert s3(T(1)) == v3(T(1), T(1), T(1))
	v := v3(T(1), T(2), T(3))
	assert v.map(fn (n T) T {
		return n + T(3)
	}) == v + s3(T(3))
	assert v.map(fn (_ T) T {
		return T(0)
	}) == Vec3T[T]{}
	assert v3(T(1), T(0), T(0)) == Vec3T[T]{}.with_x(T(1))
	assert v3(T(0), T(1), T(0)) == Vec3T[T]{}.with_y(T(1))
	assert v3(T(0), T(0), T(1)) == Vec3T[T]{}.with_z(T(1))
}

fn test_zero_splat_map_with() {
	check_zero_splat_map_with[f32]()
	check_zero_splat_map_with[f64]()
	check_zero_splat_map_with[i32]()
	check_zero_splat_map_with[u32]()
}

// tests/vec3.rs:586
fn check_accessors[T]() {
	mut a := Vec3T[T]{}
	a.x = T(1)
	a.y = T(2)
	a.z = T(3)
	assert a == v3(T(1), T(2), T(3))
	mut b := Vec3T[T]{}
	b.set(0, T(1))
	b.set(1, T(2))
	b.set(2, T(3))
	assert b.get(0) == T(1)
	assert b.get(1) == T(2)
	assert b.get(2) == T(3)
	assert b == v3(T(1), T(2), T(3))
}

fn test_accessors() {
	check_accessors[f32]()
	check_accessors[f64]()
	check_accessors[i32]()
	check_accessors[u32]()
}

// tests/vec3.rs:606 test_dot_unsigned, :618 test_length_squared_unsigned
fn check_dot_length_unsigned[T]() {
	x := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))
	z := v3(T(0), T(0), T(1))
	assert x.dot(x) == T(1)
	assert x.dot(y) == T(0)
	assert v3(T(0), T(4), T(6)).dot_into_vec(v3(T(3), T(2), T(1))) == s3(T(14))
	assert x.mul_scalar(T(2)).length_squared() == T(4)
	assert z.mul_scalar(T(4)).length_squared() == T(16)
}

fn test_dot_unsigned() {
	check_dot_length_unsigned[f32]()
	check_dot_length_unsigned[f64]()
	check_dot_length_unsigned[i32]()
	check_dot_length_unsigned[u32]()
}

// tests/vec3.rs:625
fn check_cross[T]() {
	x := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))
	z := v3(T(0), T(0), T(1))
	assert y == z.cross(x)
	assert z == x.cross(y)
}

fn test_cross() {
	check_cross[f32]()
	check_cross[f64]()
	check_cross[i32]()
	check_cross[u32]()
}

// tests/vec3.rs:633
fn check_ops[T]() {
	a := v3(T(2), T(4), T(8))
	assert a + a == v3(T(4), T(8), T(16))
	assert s3(T(0)) + a == v3(T(2), T(4), T(8))
	assert a - a == v3(T(0), T(0), T(0))
	assert s3(T(16)) - a == v3(T(14), T(12), T(8))
	assert a * a == v3(T(4), T(16), T(64))
	assert a.mul_scalar(T(2)) == v3(T(4), T(8), T(16))
	assert s3(T(2)) * a == v3(T(4), T(8), T(16))
	assert a / a == v3(T(1), T(1), T(1))
	assert a.div_scalar(T(2)) == v3(T(1), T(2), T(4))
	assert s3(T(8)) / a == v3(T(4), T(2), T(1))
	assert a % a == v3(T(0), T(0), T(0))
	assert a % a.sub_scalar(T(1)) == v3(T(0), T(1), T(1))
	assert a.rem_scalar(T(1)) == v3(T(0), T(0), T(0))
	assert a.rem_scalar(T(3)) == v3(T(2), T(1), T(2))
	assert s3(T(17)) % a == v3(T(1), T(1), T(1))
	assert a.rem_scalar(T(8)) == v3(T(2), T(4), T(0))
}

fn test_ops() {
	check_ops[f32]()
	check_ops[f64]()
	check_ops[i32]()
	check_ops[u32]()
}

// tests/vec3.rs:709
fn check_assign_ops[T]() {
	a := v3(T(1), T(2), T(3))
	mut b := a
	b = b.add_scalar(T(2))
	assert b == v3(T(3), T(4), T(5))
	b = b.sub_scalar(T(2))
	assert b == v3(T(1), T(2), T(3))
	b = b.mul_scalar(T(2))
	assert b == v3(T(2), T(4), T(6))
	b = b.div_scalar(T(2))
	assert b == v3(T(1), T(2), T(3))
	b = b.rem_scalar(T(2))
	assert b == v3(T(1), T(0), T(1))
	b = a
	b += a
	assert b == v3(T(2), T(4), T(6))
	b -= a
	assert b == v3(T(1), T(2), T(3))
	b *= a
	assert b == v3(T(1), T(4), T(9))
	b /= a
	assert b == v3(T(1), T(2), T(3))
	b = b.mul_scalar(T(2))
	assert b == v3(T(2), T(4), T(6))
	b = b.div_scalar(T(2))
	assert b == v3(T(1), T(2), T(3))
	b = b % b.add_scalar(T(1))
	assert b == v3(T(1), T(2), T(3))
	b = b % b
	assert b == v3(T(0), T(0), T(0))
}

fn test_assign_ops() {
	check_assign_ops[f32]()
	check_assign_ops[f64]()
	check_assign_ops[i32]()
	check_assign_ops[u32]()
}

// tests/vec3.rs:784 test_min_max, :793 test_min_position_max_position,
// :836 test_sum_product
fn check_min_max_and_positions[T]() {
	a := v3(T(3), T(5), T(1))
	b := v3(T(4), T(2), T(6))
	assert a.min(b) == v3(T(3), T(2), T(1))
	assert b.min(a) == v3(T(3), T(2), T(1))
	assert a.max(b) == v3(T(4), T(5), T(6))
	assert b.max(a) == v3(T(4), T(5), T(6))
	p := v3(T(1), T(2), T(3))
	q := v3(T(1), T(1), T(1))
	r := v3(T(3), T(2), T(1))
	s := v3(T(1), T(2), T(1))
	t := v3(T(1), T(0), T(1))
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
	d := v3(T(2), T(3), T(5))
	assert d.element_sum() == T(10)
	assert d.element_product() == T(30)
}

fn test_min_max() {
	check_min_max_and_positions[f32]()
	check_min_max_and_positions[f64]()
	check_min_max_and_positions[i32]()
	check_min_max_and_positions[u32]()
}

// tests/vec3.rs:811 test_clamp, :827 test_hmin_hmax
fn check_clamp_hmin_hmax[T]() {
	min := v3(T(1), T(3), T(3))
	max := v3(T(6), T(8), T(8))
	assert v3(T(0), T(0), T(0)).clamp(min, max) == v3(T(1), T(3), T(3))
	assert v3(T(2), T(2), T(2)).clamp(min, max) == v3(T(2), T(3), T(3))
	assert v3(T(4), T(5), T(5)).clamp(min, max) == v3(T(4), T(5), T(5))
	assert v3(T(6), T(6), T(6)).clamp(min, max) == v3(T(6), T(6), T(6))
	assert v3(T(7), T(7), T(7)).clamp(min, max) == v3(T(6), T(7), T(7))
	assert v3(T(9), T(9), T(9)).clamp(min, max) == v3(T(6), T(8), T(8))
	assert v3(T(1), T(2), T(3)).min_element() == T(1)
	assert v3(T(3), T(1), T(2)).min_element() == T(1)
	assert v3(T(2), T(3), T(1)).min_element() == T(1)
	assert v3(T(1), T(2), T(3)).max_element() == T(3)
	assert v3(T(3), T(1), T(2)).max_element() == T(3)
	assert v3(T(2), T(3), T(1)).max_element() == T(3)
}

fn test_clamp() {
	check_clamp_hmin_hmax[f32]()
	check_clamp_hmin_hmax[f64]()
	check_clamp_hmin_hmax[i32]()
	check_clamp_hmin_hmax[u32]()
}

// tests/vec3.rs:842 test_eq, :852 test_cmp
fn check_eq_cmp[T]() {
	a := v3(T(1), T(1), T(1))
	b := v3(T(1), T(2), T(3))
	assert a.cmpeq(a).all()
	assert b.cmpeq(b).all()
	assert a.cmpne(b).any()
	assert b.cmpne(a).any()
	assert b.cmpeq(a).any()
	assert !BVec3{}.any()
	assert !BVec3{}.all()
	assert BVec3{}.bitmask() == 0x0
	p := v3(T(1), T(1), T(1))
	q := v3(T(2), T(2), T(2))
	c := v3(T(1), T(1), T(2))
	d := v3(T(2), T(1), T(1))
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

fn test_eq_cmp() {
	check_eq_cmp[f32]()
	check_eq_cmp[f64]()
	check_eq_cmp[i32]()
	check_eq_cmp[u32]()
}

// tests/vec3.rs:878 test_extend_truncate, :886 test_select, :907
// test_to_from_slice, :922 test_sum, :928 test_product
fn check_select_extend_slice_sum[T]() {
	a := v3(T(1), T(2), T(3))
	b4 := a.extend(T(4))
	assert b4 == Vec4T[T]{T(1), T(2), T(3), T(4)}
	assert b4.x == T(1) && b4.w == T(4)
	assert Vec3T[T]{b4.x, b4.y, b4.z}.truncate() == Vec2T[T]{T(1), T(2)}
	assert a.truncate().extend(T(3)) == a
	b := v3(T(4), T(5), T(6))
	assert vec3_select(bvec3(true, true, true), a, b) == v3(T(1), T(2), T(3))
	assert vec3_select(bvec3(true, false, true), a, b) == v3(T(1), T(5), T(3))
	assert vec3_select(bvec3(false, true, false), a, b) == v3(T(4), T(2), T(6))
	assert vec3_select(bvec3(false, false, false), a, b) == v3(T(4), T(5), T(6))
	mut s := []T{len: 3}
	a.write_to_slice(mut s)
	assert vec3t_from_slice(s) == a
	mut big := []T{len: 17}
	a.write_to_slice(mut big)
	assert vec3t_from_slice(big[..3]) == a
	assert big[3..] == []T{len: 14}
	one := s3(T(1))
	assert vec3_sum([one, one]) == one + one
	two := s3(T(2))
	assert vec3_product([two, two]) == two * two
}

fn test_select_extend_slice_sum_product() {
	check_select_extend_slice_sum[f32]()
	check_select_extend_slice_sum[f64]()
	check_select_extend_slice_sum[i32]()
	check_select_extend_slice_sum[u32]()
	assert vec3_from_slice([f32(1), 2, 3]) == vec3(1, 2, 3)
	assert dvec3_from_slice([f64(1), 2, 3]) == dvec3(1, 2, 3)
	assert ivec3_from_slice([i32(1), 2, 3]) == ivec3(1, 2, 3)
	assert uvec3_from_slice([u32(1), 2, 3]) == uvec3(1, 2, 3)
}

// Swizzles Bevy uses (spec §3.2); glam's generated tests/swizzles_*.rs
// exercise the full set.
fn check_swizzles[T]() {
	a := v3(T(1), T(2), T(3))
	assert a.xy() == Vec2T[T]{T(1), T(2)}
	assert a.xz() == Vec2T[T]{T(1), T(3)}
	assert a.yx() == Vec2T[T]{T(2), T(1)}
	assert a.yz() == Vec2T[T]{T(2), T(3)}
	assert a.zy() == Vec2T[T]{T(3), T(2)}
	assert a.xyz() == a
	assert a.xzy() == v3(T(1), T(3), T(2))
	assert a.yzx() == v3(T(2), T(3), T(1))
	assert a.zxy() == v3(T(3), T(1), T(2))
}

fn test_swizzles() {
	check_swizzles[f32]()
	check_swizzles[f64]()
	check_swizzles[i32]()
	check_swizzles[u32]()
}

// glam's per-type `test_align` (tests/vec3.rs:2234, 2378, 2785, 2827)
fn test_align() {
	assert sizeof(Vec3) == 12
	assert sizeof(DVec3) == 24
	assert sizeof(IVec3) == 12
	assert sizeof(UVec3) == 12
}

// --- impl_vec3_signed_tests (tests/vec3.rs:936; f32, f64, i32) --------------------

fn check_signed[T]() {
	one := s3(T(1))
	zero := Vec3T[T]{}
	// test_neg (tests/vec3.rs:940)
	assert v3(T(1), T(2), T(3)).neg() == v3(T(-1), T(-2), T(-3))
	// test_is_negative_bitmask (:958)
	assert zero.is_negative_bitmask() == 0b000
	assert one.is_negative_bitmask() == 0b000
	assert one.neg().is_negative_bitmask() == 0b111
	assert v3(T(-1), T(2), T(3)).is_negative_bitmask() == 0b001
	assert v3(T(8), T(3), T(1)).is_negative_bitmask() == 0b000
	assert v3(T(1), T(5), T(-3)).is_negative_bitmask() == 0b100
	assert v3(T(3), T(-4), T(1)).is_negative_bitmask() == 0b010
	assert v3(T(-2), T(6), T(-5)).is_negative_bitmask() == 0b101
	// test_is_negative_mask (:984)
	assert zero.is_negative_mask() == bvec3(false, false, false)
	assert one.is_negative_mask() == bvec3(false, false, false)
	assert one.neg().is_negative_mask() == bvec3(true, true, true)
	assert v3(T(-1), T(2), T(3)).is_negative_mask() == bvec3(true, false, false)
	assert v3(T(8), T(3), T(1)).is_negative_mask() == bvec3(false, false, false)
	assert v3(T(1), T(5), T(-3)).is_negative_mask() == bvec3(false, false, true)
	assert v3(T(3), T(-4), T(1)).is_negative_mask() == bvec3(false, true, false)
	assert v3(T(-2), T(6), T(-5)).is_negative_mask() == bvec3(true, false, true)
	// test_abs (:1019)
	assert zero.abs() == zero
	assert one.abs() == one
	assert one.neg().abs() == one
	// test_dot_signed (:1025)
	x := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))
	z := v3(T(0), T(0), T(1))
	assert x.dot(x) == T(1)
	assert x.dot(y) == T(0)
	assert z.dot(z.neg()) == T(-1)
	// test_length_squared_signed (:1034)
	assert y.mul_scalar(T(-3)).length_squared() == T(9)
	assert v3(T(2), T(3), T(4)).length_squared() == T(2 * 2 + 3 * 3 + 4 * 4)
	assert x.distance_squared(y) == T(2)
	assert x.mul_scalar(T(2)).distance_squared(z.mul_scalar(T(-3))) == T(13)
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

fn test_signed() {
	check_signed[f32]()
	check_signed[f64]()
	check_signed[i32]()
}

// test_neg (tests/vec3.rs:943): signed zeros for the float types
fn test_neg_signed_zero() {
	n := vec3(0, 0, 0).neg()
	assert libm_bits(n.x) == 0x8000_0000 && libm_bits(n.y) == 0x8000_0000
		&& libm_bits(n.z) == 0x8000_0000
	m := vec3(-0.0, 0.0, 0.0).neg()
	assert libm_bits(m.x) == 0 && libm_bits(m.y) == 0x8000_0000 && libm_bits(m.z) == 0x8000_0000
	d := dvec3(-0.0, 0.0, 0.0).neg()
	assert libm.f64_to_bits(d.x) == 0 && libm.f64_to_bits(d.y) == u64(0x8000_0000_0000_0000)
}

// --- impl_vec3_signed_integer_tests (:1071) and unsigned (:1176) ------------------

// tests/vec3.rs:1075
fn test_signum_int() {
	assert ivec3_zero.signum() == ivec3_zero
	assert ivec3_one.signum() == ivec3_one
	assert ivec3_one.neg().signum() == ivec3_one.neg()
}

// tests/vec3.rs:1081-1119 (i32) and :1180-1211 (u32)
fn test_checked_ops_int() {
	// IVec3
	assert ivec3_max.checked_add(ivec3_one) == none
	assert ivec3_max.checked_add(ivec3_x) == none
	assert ivec3_max.checked_add(ivec3_y) == none
	assert ivec3_max.checked_add(ivec3_z) == none
	assert ivec3_max.checked_add(ivec3_zero)? == ivec3_max
	assert ivec3_min.checked_sub(ivec3_one) == none
	assert ivec3_min.checked_sub(ivec3_x) == none
	assert ivec3_min.checked_sub(ivec3_y) == none
	assert ivec3_min.checked_sub(ivec3_z) == none
	assert ivec3_min.checked_sub(ivec3_zero)? == ivec3_min
	assert ivec3_min.checked_mul(ivec3_min) == none
	assert ivec3_max.checked_mul(ivec3_min) == none
	assert ivec3_min.checked_mul(ivec3_max) == none
	assert ivec3_max.checked_mul(ivec3_max) == none
	assert ivec3_zero.checked_mul(ivec3_min)? == ivec3_zero
	assert ivec3_max.checked_mul(ivec3_zero)? == ivec3_zero
	assert ivec3_min.checked_mul(ivec3_one)? == ivec3_min
	assert ivec3_max.checked_mul(ivec3_one)? == ivec3_max
	assert ivec3_zero.checked_mul(ivec3_zero)? == ivec3_zero
	assert ivec3_one.checked_mul(ivec3_one)? == ivec3_one
	assert ivec3_min.checked_div(ivec3_zero) == none
	assert ivec3_max.checked_div(ivec3_zero) == none
	assert ivec3_max.checked_div(ivec3_x) == none
	assert ivec3_max.checked_div(ivec3_y) == none
	assert ivec3_max.checked_div(ivec3_z) == none
	assert ivec3_zero.checked_div(ivec3_one)? == ivec3_zero
	assert ivec3_min.checked_div(ivec3_one)? == ivec3_min
	assert ivec3_max.checked_div(ivec3_one)? == ivec3_max
	// UVec3
	assert uvec3_max.checked_add(uvec3_one) == none
	assert uvec3_max.checked_add(uvec3_x) == none
	assert uvec3_max.checked_add(uvec3_y) == none
	assert uvec3_max.checked_add(uvec3_z) == none
	assert uvec3_max.checked_add(uvec3_zero)? == uvec3_max
	assert uvec3_zero.checked_sub(uvec3_one) == none
	assert uvec3_zero.checked_sub(uvec3_x) == none
	assert uvec3_zero.checked_sub(uvec3_y) == none
	assert uvec3_zero.checked_sub(uvec3_z) == none
	assert uvec3_zero.checked_sub(uvec3_zero)? == uvec3_min
	assert uvec3_max.checked_mul(uvec3_max) == none
	assert uvec3_max.checked_mul(uvec3_zero)? == uvec3_zero
	assert uvec3_max.checked_mul(uvec3_one)? == uvec3_max
	assert uvec3_zero.checked_mul(uvec3_zero)? == uvec3_zero
	assert uvec3_one.checked_mul(uvec3_one)? == uvec3_one
	assert uvec3_max.checked_div(uvec3_zero) == none
	assert uvec3_max.checked_div(uvec3_x) == none
	assert uvec3_max.checked_div(uvec3_y) == none
	assert uvec3_max.checked_div(uvec3_z) == none
	assert uvec3_zero.checked_div(uvec3_one)? == uvec3_zero
	assert uvec3_max.checked_div(uvec3_one)? == uvec3_max
}

// tests/vec3.rs:1121 test_manhattan_distance, :1158 test_chebyshev_distance
// (i32), :1213 and :1242 (u32)
fn test_manhattan_chebyshev() {
	assert ivec3(3, 27, 98).manhattan_distance(ivec3(20, 65, 97)) == 56
	assert ivec3(8, 12, 12).manhattan_distance(ivec3(24, 56, 2)) == 70
	assert ivec3(-23, 2, -99).manhattan_distance(ivec3(22, -12, 24)) == 182
	assert ivec3(3, 27, 98).checked_manhattan_distance(ivec3(20, 65, 97))? == 56
	assert ivec3(8, 12, 12).checked_manhattan_distance(ivec3(24, 56, 2))? == 70
	assert ivec3(-23, 2, -99).checked_manhattan_distance(ivec3(22, -12, 24))? == 182
	assert ivec3(i32_min, i32_min, i32_min).checked_manhattan_distance(ivec3(i32_max,
		i32_max, i32_max)) == none
	assert ivec3(3, 27, 98).chebyshev_distance(ivec3(20, 65, 97)) == 38
	assert ivec3(8, 12, 12).chebyshev_distance(ivec3(24, 56, 2)) == 44
	assert ivec3(-23, 2, -99).chebyshev_distance(ivec3(22, -12, 24)) == 123
	assert uvec3(3, 27, 98).manhattan_distance(uvec3(20, 65, 97)) == 56
	assert uvec3(8, 12, 12).manhattan_distance(uvec3(24, 56, 2)) == 70
	assert uvec3(3, 27, 98).checked_manhattan_distance(uvec3(20, 65, 97))? == 56
	assert uvec3(8, 12, 12).checked_manhattan_distance(uvec3(24, 56, 2))? == 70
	assert uvec3(0, 0, 0).checked_manhattan_distance(uvec3(u32_max, u32_max, u32_max)) == none
	assert uvec3(3, 27, 98).chebyshev_distance(uvec3(20, 65, 97)) == 38
	assert uvec3(8, 12, 12).chebyshev_distance(uvec3(24, 56, 2)) == 44
	// The third component alone overflows the checked sum.
	assert uvec3(0, 0, 0).checked_manhattan_distance(uvec3(0, 1, u32_max)) == none
	assert uvec3(0, 0, 0).checked_manhattan_distance(uvec3(0, 0, u32_max))? == u32_max
}

// --- impl_vec_wrapping_saturating_tests (support/macros.rs:779, 931, 1125) -------

fn test_wrapping_int() {
	assert ivec3(i32_max, 0, 5).wrapping_add(ivec3(1, 2, 3)) == ivec3(i32_min, 2, 8)
	assert ivec3(i32_min, 4, 5).wrapping_sub(ivec3(1, 2, 3)) == ivec3(i32_max, 2, 2)
	assert ivec3(i32_max, 2, 5).wrapping_mul(ivec3(3, 2, 3)) == ivec3(i32(2147483645), 4, 15)
	assert ivec3(i32_max, 4, 5).wrapping_div(ivec3(3, 2, 3)) == ivec3(i32_max / 3, 2, 1)
	assert uvec3(u32_max, 0, 5).wrapping_add(uvec3(1, 2, 3)) == uvec3(0, 2, 8)
	assert uvec3(0, 4, 5).wrapping_sub(uvec3(1, 2, 3)) == uvec3(u32_max, 2, 2)
	assert uvec3(u32_max, 2, 5).wrapping_mul(uvec3(3, 2, 3)) == uvec3(u32(4294967293), 4, 15)
	assert uvec3(u32_max, 4, 5).wrapping_div(uvec3(3, 2, 3)) == uvec3(u32_max / 3, 2, 1)
}

fn test_saturating_int() {
	assert ivec3(i32_max, i32_min, 0).saturating_add(ivec3(1, -1, 0)) == ivec3(i32_max,
		i32_min, 0)
	assert ivec3(i32_min, i32_max, 0).saturating_sub(ivec3(1, -1, 0)) == ivec3(i32_min,
		i32_max, 0)
	assert ivec3(i32_max, i32_min, 0).saturating_mul(ivec3(2, 2, 0)) == ivec3(i32_max,
		i32_min, 0)
	assert ivec3(i32_max, i32_min, 0).saturating_div(ivec3(2, 2, 3)) == ivec3(i32_max / 2,
		i32_min / 2, 0)
	assert uvec3(u32_max, u32_max, 0).saturating_add(uvec3(1, u32_max, 0)) == uvec3(u32_max,
		u32_max, 0)
	assert uvec3(0, u32_max, 0).saturating_sub(uvec3(1, 1, 0)) == uvec3(0, u32_max - 1, 0)
	assert uvec3(u32_max, u32_max, 0).saturating_mul(uvec3(2, u32_max, 0)) == uvec3(u32_max,
		u32_max, 0)
	assert uvec3(u32_max, u32_max, 0).saturating_div(uvec3(2, u32_max, 3)) == uvec3(u32_max / 2,
		1, 0)
}

fn test_mixed_sign_int() {
	assert ivec3_max.checked_add_unsigned(uvec3_one) == none
	assert ivec3_neg_one.checked_add_unsigned(uvec3_one)? == ivec3_zero
	assert ivec3_min.checked_sub_unsigned(uvec3_one) == none
	assert ivec3_zero.checked_sub_unsigned(uvec3_one)? == ivec3_neg_one
	assert ivec3_max.wrapping_add_unsigned(uvec3_one) == ivec3_min
	assert ivec3_min.wrapping_sub_unsigned(uvec3_one) == ivec3_max
	assert ivec3_max.saturating_add_unsigned(uvec3_one) == ivec3_max
	assert ivec3_min.saturating_sub_unsigned(uvec3_one) == ivec3_min
	assert uvec3_max.checked_add_signed(ivec3_one) == none
	assert uvec3_one.checked_add_signed(ivec3_neg_one)? == uvec3_zero
	assert uvec3_max.wrapping_add_signed(ivec3_one) == uvec3_min
	assert uvec3_max.saturating_add_signed(ivec3_one) == uvec3_max
}

// impl_vec3_i32_try_from_tests (tests/vec3.rs:2466) and the u32 ones (:2490),
// for the enabled widths; dvec3 test_try_from (:2384)
fn test_try_from() {
	assert uvec3(1, 2, 3).try_into_ivec3()! == ivec3(1, 2, 3)
	if _ := uvec3(u32_max, 2, 3).try_into_ivec3() {
		assert false
	}
	if _ := uvec3(1, u32_max, 3).try_into_ivec3() {
		assert false
	}
	if _ := uvec3(1, 2, u32_max).try_into_ivec3() {
		assert false
	}
	assert ivec3(1, 2, 3).try_into_uvec3()! == uvec3(1, 2, 3)
	if _ := ivec3(-1, 2, 3).try_into_uvec3() {
		assert false
	}
	if _ := ivec3(1, -2, 3).try_into_uvec3() {
		assert false
	}
	if _ := ivec3(1, 2, -3).try_into_uvec3() {
		assert false
	}
	assert vec3(1, 2, 3).as_dvec3() == dvec3(1, 2, 3)
	assert ivec3(1, 2, 3).as_dvec3() == dvec3(1, 2, 3)
	assert uvec3(1, 2, 3).as_dvec3() == dvec3(1, 2, 3)
}

// tests/vec3.rs:2246 test_as (impl_as_from_vec / dvec / ivec / uvec, enabled types)
fn test_as() {
	assert vec3(-1, -2, -3).as_dvec3() == dvec3(-1, -2, -3)
	assert vec3(-1, -2, -3).as_ivec3() == ivec3(-1, -2, -3)
	assert vec3(1, 2, 3).as_uvec3() == uvec3(1, 2, 3)
	assert dvec3(-1, -2, -3).as_vec3() == vec3(-1, -2, -3)
	assert dvec3(-1, -2, -3).as_ivec3() == ivec3(-1, -2, -3)
	assert dvec3(1, 2, 3).as_uvec3() == uvec3(1, 2, 3)
	assert ivec3(-1, -2, -3).as_vec3() == vec3(-1, -2, -3)
	assert ivec3(-1, -2, -3).as_dvec3() == dvec3(-1, -2, -3)
	assert ivec3(1, 2, 3).as_uvec3() == uvec3(1, 2, 3)
	assert uvec3(1, 2, 3).as_vec3() == vec3(1, 2, 3)
	assert uvec3(1, 2, 3).as_dvec3() == dvec3(1, 2, 3)
	assert uvec3(1, 2, 3).as_ivec3() == ivec3(1, 2, 3)
	// Rust's `as` saturates float to integer (not tested by glam; Volery's guarantee).
	assert vec3(f32_nan, 1e20, -1e20).as_ivec3() == ivec3(0, i32_max, i32_min)
	assert vec3(-5, 3.9, 1e20).as_uvec3() == uvec3(0, 3, u32_max)
}

// impl_vec3_scalar_shift_op_tests, impl_vec3_shift_op_tests,
// impl_vec3_scalar_bit_op_tests, impl_vec3_bit_op_tests (tests/vec3.rs:2171-2205)
fn check_shift_bit_ops[T](t_min int, t_max int) {
	for x in t_min .. t_max {
		for y in t_min .. t_max {
			for z in t_min .. t_max {
				lhs := v3(T(x), T(y), T(z))
				for rhs in 0 .. 2 {
					assert lhs.shl_scalar(rhs) == v3(T(x) << u32(rhs), T(y) << u32(rhs), T(z) << u32(rhs))
					assert lhs.shr_scalar(rhs) == v3(T(x) >> u32(rhs), T(y) >> u32(rhs), T(z) >> u32(rhs))
				}
				// Expected values via int operations: the same low 32 bits for
				// these ranges (V's checker cannot type `&` on a bare T here).
				for rhs in t_min .. t_max {
					r := T(rhs)
					assert lhs.bitand_scalar(r) == v3(T(x & rhs), T(y & rhs), T(z & rhs))
					assert lhs.bitor_scalar(r) == v3(T(x | rhs), T(y | rhs), T(z | rhs))
					assert lhs.bitxor_scalar(r) == v3(T(x ^ rhs), T(y ^ rhs), T(z ^ rhs))
				}
				assert lhs.not() == v3(T(~x), T(~y), T(~z))
				for x2 in t_min .. t_max {
					for y2 in t_min .. t_max {
						for z2 in t_min .. t_max {
							rhs := v3(T(x2), T(y2), T(z2))
							assert lhs.bitand(rhs) == v3(T(x & x2), T(y & y2), T(z & z2))
							assert lhs.bitor(rhs) == v3(T(x | x2), T(y | y2), T(z | z2))
							assert lhs.bitxor(rhs) == v3(T(x ^ x2), T(y ^ y2), T(z ^ z2))
						}
					}
				}
				// Shift by vectors with components 0..2 (glam's
				// shift_ivec3_by_ivec3 / shift_ivec3_by_uvec3).
				for x2 in 0 .. 2 {
					for y2 in 0 .. 2 {
						for z2 in 0 .. 2 {
							iv := ivec3(i32(x2), i32(y2), i32(z2))
							uv := uvec3(u32(x2), u32(y2), u32(z2))
							shl := v3(T(x) << u32(x2), T(y) << u32(y2), T(z) << u32(z2))
							shr := v3(T(x) >> u32(x2), T(y) >> u32(y2), T(z) >> u32(z2))
							assert lhs.shl_ivec3(iv) == shl
							assert lhs.shr_ivec3(iv) == shr
							assert lhs.shl_uvec3(uv) == shl
							assert lhs.shr_uvec3(uv) == shr
						}
					}
				}
			}
		}
	}
}

fn test_vec3_shift_and_bit_ops() {
	check_shift_bit_ops[i32](-2, 2)
	check_shift_bit_ops[u32](0, 2)
}

// --- impl_vec3_float_tests (tests/vec3.rs:1262; f32, f64) -------------------------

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
fn check_normalize[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	max := s_max_value[T]()
	min_positive := min_positive_of[T]()
	fx := fn (x T) Vec3T[T] {
		return Vec3T[T]{x, T(0), T(0)}
	}
	y := Vec3T[T]{T(0), T(1), T(0)}
	assert fx(T(-42)).normalize() == fx(T(-1))
	assert fx(s_sqrt(max)).normalize() == fx(T(1))
	// test_normalize_no_glam_assert
	assert !fx(T(0)).normalize().is_finite()
	assert !fx(min_positive).normalize().is_finite()
	assert !fx(inf).normalize().is_finite()
	assert !fx(nan).normalize().is_finite()
	// test_try_normalize
	assert fx(T(-42)).try_normalize()? == fx(T(-1))
	assert fx(s_sqrt(max)).try_normalize()? == fx(T(1))
	// An array literal built from a local closure returning a generic struct
	// loses its element type inside a generic function (V bug, pinned in
	// spikes/v_capabilities/compile_test.v), so the list is typed explicitly.
	mut bads := []Vec3T[T]{}
	bads << fx(T(0))
	bads << fx(min_positive)
	bads << fx(inf)
	bads << fx(nan)
	bads << fx(max)
	bads << Vec3T[T]{max, max, T(0)}
	for bad in bads {
		assert bad.try_normalize() == none
		// test_normalize_or, test_normalize_or_zero
		assert bad.normalize_or(y) == y
		assert bad.normalize_or_zero() == Vec3T[T]{}
		// test_normalize_and_length
		n, l := bad.normalize_and_length()
		assert n == Vec3T[T]{T(1), T(0), T(0)} && l == T(0)
	}
	assert fx(T(-42)).normalize_or(y) == fx(T(-1))
	assert fx(T(-42)).normalize_or_zero() == fx(T(-1))
	n, l := fx(T(-42)).normalize_and_length()
	assert n == fx(T(-1)) && l == T(42)
	n2, l2 := fx(s_sqrt(max)).normalize_and_length()
	assert n2 == fx(T(1)) && l2 == s_sqrt(max)
}

fn test_normalize() {
	check_normalize[f32]()
	check_normalize[f64]()
}

// tests/vec3.rs:1267 test_nan, :1272 test_funcs, :1305 test_project_reject,
// :1328 test_project_reject_tiny, :1337 test_min_max_nan, :1378
// test_min_max_element_nan, :1400 test_clamp_nan, :1462 test_signum, :1500
// test_float_is_negative_bitmask, :1512 test_float_is_negative_mask
fn check_float_basics[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	nanv := s3(nan)
	assert nanv.is_nan()
	assert !nanv.is_finite()
	// test_funcs
	x := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))
	z := v3(T(0), T(0), T(1))
	assert y == z.cross(x)
	assert z == x.cross(y)
	assert x.mul_scalar(T(-2)).length() == T(2)
	assert y.mul_scalar(T(3)).length() == T(3)
	assert z.mul_scalar(T(-4)).length() == T(4)
	assert x.distance(y) == s_sqrt(T(2))
	assert x.mul_scalar(T(3)).distance(y.mul_scalar(T(-4))) == T(5)
	assert z.mul_scalar(T(-5)).distance(y.mul_scalar(T(12))) == T(13)
	assert x.mul_scalar(T(2)).normalize() == x
	assert v3(T(1), T(2), T(3)).dot(v3(T(4), T(5), T(6))) == T(1 * 4 + 2 * 5 + 3 * 6)
	l := s_sqrt(T(2) * T(2) + T(3) * T(3) + T(4) * T(4))
	assert v3(T(2), T(3), T(4)).length() == l
	assert v3(T(2), T(3), T(4)).length_recip() == T(1) / l
	assert v3(T(2), T(3), T(4)).normalize().is_normalized()
	assert approx3(v3(T(2), T(3), T(4)).div_scalar(l), v3(T(2), T(3), T(4)).normalize(),
		glam_eps[T]())
	assert v3(T(2), T(4), T(8)).recip() == v3(T(0.5), T(0.25), T(0.125))
	// test_project_reject
	assert v3(T(1), T(0), T(1)).project_onto(v3(T(0), T(0), T(2))) == z
	assert v3(T(1), T(0), T(1)).reject_from(v3(T(0), T(0), T(2))) == x
	assert v3(T(1), T(0), T(1)).project_onto_normalized(z) == z
	assert v3(T(1), T(0), T(1)).reject_from_normalized(z) == x
	// test_project_reject_tiny
	tiny := s3(T(1.0e-20))
	p := tiny.project_onto(tiny)
	assert p.is_finite(), p.str()
	assert approx3(p, tiny, T(1.0e-6))
	// test_min_max_nan and test_min_max_element_nan: glam's scalar-math rules
	zero := Vec3T[T]{}
	assert !nanv.min(zero).is_nan_mask().all()
	assert zero.min(nanv).is_nan_mask().all()
	assert nanv.min(nanv).is_nan_mask().all()
	assert !nanv.max(zero).is_nan_mask().all()
	assert zero.max(nanv).is_nan_mask().all()
	assert nanv.max(nanv).is_nan_mask().all()
	v := v3(T(3), T(2), nan)
	assert s_is_nan(v.min_element())
	assert s_is_nan(v.max_element())
	// test_clamp_nan (scalar-math rules)
	one := s3(T(1))
	assert nanv.clamp(one.neg(), one) == one.neg()
	assert nanv.clamp(nanv, one) == one
	assert nanv.clamp(one.neg(), nanv).is_nan_mask().all()
	// test_signum
	assert zero.signum() == one
	assert zero.neg().signum() == one.neg()
	assert one.signum() == one
	assert one.neg().signum() == one.neg()
	assert s3(inf).signum() == one
	assert s3(-inf).signum() == one.neg()
	assert nanv.signum().is_nan_mask().all()
	// test_float_is_negative_bitmask, test_float_is_negative_mask
	assert zero.is_negative_bitmask() == 0b000
	assert zero.neg().is_negative_bitmask() == 0b111
	assert v3(T(-1), T(2), T(3)).is_negative_bitmask() == 0b001
	assert v3(T(1), T(5), T(-3)).is_negative_bitmask() == 0b100
	assert v3(T(-2), T(6), T(-5)).is_negative_bitmask() == 0b101
	assert zero.neg().is_negative_mask() == bvec3(true, true, true)
	assert v3(T(3), T(-4), T(1)).is_negative_mask() == bvec3(false, true, false)
}

fn test_float_basics() {
	check_float_basics[f32]()
	check_float_basics[f64]()
	assert vec3_nan.is_nan() && dvec3_nan.is_nan()
	assert !vec3_infinity.is_finite() && !dvec3_neg_infinity.is_finite()
}

// tests/vec3.rs:1472
fn check_copysign[T]() {
	inf := inf_of[T]()
	zero := Vec3T[T]{}
	one := s3(T(1))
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
	assert s3(inf).copysign(one) == s3(inf)
	assert s3(inf).copysign(one.neg()) == s3(-inf)
	assert s3(-inf).copysign(one) == s3(inf)
	assert s3(-inf).copysign(one.neg()) == s3(-inf)
	nanv := s3(nan_of[T]())
	assert nanv.copysign(one).is_nan_mask().all()
	assert nanv.copysign(one.neg()).is_nan_mask().all()
}

fn test_copysign() {
	check_copysign[f32]()
	check_copysign[f64]()
}

// tests/vec3.rs:1551 test_round, :1575 test_floor, :1591 test_fract_gl, :1603
// test_fract, :1615 test_ceil, :1631 test_trunc
fn check_rounding[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	assert v3(T(1.35), T(0), T(0)).round().x == T(1)
	assert v3(T(0), T(1.5), T(0)).round().y == T(2)
	assert v3(T(0), T(0), T(-15.5)).round().z == T(-16)
	assert v3(T(0), T(0), T(0)).round().z == T(0)
	assert v3(T(0), T(21.1), T(0)).round().y == T(21)
	assert v3(T(0), T(11.123), T(0)).round().y == T(11)
	assert v3(T(0), T(11.499), T(0)).round().y == T(11)
	assert v3(T(0.5), T(-0.5), T(2.5)).round() == v3(T(1), T(-1), T(3))
	assert v3(T(-2.5), T(3.5), T(-3.5)).round() == v3(T(-3), T(4), T(-4))
	assert v3(-inf, inf, T(0)).round() == v3(-inf, inf, T(0))
	assert s_is_nan(v3(nan, T(0), T(0)).round().x)
	assert v3(T(1.35), T(1.5), T(-1.5)).floor() == v3(T(1), T(1), T(-2))
	assert v3(inf, -inf, T(0)).floor() == v3(inf, -inf, T(0))
	assert s_is_nan(v3(nan, T(0), T(0)).floor().x)
	assert v3(T(-2000000.123), T(10000000.123), T(1000.9)).floor() == v3(T(-2000001),
		T(10000000), T(1000))
	assert approx3(v3(T(1.35), T(1.5), T(-1.5)).fract_gl(), v3(T(0.35), T(0.5), T(0.5)),
		glam_eps[T]())
	assert approx3(v3(T(-200000.123), T(1000000.123), T(1000.9)).fract_gl(), v3(T(0.877),
		T(0.123), T(0.9)), T(0.002))
	assert approx3(v3(T(1.35), T(1.5), T(-1.5)).fract(), v3(T(0.35), T(0.5), T(-0.5)),
		glam_eps[T]())
	assert approx3(v3(T(-200000.123), T(1000000.123), T(1000.9)).fract(), v3(T(-0.123),
		T(0.123), T(0.9)), T(0.002))
	assert v3(T(1.35), T(1.5), T(-1.5)).ceil() == v3(T(2), T(2), T(-1))
	assert v3(inf, -inf, T(0)).ceil() == v3(inf, -inf, T(0))
	assert s_is_nan(v3(nan, T(0), T(0)).ceil().x)
	assert v3(T(-2000000.123), T(1000000.123), T(1000.9)).ceil() == v3(T(-2000000),
		T(1000001), T(1001))
	assert v3(T(1.35), T(1.5), T(-1.5)).trunc() == v3(T(1), T(1), T(-1))
	assert v3(inf, -inf, T(0)).trunc() == v3(inf, -inf, T(0))
	assert s_is_nan(v3(T(0), nan, T(0)).trunc().y)
	assert v3(T(-0.0), T(-2000000.123), T(10000000.123)).trunc() == v3(T(-0.0),
		T(-2000000), T(10000000))
}

fn test_rounding() {
	check_rounding[f32]()
	check_rounding[f64]()
}

// tests/vec3.rs:1647 test_lerp, :1655 test_lerp_big_difference, :1662
// test_lerp_monotonic, :1759 test_move_towards, :1864 test_midpoint
fn check_lerp_move[T]() {
	e := glam_eps[T]()
	v0 := s3(T(-1))
	v1 := s3(T(1))
	assert approx3(v0, v0.lerp(v1, T(0)), e)
	assert approx3(v1, v0.lerp(v1, T(1)), e)
	assert approx3(Vec3T[T]{}, v0.lerp(v1, T(0.5)), e)
	big := s3(T(-1e30))
	sixteen := s3(T(16))
	assert approx3(big, big.lerp(sixteen, T(0)), e)
	assert approx3(sixteen, big.lerp(sixteen, T(1)), e)
	assert approx3(v0, v0.lerp_monotonic(v1, T(0)), e)
	assert approx3(v1, v0.lerp_monotonic(v1, T(1)), e)
	assert approx3(Vec3T[T]{}, v0.lerp_monotonic(v1, T(0.5)), e)
	a := s3(T(0.1))
	assert a == a.lerp_monotonic(a, T(0.25))
	b := s3(T(0.1000001))
	mut prev := a.lerp_monotonic(b, T(0))
	for i in 1 .. 101 {
		s := T(i) / T(100)
		v := a.lerp_monotonic(b, s)
		assert v.cmpge(prev).all(), 'not monotonic at s = ${s}'
		prev = v
	}
	assert approx3(s3(T(-3)), v0.lerp_monotonic(v1, T(-1)), e)
	assert approx3(s3(T(3)), v0.lerp_monotonic(v1, T(2)), e)
	assert Vec3T[T]{} == big.lerp_monotonic(sixteen, T(1))
	max := s3(s_max_value[T]())
	assert Vec3T[T]{} == max.lerp(max.neg(), T(0.5))
	overflowed := max.lerp_monotonic(max.neg(), T(0.5))
	assert !overflowed.is_finite()
	assert !overflowed.is_nan()
	assert max.lerp_monotonic(max.neg(), T(0)).is_nan()
	assert approx3(v0, v0.move_towards(v1, T(0)), e)
	assert approx3(v1, v0.move_towards(v1, v0.distance(v1)), e)
	assert approx3(v1, v0.move_towards(v1, v0.distance(v1) + T(1)), e)
	v2_ := v3(T(-1.5), T(0), T(1))
	assert approx3(Vec3T[T]{}, v0.midpoint(v1), e)
	assert approx3(v3(T(-0.25), T(0.5), T(1)), v1.midpoint(v2_), e)
}

fn test_lerp_move_midpoint() {
	check_lerp_move[f32]()
	check_lerp_move[f64]()
}

// tests/vec3.rs:1703 test_slerp, :1724 test_slerp_extrapolate, :1734
// test_slerp_parallel, :1753 test_slerp_zero_length_no_glam_assert
fn check_slerp[T]() {
	e := glam_eps[T]()
	frac_1_sqrt_2 := T(0.707106781186547524400844362104849039)
	x := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))
	v0 := v3(T(1), T(2), T(3))
	v1 := v3(T(4), T(5), T(6))
	assert approx3(v0.slerp(v1, T(0)), v0, e)
	assert approx3(v0.slerp(v1, T(1)), v1, e)
	assert approx1(v0.slerp(v1, T(0.5)).length(), (v0.length() + v1.length()) / T(2), T(5e-7))
	assert approx1(v0.angle_between(v0.slerp(v1, T(0.5))) * T(2), v0.angle_between(v1),
		T(1e-5))
	assert approx3(v3(T(5), T(0), T(0)).slerp(v3(T(0), T(5), T(0)), T(0.5)), v3(T(5), T(5),
		T(0)).mul_scalar(frac_1_sqrt_2), T(1e-5))
	// test_slerp_extrapolate
	assert approx3(y.slerp(x, T(-1)), x.neg(), T(1e-6))
	assert approx3(y.slerp(x, T(2)), y.neg(), T(1e-6))
	assert approx3(y.slerp(x.mul_scalar(T(1.5)), T(-1)), x.neg().mul_scalar(T(0.5)), T(1e-6))
	assert approx3(y.slerp(x.mul_scalar(T(1.5)), T(2)), y.neg().mul_scalar(T(2)), T(1e-6))
	// test_slerp_parallel
	one := s3(T(1))
	assert approx3(one.slerp(s3(T(2)), T(0.5)), s3(T(1.5)), e)
	assert approx3(s3(T(2)).slerp(one, T(0.5)), s3(T(1.5)), e)
	assert approx3(y.slerp(y.neg(), T(0.5)), x, e)
	assert approx3(y.mul_scalar(T(1.5)).slerp(y.neg().mul_scalar(T(0.5)), T(0.5)), x, e)
	assert approx3(y.mul_scalar(T(0.5)).slerp(y.neg().mul_scalar(T(1.5)), T(0.5)), x, e)
	// test_slerp_zero_length_no_glam_assert
	zero := Vec3T[T]{}
	assert approx3(zero.slerp(zero, T(0.5)), zero, e)
	assert approx3(zero.slerp(one, T(0.5)), s3(T(0.5)), e)
	assert approx3(one.slerp(zero, T(0.5)), s3(T(0.5)), e)
}

fn test_slerp() {
	check_slerp[f32]()
	check_slerp[f64]()
}

// tests/vec3.rs:1767 test_rotate_axis
fn check_rotate_axis[T]() {
	e := glam_eps[T]()
	pi := T(3.14159265358979323846264338327950288)
	h := s_sqrt(T(2)) / T(2)
	x := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))
	z := v3(T(0), T(0), T(1))
	assert approx3(y, y.rotate_x(T(0)), e)
	assert approx3(z, y.rotate_x(pi / T(2)), e)
	assert approx3(v3(T(0), h, h), y.rotate_x(pi / T(4)), e)
	assert approx3(quatt_from_rotation_x[T](pi / T(4)).mul_vec3(y), y.rotate_x(pi / T(4)), e)
	assert approx3(x, x.rotate_y(T(0)), e)
	assert approx3(z.neg(), x.rotate_y(pi / T(2)), e)
	assert approx3(v3(h, T(0), -h), x.rotate_y(pi / T(4)), e)
	assert approx3(quatt_from_rotation_y[T](pi / T(4)).mul_vec3(y), y.rotate_y(pi / T(4)), e)
	assert approx3(x, x.rotate_z(T(0)), e)
	assert approx3(y, x.rotate_z(pi / T(2)), e)
	assert approx3(v3(-h, h, T(0)), y.rotate_z(pi / T(4)), e)
	assert approx3(quatt_from_rotation_z[T](pi / T(4)).mul_vec3(y), y.rotate_z(pi / T(4)), e)
	axis := s3(T(1)).normalize()
	assert approx3(x.neg(), x.neg().rotate_axis(axis, T(0)), e)
	assert approx3(y, x.rotate_axis(axis, pi * T(2) / T(3)), e)
	assert approx3(quatt_from_axis_angle[T](axis, pi * T(2) / T(3)).mul_vec3(x), x.rotate_axis(axis,
		pi * T(2) / T(3)), e)
	// rotate_axis around a coordinate axis agrees with rotate_x/y/z
	assert approx3(y.rotate_x(pi / T(4)), y.rotate_axis(x, pi / T(4)), e)
	assert approx3(y.rotate_y(pi / T(4)), y.rotate_axis(y, pi / T(4)), e)
	assert approx3(y.rotate_z(pi / T(4)), y.rotate_axis(z, pi / T(4)), e)
}

fn test_rotate_axis() {
	check_rotate_axis[f32]()
	check_rotate_axis[f64]()
}

// tests/vec3.rs:1814
fn check_rotate_towards[T]() {
	e := glam_eps[T]()
	pi := T(3.14159265358979323846264338327950288)
	h := s_sqrt(T(2)) / T(2)
	x := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))
	z := v3(T(0), T(0), T(1))
	ny := y.neg()
	// Self
	assert approx3(x, x.rotate_towards(x, pi / T(2)), e)
	assert approx3(y.mul_scalar(T(2)), y.mul_scalar(T(2)).rotate_towards(y, pi / T(2)), e)
	assert approx3(z, z.rotate_towards(z, pi / T(2)), e)
	// Positive angle
	assert approx3(x, x.rotate_towards(ny, T(0)), e)
	assert approx3(v3(h, -h, T(0)), x.rotate_towards(ny, pi / T(4)), e)
	assert approx3(v3(h, T(0), h), x.rotate_towards(z, pi / T(4)), e)
	assert approx3(ny, x.rotate_towards(ny, pi / T(2)), e)
	assert approx3(ny, x.rotate_towards(ny, pi), e)
	// Negative angle
	assert approx3(v3(h, h, T(0)), x.rotate_towards(ny, -pi / T(4)), e)
	assert approx3(y, x.rotate_towards(ny, -pi / T(2)), e)
	assert approx3(y, x.rotate_towards(ny, -pi), T(2e-7))
	// Not normalized
	assert approx3(ny.mul_scalar(T(2)), x.mul_scalar(T(2)).rotate_towards(ny, pi / T(2)),
		T(2e-7))
	assert approx3(ny, x.rotate_towards(ny.mul_scalar(T(2)), pi / T(2)), e)
	// Parallel
	assert approx3(y, x.rotate_towards(x.neg(), pi / T(2)), e)
}

fn test_rotate_towards() {
	check_rotate_towards[f32]()
	check_rotate_towards[f64]()
}

// tests/vec3.rs:1872 test_is_finite, :1885 test_powf, :1892-1964 transcendentals,
// :1966 test_step, :1979 test_smoothstep, :1990 test_saturate, :2127 test_mul_add
fn check_finite_and_transcendentals[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	assert v3(T(0), T(0), T(0)).is_finite()
	assert v3(T(-1e-10), T(1), T(1e10)).is_finite()
	assert !v3(inf, T(0), T(0)).is_finite()
	assert !v3(T(0), nan, T(0)).is_finite()
	assert !v3(T(0), T(0), -inf).is_finite()
	assert !s3(nan).is_finite()
	assert !s3(inf).is_finite()
	assert !s3(-inf).is_finite()
	assert v3(T(-1), T(2), T(3)).is_finite_mask().all()
	assert !v3(inf, T(1), T(2)).is_finite_mask().all()
	assert v3(inf, T(1), nan).is_finite_mask() == bvec3(false, true, false)
	assert v3(T(1), nan, T(2)).is_nan_mask() == bvec3(false, true, false)
	assert v3(T(2), T(4), T(8)).powf(T(2)) == v3(T(4), T(16), T(64))
	e := glam_eps[T]()
	assert approx3(v3(T(1), T(2), T(3)).exp(), v3(s_exp(T(1)), s_exp(T(2)), s_exp(T(3))),
		e)
	assert approx3(v3(T(1), T(2), T(3)).exp2(), v3(s_exp2(T(1)), s_exp2(T(2)), s_exp2(T(3))),
		T(1e-5))
	assert approx3(v3(T(1), T(2), T(3)).ln(), v3(s_ln(T(1)), s_ln(T(2)), s_ln(T(3))),
		T(1e-5))
	assert s3(T(-1)).ln().is_nan()
	assert Vec3T[T]{}.ln() == s3(-inf)
	assert approx3(v3(T(1), T(2), T(3)).log2(), v3(s_log2(T(1)), s_log2(T(2)), s_log2(T(3))),
		T(1e-5))
	assert s3(T(-1)).log2().is_nan()
	assert Vec3T[T]{}.log2() == s3(-inf)
	assert approx3(v3(T(1), T(2), T(3)).sqrt(), v3(s_sqrt(T(1)), s_sqrt(T(2)), s_sqrt(T(3))),
		T(1e-5))
	assert s3(T(-1)).sqrt().is_nan()
	assert approx3(v3(T(1), T(2), T(3)).sin(), v3(s_sin(T(1)), s_sin(T(2)), s_sin(T(3))),
		T(1e-5))
	assert approx3(v3(T(1), T(2), T(3)).cos(), v3(s_cos(T(1)), s_cos(T(2)), s_cos(T(3))),
		T(1e-5))
	sv, cv := v3(T(1), T(2), T(3)).sin_cos()
	assert approx3(sv, v3(s_sin(T(1)), s_sin(T(2)), s_sin(T(3))), T(1e-5))
	assert approx3(cv, v3(s_cos(T(1)), s_cos(T(2)), s_cos(T(3))), T(1e-5))
	// test_step: glam compares with FloatExt::step, `value < self ? 0 : 1`.
	assert approx3(v3(T(1), T(2), T(3)).step(s3(T(2.5))), v3(T(1), T(1), T(0)), T(1e-5))
	t := v3(T(0), T(0.25), T(1))
	assert approx3(v3(T(-2), T(0), T(4)).smoothstep(s3(T(-1)), s3(T(3))), t * t * (s3(T(3)) - s3(T(2)) * t),
		T(1e-5))
	assert approx3(v3(T(1), T(2), T(3)).saturate(), v3(T(1), T(1), T(1)), T(1e-5))
	assert v3(T(1), T(1), T(1)).mul_add(v3(T(0.5), T(2), T(-4)), s3(T(-1))) == v3(T(-0.5),
		T(1), T(-5))
}

fn test_finite_and_transcendentals() {
	check_finite_and_transcendentals[f32]()
	check_finite_and_transcendentals[f64]()
}

// tests/vec3.rs:2003 test_angle_between, :2017 test_angle_to, :2140
// test_reflect, :2148 test_refract
fn check_angles[T]() {
	frac_pi_2 := T(1.57079632679489661923132169163975144)
	frac_pi_3 := T(1.04719755119659774615421446109316763)
	pi := T(3.14159265358979323846264338327950288)
	e := glam_eps[T]()
	x := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))
	z := v3(T(0), T(0), T(1))
	assert approx1(v3(T(1), T(0), T(1)).angle_between(v3(T(1), T(1), T(0))), frac_pi_3,
		T(1e-6))
	assert approx1(v3(T(10), T(0), T(10)).angle_between(v3(T(5), T(5), T(0))), frac_pi_3,
		T(1e-6))
	assert approx1(v3(T(-1), T(0), T(-1)).angle_between(v3(T(1), T(-1), T(0))), T(2) * frac_pi_3,
		T(1e-6))
	// test_angle_to
	assert approx1(x.angle_to(y, z), frac_pi_2, T(1e-6))
	assert approx3(y, x.rotate_axis(z, x.angle_to(y, z)), T(1e-6))
	assert approx3(x, y.rotate_axis(z, y.angle_to(x, z)), T(1e-6))
	assert approx1(x.angle_to(y, z.neg()), -frac_pi_2, T(1e-6))
	assert approx1(x.angle_to(x, z), T(0), T(1e-6))
	assert approx1(x.angle_to(x.neg(), z), pi, T(1e-6))
	assert approx1(v3(T(5), T(0), T(0)).angle_to(v3(T(0), T(5), T(0)), z), frac_pi_2,
		T(1e-6))
	// test_reflect
	assert approx3(v3(T(1), T(-1), T(1)).reflect(y), s3(T(1)), e)
	// test_refract
	incident := s3(T(-1)).normalize()
	normal := s3(T(1)).normalize()
	assert approx3(incident.refract(normal, T(0.5)), incident, e)
	incident2 := v3(T(1), T(-1), T(0)).normalize()
	assert approx3(incident2.refract(y, T(1.5)), Vec3T[T]{}, e)
}

fn test_angles() {
	check_angles[f32]()
	check_angles[f64]()
}

// tests/vec3.rs:2056 test_clamp_length, :2076 test_clamp_length_max, :2090
// test_clamp_length_min
fn check_clamp_length[T]() {
	assert v3(T(12), T(16), T(0)).clamp_length(T(7), T(10)) == v3(T(6), T(8), T(0))
	assert v3(T(2), T(1), T(0)).clamp_length(T(0.5), T(5)) == v3(T(2), T(1), T(0))
	assert v3(T(0.6), T(0.8), T(0)).clamp_length(T(10), T(20)) == v3(T(6), T(8), T(0))
	assert v3(T(12), T(16), T(0)).clamp_length_max(T(10)) == v3(T(6), T(8), T(0))
	assert v3(T(2), T(1), T(0)).clamp_length_max(T(5)) == v3(T(2), T(1), T(0))
	assert v3(T(2), T(1), T(0)).clamp_length_min(T(0.5)) == v3(T(2), T(1), T(0))
	assert v3(T(0.6), T(0.8), T(0)).clamp_length_min(T(10)) == v3(T(6), T(8), T(0))
}

fn test_clamp_length() {
	check_clamp_length[f32]()
	check_clamp_length[f64]()
}

// tests/vec3.rs:2104 test_any_ortho, over vec3_float_test_vectors
// (support/macros.rs:233)
fn check_any_ortho[T]() {
	eps := T(2) * eps_of[T]()
	mut vs := []Vec3T[T]{}
	vs << v3(T(1), T(0), T(0))
	vs << v3(T(0), T(1), T(0))
	vs << v3(T(0), T(0), T(1))
	vs << v3(T(-1), T(0), T(0))
	vs << v3(T(0), T(-1), T(0))
	vs << v3(T(0), T(0), T(-1))
	vs << v3(T(1), T(1e-3), T(0))
	vs << v3(T(1), T(1e-4), T(0))
	vs << v3(T(1), T(1e-5), T(0))
	vs << v3(T(1), T(1e-6), T(0))
	vs << v3(T(1), T(1e-7), T(0))
	vs << v3(T(1), T(1e-14), T(0))
	vs << v3(T(1), T(1e-15), T(0))
	vs << v3(T(1), T(1e-16), T(0))
	vs << v3(T(0.1), T(0.2), T(0.3))
	vs << v3(T(0.2), T(0.3), T(0.4))
	vs << v3(T(4), T(-5), T(6))
	vs << v3(T(-2), T(0.5), T(-1))
	// Pathological cases from Pixar's "Building an Orthonormal Basis, Revisited"
	vs << v3(T(0.00038527316), T(0.00038460016), T(-0.99999988079))
	vs << v3(T(-0.00019813581), T(-0.00008946839), T(-0.99999988079))
	for v in vs {
		orthogonal := v.any_orthogonal_vector()
		assert orthogonal != Vec3T[T]{} && orthogonal.is_finite()
		assert s_abs(v.dot(orthogonal)) < eps
		n := v.normalize()
		orthonormal := n.any_orthonormal_vector()
		assert orthonormal.is_normalized()
		assert s_abs(n.dot(orthonormal)) < eps
		a, b := n.any_orthonormal_pair()
		assert a.is_normalized() && s_abs(n.dot(a)) < eps
		assert b.is_normalized() && s_abs(n.dot(b)) < eps
		// Right-handed: a × b = n (glam's documented contract).
		assert approx3(a.cross(b), n, T(4) * eps)
	}
}

fn test_any_ortho() {
	check_any_ortho[f32]()
	check_any_ortho[f64]()
}

// tests/vec3.rs:2135 test_fmt_float
fn test_fmt_float() {
	assert vec3(1, 2, 3).str_prec(2) == '[1.00, 2.00, 3.00]'
	assert dvec3(1, 2, 3).str_prec(2) == '[1.00, 2.00, 3.00]'
	assert vec3(1.5, -0.25, 0).str() == '[1.5, -0.25, 0]'
}

// tests/vec3.rs:2161 test_homogeneous
fn check_homogeneous[T]() {
	v := v3(T(1), T(2), T(3))
	assert v.to_homogeneous() == Vec4T[T]{T(1), T(2), T(3), T(1)}
	assert approx3(v, vec3t_from_homogeneous(v.to_homogeneous()), glam_eps[T]())
	assert vec3t_from_homogeneous(Vec4T[T]{T(2), T(4), T(6), T(2)}) == v
}

fn test_homogeneous() {
	check_homogeneous[f32]()
	check_homogeneous[f64]()
}

// --- compile-time rejection: float-only and integer-only methods ---------------------

fn build_fixture(name string) os.Result {
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	out := os.join_path(os.vtmp_dir(), 'volery_math_' + name)
	return os.exec([@VEXE, '-o', out, os.join_path(os.dir(@FILE), 'testdata', name + '.v')])
}

fn test_vec3_type_restrictions_are_compile_errors() {
	// Float-only methods on integer vectors and integer-only methods on float
	// vectors fail to compile with the method's message (glam has no such
	// method on that type).
	r1 := build_fixture('float_only_on_ivec3')
	assert r1.exit_code != 0
	assert r1.output.contains('defined for float types only'), r1.output
	r2 := build_fixture('int_only_on_vec3')
	assert r2.exit_code != 0
	assert r2.output.contains('defined for integer vectors only'), r2.output
	r3 := build_fixture('neg_on_uvec3')
	assert r3.exit_code != 0
	assert r3.output.contains('neg is not defined for UVec3'), r3.output
	r4 := build_fixture('any_orthogonal_vector_on_ivec3')
	assert r4.exit_code != 0
	assert r4.output.contains('any_orthogonal_vector is defined for float vectors only'), r4.output
}

fn libm_bits(x f32) u32 {
	return libm.f32_to_bits(x)
}
