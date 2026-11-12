// Bevy 0.20's direction tests (bevy_math/src/direction.rs:1251-1525), plus
// checks of the V error type and the constants. `assert_relative_eq!` is
// the `approx` crate's `relative_eq` with f32::EPSILON for both tolerances
// unless the test gives `epsilon`.
module math

const frac_pi_2_f32 = f32(1.57079632679489661923132169163975144)

// rel_eq is approx's `relative_eq` for f32 (max_relative = f32::EPSILON).
fn rel_eq(a f32, b f32, eps f32) bool {
	if a == b {
		return true
	}
	if !s_is_finite(a) || !s_is_finite(b) {
		return false
	}
	diff := s_abs(a - b)
	if diff <= eps {
		return true
	}
	largest := if s_abs(a) > s_abs(b) { s_abs(a) } else { s_abs(b) }
	return diff <= largest * f32_epsilon
}

fn rel_eq_v2(a Vec2, b Vec2, eps f32) bool {
	return rel_eq(a.x, b.x, eps) && rel_eq(a.y, b.y, eps)
}

fn rel_eq_v3(a Vec3, b Vec3, eps f32) bool {
	return rel_eq(a.x, b.x, eps) && rel_eq(a.y, b.y, eps) && rel_eq(a.z, b.z, eps)
}

fn rel_eq_v3a(a Vec3A, b Vec3A, eps f32) bool {
	return rel_eq(a.x, b.x, eps) && rel_eq(a.y, b.y, eps) && rel_eq(a.z, b.z, eps)
}

fn rel_eq_v4(a Vec4, b Vec4, eps f32) bool {
	return rel_eq(a.x, b.x, eps) && rel_eq(a.y, b.y, eps) && rel_eq(a.z, b.z, eps)
		&& rel_eq(a.w, b.w, eps)
}

fn rel_eq_rot2(a Rot2, b Rot2, eps f32) bool {
	return rel_eq(a.cos, b.cos, eps) && rel_eq(a.sin, b.sin, eps)
}

// err_kind returns the InvalidDirectionError kind as a string, or 'ok'.
fn err_kind(err IError) string {
	if err is InvalidDirectionError {
		return '${err.kind}'
	}
	return 'unexpected error: ${err}'
}

fn kind2(v Vec2) string {
	dir2(v) or { return err_kind(err) }
	return 'ok'
}

fn kind3(v Vec3) string {
	dir3(v) or { return err_kind(err) }
	return 'ok'
}

fn kind3a(v Vec3A) string {
	dir3a(v) or { return err_kind(err) }
	return 'ok'
}

fn kind4(v Vec4) string {
	dir4(v) or { return err_kind(err) }
	return 'ok'
}

// direction.rs:1252
fn test_dir2_creation() {
	assert (dir2(vec2_x.mul_scalar(12.5)) or { panic(err) }) == dir2_x
	assert kind2(vec2(0, 0)) == 'zero'
	assert kind2(vec2(f32_infinity, 0)) == 'infinite'
	assert kind2(vec2(f32_neg_infinity, 0)) == 'infinite'
	assert kind2(vec2(f32_nan, 0)) == 'nan'
	d, l := dir2_new_and_length(vec2_x.mul_scalar(6.5)) or { panic(err) }
	assert d == dir2_x
	assert l == 6.5
}

// direction.rs:1274
fn test_dir2_slerp() {
	h := s_sqrt(f32(0.5))
	assert rel_eq_v2(dir2_x.slerp(dir2_y, 0.5).Vec2, (dir2_from_xy(h, h) or { panic(err) }).Vec2, f32_epsilon)
	assert dir2_y.slerp(dir2_x, 0.0) == dir2_y
	assert rel_eq_v2(dir2_x.slerp(dir2_y, 1.0).Vec2, dir2_y.Vec2, f32_epsilon)
	assert rel_eq_v2(dir2_y.slerp(dir2_x, f32(1) / f32(3)).Vec2, (dir2_from_xy(0.5,
		s_sqrt(f32(0.75))) or { panic(err) }).Vec2, f32_epsilon)
	assert rel_eq_v2(dir2_x.slerp(dir2_y, f32(2) / f32(3)).Vec2, (dir2_from_xy(0.5,
		s_sqrt(f32(0.75))) or { panic(err) }).Vec2, f32_epsilon)
}

