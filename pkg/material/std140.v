module material

import volery.pkg.color
import volery.pkg.math

// Std140 writes values with GLSL's std140 layout rules (what sokol's
// uniform blocks use): scalars align to 4, vec2 to 8, vec3 and vec4 to 16
// (a vec3 is 12 bytes, so a following scalar fills its last 4), matrices
// are arrays of vec4 columns, array elements and nested structs round up
// to 16. V's `@[aligned]` is not std140, so uniforms are packed here.
pub struct Std140 {
pub mut:
	bytes []u8
}

fn (mut w Std140) align(n int) {
	for w.bytes.len % n != 0 {
		w.bytes << 0
	}
}

fn (mut w Std140) f32s(vals []f32, align int) {
	w.align(align)
	for v in vals {
		w.bytes << unsafe { (&u8(&v)).vbytes(4) }
	}
}

fn (mut w Std140) u32v(v u32) {
	w.align(4)
	w.bytes << unsafe { (&u8(&v)).vbytes(4) }
}

fn (mut w Std140) i32v(v i32) {
	w.align(4)
	w.bytes << unsafe { (&u8(&v)).vbytes(4) }
}

// put writes one value. Supported: f32, int, i32, u32, bool, math.Vec2,
// Vec3, Vec4, Mat3, Mat4, color.LinearRgba (a vec4), color.Color (as
// linear RGBA), and fixed arrays of those.
pub fn (mut w Std140) put[T](v T) {
	$if T is f32 {
		w.f32s([v], 4)
	} $else $if T is int {
		w.i32v(i32(v))
	} $else $if T is i32 {
		w.i32v(v)
	} $else $if T is u32 {
		w.u32v(v)
	} $else $if T is bool {
		w.u32v(if v { u32(1) } else { u32(0) })
	} $else $if T is math.Vec2T[f32] {
		w.f32s([v.x, v.y], 8)
	} $else $if T is math.Vec3T[f32] {
		w.f32s([v.x, v.y, v.z], 16)
	} $else $if T is math.Vec4 {
		w.f32s([v.x, v.y, v.z, v.w], 16)
	} $else $if T is color.LinearRgba {
		w.f32s([v.red, v.green, v.blue, v.alpha], 16)
	} $else $if T is color.Color {
		l := v.to_linear()
		w.f32s([l.red, l.green, l.blue, l.alpha], 16)
	} $else $if T is math.Mat3T[f32] {
		for c in [v.x_axis, v.y_axis, v.z_axis] {
			w.f32s([c.x, c.y, c.z], 16)
		}
		w.align(16)
	} $else $if T is math.Mat4 {
		for c in [v.x_axis, v.y_axis, v.z_axis, v.w_axis] {
			w.f32s([c.x, c.y, c.z, c.w], 16)
		}
	} $else $if T is $array {
		w.align(16)
		for e in v {
			w.put(e)
			w.align(16)
		}
	} $else {
		// Not a compile error: `pack_uniforms` instantiates `put` for every
		// field type, uniform or not.
		panic('std140: unsupported uniform field type ${T.name}')
	}
}

// finish rounds the block up to 16 bytes, as a std140 struct.
pub fn (mut w Std140) finish() []u8 {
	w.align(16)
	return w.bytes
}
