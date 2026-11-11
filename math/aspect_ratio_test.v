// Tests of our own for Bevy 0.20's `AspectRatio` (bevy_math/src/aspect_ratio.rs,
// which has none), `Affine3Ext` (affine3.rs, none) and `reflection_matrix`
// (mat3.rs, none), and for `smooth_nudge` (common_traits.rs:469 and 605,
// none either).
module math

fn ar_kind(width f32, height f32) ?AspectRatioErrorKind {
	aspect_ratio(width, height) or {
		if err is AspectRatioError {
			return err.kind
		}
		panic('unexpected error ${err}')
	}
	return none
}

fn test_aspect_ratio_constructors_and_errors() {
	a := aspect_ratio(16, 9) or { panic(err) }
	assert a.ratio() == f32(16) / f32(9)
	assert a == aspect_ratio_sixteen_nine
	assert (aspect_ratio_from_pixels(1920, 1080) or { panic(err) }) == aspect_ratio_sixteen_nine
	assert (aspect_ratio_from_vec2(vec2(4, 3)) or { panic(err) }) == aspect_ratio_four_three
	assert aspect_ratio_ultrawide.ratio() == f32(21) / f32(9)

	// Bevy checks zero, then infinite, then NaN (aspect_ratio.rs:40-45).
	assert ar_kind(0, 9) or { panic('no error') } == .zero
	assert ar_kind(16, 0) or { panic('no error') } == .zero
	assert ar_kind(f32_infinity, 9) or { panic('no error') } == .infinite
	assert ar_kind(16, f32_neg_infinity) or { panic('no error') } == .infinite
	assert ar_kind(f32_nan, 9) or { panic('no error') } == .nan
	assert ar_kind(0, f32_nan) or { panic('no error') } == .zero
	assert ar_kind(f32_infinity, f32_nan) or { panic('no error') } == .infinite
	assert ar_kind(16, 9) == none
	aspect_ratio(0, 1) or {
		assert err.msg() == 'AspectRatio error: width or height is zero'
		return
	}
	assert false, 'expected an error'
}

fn test_aspect_ratio_queries() {
	assert aspect_ratio_sixteen_nine.is_landscape()
	assert !aspect_ratio_sixteen_nine.is_portrait()
	inv := aspect_ratio_sixteen_nine.inverse()
	assert inv.ratio() == f32(1) / (f32(16) / f32(9))
	assert inv.is_portrait() && !inv.is_landscape()
	sq := aspect_ratio(5, 5) or { panic(err) }
	assert sq.is_square() && !sq.is_landscape() && !sq.is_portrait()
	assert aspect_ratio_four_three < aspect_ratio_sixteen_nine
	assert aspect_ratio_ultrawide > aspect_ratio_sixteen_nine
	assert aspect_ratio_four_three <= aspect_ratio_four_three
	assert sq.str() == 'AspectRatio(1)'
}

fn test_affine3_transpose_packing() {
	a := affine3_from_scale_rotation_translation(vec3(1, 2, 3), quat_from_rotation_y(0.5),
		vec3(10, 20, 30))
	rows := a.to_transpose()
	// Row i holds row i of the 3×3 part, then translation[i].
	for i in 0 .. 3 {
		m := a.matrix3
		assert rows[i].x == m.x_axis.get(i)
		assert rows[i].y == m.y_axis.get(i)
		assert rows[i].z == m.z_axis.get(i)
		assert rows[i].w == a.translation.get(i)
	}
	assert affine3_from_transpose(rows) == a
	// A generic result (`Affine3T[f32]`) reaches the alias methods through a cast.
	g := a.inverse()
	assert Affine3(g).to_transpose()[0].w == g.translation.x
}

fn test_affine3_inverse_transpose_3x3() {
	a := affine3_from_scale_rotation_translation(vec3(2, 0.5, 4), quat_from_rotation_x(0.3),
		vec3(-1, 2, 5))
	packed, last := a.inverse_transpose_3x3()
	expected := a.matrix3.inverse().transpose()
	// Column order: x_axis, y_axis, z_axis, eight elements then the ninth.
	got := [packed[0].x, packed[0].y, packed[0].z, packed[0].w, packed[1].x, packed[1].y, packed[1].z,
		packed[1].w, last]
	want := expected.to_cols_array()
	for i in 0 .. 9 {
		assert s_abs(got[i] - want[i]) <= 1e-5, 'element ${i}: ${got[i]} vs ${want[i]}'
	}
}

fn test_reflection_matrix() {
	// Reflection across the y = 0 plane flips y.
	m := reflection_matrix(vec3(0, 1, 0))
	assert m.mul_vec3(vec3(1, 2, 3)) == vec3(1, -2, 3)
	// A Householder matrix is its own inverse and keeps lengths.
	n := vec3(1, 2, 2).normalize()
	r := reflection_matrix(n)
	v := vec3(0.3, -1.5, 2)
	assert r.mul_vec3(r.mul_vec3(v)).abs_diff_eq(v, 1e-5)
	assert s_abs(r.mul_vec3(v).length() - v.length()) <= 1e-5
	assert r.mul_vec3(n).abs_diff_eq(n.neg(), 1e-6)
}

fn test_smooth_nudge() {
	decay := s_ln(f32(10))
	// After one second the remaining distance is a tenth, whatever the steps.
	mut a := vec2(0, 0)
	for _ in 0 .. 60 {
		a.smooth_nudge(vec2(10, 0), decay, f32(1) / 60)
	}
	assert s_abs(a.x - 9) <= 1e-3
	mut b := f32(0)
	smooth_nudge(mut b, f32(10), decay, 1)
	assert s_abs(b - 9) <= 1e-5
	// The generic form dispatches to the type's own interpolation.
	mut q := quat_identity
	smooth_nudge(mut q, quat_from_rotation_z(1), decay, 1)
	assert s_abs(q.to_quatt().angle_between(quat_from_rotation_z(0.9).to_quatt())) <= 1e-5
	mut d := dir2_x
	d.smooth_nudge(dir2_y, decay, 1)
	assert s_abs(d.to_angle() - f32(0.9) * f32(1.57079632679489661923)) <= 1e-5
	// try_smooth_nudge fails on mismatched dynamic arrays and leaves `a` unchanged.
	mut xs := [f32(0), 0]
	try_smooth_nudge(mut xs, [f32(10)], decay, 1) or {
		assert err is VecInterpolateError
		assert xs == [f32(0), 0]
		return
	}
	assert false, 'expected an error'
}
