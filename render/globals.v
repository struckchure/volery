module render

// GlobalsUniform is the per-frame data every shader can read (Bevy's
// `GlobalsUniform`): seconds since startup wrapped at an hour, the frame
// delta and the frame count. Layout matches std140 (16 bytes).
pub struct GlobalsUniform {
pub mut:
	time        f32
	delta_time  f32
	frame_count u32
	padding     u32
}

// bytes returns the uniform's bytes for `sg.apply_uniforms`.
pub fn (g &GlobalsUniform) bytes() []u8 {
	return unsafe { (&u8(g)).vbytes(int(sizeof(GlobalsUniform))) }
}
