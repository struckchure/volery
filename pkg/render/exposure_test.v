module render

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.transform
import volery.pkg.window

fn test_view_exposure_defaults_and_authored_component_changes() {
	assert ExtractedView{}.exposure == camera.Exposure{}.exposure()
	mut application := app.App.new()
	application.add_plugins(transform.TransformPlugin{})
	application.add_plugins(camera.CameraPlugin{})
	application.add_plugins(RenderPlugin{})
	mut world := application.world_mut()
	window_entity := world.spawn(window.Window{})
	world.insert(window_entity, window.PrimaryWindow{}) or { panic(err) }
	camera_entity := world.spawn(camera.Camera3d{})
	world.insert(camera_entity, camera.Exposure{ ev100: 2 }) or { panic(err) }
	for _ in 0 .. 2 {
		application.update()
	}
	assert context().views.len == 1
	assert context().views[0].exposure == camera.Exposure{ ev100: 2 }.exposure()
	world.insert(camera_entity, camera.Exposure{ ev100: 4 }) or { panic(err) }
	application.update()
	assert context().views[0].exposure == camera.Exposure{ ev100: 4 }.exposure()
}

fn test_2d_view_exposure_is_unity_unless_authored() {
	mut application := app.App.new()
	application.add_plugins(transform.TransformPlugin{})
	application.add_plugins(camera.CameraPlugin{})
	application.add_plugins(RenderPlugin{})
	mut world := application.world_mut()
	window_entity := world.spawn(window.Window{})
	world.insert(window_entity, window.PrimaryWindow{}) or { panic(err) }
	camera_entity := world.spawn(camera.Camera2d{})
	for _ in 0 .. 2 {
		application.update()
	}
	assert context().views.len == 1
	assert context().views[0].core == .core_2d
	assert context().views[0].exposure == 1
	world.insert(camera_entity, camera.Exposure{ ev100: 2 }) or { panic(err) }
	application.update()
	assert context().views[0].exposure == camera.Exposure{ ev100: 2 }.exposure()
}