// direction.rs:1292
fn test_dir2_to_rotation2d() {
	assert rel_eq_rot2(dir2_east.rotation_to(dir2_north_east), rot2_frac_pi_4, f32_epsilon)
	assert rel_eq_rot2(dir2_north.rotation_from(dir2_north_east), rot2_frac_pi_4, f32_epsilon)
	assert rel_eq_rot2(dir2_south.rotation_to_x(), rot2_frac_pi_2, f32_epsilon)
	assert rel_eq_rot2(dir2_south.rotation_to_y(), rot2_pi, f32_epsilon)
	assert rel_eq_rot2(dir2_north_west.rotation_from_x(), rot2_degrees(135.0), f32_epsilon)
	assert rel_eq_rot2(dir2_north_west.rotation_from_y(), rot2_frac_pi_4, f32_epsilon)
}

// direction.rs:1302
fn test_dir2_renorm() {
	// Evil denormalized Rot2
	sin, cos := s_sin_cos(f32(1))
	k := f32(1) + f32(1e-5)
	rot2 := rot2_from_sin_cos(sin * k, cos * k)
	mut dir_a := dir2_x
	mut dir_b := dir2_x

	// Renormalizing an already normalized direction does nothing.
	assert rel_eq_v2(dir_b.Vec2, dir_b.fast_renormalize().Vec2, 0.000001)

	for _ in 0 .. 50 {
		dir_a = rot2.mul_dir2(dir_a)
		dir_b = rot2.mul_dir2(dir_b)
		dir_b = dir_b.fast_renormalize()
	}

	// `dir_a` is denormalized, `dir_b` stays normalized.
	assert !dir_a.is_normalized(), "Denormalization doesn't work, test is faulty"
	assert dir_b.is_normalized(), 'Renormalisation did not work.'
}

// direction.rs:1327
fn test_dir2_perp() {
	// Each axis rotated 90° counter-clockwise.
	assert dir2_x.perpendicular() == dir2_y
	assert dir2_y.perpendicular() == dir2_neg_x
	assert dir2_neg_x.perpendicular() == dir2_neg_y
	assert dir2_neg_y.perpendicular() == dir2_x
}

// direction.rs:1342
fn test_dir3_creation() {
	assert (dir3(vec3_x.mul_scalar(12.5)) or { panic(err) }) == dir3_x
	assert kind3(vec3(0, 0, 0)) == 'zero'
	assert kind3(vec3(f32_infinity, 0, 0)) == 'infinite'
	assert kind3(vec3(f32_neg_infinity, 0, 0)) == 'infinite'
	assert kind3(vec3(f32_nan, 0, 0)) == 'nan'
	d, l := dir3_new_and_length(vec3_x.mul_scalar(6.5)) or { panic(err) }
	assert d == dir3_x
	assert l == 6.5

	// Rotation
	assert quat_from_rotation_z(frac_pi_2_f32).mul_dir3(dir3_x).abs_diff_eq(vec3_y, 10e-6)
}

// direction.rs:1370
fn test_dir3_slerp() {
	h := s_sqrt(f32(0.5))
	assert rel_eq_v3(dir3_x.slerp(dir3_y, 0.5).Vec3, (dir3_from_xyz(h, h, 0) or { panic(err) }).Vec3,
		f32_epsilon)
	assert rel_eq_v3(dir3_y.slerp(dir3_z, 0.0).Vec3, dir3_y.Vec3, f32_epsilon)
	assert rel_eq_v3(dir3_z.slerp(dir3_x, 1.0).Vec3, dir3_x.Vec3, 0.000001)
	assert rel_eq_v3(dir3_x.slerp(dir3_z, f32(1) / f32(3)).Vec3, (dir3_from_xyz(s_sqrt(f32(0.75)),
		0, 0.5) or { panic(err) }).Vec3, 0.000001)
	assert rel_eq_v3(dir3_z.slerp(dir3_y, f32(2) / f32(3)).Vec3, (dir3_from_xyz(0,
		s_sqrt(f32(0.75)), 0.5) or { panic(err) }).Vec3, f32_epsilon)
}

