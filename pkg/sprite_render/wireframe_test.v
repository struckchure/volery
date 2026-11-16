module sprite_render

import volery.pkg.ecs
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shape
import volery.pkg.transform

fn test_wireframe_selection_optout_wins_over_marker_and_global() {
	mut w := ecs.World.new()
	e := w.spawn(Wireframe2d{})
	assert wireframe2d_enabled(mut w, e)
	w.insert(e, NoWireframe2d{}) or { panic(err) }
	assert !wireframe2d_enabled(mut w, e)
	w.insert_resource(Wireframe2dConfig{ global: true })
	assert !wireframe2d_enabled(mut w, e)
	w.remove[NoWireframe2d](e) or { panic(err) }
	w.remove[Wireframe2d](e) or { panic(err) }
	assert wireframe2d_enabled(mut w, e)
}

fn test_wireframe_filter_suppresses_only_live_2d_source_draws() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(Wireframe2dPlugin{})
	mut w := a.world_mut()
	mut assets := w.resource_mut[asset.Assets[mesh.Mesh]]()
	h := assets.get_mut().add(mesh.rectangle(shape.Rectangle{}))
	e := w.spawn(mesh.Mesh2d{h})
	w.insert(e, Wireframe2d{}) or { panic(err) }
	a.update()
	state := pbr.mesh_material_state()
	assert state.instance_filters.len == 1
	filter := state.instance_filters[0]
	inst := pbr.RenderMeshInstance{
		main_entity:      e
		mesh_key:         'wireframe-source-mesh'
		transform:        math.affine3a_from_translation(math.Vec3{2, 3, 4})
		material_type:    7
		material_key:     'wireframe-source-material'
		receives_shadows: false
		material_slot:    9
		lightmap:         pbr.Lightmap{
			image:            asset.handle_from_uuid[image.Image]('wireframe-lightmap')
			uv_rect:          math.Vec4{0.1, 0.2, 0.8, 0.9}
			bicubic_sampling: false
		}
	}
	assert !filter(w, .core_2d, inst).keep, 'selected 2D source must be suppressed'
	preserved := filter(w, .core_3d, inst)
	assert preserved.keep, '2D wireframe filter must preserve the full 3D instance'
	assert_wireframe_instance_fields(preserved.instance, inst)
	unmapped := pbr.RenderMeshInstance{ ...inst, lightmap: none }
	preserved_unmapped := filter(w, .core_3d, unmapped)
	assert preserved_unmapped.keep
	assert_wireframe_instance_fields(preserved_unmapped.instance, unmapped)
	// The original typed mesh is untouched; removing the tag restores it.
	assert w.get[mesh.Mesh2d](e) or { panic('original mesh removed') }.handle == h
	w.remove[Wireframe2d](e) or { panic(err) }
	a.update()
	restored := filter(w, .core_2d, inst)
	assert restored.keep
	assert_wireframe_instance_fields(restored.instance, inst)
	restored_unmapped := filter(w, .core_2d, unmapped)
	assert restored_unmapped.keep
	assert_wireframe_instance_fields(restored_unmapped.instance, unmapped)
}

// Avoid pinned V's recursive equality bug for structs containing option fields.
fn assert_wireframe_instance_fields(actual pbr.RenderMeshInstance, expected pbr.RenderMeshInstance) {
	assert actual.main_entity == expected.main_entity
	assert actual.mesh_key == expected.mesh_key
	assert actual.transform == expected.transform
	assert actual.material_type == expected.material_type
	assert actual.material_key == expected.material_key
	assert actual.receives_shadows == expected.receives_shadows
	assert actual.material_slot == expected.material_slot
	if expected_map := expected.lightmap {
		if actual_map := actual.lightmap {
			assert actual_map.image.id == expected_map.image.id
			assert actual_map.uv_rect == expected_map.uv_rect
			assert actual_map.bicubic_sampling == expected_map.bicubic_sampling
		} else {
			assert false, 'filter dropped the lightmap'
		}
	} else {
		if _ := actual.lightmap {
			assert false, 'filter introduced a lightmap'
		}
	}
}
