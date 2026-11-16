// Ports of glam 0.33.12's tests/vec4.rs (and tests/support/macros.rs) for
// DVec4, IVec4, UVec4 and BVec4, plus the generic float checks on
// `Vec4T[f32]` (vec4_f32_test.v runs glam's f32 tests on the SIMD-layout `Vec4`).
// Each glam macro is a generic helper here, run for every alias the glam macro
// is instantiated for. Not ported: Rust reference forms (`&a + b`,
// tests/vec4.rs:768 `test_ops_propagated`, :858 `test_assign_ops_propagation`,
// :1114 `test_neg_propagation`), `should_panic!` / `should_glam_assert!` cases
// (V tests cannot catch a panic), `Hash` (`test_mask_hash`,
// `impl_vec4_eq_hash_tests`), `{:?}` Debug formatting, tuple conversions
// (`Vec4::from((1, vec3))` and friends) and the integer widths Bevy does not
// enable. `mod bvec4a` and `mod vec4` (the SIMD-layout f32 `Vec4`, `as_vec4`,
// `test_vec3a`) are in vec4_f32_test.v.
//
// V compiles each `_test.v` file on its own, so the small helpers shared with
// vec2_test.v and vec3_test.v (`nan_of`, `inf_of`, …) are repeated here.
module math

import os
import volery.pkg.math.libm

// --- impl_bvec4_tests (tests/vec4.rs:6) ------------------------------------------

// tests/vec4.rs:8
fn test_mask_new() {
	assert BVec4{false, false, false, false} == bvec4(false, false, false, false)
	assert BVec4{false, false, true, true} == bvec4(false, false, true, true)
	assert BVec4{true, true, false, false} == bvec4(true, true, false, false)
	assert BVec4{false, true, false, true} == bvec4(false, true, false, true)
	assert BVec4{true, false, true, false} == bvec4(true, false, true, false)
	assert BVec4{true, true, true, true} == bvec4(true, true, true, true)
	assert BVec4{} == bvec4_false
}

// tests/vec4.rs:37
fn test_mask_from_array_bool() {
	assert bvec4(false, false, false, false) == bvec4_from_array([false, false, false, false]!)
	assert bvec4(false, false, true, true) == bvec4_from_array([false, false, true, true]!)
	assert bvec4(true, true, false, false) == bvec4_from_array([true, true, false, false]!)
	assert bvec4(false, true, false, true) == bvec4_from_array([false, true, false, true]!)
	assert bvec4(true, false, true, false) == bvec4_from_array([true, false, true, false]!)
	assert bvec4(true, true, true, true) == bvec4_from_array([true, true, true, true]!)
}

// tests/vec4.rs:64
fn test_mask_into_array_u32() {
	assert bvec4(false, false, false, false).to_u32_array() == [u32(0), 0, 0, 0]!
	assert bvec4(false, false, true, true).to_u32_array() == [u32(0), 0, u32_max, u32_max]!
	assert bvec4(true, true, false, false).to_u32_array() == [u32_max, u32_max, 0, 0]!
	assert bvec4(false, true, false, true).to_u32_array() == [u32(0), u32_max, 0, u32_max]!
	assert bvec4(true, false, true, false).to_u32_array() == [u32_max, 0, u32_max, 0]!
	assert bvec4(true, true, true, true).to_u32_array() == [u32_max, u32_max, u32_max, u32_max]!
}

// tests/vec4.rs:91
fn test_mask_into_array_bool() {
	assert bvec4(false, false, false, false).to_array() == [false, false, false, false]!
	assert bvec4(false, false, true, true).to_array() == [false, false, true, true]!
	assert bvec4(true, true, false, false).to_array() == [true, true, false, false]!
	assert bvec4(false, true, false, true).to_array() == [false, true, false, true]!
	assert bvec4(true, false, true, false).to_array() == [true, false, true, false]!
	assert bvec4(true, true, true, true).to_array() == [true, true, true, true]!
}

// tests/vec4.rs:118
fn test_mask_splat() {
	assert bvec4_splat(false) == bvec4(false, false, false, false)
	assert bvec4_splat(true) == bvec4(true, true, true, true)
}

// tests/vec4.rs:123
fn test_mask_bitmask() {
	assert bvec4(false, false, false, false).bitmask() == 0b0000
	assert bvec4(false, false, true, true).bitmask() == 0b1100
	assert bvec4(true, true, false, false).bitmask() == 0b0011
	assert bvec4(false, true, false, true).bitmask() == 0b1010
	assert bvec4(true, false, true, false).bitmask() == 0b0101
	assert bvec4(true, true, true, true).bitmask() == 0b1111
}

// tests/vec4.rs:132
fn test_mask_any() {
	assert bvec4(false, false, false, false).any() == false
	assert bvec4(true, false, false, false).any() == true
	assert bvec4(false, true, false, false).any() == true
	assert bvec4(false, false, true, false).any() == true
	assert bvec4(false, false, false, true).any() == true
}

// tests/vec4.rs:140
fn test_mask_all() {
	assert bvec4(true, true, true, true).all() == true
	assert bvec4(false, true, true, true).all() == false
	assert bvec4(true, false, true, true).all() == false
	assert bvec4(true, true, false, true).all() == false
	assert bvec4(true, true, true, false).all() == false
}

// tests/vec4.rs:148
fn test_mask_and() {
	assert bvec4(false, false, false, false).bitand(bvec4(false, false, false, false)).bitmask() == 0b0000
	assert bvec4(true, true, true, true).bitand(bvec4(true, true, true, true)).bitmask() == 0b1111
	assert bvec4(true, false, true, false).bitand(bvec4(false, true, false, true)).bitmask() == 0b0000
	assert bvec4(true, false, true, true).bitand(bvec4(true, true, true, false)).bitmask() == 0b0101
	mut mask := bvec4(true, true, false, false)
	mask = mask.bitand(bvec4(true, false, true, false))
	assert mask.bitmask() == 0b0001
}

// tests/vec4.rs:241
fn test_mask_or() {
	assert bvec4(false, false, false, false).bitor(bvec4(false, false, false, false)).bitmask() == 0b0000
	assert bvec4(true, true, true, true).bitor(bvec4(true, true, true, true)).bitmask() == 0b1111
	assert bvec4(true, false, true, false).bitor(bvec4(false, true, false, true)).bitmask() == 0b1111
	assert bvec4(true, false, true, false).bitor(bvec4(true, false, true, false)).bitmask() == 0b0101
	mut mask := bvec4(true, true, false, false)
	mask = mask.bitor(bvec4(true, false, true, false))
	assert mask.bitmask() == 0b0111
}

// tests/vec4.rs:334
fn test_mask_xor() {
	assert bvec4(false, false, false, false).bitxor(bvec4(false, false, false, false)).bitmask() == 0b0000
	assert bvec4(true, true, true, true).bitxor(bvec4(true, true, true, true)).bitmask() == 0b0000
	assert bvec4(true, false, true, false).bitxor(bvec4(false, true, false, true)).bitmask() == 0b1111
	assert bvec4(true, false, true, false).bitxor(bvec4(true, false, true, false)).bitmask() == 0b0000
	mut mask := bvec4(true, true, false, false)
	mask = mask.bitxor(bvec4(true, false, true, false))
	assert mask.bitmask() == 0b0110
}

// tests/vec4.rs:427
fn test_mask_not() {
	assert bvec4(false, false, false, false).not().bitmask() == 0b1111
	assert bvec4(true, true, true, true).not().bitmask() == 0b0000
	assert bvec4(true, false, true, false).not().bitmask() == 0b1010
	assert bvec4(false, true, false, true).not().bitmask() == 0b0101
}

// tests/vec4.rs:439 (Display only)
fn test_mask_fmt() {
	assert bvec4(true, false, true, false).str() == '[true, false, true, false]'
}

// tests/vec4.rs:449
fn test_mask_eq() {
	a := bvec4(true, false, true, false)
	b := bvec4(true, false, true, false)
	c := bvec4(false, true, true, false)
	assert a == b
	assert b == a
	assert a != c
	assert b != c
}

// tests/vec4.rs:460
fn test_mask_test() {
	a := bvec4(true, false, true, false)
	assert a.test(0) == true
	assert a.test(1) == false
	assert a.test(2) == true
	assert a.test(3) == false
	b := bvec4(false, true, false, true)
	assert b.test(0) == false
	assert b.test(1) == true
	assert b.test(2) == false
	assert b.test(3) == true
}

