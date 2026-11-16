// Phase 7 wireframe data/selection rules ported from the frozen source.
// Rendering stays in canonical MaterialPlugin, MeshMaterialState and phases.
module pbr

import encoding.hex
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.material
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.transform

pub struct Wireframe {}

pub struct NoWireframe {}

pub struct WireframeColor {
pub mut:
	color color.Color = color.color_white
}

pub struct WireframeConfig {
pub mut:
	global        bool
	default_color color.Color = color.color_white
}

// wireframe_enabled applies opt-out precedence over marker/global selection;
// a color override alone never selects a draw.
pub fn wireframe_enabled(mut world ecs.World, entity ecs.Entity) bool {
	no_id := world.register_component[NoWireframe]()
	if world.get_by_id(entity, no_id) != none {
		return false
	}
	id := world.register_component[Wireframe]()
	if world.get_by_id(entity, id) != none {
		return true
	}
	if config := world.get_resource[WireframeConfig]() {
		return config.global
	}
	return false
}

fn wireframe_color(mut world ecs.World, entity ecs.Entity) color.LinearRgba {
	id := world.register_component[WireframeColor]()
	if p := world.get_by_id(entity, id) {
		return unsafe { &WireframeColor(p) }.color.to_linear()
	}
	if config := world.get_resource[WireframeConfig]() {
		return config.default_color.to_linear()
	}
	return color.color_white.to_linear()
}

// Only the private expanded copy loses vertex tint. Source assets and their
// revisions remain untouched, including already-barycentric inputs.
fn prepare_wireframe(source &mesh.Mesh) !mesh.Mesh {
	mut prepared := if source.contains_attribute(mesh.attribute_barycentric.id) {
		source.clone_mesh()
	} else {
		source.with_barycentric_wireframe()!
	}
	prepared.remove_attribute(mesh.attribute_color.id)
	return prepared
}

struct WireframeMaterial {
	tint color.LinearRgba
}

fn prepare_wireframe_material(m &WireframeMaterial, mut _ render.RenderContext) !PreparedMaterial {
	t := m.tint
	if !math.Vec4{t.red, t.green, t.blue, t.alpha}.is_finite() {
		return error('wireframe: color must be finite')
	}
	data := [t.red, t.green, t.blue, t.alpha]!
	return PreparedMaterial{
		uniforms:          [material.UniformBlock{
			binding: shader.ub_material_first
			bytes:   unsafe { (&u8(&data)).vbytes(16).clone() }
		}]
		alpha_mode:        .blend
		raster_state:      MaterialRasterState{ cull_mode: none }
		vertex_attributes: [
			mesh.attribute_position.at_shader_location(0),
			mesh.attribute_barycentric.at_shader_location(1),
		]
	}
}

struct WireframeDraw {
	child ecs.Entity
}

// Weak ids avoid automatically retaining every cached asset through a resource.
// Live child components own meshes/materials through D11.
struct WireframeCache {
mut:
	meshes    map[string]asset.AssetId[mesh.Mesh]
	materials map[string]asset.AssetId[pbr.WireframeMaterial]
}

pub struct WireframePlugin {}

// build registers the canonical edge material, weak caches, source-fill filter
// and child synchronization without changing the original material components.
pub fn (p WireframePlugin) build(mut a app.App) {
	assert a.is_plugin_added[render.RenderPlugin](), 'WireframePlugin requires RenderPlugin'
	if !a.is_plugin_added[asset.AssetPlugin]() {
		a.add_plugins(asset.AssetPlugin{})
	}
	if !a.is_plugin_added[mesh.MeshPlugin]() {
		a.add_plugins(mesh.MeshPlugin{})
	}
	asset.init_asset[image.Image](mut a)
	a.add_plugins(MaterialPlugin[pbr.WireframeMaterial]{
		shader_module: 'pbr::render::wireframe'
		prepare:       prepare_wireframe_material
	})
	a.init_resource[WireframeConfig]()
	a.init_resource[WireframeCache]()
	mut world := a.world_mut()
	draw_id := world.register_component[WireframeDraw]()
	mut state := mesh_material_state()
	state.add_instance_filter(fn [draw_id] (main &ecs.World, core render.CorePipeline, inst RenderMeshInstance) MeshInstanceSelection {
		if core == .core_3d && main.get_by_id(inst.main_entity, draw_id) != none {
			return MeshInstanceSelection{ keep: false }
		}
		return MeshInstanceSelection{ keep: true, instance: inst }
	})
	a.add_systems(app.post_update, ecs.system(SyncWireframes{})
		.before(ecs.set(transform.TransformSystems.propagate))
		.before(ecs.set(camera.VisibilitySystems.calculate_bounds)))
}

struct SyncWireframes {
mut:
	world ecs.WorldAccess
}

