// Bevy 0.20 bevy_color/src/srgba.rs tests, plus checks of the transfer
// function, packing and hex formatting.
module color

import volery.math

// srgba.rs:453
fn test_to_from_linear() {
	srgba := srgba_new(0.0, 0.5, 1.0, 1.0)
	linear_rgba := srgba.to_linear_rgba()
	assert linear_rgba.red == 0.0
	assert_approx_eq(linear_rgba.green, 0.2140, 0.0001)
	assert_approx_eq(linear_rgba.blue, 1.0, 0.0001)
	assert linear_rgba.alpha == 1.0
	srgba2 := linear_rgba.to_srgba()
	assert srgba2.red == 0.0
	assert_approx_eq(srgba2.green, 0.5, 0.0001)
	assert_approx_eq(srgba2.blue, 1.0, 0.0001)
	assert srgba2.alpha == 1.0
}

// srgba.rs:468
fn test_euclidean_distance() {
	// White to black
	mut a := srgba_new(0.0, 0.0, 0.0, 1.0)
	mut b := srgba_new(1.0, 1.0, 1.0, 1.0)
	assert a.distance_squared(b) == 3.0
	// Alpha shouldn't matter
	a = srgba_new(0.0, 0.0, 0.0, 1.0)
	b = srgba_new(1.0, 1.0, 1.0, 0.0)
	assert a.distance_squared(b) == 3.0
	// Red to green
	a = srgba_new(0.0, 0.0, 0.0, 1.0)
	b = srgba_new(1.0, 0.0, 0.0, 1.0)
	assert a.distance_squared(b) == 1.0
}

// srgba.rs:486
fn test_darker_lighter() {
	// Darker and lighter should be commutative.
	color := srgba_new(0.4, 0.5, 0.6, 1.0)
	darker1 := color.darker(0.1)
	darker2 := darker1.darker(0.1)
	twice_as_dark := color.darker(0.2)
	assert darker2.distance_squared(twice_as_dark) < 0.0001
	lighter1 := color.lighter(0.1)
	lighter2 := lighter1.lighter(0.1)
	twice_as_light := color.lighter(0.2)
	assert lighter2.distance_squared(twice_as_light) < 0.0001
}

fn hex_ok(s string) Srgba {
	return srgba_hex(s) or { panic('srgba_hex(${s}) failed: ${err}') }
}

fn hex_err_kind(s string) HexColorErrorKind {
	srgba_hex(s) or {
		if err is HexColorError {
			return err.kind
		}
		panic('srgba_hex(${s}): unexpected error ${err}')
	}
	panic('srgba_hex(${s}) succeeded')
}

// srgba.rs:501
fn test_hex_color() {
	assert hex_ok('FFF') == srgba_white
	assert hex_ok('FFFF') == srgba_white
	assert hex_ok('FFFFFF') == srgba_white
	assert hex_ok('FFFFFFFF') == srgba_white
	assert hex_ok('000') == srgba_black
	assert hex_ok('000F') == srgba_black
	assert hex_ok('000000') == srgba_black
	assert hex_ok('000000FF') == srgba_black
	assert hex_ok('03a9f4') == srgba_rgb_u8(3, 169, 244)
	assert hex_err_kind('yy') == .length
	assert hex_ok('#f2a') == srgba_rgb_u8(255, 34, 170)
	assert hex_ok('#e23030') == srgba_rgb_u8(226, 48, 48)
	assert hex_err_kind('#ff') == .length
	assert hex_ok('11223344') == srgba_rgba_u8(17, 34, 51, 68)
	assert hex_ok('1234') == srgba_rgba_u8(17, 34, 51, 68)
	assert hex_ok('12345678') == srgba_rgba_u8(18, 52, 86, 120)
	assert hex_ok('4321') == srgba_rgba_u8(68, 51, 34, 17)

	assert hex_err_kind('yyy') == .parse
	assert hex_err_kind('##fff') == .parse
}

// --- our own -----------------------------------------------------------------------

// Rust's `u32::from_str_radix` accepts a leading `+`, so Bevy's parser does.
fn test_hex_plus_sign_and_messages() {
	assert hex_ok('+ff') == srgba_rgb_u8(0, 255, 255)
	assert hex_err_kind('+') == .length
	assert hex_err_kind('-ff') == .parse
	assert hex_err_kind('') == .length
	assert HexColorError{
		kind: .parse
	}.msg() == 'Invalid hex string'
	assert HexColorError{
		kind: .length
	}.msg() == 'Unexpected length of hex string'
}

