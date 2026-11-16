// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module camera_controller

import math as stdmath
import volery.pkg.math
import volery.pkg.input
import volery.pkg.transform

fn test_free_defaults_movement_and_zero_delta() {
	mut c := FreeCamera{ friction: 0 }
	mut pose := transform.Transform{}
	c.update(mut pose, 0, FreeCameraInput{ movement: math.Vec3{0, 0, 1}, look: math.Vec2{30, 40} })!
	assert pose == transform.identity
	assert c.yaw == 0
	c.update(mut pose, 1, FreeCameraInput{ movement: math.Vec3{0, 0, 1} })!
	assert pose.translation == math.Vec3{0, 0, -5}
	c.update(mut pose, 1, FreeCameraInput{ movement: math.Vec3{1, 0, 0}, run: true })!
	assert pose.translation == math.Vec3{15, 0, -5}
}

fn test_free_smoothing_is_partition_independent() {
	mut a := FreeCamera{}
	mut b := a
	mut pa := transform.identity
	mut pb := pa
	frame := FreeCameraInput{ movement: math.Vec3{0, 0, 1} }
	a.update(mut pa, 1, frame)!
	for _ in 0 .. 10 {
		b.update(mut pb, 0.1, frame)!
	}
	assert (pa.translation - pb.translation).length() < 0.00001
	assert (a.velocity - b.velocity).length() < 0.00001
	a.update(mut pa, 1, FreeCameraInput{})!
	assert a.velocity.length() < 0.00001
}

fn test_free_poles_speed_and_diagonal() {
	mut c := FreeCamera{ friction: 0 }
	mut pose := transform.identity
	c.update(mut pose, 1, FreeCameraInput{ movement: math.Vec3{1, 1, 1} })!
	assert stdmath.abs(pose.translation.length() - 5) < 0.00001
	c.update(mut pose, 1, FreeCameraInput{ look: math.Vec2{100000, 100000}, scroll: 100000 })!
	assert c.pitch == -pitch_limit
	assert c.walk_speed == c.max_speed
	assert pose.rotation.is_finite()
}

fn test_pan_preserves_z_scale_and_limits_zoom() {
	mut c := PanCamera{}
	mut pose := transform.Transform{ translation: math.Vec3{1, 2, 3}, scale: math.Vec3{2, 3, 4} }
	c.update(mut pose, 1, PanCameraInput{ pan: math.Vec2{4, 5}, rotation: stdmath.pi / 2, zoom: 100000 })!
	assert pose.translation == math.Vec3{5, 7, 3}
	assert pose.scale == math.Vec3{2, 3, 4}
	assert c.zoom == c.min_zoom
	assert stdmath.abs(pose.right().y - 1) < 0.00001
	c.update(mut pose, 1, PanCameraInput{ zoom: -100000 })!
	assert c.zoom == c.max_zoom
}

fn test_orbit_pan_zoom_are_independent() {
	mut c := PanOrbitCamera{}
	focus := c.focus
	c.update(1, PanOrbitInput{ orbit: math.DVec2{stdmath.pi / 2, 0} })!
	assert (c.eye()! - math.DVec3{5, 0, 0}).length() < 0.000000001
	assert c.focus == focus
	assert c.radius == 5
	old_eye := c.eye()!
	c.update(1, PanOrbitInput{ pan: math.DVec2{2, 3}, units_per_pixel: 0.5 })!
	assert (c.focus - math.DVec3{0, 1.5, -1}).length() < 0.000000001
	assert ((c.eye()! - old_eye) - (c.focus - focus)).length() < 0.000000001
	new_focus := c.focus
	c.update(1, PanOrbitInput{ zoom: 2 })!
	assert c.focus == new_focus
	assert stdmath.abs(c.radius - 5 * stdmath.exp(-0.2)) < 0.000000001
}