fn (mut s SyncWireframes) run() ! {
	mut world := s.world.get_mut()
	mesh_id := world.register_component[mesh.Mesh3d]()
	draw_id := world.register_component[WireframeDraw]()
	edge_id := world.register_component[MeshMaterial3d[pbr.WireframeMaterial]]()
	mut cache_ref := world.resource_mut[WireframeCache]()
	mut cache := cache_ref.get_mut()
	mut mesh_ref := world.resource_mut[asset.Assets[mesh.Mesh]]()
	mut meshes := mesh_ref.get_mut()
	mut mat_ref := world.resource_mut[asset.Assets[pbr.WireframeMaterial]]()
	mut materials := mat_ref.get_mut()
	mut live := map[u64]bool{}
	mut live_meshes := map[string]bool{}
	mut live_materials := map[string]bool{}
	for entity in world.entities_with_id(mesh_id) {
		// The edge child is implementation data, never another source.
		if world.get_by_id(entity, edge_id) != none || !wireframe_enabled(mut world, entity) {
			continue
		}
		p := world.get_by_id(entity, mesh_id) or { continue }
		handle := unsafe { &mesh.Mesh3d(p) }.handle
		source := meshes.get(handle.id) or { continue }
		revision := meshes.revision(handle.id) or { continue }
		key := '${meshes.cache_key(handle.id)}:${revision}'
		mut mesh_handle := asset.Handle[mesh.Mesh]{cache.meshes[key] or { asset.AssetId[mesh.Mesh]{} }}
		if !meshes.contains(mesh_handle.id) {
			prepared := prepare_wireframe(source) or { continue }
			mesh_handle = meshes.add(prepared)
			cache.meshes[key] = mesh_handle.id
		}
		tint := wireframe_color(mut world, entity)
		values := [tint.red, tint.green, tint.blue, tint.alpha]!
		if !math.Vec4{tint.red, tint.green, tint.blue, tint.alpha}.is_finite() {
			continue
		}
		style := hex.encode(unsafe { (&u8(&values)).vbytes(16) })
		mut mat_handle := asset.Handle[pbr.WireframeMaterial]{cache.materials[style] or { asset.AssetId[pbr.WireframeMaterial]{} }}
		if !materials.contains(mat_handle.id) {
			mat_handle = materials.add(WireframeMaterial{tint})
			cache.materials[style] = mat_handle.id
		}
		mut child := ecs.Entity{}
		if previous := world.get_by_id(entity, draw_id) {
			child = unsafe { &WireframeDraw(previous) }.child
		} else {
			child = world.spawn(mesh.Mesh3d{mesh_handle})
			world.insert(child, ecs.ChildOf{ parent: entity })!
			// The unmodified source remains the physical shadow caster.
			world.insert(child, light.NotShadowCaster{})!
			world.insert(entity, WireframeDraw{child})!
		}
		world.insert(child, mesh.Mesh3d{mesh_handle})!
		world.insert(child, mesh_material3d[pbr.WireframeMaterial](mat_handle))!
		sync_wireframe_settings(mut world, entity, child)!
		live[entity.to_bits()] = true
		live_meshes[key] = true
		live_materials[style] = true
	}
	for entity in world.entities_with_id(draw_id) {
		if entity.to_bits() !in live {
			p := world.get_by_id(entity, draw_id) or { continue }
			world.despawn(unsafe { &WireframeDraw(p) }.child)
			world.remove[WireframeDraw](entity)!
		}
	}
	for key, _ in cache.meshes {
		if key !in live_meshes {
			cache.meshes.delete(key)
		}
	}
	for key, _ in cache.materials {
		if key !in live_materials {
			cache.materials.delete(key)
		}
	}
}

fn sync_wireframe_settings(mut world ecs.World, source ecs.Entity, child ecs.Entity) ! {
	layers_id := world.register_component[camera.RenderLayers]()
	if p := world.get_by_id(source, layers_id) {
		blocks := unsafe { &camera.RenderLayers(p) }.blocks.clone()
		world.insert(child, camera.RenderLayers{ blocks: blocks })!
	} else if world.get_by_id(child, layers_id) != none {
		world.remove[camera.RenderLayers](child)!
	}
	nfc_id := world.register_component[camera.NoFrustumCulling]()
	if world.get_by_id(source, nfc_id) != none {
		world.insert(child, camera.NoFrustumCulling{})!
	} else if world.get_by_id(child, nfc_id) != none {
		world.remove[camera.NoFrustumCulling](child)!
	}
	ncc_id := world.register_component[camera.NoCpuCulling]()
	if world.get_by_id(source, ncc_id) != none {
		world.insert(child, camera.NoCpuCulling{})!
	} else if world.get_by_id(child, ncc_id) != none {
		world.remove[camera.NoCpuCulling](child)!
	}
}
