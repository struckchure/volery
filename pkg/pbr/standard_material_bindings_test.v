module pbr

import volery.pkg.render
import volery.pkg.shader

fn test_standard_texture_slot_budget_and_late_identity_metadata() ! {
	bindings := standard_image_bindings(&StandardMaterial{})!
	assert bindings.len == 12
	mut seen := map[int]bool{}
	for binding in bindings {
		assert binding.image_key == ''
		assert binding.view_slot >= shader.view_material_first && binding.view_slot <= shader.view_material_last
		assert !seen[binding.view_slot]
		seen[binding.view_slot] = true
	}
	for index in 0 .. 6 {
		assert bindings[index].sampler_slot == 6 + index
	}
	assert bindings[6].view_slot == 26 && bindings[6].sampler_slot == 4
	for binding in bindings[7..] {
		assert binding.sampler_slot == -1
	}
	assert 14 !in seen, 'per-entity lightmap may not be baked into a material bind group'
}

fn test_standard_manual_sampler_row_uses_actual_descriptor() ! {
	before := standard_sampler_row(render.SamplerDescriptor{
		address_mode_u: .mirror_repeat
		address_mode_v: .repeat
		min_filter:     .linear
		mag_filter:     .nearest
	})!
	assert before == [f32(2), 1, 1, 0]!
	after := standard_sampler_row(render.SamplerDescriptor{
		address_mode_u: .clamp_to_edge
		address_mode_v: .mirror_repeat
		min_filter:     .nearest
		mag_filter:     .linear
	})!
	assert after == [f32(0), 2, 0, 1]!
	if _ := standard_sampler_row(render.SamplerDescriptor{ address_mode_u: .clamp_to_border }) {
		assert false
	}
}

fn test_standard_data_texture_encoding_is_not_color_encoding() {
	gpu := render.GpuImage{
		texture: render.Texture{
			descriptor: render.TextureDescriptor{
				width:  1
				height: 1
				format: .rgba8_unorm_srgb
			}
		}
	}
	for index in [2, 3, 4, 6, 7, 8, 9, 10, 11] {
		if _ := validate_standard_image(index, &gpu) {
			assert false, 'data texture must not silently undergo sRGB decoding'
		}
	}
	for index in [0, 1, 5, 12] {
		validate_standard_image(index, &gpu) or { panic(err) }
	}
}