// direction.rs:1389
fn test_dir3_renorm() {
	// Evil denormalized quaternion
	rot3 := quat_from_euler(.xyz, 1.0, 2.0, 3.0).mul_scalar(f32(1) + f32(1e-5))
	mut dir_a := dir3_x
	mut dir_b := dir3_x

	assert rel_eq_v3(dir_b.Vec3, dir_b.fast_renormalize().Vec3, 0.000001)

	for _ in 0 .. 50 {
		dir_a = rot3.mul_dir3(dir_a)
		dir_b = rot3.mul_dir3(dir_b)
		dir_b = dir_b.fast_renormalize()
	}

	assert !dir_a.is_normalized(), "Denormalization doesn't work, test is faulty"
	assert dir_b.is_normalized(), 'Renormalisation did not work.'
}

// direction.rs:1413
fn test_dir3a_creation() {
	assert (dir3a(vec3a_x.mul_scalar(12.5)) or { panic(err) }) == dir3a_x
	assert kind3a(vec3a(0, 0, 0)) == 'zero'
	assert kind3a(vec3a(f32_infinity, 0, 0)) == 'infinite'
	assert kind3a(vec3a(f32_neg_infinity, 0, 0)) == 'infinite'
	assert kind3a(vec3a(f32_nan, 0, 0)) == 'nan'
	d, l := dir3a_new_and_length(vec3a_x.mul_scalar(6.5)) or { panic(err) }
	assert d == dir3a_x
	assert l == 6.5

	// Rotation
	assert quat_from_rotation_z(frac_pi_2_f32).mul_dir3a(dir3a_x).abs_diff_eq(vec3a_y,
		10e-6)
}

// direction.rs:1441
fn test_dir3a_slerp() {
	h := s_sqrt(f32(0.5))
	assert rel_eq_v3a(dir3a_x.slerp(dir3a_y, 0.5).Vec3A, (dir3a_from_xyz(h, h, 0) or { panic(err) }).Vec3A,
		f32_epsilon)
	assert rel_eq_v3a(dir3a_y.slerp(dir3a_z, 0.0).Vec3A, dir3a_y.Vec3A, f32_epsilon)
	assert rel_eq_v3a(dir3a_z.slerp(dir3a_x, 1.0).Vec3A, dir3a_x.Vec3A, 0.000001)
	assert rel_eq_v3a(dir3a_x.slerp(dir3a_z, f32(1) / f32(3)).Vec3A, (dir3a_from_xyz(s_sqrt(f32(0.75)),
		0, 0.5) or { panic(err) }).Vec3A, 0.000001)
	assert rel_eq_v3a(dir3a_z.slerp(dir3a_y, f32(2) / f32(3)).Vec3A, (dir3a_from_xyz(0,
		s_sqrt(f32(0.75)), 0.5) or { panic(err) }).Vec3A, f32_epsilon)
}

// direction.rs:1460
fn test_dir3a_renorm() {
	// Evil denormalized quaternion
	rot3 := quat_from_euler(.xyz, 1.0, 2.0, 3.0).mul_scalar(f32(1) + f32(1e-5))
	mut dir_a := dir3a_x
	mut dir_b := dir3a_x

	assert rel_eq_v3a(dir_b.Vec3A, dir_b.fast_renormalize().Vec3A, 0.000001)

	for _ in 0 .. 50 {
		dir_a = rot3.mul_dir3a(dir_a)
		dir_b = rot3.mul_dir3a(dir_b)
		dir_b = dir_b.fast_renormalize()
	}

	assert !dir_a.is_normalized(), "Denormalization doesn't work, test is faulty"
	assert dir_b.is_normalized(), 'Renormalisation did not work.'
}

