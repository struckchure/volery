module pbr

import volery.pkg.material
import volery.pkg.mesh
import volery.pkg.render

// MeshPipelineKey (Bevy's bitflags `MeshPipelineKey` and
// `BaseMeshPipelineKey`) as a packed `u64` with Bevy's bit positions.
// Flags grow up from bit 0; the packed fields follow them (MSAA, blend,
// tonemapping, shadow filter, view projection, specular transmission,
// colour target format); the base mesh bits (morph targets, topology,
// index format) grow down from bit 63. The PBR bits are reserved: Phase 5
// sets only the ones the unlit mesh pipeline reads.
//
// Volery differences: sokol bakes the index type into every pipeline, so
// the index-format field holds the index format of every indexed mesh,
// not only of strips; and the view's depth format, fixed in Bevy, is a
// 2-bit field in bits 46-47.
pub type MeshPipelineKey = u64

pub const mesh_key_none = MeshPipelineKey(0)
pub const mesh_key_tonemap_in_shader = MeshPipelineKey(u64(1) << 0)
pub const mesh_key_deband_dither = MeshPipelineKey(u64(1) << 1)
pub const mesh_key_depth_prepass = MeshPipelineKey(u64(1) << 2)
pub const mesh_key_normal_prepass = MeshPipelineKey(u64(1) << 3)
pub const mesh_key_deferred_prepass = MeshPipelineKey(u64(1) << 4)
pub const mesh_key_motion_vector_prepass = MeshPipelineKey(u64(1) << 5)
pub const mesh_key_may_discard = MeshPipelineKey(u64(1) << 6)
pub const mesh_key_environment_map = MeshPipelineKey(u64(1) << 7)
pub const mesh_key_screen_space_ambient_occlusion = MeshPipelineKey(u64(1) << 8)
pub const mesh_key_unclipped_depth_ortho = MeshPipelineKey(u64(1) << 9)
pub const mesh_key_temporal_jitter = MeshPipelineKey(u64(1) << 10)
pub const mesh_key_view_transmission_texture = MeshPipelineKey(u64(1) << 11)
pub const mesh_key_lightmapped = MeshPipelineKey(u64(1) << 12)
pub const mesh_key_lightmap_bicubic_sampling = MeshPipelineKey(u64(1) << 13)
pub const mesh_key_irradiance_volume = MeshPipelineKey(u64(1) << 14)
pub const mesh_key_visibility_range_dither = MeshPipelineKey(u64(1) << 15)
pub const mesh_key_screen_space_reflections = MeshPipelineKey(u64(1) << 16)
pub const mesh_key_has_previous_skin = MeshPipelineKey(u64(1) << 17)
pub const mesh_key_has_previous_morph = MeshPipelineKey(u64(1) << 18)
pub const mesh_key_oit_enabled = MeshPipelineKey(u64(1) << 19)
pub const mesh_key_distance_fog = MeshPipelineKey(u64(1) << 20)
pub const mesh_key_atmosphere = MeshPipelineKey(u64(1) << 21)
pub const mesh_key_invert_culling = MeshPipelineKey(u64(1) << 22)
pub const mesh_key_prepass_reads_material = MeshPipelineKey(u64(1) << 23)
pub const mesh_key_contact_shadows = MeshPipelineKey(u64(1) << 24)
// Volery: Bevy declares `AREA_LIGHT_LUTS` for every view when its
// `area_light_luts` cargo feature is on; Volery sets it for the views that
// have rect lights, so other views keep their variants and GL 4.1 image
// budget. Between the depth-format and index-format fields.
pub const mesh_key_area_light_luts = MeshPipelineKey(u64(1) << 48)
// Volery: Bevy declares `PCSS_SAMPLERS_AVAILABLE` for every view when its
// `experimental_pbr_pcss` feature is on; Volery sets it for the views with a
// soft-shadowed light, whose variant samples the shadow array without the
// comparison sampler (pcss.v).
pub const mesh_key_pcss = MeshPipelineKey(u64(1) << 49)
// Volery: Bevy declares `LIGHT_TEXTURES` with its `pbr_light_textures`
// feature wherever clustered decals work; Volery sets it for the views with a
// textured light (light_texture.v).
pub const mesh_key_light_textures = MeshPipelineKey(u64(1) << 50)
// mesh_key_clustered_decals: the view has clustered decals (T11v).
pub const mesh_key_clustered_decals = MeshPipelineKey(u64(1) << 51)
pub const mesh_key_morph_targets = MeshPipelineKey(u64(1) << 63)

