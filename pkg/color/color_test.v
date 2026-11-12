// Tests of our own for the `Color` sum type (Bevy's color.rs has none) and
// the fixture round trips through every space.
module color

import volery.pkg.math

// Each space in the fixture converts back to the same sRGB colour: every
// colour of Bevy's test_colors.rs, through all thirteen spaces.
fn test_fixture_round_trips_every_space() {
	for c in test_colors() {
		spaces := [Color(c.rgb), c.linear_rgb, c.hsl, c.hsv, c.hwb, c.lab, c.lch, c.oklab, c.oklch,
			c.xyz, c.okhsl, c.okhsv, c.okhwb]
		for s in spaces {
			// through the variant's own value, as stored in the fixture
			assert c.rgb.distance(s.to_srgba()) < 0.001, '${c.name}: ${s}'
			// and from sRGB into the space and back
			back := Color(c.rgb).to_space_of(s).to_srgba()
			assert c.rgb.distance(back) < 0.001, '${c.name}: ${back}'
		}
	}
}

// to_space_of converts the colour to the space `like` is in.
fn (c Color) to_space_of(like Color) Color {
	return match like {
		Srgba { Color(c.to_srgba()) }
		LinearRgba { Color(c.to_linear_rgba()) }
		Hsla { Color(c.to_hsla()) }
		Hsva { Color(c.to_hsva()) }
		Hwba { Color(c.to_hwba()) }
		Laba { Color(c.to_laba()) }
		Lcha { Color(c.to_lcha()) }
		Oklaba { Color(c.to_oklaba()) }
		Oklcha { Color(c.to_oklcha()) }
		Xyza { Color(c.to_xyza()) }
		Okhsla { Color(c.to_okhsla()) }
		Okhsva { Color(c.to_okhsva()) }
		Okhwba { Color(c.to_okhwba()) }
	}
}

fn test_color_constructors() {
	assert srgb(1.0, 0.5, 0.0) == Color(srgba_rgb(1.0, 0.5, 0.0))
	assert srgba(1.0, 0.5, 0.0, 0.5) == Color(srgba_new(1.0, 0.5, 0.0, 0.5))
	assert srgb_from_array([f32(0.1), 0.2, 0.3]!) == Color(srgba_rgb(0.1, 0.2, 0.3))
	assert srgb_u8(255, 0, 51) == Color(srgba_rgb_u8(255, 0, 51))
	assert srgba_u8(255, 0, 51, 0) == Color(srgba_rgba_u8(255, 0, 51, 0))
	assert srgb_u32(0xff0033) == srgb_u8(255, 0, 51)
	assert srgba_u32(0xff003380) == srgba_u8(255, 0, 51, 128)
	assert linear_rgb(0.1, 0.2, 0.3) == Color(LinearRgba{0.1, 0.2, 0.3, 1.0})
	assert hsl(10.0, 0.5, 0.5) == Color(hsla_hsl(10.0, 0.5, 0.5))
	assert hsv(10.0, 0.5, 0.5) == Color(hsva_hsv(10.0, 0.5, 0.5))
	assert hwb(10.0, 0.5, 0.5) == Color(hwba_hwb(10.0, 0.5, 0.5))
	assert lab(0.5, 0.1, 0.1) == Color(laba_lab(0.5, 0.1, 0.1))
	assert lch(0.5, 0.1, 10.0) == Color(lcha_lch(0.5, 0.1, 10.0))
	assert oklab(0.5, 0.1, 0.1) == Color(oklaba_lab(0.5, 0.1, 0.1))
	assert oklch(0.5, 0.1, 10.0) == Color(oklcha_lch(0.5, 0.1, 10.0))
	assert xyz(0.5, 0.5, 0.5) == Color(xyza_xyz(0.5, 0.5, 0.5))
	assert okhsl(10.0, 0.5, 0.5) == Color(okhsla_hsl(10.0, 0.5, 0.5))
	assert okhsv(10.0, 0.5, 0.5) == Color(okhsva_hsv(10.0, 0.5, 0.5))
	assert okhwb(10.0, 0.5, 0.5) == Color(okhwba_hwb(10.0, 0.5, 0.5))
	assert color_white == linear_rgb(1.0, 1.0, 1.0)
	assert color_black == linear_rgb(0.0, 0.0, 0.0)
	assert color_none == linear_rgba(0.0, 0.0, 0.0, 0.0)
}

