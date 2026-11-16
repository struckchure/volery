module pbr

import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.transform

// AuxiliaryMesh is the shared shadow/prepass CPU snapshot, NOT GPU geometry.
// All Mesh3d entities are considered independently of the main camera frustum.
// NotShadowCaster is selection metadata so prepasses can reuse the same list.
pub struct AuxiliaryMesh {
pub:
	entity           ecs.Entity
	mesh_key         string
	world_from_local math.Affine3A
	layers           camera.RenderLayers
	material         StandardMaterial
	casts_shadows    bool = true
}

pub struct AuxiliaryMeshIds {
	mesh       ecs.ComponentId
	material   ecs.ComponentId
	assets     ecs.ComponentId
	transform  ecs.ComponentId
	layers     ecs.ComponentId
	inherited  ecs.ComponentId
	visibility ecs.ComponentId
	not_caster ecs.ComponentId
}

// register_auxiliary_mesh_ids registers the main-world component/resource IDs
// during plugin build, keeping frame extraction a strictly read-only operation.
pub fn register_auxiliary_mesh_ids(mut world ecs.World) AuxiliaryMeshIds {
	return AuxiliaryMeshIds{
		mesh:       world.register_component[mesh.Mesh3d]()
		material:   world.register_component[pbr.MeshMaterial3d[pbr.StandardMaterial]]()
		assets:     world.register_component[asset.Assets[pbr.StandardMaterial]]()
		transform:  world.register_component[transform.GlobalTransform]()
		layers:     world.register_component[camera.RenderLayers]()
		inherited:  world.register_component[camera.InheritedVisibility]()
		visibility: world.register_component[camera.Visibility]()
		not_caster: world.register_component[light.NotShadowCaster]()
	}
}

// snapshot_auxiliary_meshes never reads VisibleEntities or ViewVisibility.
// Mesh and image uploads are always obtained from canonical RenderAssets later.
pub fn snapshot_auxiliary_meshes(world &ecs.World, ids AuxiliaryMeshIds) []AuxiliaryMesh {
	mut out := []AuxiliaryMesh{}
	assets_ptr := world.resource_ptr_by_id(ids.assets) or { return out }
	materials := unsafe { &asset.Assets[pbr.StandardMaterial](assets_ptr) }
	for entity in world.entities_with_id(ids.mesh) {
		if p := world.get_by_id(entity, ids.inherited) {
			if !unsafe { &camera.InheritedVisibility(p) }.get() {
				continue
			}
		}
		if p := world.get_by_id(entity, ids.visibility) {
			if unsafe { *&camera.Visibility(p) } == .hidden {
				continue
			}
		}
		mp := world.get_by_id(entity, ids.material) or { continue }
		material := materials.get(unsafe { &pbr.MeshMaterial3d[pbr.StandardMaterial](mp) }.handle.id) or { continue }
		mesh_ptr := world.get_by_id(entity, ids.mesh) or { continue }
		mut gt := transform.GlobalTransform{}
		if p := world.get_by_id(entity, ids.transform) {
			gt = unsafe { *&transform.GlobalTransform(p) }
		}
		mut layers := camera.RenderLayers{}
		if p := world.get_by_id(entity, ids.layers) {
			layers = unsafe { *&camera.RenderLayers(p) }
		}
		casts := if _ := world.get_by_id(entity, ids.not_caster) { false } else { true }
		out << AuxiliaryMesh{
			entity:           entity
			mesh_key:         render.asset_key(unsafe { &mesh.Mesh3d(mesh_ptr) }.handle.id)
			world_from_local: gt.affine
			layers:           layers
			material:         *material
			casts_shadows:    casts
		}
	}
	return out
}

struct ShadowExtractIds {
	physical        PhysicalLightingIds
	auxiliary       AuxiliaryMeshIds
	cascades        ecs.ComponentId
	directional_map ecs.ComponentId
	point_map       ecs.ComponentId
	filter          ecs.ComponentId
}

fn register_shadow_ids(mut world ecs.World) ShadowExtractIds {
	return ShadowExtractIds{
		physical:        register_physical_lighting_ids(mut world)
		auxiliary:       register_auxiliary_mesh_ids(mut world)
		cascades:        world.register_component[light.CascadeShadowConfig]()
		directional_map: world.register_component[light.DirectionalLightShadowMap]()
		point_map:       world.register_component[light.PointLightShadowMap]()
		filter:          world.register_component[light.ShadowFilteringMethod]()
	}
}

// Requests are keyed by identities from the exact physical snapshot. No second
// light visibility/frustum/layer policy or implicit entity iteration ordering.
fn snapshot_shadow_requests(world &ecs.World, ids ShadowExtractIds, view ecs.Entity, lights []PhysicalLight) ![]ShadowRequest {
	mut filter := light.ShadowFilteringMethod.gaussian
	if p := world.get_by_id(view, ids.filter) {
		filter = unsafe { *&light.ShadowFilteringMethod(p) }
	}
	mut dir_size := light.DirectionalLightShadowMap{}.size
	mut local_size := light.PointLightShadowMap{}.size
	if p := world.resource_ptr_by_id(ids.directional_map) {
		dir_size = unsafe { &light.DirectionalLightShadowMap(p) }.size
	}
	if p := world.resource_ptr_by_id(ids.point_map) {
		local_size = unsafe { &light.PointLightShadowMap(p) }.size
	}
	mut out := []ShadowRequest{}
	for index, physical in lights {
		entity := physical.entity
		mut layers := camera.RenderLayers{}
		if p := world.get_by_id(entity, ids.physical.layers) {
			layers = unsafe { *&camera.RenderLayers(p) }
		}
		if physical.kind == .directional {
			p := world.get_by_id(entity, ids.physical.directional) or { continue }
			l := unsafe { &light.DirectionalLight(p) }
			if !l.shadow_maps_enabled { continue }
			mut cascades := light.CascadeShadowConfig{}
			if cp := world.get_by_id(entity, ids.cascades) {
				cascades = unsafe { *&light.CascadeShadowConfig(cp) }
			}
			out << ShadowRequest{
				light_index: index
				direction:   physical.direction.neg()
				depth_bias:  l.shadow_depth_bias
				normal_bias: l.shadow_normal_bias
				map_size:    dir_size
				cascades:    cascades
				filter:      filter
				layers:      layers
			}
		} else if physical.kind == .point {
			p := world.get_by_id(entity, ids.physical.point) or { continue }
			l := unsafe { &light.PointLight(p) }
			if !l.shadow_maps_enabled { continue }
			out << ShadowRequest{
				light_index: index
				kind:        1
				position:    physical.position
				near:        l.shadow_map_near_z
				range:       l.range
				depth_bias:  l.shadow_depth_bias
				normal_bias: l.shadow_normal_bias
				map_size:    local_size
				filter:      filter
				layers:      layers
			}
		} else {
			p := world.get_by_id(entity, ids.physical.spot) or { continue }
			l := unsafe { &light.SpotLight(p) }
			if !l.shadow_maps_enabled { continue }
			out << ShadowRequest{
				light_index: index
				kind:        2
				position:    physical.position
				direction:   physical.direction
				near:        l.shadow_map_near_z
				range:       l.range
				outer_angle: l.outer_angle
				depth_bias:  l.shadow_depth_bias
				normal_bias: l.shadow_normal_bias
				map_size:    local_size
				filter:      filter
				layers:      layers
			}
		}
	}
	return out
}
