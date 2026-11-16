module pbr

import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.transform

fn shadow_test_view() render.ExtractedView {
	return render.ExtractedView{
		clip_from_view:  math.mat4_perspective_infinite_reverse_rh(1, 1.5, 0.1)
		world_from_view: math.mat4_identity
	}
}

fn test_shadow_camera_slice_perspective_and_orthographic() ! {
	for projection in [
		math.mat4_perspective_infinite_reverse_rh(1, 1.5, 0.1),
		math.mat4_orthographic_rh(-3, 3, -2, 2, 100, 0.1),
	] {
		view := render.ExtractedView{
			clip_from_view:  projection
			world_from_view: math.mat4_identity
		}
		corners := shadow_slice_corners(&view, 1, 20)!
		assert corners.len == 8
		for i, corner in corners {
			expected := if i < 4 { f32(-1) } else { f32(-20) }
			assert math.Vec3{corner.x, corner.y, expected}.abs_diff_eq(corner, 0.0001)
			clip := projection.project_point3(corner)
			assert clip.x >= -1.0001 && clip.x <= 1.0001
			assert clip.y >= -1.0001 && clip.y <= 1.0001
		}
	}
	if _ := shadow_slice_corners(&render.ExtractedView{
		world_from_view: math.mat4_identity
	}, 1, 10) {
		assert false, 'singular clip matrix must fail'
	}
}

fn test_shadow_plan_combines_cascades_point_faces_and_spot_without_index_aliasing() ! {
	view := shadow_test_view()
	requests := [
		ShadowRequest{ light_index: 255, direction: math.Vec3{0, -1, 0} },
		ShadowRequest{ light_index: 2, kind: 1, position: math.Vec3{2, 3, 4}, map_size: 512 },
		ShadowRequest{ light_index: 17, kind: 2, direction: math.Vec3{0, 0, -1} },
	]
	plan := plan_shadows(&view, requests)!
	assert plan.size == 1024
	assert plan.count == 11
	assert plan.uniform.layers[255] == [f32(0), 4, 0, 0]!
	assert plan.uniform.layers[2] == [f32(4), 6, 1, 0]!
	assert plan.uniform.layers[17] == [f32(10), 1, 2, 0]!
	assert plan.uniform.layers[0] == [4]f32{}
	assert plan.directional == [true, true, true, true, false, false, false, false, false, false,
		false]
	points := light.point_shadow_matrices(requests[1].position, 0.1, 20)!
	for i in 0 .. 6 {
		assert plan.uniform.matrices[4 + i] == points[i]
		assert plan.uniform.meta[4 + i][2] > 0
	}
	for i in 0 .. 4 {
		assert plan.uniform.extra[i][0] == 0.2
		assert plan.uniform.meta[i][1] == 0.02
		assert plan.uniform.meta[i][2] > 0
		if i > 0 {
			assert plan.uniform.meta[i][0] > plan.uniform.meta[i - 1][0]
		}
	}
}

fn test_shadow_plan_rejects_budget_temporal_duplicate_and_invalid_bias() {
	view := shadow_test_view()
	for requests in [
		[]ShadowRequest{len: 6, init: ShadowRequest{ light_index: index, kind: 1 }},
		[ShadowRequest{ filter: .temporal }],
		[ShadowRequest{}, ShadowRequest{}],
		[ShadowRequest{ depth_bias: -1 }],
		[ShadowRequest{ map_size: 2049 }],
		[ShadowRequest{ light_index: 256 }],
	] {
		if _ := plan_shadows(&view, requests) {
			assert false
		}
	}
}

fn test_shadow_ubo_offsets_match_receiver_contract() {
	mut u := ShadowUniform{}
	assert u.bytes().len == 7184
	u.meta[0][0] = 11
	u.extra[0][0] = 12
	u.layers[255][0] = 13
	u.options[0] = 14
	bytes := u.bytes()
	assert unsafe { *(&f32(&bytes[2048])) } == 11
	assert unsafe { *(&f32(&bytes[2560])) } == 12
	assert unsafe { *(&f32(&bytes[3072 + 255 * 16])) } == 13
	assert unsafe { *(&f32(&bytes[7168])) } == 14
}

