// Ports of glam 0.33.12's tests/vec2.rs (and tests/support/macros.rs) for
// Vec2, DVec2, IVec2, UVec2 and BVec2. Each glam macro is a generic helper
// here, run for every alias the glam macro is instantiated for. Not ported:
// Rust reference forms (`&a + b`), `should_panic!` / `should_glam_assert!`
// cases (V tests cannot catch a panic), `Hash` (no hashing of vectors yet),
// `{:?}` Debug formatting, and conversions to integer widths Bevy does not
// enable.
module math

import os
import volery.pkg.math.libm

// --- impl_bvec2_tests ---------------------------------------------------------------

fn test_mask_new() {
	assert BVec2{false, false} == bvec2(false, false)
	assert BVec2{true, false} == bvec2(true, false)
	assert BVec2{false, true} == bvec2(false, true)
	assert BVec2{true, true} == bvec2(true, true)
	assert BVec2{} == bvec2_false
}

fn test_mask_from_array_bool() {
	assert bvec2(false, false) == bvec2_from_array([false, false]!)
	assert bvec2(true, false) == bvec2_from_array([true, false]!)
	assert bvec2(false, true) == bvec2_from_array([false, true]!)
	assert bvec2(true, true) == bvec2_from_array([true, true]!)
}

fn test_mask_into_array_u32() {
	assert bvec2(false, false).to_u32_array() == [u32(0), 0]!
	assert bvec2(true, false).to_u32_array() == [u32_max, 0]!
	assert bvec2(false, true).to_u32_array() == [u32(0), u32_max]!
	assert bvec2(true, true).to_u32_array() == [u32_max, u32_max]!
}

fn test_mask_into_array_bool() {
	assert bvec2(false, false).to_array() == [false, false]!
	assert bvec2(true, false).to_array() == [true, false]!
	assert bvec2(false, true).to_array() == [false, true]!
	assert bvec2(true, true).to_array() == [true, true]!
}

fn test_mask_splat() {
	assert bvec2_splat(false) == bvec2(false, false)
	assert bvec2_splat(true) == bvec2(true, true)
}

fn test_mask_bitmask() {
	assert bvec2(false, false).bitmask() == 0b00
	assert bvec2(true, false).bitmask() == 0b01
	assert bvec2(false, true).bitmask() == 0b10
	assert bvec2(true, true).bitmask() == 0b11
}

fn test_mask_any() {
	assert bvec2(false, false).any() == false
	assert bvec2(true, false).any() == true
	assert bvec2(false, true).any() == true
	assert bvec2(true, true).any() == true
}

fn test_mask_all() {
	assert bvec2(false, false).all() == false
	assert bvec2(true, false).all() == false
	assert bvec2(false, true).all() == false
	assert bvec2(true, true).all() == true
}

fn test_mask_and() {
	assert bvec2(false, false).bitand(bvec2(false, false)).bitmask() == 0b00
	assert bvec2(true, true).bitand(bvec2(true, false)).bitmask() == 0b01
	assert bvec2(true, false).bitand(bvec2(false, true)).bitmask() == 0b00
	assert bvec2(true, true).bitand(bvec2(true, true)).bitmask() == 0b11
	mut mask := bvec2(true, true)
	mask = mask.bitand(bvec2(true, false))
	assert mask.bitmask() == 0b01
}

fn test_mask_or() {
	assert bvec2(false, false).bitor(bvec2(false, false)).bitmask() == 0b00
	assert bvec2(false, false).bitor(bvec2(false, true)).bitmask() == 0b10
	assert bvec2(true, false).bitor(bvec2(false, true)).bitmask() == 0b11
	assert bvec2(true, true).bitor(bvec2(true, true)).bitmask() == 0b11
	mut mask := bvec2(true, true)
	mask = mask.bitor(bvec2(true, false))
	assert mask.bitmask() == 0b11
}

fn test_mask_xor() {
	assert bvec2(false, false).bitxor(bvec2(false, false)).bitmask() == 0b00
	assert bvec2(false, false).bitxor(bvec2(false, true)).bitmask() == 0b10
	assert bvec2(true, false).bitxor(bvec2(false, true)).bitmask() == 0b11
	assert bvec2(true, true).bitxor(bvec2(true, true)).bitmask() == 0b00
	mut mask := bvec2(false, true)
	mask = mask.bitxor(bvec2(true, false))
	assert mask.bitmask() == 0b11
}

fn test_mask_not() {
	assert bvec2(false, false).not().bitmask() == 0b11
	assert bvec2(true, false).not().bitmask() == 0b10
	assert bvec2(false, true).not().bitmask() == 0b01
	assert bvec2(true, true).not().bitmask() == 0b00
}

fn test_mask_fmt() {
	assert bvec2(true, false).str() == '[true, false]'
}

fn test_mask_eq() {
	a := bvec2(true, false)
	b := bvec2(true, false)
	c := bvec2(false, true)
	assert a == b
	assert b == a
	assert a != c
	assert b != c
}

fn test_mask_test() {
	a := bvec2(true, false)
	assert a.test(0) == true
	assert a.test(1) == false
	b := bvec2(false, true)
	assert b.test(0) == false
	assert b.test(1) == true
}

fn test_mask_set() {
	mut a := bvec2(false, true)
	a.set(0, true)
	assert a.test(0) == true
	a.set(1, false)
	assert a.test(1) == false
	mut b := bvec2(true, false)
	b.set(0, false)
	assert b.test(0) == false
	b.set(1, true)
	assert b.test(1) == true
}

fn test_mask_align() {
	assert sizeof(BVec2) == 2
}

// --- impl_vec2_tests (all four element types) ---------------------------------------

fn v2[T](x T, y T) Vec2T[T] {
	return Vec2T[T]{x, y}
}

fn s2[T](v T) Vec2T[T] {
	return Vec2T[T]{v, v}
}

fn check_const[T]() {
	v0 := s2(T(1))
	v1 := v2(T(1), T(2))
	assert v0.to_array() == [T(1), T(1)]!
	assert v1.to_array() == [T(1), T(2)]!
}

fn test_const() {
	check_const[f32]()
	check_const[f64]()
	check_const[i32]()
	check_const[u32]()
}