// Bevy's `From<Color>` for a space is the variant's own conversion.
fn test_color_conversions_follow_the_variant() {
	for c in test_colors() {
		assert Color(c.hsl).to_srgba() == c.hsl.to_srgba()
		assert Color(c.lab).to_oklcha() == c.lab.to_oklcha()
		assert Color(c.okhwb).to_xyza() == c.okhwb.to_xyza()
		assert Color(c.xyz).to_linear() == c.xyz.to_linear_rgba()
		assert Color(c.oklab).to_oklaba() == c.oklab
	}
}

fn test_color_alpha() {
	mut c := hsl(10.0, 0.5, 0.5)
	assert c.alpha() == 1.0
	assert c.is_fully_opaque()
	c.set_alpha(0.0)
	assert c.alpha() == 0.0
	assert c.is_fully_transparent()
	assert c.with_alpha(0.25) == hsla(10.0, 0.5, 0.5, 0.25)
	assert c is Hsla
}

// Bevy's `Luminance for Color`: in the variant's space, or in Oklch for
// HSV, HWB, Okhsv and Okhwb; the result stays in the variant's space.
fn test_color_luminance() {
	l := lab(0.4, 0.1, 0.1)
	assert l.luminance() == 0.4
	assert l.darker(0.1) == lab(0.3, 0.1, 0.1)
	h := hsva_hsv(30.0, 0.5, 0.5)
	assert Color(h).luminance() == h.to_oklcha().lightness
	lighter := Color(h).lighter(0.1)
	assert lighter == Color(h.to_oklcha().lighter(0.1).to_hsva())
	assert Color(h).with_luminance(0.3) == Color(h.to_oklcha().with_luminance(0.3).to_hsva())
	assert lighter is Hsva
}

// Bevy's `Hue for Color`: through Oklch for spaces without a hue.
fn test_color_hue() {
	s := srgba_rgb(0.8, 0.2, 0.1)
	assert Color(s).hue() == s.to_oklcha().hue
	rotated := Color(s).with_hue(120.0)
	assert rotated == Color(s.to_oklcha().with_hue(120.0).to_srgba())
	assert rotated is Srgba
	mut h := hsl(350.0, 0.5, 0.5)
	assert h.rotate_hue(20.0) == hsl(10.0, 0.5, 0.5)
	h.set_hue(40.0)
	assert h == hsl(40.0, 0.5, 0.5)
}

// Bevy's `Saturation for Color`: through HSL, or Okhsv for Okhwb.
fn test_color_saturation() {
	s := srgba_rgb(0.8, 0.2, 0.1)
	assert Color(s).saturation() == s.to_hsla().saturation
	assert Color(s).with_saturation(0.2) == Color(s.to_hsla().with_saturation(0.2).to_srgba())
	w := okhwba_hwb(30.0, 0.2, 0.3)
	assert Color(w).saturation() == w.to_okhsva().saturation
	mut c := okhsv(30.0, 0.5, 0.5)
	c.set_saturation(0.1)
	assert c == okhsv(30.0, 0.1, 0.5)
}

fn test_color_mix_and_distance() {
	a := srgb(1.0, 0.0, 0.0)
	b := linear_rgb(0.0, 0.0, 1.0)
	m := a.mix(b, 0.5)
	assert m == Color(srgba_rgb(1.0, 0.0, 0.0).mix(b.to_srgba(), 0.5))
	assert m is Srgba
	assert a.distance(a) == 0.0
	assert a.distance_squared(b) == srgba_rgb(1.0, 0.0, 0.0).distance_squared(b.to_srgba())
	h := hsl(0.0, 1.0, 0.5)
	assert h.distance_squared(a) == hsla_hsl(0.0, 1.0, 0.5).to_oklcha().distance_squared(a.to_oklcha())
}

fn test_color_try_interpolate_stable() {
	a := oklab(0.2, 0.0, 0.0)
	b := oklab(0.6, 0.2, 0.0)
	assert a.try_interpolate_stable(b, 0.5)! == oklab(0.4, 0.1, 0.0)
	if _ := a.try_interpolate_stable(srgb(1.0, 1.0, 1.0), 0.5) {
		assert false, 'different spaces must fail'
	} else {
		assert err is math.MismatchedUnitsError
		assert err.msg() == 'cannot interpolate between two values of different units'
	}
}
