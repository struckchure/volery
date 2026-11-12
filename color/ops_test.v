module color

// Bevy's colour-operation tests: color_ops.rs (Luminance, Mix, Gray, Alpha,
// Hue, Saturation, lerp_hue) and interpolate.rs (StableInterpolate). The
// operations themselves are methods on each type (T12a, T12b).

// Bevy color_ops.rs:176 `test_rotate_hue`.
fn test_rotate_hue() {
	h := hsla_hsl(180.0, 1.0, 0.5)
	assert h.rotate_hue(90.0) == hsla_hsl(270.0, 1.0, 0.5)
	assert h.rotate_hue(-90.0) == hsla_hsl(90.0, 1.0, 0.5)
	assert h.rotate_hue(180.0) == hsla_hsl(0.0, 1.0, 0.5)
	assert h.rotate_hue(-180.0) == hsla_hsl(0.0, 1.0, 0.5)
	assert h.rotate_hue(0.0) == h
	assert h.rotate_hue(360.0) == h
	assert h.rotate_hue(-360.0) == h
}

// Bevy color_ops.rs:188 `test_hue_wrap`.
fn test_hue_wrap() {
	assert_approx_eq(lerp_hue(10.0, 20.0, 0.25), 12.5, 0.001)
	assert_approx_eq(lerp_hue(10.0, 20.0, 0.5), 15.0, 0.001)
	assert_approx_eq(lerp_hue(10.0, 20.0, 0.75), 17.5, 0.001)

	assert_approx_eq(lerp_hue(20.0, 10.0, 0.25), 17.5, 0.001)
	assert_approx_eq(lerp_hue(20.0, 10.0, 0.5), 15.0, 0.001)
	assert_approx_eq(lerp_hue(20.0, 10.0, 0.75), 12.5, 0.001)

	assert_approx_eq(lerp_hue(10.0, 350.0, 0.25), 5.0, 0.001)
	assert_approx_eq(lerp_hue(10.0, 350.0, 0.5), 0.0, 0.001)
	assert_approx_eq(lerp_hue(10.0, 350.0, 0.75), 355.0, 0.001)

	assert_approx_eq(lerp_hue(350.0, 10.0, 0.25), 355.0, 0.001)
	assert_approx_eq(lerp_hue(350.0, 10.0, 0.5), 0.0, 0.001)
	assert_approx_eq(lerp_hue(350.0, 10.0, 0.75), 5.0, 0.001)
}

// Bevy color_ops.rs:215 `test_gray`: `verify_gray` (color_ops.rs:206) for
// each type in Bevy's list.
fn test_gray() {
	assert hsla_gray(0.0) == hsla_black
	assert hsla_gray(1.0) == hsla_white
	assert hsva_gray(0.0) == hsva_black
	assert hsva_gray(1.0) == hsva_white
	assert hwba_gray(0.0) == hwba_black
	assert hwba_gray(1.0) == hwba_white
	assert laba_gray(0.0) == laba_black
	assert laba_gray(1.0) == laba_white
	assert lcha_gray(0.0) == lcha_black
	assert lcha_gray(1.0) == lcha_white
	assert linear_rgba_gray(0.0) == linear_rgba_black
	assert linear_rgba_gray(1.0) == linear_rgba_white
	assert oklaba_gray(0.0) == oklaba_black
	assert oklaba_gray(1.0) == oklaba_white
	assert oklcha_gray(0.0) == oklcha_black
	assert oklcha_gray(1.0) == oklcha_white
	assert xyza_gray(0.0) == xyza_black
	assert xyza_gray(1.0) == xyza_white
}

// Bevy interpolate.rs:10 `test_color_stable_interpolate`.
fn test_color_stable_interpolate() {
	assert srgba_black.interpolate_stable(srgba_white, 0.5) == srgba_new(0.5, 0.5, 0.5, 1.0)
	assert linear_rgba_black.interpolate_stable(linear_rgba_white, 0.5) == linear_rgba_new(0.5,
		0.5, 0.5, 1.0)
	assert xyza_black.interpolate_stable(xyza_white, 0.5) == xyza_gray(0.5)
	assert laba_black.interpolate_stable(laba_white, 0.5) == laba_new(0.5, 0.0, 0.0, 1.0)
	assert oklaba_black.interpolate_stable(oklaba_white, 0.5) == oklaba_gray(0.5)
}

// --- our own ------------------------------------------------------------------

// `Srgba` implements `Gray` too, though Bevy's list leaves it out; Xyza's
// white is the D65 white point.
fn test_gray_srgba_and_xyza_white() {
	assert srgba_gray(0.0) == srgba_black
	assert srgba_gray(1.0) == srgba_white
	assert xyza_white == xyza_d65_white
}

// with_luminance does not clamp (Bevy PR 25394): an out-of-range target is
// stored as is, in every space with `Luminance`.
fn test_with_luminance_does_not_clamp() {
	for target in [f32(2.0), -0.5] {
		// Bevy's Srgba passes the target through the sRGB transfer function
		// before scaling in linear space (srgba.rs:244), so the result's
		// luminance is gamma(target), unclamped.
		assert_approx_eq(srgba_rgb(0.2, 0.4, 0.6).with_luminance(target).luminance(),
			srgba_gamma_function(target), 0.001)
		assert_approx_eq(linear_rgba_rgb(0.2, 0.4, 0.6).with_luminance(target).luminance(),
			target, 0.001)
		assert hsla_hsl(120.0, 0.5, 0.5).with_luminance(target).luminance() == target
		assert xyza_xyz(0.3, 0.4, 0.5).with_luminance(target).luminance() == target
		assert laba_lab(0.5, 0.1, 0.1).with_luminance(target).luminance() == target
		assert lcha_lch(0.5, 0.2, 90.0).with_luminance(target).luminance() == target
		assert oklaba_lab(0.5, 0.1, 0.1).with_luminance(target).luminance() == target
		assert oklcha_lch(0.5, 0.1, 90.0).with_luminance(target).luminance() == target
		assert okhsla_hsl(90.0, 0.5, 0.5).with_luminance(target).luminance() == target
	}
}

// Mixing hue spaces goes the short way round (lerp_hue), and mix keeps the
// space of the colour it is called on.
fn test_mix_hue_shortest_arc_and_space() {
	a := hsla_hsl(350.0, 1.0, 0.5)
	b := hsla_hsl(10.0, 1.0, 0.5)
	assert_approx_eq(a.mix(b, 0.5).hue, 0.0, 0.001)
	assert_approx_eq(a.mix(b, 0.25).hue, 355.0, 0.001)
	assert_approx_eq(lcha_lch(0.5, 0.2, 10.0).mix(lcha_lch(0.5, 0.2, 350.0), 0.75).hue,
		355.0, 0.001)

	m := hsl(350.0, 1.0, 0.5).mix(srgb(1.0, 0.0, 0.0), 0.5)
	if m is Hsla {
		assert_approx_eq(m.hue, 355.0, 0.01)
	} else {
		assert false, 'Color.mix left the Hsla space: ${m}'
	}
}