fn test_vec2_consts() {
	assert vec2_zero == vec2(0, 0) && dvec2_zero == dvec2(0, 0) && ivec2_zero == ivec2(0, 0)
		&& uvec2_zero == uvec2(0, 0)
	assert vec2_one == vec2(1, 1) && dvec2_one == dvec2(1, 1) && ivec2_one == ivec2(1, 1)
		&& uvec2_one == uvec2(1, 1)
	assert vec2_x == vec2(1, 0) && dvec2_x == dvec2(1, 0) && ivec2_x == ivec2(1, 0)
		&& uvec2_x == uvec2(1, 0)
	assert vec2_y == vec2(0, 1) && dvec2_y == dvec2(0, 1) && ivec2_y == ivec2(0, 1)
		&& uvec2_y == uvec2(0, 1)
	assert vec2_min == vec2(f32_min, f32_min) && dvec2_min == dvec2(f64_min, f64_min)
	assert ivec2_min == ivec2(i32_min, i32_min) && uvec2_min == uvec2(0, 0)
	assert vec2_max == vec2(f32_max, f32_max) && dvec2_max == dvec2(f64_max, f64_max)
	assert ivec2_max == ivec2(i32_max, i32_max) && uvec2_max == uvec2(u32_max, u32_max)
}

fn check_new[T]() {
	v := v2(T(1), T(2))
	assert v.x == T(1)
	assert v.y == T(2)
	a := [T(1), T(2)]!
	assert v.to_array() == a
	assert v2(T(1), T(0)) == Vec2T[T]{T(1), T(0)}
}

fn test_new() {
	check_new[f32]()
	check_new[f64]()
	check_new[i32]()
	check_new[u32]()
	assert vec2(1, 0) == bvec2(true, false).as_vec2()
	assert dvec2(0, 1) == bvec2(false, true).as_dvec2()
	assert ivec2(1, 0) == bvec2(true, false).as_ivec2()
	assert uvec2(0, 1) == bvec2(false, true).as_uvec2()
	assert vec2_from_array([f32(1), 2]!) == vec2(1, 2)
}

fn test_fmt() {
	assert vec2(1, 2).str() == '[1, 2]'
	assert dvec2(1, 2).str() == '[1, 2]'
	assert ivec2(1, 2).str() == '[1, 2]'
	assert uvec2(1, 2).str() == '[1, 2]'
}

fn check_zero_splat_map_with[T]() {
	assert Vec2T[T]{} == v2(T(0), T(0))
	assert s2(T(1)) == v2(T(1), T(1))
	v := v2(T(1), T(2))
	assert v.map(fn (n T) T {
		return n + T(3)
	}) == v + s2(T(3))
	assert v.map(fn (_ T) T {
		return T(0)
	}) == Vec2T[T]{}
	assert v2(T(1), T(0)) == Vec2T[T]{}.with_x(T(1))
	assert v2(T(0), T(1)) == Vec2T[T]{}.with_y(T(1))
}

fn test_zero_splat_map_with() {
	check_zero_splat_map_with[f32]()
	check_zero_splat_map_with[f64]()
	check_zero_splat_map_with[i32]()
	check_zero_splat_map_with[u32]()
}

fn check_accessors[T]() {
	mut a := Vec2T[T]{}
	a.x = T(1)
	a.y = T(2)
	assert a == v2(T(1), T(2))
	mut b := Vec2T[T]{}
	b.set(0, T(1))
	b.set(1, T(2))
	assert b.get(0) == T(1)
	assert b.get(1) == T(2)
	assert b == v2(T(1), T(2))
}

fn test_accessors() {
	check_accessors[f32]()
	check_accessors[f64]()
	check_accessors[i32]()
	check_accessors[u32]()
}

fn check_dot_length_unsigned[T]() {
	x := v2(T(1), T(0))
	y := v2(T(0), T(1))
	assert x.dot(x) == T(1)
	assert x.dot(y) == T(0)
	assert v2(T(1), T(2)).dot_into_vec(v2(T(4), T(2))) == v2(T(8), T(8))
	assert x.mul_scalar(T(2)).length_squared() == T(4)
	assert v2(T(2), T(3)).length_squared() == T(2 * 2 + 3 * 3)
}

fn test_dot_unsigned() {
	check_dot_length_unsigned[f32]()
	check_dot_length_unsigned[f64]()
	check_dot_length_unsigned[i32]()
	check_dot_length_unsigned[u32]()
}

fn check_ops[T]() {
	a := v2(T(2), T(4))
	assert a + a == v2(T(4), T(8))
	assert s2(T(0)) + a == v2(T(2), T(4))
	assert a - a == v2(T(0), T(0))
	assert s2(T(16)) - a == v2(T(14), T(12))
	assert a * a == v2(T(4), T(16))
	assert a.mul_scalar(T(2)) == v2(T(4), T(8))
	assert a / a == v2(T(1), T(1))
	assert a.div_scalar(T(2)) == v2(T(1), T(2))
	assert s2(T(4)) / a == v2(T(2), T(1))
	assert a % a == v2(T(0), T(0))
	assert a % a.sub_scalar(T(1)) == v2(T(0), T(1))
	assert a.rem_scalar(T(1)) == v2(T(0), T(0))
	assert a.rem_scalar(T(3)) == v2(T(2), T(1))
	assert s2(T(17)) % a == v2(T(1), T(1))
	assert a.rem_scalar(T(8)) == v2(T(2), T(4))
}

fn test_ops() {
	check_ops[f32]()
	check_ops[f64]()
	check_ops[i32]()
	check_ops[u32]()
}

fn check_assign_ops[T]() {
	a := v2(T(1), T(2))
	mut b := a
	b = b.add_scalar(T(2))
	assert b == v2(T(3), T(4))
	b = b.sub_scalar(T(2))
	assert b == v2(T(1), T(2))
	b = b.mul_scalar(T(2))
	assert b == v2(T(2), T(4))
	b = b.div_scalar(T(2))
	assert b == v2(T(1), T(2))
	b = b.rem_scalar(T(2))
	assert b == v2(T(1), T(0))
	b = a
	b += a
	assert b == v2(T(2), T(4))
	b -= a
	assert b == v2(T(1), T(2))
	b *= a
	assert b == v2(T(1), T(4))
	b /= a
	assert b == v2(T(1), T(2))
	b = b.mul_scalar(T(2))
	assert b == v2(T(2), T(4))
	b = b.div_scalar(T(2))
	assert b == v2(T(1), T(2))
	b = b % b.add_scalar(T(1))
	assert b == v2(T(1), T(2))
	b = b % b
	assert b == v2(T(0), T(0))
}

fn test_assign_ops() {
	check_assign_ops[f32]()
	check_assign_ops[f64]()
	check_assign_ops[i32]()
	check_assign_ops[u32]()
}

fn check_min_max_and_positions[T]() {
	a := v2(T(0), T(2))
	b := v2(T(1), T(1))
	c := v2(T(2), T(1))
	assert a.min(b) == v2(T(0), T(1))
	assert b.min(a) == v2(T(0), T(1))
	assert a.max(b) == v2(T(1), T(2))
	assert b.max(a) == v2(T(1), T(2))
	assert a.min_position() == 0
	assert b.min_position() == 0
	assert c.min_position() == 1
	assert a.max_position() == 1
	assert b.max_position() == 0
	assert c.max_position() == 0
	d := v2(T(2), T(3))
	assert d.element_sum() == T(5)
	assert d.element_product() == T(6)
}

