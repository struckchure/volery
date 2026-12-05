module pbr

import volery.shaders.gen
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.render
import volery.pkg.shader

// T11ai: Bevy's `MeshInputUniform` layout and the shader's.
fn test_mesh_input_uniform_layout() {
	assert sizeof(MeshInputUniform) == mesh_input_uniform_size
	assert sizeof(render.PreprocessWorkItem) == 8
	assert __offsetof(MeshInputUniform, lightmap_uv_rect) == 48
	assert __offsetof(MeshInputUniform, tag) == 88
	assert __offsetof(MeshInputUniform, visibility_range) == 100
}

// The input carries what the CPU path's `MeshUniform` gets, without the
// inverse transpose the shader computes.
fn test_mesh_input_matches_cpu_uniform() {
	transform := math.Affine3A{
		matrix3:     math.mat3a_from_cols(math.vec3a(2, 0, 0), math.vec3a(0, 0, 1), math.vec3a(0, -3,
			0))
		translation: math.vec3a(1, 2, 3)
	}
	inst := RenderMeshInstance{
		main_entity:                 ecs.Entity.from_bits(7)
		transform:                   transform
		receives_shadows:            false
		transmitted_shadow_receiver: true
		skin_index:                  4
		morph_index:                 9
		tag:                         42
		material_slot:               3
		visibility_range:            camera.VisibilityRange{
			end_margin: camera.DistanceRange{3, 4}
			use_aabb:   true
		}
	}
	input := MeshInputUniform.from_instance(&inst)
	mut cpu := MeshUniform.new(transform, transform, 3)
	cpu.flags &= ~mesh_flags_shadow_receiver_bit
	cpu.flags |= mesh_flags_transmitted_shadow_receiver_bit
	cpu.set_visibility_range(inst.visibility_range or { panic('no range') })
	assert input.world_from_local == cpu.world_from_local
	assert input.flags == cpu.flags
	assert input.visibility_range == cpu.visibility_range
	assert input.current_skin_index == 4 && input.morph_descriptor_index == 9
	assert input.tag == 42 && input.material_and_lightmap_bind_group_slot == 3
	assert input.previous_input_index == 0xffff_ffff
}

// One input per entity and core, one work item per instance slot.
fn test_preprocess_work_items() {
	mut p := MeshPreprocessState{}
	mut buf := render.GpuArrayBuffer.with_path(mesh_uniform_size, .storage, 'test')
	a := RenderMeshInstance{
		main_entity: ecs.Entity.from_bits(1)
	}
	b := RenderMeshInstance{
		main_entity: ecs.Entity.from_bits(2)
	}
	p.add_work_item(.core_3d, &a, 0)
	p.add_work_item(.core_3d, &b, 1)
	p.add_work_item(.core_3d, &a, 2) // a second view
	p.add_work_item(.core_2d, &a, 3)
	assert p.inputs.len == 3
	assert p.work_items.map(it.input_index) == [u32(0), 1, 0, 2]
	assert p.work_items.map(it.output_index) == [u32(0), 1, 2, 3]
	// A GPU-built buffer counts slots without CPU data.
	buf.gpu_built = true
	idx := buf.push(voidptr(&a))
	assert idx.index == 0 && buf.len() == 1
	buf.write()!
}

// The preprocessing program compiles on every dialect with compute; GL
// 4.1 keeps the CPU path.
fn test_mesh_preprocess_compiles() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		v := t.get('pbr::render::mesh_preprocess', d, []) or { panic('${d}: ${err}') }
		for slot in [mesh_preprocess_input_view, mesh_preprocess_work_items_view,
			mesh_preprocess_output_view] {
			assert v.views.any(it.slot == slot), '${d} view ${slot}'
		}
		assert v.uniform_blocks.any(it.slot == 0 && it.size == 16), '${d}'
	}
}
