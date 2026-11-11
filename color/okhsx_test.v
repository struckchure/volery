// Bevy 0.20 bevy_color/src/okhsla.rs, okhsva.rs and okhwba.rs tests
// (prefixed `okhsla_`, `okhsva_` and `okhwba_`, as the three files' tests
// share this one), plus our own.
module color

// okhsla.rs:414 `test_from_to_oklaba`
fn test_okhsla_from_to_oklaba() {
	// `oklab_l == 0.0`
	mut oklaba := oklaba_new(0.0, 0.5, 0.5, 1.0)
	mut okhsla := oklaba.to_okhsla()
	mut oklaba2 := okhsla.to_oklaba()
	assert_approx_eq(okhsla.hue, 0.0, 0.001)
	assert_approx_eq(okhsla.saturation, 0.0, 0.001)
	assert_approx_eq(okhsla.lightness, 0.0, 0.001)
	assert_approx_eq(okhsla.alpha, 1.0, 0.001)
	assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
	assert_approx_eq(0.0, oklaba2.a, 0.001)
	assert_approx_eq(0.0, oklaba2.b, 0.001)
	assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)

	// `oklab_l == 1.0`
	oklaba = oklaba_new(1.0, 0.5, 0.5, 1.0)
	okhsla = oklaba.to_okhsla()
	oklaba2 = okhsla.to_oklaba()
	assert_approx_eq(okhsla.hue, 0.0, 0.001)
	assert_approx_eq(okhsla.saturation, 0.0, 0.001)
	assert_approx_eq(okhsla.lightness, 1.0, 0.001)
	assert_approx_eq(okhsla.alpha, 1.0, 0.001)
	assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
	assert_approx_eq(0.0, oklaba2.a, 0.001)
	assert_approx_eq(0.0, oklaba2.b, 0.001)
	assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)

	// `oklab_a == 0.0 && oklab_b == 0.0` (C == 0.0)
	oklaba = oklaba_new(0.5, 0.0, 0.0, 1.0)
	okhsla = oklaba.to_okhsla()
	oklaba2 = okhsla.to_oklaba()
	assert_approx_eq(okhsla.hue, 0.0, 0.001)
	assert_approx_eq(okhsla.saturation, 0.0, 0.001)
	assert_approx_eq(okhsla.lightness, 0.42114055, 0.001)
	assert_approx_eq(okhsla.alpha, 1.0, 0.001)
	assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
	assert_approx_eq(0.0, oklaba2.a, 0.001)
	assert_approx_eq(0.0, oklaba2.b, 0.001)
	assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)
}

// okhsla.rs:459 `test_to_from_srgba`
fn test_okhsla_to_from_srgba() {
	okhsla := okhsla_new(180.0, 0.5, 0.5, 1.0)
	srgba := okhsla.to_srgba()
	okhsla2 := srgba.to_okhsla()
	assert_approx_eq(okhsla.hue, okhsla2.hue, 0.001)
	assert_approx_eq(okhsla.saturation, okhsla2.saturation, 0.001)
	assert_approx_eq(okhsla.lightness, okhsla2.lightness, 0.001)
	assert_approx_eq(okhsla.alpha, okhsla2.alpha, 0.001)
}

// okhsla.rs:470 `test_to_from_srgba_2`
fn test_okhsla_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.okhsl.to_srgba()
		okhsl := color.rgb.to_okhsla()
		assert color.rgb.distance(rgb2) < 0.001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.okhsl.hue, okhsl.hue, 0.001)
		assert_approx_eq(color.okhsl.saturation, okhsl.saturation, 0.001)
		assert_approx_eq(color.okhsl.lightness, okhsl.lightness, 0.001)
		assert_approx_eq(color.okhsl.alpha, okhsl.alpha, 0.001)
	}
}