fn test_min_max() {
	check_min_max_and_positions[f32]()
	check_min_max_and_positions[f64]()
	check_min_max_and_positions[i32]()
	check_min_max_and_positions[u32]()
}

fn check_clamp_hmin_hmax[T]() {
	min := v2(T(1), T(3))
	max := v2(T(6), T(8))
	assert v2(T(0), T(0)).clamp(min, max) == v2(T(1), T(3))
	assert v2(T(2), T(2)).clamp(min, max) == v2(T(2), T(3))
	assert v2(T(4), T(5)).clamp(min, max) == v2(T(4), T(5))
	assert v2(T(6), T(6)).clamp(min, max) == v2(T(6), T(6))
	assert v2(T(7), T(7)).clamp(min, max) == v2(T(6), T(7))
	assert v2(T(9), T(9)).clamp(min, max) == v2(T(6), T(8))
	assert v2(T(1), T(2)).min_element() == T(1)
	assert v2(T(2), T(1)).min_element() == T(1)
	assert v2(T(1), T(2)).max_element() == T(2)
	assert v2(T(2), T(1)).max_element() == T(2)
}

fn test_clamp() {
	check_clamp_hmin_hmax[f32]()
	check_clamp_hmin_hmax[f64]()
	check_clamp_hmin_hmax[i32]()
	check_clamp_hmin_hmax[u32]()
}

fn check_eq_cmp[T]() {
	a := v2(T(1), T(1))
	b := v2(T(1), T(2))
	assert a.cmpeq(a).all()
	assert b.cmpeq(b).all()
	assert a.cmpne(b).any()
	assert b.cmpne(a).any()
	assert b.cmpeq(a).any()
	assert !BVec2{}.any()
	assert !BVec2{}.all()
	assert BVec2{}.bitmask() == 0
	c := v2(T(2), T(2))
	d := v2(T(1), T(1))
	e := v2(T(2), T(1))
	assert a.cmplt(a).bitmask() == 0x0
	assert a.cmplt(c).bitmask() == 0x3
	assert a.cmplt(e).bitmask() == 0x1
	assert d.cmple(a).bitmask() == 0x3
	assert a.cmplt(c).all()
	assert a.cmplt(e).any()
	assert a.cmple(c).all()
	assert a.cmple(a).all()
	assert c.cmpgt(a).all()
	assert c.cmpge(a).all()
	assert c.cmpge(c).all()
	assert !a.cmpge(e).all()
	assert d.cmple(d).all()
	assert d.cmpge(d).all()
	assert a == a
}

fn test_eq_cmp() {
	check_eq_cmp[f32]()
	check_eq_cmp[f64]()
	check_eq_cmp[i32]()
	check_eq_cmp[u32]()
}

fn check_select_extend_slice_sum[T]() {
	a := v2(T(1), T(2))
	b := v2(T(3), T(4))
	assert vec2_select(bvec2(true, true), a, b) == v2(T(1), T(2))
	assert vec2_select(bvec2(true, false), a, b) == v2(T(1), T(4))
	assert vec2_select(bvec2(false, true), a, b) == v2(T(3), T(2))
	assert vec2_select(bvec2(false, false), a, b) == v2(T(3), T(4))
	assert a.extend(T(3)) == Vec3T[T]{T(1), T(2), T(3)}
	mut s := []T{len: 2}
	a.write_to_slice(mut s)
	assert vec2t_from_slice(s) == a
	mut big := []T{len: 17}
	a.write_to_slice(mut big)
	assert vec2t_from_slice(big[..2]) == a
	assert big[2..] == []T{len: 15}
	one := s2(T(1))
	assert vec2_sum([one, one]) == one + one
	two := s2(T(2))
	assert vec2_product([two, two]) == two * two
}

fn test_select_extend_slice_sum_product() {
	check_select_extend_slice_sum[f32]()
	check_select_extend_slice_sum[f64]()
	check_select_extend_slice_sum[i32]()
	check_select_extend_slice_sum[u32]()
}

fn test_align() {
	assert sizeof(Vec2) == 8
	assert sizeof(DVec2) == 16
	assert sizeof(IVec2) == 8
	assert sizeof(UVec2) == 8
}

// --- impl_vec2_signed_tests (f32, f64, i32) -------------------------------------------

