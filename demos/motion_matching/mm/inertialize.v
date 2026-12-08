module mm

import volery.pkg.math

// Inertializer hides the jump when playback moves to another clip. At the
// jump it takes up the difference between the old pose and the new, with the
// difference of their rates, and lets it die away like a critically damped
// spring; the output is the new clip plus that offset, so it is continuous in
// position and velocity. Only one clip plays at a time.
pub struct Inertializer {
pub mut:
	hips     math.Vec3
	hips_vel math.Vec3
	rots     []math.Quat
	ang      []math.Vec3
}

// Inertializer.new makes an inertializer with no offset.
pub fn Inertializer.new(joints int) Inertializer {
	return Inertializer{
		rots: []math.Quat{len: joints, init: math.quat_identity}
		ang:  []math.Vec3{len: joints}
	}
}

// transition takes up the step from the source pose (what the old clip shows
// now) to the destination (what the new one shows).
pub fn (mut i Inertializer) transition(src &Pose, src_vel &PoseVelocity, dst &Pose, dst_vel &PoseVelocity) {
	i.hips = i.hips + src.hips - dst.hips
	i.hips_vel = i.hips_vel + src_vel.hips - dst_vel.hips
	for j in 0 .. i.rots.len {
		i.rots[j] = quat_abs(i.rots[j].mul_quat(src.rots[j]).mul_quat(dst.rots[j].inverse())).normalize()
		i.ang[j] = i.ang[j] + src_vel.ang[j] - dst_vel.ang[j]
	}
}

// update lets the offsets decay for `dt` seconds.
pub fn (mut i Inertializer) update(halflife f32, dt f32) {
	i.hips, i.hips_vel = decay_spring(i.hips, i.hips_vel, halflife, dt)
	for j in 0 .. i.rots.len {
		x, v := decay_spring(quat_to_scaled_axis(i.rots[j]), i.ang[j], halflife, dt)
		i.rots[j] = quat_from_scaled_axis(x)
		i.ang[j] = v
	}
}

// apply adds the offsets to a clip's pose.
pub fn (i &Inertializer) apply(input &Pose, mut out Pose) {
	out.hips = input.hips + i.hips
	for j in 0 .. i.rots.len {
		out.rots[j] = i.rots[j].mul_quat(input.rots[j])
	}
}
