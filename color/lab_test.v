// Bevy 0.20 bevy_color/src/laba.rs and lcha.rs tests (prefixed `laba_` and
// `lcha_`, as the two files' tests share this one), plus our own.
module color

import volery.math.ops

// laba.rs:373 `test_to_from_srgba`
fn test_laba_to_from_srgba() {
	for color in test_colors() {
		rgb2 := color.lab.to_srgba()
		laba := color.rgb.to_laba()
		assert color.rgb.distance(rgb2) < 0.0001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.lab.lightness, laba.lightness, 0.001)
		if laba.lightness > 0.01 {
			assert_approx_eq(color.lab.a, laba.a, 0.1)
		}
		if laba.lightness > 0.01 && laba.a > 0.01 {
			assert ops.abs(color.lab.b - laba.b) < 1.7, '${color.lab} != ${laba}'
		}
		assert_approx_eq(color.lab.alpha, laba.alpha, 0.001)
	}
}

// laba.rs:401 `test_to_from_linear`
fn test_laba_to_from_linear() {
	for color in test_colors() {
		rgb2 := color.lab.to_linear_rgba()
		laba := color.linear_rgb.to_laba()
		assert color.linear_rgb.distance(rgb2) < 0.0001, '${color.name}: ${color.linear_rgb} != ${rgb2}'
		assert_approx_eq(color.lab.lightness, laba.lightness, 0.001)
		if laba.lightness > 0.01 {
			assert_approx_eq(color.lab.a, laba.a, 0.1)
		}
		if laba.lightness > 0.01 && laba.a > 0.01 {
			assert ops.abs(color.lab.b - laba.b) < 1.7, '${color.lab} != ${laba}'
		}
		assert_approx_eq(color.lab.alpha, laba.alpha, 0.001)
	}
}

// lcha.rs:336 `test_to_from_srgba`
fn test_lcha_to_from_srgba() {
	for color in test_colors() {
		rgb2 := color.lch.to_srgba()
		lcha := color.rgb.to_lcha()
		assert color.rgb.distance(rgb2) < 0.0001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.lch.lightness, lcha.lightness, 0.001)
		if lcha.lightness > 0.01 {
			assert_approx_eq(color.lch.chroma, lcha.chroma, 0.1)
		}
		if lcha.lightness > 0.01 && lcha.chroma > 0.01 {
			assert ops.abs(color.lch.hue - lcha.hue) < 1.7, '${color.lch} != ${lcha}'
		}
		assert_approx_eq(color.lch.alpha, lcha.alpha, 0.001)
	}
}

// lcha.rs:364 `wide_gamut_chroma_preserved`
fn test_lcha_wide_gamut_chroma_preserved() {
	laba := laba_new(0.8, 1.5, -1.2, 1.0)
	lcha := laba.to_lcha()
	assert lcha.chroma > 1.9, 'chroma was clamped: ${lcha}'
	back := lcha.to_laba()
	assert_approx_eq(laba.lightness, back.lightness, 1e-4)
	assert_approx_eq(laba.a, back.a, 1e-4)
	assert_approx_eq(laba.b, back.b, 1e-4)
}

// lcha.rs:376 `test_to_from_linear`
fn test_lcha_to_from_linear() {
	for color in test_colors() {
		rgb2 := color.lch.to_linear_rgba()
		lcha := color.linear_rgb.to_lcha()
		assert color.linear_rgb.distance(rgb2) < 0.0001, '${color.name}: ${color.linear_rgb} != ${rgb2}'
		assert_approx_eq(color.lch.lightness, lcha.lightness, 0.001)
		if lcha.lightness > 0.01 {
			assert_approx_eq(color.lch.chroma, lcha.chroma, 0.1)
		}
		if lcha.lightness > 0.01 && lcha.chroma > 0.01 {
			assert ops.abs(color.lch.hue - lcha.hue) < 1.7, '${color.lch} != ${lcha}'
		}
		assert_approx_eq(color.lch.alpha, lcha.alpha, 0.001)
	}
}

// --- our own -----------------------------------------------------------------------

// Bevy interpolate.rs:10 `test_color_stable_interpolate`, the Laba part.
fn test_color_stable_interpolate_laba() {
	assert laba_black.interpolate_stable(laba_white, 0.5) == laba_new(0.5, 0.0, 0.0, 1.0)
}

// Bevy color_ops.rs:215 `test_gray`, the Laba and Lcha cases.
fn test_gray_laba_lcha() {
	assert laba_gray(0.0) == laba_black
	assert laba_gray(1.0) == laba_white
	assert lcha_gray(0.0) == lcha_black
	assert lcha_gray(1.0) == lcha_white
}

fn test_cie_constants_are_f32_divisions() {
	mut a := f32(216.0)
	mut b := f32(24389.0)
	assert laba_cie_epsilon == a / b
	a = 24389.0
	b = 27.0
	assert laba_cie_kappa == a / b
}

// Lab converts directly with Xyza, Lch with Lab; the rest follows Bevy's
// routes (each equals its explicit chain bit for bit).
fn test_lab_routes() {
	for c in test_colors() {
		assert c.rgb.to_laba() == c.rgb.to_xyza().to_laba()
		assert c.lab.to_srgba() == c.lab.to_xyza().to_srgba()
		assert c.rgb.to_lcha() == c.rgb.to_laba().to_lcha()
		assert c.lch.to_srgba() == c.lch.to_laba().to_srgba()
		assert c.lch.to_xyza() == c.lch.to_laba().to_xyza()
		assert c.hsl.to_lcha() == c.hsl.to_hsva().to_lcha()
		assert c.hwb.to_lcha() == c.hwb.to_srgba().to_lcha()
		assert c.lab.to_oklaba() == c.lab.to_xyza().to_oklaba()
		assert c.lch.to_oklaba() == c.lch.to_linear_rgba().to_oklaba()
	}
}

fn test_lab_traits() {
	c := laba_lab(0.5, 0.2, -0.1)
	assert c.alpha == 1.0
	assert c.with_lightness(0.9).lightness == 0.9
	assert c.luminance() == 0.5
	assert c.with_luminance(1.7).lightness == 1.7 // not clamped
	assert c.darker(0.8).lightness == 0.0
	assert c.lighter(0.8).lightness == 1.0
	assert c + c == c.mul_scalar(2.0)
	assert c - c == laba_zero
	assert c.neg().a == -c.a
	assert laba_from_f32_array(c.to_f32_array()) == c
	assert laba_from_vec4(c.to_vec4()) == c
	assert laba_from_vec3(c.to_vec3()) == c

	h := lcha_lch(0.5, 0.3, 350.0)
	assert h.with_chroma(0.1).chroma == 0.1
	assert h.rotate_hue(20.0).hue == 10.0
	assert h.mix(lcha_lch(0.5, 0.3, 10.0), 0.5).hue == 0.0
	assert h.darker(0.9).lightness == 0.0
	assert lcha_from_f32_array_no_alpha(h.to_f32_array_no_alpha()) == h
	assert lcha_sequential_dispersed(0) == lcha_lch(0.75, 0.35, 0.0)
}
