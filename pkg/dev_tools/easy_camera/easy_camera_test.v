module easy_camera

import time
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.math
import volery.pkg.time as vtime
import volery.pkg.transform

fn test_camera_eases_towards_target() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
	a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 10}))
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(EasyCameraMovementPlugin{
		decay_rate: 5
	})
	mut w := a.world_mut()
	cam := w.spawn(camera.Camera{})
	w.insert(cam, transform.Transform{}) or { panic(err) }
	w.insert(cam, CameraMovement{
		translation: math.vec3(10, 0, 0)
		rotation:    math.quat_from_rotation_y(1.0)
	}) or { panic(err) }
	mut last := f32(0)
	for _ in 0 .. 30 {
		a.update()
		x := (w.get[transform.Transform](cam) or { panic('') }).translation.x
		assert x >= last && x <= 10
		last = x
	}
	assert last > 9.9
	r := (w.get[transform.Transform](cam) or { panic('') }).rotation
	assert r.angle_between(math.quat_from_rotation_y(1.0)) < 0.01
}