fn test_auxiliary_snapshot_keeps_offscreen_casters_and_prepass_noncasters() ! {
	mut world := ecs.World.new()
	ids := register_auxiliary_mesh_ids(mut world)
	mut materials := asset.Assets.new[StandardMaterial]()
	handle := materials.add(StandardMaterial{ alpha_mode: .mask })
	world.insert_resource(materials)
	offscreen := world.spawn(mesh.Mesh3d{})
	world.insert(offscreen, MeshMaterial3d[StandardMaterial]{handle})!
	world.insert(offscreen, transform.GlobalTransform{
		affine: transform.from_xyz(10000, 0, 0).compute_affine()
	})!
	world.insert(offscreen, camera.RenderLayers.layer(7))!
	noncaster := world.spawn(mesh.Mesh3d{})
	world.insert(noncaster, MeshMaterial3d[StandardMaterial]{handle})!
	world.insert(noncaster, light.NotShadowCaster{})!
	hidden := world.spawn(mesh.Mesh3d{})
	world.insert(hidden, MeshMaterial3d[StandardMaterial]{handle})!
	world.insert(hidden, camera.Visibility.hidden)!
	inherited_hidden := world.spawn(mesh.Mesh3d{})
	world.insert(inherited_hidden, MeshMaterial3d[StandardMaterial]{handle})!
	world.insert(inherited_hidden, camera.InheritedVisibility{ visible: false })!
	// Deliberately no camera, VisibleEntities or ViewVisibility exists.
	result := snapshot_auxiliary_meshes(world, ids)
	assert result.len == 2
	for item in result {
		assert item.material.alpha_mode == .mask
		if item.entity == offscreen {
			assert item.casts_shadows
			assert item.world_from_local.translation.x == 10000
			assert item.layers.iter() == [7]
		} else {
			assert item.entity == noncaster
			assert !item.casts_shadows
		}
	}
	world.despawn(offscreen)
	world.despawn(noncaster)
	assert snapshot_auxiliary_meshes(world, ids).len == 0
}

fn test_shadow_requests_follow_physical_identity_not_world_iteration_order() ! {
	mut world := ecs.World.new()
	ids := register_shadow_ids(mut world)
	view := world.spawn_empty()
	first := world.spawn(light.PointLight{ shadow_maps_enabled: true })
	second := world.spawn(light.PointLight{ shadow_maps_enabled: true, shadow_depth_bias: 0.3 })
	unshadowed := world.spawn(light.DirectionalLight{})
	physical := [
		PhysicalLight{ entity: second, kind: .point },
		PhysicalLight{ entity: unshadowed },
		PhysicalLight{ entity: first, kind: .point },
	]
	requests := snapshot_shadow_requests(world, ids, view, physical)!
	assert requests.len == 2
	assert requests[0].light_index == 0 && requests[0].depth_bias == 0.3
	assert requests[1].light_index == 2 && requests[1].depth_bias == 0.08
}

fn test_shadow_depth_descriptor_uses_canonical_mesh_layout_and_reverse_z() ! {
	gpu := render.GpuMesh{
		layout: mesh.MeshVertexBufferLayout{
			attribute_ids: [mesh.attribute_position.id, mesh.attribute_uv_1.id]
			layout:        mesh.VertexBufferLayout{
				array_stride: 32
				attributes:   [
					mesh.VertexAttribute{ format: .float32x3, offset: 0 },
					mesh.VertexAttribute{ format: .float32x2, offset: 24 },
				]
			}
		}
	}
	draw := AuxiliaryMesh{
		world_from_local: math.affine3a_identity
		material:         StandardMaterial{
			alpha_mode:         .mask
			base_color_texture: MaterialTexture{ channel: .uv1 }
		}
	}
	desc := shadow_pipeline_descriptor(&gpu, &draw)!
	assert desc.shader_module == 'pbr::render::shadow'
	assert desc.shader_defs == [shader.def_bool('VERTEX_UVS_B', true)]
	assert desc.fragment == none
	assert desc.vertex.buffers[0].array_stride == 32
	assert desc.vertex.buffers[0].attributes[1].offset == 24
	assert desc.vertex.buffers[0].attributes[1].shader_location == 1
	depth := desc.depth_stencil?
	assert depth.depth_compare == .greater_equal && depth.depth_write_enabled
	assert depth.format == .depth32_float
	invalid := AuxiliaryMesh{
		...draw
		material: StandardMaterial{ alpha_mode: .mask, base_color_texture: MaterialTexture{} }
	}
	if _ := shadow_pipeline_descriptor(&gpu, &invalid) {
		assert false
	}
}

fn test_shadow_alpha_uniform_preserves_channel_and_composed_uv_transform() {
	m := StandardMaterial{
		alpha_mode:         .mask
		alpha_cutoff:       0.25
		uv_transform:       math.affine2_from_cols_array([f32(2), 0, 0, 3, 5, 7]!)
		base_color_texture: MaterialTexture{
			channel:   .uv1
			transform: math.affine2_from_cols_array([f32(1), 0, 0, 1, 11, 13]!)
		}
	}
	alpha := shadow_alpha_uniform(&m)
	assert alpha.options == [f32(0.25), 1, 1, 1]!
	assert alpha.row0 == [f32(2), 0, 27, 0]!
	assert alpha.row1 == [f32(0), 3, 46, 0]!
	assert shadow_alpha_uniform(&StandardMaterial{ alpha_mode: .alpha_to_coverage }).options[2] == 1
	assert shadow_alpha_uniform(&StandardMaterial{ alpha_mode: .blend }).options[2] == 0
}