// tests/vec4.rs:476
fn test_mask_set() {
	mut a := bvec4(false, true, false, true)
	a.set(0, true)
	assert a.test(0) == true
	a.set(1, false)
	assert a.test(1) == false
	a.set(2, true)
	assert a.test(2) == true
	a.set(3, false)
	assert a.test(3) == false
	mut b := bvec4(true, false, true, false)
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
fn test_mask_align() {
	assert sizeof(BVec4) == 4
}

// --- impl_vec4_tests (tests/vec4.rs:532; f32, f64, i32, u32) ---------------------

fn v4[T](x T, y T, z T, w T) Vec4T[T] {
	return Vec4T[T]{x, y, z, w}
}

fn s4[T](v T) Vec4T[T] {
	return Vec4T[T]{v, v, v, v}
}

// tests/vec4.rs:534
fn check_const[T]() {
	v0 := s4(T(1))
	v1 := v4(T(1), T(2), T(3), T(4))
	assert v0.to_array() == [T(1), T(1), T(1), T(1)]!
	assert v1.to_array() == [T(1), T(2), T(3), T(4)]!
}

fn test_const() {
	check_const[f32]()
	check_const[f64]()
	check_const[i32]()
	check_const[u32]()
	assert dvec4_from_array([f64(1), 2, 3, 4]!) == dvec4(1, 2, 3, 4)
	assert ivec4_from_array([i32(1), 2, 3, 4]!) == ivec4(1, 2, 3, 4)
	assert uvec4_from_array([u32(1), 2, 3, 4]!) == uvec4(1, 2, 3, 4)
	assert dvec4_splat(1) == dvec4(1, 1, 1, 1)
	assert ivec4_splat(1) == ivec4(1, 1, 1, 1) && uvec4_splat(1) == uvec4(1, 1, 1, 1)
}

// tests/vec4.rs:543
fn test_vec4_consts() {
	assert dvec4_zero == dvec4(0, 0, 0, 0) && ivec4_zero == ivec4(0, 0, 0, 0)
		&& uvec4_zero == uvec4(0, 0, 0, 0)
	assert dvec4_one == dvec4(1, 1, 1, 1) && ivec4_one == ivec4(1, 1, 1, 1)
		&& uvec4_one == uvec4(1, 1, 1, 1)
	assert dvec4_x == dvec4(1, 0, 0, 0) && ivec4_x == ivec4(1, 0, 0, 0)
		&& uvec4_x == uvec4(1, 0, 0, 0)
	assert dvec4_y == dvec4(0, 1, 0, 0) && ivec4_y == ivec4(0, 1, 0, 0)
		&& uvec4_y == uvec4(0, 1, 0, 0)
	assert dvec4_z == dvec4(0, 0, 1, 0) && ivec4_z == ivec4(0, 0, 1, 0)
		&& uvec4_z == uvec4(0, 0, 1, 0)
	assert dvec4_w == dvec4(0, 0, 0, 1) && ivec4_w == ivec4(0, 0, 0, 1)
		&& uvec4_w == uvec4(0, 0, 0, 1)
	assert dvec4_min == dvec4(f64_min, f64_min, f64_min, f64_min)
	assert ivec4_min == ivec4(i32_min, i32_min, i32_min, i32_min) && uvec4_min == uvec4(0, 0, 0, 0)
	assert dvec4_max == dvec4(f64_max, f64_max, f64_max, f64_max)
	assert ivec4_max == ivec4(i32_max, i32_max, i32_max, i32_max)
	assert uvec4_max == uvec4(u32_max, u32_max, u32_max, u32_max)
	assert dvec4_neg_one == dvec4(-1, -1, -1, -1) && ivec4_neg_one == ivec4(-1, -1, -1, -1)
	assert dvec4_neg_x == dvec4(-1, 0, 0, 0) && dvec4_neg_y == dvec4(0, -1, 0, 0)
		&& dvec4_neg_z == dvec4(0, 0, -1, 0) && dvec4_neg_w == dvec4(0, 0, 0, -1)
	assert ivec4_neg_x == ivec4(-1, 0, 0, 0) && ivec4_neg_y == ivec4(0, -1, 0, 0)
		&& ivec4_neg_z == ivec4(0, 0, -1, 0) && ivec4_neg_w == ivec4(0, 0, 0, -1)
	assert dvec4_axes == [dvec4_x, dvec4_y, dvec4_z, dvec4_w]!
	assert ivec4_axes == [ivec4_x, ivec4_y, ivec4_z, ivec4_w]!
	assert uvec4_axes == [uvec4_x, uvec4_y, uvec4_z, uvec4_w]!
}

// tests/vec4.rs:554
fn check_new[T]() {
	v := v4(T(1), T(2), T(3), T(4))
	assert v.x == T(1)
	assert v.y == T(2)
	assert v.z == T(3)
	assert v.w == T(4)
	a := [T(1), T(2), T(3), T(4)]!
	assert v.to_array() == a
	// From<(Vec3, w)> and From<(Vec2, z, w)> as `extend` (tests/vec4.rs:626)
	assert v == Vec3T[T]{T(1), T(2), T(3)}.extend(T(4))
	assert v == Vec2T[T]{T(1), T(2)}.extend(T(3)).extend(T(4))
	assert v.truncate().extend(v.w) == v
}

fn test_new() {
	check_new[f32]()
	check_new[f64]()
	check_new[i32]()
	check_new[u32]()
	// From<BVec4> (tests/vec4.rs:584)
	assert dvec4(1, 0, 0, 0) == bvec4(true, false, false, false).as_dvec4()
	assert dvec4(0, 1, 0, 0) == bvec4(false, true, false, false).as_dvec4()
	assert ivec4(0, 0, 1, 0) == bvec4(false, false, true, false).as_ivec4()
	assert uvec4(0, 0, 0, 1) == bvec4(false, false, false, true).as_uvec4()
	assert dvec4(1, 0, 0, 0) == dvec4_x && dvec4(0, 1, 0, 0) == dvec4_y
		&& dvec4(0, 0, 1, 0) == dvec4_z && dvec4(0, 0, 0, 1) == dvec4_w
}

// tests/vec4.rs:643 (Display only)
fn test_fmt() {
	assert Vec4T[f32]{1, 2, 3, 4}.str() == '[1, 2, 3, 4]'
	assert dvec4(1, 2, 3, 4).str() == '[1, 2, 3, 4]'
	assert ivec4(1, 2, 3, 4).str() == '[1, 2, 3, 4]'
	assert uvec4(1, 2, 3, 4).str() == '[1, 2, 3, 4]'
}

// tests/vec4.rs:670 test_zero, :676 test_splat, :681 test_map, :687 test_with
fn check_zero_splat_map_with[T]() {
	assert Vec4T[T]{} == v4(T(0), T(0), T(0), T(0))
	assert s4(T(1)) == v4(T(1), T(1), T(1), T(1))
	v := v4(T(1), T(2), T(3), T(4))
	assert v.map(fn (n T) T {
		return n + T(3)
	}) == v + s4(T(3))
	assert v.map(fn (_ T) T {
		return T(0)
	}) == Vec4T[T]{}
	assert v4(T(1), T(0), T(0), T(0)) == Vec4T[T]{}.with_x(T(1))
	assert v4(T(0), T(1), T(0), T(0)) == Vec4T[T]{}.with_y(T(1))
	assert v4(T(0), T(0), T(1), T(0)) == Vec4T[T]{}.with_z(T(1))
	assert v4(T(0), T(0), T(0), T(1)) == Vec4T[T]{}.with_w(T(1))
}

fn test_zero_splat_map_with() {
	check_zero_splat_map_with[f32]()
	check_zero_splat_map_with[f64]()
	check_zero_splat_map_with[i32]()
	check_zero_splat_map_with[u32]()
}

// tests/vec4.rs:694
fn check_accessors[T]() {
	mut a := Vec4T[T]{}
	a.x = T(1)
	a.y = T(2)
	a.z = T(3)
	a.w = T(4)
	assert a == v4(T(1), T(2), T(3), T(4))
	mut b := Vec4T[T]{}
	b.set(0, T(1))
	b.set(1, T(2))
	b.set(2, T(3))
	b.set(3, T(4))
	assert b.get(0) == T(1)
	assert b.get(1) == T(2)
	assert b.get(2) == T(3)
	assert b.get(3) == T(4)
	assert b == v4(T(1), T(2), T(3), T(4))
}

fn test_accessors() {
	check_accessors[f32]()
	check_accessors[f64]()
	check_accessors[i32]()
	check_accessors[u32]()
}

// tests/vec4.rs:718 test_dot_unsigned, :735 test_length_squared_unsigned
fn check_dot_length_unsigned[T]() {
	x := v4(T(1), T(0), T(0), T(0))
	y := v4(T(0), T(1), T(0), T(0))
	z := v4(T(0), T(0), T(1), T(0))
	w := v4(T(0), T(0), T(0), T(1))
	assert x.dot(x) == T(1)
	assert x.dot(y) == T(0)
	assert y.dot(z) == T(0)
	assert z.dot(w) == T(0)
	assert v4(T(0), T(5), T(3), T(6)).dot_into_vec(v4(T(7), T(2), T(4), T(1))) == s4(T(28))
	assert x.mul_scalar(T(2)).length_squared() == T(4)
	assert z.mul_scalar(T(4)).length_squared() == T(16)
	assert w.mul_scalar(T(8)).length_squared() == T(64)
	assert v4(T(2), T(3), T(4), T(5)).length_squared() == T(2 * 2 + 3 * 3 + 4 * 4 + 5 * 5)
}

fn test_dot_unsigned() {
	check_dot_length_unsigned[f32]()
	check_dot_length_unsigned[f64]()
	check_dot_length_unsigned[i32]()
	check_dot_length_unsigned[u32]()
}

// tests/vec4.rs:748
fn check_ops[T]() {
	a := v4(T(2), T(4), T(8), T(10))
	assert a + a == v4(T(4), T(8), T(16), T(20))
	assert s4(T(0)) + a == v4(T(2), T(4), T(8), T(10))
	assert a - a == v4(T(0), T(0), T(0), T(0))
	assert s4(T(10)) - a == v4(T(8), T(6), T(2), T(0))
	assert a * a == v4(T(4), T(16), T(64), T(100))
	assert a.mul_scalar(T(2)) == v4(T(4), T(8), T(16), T(20))
	assert s4(T(2)) * a == v4(T(4), T(8), T(16), T(20))
	assert a / a == v4(T(1), T(1), T(1), T(1))
	assert a.div_scalar(T(2)) == v4(T(1), T(2), T(4), T(5))
	// glam's `1.6 as $t` is 16 / 10 in the vector's own arithmetic
	assert s4(T(16)) / a == v4(T(8), T(4), T(2), T(16) / T(10))
	assert a % a == v4(T(0), T(0), T(0), T(0))
	assert a % a.sub_scalar(T(1)) == v4(T(0), T(1), T(1), T(1))
	assert a.rem_scalar(T(1)) == v4(T(0), T(0), T(0), T(0))
	assert a.rem_scalar(T(3)) == v4(T(2), T(1), T(2), T(1))
	assert s4(T(17)) % a == v4(T(1), T(1), T(1), T(7))
	assert a.rem_scalar(T(8)) == v4(T(2), T(4), T(0), T(2))
}

fn test_ops() {
	check_ops[f32]()
	check_ops[f64]()
	check_ops[i32]()
	check_ops[u32]()
}

// tests/vec4.rs:824
fn check_assign_ops[T]() {
	a := v4(T(1), T(2), T(3), T(4))
	mut b := a
	b = b.add_scalar(T(2))
	assert b == v4(T(3), T(4), T(5), T(6))
	b = b.sub_scalar(T(2))
	assert b == v4(T(1), T(2), T(3), T(4))
	b = b.mul_scalar(T(2))
	assert b == v4(T(2), T(4), T(6), T(8))
	b = b.div_scalar(T(2))
	assert b == v4(T(1), T(2), T(3), T(4))
	b = b.rem_scalar(T(2))
	assert b == v4(T(1), T(0), T(1), T(0))
	b = a
	b += a
	assert b == v4(T(2), T(4), T(6), T(8))
	b -= a
	assert b == v4(T(1), T(2), T(3), T(4))
	b *= a
	assert b == v4(T(1), T(4), T(9), T(16))
	b /= a
	assert b == v4(T(1), T(2), T(3), T(4))
	b = b.mul_scalar(T(2))
	assert b == v4(T(2), T(4), T(6), T(8))
	b = b.div_scalar(T(2))
	assert b == v4(T(1), T(2), T(3), T(4))
	b = b % b.add_scalar(T(1))
	assert b == v4(T(1), T(2), T(3), T(4))
	b = b % b
	assert b == v4(T(0), T(0), T(0), T(0))
}

fn test_assign_ops() {
	check_assign_ops[f32]()
	check_assign_ops[f64]()
	check_assign_ops[i32]()
	check_assign_ops[u32]()
}

// tests/vec4.rs:899 test_min_max, :908 test_min_position_max_position,
// :989 test_sum_product
fn check_min_max_and_positions[T]() {
	a := v4(T(4), T(6), T(2), T(8))
	b := v4(T(5), T(3), T(7), T(1))
	assert a.min(b) == v4(T(4), T(3), T(2), T(1))
	assert b.min(a) == v4(T(4), T(3), T(2), T(1))
	assert a.max(b) == v4(T(5), T(6), T(7), T(8))
	assert b.max(a) == v4(T(5), T(6), T(7), T(8))
	p := v4(T(1), T(2), T(3), T(4))
	q := v4(T(1), T(1), T(1), T(1))
	r := v4(T(4), T(3), T(2), T(1))
	s := v4(T(1), T(2), T(0), T(1))
	t := v4(T(1), T(0), T(2), T(1))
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
	d := v4(T(2), T(3), T(4), T(5))
	assert d.element_sum() == T(14)
	assert d.element_product() == T(120)
}

fn test_min_max() {
	check_min_max_and_positions[f32]()
	check_min_max_and_positions[f64]()
	check_min_max_and_positions[i32]()
	check_min_max_and_positions[u32]()
}

// tests/vec4.rs:926 test_clamp, :942 test_hmin_hmax
fn check_clamp_hmin_hmax[T]() {
	min := v4(T(1), T(1), T(3), T(3))
	max := v4(T(6), T(6), T(8), T(8))
	assert v4(T(0), T(0), T(0), T(0)).clamp(min, max) == v4(T(1), T(1), T(3), T(3))
	assert v4(T(2), T(2), T(2), T(2)).clamp(min, max) == v4(T(2), T(2), T(3), T(3))
	assert v4(T(4), T(4), T(5), T(5)).clamp(min, max) == v4(T(4), T(4), T(5), T(5))
	assert v4(T(6), T(6), T(6), T(6)).clamp(min, max) == v4(T(6), T(6), T(6), T(6))
	assert v4(T(7), T(7), T(7), T(7)).clamp(min, max) == v4(T(6), T(6), T(7), T(7))
	assert v4(T(9), T(9), T(9), T(9)).clamp(min, max) == v4(T(6), T(6), T(8), T(8))
	assert v4(T(1), T(2), T(3), T(4)).min_element() == T(1)
	assert v4(T(4), T(1), T(2), T(3)).min_element() == T(1)
	assert v4(T(3), T(4), T(1), T(2)).min_element() == T(1)
	assert v4(T(2), T(3), T(4), T(1)).min_element() == T(1)
	assert v4(T(1), T(2), T(3), T(4)).max_element() == T(4)
	assert v4(T(4), T(1), T(2), T(3)).max_element() == T(4)
	assert v4(T(3), T(4), T(1), T(2)).max_element() == T(4)
	assert v4(T(2), T(3), T(4), T(1)).max_element() == T(4)
	assert v4(T(1), T(2), T(3), T(4)).truncate().max_element() == T(3)
	assert v4(T(4), T(3), T(2), T(1)).truncate().min_element() == T(2)
}

fn test_clamp() {
	check_clamp_hmin_hmax[f32]()
	check_clamp_hmin_hmax[f64]()
	check_clamp_hmin_hmax[i32]()
	check_clamp_hmin_hmax[u32]()
}

// tests/vec4.rs:995 test_eq, :1005 test_cmp
fn check_eq_cmp[T]() {
	a := v4(T(1), T(1), T(1), T(1))
	b := v4(T(1), T(2), T(3), T(4))
	assert a.cmpeq(a).all()
	assert b.cmpeq(b).all()
	assert a.cmpne(b).any()
	assert b.cmpne(a).any()
	assert b.cmpeq(a).any()
	assert !BVec4{}.any()
	assert !BVec4{}.all()
	assert BVec4{}.bitmask() == 0x0
	p := v4(T(1), T(1), T(1), T(1))
	q := v4(T(2), T(2), T(2), T(2))
	c := v4(T(1), T(1), T(2), T(2))
	d := v4(T(2), T(1), T(1), T(2))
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

fn test_eq_cmp() {
	check_eq_cmp[f32]()
	check_eq_cmp[f64]()
	check_eq_cmp[i32]()
	check_eq_cmp[u32]()
}

// tests/vec4.rs:1037 test_select, :1058 test_slice, :1071 test_to_from_slice,
// :1083 test_sum, :1089 test_product
fn check_select_slice_sum[T]() {
	a := v4(T(1), T(2), T(3), T(4))
	b := v4(T(5), T(6), T(7), T(8))
	assert vec4t_select(bvec4(true, true, true, true), a, b) == v4(T(1), T(2), T(3), T(4))
	assert vec4t_select(bvec4(true, false, true, false), a, b) == v4(T(1), T(6), T(3), T(8))
	assert vec4t_select(bvec4(false, true, false, true), a, b) == v4(T(5), T(2), T(7), T(4))
	assert vec4t_select(bvec4(false, false, false, false), a, b) == v4(T(5), T(6), T(7), T(8))
	arr := [T(1), T(2), T(3), T(4)]
	assert vec4t_from_slice(arr) == a
	mut d := []T{len: 4}
	a.write_to_slice(mut d)
	assert d == arr
	mut s := []T{len: 4}
	a.write_to_slice(mut s)
	assert vec4t_from_slice(s) == a
	mut big := []T{len: 17}
	a.write_to_slice(mut big)
	assert vec4t_from_slice(big[..4]) == a
	assert big[4..] == []T{len: 13}
	one := s4(T(1))
	assert vec4t_sum([one, one]) == one + one
	two := s4(T(2))
	assert vec4t_product([two, two]) == two * two
}

fn test_select_slice_sum_product() {
	check_select_slice_sum[f32]()
	check_select_slice_sum[f64]()
	check_select_slice_sum[i32]()
	check_select_slice_sum[u32]()
	assert dvec4_from_slice([f64(1), 2, 3, 4]) == dvec4(1, 2, 3, 4)
	assert ivec4_from_slice([i32(1), 2, 3, 4]) == ivec4(1, 2, 3, 4)
	assert uvec4_from_slice([u32(1), 2, 3, 4]) == uvec4(1, 2, 3, 4)
}

// Swizzles Bevy uses (spec §3.2) and `truncate`; glam's generated
// tests/swizzles_*.rs exercise the full set.
fn check_swizzles[T]() {
	a := v4(T(1), T(2), T(3), T(4))
	assert a.xy() == Vec2T[T]{T(1), T(2)}
	assert a.xz() == Vec2T[T]{T(1), T(3)}
	assert a.xw() == Vec2T[T]{T(1), T(4)}
	assert a.yx() == Vec2T[T]{T(2), T(1)}
	assert a.yz() == Vec2T[T]{T(2), T(3)}
	assert a.zy() == Vec2T[T]{T(3), T(2)}
	assert a.zw() == Vec2T[T]{T(3), T(4)}
	assert a.xyz() == Vec3T[T]{T(1), T(2), T(3)}
	assert a.xzy() == Vec3T[T]{T(1), T(3), T(2)}
	assert a.yzx() == Vec3T[T]{T(2), T(3), T(1)}
	assert a.zxy() == Vec3T[T]{T(3), T(1), T(2)}
	assert a.truncate() == a.xyz()
}

fn test_swizzles() {
	check_swizzles[f32]()
	check_swizzles[f64]()
	check_swizzles[i32]()
	check_swizzles[u32]()
}

// glam's per-type `test_align` (tests/vec4.rs:2241, 2359, 2789, 2834); the
// f32 size is that of `Vec4T[f32]` (the SIMD-layout `Vec4` is T4a's).
fn test_align() {
	assert sizeof(Vec4T[f32]) == 16
	assert sizeof(DVec4) == 32
	assert sizeof(IVec4) == 16
	assert sizeof(UVec4) == 16
}

// --- impl_vec4_signed_tests (tests/vec4.rs:1097; f32, f64, i32) -------------------

fn check_signed[T]() {
	one := s4(T(1))
	zero := Vec4T[T]{}
	// test_neg (tests/vec4.rs:1101)
	assert v4(T(1), T(2), T(3), T(4)).neg() == v4(T(-1), T(-2), T(-3), T(-4))
	// test_is_negative_bitmask (:1119)
	assert zero.is_negative_bitmask() == 0b0000
	assert one.is_negative_bitmask() == 0b0000
	assert one.neg().is_negative_bitmask() == 0b1111
	assert v4(T(-1), T(2), T(3), T(-4)).is_negative_bitmask() == 0b1001
	assert v4(T(1), T(5), T(-3), T(7)).is_negative_bitmask() == 0b0100
	assert v4(T(3), T(-4), T(1), T(6)).is_negative_bitmask() == 0b0010
	assert v4(T(2), T(-6), T(5), T(-3)).is_negative_bitmask() == 0b1010
	// test_is_negative_mask (:1141)
	assert zero.is_negative_mask() == bvec4(false, false, false, false)
	assert one.is_negative_mask() == bvec4(false, false, false, false)
	assert one.neg().is_negative_mask() == bvec4(true, true, true, true)
	assert v4(T(-1), T(2), T(3), T(-4)).is_negative_mask() == bvec4(true, false, false, true)
	assert v4(T(1), T(5), T(-3), T(7)).is_negative_mask() == bvec4(false, false, true, false)
	assert v4(T(3), T(-4), T(1), T(6)).is_negative_mask() == bvec4(false, true, false, false)
	assert v4(T(2), T(-6), T(5), T(-3)).is_negative_mask() == bvec4(false, true, false, true)
	// test_abs (:1172)
	assert zero.abs() == zero
	assert one.abs() == one
	assert one.neg().abs() == one
	// test_dot_signed (:1178)
	x := v4(T(1), T(0), T(0), T(0))
	y := v4(T(0), T(1), T(0), T(0))
	z := v4(T(0), T(0), T(1), T(0))
	w := v4(T(0), T(0), T(0), T(1))
	assert x.dot(x) == T(1)
	assert x.dot(y) == T(0)
	assert x.dot(z.neg()) == T(0)
	assert w.dot(w.neg()) == T(-1)
	// test_length_squared_signed (:1189)
	assert x.mul_scalar(T(2)).length_squared() == T(4)
	assert y.mul_scalar(T(-3)).length_squared() == T(9)
	assert z.mul_scalar(T(4)).length_squared() == T(16)
	assert w.mul_scalar(T(8)).length_squared() == T(64)
	assert v4(T(2), T(3), T(4), T(5)).length_squared() == T(2 * 2 + 3 * 3 + 4 * 4 + 5 * 5)
	assert x.distance_squared(y) == T(2)
	assert x.mul_scalar(T(2)).distance_squared(z.mul_scalar(T(-3))) == T(13)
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

fn test_signed() {
	check_signed[f32]()
	check_signed[f64]()
	check_signed[i32]()
}

// test_neg (tests/vec4.rs:1104): signed zeros for the float types
fn test_neg_signed_zero() {
	n := Vec4T[f32]{0, 0, 0, 0}.neg()
	assert libm_bits(n.x) == 0x8000_0000 && libm_bits(n.y) == 0x8000_0000
		&& libm_bits(n.z) == 0x8000_0000 && libm_bits(n.w) == 0x8000_0000
	m := Vec4T[f32]{-0.0, 0.0, 0.0, 0.0}.neg()
	assert libm_bits(m.x) == 0 && libm_bits(m.y) == 0x8000_0000 && libm_bits(m.w) == 0x8000_0000
	d := dvec4(-0.0, 0.0, 0.0, 0.0).neg()
	assert libm.f64_to_bits(d.x) == 0 && libm.f64_to_bits(d.w) == u64(0x8000_0000_0000_0000)
}

// --- impl_vec4_signed_integer_tests (:1230) and unsigned (:1337) ------------------

// tests/vec4.rs:1234
fn test_signum_int() {
	assert ivec4_zero.signum() == ivec4_zero
	assert ivec4_one.signum() == ivec4_one
	assert ivec4_one.neg().signum() == ivec4_one.neg()
}

// tests/vec4.rs:1240-1282 (i32) and :1341-1376 (u32)
fn test_checked_ops_int() {
	// IVec4
	assert ivec4_max.checked_add(ivec4_one) == none
	assert ivec4_max.checked_add(ivec4_x) == none
	assert ivec4_max.checked_add(ivec4_y) == none
	assert ivec4_max.checked_add(ivec4_z) == none
	assert ivec4_max.checked_add(ivec4_w) == none
	assert ivec4_max.checked_add(ivec4_zero)? == ivec4_max
	assert ivec4_min.checked_sub(ivec4_one) == none
	assert ivec4_min.checked_sub(ivec4_x) == none
	assert ivec4_min.checked_sub(ivec4_y) == none
	assert ivec4_min.checked_sub(ivec4_z) == none
	assert ivec4_min.checked_sub(ivec4_w) == none
	assert ivec4_min.checked_sub(ivec4_zero)? == ivec4_min
	assert ivec4_min.checked_mul(ivec4_min) == none
	assert ivec4_max.checked_mul(ivec4_min) == none
	assert ivec4_min.checked_mul(ivec4_max) == none
	assert ivec4_max.checked_mul(ivec4_max) == none
	assert ivec4_zero.checked_mul(ivec4_min)? == ivec4_zero
	assert ivec4_max.checked_mul(ivec4_zero)? == ivec4_zero
	assert ivec4_min.checked_mul(ivec4_one)? == ivec4_min
	assert ivec4_max.checked_mul(ivec4_one)? == ivec4_max
	assert ivec4_zero.checked_mul(ivec4_zero)? == ivec4_zero
	assert ivec4_one.checked_mul(ivec4_one)? == ivec4_one
	assert ivec4_min.checked_div(ivec4_zero) == none
	assert ivec4_max.checked_div(ivec4_zero) == none
	assert ivec4_max.checked_div(ivec4_x) == none
	assert ivec4_max.checked_div(ivec4_y) == none
	assert ivec4_max.checked_div(ivec4_z) == none
	assert ivec4_max.checked_div(ivec4_w) == none
	assert ivec4_zero.checked_div(ivec4_one)? == ivec4_zero
	assert ivec4_min.checked_div(ivec4_one)? == ivec4_min
	assert ivec4_max.checked_div(ivec4_one)? == ivec4_max
	// UVec4
	assert uvec4_max.checked_add(uvec4_one) == none
	assert uvec4_max.checked_add(uvec4_x) == none
	assert uvec4_max.checked_add(uvec4_y) == none
	assert uvec4_max.checked_add(uvec4_z) == none
	assert uvec4_max.checked_add(uvec4_w) == none
	assert uvec4_max.checked_add(uvec4_zero)? == uvec4_max
	assert uvec4_zero.checked_sub(uvec4_one) == none
	assert uvec4_zero.checked_sub(uvec4_x) == none
	assert uvec4_zero.checked_sub(uvec4_y) == none
	assert uvec4_zero.checked_sub(uvec4_z) == none
	assert uvec4_zero.checked_sub(uvec4_w) == none
	assert uvec4_zero.checked_sub(uvec4_zero)? == uvec4_min
	assert uvec4_max.checked_mul(uvec4_max) == none
	assert uvec4_max.checked_mul(uvec4_zero)? == uvec4_zero
	assert uvec4_max.checked_mul(uvec4_one)? == uvec4_max
	assert uvec4_zero.checked_mul(uvec4_zero)? == uvec4_zero
	assert uvec4_one.checked_mul(uvec4_one)? == uvec4_one
	assert uvec4_max.checked_div(uvec4_zero) == none
	assert uvec4_max.checked_div(uvec4_x) == none
	assert uvec4_max.checked_div(uvec4_y) == none
	assert uvec4_max.checked_div(uvec4_z) == none
	assert uvec4_max.checked_div(uvec4_w) == none
	assert uvec4_zero.checked_div(uvec4_one)? == uvec4_zero
	assert uvec4_max.checked_div(uvec4_one)? == uvec4_max
}

// tests/vec4.rs:1283 test_manhattan_distance, :1319 test_chebyshev_distance
// (i32), :1377 and :1404 (u32)
fn test_manhattan_chebyshev() {
	assert ivec4(41, 8, 21, 87).manhattan_distance(ivec4(49, 48, 28, 40)) == 102
	assert ivec4(19, 16, 100, 74).manhattan_distance(ivec4(14, 55, 115, 48)) == 85
	assert ivec4(26, 2, 24, -22).manhattan_distance(ivec4(26, 23, 6, 23)) == 84
	assert ivec4(41, 8, 21, 87).checked_manhattan_distance(ivec4(49, 48, 28, 40))? == 102
	assert ivec4(19, 16, 100, 74).checked_manhattan_distance(ivec4(14, 55, 115, 48))? == 85
	assert ivec4(26, 2, 24, -22).checked_manhattan_distance(ivec4(26, 23, 6, 23))? == 84
	assert ivec4(i32_min, i32_min, i32_min, i32_min).checked_manhattan_distance(ivec4(i32_max,
		i32_max, i32_max, i32_max)) == none
	assert ivec4(41, 8, 21, 87).chebyshev_distance(ivec4(49, 48, 28, 40)) == 47
	assert ivec4(119, 16, 100, 74).chebyshev_distance(ivec4(14, 55, 115, 48)) == 105
	assert ivec4(26, 2, 24, -22).chebyshev_distance(ivec4(26, 23, 6, 23)) == 45
	assert uvec4(41, 8, 21, 87).manhattan_distance(uvec4(49, 48, 128, 40)) == 202
	assert uvec4(19, 16, 179, 174).manhattan_distance(uvec4(14, 55, 115, 148)) == 134
	assert uvec4(41, 8, 21, 87).checked_manhattan_distance(uvec4(49, 48, 128, 40))? == 202
	assert uvec4(19, 16, 179, 174).checked_manhattan_distance(uvec4(14, 55, 115, 148))? == 134
	assert uvec4(0, 0, 0, 0).checked_manhattan_distance(uvec4(u32_max, u32_max, u32_max,
		u32_max)) == none
	assert uvec4(41, 8, 21, 87).chebyshev_distance(uvec4(49, 48, 128, 40)) == 107
	assert uvec4(119, 16, 179, 174).chebyshev_distance(uvec4(14, 55, 115, 148)) == 105
	// Each later component alone overflows the checked sum.
	assert uvec4(0, 0, 0, 0).checked_manhattan_distance(uvec4(0, 1, u32_max, 0)) == none
	assert uvec4(0, 0, 0, 0).checked_manhattan_distance(uvec4(0, 0, 1, u32_max)) == none
	assert uvec4(0, 0, 0, 0).checked_manhattan_distance(uvec4(0, 0, 0, u32_max))? == u32_max
	// The largest difference in each position (chebyshev scans all four).
	assert uvec4(0, 0, 0, 9).chebyshev_distance(uvec4(1, 2, 3, 0)) == 9
	assert uvec4(0, 0, 9, 0).chebyshev_distance(uvec4(1, 2, 0, 3)) == 9
}

// --- impl_vec_wrapping_saturating_tests (support/macros.rs:779, 931, 1125) -------

fn test_wrapping_int() {
	assert ivec4(i32_max, 0, 5, -1).wrapping_add(ivec4(1, 2, 3, 1)) == ivec4(i32_min, 2, 8, 0)
	assert ivec4(i32_min, 4, 5, 0).wrapping_sub(ivec4(1, 2, 3, 1)) == ivec4(i32_max, 2, 2, -1)
	assert ivec4(i32_max, 2, 5, 1).wrapping_mul(ivec4(3, 2, 3, 1)) == ivec4(i32(2147483645),
		4, 15, 1)
	assert ivec4(i32_max, 4, 5, 9).wrapping_div(ivec4(3, 2, 3, 3)) == ivec4(i32_max / 3, 2, 1,
		3)
	assert uvec4(u32_max, 0, 5, 1).wrapping_add(uvec4(1, 2, 3, 1)) == uvec4(0, 2, 8, 2)
	assert uvec4(0, 4, 5, 1).wrapping_sub(uvec4(1, 2, 3, 1)) == uvec4(u32_max, 2, 2, 0)
	assert uvec4(u32_max, 2, 5, 1).wrapping_mul(uvec4(3, 2, 3, 1)) == uvec4(u32(4294967293),
		4, 15, 1)
	assert uvec4(u32_max, 4, 5, 9).wrapping_div(uvec4(3, 2, 3, 3)) == uvec4(u32_max / 3, 2, 1,
		3)
}

fn test_saturating_int() {
	assert ivec4(i32_max, i32_min, 0, 1).saturating_add(ivec4(1, -1, 0, 1)) == ivec4(i32_max,
		i32_min, 0, 2)
	assert ivec4(i32_min, i32_max, 0, 1).saturating_sub(ivec4(1, -1, 0, 1)) == ivec4(i32_min,
		i32_max, 0, 0)
	assert ivec4(i32_max, i32_min, 0, 3).saturating_mul(ivec4(2, 2, 0, 3)) == ivec4(i32_max,
		i32_min, 0, 9)
	assert ivec4(i32_max, i32_min, 0, 8).saturating_div(ivec4(2, 2, 3, 4)) == ivec4(i32_max / 2,
		i32_min / 2, 0, 2)
	assert uvec4(u32_max, u32_max, 0, 1).saturating_add(uvec4(1, u32_max, 0, 1)) == uvec4(u32_max,
		u32_max, 0, 2)
	assert uvec4(0, u32_max, 0, 1).saturating_sub(uvec4(1, 1, 0, 1)) == uvec4(0, u32_max - 1,
		0, 0)
	assert uvec4(u32_max, u32_max, 0, 3).saturating_mul(uvec4(2, u32_max, 0, 3)) == uvec4(u32_max,
		u32_max, 0, 9)
	assert uvec4(u32_max, u32_max, 0, 8).saturating_div(uvec4(2, u32_max, 3, 4)) == uvec4(u32_max / 2,
		1, 0, 2)
}

fn test_mixed_sign_int() {
	assert ivec4_max.checked_add_unsigned(uvec4_one) == none
	assert ivec4_neg_one.checked_add_unsigned(uvec4_one)? == ivec4_zero
	assert ivec4_min.checked_sub_unsigned(uvec4_one) == none
	assert ivec4_zero.checked_sub_unsigned(uvec4_one)? == ivec4_neg_one
	assert ivec4_max.wrapping_add_unsigned(uvec4_one) == ivec4_min
	assert ivec4_min.wrapping_sub_unsigned(uvec4_one) == ivec4_max
	assert ivec4_max.saturating_add_unsigned(uvec4_one) == ivec4_max
	assert ivec4_min.saturating_sub_unsigned(uvec4_one) == ivec4_min
	assert uvec4_max.checked_add_signed(ivec4_one) == none
	assert uvec4_one.checked_add_signed(ivec4_neg_one)? == uvec4_zero
	assert uvec4_max.wrapping_add_signed(ivec4_one) == uvec4_min
	assert uvec4_max.saturating_add_signed(ivec4_one) == uvec4_max
}

// impl_vec4_i32_try_from_tests (tests/vec4.rs:2456) and the u32 ones (:2480),
// for the enabled widths; dvec4 test_try_from (:2368)
fn test_try_from() {
	assert uvec4(1, 2, 3, 4).try_into_ivec4()! == ivec4(1, 2, 3, 4)
	if _ := uvec4(u32_max, 2, 3, 4).try_into_ivec4() {
		assert false
	}
	if _ := uvec4(1, u32_max, 3, 4).try_into_ivec4() {
		assert false
	}
	if _ := uvec4(1, 2, u32_max, 4).try_into_ivec4() {
		assert false
	}
	if _ := uvec4(1, 2, 3, u32_max).try_into_ivec4() {
		assert false
	}
	assert ivec4(1, 2, 3, 4).try_into_uvec4()! == uvec4(1, 2, 3, 4)
	if _ := ivec4(-1, 2, 3, 4).try_into_uvec4() {
		assert false
	}
	if _ := ivec4(1, -2, 3, 4).try_into_uvec4() {
		assert false
	}
	if _ := ivec4(1, 2, -3, 4).try_into_uvec4() {
		assert false
	}
	if _ := ivec4(1, 2, 3, -4).try_into_uvec4() {
		assert false
	}
	assert Vec4T[f32]{1, 2, 3, 4}.as_dvec4() == dvec4(1, 2, 3, 4)
	assert ivec4(1, 2, 3, 4).as_dvec4() == dvec4(1, 2, 3, 4)
	assert uvec4(1, 2, 3, 4).as_dvec4() == dvec4(1, 2, 3, 4)
}

// tests/vec4.rs:2251 test_as (impl_as_from_dvec / ivec / uvec, enabled types;
// `as_vec4`, to the SIMD-layout `Vec4`, is tested in vec4_f32_test.v)
fn test_as() {
	assert Vec4T[f32]{-1, -2, -3, -4}.as_dvec4() == dvec4(-1, -2, -3, -4)
	assert Vec4T[f32]{-1, -2, -3, -4}.as_ivec4() == ivec4(-1, -2, -3, -4)
	assert Vec4T[f32]{1, 2, 3, 4}.as_uvec4() == uvec4(1, 2, 3, 4)
	assert dvec4(-1, -2, -3, -4).as_ivec4() == ivec4(-1, -2, -3, -4)
	assert dvec4(1, 2, 3, 4).as_uvec4() == uvec4(1, 2, 3, 4)
	assert ivec4(-1, -2, -3, -4).as_dvec4() == dvec4(-1, -2, -3, -4)
	assert ivec4(1, 2, 3, 4).as_uvec4() == uvec4(1, 2, 3, 4)
	assert uvec4(1, 2, 3, 4).as_dvec4() == dvec4(1, 2, 3, 4)
	assert uvec4(1, 2, 3, 4).as_ivec4() == ivec4(1, 2, 3, 4)
	// Rust's `as` saturates float to integer (not tested by glam; Volery's guarantee).
	assert dvec4(f64_nan, 1e20, -1e20, 2.9).as_ivec4() == ivec4(0, i32_max, i32_min, 2)
	assert dvec4(-5, 3.9, 1e20, 0).as_uvec4() == uvec4(0, 3, u32_max, 0)
}

// impl_vec4_scalar_shift_op_tests, impl_vec4_shift_op_tests,
// impl_vec4_scalar_bit_op_tests, impl_vec4_bit_op_tests (tests/vec4.rs:2165-2208)
fn check_shift_bit_ops[T](t_min int, t_max int) {
	for x in t_min .. t_max {
		for y in t_min .. t_max {
			for z in t_min .. t_max {
				for w in t_min .. t_max {
					lhs := v4(T(x), T(y), T(z), T(w))
					for rhs in 0 .. 2 {
						k := u32(rhs)
						assert lhs.shl_scalar(rhs) == v4(T(x) << k, T(y) << k, T(z) << k, T(w) << k)
						assert lhs.shr_scalar(rhs) == v4(T(x) >> k, T(y) >> k, T(z) >> k, T(w) >> k)
					}
					// Expected values via int operations: the same low 32 bits for
					// these ranges (V's checker cannot type `&` on a bare T here).
					for rhs in t_min .. t_max {
						r := T(rhs)
						assert lhs.bitand_scalar(r) == v4(T(x & rhs), T(y & rhs), T(z & rhs),
							T(w & rhs))
						assert lhs.bitor_scalar(r) == v4(T(x | rhs), T(y | rhs), T(z | rhs),
							T(w | rhs))
						assert lhs.bitxor_scalar(r) == v4(T(x ^ rhs), T(y ^ rhs), T(z ^ rhs),
							T(w ^ rhs))
					}
					assert lhs.not() == v4(T(~x), T(~y), T(~z), T(~w))
					for x2 in t_min .. t_max {
						for y2 in t_min .. t_max {
							for z2 in t_min .. t_max {
								for w2 in t_min .. t_max {
									rhs := v4(T(x2), T(y2), T(z2), T(w2))
									assert lhs.bitand(rhs) == v4(T(x & x2), T(y & y2), T(z & z2),
										T(w & w2))
									assert lhs.bitor(rhs) == v4(T(x | x2), T(y | y2), T(z | z2),
										T(w | w2))
									assert lhs.bitxor(rhs) == v4(T(x ^ x2), T(y ^ y2), T(z ^ z2),
										T(w ^ w2))
								}
							}
						}
					}
					// Shift by vectors with components 0..2 (glam's
					// shift_ivec4_by_ivec4 / shift_ivec4_by_uvec4).
					for x2 in 0 .. 2 {
						for y2 in 0 .. 2 {
							for z2 in 0 .. 2 {
								for w2 in 0 .. 2 {
									iv := ivec4(i32(x2), i32(y2), i32(z2), i32(w2))
									uv := uvec4(u32(x2), u32(y2), u32(z2), u32(w2))
									shl := v4(T(x) << u32(x2), T(y) << u32(y2), T(z) << u32(z2),
										T(w) << u32(w2))
									shr := v4(T(x) >> u32(x2), T(y) >> u32(y2), T(z) >> u32(z2),
										T(w) >> u32(w2))
									assert lhs.shl_ivec4(iv) == shl
									assert lhs.shr_ivec4(iv) == shr
									assert lhs.shl_uvec4(uv) == shl
									assert lhs.shr_uvec4(uv) == shr
								}
							}
						}
					}
				}
			}
		}
	}
}

fn test_vec4_shift_and_bit_ops() {
	check_shift_bit_ops[i32](-2, 2)
	check_shift_bit_ops[u32](0, 2)
}

// --- impl_vec4_float_tests (tests/vec4.rs:1424; f32 on Vec4T[f32], f64) ----------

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

fn approx4[T](a Vec4T[T], b Vec4T[T], eps T) bool {
	return a.abs_diff_eq(b, eps)
}

// impl_vec_float_normalize_tests (support/macros.rs), as for vec2 and vec3
fn check_normalize[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	max := s_max_value[T]()
	min_positive := min_positive_of[T]()
	fx := fn (x T) Vec4T[T] {
		return Vec4T[T]{x, T(0), T(0), T(0)}
	}
	y := Vec4T[T]{T(0), T(1), T(0), T(0)}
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
	mut bads := []Vec4T[T]{}
	bads << fx(T(0))
	bads << fx(min_positive)
	bads << fx(inf)
	bads << fx(nan)
	bads << fx(max)
	bads << Vec4T[T]{max, max, T(0), T(0)}
	for bad in bads {
		assert bad.try_normalize() == none
		// test_normalize_or, test_normalize_or_zero
		assert bad.normalize_or(y) == y
		assert bad.normalize_or_zero() == Vec4T[T]{}
		// test_normalize_and_length
		n, l := bad.normalize_and_length()
		assert n == Vec4T[T]{T(1), T(0), T(0), T(0)} && l == T(0)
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

// tests/vec4.rs:1429 test_nan, :1434 test_funcs, :1471 test_project_reject,
// :1494 test_min_max_nan, :1535 test_min_max_element_nan, :1557
// test_clamp_nan, :1619 test_signum, :1657 test_float_is_negative_bitmask,
// :1684 test_float_is_negative_mask
fn check_float_basics[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	nanv := s4(nan)
	assert nanv.is_nan()
	assert !nanv.is_finite()
	// test_funcs
	x := v4(T(1), T(0), T(0), T(0))
	y := v4(T(0), T(1), T(0), T(0))
	z := v4(T(0), T(0), T(1), T(0))
	w := v4(T(0), T(0), T(0), T(1))
	assert x.mul_scalar(T(-2)).length() == T(2)
	assert y.mul_scalar(T(3)).length() == T(3)
	assert z.mul_scalar(T(-4)).length() == T(4)
	assert w.mul_scalar(T(-5)).length() == T(5)
	assert w.distance(y) == s_sqrt(T(2))
	assert x.mul_scalar(T(3)).distance(y.mul_scalar(T(-4))) == T(5)
	assert w.mul_scalar(T(-5)).distance(y.mul_scalar(T(12))) == T(13)
	assert x.mul_scalar(T(2)).normalize() == x
	v1 := v4(T(1), T(2), T(3), T(4))
	v2 := v4(T(5), T(6), T(7), T(8))
	assert v1.dot(v2) == T(1 * 5 + 2 * 6 + 3 * 7 + 4 * 8)
	assert s4(v1.dot(v2)) == v1.dot_into_vec(v2)
	l := s_sqrt(T(2) * T(2) + T(3) * T(3) + T(4) * T(4) + T(5) * T(5))
	assert v4(T(2), T(3), T(4), T(5)).length() == l
	assert v4(T(2), T(3), T(4), T(5)).length_recip() == T(1) / l
	assert v4(T(2), T(3), T(4), T(5)).normalize().is_normalized()
	assert approx4(v4(T(2), T(3), T(4), T(5)).div_scalar(l), v4(T(2), T(3), T(4),
		T(5)).normalize(), glam_eps[T]())
	assert v4(T(2), T(4), T(8), T(16)).recip() == v4(T(0.5), T(0.25), T(0.125), T(0.0625))
	// test_project_reject
	assert v4(T(0), T(1), T(0), T(1)).project_onto(v4(T(0), T(0), T(0), T(2))) == w
	assert v4(T(0), T(1), T(0), T(1)).reject_from(v4(T(0), T(0), T(0), T(2))) == y
	assert v4(T(0), T(1), T(0), T(1)).project_onto_normalized(w) == w
	assert v4(T(0), T(1), T(0), T(1)).reject_from_normalized(w) == y
	// test_min_max_nan and test_min_max_element_nan: glam's scalar-math rules
	zero := Vec4T[T]{}
	assert !nanv.min(zero).is_nan_mask().all()
	assert zero.min(nanv).is_nan_mask().all()
	assert nanv.min(nanv).is_nan_mask().all()
	assert !nanv.max(zero).is_nan_mask().all()
	assert zero.max(nanv).is_nan_mask().all()
	assert nanv.max(nanv).is_nan_mask().all()
	v := v4(T(4), T(3), T(2), nan)
	assert s_is_nan(v.min_element())
	assert s_is_nan(v.max_element())
	// test_clamp_nan (scalar-math rules)
	one := s4(T(1))
	assert nanv.clamp(one.neg(), one) == one.neg()
	assert nanv.clamp(nanv, one) == one
	assert nanv.clamp(one.neg(), nanv).is_nan_mask().all()
	// test_signum
	assert zero.signum() == one
	assert zero.neg().signum() == one.neg()
	assert one.signum() == one
	assert one.neg().signum() == one.neg()
	assert s4(inf).signum() == one
	assert s4(-inf).signum() == one.neg()
	assert nanv.signum().is_nan_mask().all()
	// test_float_is_negative_bitmask, test_float_is_negative_mask
	assert zero.is_negative_bitmask() == 0b0000
	assert zero.neg().is_negative_bitmask() == 0b1111
	assert one.is_negative_bitmask() == 0b0000
	assert one.neg().is_negative_bitmask() == 0b1111
	assert v4(T(-1), T(2), T(3), T(-4)).is_negative_bitmask() == 0b1001
	assert v4(T(8), T(3), T(1), T(-0.0)).is_negative_bitmask() == 0b1000
	assert v4(T(1), T(5), T(-3), T(7)).is_negative_bitmask() == 0b0100
	assert v4(T(3), T(-4), T(1), T(6)).is_negative_bitmask() == 0b0010
	assert v4(T(2), T(-6), T(5), T(-3)).is_negative_bitmask() == 0b1010
	assert zero.is_negative_mask() == bvec4(false, false, false, false)
	assert zero.neg().is_negative_mask() == bvec4(true, true, true, true)
	assert v4(T(-1), T(2), T(3), T(-4)).is_negative_mask() == bvec4(true, false, false, true)
	assert v4(T(8), T(3), T(1), T(-0.0)).is_negative_mask() == bvec4(false, false, false, true)
	assert v4(T(1), T(5), T(-3), T(7)).is_negative_mask() == bvec4(false, false, true, false)
	assert v4(T(3), T(-4), T(1), T(6)).is_negative_mask() == bvec4(false, true, false, false)
	assert v4(T(2), T(-6), T(5), T(-3)).is_negative_mask() == bvec4(false, true, false, true)
}

fn test_float_basics() {
	check_float_basics[f32]()
	check_float_basics[f64]()
	assert dvec4_nan.is_nan()
	assert !dvec4_infinity.is_finite() && !dvec4_neg_infinity.is_finite()
}

// tests/vec4.rs:1629
fn check_copysign[T]() {
	inf := inf_of[T]()
	zero := Vec4T[T]{}
	one := s4(T(1))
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
	assert s4(inf).copysign(one) == s4(inf)
	assert s4(inf).copysign(one.neg()) == s4(-inf)
	assert s4(-inf).copysign(one) == s4(inf)
	assert s4(-inf).copysign(one.neg()) == s4(-inf)
	nanv := s4(nan_of[T]())
	assert nanv.copysign(one).is_nan_mask().all()
	assert nanv.copysign(one.neg()).is_nan_mask().all()
}

fn test_copysign() {
	check_copysign[f32]()
	check_copysign[f64]()
}

// tests/vec4.rs:1723 test_round, :1747 test_floor, :1763 test_fract_gl, :1775
// test_fract, :1787 test_ceil, :1803 test_trunc
fn check_rounding[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	assert v4(T(1.35), T(0), T(0), T(0)).round().x == T(1)
	assert v4(T(0), T(1.5), T(0), T(0)).round().y == T(2)
	assert v4(T(0), T(0), T(-15.5), T(0)).round().z == T(-16)
	assert v4(T(0), T(0), T(0), T(0)).round().z == T(0)
	assert v4(T(0), T(21.1), T(0), T(0)).round().y == T(21)
	assert v4(T(0), T(0), T(0), T(11.123)).round().w == T(11)
	assert v4(T(0), T(0), T(11.501), T(0)).round().z == T(12)
	assert v4(T(0.5), T(-0.5), T(2.5), T(-2.5)).round() == v4(T(1), T(-1), T(3), T(-3))
	assert v4(T(3.5), T(-3.5), T(4.5), T(-4.5)).round() == v4(T(4), T(-4), T(5), T(-5))
	assert v4(-inf, inf, T(1), T(-1)).round() == v4(-inf, inf, T(1), T(-1))
	assert s_is_nan(v4(nan, T(0), T(0), T(1)).round().x)
	assert v4(T(1.35), T(1.5), T(-1.5), T(1.999)).floor() == v4(T(1), T(1), T(-2), T(1))
	assert v4(inf, -inf, T(0), T(0)).floor() == v4(inf, -inf, T(0), T(0))
	assert s_is_nan(v4(T(0), nan, T(0), T(0)).floor().y)
	assert v4(T(-0.0), T(-2000000.123), T(10000000.123), T(1000.9)).floor() == v4(T(-0.0),
		T(-2000001), T(10000000), T(1000))
	assert approx4(v4(T(1.35), T(1.5), T(-1.5), T(1.999)).fract_gl(), v4(T(0.35), T(0.5),
		T(0.5), T(0.999)), glam_eps[T]())
	assert approx4(v4(T(-0.0), T(-200000.123), T(1000000.123), T(1000.9)).fract_gl(),
		v4(T(0), T(0.877), T(0.123), T(0.9)), T(0.002))
	assert approx4(v4(T(1.35), T(1.5), T(-1.5), T(1.999)).fract(), v4(T(0.35), T(0.5),
		T(-0.5), T(0.999)), glam_eps[T]())
	assert approx4(v4(T(-0.0), T(-200000.123), T(1000000.123), T(1000.9)).fract(),
		v4(T(0), T(-0.123), T(0.123), T(0.9)), T(0.002))
	assert v4(T(1.35), T(1.5), T(-1.5), T(1234.1234)).ceil() == v4(T(2), T(2), T(-1), T(1235))
	assert v4(inf, -inf, T(0), T(0)).ceil() == v4(inf, -inf, T(0), T(0))
	assert s_is_nan(v4(T(0), T(0), nan, T(0)).ceil().z)
	assert v4(T(-1234.1234), T(-2000000.123), T(1000000.123), T(1000.9)).ceil() == v4(T(-1234),
		T(-2000000), T(1000001), T(1001))
	assert v4(T(1.35), T(1.5), T(-1.5), T(1.999)).trunc() == v4(T(1), T(1), T(-1), T(1))
	assert v4(inf, -inf, T(0), T(0)).trunc() == v4(inf, -inf, T(0), T(0))
	assert s_is_nan(v4(T(0), nan, T(0), T(0)).trunc().y)
	assert v4(T(-0.0), T(-2000000.123), T(10000000.123), T(1000.9)).trunc() == v4(T(-0.0),
		T(-2000000), T(10000000), T(1000))
}

fn test_rounding() {
	check_rounding[f32]()
	check_rounding[f64]()
}

// tests/vec4.rs:1819 test_lerp, :1827 test_lerp_big_difference, :1834
// test_lerp_monotonic, :1878 test_move_towards, :1886 test_midpoint
fn check_lerp_move[T]() {
	e := glam_eps[T]()
	v0 := s4(T(-1))
	v1 := s4(T(1))
	assert approx4(v0, v0.lerp(v1, T(0)), e)
	assert approx4(v1, v0.lerp(v1, T(1)), e)
	assert approx4(Vec4T[T]{}, v0.lerp(v1, T(0.5)), e)
	big := s4(T(-1e30))
	sixteen := s4(T(16))
	assert approx4(big, big.lerp(sixteen, T(0)), e)
	assert approx4(sixteen, big.lerp(sixteen, T(1)), e)
	assert approx4(v0, v0.lerp_monotonic(v1, T(0)), e)
	assert approx4(v1, v0.lerp_monotonic(v1, T(1)), e)
	assert approx4(Vec4T[T]{}, v0.lerp_monotonic(v1, T(0.5)), e)
	a := s4(T(0.1))
	assert a == a.lerp_monotonic(a, T(0.25))
	b := s4(T(0.1000001))
	mut prev := a.lerp_monotonic(b, T(0))
	for i in 1 .. 101 {
		s := T(i) / T(100)
		v := a.lerp_monotonic(b, s)
		assert v.cmpge(prev).all(), 'not monotonic at s = ${s}'
		prev = v
	}
	assert approx4(s4(T(-3)), v0.lerp_monotonic(v1, T(-1)), e)
	assert approx4(s4(T(3)), v0.lerp_monotonic(v1, T(2)), e)
	assert Vec4T[T]{} == big.lerp_monotonic(sixteen, T(1))
	max := s4(s_max_value[T]())
	assert Vec4T[T]{} == max.lerp(max.neg(), T(0.5))
	overflowed := max.lerp_monotonic(max.neg(), T(0.5))
	assert !overflowed.is_finite()
	assert !overflowed.is_nan()
	assert max.lerp_monotonic(max.neg(), T(0)).is_nan()
	assert approx4(v0, v0.move_towards(v1, T(0)), e)
	assert approx4(v1, v0.move_towards(v1, v0.distance(v1)), e)
	assert approx4(v1, v0.move_towards(v1, v0.distance(v1) + T(1)), e)
	v2_ := v4(T(-1.5), T(0), T(1), T(0.5))
	assert approx4(Vec4T[T]{}, v0.midpoint(v1), e)
	assert approx4(v4(T(-0.25), T(0.5), T(1), T(0.75)), v1.midpoint(v2_), e)
}

fn test_lerp_move_midpoint() {
	check_lerp_move[f32]()
	check_lerp_move[f64]()
}

// tests/vec4.rs:1894 test_is_finite, :1905 test_powf, :1912-2031
// transcendentals, :2032 test_step, :2046 test_smoothstep, :2057
// test_saturate, :2119 test_mul_add
fn check_finite_and_transcendentals[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	assert v4(T(0), T(0), T(0), T(0)).is_finite()
	assert v4(T(-1e-10), T(1), T(1e10), T(42)).is_finite()
	assert !v4(inf, T(0), T(0), T(0)).is_finite()
	assert !v4(T(0), nan, T(0), T(0)).is_finite()
	assert !v4(T(0), T(0), -inf, T(0)).is_finite()
	assert !v4(T(0), T(0), T(0), nan).is_finite()
	assert !s4(inf).is_finite()
	assert !s4(-inf).is_finite()
	assert v4(T(-1), T(2), T(3), T(4)).is_finite_mask().all()
	assert v4(inf, T(1), nan, T(2)).is_finite_mask() == bvec4(false, true, false, true)
	assert v4(T(1), nan, T(2), nan).is_nan_mask() == bvec4(false, true, false, true)
	assert v4(T(2), T(4), T(8), T(16)).powf(T(2)) == v4(T(4), T(16), T(64), T(256))
	a := v4(T(1), T(2), T(3), T(4))
	assert approx4(a.exp(), v4(s_exp(T(1)), s_exp(T(2)), s_exp(T(3)), s_exp(T(4))), T(1e-5))
	assert approx4(a.exp2(), v4(s_exp2(T(1)), s_exp2(T(2)), s_exp2(T(3)), s_exp2(T(4))),
		T(1e-5))
	assert approx4(a.ln(), v4(s_ln(T(1)), s_ln(T(2)), s_ln(T(3)), s_ln(T(4))), T(1e-5))
	assert s4(T(-1)).ln().is_nan()
	assert Vec4T[T]{}.ln() == s4(-inf)
	assert approx4(a.log2(), v4(s_log2(T(1)), s_log2(T(2)), s_log2(T(3)), s_log2(T(4))),
		T(1e-5))
	assert s4(T(-1)).log2().is_nan()
	assert Vec4T[T]{}.log2() == s4(-inf)
	assert approx4(a.sqrt(), v4(s_sqrt(T(1)), s_sqrt(T(2)), s_sqrt(T(3)), s_sqrt(T(4))),
		T(1e-5))
	assert s4(T(-1)).sqrt().is_nan()
	assert approx4(a.sin(), v4(s_sin(T(1)), s_sin(T(2)), s_sin(T(3)), s_sin(T(4))), T(1e-5))
	assert approx4(a.cos(), v4(s_cos(T(1)), s_cos(T(2)), s_cos(T(3)), s_cos(T(4))), T(1e-5))
	sv, cv := a.sin_cos()
	assert approx4(sv, v4(s_sin(T(1)), s_sin(T(2)), s_sin(T(3)), s_sin(T(4))), T(1e-5))
	assert approx4(cv, v4(s_cos(T(1)), s_cos(T(2)), s_cos(T(3)), s_cos(T(4))), T(1e-5))
	// test_step: glam compares with FloatExt::step, `value < self ? 0 : 1`.
	assert approx4(a.step(s4(T(2.5))), v4(T(1), T(1), T(0), T(0)), T(1e-5))
	t := v4(T(0), T(0.25), T(0.75), T(1))
	assert approx4(v4(T(-2), T(0), T(2), T(4)).smoothstep(s4(T(-1)), s4(T(3))), t * t * (s4(T(3)) - s4(T(2)) * t),
		T(1e-5))
	assert approx4(a.saturate(), s4(T(1)), T(1e-5))
	assert v4(T(1), T(1), T(1), T(1)).mul_add(v4(T(0.5), T(2), T(-4), T(0)), s4(T(-1))) == v4(T(-0.5),
		T(1), T(-5), T(-1))
}

fn test_finite_and_transcendentals() {
	check_finite_and_transcendentals[f32]()
	check_finite_and_transcendentals[f64]()
}

// tests/vec4.rs:2071 test_clamp_length, :2091 test_clamp_length_max, :2105
// test_clamp_length_min, :2134 test_reflect, :2142 test_refract, :2155
// test_homogeneous
fn check_clamp_length_reflect_project[T]() {
	e := glam_eps[T]()
	z := T(0)
	assert v4(T(12), T(16), z, z).clamp_length(T(7), T(10)) == v4(T(6), T(8), z, z)
	assert v4(T(2), T(1), z, z).clamp_length(T(0.5), T(5)) == v4(T(2), T(1), z, z)
	assert v4(T(0.6), T(0.8), z, z).clamp_length(T(10), T(20)) == v4(T(6), T(8), z, z)
	assert v4(T(12), T(16), z, z).clamp_length_max(T(10)) == v4(T(6), T(8), z, z)
	assert v4(T(2), T(1), z, z).clamp_length_max(T(5)) == v4(T(2), T(1), z, z)
	assert v4(T(2), T(1), z, z).clamp_length_min(T(0.5)) == v4(T(2), T(1), z, z)
	assert v4(T(0.6), T(0.8), z, z).clamp_length_min(T(10)) == v4(T(6), T(8), z, z)
	// test_reflect
	y := v4(z, T(1), z, z)
	assert approx4(v4(T(1), T(-1), T(1), T(1)).reflect(y), s4(T(1)), e)
	// test_refract
	incident := s4(T(-1)).normalize()
	normal := s4(T(1)).normalize()
	assert approx4(incident.refract(normal, T(0.5)), incident, e)
	incident2 := v4(T(1), T(-1), z, z).normalize()
	assert approx4(incident2.refract(y, T(1.5)), Vec4T[T]{}, e)
	// test_homogeneous
	v := v4(T(1), T(2), T(3), T(1))
	assert approx4(v, v.project().to_homogeneous(), e)
	assert v4(T(2), T(4), T(6), T(2)).project() == Vec3T[T]{T(1), T(2), T(3)}
	assert v.project() == vec3t_from_homogeneous(v)
}

fn test_clamp_length_reflect_project() {
	check_clamp_length_reflect_project[f32]()
	check_clamp_length_reflect_project[f64]()
}

// tests/vec4.rs:2129 test_fmt_float
fn test_fmt_float() {
	assert Vec4T[f32]{1, 2, 3, 4}.str_prec(2) == '[1.00, 2.00, 3.00, 4.00]'
	assert dvec4(1, 2, 3, 4).str_prec(2) == '[1.00, 2.00, 3.00, 4.00]'
	assert dvec4(1.5, -0.25, 0, 4).str() == '[1.5, -0.25, 0, 4]'
}

// --- compile-time rejection: float-only and integer-only methods ---------------------

fn build_fixture(name string) os.Result {
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	out := os.join_path(os.vtmp_dir(), 'volery_math_' + name)
	return os.exec([@VEXE, '-o', out, os.join_path(os.dir(@FILE), 'testdata', name + '.v')])
}

fn test_vec4_type_restrictions_are_compile_errors() {
	// Float-only methods on integer vectors and integer-only methods on float
	// vectors fail to compile with the method's message (glam has no such
	// method on that type).
	r1 := build_fixture('float_only_on_ivec4')
	assert r1.exit_code != 0
	assert r1.output.contains('defined for float types only'), r1.output
	r2 := build_fixture('int_only_on_dvec4')
	assert r2.exit_code != 0
	assert r2.output.contains('defined for integer vectors only'), r2.output
	r3 := build_fixture('neg_on_uvec4')
	assert r3.exit_code != 0
	assert r3.output.contains('neg is not defined for UVec4'), r3.output
	r4 := build_fixture('project_on_ivec4')
	assert r4.exit_code != 0
	assert r4.output.contains('project is defined for float vectors only'), r4.output
}

fn libm_bits(x f32) u32 {
	return libm.f32_to_bits(x)
}
