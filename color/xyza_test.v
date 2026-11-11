// Bevy 0.20 bevy_color/src/xyza.rs tests, plus our own.
module color

// xyza.rs:259
fn test_to_from_srgba() {
	xyza := xyza_new(0.5, 0.5, 0.5, 1.0)
	srgba := xyza.to_srgba()
	xyza2 := srgba.to_xyza()
	assert_approx_eq(xyza.x, xyza2.x, 0.001)
	assert_approx_eq(xyza.y, xyza2.y, 0.001)
	assert_approx_eq(xyza.z, xyza2.z, 0.001)
	assert_approx_eq(xyza.alpha, xyza2.alpha, 0.001)
}

// xyza.rs:270
fn test_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.xyz.to_srgba()
		xyz2 := color.rgb.to_xyza()
		assert color.rgb.distance(rgb2) < 0.00001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.xyz.x, xyz2.x, 0.001)
		assert_approx_eq(color.xyz.y, xyz2.y, 0.001)
		assert_approx_eq(color.xyz.z, xyz2.z, 0.001)
		assert_approx_eq(color.xyz.alpha, xyz2.alpha, 0.001)
	}
}

// --- our own -----------------------------------------------------------------------

// Bevy interpolate.rs:10 `test_color_stable_interpolate`, the Xyza part.
fn test_color_stable_interpolate_xyza() {
	assert xyza_black.interpolate_stable(xyza_white, 0.5) == xyza_gray(0.5)
}

// Bevy color_ops.rs:214 `test_gray`, the Xyza case.
fn test_gray_xyza() {
	assert xyza_gray(0.0) == xyza_black
	assert xyza_gray(1.0) == xyza_white
	assert xyza_white == xyza_d65_white
}

fn test_luminance_and_vector_space() {
	c := xyza_new(0.2, 0.4, 0.6, 1.0)
	assert c.luminance() == 0.4
	assert c.with_luminance(0.9).y == 0.9
	assert c.darker(0.5).y == 0.0
	assert c.lighter(0.8).y == 1.0
	assert c.with_x(0.1).with_y(0.2).with_z(0.3) == xyza_xyz(0.1, 0.2, 0.3)
	assert c + c == c.mul_scalar(2.0)
	assert c - c == xyza_zero
	assert c.neg().x == -c.x
	assert xyza_from_f32_array(c.to_f32_array()) == c
	assert xyza_from_vec3(c.to_vec3()) == c
}

// Xyza and LinearRgba convert directly, with Bevy's matrices; Srgba and
// the hue spaces go through LinearRgba.
fn test_xyza_routes() {
	for c in test_colors() {
		assert c.xyz.to_srgba() == c.xyz.to_linear_rgba().to_srgba()
		assert c.rgb.to_xyza() == c.rgb.to_linear_rgba().to_xyza()
		assert c.xyz.to_hwba() == c.xyz.to_srgba().to_hwba()
		assert c.xyz.to_hsla() == c.xyz.to_hsva().to_hsla()
	}
	// Linear white maps to the D65 white point within the matrix precision.
	w := linear_rgba_white.to_xyza()
	assert_approx_eq(w.x, xyza_d65_white.x, 0.0001)
	assert_approx_eq(w.y, xyza_d65_white.y, 0.0001)
	assert_approx_eq(w.z, xyza_d65_white.z, 0.0001)
}