// okhsla.rs:495 `test_to_from_linear`
fn test_okhsla_to_from_linear() {
	okhsla := okhsla_new(180.0, 0.5, 0.5, 1.0)
	linear := okhsla.to_linear_rgba()
	okhsla2 := linear.to_okhsla()
	assert_approx_eq(okhsla.hue, okhsla2.hue, 0.001)
	assert_approx_eq(okhsla.saturation, okhsla2.saturation, 0.001)
	assert_approx_eq(okhsla.lightness, okhsla2.lightness, 0.001)
	assert_approx_eq(okhsla.alpha, okhsla2.alpha, 0.001)
}

// okhsva.rs:358 `test_from_oklaba`
fn test_okhsva_from_oklaba() {
	// `oklab_l == 0.0`
	mut oklaba := oklaba_new(0.0, 0.5, 0.5, 1.0)
	mut okhsva := oklaba.to_okhsva()
	mut oklaba2 := okhsva.to_oklaba()
	assert_approx_eq(okhsva.hue, 0.0, 0.001)
	assert_approx_eq(okhsva.saturation, 0.0, 0.001)
	assert_approx_eq(okhsva.value, 0.0, 0.001)
	assert_approx_eq(okhsva.alpha, 1.0, 0.001)
	assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
	assert_approx_eq(0.0, oklaba2.a, 0.001)
	assert_approx_eq(0.0, oklaba2.b, 0.001)
	assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)

	// `oklab_l == 1.0`
	oklaba = oklaba_new(1.0, 0.5, 0.5, 1.0)
	okhsva = oklaba.to_okhsva()
	oklaba2 = okhsva.to_oklaba()
	assert_approx_eq(okhsva.hue, 0.0, 0.001)
	assert_approx_eq(okhsva.saturation, 0.0, 0.001)
	assert_approx_eq(okhsva.value, 1.0, 0.001)
	assert_approx_eq(okhsva.alpha, 1.0, 0.001)
	assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
	assert_approx_eq(0.0, oklaba2.a, 0.001)
	assert_approx_eq(0.0, oklaba2.b, 0.001)
	assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)

	// `oklab_a == 0.0 && oklab_b == 0.0` (C == 0.0)
	oklaba = oklaba_new(0.5, 0.0, 0.0, 1.0)
	okhsva = oklaba.to_okhsva()
	oklaba2 = okhsva.to_oklaba()
	assert_approx_eq(okhsva.hue, 0.0, 0.001)
	assert_approx_eq(okhsva.saturation, 0.0, 0.001)
	assert_approx_eq(okhsva.value, 0.42114055, 0.001)
	assert_approx_eq(okhsva.alpha, 1.0, 0.001)
	assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
	assert_approx_eq(0.0, oklaba2.a, 0.001)
	assert_approx_eq(0.0, oklaba2.b, 0.001)
	assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)
}

// okhsva.rs:403 `test_to_from_srgba`
fn test_okhsva_to_from_srgba() {
	okhsva := okhsva_new(180.0, 0.5, 0.5, 1.0)
	srgba := okhsva.to_srgba()
	okhsva2 := srgba.to_okhsva()
	assert_approx_eq(okhsva.hue, okhsva2.hue, 0.001)
	assert_approx_eq(okhsva.saturation, okhsva2.saturation, 0.001)
	assert_approx_eq(okhsva.value, okhsva2.value, 0.001)
	assert_approx_eq(okhsva.alpha, okhsva2.alpha, 0.001)
}

// okhsva.rs:414 `test_to_from_srgba_2`
fn test_okhsva_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.okhsv.to_srgba()
		okhsv := color.rgb.to_okhsva()
		assert color.rgb.distance(rgb2) < 0.001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.okhsv.hue, okhsv.hue, 0.001)
		assert_approx_eq(color.okhsv.saturation, okhsv.saturation, 0.001)
		assert_approx_eq(color.okhsv.value, okhsv.value, 0.001)
		assert_approx_eq(color.okhsv.alpha, okhsv.alpha, 0.001)
	}
}

