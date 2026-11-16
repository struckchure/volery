module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shape
import volery.pkg.transform

fn test_wireframe_selection_preserves_optout_and_color_precedence() {
	mut world := ecs.World.new()
	entity := world.spawn(WireframeColor{ color: color.linear_rgb(1, 0, 0) })
	assert !wireframe_enabled(mut world, entity), 'color does not select a draw'
	world.insert_resource(WireframeConfig{ global: true, default_color: color.linear_rgb(0, 1, 0) })
	assert wireframe_enabled(mut world, entity)
	assert wireframe_color(mut world, entity) == color.LinearRgba{1, 0, 0, 1}
	world.insert(entity, Wireframe{}) or { panic(err) }
	world.insert(entity, NoWireframe{}) or { panic(err) }
	assert !wireframe_enabled(mut world, entity)
	world.remove[NoWireframe](entity) or { panic(err) }
	world.remove[WireframeColor](entity) or { panic(err) }
	assert wireframe_color(mut world, entity) == color.LinearRgba{0, 1, 0, 1}
}

fn test_wireframe_prepares_private_barycentric_copy_and_canonical_raster_state() {
	mut source := mesh.rectangle(shape.Rectangle{})
	source.insert_attribute(mesh.attribute_color, mesh.float32x4([][4]f32{len: 4, init: [
		f32(1),
		0,
		0,
		1,
	]!}))
	before := source.clone_mesh()
	expanded := prepare_wireframe(&source) or { panic(err) }
	assert expanded.count_vertices() == 6
	assert expanded.contains_attribute(mesh.attribute_barycentric.id)
	assert !expanded.contains_attribute(mesh.attribute_color.id)
	assert source == before
	second := prepare_wireframe(&expanded) or { panic(err) }
	assert second == expanded, 'already-expanded geometry is not expanded again'
	mut ctx := render.RenderContext{}
	pm := prepare_wireframe_material(&WireframeMaterial{color.LinearRgba{0.2, 0.4, 0.8, 0.5}}, mut ctx) or { panic(err) }
	assert pm.alpha_mode == .blend
	assert pm.uniforms.len == 1
	assert pm.uniforms[0].binding == 3
	assert pm.uniforms[0].bytes.len == 16
	assert pm.vertex_attributes.len == 2
	assert pm.vertex_attributes[1] == mesh.attribute_barycentric.at_shader_location(1)
	raster := pm.raster_state or { panic('wireframe must be two-sided') }
	assert raster.cull_mode == none
	assert pm.image_bindings.len == 0
}

struct WireframeTestMaterial {
	value f32
}

fn test_wireframe_cache_and_filter_preserve_original_typed_material() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(MaterialPlugin[WireframeTestMaterial]{})
	a.add_plugins(WireframePlugin{})
	mut world := a.world_mut()
	mut mesh_assets := world.resource_mut[asset.Assets[mesh.Mesh]]()
	h := mesh_assets.get_mut().add(mesh.rectangle(shape.Rectangle{}))
	mut material_assets := world.resource_mut[asset.Assets[WireframeTestMaterial]]()
	mat := material_assets.get_mut().add(WireframeTestMaterial{1})
	mut entities := []ecs.Entity{}
	for _ in 0 .. 2 {
		e := world.spawn(mesh.Mesh3d{h})
		world.insert(e, MeshMaterial3d[WireframeTestMaterial]{mat}) or { panic(err) }
		world.insert(e, Wireframe{}) or { panic(err) }
		world.insert(e, camera.RenderLayers.layer(3)) or { panic(err) }
		world.insert(e, camera.NoFrustumCulling{}) or { panic(err) }
		world.insert(e, transform.Transform{ translation: math.Vec3{2, 3, 4} }) or { panic(err) }
		entities << e
	}
	a.update()
	cache := world.get_resource[WireframeCache]() or { panic('cache missing') }
	assert cache.meshes.len == 1
	assert cache.materials.len == 1
	state := mesh_material_state()
	filter := state.instance_filters[0]
	for e in entities {
		assert world.get[MeshMaterial3d[WireframeTestMaterial]](e) or { panic('original material removed') }.handle == mat
		assert world.get[mesh.Mesh3d](e) or { panic('source mesh removed') }.handle == h
		draw := world.get[WireframeDraw](e) or { panic('edge draw missing') }
		assert world.get[light.NotShadowCaster](e) == none
		assert world.get[light.NotShadowCaster](draw.child) != none
		assert world.get[camera.NoFrustumCulling](draw.child) != none
		layers := world.get[camera.RenderLayers](draw.child) or { panic('layers missing') }
		assert layers.intersects(camera.RenderLayers.layer(3))
		parent_gt := world.get[transform.GlobalTransform](e) or { panic('source transform missing') }
		child_gt := world.get[transform.GlobalTransform](draw.child) or { panic('edge transform missing') }
		assert parent_gt.affine == child_gt.affine
		inst := RenderMeshInstance{
			main_entity:      e
			mesh_key:         'wireframe-source-mesh'
			transform:        math.affine3a_from_translation(math.Vec3{2, 3, 4})
			material_type:    7
			material_key:     'wireframe-source-material'
			receives_shadows: false
			material_slot:    9
			lightmap:         Lightmap{
				image:            asset.handle_from_uuid[image.Image]('wireframe-lightmap')
				uv_rect:          math.Vec4{0.1, 0.2, 0.8, 0.9}
				bicubic_sampling: false
			}
		}
		assert !filter(world, .core_3d, inst).keep, 'selected 3D source must be suppressed'
		preserved := filter(world, .core_2d, inst)
		assert preserved.keep
		assert_wireframe_instance_fields(preserved.instance, inst)
		unmapped := RenderMeshInstance{ ...inst, lightmap: none }
		preserved_unmapped := filter(world, .core_2d, unmapped)
		assert preserved_unmapped.keep
		assert_wireframe_instance_fields(preserved_unmapped.instance, unmapped)
	}
	// Explicit removal repairs the weak cache without reviving a stale id.
	draw := world.get[WireframeDraw](entities[0]) or { panic('edge draw missing') }
	edge_child := draw.child
	old_edge := world.get[mesh.Mesh3d](edge_child) or { panic('edge mesh missing') }.handle
	mesh_assets.get_mut().remove(old_edge.id)
	a.update()
	repaired := world.get[mesh.Mesh3d](edge_child) or { panic('edge mesh missing') }.handle
	assert repaired != old_edge
	for e in entities {
		world.remove[Wireframe](e) or { panic(err) }
	}
	a.update()
	assert cache.meshes.len == 0
	assert cache.materials.len == 0
	for e in entities {
		assert world.get[WireframeDraw](e) == none
		inst := RenderMeshInstance{ main_entity: e }
		restored := filter(world, .core_3d, inst)
		assert restored.keep
		assert_wireframe_instance_fields(restored.instance, inst)
		mapped := RenderMeshInstance{
			...inst
			lightmap: Lightmap{
				image:            asset.handle_from_uuid[image.Image]('restored-wireframe-lightmap')
				uv_rect:          math.Vec4{0.2, 0.3, 0.7, 0.8}
				bicubic_sampling: false
			}
		}
		restored_mapped := filter(world, .core_3d, mapped)
		assert restored_mapped.keep
		assert_wireframe_instance_fields(restored_mapped.instance, mapped)
		assert world.get[MeshMaterial3d[WireframeTestMaterial]](e) != none
	}
}

// Compare all fields without recursive equality on optional Lightmap metadata.
fn assert_wireframe_instance_fields(actual RenderMeshInstance, expected RenderMeshInstance) {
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
