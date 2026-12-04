module pbr

import volery.pkg.asset
import volery.pkg.color
import volery.pkg.image
import volery.pkg.math

fn test_material_defaults_and_handle_wrapper() {
	m := StandardMaterial{}
	assert m.base_color == color.color_white
	assert m.emissive == color.linear_rgba_black
	assert m.perceptual_roughness == 0.5
	assert m.reflectance == 0.5
	assert m.metallic == 0
	assert m.alpha_mode == .opaque
	assert m.alpha_cutoff == 0.5
	assert m.cull_mode == .back
	assert !m.double_sided && !m.unlit && m.fog_enabled
	assert m.base_color_texture == none
	assert m.uv_transform == math.affine2_identity
	h := asset.handle_from_uuid[StandardMaterial]('material')
	assert MeshMaterial3d[StandardMaterial]{h}.handle == h
	assert StandardMaterial.from_color(color.srgba(1, 0, 0, 0.5)).alpha_mode == .blend
	assert StandardMaterial.from_color(color.color_white).alpha_mode == .opaque
}

fn test_alpha_modes_and_specialization() {
	modes := [AlphaMode.opaque, .mask, .blend, .premultiplied, .add, .multiply, .alpha_to_coverage]
	mut keys := []u64{}
	for mode in modes {
		key := StandardMaterial{ alpha_mode: mode }.pipeline_key(1) or { panic(err) }
		assert key !in keys
		keys << key
		assert mode.is_transparent() == (mode in [.blend, .premultiplied, .add, .multiply])
		assert mode.may_discard(1) == (mode in [.mask, .alpha_to_coverage])
		assert mode.may_discard(4) == (mode == .mask)
	}
	base := StandardMaterial{}.pipeline_key(4) or { panic(err) }
	assert StandardMaterial{ metallic: 1, alpha_cutoff: 0.2 }.pipeline_key(4)! == base
	assert StandardMaterial{ unlit: true }.pipeline_key(4)! != base
	assert StandardMaterial{ double_sided: true }.pipeline_key(4)! != base
	assert StandardMaterial{ cull_mode: .none }.pipeline_key(4)! != base
	assert StandardMaterial{ depth_bias: 0.25 }.pipeline_key(4)! != base
	assert StandardMaterial{ depth_bias: -0.0 }.pipeline_key(4)! == base
	assert StandardMaterial{}.pipeline_key(1)! != base
	if _ := StandardMaterial{}.pipeline_key(3) {
		assert false
	}
	if _ := (StandardMaterial{ depth_bias: math.f32_nan }).pipeline_key(1) {
		assert false
	}
	if _ := (StandardMaterial{ depth_bias: math.f32_infinity }).pipeline_key(1) {
		assert false
	}
	for samples in [u32(1), 2, 4, 8, 16] {
		assert StandardMaterial{}.pipeline_key(samples)! >> 32 == 0
	}
}

fn test_texture_keys_use_presence_and_uv_not_identity() {
	a := MaterialTexture{ handle: asset.handle_from_uuid[image.Image]('a') }
	b := MaterialTexture{ handle: asset.handle_from_uuid[image.Image]('b') }
	key := StandardMaterial{ base_color_texture: a }.pipeline_key(1)!
	assert StandardMaterial{ base_color_texture: b }.pipeline_key(1)! == key
	assert StandardMaterial{ base_color_texture: MaterialTexture{ ...a, channel: .uv1 } }.pipeline_key(1)! != key
	assert StandardMaterial{}.pipeline_key(1)! != key
	assert StandardMaterial{ flip_normal_map_y: true }.pipeline_key(1)! == StandardMaterial{}.pipeline_key(1)!
	assert StandardMaterial{ depth_map: a, parallax_mapping_method: .relief }.pipeline_key(1)! != StandardMaterial{ depth_map: a }.pipeline_key(1)!
}

fn test_material_key_bits_are_independent() {
	texture := MaterialTexture{
		handle:  asset.handle_from_uuid[image.Image]('texture')
		channel: .uv1
	}
	materials := [
		StandardMaterial{ unlit: true },
		StandardMaterial{ double_sided: true },
		StandardMaterial{ fog_enabled: false },
		StandardMaterial{ base_color_texture: texture },
		StandardMaterial{ emissive_texture: texture },
		StandardMaterial{ metallic_roughness_texture: texture },
		StandardMaterial{ normal_map_texture: texture },
		StandardMaterial{ occlusion_texture: texture },
		StandardMaterial{ specular_texture: texture },
		StandardMaterial{ depth_map: texture },
		StandardMaterial{ clearcoat: 1 },
		StandardMaterial{ anisotropy_strength: 1 },
	]
	base := StandardMaterial{}.pipeline_key(1)!
	mut used := u64(0)
	for material in materials {
		bits := material.pipeline_key(1)! ^ base
		assert bits != 0
		assert (bits & used) == 0
		used |= bits
	}
	// Reflectance, tint and extension amounts are uniform data, not new
	// permutations once the corresponding extension is enabled.
	assert StandardMaterial{ reflectance: 0.2, specular_tint: color.srgb(1, 0, 0) }.pipeline_key(1)! == base
	assert StandardMaterial{ clearcoat: 0.2 }.pipeline_key(1)! == StandardMaterial{ clearcoat: 1 }.pipeline_key(1)!
	assert StandardMaterial{ anisotropy_strength: 0.2 }.pipeline_key(1)! == StandardMaterial{ anisotropy_strength: 1 }.pipeline_key(1)!
	assert StandardMaterial{ normal_map_texture: texture, flip_normal_map_y: true }.pipeline_key(1)! != StandardMaterial{ normal_map_texture: texture }.pipeline_key(1)!
}

// Bevy bounds reflectance below only: its specular-tint map mode sets 2.0
// (3d/specular_tint); F0 is then 0.16 * 2² = 0.64.
fn test_reflectance_above_one_is_accepted() ! {
	validate_standard_inputs(&StandardMaterial{ reflectance: 2 })!
	if _ := validate_standard_inputs(&StandardMaterial{ reflectance: -0.1 }) {
		assert false
	}
}
