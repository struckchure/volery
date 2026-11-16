// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module camera_controller

import math as stdmath
import volery.pkg.math
import volery.pkg.transform

// Caller resolves gesture precedence. Orbit is radians; pan is camera-plane
// logical units (right/up), zoom is lines, units_per_pixel converts to world.
pub struct PanOrbitInput {
pub:
	orbit           math.DVec2
	pan             math.DVec2
	zoom            f64
	units_per_pixel f64 = 1
}

// f64 orbit state. Positive pitch is elevation; eye never crosses focus/poles.
pub struct PanOrbitCamera {
pub mut:
	enabled          bool = true
	focus            math.DVec3
	radius           f64 = 5
	min_radius       f64 = 0.001
	max_radius       f64 = 1e15
	yaw              f64
	pitch            f64
	zoom_sensitivity f64 = 0.1
}

fn (c PanOrbitCamera) validate() ! {
	for value in [c.radius, c.min_radius, c.max_radius, c.yaw, c.pitch, c.zoom_sensitivity] {
		valid_number(value)!
	}
	if !c.focus.is_finite() || c.min_radius <= 0 || c.max_radius < c.min_radius
		|| c.zoom_sensitivity < 0 || c.radius < 0 {
		return error('invalid orbit-camera configuration')
	}
}

// rotation returns the f64 orientation with local -Z facing focus and +Y up.
pub fn (c PanOrbitCamera) rotation() math.DQuat {
	return math.dquat_from_rotation_y(wrap_angle(c.yaw)) *
		math.dquat_from_rotation_x(-clamp(c.pitch, -pitch_limit, pitch_limit))
}

// eye computes the f64 camera position without narrowing to the f32 transform.
pub fn (c PanOrbitCamera) eye() !math.DVec3 {
	c.validate()!
	result := c.focus + c.rotation().mul_vec3(math.DVec3{0, 0, clamp(c.radius, c.min_radius, c.max_radius)})
	if !result.is_finite() {
		return error('orbit-camera eye exceeds f64 range')
	}
	return result
}

// set_from_eye initializes orbit state transactionally from an eye/focus pair.
// Coincident points retain usable angles and minimum distance.
pub fn (mut c PanOrbitCamera) set_from_eye(eye math.DVec3, focus math.DVec3) ! {
	c.validate()!
	if !eye.is_finite() || !focus.is_finite() {
		return error('orbit-camera eye and focus must be finite')
	}
	offset := eye - focus
	if !offset.is_finite() {
		return error('orbit-camera offset exceeds f64 range')
	}
	// Scale before computing length to avoid squaring large coordinates.
	largest := stdmath.max(stdmath.abs(offset.x),
		stdmath.max(stdmath.abs(offset.y), stdmath.abs(offset.z)))
	mut next := c
	next.focus = focus
	if largest > 0 {
		unit := math.DVec3{offset.x / largest, offset.y / largest, offset.z / largest}
		length := unit.length()
		next.radius = clamp(largest * length, c.min_radius, c.max_radius)
		next.yaw = stdmath.atan2(unit.x, unit.z)
		next.pitch = clamp(stdmath.asin(clamp(unit.y / length, -1, 1)), -pitch_limit, pitch_limit)
	} else {
		next.radius = clamp(c.radius, c.min_radius, c.max_radius)
		next.yaw = wrap_angle(c.yaw)
		next.pitch = clamp(c.pitch, -pitch_limit, pitch_limit)
	}
	c = next
}

// update applies orbit, then pan in the new frame, then exponential zoom. Frame deltas are
// not multiplied by dt. Zero dt/disabled is a no-op; errors are transactional.
pub fn (mut c PanOrbitCamera) update(dt f64, frame PanOrbitInput) ! {
	valid_dt(dt)!
	if !c.enabled || dt == 0 {
		return
	}
	c.validate()!
	valid_number(frame.zoom)!
	valid_number(frame.units_per_pixel)!
	if !frame.orbit.is_finite() || !frame.pan.is_finite() || frame.units_per_pixel < 0 {
		return error('invalid orbit-camera input')
	}
	mut next := c
	next.yaw = wrap_angle(c.yaw + frame.orbit.x)
	next.pitch = clamp(c.pitch + frame.orbit.y, -pitch_limit, pitch_limit)
	q := next.rotation()
	pan := math.DVec3{frame.pan.x, frame.pan.y, 0}.mul_scalar(frame.units_per_pixel)
	next.focus = c.focus + q.mul_vec3(pan)
	next.radius = clamp(c.radius * stdmath.exp(clamp(-frame.zoom * c.zoom_sensitivity, -50, 50)),
		c.min_radius, c.max_radius)
	next.eye()!
	c = next
}

// apply_to_transform narrows at the integration boundary while preserving scale.
pub fn (c PanOrbitCamera) apply_to_transform(mut pose transform.Transform) ! {
	p := c.eye()!
	position := math.Vec3{f32(p.x), f32(p.y), f32(p.z)}
	if !position.is_finite() {
		return error('orbit-camera eye exceeds f32 transform range')
	}
	pose.translation = position
	pose.rotation = c.rotation().as_quat()
}
