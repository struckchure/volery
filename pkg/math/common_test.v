// Bevy 0.20's `common_traits` tests (bevy_math/src/common_traits.rs:722-787)
// and glam 0.33.12's `FloatExt` tests (tests/float.rs), for f32 and f64.
module math

// --- glam tests/float.rs ----------------------------------------------------------

fn fe_approx[T](a T, b T, eps T) bool {
	return s_abs(a - b) <= eps
}

fn check_float_ext[T]() {
	// tests/float.rs:6 test_lerp
	a := T(0)
	b := T(10)
	assert lerp(a, b, T(0)) == a
	assert lerp(a, b, T(0.5)) == T(5)
	assert lerp(a, b, T(1)) == b
	assert lerp(a, a, T(0)) == a
	assert lerp(a, a, T(1)) == a

	// tests/float.rs:16 test_lerp_big_difference: the precise form gives
	// `b` at t = 1 even when the inputs differ greatly in magnitude.
	big := T(-16.0e30)
	assert lerp(big, T(16), T(0)) == big
	assert lerp(big, T(16), T(1)) == T(16)

	// tests/float.rs:25 test_inverse_lerp
	assert inverse_lerp(a, b, T(0)) == T(0)
	assert inverse_lerp(a, b, T(5)) == T(0.5)
	assert inverse_lerp(a, b, T(10)) == T(1)
	assert inverse_lerp(a, b, T(15)) == T(1.5)
	assert s_is_nan(inverse_lerp(a, a, T(0)))
	assert !s_is_finite(inverse_lerp(a, a, T(1))) && !s_is_nan(inverse_lerp(a, a, T(1)))

	// tests/float.rs:36 test_smoothstep
	assert smoothstep(T(-1), T(0), T(1)) == T(0)
	assert smoothstep(T(0), T(0), T(1)) == T(0)
	assert smoothstep(T(0.5), T(0), T(1)) == T(0.5)
	assert smoothstep(T(1), T(0), T(1)) == T(1)
	assert smoothstep(T(2), T(0), T(1)) == T(1)

	// tests/float.rs:44 test_remap
	assert remap(T(0), T(0), T(2), T(0), T(20)) == T(0)
	assert remap(T(1), T(0), T(2), T(0), T(20)) == T(10)
	assert remap(T(2), T(0), T(2), T(0), T(20)) == T(20)
	assert remap(T(-5), T(-10), T(30), T(60), T(20)) == T(55)
	// The precise `lerp`: a monotone form would give 0 here.
	assert T(20) == remap(T(2), T(0), T(2), T(-1e30), T(20))
	// A degenerate input range makes `inverse_lerp` infinite or NaN, which
	// `lerp` propagates as NaN.
	assert s_is_nan(remap(T(0), T(0), T(0), T(0), T(1)))
	assert s_is_nan(remap(T(1), T(0), T(0), T(0), T(1)))

	// tests/float.rs:57 test_fract_gl (assert_approx_eq! defaults to f32::EPSILON)
	eps := T(f32_epsilon)
	assert fe_approx(fract_gl(T(1.35)), T(0.35), eps)
	assert fe_approx(fract_gl(T(-1.5)), T(0.5), eps)
	assert fe_approx(fract_gl(T(-2000000.123)), T(0.877), T(0.002))
	assert fe_approx(fract_gl(T(1000000.123)), T(0.123), T(0.002))

	// tests/float.rs:64 test_move_towards
	assert move_towards(T(-1), T(1), T(0)) == T(-1)
	assert move_towards(T(-1), T(1), T(1)) == T(0)
	assert move_towards(T(-1), T(1), T(2)) == T(1)
	assert move_towards(T(-1), T(1), T(3)) == T(1)
	assert move_towards(T(1), T(-1), T(1)) == T(0)
	assert move_towards(T(1), T(-1), T(3)) == T(-1)
	assert move_towards(T(1), T(1), T(1)) == T(1)

	// Not in glam's tests: step and saturate (glam src/f32/float.rs).
	assert step(T(1), T(0.5)) == T(0)
	assert step(T(1), T(1)) == T(1)
	assert step(T(1), T(2)) == T(1)
	assert saturate(T(-0.5)) == T(0)
	assert saturate(T(0.25)) == T(0.25)
	assert saturate(T(3)) == T(1)
	assert s_is_nan(saturate(nan_of_t[T]()))
}

fn nan_of_t[T]() T {
	$if T is f32 {
		return f32_nan
	} $else {
		return f64_nan
	}
}

fn test_float_ext() {
	check_float_ext[f32]()
	check_float_ext[f64]()
}

// --- Bevy common_traits.rs tests ------------------------------------------------

// common_traits.rs:730
fn test_interpolate_static_arrays() {
	a := [f32(0.0), 1.0]!
	b := [f32(1.0), 0.0]!
	assert interpolate_stable(a, b, 0.25) == [f32(0.25), 0.75]!
	assert interpolate_stable(a, b, 0.5) == [f32(0.5), 0.5]!
	assert interpolate_stable(a, b, 0.75) == [f32(0.75), 0.25]!
}

