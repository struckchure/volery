module main

import math as stdmath
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.time as vtime
import volery.pkg.transform

const walk_speed = f32(4)
const run_speed = f32(8)
const camera_distance = f32(8)
const camera_height = f32(4)

// Player marks the cube.
struct Player {}

// Follow is the third-person camera: how far round the cube it is.
struct Follow {
mut:
	yaw f32
}

// Move moves the cube with the keys and keeps the camera behind it.
struct Move {
mut:
	world ecs.WorldAccess
}

fn (mut s Move) run() ! {
	mut w := s.world.get_mut()
	dt := f32(stdmath.min(w.resource[vtime.Time[vtime.Empty]]().delta_secs(), 0.05))
	keys := w.resource[input.ButtonInput[input.KeyCode]]()
	buttons := w.resource[input.ButtonInput[input.MouseButton]]()
	motion := w.resource[input.AccumulatedMouseMotion]()

	cams := w.entities_with[Follow]()
	players := w.entities_with[Player]()
	if cams.len == 0 || players.len == 0 {
		return
	}
	mut follow := cams[0].component
	if buttons.pressed(.left) {
		follow.yaw -= motion.delta.x * 0.005
	}
	follow.yaw += axis(keys.pressed(.key_q), keys.pressed(.key_e)) * 2 * dt

	// Movement relative to where the camera looks, flattened to the ground.
	fwd := math.Vec3{-f32(stdmath.sin(follow.yaw)), 0, -f32(stdmath.cos(follow.yaw))}
	right := math.Vec3{-fwd.z, 0, fwd.x}
	forward_in := axis(keys.pressed(.key_w) || keys.pressed(.arrow_up), keys.pressed(.key_s)
		|| keys.pressed(.arrow_down))
	right_in := axis(keys.pressed(.key_d) || keys.pressed(.arrow_right), keys.pressed(.key_a)
		|| keys.pressed(.arrow_left))
	mut wish := fwd.mul_scalar(forward_in) + right.mul_scalar(right_in)
	if wish.length() > 1 {
		wish = wish.normalize()
	}
	speed := if keys.pressed(.shift_left) || keys.pressed(.shift_right) {
		run_speed
	} else {
		walk_speed
	}

	mut target := math.Vec3{}
	if mut t := w.get_mut[transform.Transform](players[0].entity) {
		mut tf := t.get_mut()
		tf.translation = tf.translation + wish.mul_scalar(speed * dt)
		if wish.length() > 0.01 {
			// Face the way the cube moves.
			tf.rotation = math.quat_from_rotation_y(f32(stdmath.atan2(-wish.x, -wish.z)))
		}
		target = tf.translation
	}
	if mut t := w.get_mut[transform.Transform](cams[0].entity) {
		back := fwd.mul_scalar(-camera_distance)
		eye := target + math.Vec3{back.x, camera_height, back.z}
		t.get_mut().translation = eye
		t.get_mut().rotation = transform.from_translation(eye).looking_at(target + math.Vec3{0, 1, 0},
			math.vec3_y).rotation
	}
}

fn axis(pos bool, neg bool) f32 {
	return (if pos { f32(1) } else { f32(0) }) - if neg { f32(1) } else { f32(0) }
}
