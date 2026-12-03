module pbr

import volery.pkg.camera
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render

fn prepass_test_view() render.ExtractedView {
	return render.ExtractedView{
		clip_from_view:  math.mat4_perspective_infinite_reverse_rh(1, 1.5, 0.1)
		world_from_view: math.mat4_identity
	}
}

fn prepass_test_gpu_mesh() render.GpuMesh {
	return render.GpuMesh{
		layout: mesh.MeshVertexBufferLayout{
			attribute_ids: [
				mesh.attribute_position.id,
				mesh.attribute_normal.id,
				mesh.attribute_uv_1.id,
				mesh.attribute_tangent.id,
			]
			layout:        mesh.VertexBufferLayout{
				array_stride: 64
				attributes:   [
					mesh.VertexAttribute{ format: .float32x3, offset: 0 },
					mesh.VertexAttribute{ format: .float32x3, offset: 12 },
					mesh.VertexAttribute{ format: .float32x2, offset: 32 },
					mesh.VertexAttribute{ format: .float32x4, offset: 48 },
				]
			}
		}
	}
}

fn test_prepass_descriptor_borrows_gpu_layout_preserves_fractional_bias_and_cull() ! {
	gpu := prepass_test_gpu_mesh()
	draw := AuxiliaryMesh{
		world_from_local: math.affine3a_identity
		casts_shadows:    false // The shared prepass snapshot includes noncasters.
		material:         StandardMaterial{
			cull_mode:          .front
			depth_bias:         0.25
			alpha_mode:         .mask
			base_color_texture: MaterialTexture{ channel: .uv1 }
			normal_map_texture: MaterialTexture{ channel: .uv1 }
		}
	}
	for normal in [false, true] {
		desc := prepass_pipeline_descriptor(&gpu, &draw, normal)!
		depth := desc.depth_stencil?
		assert depth.format == .depth32_float
		assert depth.depth_compare == .greater_equal && depth.depth_write_enabled
		assert depth.bias.effective_constant() == 0.25
		assert desc.multisample.count == 1
		assert desc.primitive.cull_mode? == .front
		assert desc.vertex.buffers[0].array_stride == 64
		if normal {
			fragment := desc.fragment?
			assert fragment.targets[0].format == .rgba16_float
			assert desc.vertex.buffers[0].attributes[3].offset == 48
		} else {
			assert desc.fragment == none
			assert desc.vertex.buffers[0].attributes.len == 2
			assert desc.vertex.buffers[0].attributes[1].offset == 32
		}
	}
}

fn test_prepass_rejects_normal_map_without_tangent_or_uv() {
	gpu := prepass_test_gpu_mesh()
	draw := AuxiliaryMesh{
		world_from_local: math.affine3a_identity
		material:         StandardMaterial{ normal_map_texture: MaterialTexture{} }
	}
	if _ := prepass_pipeline_descriptor(&gpu, &draw, true) {
		assert false, 'UV0 is absent'
	}
	missing_tangent := render.GpuMesh{
		layout: mesh.MeshVertexBufferLayout{
			attribute_ids: [mesh.attribute_position.id, mesh.attribute_normal.id,
				mesh.attribute_uv_1.id]
			layout:        mesh.VertexBufferLayout{
				array_stride: 48
				attributes:   gpu.layout.layout.attributes[..3]
			}
		}
	}
	if _ := prepass_pipeline_descriptor(&missing_tangent, &AuxiliaryMesh{
		...draw
		material: StandardMaterial{ normal_map_texture: MaterialTexture{ channel: .uv1 } }
	}, true) {
		assert false, 'normal mapping needs tangent'
	}
}

fn test_prepass_mode_layer_selection_does_not_validate_unrelated_meshes() {
	requests := {
		u64(1): PrepassRequest{ depth: true, layers: camera.RenderLayers.layer(0) }
		u64(2): PrepassRequest{ normal: true, layers: camera.RenderLayers.layer(7) }
	}
	assert prepass_mesh_requested(camera.RenderLayers.layer(0), false, requests)
	assert !prepass_mesh_requested(camera.RenderLayers.layer(0), true, requests)
	assert prepass_mesh_requested(camera.RenderLayers.layer(7), true, requests)
	assert !prepass_mesh_requested(camera.RenderLayers.layer(7), false, requests)
	assert !prepass_mesh_requested(camera.RenderLayers.layer(8), true, requests)
}

fn test_prepass_material_and_vertex_uniform_contracts() ! {
	m := StandardMaterial{
		alpha_mode:         .alpha_to_coverage
		double_sided:       true
		normal_map_scale:   0.3
		flip_normal_map_y:  true
		uv_transform:       math.affine2_from_cols_array([f32(2), 0, 0, 3, 5, 7]!)
		base_color_texture: MaterialTexture{ channel: .uv1 }
		normal_map_texture: MaterialTexture{ channel: .uv1 }
	}
	u := prepass_material_uniform(&m, true)
	assert sizeof(PrepassMaterialUniform) == 112
	// 208 + clip_from_world (64) + deform (16) for skinned and morphed meshes (T11f).
	assert sizeof(PrepassVertexUniform) == 288
	assert u.flags == [f32(6), 0.5, 1, 0]!
	assert u.uv_rows[0] == [f32(2), 0, 5, 1]!
	assert u.uv_rows[1] == [f32(0), 3, 7, 1]!
	assert u.uv_rows[3][3] == 1
	assert u.normal_options == [f32(0.3), -1, 0, 0]!
	assert prepass_material_uniform(&m, false).uv_rows[3][3] == 0
	view := prepass_test_view()
	vertex := prepass_vertex_uniform(&AuxiliaryMesh{ world_from_local: math.affine3a_identity }, &view)!
	assert vertex.options[0] == 1
	assert vertex.clip_from_local == view.clip_from_view.to_cols_array()
	if _ := prepass_vertex_uniform(&AuxiliaryMesh{ world_from_local: math.Affine3A{} }, &view) {
		assert false, 'singular mesh transform must fail'
	}
}

fn test_prepass_without_request_does_no_gpu_work() ! {
	mut st := &PrepassState{}
	mut ctx := render.RenderContext{}
	st.render_view(&render.ExtractedView{}, &render.ViewTargetInfo{ width: 32, height: 32 }, mut ctx)!
	assert st.views.len == 0
	assert st.sampler == none
	assert st.draws_normal.len == 0 && st.draws_depth.len == 0
}

fn test_prepass_numeric_debug_preserves_raw_values_and_background() {
	assert prepass_debug_reference([f32(0.25), 0, 0, 0]!, false) == math.Vec3{0.25, 0.25, 0.25}
	assert prepass_debug_reference([f32(-1), 0, 1, 1]!, true) == math.Vec3{0, 0.5, 1}
	assert prepass_debug_reference([f32(-1), 0, 1, 0]!, true) == math.Vec3{}
	desc := prepass_debug_pipeline()
	fragment := desc.fragment or { panic('diagnostic needs color') }
	assert fragment.targets[0].format == .rgba8_unorm
	assert desc.depth_stencil == none
}