// direction.rs:1484
fn test_dir4_creation() {
	assert (dir4(vec4_x.mul_scalar(12.5)) or { panic(err) }) == dir4_x
	assert kind4(vec4(0, 0, 0, 0)) == 'zero'
	assert kind4(vec4(f32_infinity, 0, 0, 0)) == 'infinite'
	assert kind4(vec4(f32_neg_infinity, 0, 0, 0)) == 'infinite'
	assert kind4(vec4(f32_nan, 0, 0, 0)) == 'nan'
	d, l := dir4_new_and_length(vec4_x.mul_scalar(6.5)) or { panic(err) }
	assert d == dir4_x
	assert l == 6.5
}

// direction.rs:1506
fn test_dir4_renorm() {
	// Evil denormalized matrix
	mat4 := mat4_from_quat(quat_from_euler(.xyz, 1.0, 2.0, 3.0)).mul_scalar(f32(1) + f32(1e-5))
	mut dir_a := (dir4_from_xyzw(1, 1, 0, 0) or { panic(err) })
	mut dir_b := (dir4_from_xyzw(1, 1, 0, 0) or { panic(err) })
	assert rel_eq_v4(dir_b.Vec4, dir_b.fast_renormalize().Vec4, 0.000001)
	for _ in 0 .. 50 {
		dir_a = Dir4{mat4.mul_vec4(dir_a.Vec4)}
		dir_b = Dir4{mat4.mul_vec4(dir_b.Vec4)}
		dir_b = dir_b.fast_renormalize()
	}
	assert !dir_a.is_normalized(), "Denormalization doesn't work, test is faulty"
	assert dir_b.is_normalized(), 'Renormalisation did not work.'
}

// Not in Bevy: the V error type and its messages (spec §3.3, `dir3(v) !Dir3`).
fn test_invalid_direction_error() {
	for v, want in {
		'zero':     vec3(0, 0, 0)
		'infinite': vec3(1, f32_infinity, 0)
		'nan':      vec3(1, 2, f32_nan)
	} {
		dir3(want) or {
			assert err is InvalidDirectionError
			if err is InvalidDirectionError {
				assert '${err.kind}' == v
				assert err.msg().starts_with('The length of the direction vector is')
			}
			continue
		}
		assert false, 'expected an error for ${v}'
	}
	// Bevy classifies from the computed length: a tiny vector whose squared
	// length is still a (subnormal) f32 normalises; one whose squared length
	// underflows to 0 is `zero`.
	assert kind3(vec3(1e-20, 0, 0)) == 'ok'
	assert kind3(vec3(1e-25, 1e-25, 0)) == 'zero'
	assert invalid_direction_error_from_length(f32_nan).kind == .nan
	assert invalid_direction_error_from_length(f32_neg_infinity).kind == .infinite
	assert invalid_direction_error_from_length(0).kind == .zero
}

// Not in Bevy: the constant sets are unit length and distinct, and the
// direction types behave like their vectors (Bevy's `Deref`).
fn test_direction_constants_and_deref() {
	for d in dir2_all_neighbors {
		assert d.is_normalized()
	}
	for d in dir3_all_neighbors {
		assert d.is_normalized()
	}
	assert dir3_all_neighbors.len == 26
	assert dir3_all_neighbors[6..18] == dir3_all_edges[..]
	assert dir3_all_neighbors[18..] == dir3_all_vertices[..]
	assert dir2_cardinals == [dir2_x, dir2_neg_x, dir2_y, dir2_neg_y]!
	assert dir3_x.neg() == dir3_neg_x
	assert dir2_x.str() == '[1, 0]'
	assert dir3_y.dot(vec3_y) == 1
	assert dir3_x.to_dir3a() == dir3a_x
	assert dir3a_z.to_dir3() == dir3_z
	assert dir4_w.as_vec4() == vec4_w
	assert rel_eq_v2(dir2_from_angle(frac_pi_2_f32).Vec2, vec2_y, 1e-7)
	assert dir2_x.mul_scalar(2) == vec2(2, 0)
}