// okhsva.rs:439 `test_to_from_linear`
fn test_okhsva_to_from_linear() {
	okhsva := okhsva_new(0.5, 0.5, 0.5, 1.0)
	linear := okhsva.to_linear_rgba()
	okhsva2 := linear.to_okhsva()
	assert_approx_eq(okhsva.hue, okhsva2.hue, 0.001)
	assert_approx_eq(okhsva.saturation, okhsva2.saturation, 0.001)
	assert_approx_eq(okhsva.value, okhsva2.value, 0.001)
	assert_approx_eq(okhsva.alpha, okhsva2.alpha, 0.001)
}

fn check_okhsva_okhwba_round_trip(okhsva Okhsva, hue f32, whiteness f32, blackness f32, saturation2 f32) {
	okhwba := okhsva.to_okhwba()
	okhsva2 := okhwba.to_okhsva()
	assert_approx_eq(okhwba.hue, hue, 0.001)
	assert_approx_eq(okhwba.whiteness, whiteness, 0.001)
	assert_approx_eq(okhwba.blackness, blackness, 0.001)
	assert_approx_eq(okhwba.alpha, 1.0, 0.001)
	assert_approx_eq(okhsva.hue, okhsva2.hue, 0.001)
	assert_approx_eq(saturation2, okhsva2.saturation, 0.001)
	assert_approx_eq(okhsva.value, okhsva2.value, 0.001)
	assert_approx_eq(okhsva.alpha, okhsva2.alpha, 0.001)
}

// okhwba.rs:371 `test_from_okhsva`
fn test_okhwba_from_okhsva() {
	// `saturation == 0.0`
	check_okhsva_okhwba_round_trip(okhsva_new(90.0, 0.0, 0.4, 1.0), 90.0, 0.4, 0.6, 0.0)
	// `saturation == 1.0 && value == 1.0`
	check_okhsva_okhwba_round_trip(okhsva_new(270.0, 1.0, 1.0, 1.0), 270.0, 0.0, 0.0, 1.0)
	// `saturation == 0.0 && value == 1.0` (white)
	check_okhsva_okhwba_round_trip(okhsva_new(0.0, 0.0, 1.0, 1.0), 0.0, 1.0, 0.0, 0.0)
	// `value == 0.0` (black); saturation comes back as 0
	check_okhsva_okhwba_round_trip(okhsva_new(0.0, 0.8, 0.0, 1.0), 0.0, 0.0, 1.0, 0.0)
}

// okhwba.rs:430 `test_from_oklaba`
fn test_okhwba_from_oklaba() {
	cases := [
		[f32(0.0), 0.5, 0.5, 0.0, 0.0, 1.0]!, // `oklab_l == 0.0`
		[f32(1.0), 0.5, 0.5, 0.0, 1.0, 0.0]!, // `oklab_l == 1.0`
		[f32(0.5), 0.0, 0.0, 0.0, 0.42114055, 0.57885945]!, // C == 0.0
	]
	for k in cases {
		oklaba := oklaba_new(k[0], k[1], k[2], 1.0)
		okhwba := oklaba.to_okhwba()
		oklaba2 := okhwba.to_oklaba()
		assert_approx_eq(okhwba.hue, k[3], 0.001)
		assert_approx_eq(okhwba.whiteness, k[4], 0.001)
		assert_approx_eq(okhwba.blackness, k[5], 0.001)
		assert_approx_eq(okhwba.alpha, 1.0, 0.001)
		assert_approx_eq(oklaba.lightness, oklaba2.lightness, 0.001)
		assert_approx_eq(0.0, oklaba2.a, 0.001)
		assert_approx_eq(0.0, oklaba2.b, 0.001)
		assert_approx_eq(oklaba.alpha, oklaba2.alpha, 0.001)
	}
}

// okhwba.rs:475 `test_to_from_srgba`
fn test_okhwba_to_from_srgba() {
	okhwba := okhwba_new(180.0, 0.5, 0.5, 1.0)
	srgba := okhwba.to_srgba()
	okhwba2 := srgba.to_okhwba()
	assert_approx_eq(okhwba.hue, okhwba2.hue, 0.001)
	assert_approx_eq(okhwba.whiteness, okhwba2.whiteness, 0.001)
	assert_approx_eq(okhwba.blackness, okhwba2.blackness, 0.001)
	assert_approx_eq(okhwba.alpha, okhwba2.alpha, 0.001)
}

