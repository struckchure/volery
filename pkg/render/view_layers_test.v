module render

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.transform
import volery.pkg.window

fn test_extracted_view_layers_follow_camera_and_default_to_layer_zero() ! {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(RenderPlugin{})
	mut w := a.world_mut()
	target := w.spawn(window.Window{})
	w.insert(target, window.PrimaryWindow{})!
	entity := w.spawn(camera.Camera2d{})
	a.update()
	a.update()
	assert context().views.len == 1
	assert context().views[0].render_layers == camera.RenderLayers.layer(0)
	w.insert(entity, camera.RenderLayers.from_layers([2, 97]))!
	a.update()
	assert context().views[0].render_layers == camera.RenderLayers.from_layers([2, 97])
	w.insert(entity, camera.RenderLayers.none())!
	a.update()
	assert context().views[0].render_layers == camera.RenderLayers.none()
}
