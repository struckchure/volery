// Bevy 0.20 bevy_color/src/linear_rgba.rs tests, plus our own.
module color

// linear_rgba.rs:427
fn test_euclidean_distance() {
	// White to black
	mut a := linear_rgba_new(0.0, 0.0, 0.0, 1.0)
	mut b := linear_rgba_new(1.0, 1.0, 1.0, 1.0)
	assert a.distance_squared(b) == 3.0
	// Alpha shouldn't matter
	a = linear_rgba_new(0.0, 0.0, 0.0, 1.0)
	b = linear_rgba_new(1.0, 1.0, 1.0, 0.0)
	assert a.distance_squared(b) == 3.0
	// Red to green
	a = linear_rgba_new(0.0, 0.0, 0.0, 1.0)
	b = linear_rgba_new(1.0, 0.0, 0.0, 1.0)
	assert a.distance_squared(b) == 1.0
}

// linear_rgba.rs:445
fn test_to_and_from_u8() {
	// from_u8_array
	mut a := linear_rgba_from_u8_array([u8(255), 0, 0, 255]!)
	mut b := linear_rgba_new(1.0, 0.0, 0.0, 1.0)
	assert a == b
	// from_u8_array_no_alpha
	a = linear_rgba_from_u8_array_no_alpha([u8(255), 255, 0]!)
	b = linear_rgba_rgb(1.0, 1.0, 0.0)
	assert a == b
	// to_u8_array
	assert linear_rgba_new(0.0, 0.0, 1.0, 1.0).to_u8_array() == [u8(0), 0, 255, 255]!
	// to_u8_array_no_alpha
	assert linear_rgba_rgb(0.0, 1.0, 1.0).to_u8_array_no_alpha() == [u8(0), 255, 255]!
	// clamping
	assert linear_rgba_rgb(0.0, 100.0, -100.0).to_u8_array_no_alpha() == [u8(0), 255, 0]!
}

// linear_rgba.rs:473
fn test_with_luminance_scales_unclamped() {
	// A target above 1.0 produces an HDR color.
	gray := linear_rgba_rgb(0.5, 0.5, 0.5)
	bright := gray.with_luminance(2.0)
	assert_approx_eq(bright.red, 2.0, 1e-4)
	assert_approx_eq(bright.green, 2.0, 1e-4)
	assert_approx_eq(bright.blue, 2.0, 1e-4)

	// An HDR color scales and keeps its chromaticity.
	hdr := linear_rgba_rgb(2.0, 4.0, 8.0)
	adjusted := hdr.with_luminance(2.0 * hdr.luminance())
	assert_approx_eq(adjusted.red, 4.0, 1e-4)
	assert_approx_eq(adjusted.green, 8.0, 1e-4)
	assert_approx_eq(adjusted.blue, 16.0, 1e-4)

	// A saturated SDR color scales past 1.0 instead of clamping, and the
	// result hits the requested luminance exactly.
	red := linear_rgba_rgb(1.0, 0.0, 0.0)
	bright_red := red.with_luminance(0.9)
	assert bright_red.red > 4.0
	assert bright_red.green == 0.0
	assert bright_red.blue == 0.0
	assert_approx_eq(bright_red.luminance(), 0.9, 1e-4)
}

// linear_rgba.rs:501
fn test_darker_lighter() {
	// Darker and lighter should be commutative.
	color := linear_rgba_new(0.4, 0.5, 0.6, 1.0)
	darker1 := color.darker(0.1)
	darker2 := darker1.darker(0.1)
	twice_as_dark := color.darker(0.2)
	assert darker2.distance_squared(twice_as_dark) < 0.0001
	lighter1 := color.lighter(0.1)
	lighter2 := lighter1.lighter(0.1)
	twice_as_light := color.lighter(0.2)
	assert lighter2.distance_squared(twice_as_light) < 0.0001
}

// --- our own -----------------------------------------------------------------------

// as_u32 reads `to_u8_array()` little-endian: red is the low byte.
fn test_as_u32() {
	assert linear_rgba_new(1.0, 0.0, 0.0, 0.0).as_u32() == 0x0000_00FF
	assert linear_rgba_new(0.0, 0.0, 0.0, 1.0).as_u32() == 0xFF00_0000
	assert linear_rgba_rgb(0.0, 1.0, 0.0).as_u32() == 0xFF00_FF00
}

fn test_layout_matches_bevy() {
	// `#[repr(C)]` with four f32 fields: 16 bytes, red first.
	assert sizeof(LinearRgba) == 16
	assert __offsetof(LinearRgba, red) == 0
	assert __offsetof(LinearRgba, alpha) == 12
}

fn test_nan_and_constants() {
	n := linear_rgba_nan
	assert n.red != n.red && n.green != n.green && n.blue != n.blue && n.alpha != n.alpha
	assert linear_rgba_black.luminance() == 0.0
	assert linear_rgba_white.luminance() == f32(0.2126) + f32(0.7152) + f32(0.0722)
}

// Bevy interpolate.rs:10 `test_color_stable_interpolate`, the LinearRgba part.
fn test_color_stable_interpolate_linear_rgba() {
	assert linear_rgba_black.interpolate_stable(linear_rgba_white, 0.5) == linear_rgba_new(0.5,
		0.5, 0.5, 1.0)
}

// Bevy color_ops.rs:214 `test_gray`, the LinearRgba case.
fn test_gray_linear_rgba() {
	assert linear_rgba_gray(0.0) == linear_rgba_black
	assert linear_rgba_gray(1.0) == linear_rgba_white
}

// The fixture's linear values agree with the transfer function both ways.
fn test_fixture_linear_round_trip() {
	for c in test_colors() {
		lin := c.rgb.to_linear_rgba()
		assert lin.distance(c.linear_rgb) < 0.00001, '${c.name}'
		assert c.linear_rgb.to_srgba().distance(c.rgb) < 0.00001, '${c.name}'
		assert lin.alpha == c.linear_rgb.alpha
	}
}
