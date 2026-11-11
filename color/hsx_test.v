// Bevy 0.20 bevy_color/src/hsla.rs, hsva.rs and hwba.rs tests, plus our own.
module color

import volery.math

// ---- hsla.rs ------------------------------------------------------------------

// hsla.rs:377
fn test_hsla_to_from_srgba() {
	hsla := hsla_new(0.5, 0.5, 0.5, 1.0)
	srgba := hsla.to_srgba()
	hsla2 := srgba.to_hsla()
	assert_approx_eq(hsla.hue, hsla2.hue, 0.001)
	assert_approx_eq(hsla.saturation, hsla2.saturation, 0.001)
	assert_approx_eq(hsla.lightness, hsla2.lightness, 0.001)
	assert_approx_eq(hsla.alpha, hsla2.alpha, 0.001)
}

// hsla.rs:388
fn test_hsla_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.hsl.to_srgba()
		hsl2 := color.rgb.to_hsla()
		assert color.rgb.distance(rgb2) < 0.000001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.hsl.hue, hsl2.hue, 0.001)
		if color.name == 'white_minus_epsilon' {
			// Our implementation differs from `palette`.
			// But it's OK because saturation doesn't matter when lightness is 1.0
			assert color.hsl.saturation != hsl2.saturation
			assert_approx_eq(color.hsl.lightness, 1.0, 0.001)
			assert_approx_eq(1.0, hsl2.saturation, 0.001)
		} else {
			assert_approx_eq(color.hsl.saturation, hsl2.saturation, 0.001)
		}
		assert_approx_eq(color.hsl.lightness, hsl2.lightness, 0.001)
		assert_approx_eq(color.hsl.alpha, hsl2.alpha, 0.001)
	}
}

// hsla.rs:415
fn test_hsla_to_from_linear() {
	hsla := hsla_new(0.5, 0.5, 0.5, 1.0)
	linear := hsla.to_linear_rgba()
	hsla2 := linear.to_hsla()
	assert_approx_eq(hsla.hue, hsla2.hue, 0.001)
	assert_approx_eq(hsla.saturation, hsla2.saturation, 0.001)
	assert_approx_eq(hsla.lightness, hsla2.lightness, 0.001)
	assert_approx_eq(hsla.alpha, hsla2.alpha, 0.001)
}

// hsla.rs:426
fn test_mix_wrap() {
	hsla0 := hsla_new(10.0, 0.5, 0.5, 1.0)
	hsla1 := hsla_new(20.0, 0.5, 0.5, 1.0)
	hsla2 := hsla_new(350.0, 0.5, 0.5, 1.0)
	assert_approx_eq(hsla0.mix(hsla1, 0.25).hue, 12.5, 0.001)
	assert_approx_eq(hsla0.mix(hsla1, 0.5).hue, 15.0, 0.001)
	assert_approx_eq(hsla0.mix(hsla1, 0.75).hue, 17.5, 0.001)

	assert_approx_eq(hsla1.mix(hsla0, 0.25).hue, 17.5, 0.001)
	assert_approx_eq(hsla1.mix(hsla0, 0.5).hue, 15.0, 0.001)
	assert_approx_eq(hsla1.mix(hsla0, 0.75).hue, 12.5, 0.001)

	assert_approx_eq(hsla0.mix(hsla2, 0.25).hue, 5.0, 0.001)
	assert_approx_eq(hsla0.mix(hsla2, 0.5).hue, 0.0, 0.001)
	assert_approx_eq(hsla0.mix(hsla2, 0.75).hue, 355.0, 0.001)

	assert_approx_eq(hsla2.mix(hsla0, 0.25).hue, 355.0, 0.001)
	assert_approx_eq(hsla2.mix(hsla0, 0.5).hue, 0.0, 0.001)
	assert_approx_eq(hsla2.mix(hsla0, 0.75).hue, 5.0, 0.001)
}

// hsla.rs:448
fn test_from_index() {
	references := [
		hsla_hsl(0.0, 1.0, 0.5),
		hsla_hsl(222.49225, 1.0, 0.5),
		hsla_hsl(84.984474, 1.0, 0.5),
		hsla_hsl(307.4767, 1.0, 0.5),
		hsla_hsl(169.96895, 1.0, 0.5),
	]
	for index, reference in references {
		color := hsla_sequential_dispersed(u32(index))
		assert_approx_eq(color.hue, reference.hue, 0.001)
	}
}

// ---- hsva.rs ------------------------------------------------------------------

// hsva.rs:307
fn test_hsva_to_from_srgba() {
	hsva := hsva_new(180.0, 0.5, 0.5, 1.0)
	srgba := hsva.to_srgba()
	hsva2 := srgba.to_hsva()
	assert_approx_eq(hsva.hue, hsva2.hue, 0.001)
	assert_approx_eq(hsva.saturation, hsva2.saturation, 0.001)
	assert_approx_eq(hsva.value, hsva2.value, 0.001)
	assert_approx_eq(hsva.alpha, hsva2.alpha, 0.001)
}

