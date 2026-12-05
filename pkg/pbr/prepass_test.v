module pbr

import volery.shaders.gen
import volery.pkg.shader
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
		desc := prepass_pipeline_descriptor(&gpu, &draw, normal, false)!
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
	if _ := prepass_pipeline_descriptor(&gpu, &draw, true, false) {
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
	}, true, false) {
		assert false, 'normal mapping needs tangent'
	}
}

fn test_prepass_mode_layer_selection_does_not_validate_unrelated_meshes() {
	requests := {
		u64(1): PrepassRequest{ depth: true, layers: camera.RenderLayers.layer(0) }
		u64(2): PrepassRequest{ normal: true, layers: camera.RenderLayers.layer(7) }
	}
	assert prepass_mesh_requested(camera.RenderLayers.layer(0), false, false, requests)
	assert !prepass_mesh_requested(camera.RenderLayers.layer(0), true, false, requests)
	assert prepass_mesh_requested(camera.RenderLayers.layer(7), true, false, requests)
	assert !prepass_mesh_requested(camera.RenderLayers.layer(7), false, false, requests)
	assert !prepass_mesh_requested(camera.RenderLayers.layer(8), true, false, requests)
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
	// 208 + clip_from_world and deform (T11f) + two previous clip matrices (T11h)
	// + the unjitter matrix (T11af).
	assert sizeof(PrepassVertexUniform) == 480
	assert u.flags == [f32(6), 0.5, 1, 0]!
	assert u.uv_rows[0] == [f32(2), 0, 5, 1]!
	assert u.uv_rows[1] == [f32(0), 3, 7, 1]!
	assert u.uv_rows[3][3] == 1
	assert u.normal_options == [f32(0.3), -1, 0, 0]!
	assert prepass_material_uniform(&m, false).uv_rows[3][3] == 0
	view := prepass_test_view()
	clip := view.clip_from_view * view.world_from_view.inverse()
	vertex := prepass_vertex_uniform(&AuxiliaryMesh{ world_from_local: math.affine3a_identity },
		&view, clip, math.affine3a_identity)!
	assert vertex.options[0] == 1
	assert vertex.clip_from_local == view.clip_from_view.to_cols_array()
	if _ := prepass_vertex_uniform(&AuxiliaryMesh{ world_from_local: math.Affine3A{} }, &view,
		clip, math.affine3a_identity) {
		assert false, 'singular mesh transform must fail'
	}
}

fn test_prepass_without_request_does_no_gpu_work() ! {
	mut st := &PrepassState{}
	mut ctx := render.RenderContext{}
	st.render_view(&render.ExtractedView{}, &render.ViewTargetInfo{ width: 32, height: 32 }, mut ctx)!
	assert st.views.len == 0
	assert st.sampler == none
	assert st.draws.all(it.len == 0)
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

// Motion vectors (T11h): the request variant, the targets (normals first,
// motion vectors after them), and last frame's transforms in the uniform.
fn test_motion_vector_prepass_variant_targets_and_previous_transforms() ! {
	assert PrepassRequest{ depth: true }.variant() == 0
	assert PrepassRequest{ normal: true }.variant() == 1
	assert PrepassRequest{ motion: true }.variant() == 2
	assert PrepassRequest{ normal: true, motion: true }.variant() == 3
	requests := {
		u64(1): PrepassRequest{ motion: true, layers: camera.RenderLayers.layer(0) }
	}
	assert prepass_mesh_requested(camera.RenderLayers.layer(0), false, true, requests)
	assert !prepass_mesh_requested(camera.RenderLayers.layer(0), false, false, requests)
	both := prepass_fragment_state(true, true)?
	assert both.targets.map(it.format) == [render.TextureFormat.rgba16_float, .rg16_float]
	only := prepass_fragment_state(false, true)?
	assert only.targets.map(it.format) == [render.TextureFormat.rg16_float]
	assert prepass_fragment_state(false, false) == none
	view := prepass_test_view()
	clip := view.clip_from_view * view.world_from_view.inverse()
	moved := math.affine3a_from_translation(math.Vec3{1, 0, 0})
	vertex := prepass_vertex_uniform(&AuxiliaryMesh{ world_from_local: moved }, &view, clip,
		math.affine3a_identity)!
	// Last frame the mesh was at the origin: previous_clip_from_local is the
	// view alone, while clip_from_local includes the move.
	assert vertex.previous_clip_from_local == clip.to_cols_array()
	assert vertex.clip_from_local != vertex.previous_clip_from_local
	assert vertex.previous_clip_from_world == clip.to_cols_array()
	assert vertex.unjittered_from_clip == math.mat4_identity.to_cols_array()
	assert sizeof(PrepassVertexUniform) == 480
}

// With temporal jitter (T11af) the geometry is rasterised jittered, while
// the motion vectors' clip positions are unjittered.
fn test_prepass_jitters_raster_but_not_motion_vectors() ! {
	base := prepass_test_view()
	view := render.ExtractedView{
		clip_from_view:  base.clip_from_view
		world_from_view: base.world_from_view
		viewport:        [0, 0, 64, 48]!
		temporal_jitter: math.Vec2{0.25, -0.375}
	}
	vertex := prepass_vertex_uniform(&AuxiliaryMesh{ world_from_local: math.affine3a_identity },
		&view, math.mat4_identity, math.affine3a_identity)!
	jittered := math.mat4_from_cols_array(vertex.clip_from_local)
	unjittered := view.clip_from_view * view.world_from_view.inverse()
	assert vertex.clip_from_local != unjittered.to_cols_array()
	back := math.mat4_from_cols_array(vertex.unjittered_from_clip) * jittered
	for i, v in back.to_cols_array() {
		assert f32_close(v, unjittered.to_cols_array()[i])
	}
}

fn f32_close(a f32, b f32) bool {
	d := a - b
	return d < 1e-4 && d > -1e-4
}

// The prepass and shadow programs compile with every deformation and output
// def together (T11f, T11h) on the storage dialects.
fn test_auxiliary_programs_compile_with_skinning_morphs_and_motion() {
	t := gen.table()
	base := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_UVS_A', true)]
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		mut prepass := base.clone()
		for name in ['NORMAL_PREPASS', 'VERTEX_TANGENTS', 'SKINNED', 'MORPH_TARGETS',
			'MOTION_VECTOR_PREPASS'] {
			prepass << shader.def_bool(name, true)
		}
		v := t.get('pbr::render::prepass', d, prepass) or { panic(err) }
		// Joints, weights and targets, and last frame's joints and weights.
		for slot in [15, 16, 17, 18, 19] {
			assert v.views.any(it.slot == slot && it.stage == .vertex), 'view ${slot} on ${d}'
		}
		mut motion_only := base.clone()
		motion_only << shader.def_bool('MOTION_VECTOR_PREPASS', true)
		_ = t.get('pbr::render::prepass', d, motion_only) or { panic(err) }
		mut shadow := base.clone()
		shadow << [shader.def_bool('SKINNED', true), shader.def_bool('MORPH_TARGETS', true)]
		s := t.get('pbr::render::shadow', d, shadow) or { panic(err) }
		assert s.views.any(it.slot == 17 && it.stage == .vertex)
	}
}
