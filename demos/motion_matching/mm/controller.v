module mm

import volery.pkg.math

// Controller is the simulated character the player steers: a point on the
// ground whose velocity and facing chase the input through critically damped
// springs. The animation follows it; it is also what predicts the future.
pub struct Controller {
pub mut:
	pos      math.Vec3
	vel      math.Vec3
	acc      math.Vec3
	yaw      f32
	yaw_rate f32
	// desired_vel and desired_yaw are the last input.
	desired_vel math.Vec3
	desired_yaw f32
	// desired_turn is how fast the wanted facing itself turns (the camera
	// orbiting in strafe, say), smoothed, in radians a second. The facing is
	// expected to keep turning at this rate, so a steady turn is predicted as
	// a turn and not as a facing that is about to stop.
	desired_turn f32
	// turn_halflife smooths `desired_turn`; max_turn is its limit.
	turn_halflife f32 = 0.05
	max_turn      f32 = 3.5
	// vel_halflife and yaw_halflife set how quickly the input is followed.
	vel_halflife f32 = 0.25
	yaw_halflife f32 = 0.25
	// changed is set by `update` when the input moved sharply: the matcher
	// should search at once.
	changed bool
}

// update advances the simulation by `dt` seconds towards the input.
pub fn (mut c Controller) update(desired_vel math.Vec3, desired_yaw f32, dt f32) {
	step := wrap_angle(desired_yaw - c.desired_yaw)
	c.changed = (desired_vel - c.desired_vel).length() > 0.5 || abs_f32(step) > 0.6
	// A sharp change is a new facing, not a turn that goes on.
	turn := if dt > 0 && abs_f32(step) <= 0.6 { step / dt } else { f32(0) }
	c.desired_turn += (turn - c.desired_turn) * damp(c.turn_halflife, dt)
	if abs_f32(c.desired_turn) > c.max_turn {
		c.desired_turn = if c.desired_turn > 0 { c.max_turn } else { -c.max_turn }
	}
	c.desired_vel = desired_vel
	c.desired_yaw = desired_yaw
	c.pos, c.vel, c.acc = velocity_spring(c.pos, c.vel, c.acc, desired_vel, c.vel_halflife,
		dt)
	// The spring works relative to the turning wanted facing.
	yaw, rate := angle_spring(c.yaw, c.yaw_rate - c.desired_turn, desired_yaw, c.yaw_halflife,
		dt)
	c.yaw = yaw + c.desired_turn * dt
	c.yaw_rate = rate + c.desired_turn
}

// predict writes where the simulation will be and face at each of
// `trajectory_frames`, if the input stays as it is.
pub fn (c &Controller) predict(mut pos []math.Vec3, mut yaw []f32) {
	for i, frames in trajectory_frames {
		t := f32(frames) / fps
		pos[i], _, _ = velocity_spring(c.pos, c.vel, c.acc, c.desired_vel, c.vel_halflife,
			t)
		y, _ := angle_spring(c.yaw, c.yaw_rate - c.desired_turn, c.desired_yaw, c.yaw_halflife,
			t)
		yaw[i] = y + c.desired_turn * t
	}
}

fn abs_f32(x f32) f32 {
	return if x < 0 { -x } else { x }
}