// hsva.rs:318
fn test_hsva_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.hsv.to_srgba()
		hsv2 := color.rgb.to_hsva()
		assert color.rgb.distance(rgb2) < 0.00001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.hsv.hue, hsv2.hue, 0.001)
		assert_approx_eq(color.hsv.saturation, hsv2.saturation, 0.001)
		assert_approx_eq(color.hsv.value, hsv2.value, 0.001)
		assert_approx_eq(color.hsv.alpha, hsv2.alpha, 0.001)
	}
}

// ---- hwba.rs ------------------------------------------------------------------

// hwba.rs:315
fn test_hwba_to_from_srgba() {
	hwba := hwba_new(0.0, 0.5, 0.5, 1.0)
	srgba := hwba.to_srgba()
	hwba2 := srgba.to_hwba()
	assert_approx_eq(hwba.hue, hwba2.hue, 0.001)
	assert_approx_eq(hwba.whiteness, hwba2.whiteness, 0.001)
	assert_approx_eq(hwba.blackness, hwba2.blackness, 0.001)
	assert_approx_eq(hwba.alpha, hwba2.alpha, 0.001)
}

// hwba.rs:326
fn test_hwba_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.hwb.to_srgba()
		hwb2 := color.rgb.to_hwba()
		assert color.rgb.distance(rgb2) < 0.00001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.hwb.hue, hwb2.hue, 0.001)
		assert_approx_eq(color.hwb.whiteness, hwb2.whiteness, 0.001)
		assert_approx_eq(color.hwb.blackness, hwb2.blackness, 0.001)
		assert_approx_eq(color.hwb.alpha, hwb2.alpha, 0.001)
	}
}

// ---- our own ----------------------------------------------------------------------

// The `to_*` methods take Bevy's routes, so a direct call and the explicit
// chain give the same bits (spec §3.6).
fn test_conversions_follow_bevys_routes() {
	for c in test_colors() {
		// Hsla goes through Hsva, Hsva through Hwba, Hwba through Srgba.
		assert c.hsl.to_srgba() == c.hsl.to_hsva().to_hwba().to_srgba()
		assert c.hsl.to_linear_rgba() == c.hsl.to_hsva().to_hwba().to_srgba().to_linear_rgba()
		assert c.hsl.to_xyza() == c.hsl.to_hsva().to_hwba().to_srgba().to_linear_rgba().to_xyza()
		assert c.hsl.to_hwba() == c.hsl.to_hsva().to_hwba()
		assert c.hsv.to_srgba() == c.hsv.to_hwba().to_srgba()
		assert c.hwb.to_hsla() == c.hwb.to_hsva().to_hsla()
		assert c.rgb.to_hsla() == c.rgb.to_hwba().to_hsva().to_hsla()
		assert c.linear_rgb.to_hsla() == c.linear_rgb.to_srgba().to_hwba().to_hsva().to_hsla()
		assert c.xyz.to_hsva() == c.xyz.to_linear_rgba().to_srgba().to_hwba().to_hsva()
		// Identity conversions return the colour unchanged.
		assert c.hsl.to_hsla() == c.hsl && c.hsv.to_hsva() == c.hsv && c.hwb.to_hwba() == c.hwb
	}
}

fn test_hue_and_luminance_methods() {
	mut h := hsla_hsl(180.0, 1.0, 0.5)
	assert h.rotate_hue(90.0).hue() == 270.0
	assert h.rotate_hue(-270.0).hue() == 270.0
	assert h.rotate_hue(360.0) == h
	h.set_hue(10.0)
	assert h.hue == 10.0
	assert h.with_saturation(0.25).saturation() == 0.25
	assert h.darker(0.75).lightness == 0.0
	assert h.lighter(0.75).lightness == 1.0
	assert h.with_luminance(0.2).luminance() == 0.2
	assert hsva_hsv(350.0, 0.5, 0.5).rotate_hue(20.0).hue == 10.0
	assert hwba_hwb(10.0, 0.0, 0.0).rotate_hue(-20.0).hue == 350.0
	assert hsva_hsv(0.0, 0.5, 0.5).with_value(1.0).value == 1.0
	assert hwba_hwb(0.0, 0.5, 0.5).with_whiteness(0.1).with_blackness(0.2) == hwba_hwb(0.0,
		0.1, 0.2)
}

// Bevy color_ops.rs:214 `test_gray`, the Hsla, Hsva and Hwba cases.
fn test_gray_hsx() {
	assert hsla_gray(0.0) == hsla_black
	assert hsla_gray(1.0) == hsla_white
	assert hsva_gray(0.0) == hsva_black
	assert hsva_gray(1.0) == hsva_white
	assert hwba_gray(0.0) == hwba_black
	assert hwba_gray(1.0) == hwba_white
}

// Out-of-range and NaN hues do not panic in the HWB-to-sRGB sector switch.
fn test_hwba_to_srgba_sectors() {
	for hue in [f32(0.0), 59.0, 60.0, 119.0, 180.0, 240.0, 300.0, 359.9, 360.0, 720.0, -30.0] {
		c := hwba_hwb(hue, 0.0, 0.0).to_srgba()
		assert c.alpha == 1.0
	}
	nan := hwba_hwb(math.f32_nan, 0.0, 0.0).to_srgba()
	assert nan.alpha == 1.0
}
