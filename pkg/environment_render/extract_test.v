module environment_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.render

fn test_camera_environment_extraction_and_handle_lifetime() ! {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	asset.init_asset[environment.EnvironmentMap](mut a)
	mut world := a.world_mut()
	ids := register_environment_ids(mut world)
	mut maps := asset.Assets[environment.EnvironmentMap]{
		store: world.resource[asset.Assets[environment.EnvironmentMap]]().store
	}
	handle := maps.add(environment.EnvironmentMap.solid([f32(20), 2, 0.5, 1]!))
	camera := world.spawn(environment.EnvironmentMapLight{ environment_map: handle, intensity: 3 })
	world.insert(camera, environment.Skybox{ image: handle, brightness: 4 })!
	world.insert(camera, environment.DistanceFog{ start: 5, end: 15 })!
	extracted := extract_view(world, ids, &render.ExtractedView{ entity: camera })!
	assert extracted.intensity == 3 && extracted.skybox_brightness == 4
	assert extracted.light_key == render.asset_key(handle.id)
	assert extracted.skybox_key == extracted.light_key
	fog := extracted.fog or { panic('missing fog') }
	assert fog.visibility(10) == 0.5
	assert maps.reference_count(handle.id) == 2
	plain := world.spawn_empty()
	other := extract_view(world, ids, &render.ExtractedView{ entity: plain })!
	assert other.fog == none && other.light_key == '' && other.skybox_key == ''
	world.despawn(camera)
	assert maps.reference_count(handle.id) == 0
}

fn test_invalid_fog_snapshot_is_not_published() {
	mut world := ecs.World.new()
	ids := register_environment_ids(mut world)
	camera := world.spawn(environment.DistanceFog{ start: 10, end: 5 })
	if _ := extract_view(world, ids, &render.ExtractedView{ entity: camera }) {
		assert false
	}
}