fn check_signed[T]() {
	one := s2(T(1))
	assert Vec2T[T]{}.is_negative_bitmask() == 0b00
	assert one.is_negative_bitmask() == 0b00
	assert one.neg().is_negative_bitmask() == 0b11
	assert v2(T(-1), T(2)).is_negative_bitmask() == 0b01
	assert v2(T(8), T(3)).is_negative_bitmask() == 0b00
	assert v2(T(3), T(-4)).is_negative_bitmask() == 0b10
	assert v2(T(-2), T(-6)).is_negative_bitmask() == 0b11
	assert Vec2T[T]{}.is_negative_mask() == bvec2(false, false)
	assert one.neg().is_negative_mask() == bvec2(true, true)
	assert v2(T(-1), T(2)).is_negative_mask() == bvec2(true, false)
	assert v2(T(3), T(-4)).is_negative_mask() == bvec2(false, true)
	// test_abs
	assert Vec2T[T]{}.abs() == Vec2T[T]{}
	assert one.abs() == one
	assert one.neg().abs() == one
	// test_dot_signed, test_length_squared_signed
	x := v2(T(1), T(0))
	y := v2(T(0), T(1))
	assert x.dot(x.neg()) == T(-1)
	assert y.mul_scalar(T(-3)).length_squared() == T(9)
	assert x.distance_squared(y) == T(2)
	assert x.mul_scalar(T(2)).distance_squared(y.mul_scalar(T(-3))) == T(13)
	// test_neg
	a := v2(T(1), T(2))
	assert a.neg() == v2(T(-1), T(-2))
	// test_perp, test_rotate
	v1 := v2(T(1), T(2))
	vv := v2(T(1), T(1))
	assert v1.perp() == v2(T(-2), T(1))
	assert v1.perp().dot(v1) == T(0)
	assert vv.perp().dot(vv) == T(0)
	assert v1.perp().dot(vv) == v1.perp_dot(vv)
	assert v2(T(0), T(1)).rotate(v2(T(1), T(1))) == v2(T(-1), T(1))
	// test_div_euclid, test_rem_euclid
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

fn test_neg_signed_zero() {
	assert libm_bits(vec2(0, 0).neg().x) == 0x8000_0000
	assert vec2(-0.0, 0.0).neg().x == 0 && libm_bits(vec2(-0.0, 0.0).neg().y) == 0x8000_0000
}

// --- impl_vec2_signed_integer_tests and unsigned (i32, u32) ---------------------------

fn test_signum_int() {
	assert ivec2_zero.signum() == ivec2_zero
	assert ivec2_one.signum() == ivec2_one
	assert ivec2_one.neg().signum() == ivec2_one.neg()
}

fn test_checked_ops_int() {
	// IVec2
	assert ivec2_max.checked_add(ivec2_one) == none
	assert ivec2_max.checked_add(ivec2_x) == none
	assert ivec2_max.checked_add(ivec2_y) == none
	assert ivec2_max.checked_add(ivec2_zero)? == ivec2_max
	assert ivec2_min.checked_sub(ivec2_one) == none
	assert ivec2_min.checked_sub(ivec2_x) == none
	assert ivec2_min.checked_sub(ivec2_zero)? == ivec2_min
	assert ivec2_min.checked_mul(ivec2_min) == none
	assert ivec2_max.checked_mul(ivec2_min) == none
	assert ivec2_min.checked_mul(ivec2_max) == none
	assert ivec2_max.checked_mul(ivec2_max) == none
	assert ivec2_zero.checked_mul(ivec2_min)? == ivec2_zero
	assert ivec2_max.checked_mul(ivec2_zero)? == ivec2_zero
	assert ivec2_min.checked_mul(ivec2_one)? == ivec2_min
	assert ivec2_max.checked_mul(ivec2_one)? == ivec2_max
	assert ivec2_one.checked_mul(ivec2_one)? == ivec2_one
	assert ivec2_min.checked_div(ivec2_zero) == none
	assert ivec2_max.checked_div(ivec2_zero) == none
	assert ivec2_max.checked_div(ivec2_x) == none
	assert ivec2_max.checked_div(ivec2_y) == none
	assert ivec2_zero.checked_div(ivec2_one)? == ivec2_zero
	assert ivec2_min.checked_div(ivec2_one)? == ivec2_min
	assert ivec2_max.checked_div(ivec2_one)? == ivec2_max
	// UVec2
	assert uvec2_max.checked_add(uvec2_one) == none
	assert uvec2_max.checked_add(uvec2_x) == none
	assert uvec2_max.checked_add(uvec2_zero)? == uvec2_max
	assert uvec2_zero.checked_sub(uvec2_one) == none
	assert uvec2_zero.checked_sub(uvec2_x) == none
	assert uvec2_zero.checked_sub(uvec2_zero)? == uvec2_min
	assert uvec2_max.checked_mul(uvec2_max) == none
	assert uvec2_max.checked_mul(uvec2_zero)? == uvec2_zero
	assert uvec2_max.checked_mul(uvec2_one)? == uvec2_max
	assert uvec2_one.checked_mul(uvec2_one)? == uvec2_one
	assert uvec2_max.checked_div(uvec2_zero) == none
	assert uvec2_max.checked_div(uvec2_x) == none
	assert uvec2_zero.checked_div(uvec2_one)? == uvec2_zero
	assert uvec2_max.checked_div(uvec2_one)? == uvec2_max
}

fn test_manhattan_chebyshev() {
	assert ivec2(5, 2).manhattan_distance(ivec2(23, 16)) == 32
	assert ivec2(30, 11).manhattan_distance(ivec2(30, 11)) == 0
	assert ivec2(-8, -23).manhattan_distance(ivec2(12, 7)) == 50
	assert ivec2(5, 2).checked_manhattan_distance(ivec2(23, 16))? == 32
	assert ivec2(-8, -23).checked_manhattan_distance(ivec2(12, 7))? == 50
	assert ivec2(i32_min, i32_min).checked_manhattan_distance(ivec2(i32_max, i32_max)) == none
	assert ivec2(5, 2).chebyshev_distance(ivec2(23, 16)) == 18
	assert ivec2(30, 11).chebyshev_distance(ivec2(30, 11)) == 0
	assert ivec2(-8, -23).chebyshev_distance(ivec2(12, 7)) == 30
	assert uvec2(5, 2).manhattan_distance(uvec2(23, 16)) == 32
	assert uvec2(30, 11).manhattan_distance(uvec2(30, 11)) == 0
	assert uvec2(5, 2).checked_manhattan_distance(uvec2(23, 16))? == 32
	assert uvec2(0, 0).checked_manhattan_distance(uvec2(u32_max, u32_max)) == none
	assert uvec2(5, 2).chebyshev_distance(uvec2(23, 16)) == 18
}

// --- impl_vec_wrapping_saturating_tests (i32 signed, u32 unsigned) ---------------------

fn test_wrapping_int() {
	assert ivec2(i32_max, 5).wrapping_add(ivec2(1, 3)) == ivec2(i32_min, 8)
	assert ivec2(i32_min, 5).wrapping_sub(ivec2(1, 3)) == ivec2(i32_max, 2)
	assert ivec2(i32_max, 5).wrapping_mul(ivec2(3, 3)) == ivec2(i32(2147483645), 15)
	assert ivec2(i32_max, 5).wrapping_div(ivec2(3, 3)) == ivec2(i32_max / 3, 1)
	assert uvec2(u32_max, 5).wrapping_add(uvec2(1, 3)) == uvec2(0, 8)
	assert uvec2(0, 5).wrapping_sub(uvec2(1, 3)) == uvec2(u32_max, 2)
	assert uvec2(u32_max, 5).wrapping_mul(uvec2(3, 3)) == uvec2(u32(4294967293), 15)
	assert uvec2(u32_max, 5).wrapping_div(uvec2(3, 3)) == uvec2(u32_max / 3, 1)
}

fn test_saturating_int() {
	assert ivec2(i32_max, i32_min).saturating_add(ivec2(1, -1)) == ivec2(i32_max, i32_min)
	assert ivec2(i32_min, i32_max).saturating_sub(ivec2(1, -1)) == ivec2(i32_min, i32_max)
	assert ivec2(i32_max, i32_min).saturating_mul(ivec2(2, 2)) == ivec2(i32_max, i32_min)
	assert ivec2(i32_max, i32_min).saturating_div(ivec2(2, 2)) == ivec2(i32_max / 2, i32_min / 2)
	assert uvec2(u32_max, u32_max).saturating_add(uvec2(1, u32_max)) == uvec2(u32_max, u32_max)
	assert uvec2(0, u32_max).saturating_sub(uvec2_one) == uvec2(0, u32_max - 1)
	assert uvec2(u32_max, u32_max).saturating_mul(uvec2(2, u32_max)) == uvec2(u32_max, u32_max)
	assert uvec2(u32_max, u32_max).saturating_div(uvec2(2, u32_max)) == uvec2(u32_max / 2, 1)
}

fn test_mixed_sign_int() {
	assert ivec2_max.checked_add_unsigned(uvec2_one) == none
	assert ivec2_neg_one.checked_add_unsigned(uvec2_one)? == ivec2_zero
	assert ivec2_min.checked_sub_unsigned(uvec2_one) == none
	assert ivec2_zero.checked_sub_unsigned(uvec2_one)? == ivec2_neg_one
	assert ivec2(i32_max, i32_max).wrapping_add_unsigned(uvec2_one) == ivec2(i32_min, i32_min)
	assert ivec2(i32_min, i32_min).wrapping_sub_unsigned(uvec2_one) == ivec2(i32_max, i32_max)
	assert ivec2(i32_max, i32_max).saturating_add_unsigned(uvec2_one) == ivec2(i32_max, i32_max)
	assert ivec2(i32_min, i32_min).saturating_sub_unsigned(uvec2_one) == ivec2(i32_min, i32_min)
	assert uvec2_max.checked_add_signed(ivec2_one) == none
	assert uvec2_one.checked_add_signed(ivec2_neg_one)? == uvec2_zero
	assert uvec2(u32_max, u32_max).wrapping_add_signed(ivec2_one) == uvec2(0, 0)
	assert uvec2(u32_max, u32_max).saturating_add_signed(ivec2_one) == uvec2(u32_max, u32_max)
}

fn test_try_from() {
	// impl_vec2_i32_try_from_tests (u32 source) and the u32 ones (i32 source)
	assert uvec2(1, 2).try_into_ivec2()! == ivec2(1, 2)
	if _ := uvec2(u32_max, 2).try_into_ivec2() {
		assert false
	}
	if _ := uvec2(1, u32_max).try_into_ivec2() {
		assert false
	}
	assert ivec2(1, 2).try_into_uvec2()! == uvec2(1, 2)
	if _ := ivec2(-1, 2).try_into_uvec2() {
		assert false
	}
	if _ := ivec2(1, -2).try_into_uvec2() {
		assert false
	}
	// dvec2 test_try_from: lossless conversions
	assert vec2(1, 2).as_dvec2() == dvec2(1, 2)
	assert ivec2(1, 2).as_dvec2() == dvec2(1, 2)
	assert uvec2(1, 2).as_dvec2() == dvec2(1, 2)
}

fn test_as() {
	// impl_as_from_vec / dvec / ivec / uvec, for the enabled types
	assert vec2(-1, -2).as_dvec2() == dvec2(-1, -2)
	assert vec2(-1, -2).as_ivec2() == ivec2(-1, -2)
	assert vec2(1, 2).as_uvec2() == uvec2(1, 2)
	assert dvec2(-1, -2).as_vec2() == vec2(-1, -2)
	assert dvec2(-1, -2).as_ivec2() == ivec2(-1, -2)
	assert dvec2(1, 2).as_uvec2() == uvec2(1, 2)
	assert ivec2(-1, -2).as_vec2() == vec2(-1, -2)
	assert ivec2(-1, -2).as_dvec2() == dvec2(-1, -2)
	assert ivec2(1, 2).as_uvec2() == uvec2(1, 2)
	assert uvec2(1, 2).as_vec2() == vec2(1, 2)
	assert uvec2(1, 2).as_dvec2() == dvec2(1, 2)
	assert uvec2(1, 2).as_ivec2() == ivec2(1, 2)
	// Rust's `as` saturates float to integer (not tested by glam; Volery's guarantee).
	assert vec2(f32_nan, 1e20).as_ivec2() == ivec2(0, i32_max)
	assert vec2(-5, 3.9).as_uvec2() == uvec2(0, 3)
}

// impl_vec_scalar_shift_op_test / impl_vec_shift_op_test / bit op tests
fn check_shift_bit_ops[T](t_min int, t_max int) {
	for x in t_min .. t_max {
		for y in t_min .. t_max {
			lhs := v2(T(x), T(y))
			for rhs in 0 .. 2 {
				assert lhs.shl_scalar(rhs) == v2(T(x) << u32(rhs), T(y) << u32(rhs))
				assert lhs.shr_scalar(rhs) == v2(T(x) >> u32(rhs), T(y) >> u32(rhs))
			}
			// Expected values via int operations: the same low 32 bits for
			// these ranges (V's checker cannot type `&` on a bare T here).
			for rhs in t_min .. t_max {
				r := T(rhs)
				assert lhs.bitand_scalar(r) == v2(T(x & rhs), T(y & rhs))
				assert lhs.bitor_scalar(r) == v2(T(x | rhs), T(y | rhs))
				assert lhs.bitxor_scalar(r) == v2(T(x ^ rhs), T(y ^ rhs))
			}
			assert lhs.not() == v2(T(~x), T(~y))
			for x2 in t_min .. t_max {
				for y2 in t_min .. t_max {
					rhs := v2(T(x2), T(y2))
					assert lhs.bitand(rhs) == v2(T(x & x2), T(y & y2))
					assert lhs.bitor(rhs) == v2(T(x | x2), T(y | y2))
					assert lhs.bitxor(rhs) == v2(T(x ^ x2), T(y ^ y2))
				}
			}
			// Shift by vectors with components 0..2 (glam's shift_*_by_ivec2/uvec2).
			for x2 in 0 .. 2 {
				for y2 in 0 .. 2 {
					assert lhs.shl_ivec2(ivec2(i32(x2), i32(y2))) == v2(T(x) << u32(x2), T(y) << u32(y2))
					assert lhs.shr_ivec2(ivec2(i32(x2), i32(y2))) == v2(T(x) >> u32(x2), T(y) >> u32(y2))
					assert lhs.shl_uvec2(uvec2(u32(x2), u32(y2))) == v2(T(x) << u32(x2), T(y) << u32(y2))
					assert lhs.shr_uvec2(uvec2(u32(x2), u32(y2))) == v2(T(x) >> u32(x2), T(y) >> u32(y2))
				}
			}
		}
	}
}

fn test_vec2_shift_and_bit_ops() {
	check_shift_bit_ops[i32](-2, 2)
	check_shift_bit_ops[u32](0, 2)
}

// --- impl_vec2_float_tests (f32, f64) and impl_vec_float_normalize_tests ---------------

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

fn approx2[T](a Vec2T[T], b Vec2T[T], eps T) bool {
	return a.abs_diff_eq(b, eps)
}

fn approx1[T](a T, b T, eps T) bool {
	d := a - b
	return (if d < 0 { -d } else { d }) <= eps
}

fn check_normalize[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	max := s_max_value[T]()
	min_positive := min_positive_of[T]()
	fx := fn (x T) Vec2T[T] {
		return Vec2T[T]{x, T(0)}
	}
	y := Vec2T[T]{T(0), T(1)}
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
	mut bads := []Vec2T[T]{}
	bads << fx(T(0))
	bads << fx(min_positive)
	bads << fx(inf)
	bads << fx(nan)
	bads << fx(max)
	bads << Vec2T[T]{max, max}
	for bad in bads {
		assert bad.try_normalize() == none
		// test_normalize_or, test_normalize_or_zero
		assert bad.normalize_or(y) == y
		assert bad.normalize_or_zero() == Vec2T[T]{}
		// test_normalize_and_length
		n, l := bad.normalize_and_length()
		assert n == Vec2T[T]{T(1), T(0)} && l == T(0)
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

fn check_float_basics[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	nanv := Vec2T[T]{nan, nan}
	assert nanv.is_nan()
	assert !nanv.is_finite()
	// test_length
	x := v2(T(1), T(0))
	y := v2(T(0), T(1))
	assert x.mul_scalar(T(-2)).length() == T(2)
	assert y.mul_scalar(T(3)).length() == T(3)
	assert x.distance(y) == s_sqrt(T(2))
	assert x.mul_scalar(T(3)).distance(y.mul_scalar(T(-4))) == T(5)
	assert x.mul_scalar(T(-5)).distance(y.mul_scalar(T(12))) == T(13)
	assert x.mul_scalar(T(2)).normalize() == x
	assert v2(T(1), T(2)).dot(v2(T(3), T(4))) == T(1 * 3 + 2 * 4)
	assert v2(T(2), T(3)).length() == s_sqrt(T(2) * T(2) + T(3) * T(3))
	assert v2(T(2), T(3)).length_recip() == T(1) / s_sqrt(T(2) * T(2) + T(3) * T(3))
	assert v2(T(2), T(3)).normalize().is_normalized()
	assert v2(T(2), T(3)).normalize() == v2(T(2), T(3)).div_scalar(s_sqrt(T(2) * T(2) +
		T(3) * T(3)))
	assert v2(T(2), T(4)).recip() == v2(T(0.5), T(0.25))
	// test_project_reject
	assert v2(T(1), T(1)).project_onto(v2(T(0), T(2))) == v2(T(0), T(1))
	assert v2(T(1), T(1)).reject_from(v2(T(0), T(2))) == v2(T(1), T(0))
	assert v2(T(1), T(1)).project_onto_normalized(v2(T(0), T(1))) == v2(T(0), T(1))
	assert v2(T(1), T(1)).reject_from_normalized(v2(T(0), T(1))) == v2(T(1), T(0))
	// test_min_max_nan and test_min_max_element_nan: glam's scalar-math rules
	zero := Vec2T[T]{}
	assert !nanv.min(zero).is_nan_mask().all()
	assert zero.min(nanv).is_nan_mask().all()
	assert nanv.min(nanv).is_nan_mask().all()
	assert !nanv.max(zero).is_nan_mask().all()
	assert zero.max(nanv).is_nan_mask().all()
	assert nanv.max(nanv).is_nan_mask().all()
	v := v2(T(2), nan)
	assert s_is_nan(v.min_element())
	assert s_is_nan(v.max_element())
	// test_clamp_nan (scalar-math rules)
	one := s2(T(1))
	assert nanv.clamp(one.neg(), one) == one.neg()
	assert nanv.clamp(nanv, one) == one
	assert nanv.clamp(one.neg(), nanv).is_nan_mask().all()
	// test_signum
	assert zero.signum() == one
	assert zero.neg().signum() == one.neg()
	assert one.signum() == one
	assert one.neg().signum() == one.neg()
	assert s2(inf).signum() == one
	assert s2(-inf).signum() == one.neg()
	assert nanv.signum().is_nan_mask().all()
	// test_float_is_negative_bitmask
	assert zero.neg().is_negative_bitmask() == 0b11
	assert zero.neg().is_negative_mask() == bvec2(true, true)
}

fn test_float_basics() {
	check_float_basics[f32]()
	check_float_basics[f64]()
}

fn check_copysign[T]() {
	inf := inf_of[T]()
	zero := Vec2T[T]{}
	one := s2(T(1))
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
	assert s2(inf).copysign(one) == s2(inf)
	assert s2(inf).copysign(one.neg()) == s2(-inf)
	assert s2(-inf).copysign(one) == s2(inf)
	assert s2(-inf).copysign(one.neg()) == s2(-inf)
	nanv := s2(nan_of[T]())
	assert nanv.copysign(one).is_nan_mask().all()
	assert nanv.copysign(one.neg()).is_nan_mask().all()
}

fn test_copysign() {
	check_copysign[f32]()
	check_copysign[f64]()
}

fn check_rounding[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	// test_round
	assert v2(T(1.35), T(0)).round().x == T(1)
	assert v2(T(0), T(1.5)).round().y == T(2)
	assert v2(T(0), T(-15.5)).round().y == T(-16)
	assert v2(T(0), T(0)).round().y == T(0)
	assert v2(T(0), T(21.1)).round().y == T(21)
	assert v2(T(0), T(11.123)).round().y == T(11)
	assert v2(T(0), T(11.499)).round().y == T(11)
	assert v2(T(0.5), T(-0.5)).round() == v2(T(1), T(-1))
	assert v2(T(2.5), T(-2.5)).round() == v2(T(3), T(-3))
	assert v2(-inf, inf).round() == v2(-inf, inf)
	assert s_is_nan(v2(nan, T(0)).round().x)
	// test_floor
	assert v2(T(1.35), T(-1.5)).floor() == v2(T(1), T(-2))
	assert v2(inf, -inf).floor() == v2(inf, -inf)
	assert s_is_nan(v2(nan, T(0)).floor().x)
	assert v2(T(-2000000.123), T(10000000.123)).floor() == v2(T(-2000001), T(10000000))
	// test_fract_gl, test_fract
	assert approx2(v2(T(1.35), T(-1.5)).fract_gl(), v2(T(0.35), T(0.5)), eps_of[T]())
	assert approx2(v2(T(-2000000.123), T(1000000.123)).fract_gl(), v2(T(0.877), T(0.123)),
		T(0.002))
	assert approx2(v2(T(1.35), T(-1.5)).fract(), v2(T(0.35), T(-0.5)), eps_of[T]())
	assert approx2(v2(T(-2000000.123), T(1000000.123)).fract(), v2(T(-0.123), T(0.123)),
		T(0.002))
	// test_ceil
	assert v2(T(1.35), T(-1.5)).ceil() == v2(T(2), T(-1))
	assert v2(inf, -inf).ceil() == v2(inf, -inf)
	assert s_is_nan(v2(nan, T(0)).ceil().x)
	assert v2(T(-2000000.123), T(1000000.123)).ceil() == v2(T(-2000000), T(1000001))
	// test_trunc
	assert v2(T(1.35), T(-1.5)).trunc() == v2(T(1), T(-1))
	assert v2(inf, -inf).trunc() == v2(inf, -inf)
	assert s_is_nan(v2(T(0), nan).trunc().y)
	assert v2(T(-0.0), T(-2000000.123)).trunc() == v2(T(-0.0), T(-2000000))
}

fn test_rounding() {
	check_rounding[f32]()
	check_rounding[f64]()
}

fn check_lerp_move[T]() {
	e := eps_of[T]()
	v0 := s2(T(-1))
	v1 := s2(T(1))
	// test_lerp
	assert approx2(v0, v0.lerp(v1, T(0)), e)
	assert approx2(v1, v0.lerp(v1, T(1)), e)
	assert approx2(Vec2T[T]{}, v0.lerp(v1, T(0.5)), e)
	// test_lerp_big_difference
	big := s2(T(-1e30))
	sixteen := s2(T(16))
	assert approx2(big, big.lerp(sixteen, T(0)), e)
	assert approx2(sixteen, big.lerp(sixteen, T(1)), e)
	// test_lerp_monotonic
	assert approx2(v0, v0.lerp_monotonic(v1, T(0)), e)
	assert approx2(v1, v0.lerp_monotonic(v1, T(1)), e)
	assert approx2(Vec2T[T]{}, v0.lerp_monotonic(v1, T(0.5)), e)
	a := s2(T(0.1))
	assert a == a.lerp_monotonic(a, T(0.25))
	b := s2(T(0.1000001))
	mut prev := a.lerp_monotonic(b, T(0))
	for i in 1 .. 101 {
		s := T(i) / T(100)
		v := a.lerp_monotonic(b, s)
		assert v.cmpge(prev).all(), 'not monotonic at s = ${s}'
		prev = v
	}
	assert approx2(s2(T(-3)), v0.lerp_monotonic(v1, T(-1)), e)
	assert approx2(s2(T(3)), v0.lerp_monotonic(v1, T(2)), e)
	assert Vec2T[T]{} == big.lerp_monotonic(sixteen, T(1))
	max := s2(s_max_value[T]())
	assert Vec2T[T]{} == max.lerp(max.neg(), T(0.5))
	overflowed := max.lerp_monotonic(max.neg(), T(0.5))
	assert !overflowed.is_finite()
	assert !overflowed.is_nan()
	assert max.lerp_monotonic(max.neg(), T(0)).is_nan()
	// test_move_towards
	assert approx2(v0, v0.move_towards(v1, T(0)), e)
	assert approx2(v1, v0.move_towards(v1, v0.distance(v1)), e)
	assert approx2(v1, v0.move_towards(v1, v0.distance(v1) + T(1)), e)
	// test_midpoint
	v2_ := v2(T(-1.5), T(0))
	assert approx2(Vec2T[T]{}, v0.midpoint(v1), e)
	assert approx2(v2(T(-0.25), T(0.5)), v1.midpoint(v2_), e)
}

fn test_lerp_move_midpoint() {
	check_lerp_move[f32]()
	check_lerp_move[f64]()
}

fn check_rotate_towards[T]() {
	frac_pi_2 := T(1.57079632679489661923132169163975144)
	frac_pi_4 := T(0.785398163397448309615660845819875721)
	eps := T(10) * eps_of[T]()
	e := eps_of[T]()
	x := v2(T(1), T(0))
	y := v2(T(0), T(1))
	ny := y.neg()
	nx := x.neg()
	h := s_sqrt(T(2)) / T(2)
	assert approx2(x, x.rotate_towards(x, frac_pi_2), eps)
	assert approx2(y.mul_scalar(T(2)), y.mul_scalar(T(2)).rotate_towards(y, frac_pi_2), e)
	assert approx2(nx, nx.rotate_towards(nx, frac_pi_2), e)
	assert approx2(x, x.rotate_towards(ny, T(0)), eps)
	assert approx2(v2(h, -h), x.rotate_towards(ny, frac_pi_4), eps)
	assert approx2(ny, x.rotate_towards(ny, frac_pi_2), eps)
	assert approx2(ny, x.rotate_towards(ny, frac_pi_2 * T(1.5)), eps)
	assert approx2(v2(h, h), x.rotate_towards(ny, -frac_pi_4), eps)
	assert approx2(y, x.rotate_towards(ny, -frac_pi_2), eps)
	assert approx2(y, x.rotate_towards(ny, -frac_pi_2 * T(1.5)), eps)
	assert approx2(ny.mul_scalar(T(2)), x.mul_scalar(T(2)).rotate_towards(ny, frac_pi_2),
		eps)
	assert approx2(ny, x.rotate_towards(ny.mul_scalar(T(2)), frac_pi_2), eps)
	assert approx2(y, x.rotate_towards(nx, frac_pi_2), eps)
}

fn test_rotate_towards() {
	check_rotate_towards[f32]()
	check_rotate_towards[f64]()
}

fn check_finite_and_transcendentals[T]() {
	nan := nan_of[T]()
	inf := inf_of[T]()
	// test_is_finite
	assert v2(T(0), T(0)).is_finite()
	assert v2(T(-1e-10), T(1e10)).is_finite()
	assert !v2(inf, T(0)).is_finite()
	assert !v2(T(0), nan).is_finite()
	assert !v2(T(0), -inf).is_finite()
	assert !v2(inf, -inf).is_finite()
	assert !s2(inf).is_finite()
	assert !s2(-inf).is_finite()
	assert v2(T(-1), T(2)).is_finite_mask().all()
	assert !v2(inf, T(1)).is_finite_mask().all()
	// test_powf
	assert v2(T(2), T(4)).powf(T(2)) == v2(T(4), T(16))
	// test_exp, test_exp2, test_ln, test_log2, test_sqrt, test_sin, test_cos, test_sin_cos
	e := eps_of[T]()
	assert approx2(v2(T(1), T(2)).exp(), v2(s_exp(T(1)), s_exp(T(2))), e)
	assert approx2(v2(T(1), T(2)).exp2(), v2(s_exp2(T(1)), s_exp2(T(2))), T(1e-5))
	assert approx2(v2(T(1), T(2)).ln(), v2(s_ln(T(1)), s_ln(T(2))), T(1e-5))
	assert s2(T(-1)).ln().is_nan()
	assert Vec2T[T]{}.ln() == s2(-inf)
	assert approx2(v2(T(1), T(2)).log2(), v2(s_log2(T(1)), s_log2(T(2))), T(1e-5))
	assert s2(T(-1)).log2().is_nan()
	assert Vec2T[T]{}.log2() == s2(-inf)
	assert approx2(v2(T(1), T(2)).sqrt(), v2(s_sqrt(T(1)), s_sqrt(T(2))), T(1e-5))
	assert s2(T(-1)).sqrt().is_nan()
	assert approx2(v2(T(1), T(2)).sin(), v2(s_sin(T(1)), s_sin(T(2))), T(1e-5))
	assert approx2(v2(T(1), T(2)).cos(), v2(s_cos(T(1)), s_cos(T(2))), T(1e-5))
	sv, cv := v2(T(1), T(2)).sin_cos()
	assert approx2(sv, v2(s_sin(T(1)), s_sin(T(2))), T(1e-5))
	assert approx2(cv, v2(s_cos(T(1)), s_cos(T(2))), T(1e-5))
	// test_step: glam compares with FloatExt::step, `value < self ? 0 : 1`.
	assert approx2(v2(T(1), T(2)).step(s2(T(2.5))), v2(T(1), T(1)), T(1e-5))
	assert v2(T(3), T(2)).step(s2(T(2.5))) == v2(T(0), T(1))
	// test_smoothstep
	t := v2(T(0), T(0.75))
	assert approx2(v2(T(-2), T(2)).smoothstep(s2(T(-1)), s2(T(3))), t * t * (s2(T(3)) - s2(T(2)) * t),
		T(1e-5))
	// test_saturate
	assert approx2(v2(T(1), T(2)).saturate(), v2(T(1), T(1)), T(1e-5))
	// test_mul_add
	assert v2(T(1), T(1)).mul_add(v2(T(0.5), T(2)), v2(T(-1), T(-1))) == v2(T(-0.5), T(1))
}

fn test_finite_and_transcendentals() {
	check_finite_and_transcendentals[f32]()
	check_finite_and_transcendentals[f64]()
}

fn check_angles[T]() {
	frac_pi_2 := T(1.57079632679489661923132169163975144)
	pi := T(3.14159265358979323846264338327950288)
	e := eps_of[T]()
	x := v2(T(1), T(0))
	y := v2(T(0), T(1))
	// test_angle_to
	assert approx1(x.angle_to(y), frac_pi_2, T(1e-6))
	assert approx1(v2(T(10), T(0)).angle_to(v2(T(0), T(5))), frac_pi_2, T(1e-6))
	assert approx1(v2(T(-1), T(0)).angle_to(y), -frac_pi_2, T(1e-6))
	assert approx2(x.rotate_angle(x.angle_to(y)), y, e)
	// test_rotate_angle
	assert approx2(y, x.rotate_angle(frac_pi_2), T(1e-6))
	assert approx2(x.neg(), x.rotate_angle(pi), T(1e-6))
	assert approx2(y.neg(), x.rotate_angle(T(3) * frac_pi_2), T(1e-6))
	assert approx2(x, x.rotate_angle(T(0)), T(1e-6))
	assert approx2(x.rotate_angle(frac_pi_2), x.rotate(vec2t_from_angle[T](frac_pi_2)), T(1e-6))
	// test_angle_conversion
	for angle in [T(0), frac_pi_2, pi, -frac_pi_2] {
		vec := vec2t_from_angle[T](angle)
		expected := if angle == T(0) {
			x
		} else if angle == frac_pi_2 {
			y
		} else if angle == pi {
			x.neg()
		} else {
			y.neg()
		}
		assert approx2(vec, expected, e)
		if angle == pi {
			assert approx1(s_abs(vec.to_angle()), angle, T(1e-6))
		} else {
			assert approx1(vec.to_angle(), angle, e)
		}
	}
	// test_reflect, test_refract
	assert approx2(v2(T(1), T(-1)).reflect(y), s2(T(1)), e)
	incident := s2(T(-1)).normalize()
	normal := s2(T(1)).normalize()
	assert approx2(incident.refract(normal, T(0.5)), incident, e)
	incident2 := v2(T(1), T(-1)).normalize()
	assert approx2(incident2.refract(y, T(1.5)), Vec2T[T]{}, e)
}

fn test_angles() {
	check_angles[f32]()
	check_angles[f64]()
}

fn check_clamp_length[T]() {
	assert v2(T(12), T(16)).clamp_length(T(7), T(10)) == v2(T(6), T(8))
	assert v2(T(2), T(1)).clamp_length(T(0.5), T(5)) == v2(T(2), T(1))
	assert v2(T(0.6), T(0.8)).clamp_length(T(10), T(20)) == v2(T(6), T(8))
	assert v2(T(12), T(16)).clamp_length_max(T(10)) == v2(T(6), T(8))
	assert v2(T(2), T(1)).clamp_length_max(T(5)) == v2(T(2), T(1))
	assert v2(T(2), T(1)).clamp_length_min(T(0.5)) == v2(T(2), T(1))
	assert v2(T(0.6), T(0.8)).clamp_length_min(T(10)) == v2(T(6), T(8))
}

fn test_clamp_length() {
	check_clamp_length[f32]()
	check_clamp_length[f64]()
}

fn test_fmt_float() {
	assert vec2(1, 2).str_prec(2) == '[1.00, 2.00]'
	assert dvec2(1, 2).str_prec(2) == '[1.00, 2.00]'
	assert vec2(1.5, -0.25).str() == '[1.5, -0.25]'
}

// --- compile-time rejection: float-only and integer-only methods ---------------------

fn build_fixture(name string) os.Result {
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	out := os.join_path(os.vtmp_dir(), 'volery_math_' + name)
	return os.exec([@VEXE, '-o', out, os.join_path(os.dir(@FILE), 'testdata', name + '.v')])
}

fn test_type_restrictions_are_compile_errors() {
	// Float-only methods on integer vectors and integer-only methods on float
	// vectors fail to compile with the method's message (glam has no such
	// method on that type).
	r1 := build_fixture('float_only_on_ivec2')
	assert r1.exit_code != 0
	assert r1.output.contains('defined for float types only'), r1.output
	r2 := build_fixture('int_only_on_vec2')
	assert r2.exit_code != 0
	assert r2.output.contains('defined for integer vectors only'), r2.output
	r3 := build_fixture('neg_on_uvec2')
	assert r3.exit_code != 0
	assert r3.output.contains('neg is not defined for UVec2'), r3.output
}

fn libm_bits(x f32) u32 {
	return libm.f32_to_bits(x)
}
