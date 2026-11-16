module pbr

import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.render
import volery.pkg.transform

fn test_mesh_material_domain_phases_and_uniform_lookup_are_separate() {
	mut st := &MeshMaterialState{
		opaque_id:         render.PhaseId(1)
		mask_id:           render.PhaseId(2)
		transparent_id:    render.PhaseId(3)
		opaque_2d_id:      render.PhaseId(4)
		mask_2d_id:        render.PhaseId(5)
		transparent_2d_id: render.PhaseId(6)
	}
	e := ecs.Entity.from_bits(7)
	st.store_instance(.core_3d, e.to_bits(), RenderMeshInstance{
		main_entity:   e
		mesh_key:      '3d'
		transform:     transform.from_xyz(1, 2, 3).compute_affine()
		material_slot: 2
	})
	st.store_instance(.core_2d, e.to_bits(), RenderMeshInstance{
		main_entity:   e
		mesh_key:      '2d'
		transform:     transform.from_xyz(4, 5, 6).compute_affine()
		material_slot: 9
	})
	assert st.phase_ids(.core_3d).opaque == render.PhaseId(1)
	assert st.phase_ids(.core_2d).opaque == render.PhaseId(4)
	assert st.phase_ids(.core_3d).mask == render.PhaseId(2)
	assert st.phase_ids(.core_2d).mask == render.PhaseId(5)
	assert st.phase_ids(.core_3d).transparent == render.PhaseId(3)
	assert st.phase_ids(.core_2d).transparent == render.PhaseId(6)
	mut bytes := []u8{len: mesh_uniform_size}
	assert st.write_binned_batch_data(e, 0, mut bytes)
	assert unsafe { *(&f32(&bytes[12])) } == 1
	assert unsafe { *(&u32(&bytes[152])) } == 2
	provider := MeshMaterialBatchData{st, .core_2d}
	assert provider.write_binned_batch_data(e, 0, mut bytes)
	assert unsafe { *(&f32(&bytes[12])) } == 4
	assert unsafe { *(&u32(&bytes[152])) } == 9
	assert (st.render_mesh_instance(e.to_bits()) or { panic('3D API') }).mesh_key == '3d'
}

fn test_2d_painter_order_and_full_entity_tie_do_not_change_3d_sort() {
	low := ecs.Entity.from_bits(u64(1) << 32 | 2)
	high := ecs.Entity.from_bits(u64(2) << 32 | 1)
	mut vd := ViewData{
		core:    .core_2d
		visible: [high, low]
	}
	vd.sort_visible()
	assert vd.visible == [low, high]
	mut phase := render.SortedRenderPhase{}
	for e in vd.visible {
		inst := RenderMeshInstance{ transform: transform.from_xyz(0, 0, -3).compute_affine() }
		phase.add_transient(render.PhaseItem{
			entity:      e
			main_entity: e
			sort_key:    vd.sort_key(&inst)
		})
	}
	phase.sort()
	assert phase.items[int(phase.order[0])].main_entity == low
	assert phase.items[int(phase.order[1])].main_entity == high
	front := RenderMeshInstance{ transform: transform.from_xyz(0, 0, 4).compute_affine() }
	back := RenderMeshInstance{ transform: transform.from_xyz(0, 0, -3).compute_affine() }
	assert vd.sort_key(&back) < vd.sort_key(&front)
	mut vd3 := ViewData{
		core:        .core_3d
		visible:     [high, low]
		rangefinder: render.ViewRangefinder3d.from_world_from_view(math.affine3a_identity)
	}
	vd3.sort_visible()
	assert vd3.visible == [high, low] // No 3D queue/input reordering.
	assert vd3.sort_key(&front) == u64(render.f32_sort_key(vd3.rangefinder.distance(front.transform.translation.to_vec3())))
}

fn test_shadow_receiver_marker_clears_only_receiver_uniform_flag() {
	mut st := &MeshMaterialState{}
	entity := ecs.Entity.from_bits(71)
	st.store_instance(.core_3d, entity.to_bits(), RenderMeshInstance{
		main_entity:      entity
		transform:        math.affine3a_identity
		receives_shadows: false
	})
	mut bytes := []u8{len: mesh_uniform_size}
	assert st.write_uniform_for(.core_3d, entity, mut bytes)
	uniform := unsafe { &MeshUniform(bytes.data) }
	assert uniform.flags & mesh_flags_shadow_receiver_bit == 0
	assert uniform.flags & mesh_flags_sign_determinant_model_3x3_bit != 0
}
