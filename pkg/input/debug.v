module input

import volery.pkg.math

// debug_f32 prints a float like Rust's `Debug`: always with a fraction
// (`1.0`, `-0.5`).
pub fn debug_f32(x f32) string {
	s := '${x}'
	return if s.contains('.') || s.contains('e') || s.contains('n') { s } else { s + '.0' }
}

// debug_vec2 prints a vector like glam's `Debug`: `Vec2(1.0, 2.0)`.
pub fn debug_vec2(v math.Vec2) string {
	return 'Vec2(${debug_f32(v.x)}, ${debug_f32(v.y)})'
}
