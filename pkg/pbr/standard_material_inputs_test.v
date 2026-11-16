module pbr

import volery.pkg.app
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shape

fn assert_standard_uv_row(actual [4]f32, expected [4]f32) {
	// Fixed-array equality on pinned V compares bytes, including signed zero.
	// The UV contract is numerical float equality, not a sign bit on zero.
	for i in 0 .. 4 {
		assert actual[i] == expected[i]
	}
}

fn test_standard_uv_transform_order_channel_and_presence() ! {
	m := StandardMaterial{
		uv_transform:       math.affine2_from_scale_angle_translation(math.Vec2{2, 3}, 0,
			math.Vec2{4, 5})
		base_color_texture: MaterialTexture{
			channel:   .uv1
			transform: math.affine2_from_scale_angle_translation(math.Vec2{1, 1}, 0,
				math.Vec2{0.25, 0.5})
		}
	}
	rows := standard_uv_rows(&m)!
	// Global scale transforms the per-slot translation before adding its own.
	assert_standard_uv_row(rows[0], [f32(2), 0, 4.5, 1]!)
	assert_standard_uv_row(rows[1], [f32(0), 3, 6.5, 1]!)
	assert rows[3][3] == 0
	// Slot7 remains identity/absent, independent of material transform.
	assert_standard_uv_row(rows[14], [f32(1), 0, 0, 0]!)
	assert_standard_uv_row(rows[15], [f32(0), 1, 0, 0]!)
}

fn test_standard_required_attributes_are_only_the_required_subset() {
	plain := standard_required_attributes(&StandardMaterial{})
	assert plain == [mesh.attribute_position.id, mesh.attribute_normal.id]
	unlit := standard_required_attributes(&StandardMaterial{ unlit: true })
	assert unlit == [mesh.attribute_position.id]
	mapped := standard_required_attributes(&StandardMaterial{
		normal_map_texture: MaterialTexture{}
		base_color_texture: MaterialTexture{ channel: .uv1 }
	})
	assert mesh.attribute_tangent.id in mapped
	assert mesh.attribute_uv_0.id in mapped && mesh.attribute_uv_1.id in mapped
	assert mesh.attribute_color.id !in mapped
}

fn test_standard_manual_address_negative_repeat_and_mirror() ! {
	assert standard_manual_address(-1, 4, 0)! == 0
	assert standard_manual_address(4, 4, 0)! == 3
	assert standard_manual_address(-1, 4, 1)! == 3
	assert standard_manual_address(4, 4, 1)! == 0
	assert standard_manual_address(-1, 4, 2)! == 0
	assert standard_manual_address(4, 4, 2)! == 3
	assert standard_manual_address(8, 4, 2)! == 0
	if _ := standard_manual_address(0, 0, 1) {
		assert false
	}
	if _ := standard_manual_address(0, 4, 3) {
		assert false
	}
}

fn test_standard_inputs_reject_singular_depth_uv_and_nonfinite_extensions() {
	for material in [
		StandardMaterial{
			depth_map: MaterialTexture{
				transform: math.affine2_from_scale_angle_translation(math.Vec2{0, 1}, 0,
					math.Vec2{})
			}
		},
		StandardMaterial{ clearcoat_normal_scale: math.f32_nan },
		StandardMaterial{ anisotropy_strength: 1.1 },
		StandardMaterial{ max_parallax_layer_count: 257 },
		StandardMaterial{ relief_mapping_search_steps: 33 },
	] {
		if _ := validate_standard_inputs(&material) {
			assert false
		}
	}
}

fn test_standard_alpha_to_coverage_uses_real_multisample_state() ! {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	cube := mesh.cuboid(shape.Cuboid{})
	layout := cube.get_mesh_vertex_buffer_layout()
	for samples in [1, 4] {
		format := render.ViewTargetFormat{
			color:        .rgba16_float
			hdr:          true
			sample_count: samples
		}
		key := MeshPipelineKey(u64(key_from_view(format, true)) |
			u64(key_from_alpha_mode(.alpha_to_coverage)) |
			u64(key_from_primitive_topology_and_index(.triangle_list, mesh.IndexFormat.uint16)))
		descriptor := MeshPipeline{}.specialize(u64(key), &layout)!
		assert descriptor.multisample.count == samples
		assert descriptor.multisample.alpha_to_coverage_enabled == (samples > 1)
		assert key.has(mesh_key_may_discard)
	}
}
