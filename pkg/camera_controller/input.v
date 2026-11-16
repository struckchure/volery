// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module camera_controller

import volery.pkg.input
import volery.pkg.math

// free_camera_input adapts resources without consuming them. WASD + E/Q move, Shift runs, right
// mouse looks. InputPlugin normalizes scroll to lines. The caller must own
// active-camera routing, window focus and capture; never route to every camera.
pub fn free_camera_input(keys &input.ButtonInput[input.KeyCode], buttons &input.ButtonInput[input.MouseButton], motion &input.AccumulatedMouseMotion, scroll &input.AccumulatedMouseScroll) FreeCameraInput {
	return FreeCameraInput{
		movement: math.Vec3{button_axis(keys.pressed(.key_d), keys.pressed(.key_a)), button_axis(keys.pressed(.key_e), keys.pressed(.key_q)), button_axis(keys.pressed(.key_w), keys.pressed(.key_s))}
		look:     if buttons.pressed(.right) { motion.delta } else { math.Vec2{} }
		scroll:   f64(scroll.delta.y)
		run:      keys.pressed(.shift_left) || keys.pressed(.shift_right)
	}
}

fn button_axis(positive bool, negative bool) f32 {
	return (if positive { f32(1) } else { f32(0) }) - if negative { f32(1) } else { f32(0) }
}