// Packed field positions (Bevy's `*_SHIFT_BITS` and `*_MASK_BITS`).
pub const mesh_key_msaa_shift = u64(25)
pub const mesh_key_msaa_mask = u64(0b111)
pub const mesh_key_blend_shift = u64(28)
pub const mesh_key_blend_mask = u64(0b111)
pub const mesh_key_tonemap_method_shift = u64(31)
pub const mesh_key_tonemap_method_mask = u64(0b1111)
pub const mesh_key_shadow_filter_method_shift = u64(35)
pub const mesh_key_shadow_filter_method_mask = u64(0b11)
pub const mesh_key_view_projection_shift = u64(37)
pub const mesh_key_view_projection_mask = u64(0b11)
pub const mesh_key_specular_transmission_shift = u64(39)
pub const mesh_key_specular_transmission_mask = u64(0b11)
pub const mesh_key_color_target_format_shift = u64(41)
pub const mesh_key_color_target_format_mask = u64(0b11111)
pub const mesh_key_depth_format_shift = u64(46)
pub const mesh_key_depth_format_mask = u64(0b11)
pub const mesh_key_index_format_shift = u64(58)
pub const mesh_key_index_format_mask = u64(0b11)
pub const mesh_key_topology_shift = u64(60)
pub const mesh_key_topology_mask = u64(0b111)

// Blend values (Bevy's `BLEND_*`).
pub const mesh_key_blend_opaque = MeshPipelineKey(u64(0) << 28)
pub const mesh_key_blend_premultiplied_alpha = MeshPipelineKey(u64(1) << 28)
pub const mesh_key_blend_multiply = MeshPipelineKey(u64(2) << 28)
pub const mesh_key_blend_alpha = MeshPipelineKey(u64(3) << 28)
pub const mesh_key_blend_alpha_to_coverage = MeshPipelineKey(u64(4) << 28)

// View projection values (Bevy's `VIEW_PROJECTION_*`).
pub const mesh_key_view_projection_nonstandard = MeshPipelineKey(u64(0) << 37)
pub const mesh_key_view_projection_perspective = MeshPipelineKey(u64(1) << 37)
pub const mesh_key_view_projection_orthographic = MeshPipelineKey(u64(2) << 37)

// key_from_msaa_samples packs a sample count (Bevy's `from_msaa_samples`).
pub fn key_from_msaa_samples(samples int) MeshPipelineKey {
	mut log2 := u64(0)
	for (1 << log2) < samples {
		log2++
	}
	return MeshPipelineKey((log2 & mesh_key_msaa_mask) << mesh_key_msaa_shift)
}

// msaa_samples returns the key's sample count.
pub fn (k MeshPipelineKey) msaa_samples() int {
	return 1 << ((u64(k) >> mesh_key_msaa_shift) & mesh_key_msaa_mask)
}

// texture_format_code is Bevy's `texture_format_to_code` for the formats
// Volery's views use.
pub fn texture_format_code(f render.TextureFormat) u64 {
	return match f {
		.r8_unorm { 0 }
		.rg8_unorm { 2 }
		.rgba8_unorm { 4 }
		.rgba8_unorm_srgb { 5 }
		.bgra8_unorm { 7 }
		.r16_float { 11 }
		.rg16_float { 12 }
		.rgba16_float { 15 }
		.r32_float { 18 }
		.rgba32_float { 20 }
		.rg11b10_float { 22 }
		// Bevy has no code for these (its `texture_format_to_code` returns
		// None); none of them is a view's colour target.
		.r8_uint, .r32_uint, .rgba32_uint, .rgb9e5_ufloat, .depth32_float,
		.depth24_plus_stencil8 {
			31
		}
	}
}

fn texture_format_from_code(c u64) render.TextureFormat {
	return match c {
		0 { .r8_unorm }
		2 { .rg8_unorm }
		4 { .rgba8_unorm }
		7 { .bgra8_unorm }
		11 { .r16_float }
		12 { .rg16_float }
		15 { .rgba16_float }
		18 { .r32_float }
		20 { .rgba32_float }
		22 { .rg11b10_float }
		else { .rgba8_unorm_srgb }
	}
}

// key_from_target_format packs the view's colour format (Bevy's
// `from_target_format`).
pub fn key_from_target_format(f render.TextureFormat) MeshPipelineKey {
	return MeshPipelineKey((texture_format_code(f) & mesh_key_color_target_format_mask) << mesh_key_color_target_format_shift)
}

// target_format returns the key's colour target format.
pub fn (k MeshPipelineKey) target_format() render.TextureFormat {
	return texture_format_from_code((u64(k) >> mesh_key_color_target_format_shift) & mesh_key_color_target_format_mask)
}

// key_from_depth_format packs the view's depth format (Volery).
pub fn key_from_depth_format(f ?render.TextureFormat) MeshPipelineKey {
	code := if d := f {
		if d == .depth32_float { u64(1) } else { u64(2) }
	} else {
		u64(0)
	}
	return MeshPipelineKey(code << mesh_key_depth_format_shift)
}

// depth_format returns the key's depth format, none for no depth.
pub fn (k MeshPipelineKey) depth_format() ?render.TextureFormat {
	c := (u64(k) >> mesh_key_depth_format_shift) & mesh_key_depth_format_mask
	if c == 1 {
		return render.TextureFormat.depth32_float
	}
	if c == 2 {
		return render.TextureFormat.depth24_plus_stencil8
	}
	return none
}

