// Module color is Volery's port of `bevy_color` (Bevy 0.20): colour spaces,
// conversions along Bevy's routes, and colour operations. Conventions and
// divergences: color/README.md.
module color

import volery.math.ops

// Rust's `f32::max`: if one operand is NaN the other is returned.
fn fmax(a f32, b f32) f32 {
	if a != a {
		return b
	}
	if b != b {
		return a
	}
	return if a > b { a } else { b }
}

// Rust's `f32::min`: if one operand is NaN the other is returned.
fn fmin(a f32, b f32) f32 {
	if a != a {
		return b
	}
	if b != b {
		return a
	}
	return if a < b { a } else { b }
}

// Rust's `f32::clamp`: NaN stays NaN.
fn fclamp(x f32, lo f32, hi f32) f32 {
	mut v := x
	if v < lo {
		v = lo
	}
	if v > hi {
		v = hi
	}
	return v
}

// Rust's `f32 as u8`: truncates toward zero and saturates; NaN gives 0.
fn f32_as_u8(x f32) u8 {
	if x != x || x <= 0 {
		return 0
	}
	if x >= 255 {
		return 255
	}
	return u8(x)
}

// pack_u8 is Bevy's packing rule: `round(clamp(v, 0, 1) * 255) as u8`.
fn pack_u8(v f32) u8 {
	return f32_as_u8(ops.round(fclamp(v, 0.0, 1.0) * 255.0))
}

// unpack_u8 is Bevy's `u as f32 / 255.0`.
fn unpack_u8(u u8) f32 {
	return f32(u) / 255.0
}

// lerp_hue interpolates hue values along the shortest path around the
// colour wheel; the result is in [0, 360) (Bevy's `color_ops::lerp_hue`).
fn lerp_hue(a f32, b f32, t f32) f32 {
	diff := ops.rem_euclid(b - a + 180.0, 360.0) - 180.0
	return ops.rem_euclid(a + diff * t, 360.0)
}
