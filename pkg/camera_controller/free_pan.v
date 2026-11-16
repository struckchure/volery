// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
// Renderer-independent controls; callers own input routing and scheduling.
module camera_controller

import math as stdmath
import volery.pkg.math
import volery.pkg.transform

// Held axes plus accumulated pointer pixels. Positive Z means forward (-Z),
// positive Y means world-up.
pub struct FreeCameraInput {
pub:
	movement math.Vec3
	look     math.Vec2
	scroll   f64
	run      bool
}

// Angles are authoritative radians; velocity is world units/second.
pub struct FreeCamera {
pub mut:
	enabled       bool = true
	sensitivity   f64  = 0.2 // degrees/pixel
	walk_speed    f64  = 5
	run_speed     f64  = 15
	scroll_factor f64  = 0.04879
	friction      f64  = 40
	min_speed     f64  = 0.01
	max_speed     f64  = 100000
	yaw           f64
	pitch         f64
	velocity      math.Vec3
}

// update applies look once per frame; held motion integrates per second. Zero dt or
// disabled is a no-op. Errors leave controller/pose unchanged; scale persists.
pub fn (mut c FreeCamera) update(mut pose transform.Transform, dt f64, frame FreeCameraInput) ! {
	valid_dt(dt)!
	if !c.enabled || dt == 0 {
		return
	}
	for value in [c.sensitivity, c.walk_speed, c.run_speed, c.scroll_factor, c.friction, c.min_speed,
		c.max_speed, c.yaw, c.pitch, frame.scroll] {
		valid_number(value)!
	}
	if c.sensitivity < 0 || c.friction < 0 || c.min_speed <= 0 || c.max_speed < c.min_speed
		|| c.max_speed > 1e20 || c.walk_speed < 0 || c.run_speed < 0 {
		return error('invalid free-camera configuration')
	}
	if !frame.movement.is_finite() || !frame.look.is_finite() || !c.velocity.is_finite()
		|| !pose.translation.is_finite() {
		return error('free-camera input and pose must be finite')
	}
	mut next := c
	next.yaw = wrap_angle(c.yaw - f64(frame.look.x) * c.sensitivity * stdmath.pi / 180)
	next.pitch = clamp(c.pitch - f64(frame.look.y) * c.sensitivity * stdmath.pi / 180,
		-pitch_limit, pitch_limit)
	scale := stdmath.exp(clamp(c.scroll_factor * frame.scroll, -50, 50))
	next.walk_speed = clamp(c.walk_speed * scale, c.min_speed, c.max_speed)
	next.run_speed = clamp(c.run_speed * scale, c.min_speed, c.max_speed)
	mut result := pose
	result.rotation = math.quat_from_rotation_y(f32(next.yaw)) * math.quat_from_rotation_x(f32(next.pitch))
	mut axes := frame.movement
	if axes.length_squared() > 1 {
		axes = axes.normalize()
	}
	speed := f32(if frame.run { next.run_speed } else { next.walk_speed })
	target := (result.right().mul_scalar(axes.x) + math.vec3_y.mul_scalar(axes.y) +
		result.forward().mul_scalar(axes.z)).mul_scalar(speed)
	// Exact integration of dv/dt = friction * (target - v).
	if c.friction == 0 {
		next.velocity = target
		result.translation = result.translation + target.mul_scalar(f32(dt))
	} else {
		decay := stdmath.exp(-c.friction * dt)
		displacement := target.mul_scalar(f32(dt)) +
			(c.velocity - target).mul_scalar(f32((1 - decay) / c.friction))
		result.translation = result.translation + displacement
		next.velocity = target + (c.velocity - target).mul_scalar(f32(decay))
	}
	if !result.translation.is_finite() || !result.rotation.is_finite()
		|| !next.velocity.is_finite() {
		return error('free-camera update exceeds transform range')
	}
	c = next
	pose = result
}

// World-space XY deltas, rotation radians, scroll lines.
pub struct PanCameraInput {
pub:
	pan      math.Vec2
	rotation f64
	zoom     f64
}

// zoom applies to projection, not Transform.scale.
pub struct PanCamera {
pub mut:
	enabled          bool = true
	zoom             f64  = 1
	min_zoom         f64  = 0.001
	max_zoom         f64  = 100000
	zoom_sensitivity f64  = 0.1
	rotation         f64
}

// update applies per-frame pan, rotation and zoom, preserving translation Z and scale.
pub fn (mut c PanCamera) update(mut pose transform.Transform, dt f64, frame PanCameraInput) ! {
	valid_dt(dt)!
	if !c.enabled || dt == 0 {
		return
	}
	for value in [c.zoom, c.min_zoom, c.max_zoom, c.zoom_sensitivity, c.rotation, frame.rotation,
		frame.zoom] {
		valid_number(value)!
	}
	if c.zoom <= 0 || c.min_zoom <= 0 || c.max_zoom < c.min_zoom || c.zoom_sensitivity < 0
		|| !frame.pan.is_finite() || !pose.translation.is_finite() {
		return error('invalid pan-camera configuration or input')
	}
	mut next := c
	next.zoom = clamp(c.zoom * stdmath.exp(clamp(-frame.zoom * c.zoom_sensitivity, -50, 50)),
		c.min_zoom, c.max_zoom)
	next.rotation = wrap_angle(c.rotation + frame.rotation)
	mut result := pose
	result.translation.x += frame.pan.x
	result.translation.y += frame.pan.y
	result.rotation = math.quat_from_rotation_z(f32(next.rotation))
	if !result.translation.is_finite() || !result.rotation.is_finite() {
		return error('pan-camera update exceeds transform range')
	}
	c = next
	pose = result
}
