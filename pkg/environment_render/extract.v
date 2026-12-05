// Read-only camera component extraction. No GPU work in the main world.
module environment_render

import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.light as vlight
import volery.pkg.render

pub struct EnvironmentIds {
	light     ecs.ComponentId
	skybox    ecs.ComponentId
	fog       ecs.ComponentId
	generated ecs.ComponentId
	// atmosphere is `light.AtmosphereEnvironmentMapLight` (T11y).
	atmosphere ecs.ComponentId
}

// register_environment_ids registers camera component layouts before read-only extraction.
pub fn register_environment_ids(mut world ecs.World) EnvironmentIds {
	return EnvironmentIds{
		light:      world.register_component[environment.EnvironmentMapLight]()
		skybox:     world.register_component[environment.Skybox]()
		fog:        world.register_component[environment.DistanceFog]()
		generated:  world.register_component[environment.GeneratedEnvironmentMapLight]()
		atmosphere: world.register_component[vlight.AtmosphereEnvironmentMapLight]()
	}
}

// extract_view preserves camera independence; absence always resets to defaults.
// Pending assets remain keys, resolved exclusively through canonical RenderAssets.
pub fn extract_view(world &ecs.World, ids EnvironmentIds, view &render.ExtractedView) !EnvironmentView {
	mut result := EnvironmentView{}
	if value := world.get_by_id(view.entity, ids.light) {
		light := unsafe { &environment.EnvironmentMapLight(value) }
		result = EnvironmentView{
			...result
			light_key: render.asset_key(light.environment_map.id)
			intensity: light.intensity
			rotation:  light.rotation
		}
	}
	if world.get_by_id(view.entity, ids.light) == none {
		if value := world.get_by_id(view.entity, ids.generated) {
			generated := unsafe { &environment.GeneratedEnvironmentMapLight(value) }
			if key := request_generated_environment_map(world, generated.environment_map) {
				result = EnvironmentView{
					...result
					light_key: key
					intensity: generated.intensity
					rotation:  generated.rotation
				}
			}
		}
	}
	if world.get_by_id(view.entity, ids.light) == none
		&& world.get_by_id(view.entity, ids.generated) == none {
		// The atmosphere's sky as the environment light (Bevy's
		// `AtmosphereEnvironmentMapLight` adds a GeneratedEnvironmentMapLight
		// over a cube it renders; here the atmosphere publishes the filtered
		// map under this key).
		if value := world.get_by_id(view.entity, ids.atmosphere) {
			a := unsafe { &vlight.AtmosphereEnvironmentMapLight(value) }
			result = EnvironmentView{
				...result
				light_key: '${atmosphere_key_prefix}${view.entity.to_bits()}'
				intensity: a.intensity
			}
		}
	}
	if value := world.get_by_id(view.entity, ids.skybox) {
		skybox := unsafe { &environment.Skybox(value) }
		result = EnvironmentView{
			...result
			skybox_key:        render.asset_key(skybox.image.id)
			skybox_brightness: skybox.brightness
			skybox_rotation:   skybox.rotation
		}
	}
	if value := world.get_by_id(view.entity, ids.fog) {
		fog := unsafe { &environment.DistanceFog(value) }
		result = EnvironmentView{ ...result, fog: *fog }
	}
	// Validate before publishing any partial camera state.
	result.params(0, false)!
	return result
}
