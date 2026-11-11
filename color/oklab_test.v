// Bevy 0.20 bevy_color/src/oklaba.rs and oklcha.rs tests (prefixed
// `oklaba_` and `oklcha_`, as the two files' tests share this one), plus our
// own.
module color

import volery.math.libm

// oklaba.rs:371 `test_to_from_srgba`
fn test_oklaba_to_from_srgba() {
	oklaba := oklaba_new(0.5, 0.5, 0.5, 1.0)
	srgba := oklaba.to_srgba()
	oklaba2 := srgba.to_oklaba()
	assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
	assert_approx_eq(oklaba.a, oklaba2.a, 0.001)
	assert_approx_eq(oklaba.b, oklaba2.b, 0.001)
	assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)
}

// oklaba.rs:382 `test_to_from_srgba_2`
fn test_oklaba_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.oklab.to_srgba()
		oklab := color.rgb.to_oklaba()
		assert color.rgb.distance(rgb2) < 0.0001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert color.oklab.distance(oklab) < 0.0001, '${color.name}: ${color.oklab} != ${oklab}'
	}
}

// oklaba.rs:404 `test_to_from_linear`
fn test_oklaba_to_from_linear() {
	oklaba := oklaba_new(0.5, 0.5, 0.5, 1.0)
	linear := oklaba.to_linear_rgba()
	oklaba2 := linear.to_oklaba()
	assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
	assert_approx_eq(oklaba.a, oklaba2.a, 0.001)
	assert_approx_eq(oklaba.b, oklaba2.b, 0.001)
	assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)
}

// oklcha.rs:397 `test_to_from_srgba`
fn test_oklcha_to_from_srgba() {
	oklcha := oklcha_new(0.5, 0.5, 180.0, 1.0)
	srgba := oklcha.to_srgba()
	oklcha2 := srgba.to_oklcha()
	assert_approx_eq(oklcha.lightness, oklcha2.lightness, 0.001)
	assert_approx_eq(oklcha.chroma, oklcha2.chroma, 0.001)
	assert_approx_eq(oklcha.hue, oklcha2.hue, 0.001)
	assert_approx_eq(oklcha.alpha, oklcha2.alpha, 0.001)
}

// oklcha.rs:408 `test_to_from_srgba_2`
fn test_oklcha_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.oklch.to_srgba()
		oklch := color.rgb.to_oklcha()
		assert color.rgb.distance(rgb2) < 0.0001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert color.oklch.distance(oklch) < 0.0001, '${color.name}: ${color.oklch} != ${oklch}'
	}
}

// oklcha.rs:430 `test_to_from_linear`
fn test_oklcha_to_from_linear() {
	oklcha := oklcha_new(0.5, 0.5, 0.5, 1.0)
	linear := oklcha.to_linear_rgba()
	oklcha2 := linear.to_oklcha()
	assert_approx_eq(oklcha.lightness, oklcha2.lightness, 0.001)
	assert_approx_eq(oklcha.chroma, oklcha2.chroma, 0.001)
	assert_approx_eq(oklcha.hue, oklcha2.hue, 0.001)
	assert_approx_eq(oklcha.alpha, oklcha2.alpha, 0.001)
}

// --- our own -----------------------------------------------------------------------

// Bevy interpolate.rs:10 `test_color_stable_interpolate`, the Oklaba part.
fn test_color_stable_interpolate_oklaba() {
	assert oklaba_black.interpolate_stable(oklaba_white, 0.5) == oklaba_gray(0.5)
}

// Bevy color_ops.rs:215 `test_gray`, the Oklaba and Oklcha cases.
fn test_gray_oklaba_oklcha() {
	assert oklaba_gray(0.0) == oklaba_black
	assert oklaba_gray(1.0) == oklaba_white
	assert oklcha_gray(0.0) == oklcha_black
	assert oklcha_gray(1.0) == oklcha_white
}

// Bevy's `libm_cbrtf` (okcolor_convert.rs) is musl's `cbrtf`, as is
// volery.math.libm's; they agree over every exponent and special values.
fn test_libm_cbrtf_matches_libm() {
	specials := [f32(0.0), -0.0, 1.0, -1.0, 8.0, -27.0, 1e-40, -1e-40, 1.17549435e-38, 3.4028235e38,
		libm.f32_from_bits(0x7f800000), libm.f32_from_bits(0xff800000)]
	for x in specials {
		assert f32_to_bits(libm_cbrtf(x)) == f32_to_bits(libm.cbrtf(x)), '${x}'
	}
	mut bits := u32(1)
	for bits < 0x7f800000 {
		x := f32_from_bits(bits)
		assert f32_to_bits(libm_cbrtf(x)) == f32_to_bits(libm.cbrtf(x)), '${x}'
		assert f32_to_bits(libm_cbrtf(-x)) == f32_to_bits(libm.cbrtf(-x)), '${-x}'
		bits += 0x00012345
	}
	nan := libm_cbrtf(libm.f32_from_bits(0x7fc00000))
	assert nan != nan
}

// Oklab converts directly with LinearRgba, Oklch with Oklab; the rest
// follows Bevy's routes (each equals its explicit chain bit for bit).
fn test_oklab_routes() {
	for c in test_colors() {
		assert c.rgb.to_oklaba() == c.rgb.to_linear_rgba().to_oklaba()
		assert c.oklab.to_srgba() == c.oklab.to_linear_rgba().to_srgba()
		assert c.oklab.to_laba() == c.oklab.to_xyza().to_laba()
		assert c.xyz.to_oklaba() == c.xyz.to_linear_rgba().to_oklaba()
		assert c.rgb.to_oklcha() == c.rgb.to_oklaba().to_oklcha()
		assert c.oklch.to_srgba() == c.oklch.to_oklaba().to_srgba()
		assert c.oklch.to_lcha() == c.oklch.to_oklaba().to_lcha()
	}
}

fn test_oklab_traits() {
	c := oklaba_lab(0.5, 0.2, -0.1)
	assert c.with_a(0.3).with_b(0.4).with_lightness(0.6) == oklaba_lab(0.6, 0.3, 0.4)
	assert c.darker(0.8).lightness == 0.0
	assert c.lighter(0.8).lightness == 1.0
	assert c.distance_squared(c) == 0.0
	assert c + c == c.mul_scalar(2.0)
	assert (c + c).div_scalar(2.0) == c
	assert c - c == oklaba_zero

	h := oklcha_lch(0.5, 0.1, 350.0)
	assert h.with_chroma(0.2).chroma == 0.2
	assert h.rotate_hue(20.0).hue == 10.0
	assert h.distance(oklcha_lch(0.5, 0.1, 352.0)) == 2.0
	assert oklcha_sequential_dispersed(0) == oklcha_lch(0.75, 0.1, 0.0)
	assert oklcha_from_vec4(h.to_vec4()) == h
}
