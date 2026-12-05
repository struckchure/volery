// Extraction helpers only: no plugin, source callback, schedule or GPU state.
@[has_globals]
module pbr

import math as stdmath
import sync
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.light
import volery.pkg.math
import volery.pkg.transform

// PhysicalLightingIds are registered in the main world during plugin build.
// Extraction only reads the main world; it must not lazily register types.
pub struct PhysicalLightingIds {
pub:
	ambient          ecs.ComponentId
	global_ambient   ecs.ComponentId
	layers           ecs.ComponentId
	inherited        ecs.ComponentId
	visibility       ecs.ComponentId
	global_transform ecs.ComponentId
	directional      ecs.ComponentId
	point            ecs.ComponentId
	spot             ecs.ComponentId
	rect             ecs.ComponentId
	point_texture    ecs.ComponentId
	spot_texture     ecs.ComponentId
	dir_texture      ecs.ComponentId
	projection       ecs.ComponentId
	contact_shadows  ecs.ComponentId
	// Reflection probes (T11s).
	light_probe       ecs.ComponentId
	environment_light ecs.ComponentId
	parallax          ecs.ComponentId
	irradiance_volume ecs.ComponentId
	generated_light   ecs.ComponentId
	// Volumetric fog (T11w).
	volumetric_light ecs.ComponentId
	// Clustered decals (T11v).
	clustered_decal ecs.ComponentId
	// Atmosphere (T11x).
	atmosphere          ecs.ComponentId
	atmosphere_settings ecs.ComponentId
	sun_disk            ecs.ComponentId
}

// register_physical_lighting_ids resolves all main-world IDs before extraction.
pub fn register_physical_lighting_ids(mut world ecs.World) PhysicalLightingIds {
	return PhysicalLightingIds{
		ambient:             world.register_component[light.AmbientLight]()
		global_ambient:      world.register_component[light.GlobalAmbientLight]()
		layers:              world.register_component[camera.RenderLayers]()
		inherited:           world.register_component[camera.InheritedVisibility]()
		visibility:          world.register_component[camera.Visibility]()
		global_transform:    world.register_component[transform.GlobalTransform]()
		directional:         world.register_component[light.DirectionalLight]()
		point:               world.register_component[light.PointLight]()
		spot:                world.register_component[light.SpotLight]()
		rect:                world.register_component[light.RectLight]()
		point_texture:       world.register_component[light.PointLightTexture]()
		spot_texture:        world.register_component[light.SpotLightTexture]()
		dir_texture:         world.register_component[light.DirectionalLightTexture]()
		projection:          world.register_component[camera.Projection]()
		contact_shadows:     world.register_component[ContactShadows]()
		light_probe:         world.register_component[light.LightProbe]()
		environment_light:   world.register_component[environment.EnvironmentMapLight]()
		parallax:            world.register_component[light.ParallaxCorrection]()
		irradiance_volume:   world.register_component[light.IrradianceVolume]()
		generated_light:     world.register_component[environment.GeneratedEnvironmentMapLight]()
		volumetric_light:    world.register_component[light.VolumetricLight]()
		atmosphere:          world.register_component[light.Atmosphere]()
		atmosphere_settings: world.register_component[AtmosphereSettings]()
		sun_disk:            world.register_component[light.SunDisk]()
		clustered_decal:     world.register_component[light.ClusteredDecal]()
	}
}

// extract_physical_lighting snapshots the actual ECS for one canonical view.
// projection MUST match the extracted clip matrix (updated aspect/ortho area),
// not a fresh default projection. No second camera exposure extraction occurs.
pub fn extract_physical_lighting(mut world ecs.World, view_entity ecs.Entity, projection camera.Projection, world_from_view math.Mat4) !PhysicalLighting {
	ids := register_physical_lighting_ids(mut world)
	return snapshot_physical_lighting(&world, ids, view_entity, projection, world_from_view)
}

