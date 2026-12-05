module pbr

import math as stdmath
import volery.pkg.camera
import volery.pkg.math
import volery.pkg.render

// Per-instance and per-view uniform data, laid out byte for byte as the
// ported shaders declare it (shaders/pbr/render/mesh_types.glsl and
// shaders/render/view.glsl).

// mesh_flags_aabb_based_visibility_range_bit is Bevy's
// `MeshFlags::AABB_BASED_VISIBILITY_RANGE`.
pub const mesh_flags_aabb_based_visibility_range_bit = u32(1) << 27
// mesh_flags_shadow_receiver_bit is Bevy's `MeshFlags::SHADOW_RECEIVER`.
pub const mesh_flags_shadow_receiver_bit = u32(1) << 29
// mesh_flags_transmitted_shadow_receiver_bit is Bevy's
// `MeshFlags::TRANSMITTED_SHADOW_RECEIVER` (`light.TransmittedShadowReceiver`).
pub const mesh_flags_transmitted_shadow_receiver_bit = u32(1) << 30
// mesh_flags_sign_determinant_model_3x3_bit is set when the model matrix's
// 3x3 part has a positive determinant.
pub const mesh_flags_sign_determinant_model_3x3_bit = u32(1) << 31

// MeshUniform is one mesh instance's data (Bevy's `MeshUniform`): 176
// bytes, the std430 layout of the shaders' `Mesh` struct and the 11 ivec4
// words of the uniform batch.
pub struct MeshUniform {
pub mut:
	// world_from_local and previous_world_from_local are affine matrices
	// transposed to three rows (Bevy's `Affine3::to_transpose`).
	world_from_local          [12]f32
	previous_world_from_local [12]f32
	// local_from_world_transpose_a / _b pack the inverse transpose 3x3.
	local_from_world_transpose_a          [8]f32
	local_from_world_transpose_b          f32
	flags                                 u32
	lightmap_uv_rect                      [2]u32
	first_vertex_index                    u32
	current_skin_index                    u32 = 0xffff_ffff
	material_and_lightmap_bind_group_slot u32
	tag                                   u32
	morph_descriptor_index                u32 = 0xffff_ffff
	metadata_index                        u32
	// visibility_range is the instance's `VisibilityRange` (start margin,
	// end margin) as four halves, read by `get_visibility_range_dither_level`.
	// Bevy keeps a table of ranges in mesh view binding 14 indexed by the
	// low 16 bits of `flags`; the forward shader has no view or uniform slot
	// left for it (phase 11 spec §3.3), so the range rides in the uniform's
	// two padding words instead.
	visibility_range [2]u32
}

// mesh_uniform_size is the byte size the shaders expect.
pub const mesh_uniform_size = 176

fn affine_rows(a math.Affine3A) [12]f32 {
	c := a.to_cols_array() // x axis, y axis, z axis, translation
	mut r := [12]f32{}
	for i in 0 .. 3 {
		r[i * 4] = c[i]
		r[i * 4 + 1] = c[3 + i]
		r[i * 4 + 2] = c[6 + i]
		r[i * 4 + 3] = c[9 + i]
	}
	return r
}

// MeshUniform.new builds the uniform of a mesh at `world_from_local`
// (Bevy's `MeshUniform::new`); `previous` is last frame's transform
// (the same one until motion vectors, Phase 11).
pub fn MeshUniform.new(world_from_local math.Affine3A, previous math.Affine3A, material_slot u32) MeshUniform {
	c := world_from_local.to_cols_array()
	// Determinant of the 3x3 part: x · (y × z).
	det := c[0] * (c[4] * c[8] - c[5] * c[7]) - c[1] * (c[3] * c[8] - c[5] * c[6]) +
		c[2] * (c[3] * c[7] - c[4] * c[6])
	mut flags := mesh_flags_shadow_receiver_bit
	if det > 0 {
		flags |= mesh_flags_sign_determinant_model_3x3_bit
	}
	// Inverse transpose of the 3x3 part: its columns are the inverse's
	// rows.
	inv := world_from_local.inverse().to_cols_array()
	x := [inv[0], inv[3], inv[6]]!
	y := [inv[1], inv[4], inv[7]]!
	z := [inv[2], inv[5], inv[8]]!
	return MeshUniform{
		world_from_local:                      affine_rows(world_from_local)
		previous_world_from_local:             affine_rows(previous)
		local_from_world_transpose_a:          [x[0], x[1], x[2], y[0], y[1], y[2], z[0], z[1]]!
		local_from_world_transpose_b:          z[2]
		flags:                                 flags
		material_and_lightmap_bind_group_slot: material_slot
	}
}

// set_visibility_range stores a `VisibilityRange` in the uniform (Bevy's
// `MeshFlags::from_components` and the ranges buffer entry).
pub fn (mut u MeshUniform) set_visibility_range(r camera.VisibilityRange) {
	if r.use_aabb {
		u.flags |= mesh_flags_aabb_based_visibility_range_bit
	}
	u.visibility_range = pack_visibility_range(r)
}