fn test_to_hex() {
	assert srgba_white.to_hex() == '#FFFFFF'
	assert srgba_rgb_u8(3, 169, 244).to_hex() == '#03A9F4'
	assert srgba_rgba_u8(17, 34, 51, 68).to_hex() == '#11223344'
	assert hex_ok(srgba_rgba_u8(18, 52, 86, 120).to_hex()) == srgba_rgba_u8(18, 52, 86, 120)
}

// sRGB's transfer function passes values <= 0 through unchanged (spec §3.6).
fn test_transfer_function_passes_non_positive_values_through() {
	for v in [f32(0.0), -0.0, -0.25, -1.0, -100.0] {
		assert srgba_gamma_function(v) == v
		assert srgba_gamma_function_inverse(v) == v
	}
	hdr := srgba_rgb(-0.5, 0.0, 2.0)
	lin := hdr.to_linear_rgba()
	assert lin.red == -0.5
	assert lin.blue > 2.0
	assert_approx_eq(lin.to_srgba().blue, 2.0, 1e-5)
	// The linear part and the curve meet at the documented thresholds.
	assert srgba_gamma_function(0.04045) == f32(0.04045) / f32(12.92)
	assert srgba_gamma_function_inverse(0.0031308) == f32(0.0031308) * f32(12.92)
}

// Packing to u8 is `round(clamp(v, 0, 1) * 255)` (spec §3.6).
fn test_u8_packing() {
	assert srgba_new(0.0, 1.0, 0.5, 0.25).to_u8_array() == [u8(0), 255, 128, 64]!
	assert srgba_rgb(2.0, -1.0, 0.5).to_u8_array_no_alpha() == [u8(255), 0, 128]!
	nan := srgba_rgb(math.f32_nan, 0.0, 0.0)
	assert nan.to_u8_array()[0] == 0
	assert srgba_rgba_u8(255, 0, 51, 255) == srgba_new(1.0, 0.0, 0.2, 1.0)
	assert srgba_from_u8_array([u8(0), 0, 0, 0]!) == srgba_none
}

fn test_components_and_vector_space() {
	c := srgba_new(0.1, 0.2, 0.3, 0.4)
	assert c.to_f32_array() == [f32(0.1), 0.2, 0.3, 0.4]!
	assert c.to_f32_array_no_alpha() == [f32(0.1), 0.2, 0.3]!
	assert srgba_from_f32_array(c.to_f32_array()) == c
	assert srgba_from_f32_array_no_alpha(c.to_f32_array_no_alpha()) == c.with_alpha(1.0)
	v := c.to_vec4()
	assert v.x == c.red && v.y == c.green && v.z == c.blue && v.w == c.alpha
	assert srgba_from_vec4(v) == c
	assert srgba_from_vec3(c.to_vec3()) == c.with_alpha(1.0)
	assert c + c == c.mul_scalar(2.0)
	assert c - c == srgba_zero
	assert c.neg() + c == srgba_zero
	assert c.mul_scalar(2.0).div_scalar(2.0) == c
	assert c.with_red(1.0).red == 1.0 && c.with_green(1.0).green == 1.0
		&& c.with_blue(1.0).blue == 1.0
	mut d := c
	d.set_alpha(0.0)
	assert d.alpha() == 0.0 && d.is_fully_transparent() && !d.is_fully_opaque()
	assert srgba_white.is_fully_opaque()
}

// Bevy interpolate.rs:10 `test_color_stable_interpolate`, the Srgba part
// (the rest is in linear_rgba_test.v and xyza_test.v; Laba and Oklaba are T12b).
fn test_color_stable_interpolate_srgba() {
	assert srgba_black.interpolate_stable(srgba_white, 0.5) == srgba_new(0.5, 0.5, 0.5, 1.0)
}

// Bevy color_ops.rs:206 `verify_gray`, for Srgba (Gray but not in Bevy's list).
fn test_gray_srgba() {
	assert srgba_gray(0.0) == srgba_black
	assert srgba_gray(1.0) == srgba_white
}