// snapshot_physical_lighting is the read-only canonical extraction edge.
pub fn snapshot_physical_lighting(world &ecs.World, ids PhysicalLightingIds, view_entity ecs.Entity, projection camera.Projection, world_from_view math.Mat4) !PhysicalLighting {
	mut ambient := light.GlobalAmbientLight{}
	if value := world.resource_ptr_by_id(ids.global_ambient) {
		ambient = unsafe { *&light.GlobalAmbientLight(value) }
	}
	if value := world.get_by_id(view_entity, ids.ambient) {
		a := unsafe { &light.AmbientLight(value) }
		ambient = light.GlobalAmbientLight{
			color:                      a.color
			brightness:                 a.brightness
			affects_lightmapped_meshes: a.affects_lightmapped_meshes
		}
	}
	ac := ambient.color.to_linear()
	ambient_rgb := math.Vec3{ac.red, ac.green, ac.blue}.mul_scalar(ambient.brightness)
	if !ambient_rgb.is_finite() || ambient_rgb.min_element() < 0 {
		return error('pbr: ambient luminance must be finite and nonnegative')
	}
	mut view_layers := camera.RenderLayers{}
	if value := world.get_by_id(view_entity, ids.layers) {
		view_layers = unsafe { *&camera.RenderLayers(value) }
	}
	pose := transform.GlobalTransform{
		affine: math.affine3a_from_mat4(world_from_view)
	}
	frustum := projection.compute_frustum(&pose)
	mut lights := []PhysicalLight{}
	mut textures := []LightTextureRecord{}
	for kind, id in [ids.directional, ids.point, ids.spot, ids.rect] {
		for entity in world.entities_with_id(id) {
			if value := world.get_by_id(entity, ids.inherited) {
				inherited := unsafe { &camera.InheritedVisibility(value) }
				if !inherited.get() {
					continue
				}
			}
			if value := world.get_by_id(entity, ids.visibility) {
				if unsafe { *&camera.Visibility(value) } == .hidden {
					continue
				}
			}
			mut layers := camera.RenderLayers{}
			if value := world.get_by_id(entity, ids.layers) {
				layers = unsafe { *&camera.RenderLayers(value) }
			}
			if !view_layers.intersects(&layers) {
				continue
			}
			mut gt := transform.GlobalTransform{}
			if value := world.get_by_id(entity, ids.global_transform) {
				gt = unsafe { *&transform.GlobalTransform(value) }
			}
			position := gt.affine.translation.to_vec3()
			direction := gt.affine.transform_vector3(math.Vec3{0, 0, -1}).normalize()
			value := world.get_by_id(entity, id) or { continue }
			mut extracted := PhysicalLight{}
			if kind == 0 {
				l := unsafe { &light.DirectionalLight(value) }
				c := l.color.to_linear()
				mut sun := light.sun_disk_earth
				if sd := world.get_by_id(entity, ids.sun_disk) {
					sun = unsafe { *&light.SunDisk(sd) }
				}
				extracted = PhysicalLight{
					direction:       direction.neg()
					radiance:        math.Vec3{c.red, c.green, c.blue}.mul_scalar(l.illuminance)
					contact_shadows: l.contact_shadows_enabled
					sun_disk:        sun
				}
			} else if kind == 1 {
				l := unsafe { &light.PointLight(value) }
				bounds := l.cluster_bounds(gt.affine.translation)!
				if l.range == 0 || !frustum.intersects_sphere(&bounds, true) {
					continue
				}
				c := l.color.to_linear()
				extracted = PhysicalLight{
					kind:                  .point
					position:              position
					radiance:              math.Vec3{c.red, c.green, c.blue}.mul_scalar(l.luminous_intensity()!)
					inverse_range_squared: 1 / (l.range * l.range)
					radius:                l.radius
					contact_shadows:       l.contact_shadows_enabled
				}
			} else if kind == 3 {
				// Bevy's `extract_lights` for `RectLight`: the transform's
				// scale stretches the rectangle, and the flux spreads over it.
				l := unsafe { &light.RectLight(value) }
				right_axis := gt.affine.transform_vector3(math.Vec3{1, 0, 0})
				up_axis := gt.affine.transform_vector3(math.Vec3{0, 1, 0})
				width := l.width * right_axis.length()
				height := l.height * up_axis.length()
				bounds := l.cluster_bounds(gt.affine.translation)!
				if l.range == 0 || !frustum.intersects_sphere(&bounds, true) {
					continue
				}
				c := l.color.to_linear()
				extracted = PhysicalLight{
					kind:                  .rect
					position:              position
					direction:             right_axis.normalize()
					up:                    up_axis.normalize()
					radiance:              math.Vec3{c.red, c.green, c.blue}.mul_scalar(l.intensity / f32(f64(width) * height * stdmath.pi))
					inverse_range_squared: 1 / (l.range * l.range)
					width:                 width
					height:                height
				}
			} else {
				l := unsafe { &light.SpotLight(value) }
				bounds := l.cluster_bounds(gt.affine.translation)!
				if l.range == 0 || !frustum.intersects_sphere(&bounds, true) {
					continue
				}
				c := l.color.to_linear()
				cone := l.cone()!
				extracted = PhysicalLight{
					kind:                  .spot
					position:              position
					direction:             direction
					radiance:              math.Vec3{c.red, c.green, c.blue}.mul_scalar(l.luminous_intensity()!)
					inverse_range_squared: 1 / (l.range * l.range)
					spot_scale:            cone.scale
					spot_offset:           cone.offset
					radius:                l.radius
					contact_shadows:       l.contact_shadows_enabled
				}
			}
			validate_physical_light(extracted)!
			mut texture := -1
			if record := light_texture_record(world, ids, entity, kind, gt, value) {
				texture = textures.len
				textures << record
			}
			mut volumetric := false
			if _ := world.get_by_id(entity, ids.volumetric_light) {
				volumetric = kind != 3
			}
			lights << PhysicalLight{
				...extracted
				entity:     entity
				texture:    texture
				volumetric: volumetric
			}
			if lights.len > 256 {
				return error('pbr: physical light table exceeds 256 lights')
			}
		}
	}
	clusters := physical_clusters(projection, world_from_view.inverse(), lights,
		light.ClusterDimensions{})!
	mut contact_shadows := ?ContactShadows(none)
	if value := world.get_by_id(view_entity, ids.contact_shadows) {
		contact_shadows = unsafe { *&ContactShadows(value) }
	}
	return PhysicalLighting{
		contact_shadows:             contact_shadows
		ambient:                     ambient_rgb
		ambient_affects_lightmapped: ambient.affects_lightmapped_meshes
		lights:                      lights
		clusters:                    clusters
		textures:                    textures
		probes:                      snapshot_reflection_probes(world, ids, view_layers,
			pose.affine.translation.to_vec3())
		volumes:                     snapshot_irradiance_volumes(world, ids, view_layers,
			pose.affine.translation.to_vec3())
		decals:                      snapshot_clustered_decals(world, ids, view_layers,
			pose.affine.translation.to_vec3())
		atmosphere:                  snapshot_atmosphere(world, ids, view_entity, pose.affine.translation.to_vec3())
	}
}

