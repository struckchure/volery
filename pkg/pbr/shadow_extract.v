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
	// prepass is false for a material whose extension opts out of the
	// prepass (Bevy's `MaterialExtension::enable_prepass`).
	prepass bool = true
	// skin_index and morph_index point into the shadow state's joint and
	// weight buffers this frame (`no_index`: undeformed).
	skin_index  u32 = no_index
	morph_index u32 = no_index
	// visibility_range is the entity's `camera.VisibilityRange`, measured
	// from `range_position`.
	visibility_range ?camera.VisibilityRange
	range_position   math.Vec3A
}

// in_visibility_range reports whether the mesh has no visibility range or is
// in range of a camera at `view_position` (Bevy's shadow and prepass views
// draw only the entities in range of their camera).
pub fn (m &AuxiliaryMesh) in_visibility_range(view_position math.Vec3) bool {
	r := m.visibility_range or { return true }
	return r.is_visible_at_all((math.vec3a(view_position.x, view_position.y, view_position.z) - m.range_position).length())
}

// PrepassMaterialSource is one material type that shadows and prepasses draw
// (Bevy's shadow and prepass systems, generic over every `Material`). Its
// reader returns the StandardMaterial the auxiliary passes draw with: the
// material itself, or an `ExtendedMaterial`'s base, as Bevy's default prepass
// and shadow shaders for an extension do.
pub struct PrepassMaterialSource {
pub:
	name      string
	component ecs.ComponentId
	assets    ecs.ComponentId
	read      fn (assets voidptr, component voidptr) ?StandardMaterial @[required]
	prepass   bool = true
	shadows   bool = true
}

// register_prepass_material_source adds a material type to the shadow and
// prepass snapshot of `world`; a second registration of the same name is
// ignored. Sources belong to one main world (their component ids are that
// world's), so registering for another world starts a new list.
pub fn register_prepass_material_source(world &ecs.World, source PrepassMaterialSource) {
	if prepass_material_sources_world != voidptr(world) {
		prepass_material_sources.clear()
		prepass_material_sources_world = voidptr(world)
	}
	if prepass_material_sources.any(it.name == source.name) {
		return
	}
	prepass_material_sources << source
}

fn read_standard_material(assets voidptr, component voidptr) ?StandardMaterial {
	// Qualified inside module pbr: the pinned V's C names need it (as below).
	materials := unsafe { &asset.Assets[pbr.StandardMaterial](assets) }
	m := materials.get(unsafe { &pbr.MeshMaterial3d[pbr.StandardMaterial](component) }.handle.id)?
	return *m
}

fn register_standard_prepass_source(mut world ecs.World) {
	register_prepass_material_source(world, PrepassMaterialSource{
		name:      'StandardMaterial'
		component: world.register_component[pbr.MeshMaterial3d[pbr.StandardMaterial]]()
		assets:    world.register_component[asset.Assets[pbr.StandardMaterial]]()
		read:      read_standard_material
	})
}

pub struct AuxiliaryMeshIds {
	mesh       ecs.ComponentId
	transform  ecs.ComponentId
	layers     ecs.ComponentId
	inherited  ecs.ComponentId
	visibility ecs.ComponentId
	not_caster ecs.ComponentId
	range      ecs.ComponentId
	aabb       ecs.ComponentId
}

// register_auxiliary_mesh_ids registers the main-world component/resource IDs
// during plugin build, keeping frame extraction a strictly read-only operation.
pub fn register_auxiliary_mesh_ids(mut world ecs.World) AuxiliaryMeshIds {
	register_standard_prepass_source(mut world)
	return AuxiliaryMeshIds{
		mesh:       world.register_component[mesh.Mesh3d]()
		transform:  world.register_component[transform.GlobalTransform]()
		layers:     world.register_component[camera.RenderLayers]()
		inherited:  world.register_component[camera.InheritedVisibility]()
		visibility: world.register_component[camera.Visibility]()
		not_caster: world.register_component[light.NotShadowCaster]()
		range:      world.register_component[camera.VisibilityRange]()
		aabb:       world.register_component[camera.Aabb]()
	}
}

// snapshot_auxiliary_meshes never reads VisibleEntities or ViewVisibility.
// Mesh and image uploads are always obtained from canonical RenderAssets later.
pub fn snapshot_auxiliary_meshes(world &ecs.World, ids AuxiliaryMeshIds) []AuxiliaryMesh {
	mut out := []AuxiliaryMesh{}
	snapshot_auxiliary_meshes_into(world, ids, mut out)
	return out
}

// snapshot_auxiliary_meshes_into is `snapshot_auxiliary_meshes` into `out`,
// which is cleared first and keeps its capacity: the shadow state reuses one
// buffer every frame instead of growing a new one.
pub fn snapshot_auxiliary_meshes_into(world &ecs.World, ids AuxiliaryMeshIds, mut out []AuxiliaryMesh) {
	out.clear()
	if prepass_material_sources_world != voidptr(world) {
		return
	}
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
		mut found := false
		mut material := StandardMaterial{}
		mut source := PrepassMaterialSource{
			read: read_standard_material
		}
		for s in prepass_material_sources {
			mp := world.get_by_id(entity, s.component) or { continue }
			assets_ptr := world.resource_ptr_by_id(s.assets) or { continue }
			material = s.read(assets_ptr, mp) or { continue }
			source = s
			found = true
			break
		}
		if !found { continue }
		mesh_ptr := world.get_by_id(entity, ids.mesh) or { continue }
		mut gt := transform.GlobalTransform{}
		if p := world.get_by_id(entity, ids.transform) {
			gt = unsafe { *&transform.GlobalTransform(p) }
		}
		mut layers := camera.RenderLayers{}
		if p := world.get_by_id(entity, ids.layers) {
			layers = unsafe { *&camera.RenderLayers(p) }
		}
		casts := source.shadows && if _ := world.get_by_id(entity, ids.not_caster) {
			false
		} else {
			true
		}
		mut range := ?camera.VisibilityRange(none)
		mut range_position := gt.affine.translation
		if p := world.get_by_id(entity, ids.range) {
			r := unsafe { *&camera.VisibilityRange(p) }
			aabb := if ap := world.get_by_id(entity, ids.aabb) {
				?camera.Aabb(unsafe { *&camera.Aabb(ap) })
			} else {
				?camera.Aabb(none)
			}
			range = r
			range_position = r.position(&gt, aabb)
		}
		out << AuxiliaryMesh{
			entity:           entity
			mesh_key:         render.asset_key(unsafe { &mesh.Mesh3d(mesh_ptr) }.handle.id)
			world_from_local: gt.affine
			layers:           layers
			material:         material
			casts_shadows:    casts
			prepass:          source.prepass
			visibility_range: range
			range_position:   range_position
		}
	}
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
		if physical.kind == .rect {
			continue // rect lights cast no shadows (Bevy's)
		}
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
				soft_size:   l.soft_shadow_size or { 0 }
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
				soft_size:   if l.soft_shadows_enabled { l.radius } else { 0 }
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
				soft_size:   if l.soft_shadows_enabled { l.radius } else { 0 }
				map_size:    local_size
				filter:      filter
				layers:      layers
			}
		}
	}
	return out
}