// key_from_view packs everything the view decides: colour and depth
// formats, sample count, HDR-independent bits (Bevy's part of
// `specialize_material_meshes` that reads the view).
pub fn key_from_view(f render.ViewTargetFormat, perspective bool) MeshPipelineKey {
	proj := if perspective {
		mesh_key_view_projection_perspective
	} else {
		mesh_key_view_projection_orthographic
	}
	return MeshPipelineKey(u64(key_from_target_format(f.color)) | u64(key_from_depth_format(f.depth)) | u64(key_from_msaa_samples(f.sample_count)) | u64(proj))
}

// Tonemapping method codes in the key's method field (Bevy's
// `TONEMAP_METHOD_*` values), in `render.Tonemapping` order from `linear`.
const tonemap_methods = [render.Tonemapping.linear, .reinhard, .reinhard_luminance, .aces_fitted,
	.agx, .somewhat_boring_display_transform, .tony_mc_mapface, .blender_filmic, .khronos_pbr_neutral]

// key_from_tonemapping packs a view's in-shader tonemapping (Bevy's part of
// `specialize_material_meshes`): LDR views whose method is enabled get
// TONEMAP_IN_SHADER, the method and, with `deband`, DEBAND_DITHER; HDR
// views are tonemapped by the camera's tonemapping pass instead.
pub fn key_from_tonemapping(hdr bool, method render.Tonemapping, deband bool) MeshPipelineKey {
	if hdr || !method.is_enabled() {
		return mesh_key_none
	}
	code := u64(tonemap_methods.index(method))
	mut k := u64(mesh_key_tonemap_in_shader) | ((code & mesh_key_tonemap_method_mask) << mesh_key_tonemap_method_shift)
	if deband {
		k |= u64(mesh_key_deband_dither)
	}
	return MeshPipelineKey(k)
}

// tonemapping returns the key's in-shader tonemapping method, none when
// TONEMAP_IN_SHADER is not set.
pub fn (k MeshPipelineKey) tonemapping() ?render.Tonemapping {
	if !k.has(mesh_key_tonemap_in_shader) {
		return none
	}
	code := int((u64(k) >> mesh_key_tonemap_method_shift) & mesh_key_tonemap_method_mask)
	if code >= tonemap_methods.len {
		return none
	}
	return tonemap_methods[code]
}

// key_from_primitive_topology_and_index packs the mesh's topology and
// index format (Bevy's `from_primitive_topology_and_strip_index`; see the
// type's note on index formats).
pub fn key_from_primitive_topology_and_index(t mesh.PrimitiveTopology, index ?mesh.IndexFormat) MeshPipelineKey {
	ib := if f := index {
		if f == .uint32 { u64(1) } else { u64(2) }
	} else {
		u64(0)
	}
	return MeshPipelineKey(((u64(int(t)) & mesh_key_topology_mask) << mesh_key_topology_shift) | (ib << mesh_key_index_format_shift))
}

// primitive_topology returns the key's topology.
pub fn (k MeshPipelineKey) primitive_topology() mesh.PrimitiveTopology {
	v := int((u64(k) >> mesh_key_topology_shift) & mesh_key_topology_mask)
	return match v {
		0 { mesh.PrimitiveTopology.point_list }
		1 { .line_list }
		2 { .line_strip }
		4 { .triangle_strip }
		else { .triangle_list }
	}
}

// index_format returns the key's index format, none for non-indexed.
pub fn (k MeshPipelineKey) index_format() ?mesh.IndexFormat {
	c := (u64(k) >> mesh_key_index_format_shift) & mesh_key_index_format_mask
	if c == 1 {
		return mesh.IndexFormat.uint32
	}
	if c == 2 {
		return mesh.IndexFormat.uint16
	}
	return none
}

// key_from_alpha_mode returns the blend and discard bits of an alpha mode
// (Bevy's `alpha_mode_pipeline_key`).
pub fn key_from_alpha_mode(a material.AlphaMode) MeshPipelineKey {
	return match a {
		.opaque { mesh_key_blend_opaque }
		.mask { mesh_key_may_discard }
		.blend { mesh_key_blend_alpha }
		// Additive is premultiplied blending with zero alpha.
		.premultiplied, .add { mesh_key_blend_premultiplied_alpha }
		.multiply { mesh_key_blend_multiply }
		.alpha_to_coverage {
			MeshPipelineKey(u64(mesh_key_blend_alpha_to_coverage) | u64(mesh_key_may_discard))
		}
	}
}

// blend returns the key's blend bits.
pub fn (k MeshPipelineKey) blend() MeshPipelineKey {
	return MeshPipelineKey(u64(k) & (mesh_key_blend_mask << mesh_key_blend_shift))
}

// has reports whether every bit of `flag` is set.
pub fn (k MeshPipelineKey) has(flag MeshPipelineKey) bool {
	return u64(k) & u64(flag) == u64(flag)
}