// pack_visibility_range packs the margins as four halves: start margin in
// the first word, end margin in the second, low half first.
fn pack_visibility_range(r camera.VisibilityRange) [2]u32 {
	return [
		u32(f32_to_f16_bits(r.start_margin.start)) | u32(f32_to_f16_bits(r.start_margin.end)) << 16,
		u32(f32_to_f16_bits(r.end_margin.start)) | u32(f32_to_f16_bits(r.end_margin.end)) << 16,
	]!
}

// f32_to_f16_bits converts to IEEE half precision as the shaders'
// `half_to_float` reads it: rounded to nearest, infinity past the largest
// half, subnormals flushed to zero.
fn f32_to_f16_bits(v f32) u16 {
	bits := stdmath.f32_bits(v)
	sign := u16((bits >> 16) & 0x8000)
	exp := int((bits >> 23) & 0xff)
	mant := bits & 0x7f_ffff
	if exp == 0xff {
		return sign | 0x7c00 | if mant != 0 { u16(0x200) } else { u16(0) }
	}
	e := exp - 127 + 15
	if e <= 0 {
		return sign
	}
	// Round the mantissa to 10 bits, nearest even; a carry bumps the exponent.
	mut h := u32(e) << 10 | (mant >> 13)
	rest := mant & 0x1fff
	if rest > 0x1000 || (rest == 0x1000 && h & 1 != 0) {
		h++
	}
	if h >= 0x7c00 {
		return sign | 0x7c00
	}
	return sign | u16(h)
}

// view_uniform_size is the byte size of the shaders' `View` block.
pub const view_uniform_size = 784

fn put_mat4(mut f [196]f32, at int, m math.Mat4) {
	a := m.to_cols_array()
	for i in 0 .. 16 {
		f[at / 4 + i] = a[i]
	}
}

fn put_f32s(mut f [196]f32, at int, vals []f32) {
	for i, v in vals {
		f[at / 4 + i] = v
	}
}

// ViewUniformData is the `View` uniform block's bytes (Bevy's
// `ViewUniform`, std140, all floats).
pub struct ViewUniformData {
pub mut:
	floats [196]f32
}

// bytes returns the block's bytes; they live as long as `d`.
pub fn (d &ViewUniformData) bytes() []u8 {
	return unsafe { (&u8(&d.floats[0])).vbytes(view_uniform_size) }
}

// view_uniform packs a view's uniform block (Bevy's `prepare_view_uniforms`):
// matrices (jittered by the view's temporal jitter, with the unjittered
// clip_from_world beside), position, exposure, viewport, neutral colour
// grading, the mip bias and the frame count modulo 2^24. Frustum planes are
// left zero (Phase 5 shaders do not read them).
pub fn view_uniform(v &render.ExtractedView, frame_count u32) ViewUniformData {
	view_from_world := v.world_from_view.inverse()
	clip_from_view := v.jittered_clip_from_view()
	clip_from_world := clip_from_view.mul_mat4(view_from_world)
	mut f := [196]f32{}
	put_mat4(mut f, 0, clip_from_world)
	put_mat4(mut f, 64, v.clip_from_view.mul_mat4(view_from_world)) // unjittered
	put_mat4(mut f, 128, clip_from_world.inverse())
	put_mat4(mut f, 192, v.world_from_view)
	put_mat4(mut f, 256, view_from_world)
	put_mat4(mut f, 320, clip_from_view)
	put_mat4(mut f, 384, clip_from_view.inverse())
	p := v.world_position
	put_f32s(mut f, 448, [p.x, p.y, p.z, v.exposure])
	vp := [f32(v.viewport[0]), v.viewport[1], v.viewport[2], v.viewport[3]]
	put_f32s(mut f, 464, vp)
	put_f32s(mut f, 480, vp)
	put_f32s(mut f, 592, [p.x, p.y, p.z])
	// Colour grading: identity balance, unit saturation / contrast / gamma
	// / gain, zero lift, Bevy's default midtone range, post saturation 1.
	put_f32s(mut f, 608, [f32(1), 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0])
	for at in [656, 672, 688, 704] {
		put_f32s(mut f, at, [f32(1), 1, 1])
	}
	put_f32s(mut f, 736, [f32(0.2), 0.7, 0, 0, 1])
	put_f32s(mut f, 768, [v.mip_bias, f32(frame_count % (1 << 24))])
	return ViewUniformData{
		floats: f
	}
}

// set_color_grading writes a view's `ColorGrading` into the block (read by
// `tone_mapping` in shaders with TONEMAP_IN_SHADER).
pub fn (mut d ViewUniformData) set_color_grading(g &render.ColorGrading) {
	f := g.uniform_floats()
	for i, v in f {
		d.floats[render.color_grading_offset / 4 + i] = v
	}
}