// physical_clusters reuses the renderer-independent CPU cluster implementation.
pub fn physical_clusters(projection camera.Projection, view_from_world math.Mat4, lights []PhysicalLight, dimensions light.ClusterDimensions) !PhysicalClusters {
	if lights.len > 256 {
		return error('pbr: physical light table exceeds 256 lights')
	}
	grid := cached_cluster_grid(projection, dimensions)!
	mut spheres := []camera.Sphere{}
	mut ids := []int{}
	for i, l in lights {
		validate_physical_light(l)!
		if l.kind == .directional {
			continue
		}
		// cluster_bounds validates finite positive ranges during extraction;
		// this public helper also validates manually constructed snapshots.
		range := f32(1 / stdmath.sqrt(l.inverse_range_squared))
		spheres << camera.Sphere{view_from_world.transform_point3(l.position).to_vec3a(), range}
		ids << i
	}
	assignment := grid.assign_lights_flat(spheres)!
	perspective := projection.kind == .perspective
	return PhysicalClusters{
		dimensions:  dimensions
		near:        if perspective {
			projection.perspective.near
		} else {
			projection.orthographic.near
		}
		far:         if perspective {
			projection.perspective.far
		} else {
			projection.orthographic.far
		}
		perspective: perspective
		assignment:  assignment
		local_ids:   ids
	}
}

// The last cluster grid, by projection and dimensions: the grid's bounds
// depend only on them, so a camera that does not change its projection
// reuses one grid instead of building thousands of cell bounds each frame.
struct ClusterGridCache {
mut:
	valid      bool
	projection camera.Projection
	dimensions light.ClusterDimensions
	grid       light.ClusterGrid
}

__global cluster_grid_cache = ClusterGridCache{}
__global cluster_grid_cache_mutex = sync.new_mutex()

fn cached_cluster_grid(projection camera.Projection, dimensions light.ClusterDimensions) !light.ClusterGrid {
	cluster_grid_cache_mutex.lock()
	defer {
		cluster_grid_cache_mutex.unlock()
	}
	if cluster_grid_cache.valid && cluster_grid_cache.dimensions == dimensions
		&& cluster_grid_cache.projection == projection {
		return cluster_grid_cache.grid
	}
	grid := light.cluster_grid(projection, dimensions)!
	cluster_grid_cache = ClusterGridCache{
		valid:      true
		projection: projection
		dimensions: dimensions
		grid:       grid
	}
	return grid
}