// okhwba.rs:486 `test_to_from_linear`
fn test_okhwba_to_from_linear() {
	okhwba := okhwba_new(180.0, 0.5, 0.5, 1.0)
	linear := okhwba.to_linear_rgba()
	okhwba2 := linear.to_okhwba()
	assert_approx_eq(okhwba.hue, okhwba2.hue, 0.001)
	assert_approx_eq(okhwba.whiteness, okhwba2.whiteness, 0.001)
	assert_approx_eq(okhwba.blackness, okhwba2.blackness, 0.001)
	assert_approx_eq(okhwba.alpha, okhwba2.alpha, 0.001)
}

// okhwba.rs:497 `test_to_from_srgba_2`
fn test_okhwba_to_from_srgba_2() {
	for color in test_colors() {
		rgb2 := color.okhwb.to_srgba()
		okhwb := color.rgb.to_okhwba()
		assert color.rgb.distance(rgb2) < 0.001, '${color.name}: ${color.rgb} != ${rgb2}'
		assert_approx_eq(color.okhwb.hue, okhwb.hue, 0.001)
		assert_approx_eq(color.okhwb.whiteness, okhwb.whiteness, 0.001)
		assert_approx_eq(color.okhwb.blackness, okhwb.blackness, 0.001)
		assert_approx_eq(color.okhwb.alpha, okhwb.alpha, 0.001)
	}
}

// --- our own -----------------------------------------------------------------------

// Okhsl and Okhsv convert directly with Oklab, Okhwb with Okhsv; the rest
// follows Bevy's routes (each equals its explicit chain bit for bit).
fn test_okhsx_routes() {
	for c in test_colors() {
		assert c.rgb.to_okhsla() == c.rgb.to_oklaba().to_okhsla()
		assert c.okhsl.to_srgba() == c.okhsl.to_oklaba().to_srgba()
		assert c.rgb.to_okhsva() == c.rgb.to_oklaba().to_okhsva()
		assert c.rgb.to_okhwba() == c.rgb.to_okhsva().to_okhwba()
		assert c.okhwb.to_srgba() == c.okhwb.to_okhsva().to_srgba()
		assert c.okhwb.to_oklaba() == c.okhwb.to_okhsva().to_oklaba()
		assert c.okhsl.to_okhsva() == c.okhsl.to_oklaba().to_okhsva()
	}
}

fn test_okhsx_traits() {
	c := okhsla_hsl(350.0, 0.5, 0.5)
	assert c.with_saturation(0.2).saturation() == 0.2
	assert c.rotate_hue(20.0).hue == 10.0
	assert c.darker(0.8).lightness == 0.0
	assert c.lighter(0.8).lightness == 1.0
	assert c + c == c.mul_scalar(2.0)
	assert c - c == okhsla_zero
	assert okhsla_sequential_dispersed(0) == okhsla_hsl(0.0, 1.0, 0.5)
	assert okhsla_gray(0.0) == okhsla_black
	assert okhsla_gray(1.0) == okhsla_white

	v := okhsva_hsv(10.0, 0.4, 0.6)
	assert v.with_value(0.9).value == 0.9
	assert v.mix(okhsva_hsv(350.0, 0.4, 0.6), 0.5).hue == 0.0
	assert okhsva_gray(1.0) == okhsva_white

	w := okhwba_hwb(10.0, 0.1, 0.2)
	assert w.with_whiteness(0.3).with_blackness(0.4) == okhwba_hwb(10.0, 0.3, 0.4)
	assert okhwba_gray(0.0) == okhwba_black
	assert okhwba_gray(1.0) == okhwba_white
	assert okhwba_from_f32_array(w.to_f32_array()) == w
}
