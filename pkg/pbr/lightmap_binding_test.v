module pbr

import volery.pkg.math
import volery.pkg.ecs
import volery.pkg.render

fn test_per_mesh_lightmap_settings_split_instanced_material_slots() {
	mut state := &MeshMaterialState{}
	prepared := PreparedMaterial{}
	first := ?Lightmap(Lightmap{})
	second := ?Lightmap(Lightmap{ uv_rect: math.Vec4{0.25, 0, 1, 1} })
	nearest := ?Lightmap(Lightmap{ bicubic_sampling: false })
	key := lightmap_binding_key(first)
	slot := state.material_slot(0, 'same material', key, prepared)
	assert state.material_slot(0, 'same material', key, prepared) == slot
	assert state.material_slot(0, 'same material', lightmap_binding_key(second), prepared) != slot
	assert state.material_slot(0, 'same material', lightmap_binding_key(nearest), prepared) != slot
	assert state.material_slot(0, 'same material', lightmap_binding_key(none), prepared) != slot
}

fn test_transparent_batch_compatibility_also_includes_lightmap_metadata() {
	mut state := &MeshMaterialState{}
	a := ecs.Entity.from_bits(81)
	b := ecs.Entity.from_bits(82)
	for entity in [a, b] {
		state.store_instance(.core_3d, entity.to_bits(), RenderMeshInstance{
			main_entity:  entity
			mesh_key:     'shared mesh'
			material_key: 'shared material'
			transform:    math.affine3a_identity
			lightmap:     if entity == a {
				Lightmap{}
			} else {
				Lightmap{ bicubic_sampling: false }
			}
		})
	}
	mut bytes := []u8{len: mesh_uniform_size}
	first := state.sorted_batch_data_for(.core_3d, &render.PhaseItem{ main_entity: a },
		mut bytes) or { panic('first instance missing') }
	second := state.sorted_batch_data_for(.core_3d, &render.PhaseItem{ main_entity: b },
		mut bytes) or { panic('second instance missing') }
	assert first != second
}