fn test_orbit_degenerate_poles_and_export() {
	mut c := PanOrbitCamera{}
	c.set_from_eye(math.DVec3{}, math.DVec3{})!
	assert c.eye()!.is_finite()
	c.set_from_eye(math.DVec3{0, 5, 0}, math.DVec3{})!
	assert c.pitch == pitch_limit
	assert c.rotation().is_finite()
	c.update(1, PanOrbitInput{ orbit: math.DVec2{1, 1000}, zoom: 100000 })!
	assert c.pitch == pitch_limit
	assert c.radius == c.min_radius
	mut pose := transform.Transform{ scale: math.Vec3{2, 3, 4} }
	c.apply_to_transform(mut pose)!
	assert pose.scale == math.Vec3{2, 3, 4}
	dir := (math.Vec3{f32(c.focus.x), f32(c.focus.y), f32(c.focus.z)} -
		pose.translation).normalize()
	assert pose.forward().dot(dir) > 0.99999
	c.update(1, PanOrbitInput{ zoom: -100000 })!
	assert c.radius == c.max_radius
	before := c
	c.update(0, PanOrbitInput{ orbit: math.DVec2{1, 2}, pan: math.DVec2{3, 4}, zoom: 9 })!
	assert c == before
}

fn test_orbit_retains_f64_focus_precision() {
	mut c := PanOrbitCamera{ focus: math.DVec3{1e12, 1e12, 1e12} }
	c.update(1, PanOrbitInput{ pan: math.DVec2{0.125, 0.25} })!
	assert c.focus.x == 1e12 + 0.125
	assert c.focus.y == 1e12 + 0.25
	c.set_from_eye(math.DVec3{1e12, 1e12, 1e12 + 10}, math.DVec3{1e12, 1e12, 1e12})!
	assert c.radius == 10
}

fn test_invalid_updates_are_transactional_and_disabled_is_noop() {
	mut orbit := PanOrbitCamera{}
	before := orbit
	if _ := orbit.update(-1, PanOrbitInput{}) {
		assert false
	}
	assert orbit == before
	if _ := orbit.update(1, PanOrbitInput{ units_per_pixel: -1 }) {
		assert false
	}
	assert orbit == before
	mut free := FreeCamera{ friction: -1 }
	mut pose := transform.identity
	if _ := free.update(mut pose, 1, FreeCameraInput{}) {
		assert false
	}
	assert pose == transform.identity
	mut pan := PanCamera{ enabled: false }
	pan.update(mut pose, 1, PanCameraInput{ pan: math.Vec2{10, 10}, zoom: 5 })!
	assert pose == transform.identity
}

fn test_existing_input_adapter() {
	mut keys := input.ButtonInput[input.KeyCode]{}
	mut buttons := input.ButtonInput[input.MouseButton]{}
	keys.press(.key_w)
	keys.press(.key_d)
	keys.press(.key_a)
	keys.press(.shift_left)
	motion := input.AccumulatedMouseMotion{ delta: math.Vec2{3, 4} }
	scroll := input.AccumulatedMouseScroll{ delta: math.Vec2{0, 2} }
	mut frame := free_camera_input(&keys, &buttons, &motion, &scroll)
	assert frame.movement == math.Vec3{0, 0, 1}
	assert frame.look == math.Vec2{}
	assert frame.run
	assert frame.scroll == 2
	buttons.press(.right)
	frame = free_camera_input(&keys, &buttons, &motion, &scroll)
	assert frame.look == motion.delta
}

fn test_frame_deltas_do_not_scale_with_dt() {
	mut a := FreeCamera{}
	mut b := a
	mut pa := transform.identity
	mut pb := pa
	frame := FreeCameraInput{ look: math.Vec2{20, -30} }
	a.update(mut pa, 0.01, frame)!
	b.update(mut pb, 1, frame)!
	assert pa.rotation == pb.rotation
	mut orbit := PanOrbitCamera{}
	mut other := orbit
	action := PanOrbitInput{ orbit: math.DVec2{0.3, -0.4}, pan: math.DVec2{1, 2}, zoom: 1 }
	orbit.update(0.01, action)!
	other.update(1, action)!
	assert orbit == other
}

fn test_orbit_small_offsets_and_both_poles() {
	mut c := PanOrbitCamera{}
	c.set_from_eye(math.DVec3{1e-310, 0, 0}, math.DVec3{})!
	assert c.radius == c.min_radius
	assert c.eye()!.is_finite()
	c.set_from_eye(math.DVec3{0, -5, 0}, math.DVec3{})!
	assert c.pitch == -pitch_limit
	c.update(1, PanOrbitInput{ orbit: math.DVec2{0, -1000} })!
	assert c.pitch == -pitch_limit
	assert c.rotation().is_finite()
}