// common_traits.rs:740
fn test_interpolate_dynamic_arrays() {
	mut a := [f32(0.0), 1.0]
	b := [f32(1.0), 0.0]

	assert try_interpolate_stable(a, b, 0.25) or { panic(err) } == [f32(0.25), 0.75]
	assert try_interpolate_stable(a, b, 0.5) or { panic(err) } == [f32(0.5), 0.5]
	assert try_interpolate_stable(a, b, 0.75) or { panic(err) } == [f32(0.75), 0.25]

	try_interpolate_stable_assign(mut a, b, 0.25) or { panic(err) }
	assert a == [f32(0.25), 0.75]
	try_interpolate_stable_assign(mut a, b, 0.5) or { panic(err) }
	assert a == [f32(0.625), 0.375]
	try_interpolate_stable_assign(mut a, b, 0.75) or { panic(err) }
	assert a == [f32(0.90625), 0.09375]
}

// vec_err returns the VecInterpolateError kind and its cause's kind (or '').
fn vec_err(err IError) (string, string) {
	if err is VecInterpolateError {
		mut inner := ''
		if c := err.cause {
			if c is VecInterpolateError {
				inner = '${c.kind}'
			}
		}
		return '${err.kind}', inner
	}
	return 'unexpected: ${err}', ''
}

// common_traits.rs:757
fn test_interpolate_dynamic_arrays_different_lengths() {
	mut a := [f32(0.0), 1.0]
	b := [f32(1.0), 0.0, 1.0]

	if _ := try_interpolate_stable(a, b, 0.5) {
		assert false, 'expected MismatchedLength'
	} else {
		k, _ := vec_err(err)
		assert k == 'mismatched_length'
	}
	try_interpolate_stable_assign(mut a, b, 0.5) or {
		k, _ := vec_err(err)
		assert k == 'mismatched_length'
	}
	assert a == [f32(0.0), 1.0]

	mut c := [[f32(0.0), 1.0], [f32(1.0), 0.0]]
	d := [[f32(1.0), 0.0], [f32(0.0), 1.0, 0.0]]

	if _ := try_interpolate_stable(c, d, 0.5) {
		assert false, 'expected Inner(MismatchedLength)'
	} else {
		k, inner := vec_err(err)
		assert k == 'inner'
		assert inner == 'mismatched_length'
	}
	try_interpolate_stable_assign(mut c, d, 0.5) or {
		k, inner := vec_err(err)
		assert k == 'inner'
		assert inner == 'mismatched_length'
	}
	// On failure the value is unchanged.
	assert c == [[f32(0.0), 1.0], [f32(1.0), 0.0]]
}

// Not in Bevy's tests: the types Bevy implements `StableInterpolate` for
// (common_traits.rs:477-520) dispatch through the generic function, and the
// `_assign` forms.
fn test_interpolate_stable_types() {
	assert interpolate_stable(f32(2), f32(4), 0.5) == 3
	assert interpolate_stable(vec2(0, 0), vec2(2, 4), 0.5) == vec2(1, 2)
	assert interpolate_stable(vec3(0, 0, 0), vec3(2, 4, 6), 0.5) == vec3(1, 2, 3)
	assert interpolate_stable(vec3a(0, 0, 0), vec3a(2, 4, 6), 0.5) == vec3a(1, 2, 3)
	assert interpolate_stable(vec4(0, 0, 0, 0), vec4(2, 4, 6, 8), 0.5) == vec4(1, 2, 3, 4)
	assert interpolate_stable(rot2_identity, rot2_degrees(90), 0.5) == rot2_identity.slerp(rot2_degrees(90),
		0.5)
	q := interpolate_stable(quat_identity, quat_from_rotation_z(1.0), 0.5)
	assert q == quat_identity.slerp(quat_from_rotation_z(1.0), 0.5)
	assert interpolate_stable(dir2_x, dir2_y, 0.5) == dir2_x.slerp(dir2_y, 0.5)
	assert interpolate_stable(dir3_x, dir3_y, 0.5) == dir3_x.slerp(dir3_y, 0.5)
	assert interpolate_stable(dir3a_x, dir3a_y, 0.5) == dir3a_x.slerp(dir3a_y, 0.5)
	arr := interpolate_stable([dir2_x, dir2_y]!, [dir2_y, dir2_x]!, 0.0)
	assert arr == [dir2_x, dir2_y]!

	mut v := vec3(0, 0, 0)
	v.interpolate_stable_assign(vec3(4, 4, 4), 0.25)
	assert v == vec3(1, 1, 1)
	mut d := dir2_x
	d.interpolate_stable_assign(dir2_y, 1.0)
	assert d.abs_diff_eq(vec2_y, 1e-6)
	mut x := f32(1)
	try_interpolate_stable_assign(mut x, f32(3), 0.5) or { panic(err) }
	assert x == 2
}
