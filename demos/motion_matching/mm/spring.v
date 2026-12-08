// mm is the motion matching core of demos/motion_matching: clips with root
// motion, the feature database and its search, the character controller's
// springs and the inertializer. It needs only the maths module, so its tests
// build quickly. The method follows Clavet's "Motion Matching and The Road
// to Next-Gen Animation" (GDC 2016) and Holden's "Learned Motion Matching"
// (2020) and "Spring-It-On" (2021); Bollo's "Inertialization" (GDC 2018) is
// the source of the transition offsets.
module mm

import math as stdmath
import volery.pkg.math

const ln2 = f32(0.69314718056)

// fps is the rate the clips are baked at.
pub const fps = f32(30)

// halflife_to_damping converts a half-life in seconds to the damping of a
// critically damped spring.
fn halflife_to_damping(halflife f32) f32 {
	return 4 * ln2 / (halflife + 1e-5)
}

fn fexp(x f32) f32 {
	return f32(stdmath.exp(x))
}

// wrap_angle maps an angle to (-pi, pi].
pub fn wrap_angle(a f32) f32 {
	mut x := f32(stdmath.fmod(a, 2 * stdmath.pi))
	if x > stdmath.pi {
		x -= f32(2 * stdmath.pi)
	} else if x <= -stdmath.pi {
		x += f32(2 * stdmath.pi)
	}
	return x
}

// yaw_dir is the ground direction of a yaw: 0 faces +Z, a quarter turn +X.
pub fn yaw_dir(yaw f32) math.Vec3 {
	return math.vec3(f32(stdmath.sin(yaw)), 0, f32(stdmath.cos(yaw)))
}

// dir_yaw is the yaw of a ground direction.
pub fn dir_yaw(d math.Vec3) f32 {
	return f32(stdmath.atan2(d.x, d.z))
}

// rotate_y turns a vector about +Y by `yaw`.
pub fn rotate_y(v math.Vec3, yaw f32) math.Vec3 {
	s := f32(stdmath.sin(yaw))
	c := f32(stdmath.cos(yaw))
	return math.vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z)
}

// quat_abs returns the quaternion of the same rotation with w >= 0.
pub fn quat_abs(q math.Quat) math.Quat {
	return if q.w < 0 { q.neg() } else { q }
}

// quat_to_scaled_axis is the rotation as axis times angle, the angle in
// [0, pi].
pub fn quat_to_scaled_axis(q0 math.Quat) math.Vec3 {
	q := quat_abs(q0)
	v := math.vec3(q.x, q.y, q.z)
	l := v.length()
	if l < 1e-8 {
		return v.mul_scalar(2)
	}
	return v.mul_scalar(2 * f32(stdmath.atan2(l, q.w)) / l)
}

// quat_from_scaled_axis is the inverse of quat_to_scaled_axis.
pub fn quat_from_scaled_axis(v math.Vec3) math.Quat {
	angle := v.length()
	if angle < 1e-8 {
		return math.Quat{v.x * 0.5, v.y * 0.5, v.z * 0.5, 1}.normalize()
	}
	s := f32(stdmath.sin(angle * 0.5)) / angle
	return math.Quat{v.x * s, v.y * s, v.z * s, f32(stdmath.cos(angle * 0.5))}
}

// nlerp is the normalised linear interpolation along the shorter arc; the
// clips are dense, so it is as good as slerp and cheaper.
pub fn nlerp(a math.Quat, b math.Quat, t f32) math.Quat {
	e := if a.dot(b) < 0 { b.neg() } else { b }
	return math.Quat{a.x + (e.x - a.x) * t, a.y + (e.y - a.y) * t, a.z + (e.z - a.z) * t, a.w +
		(e.w - a.w) * t}.normalize()
}

// decay_spring moves an offset `x` with rate `v` towards zero (critically
// damped, exact for any dt).
pub fn decay_spring(x math.Vec3, v math.Vec3, halflife f32, dt f32) (math.Vec3, math.Vec3) {
	y := halflife_to_damping(halflife) / 2
	j1 := v + x.mul_scalar(y)
	e := fexp(-y * dt)
	return (x + j1.mul_scalar(dt)).mul_scalar(e), (v - j1.mul_scalar(y * dt)).mul_scalar(e)
}

// velocity_spring moves a position whose velocity chases `goal` (critically
// damped on the velocity, exact for any dt). It returns the new position,
// velocity and acceleration.
pub fn velocity_spring(pos math.Vec3, vel math.Vec3, acc math.Vec3, goal math.Vec3, halflife f32, dt f32) (math.Vec3, math.Vec3, math.Vec3) {
	y := halflife_to_damping(halflife) / 2
	j0 := vel - goal
	j1 := acc + j0.mul_scalar(y)
	e := fexp(-y * dt)
	p := (j1.mul_scalar(-1 / (y * y)) + (j0.neg() - j1.mul_scalar(dt)).mul_scalar(1 / y)).mul_scalar(e) +
		j1.mul_scalar(1 / (y * y)) + j0.mul_scalar(1 / y) + goal.mul_scalar(dt) + pos
	v := (j0 + j1.mul_scalar(dt)).mul_scalar(e) + goal
	a := (acc - j1.mul_scalar(y * dt)).mul_scalar(e)
	return p, v, a
}

// angle_spring moves a yaw with rate `v` towards `goal` (critically damped,
// exact for any dt), the short way round.
pub fn angle_spring(x f32, v f32, goal f32, halflife f32, dt f32) (f32, f32) {
	y := halflife_to_damping(halflife) / 2
	j0 := wrap_angle(x - goal)
	j1 := v + j0 * y
	e := fexp(-y * dt)
	return e * (j0 + j1 * dt) + goal, e * (v - j1 * y * dt)
}

// damp is the fraction of a gap closed in `dt` at the given half-life.
pub fn damp(halflife f32, dt f32) f32 {
	return 1 - fexp(-ln2 * dt / (halflife + 1e-5))
}
