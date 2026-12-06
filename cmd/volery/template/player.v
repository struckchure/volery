module main

import math as stdmath
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.time as vtime
import volery.pkg.transform

const walk_speed = f32(4)
const run_speed = f32(8)

// Player marks the cube.
struct Player {}

// Move updates the orbit first, then moves the cube relative to the view.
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
	drag := if buttons.pressed(.left) { motion.delta.x } else { f32(0) }
	turn := axis(keys.pressed(.key_q), keys.pressed(.key_e))
	forward := follow.orbit(drag, turn, dt)

	// Movement relative to where the camera looks, flattened to the ground.
	right := math.Vec3{-forward.z, 0, forward.x}
	forward_in := axis(keys.pressed(.key_w) || keys.pressed(.arrow_up), keys.pressed(.key_s)
		|| keys.pressed(.arrow_down))
	right_in := axis(keys.pressed(.key_d) || keys.pressed(.arrow_right), keys.pressed(.key_a)
		|| keys.pressed(.arrow_left))
	mut wish := forward.mul_scalar(forward_in) + right.mul_scalar(right_in)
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
		pose := follow_pose(target, forward)
		mut tf := t.get_mut()
		tf.translation = pose.translation
		tf.rotation = pose.rotation
	}
}

fn axis(pos bool, neg bool) f32 {
	return (if pos { f32(1) } else { f32(0) }) - if neg { f32(1) } else { f32(0) }
}
