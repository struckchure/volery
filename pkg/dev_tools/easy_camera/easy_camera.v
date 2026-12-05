// Port of Bevy 0.20's `bevy_dev_tools/src/easy_camera.rs`: a camera that
// eases towards a target transform.
module easy_camera

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.time as vtime
import volery.pkg.transform

// EasyCameraMovementPlugin moves the camera with a `CameraMovement` towards
// its target every frame (Bevy's plugin). A larger `decay_rate` reaches the
// target faster.
pub struct EasyCameraMovementPlugin {
pub:
	decay_rate f32 = 1.0
}

// CameraMovement is where the camera is heading (Bevy's component).
pub struct CameraMovement {
pub mut:
	translation math.Vec3
	rotation    math.Quat = math.quat_identity
}

// build adds the easing system before transform propagation.
pub fn (p EasyCameraMovementPlugin) build(mut a app.App) {
	a.add_systems(app.post_update, ecs.system(EaseCamera{
		decay_rate: p.decay_rate
	}).before(ecs.set(transform.TransformSystems.propagate)))
}

struct MovingCamera {
	tf     ecs.Mut[transform.Transform]
	target &CameraMovement
	_      ecs.With[camera.Camera]
}

struct EaseCamera {
	decay_rate f32
mut:
	cameras ecs.Query[MovingCamera]
	time    ecs.Res[vtime.Time[vtime.Empty]]
}

fn (mut s EaseCamera) run() ! {
	mut c := s.cameras.single_mut() or { return }
	dt := s.time.get().delta_secs()
	mut tf := c.tf.get_mut()
	tf.translation.smooth_nudge(c.target.translation, s.decay_rate, dt)
	tf.rotation.smooth_nudge(c.target.rotation, s.decay_rate, dt)
}
