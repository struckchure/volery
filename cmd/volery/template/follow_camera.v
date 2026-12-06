module main

import math as stdmath
import volery.pkg.math
import volery.pkg.transform

const camera_distance = f32(8)
const camera_height = f32(4)

// Follow tracks the orbit angle around the cube.
struct Follow {
mut:
	yaw f32
}

// orbit updates the yaw and returns the ground-plane direction the camera faces.
fn (mut f Follow) orbit(drag f32, turn f32, dt f32) math.Vec3 {
	f.yaw -= drag * 0.005
	f.yaw += turn * 2 * dt
	return math.Vec3{-f32(stdmath.sin(f.yaw)), 0, -f32(stdmath.cos(f.yaw))}
}

// follow_pose places the camera behind the player and aims just above the cube.
fn follow_pose(target math.Vec3, forward math.Vec3) transform.Transform {
	back := forward.mul_scalar(-camera_distance)
	eye := target + math.Vec3{back.x, camera_height, back.z}
	return transform.from_translation(eye).looking_at(target + math.Vec3{0, 1, 0}, math.vec3_y)
}
