module input

import volery.pkg.ecs
import volery.pkg.math

// MouseButton is a mouse button (Bevy's `MouseButton`). Bevy's
// `Other(u16)` is `MouseButton.other(n)`; `str()` prints `Other(n)`.
pub enum MouseButton as u16 {
	left
	right
	middle
	back
	forward
}

const mouse_button_names = ['Left', 'Right', 'Middle', 'Back', 'Forward']

// MouseButton.other returns the extra button numbered `n` (Bevy's
// `MouseButton::Other(n)`).
pub fn MouseButton.other(n u16) MouseButton {
	return unsafe { MouseButton(u16(MouseButton.forward) + 1 + n) }
}

// str gives Bevy's variant name.
pub fn (b MouseButton) str() string {
	i := int(b)
	return if i < mouse_button_names.len {
		mouse_button_names[i]
	} else {
		'Other(${i - mouse_button_names.len})'
	}
}

// MouseButtonInput is a mouse button press or release (Bevy's
// `MouseButtonInput`).
pub struct MouseButtonInput {
pub:
	button MouseButton
	state  ButtonState
	window ecs.Entity
}

// str prints like Bevy's `Debug`.
pub fn (m MouseButtonInput) str() string {
	return 'MouseButtonInput { button: ${m.button}, state: ${m.state}, window: ${m.window} }'
}

// MouseMotion is raw mouse movement, not tied to a window or the cursor
// (Bevy's `MouseMotion`).
pub struct MouseMotion {
pub:
	delta math.Vec2
}

// str prints like Bevy's `Debug`.
pub fn (m MouseMotion) str() string {
	return 'MouseMotion { delta: ${debug_vec2(m.delta)} }'
}

// MouseScrollUnit is the unit of a `MouseWheel` (Bevy's
// `MouseScrollUnit`): lines (notched wheels) or pixels (touchpads).
pub enum MouseScrollUnit {
	line
	pixel
}

// scroll_unit_conversion_factor is the pixels per line used to accumulate
// pixel scrolls as lines (Bevy's `SCROLL_UNIT_CONVERSION_FACTOR`).
pub const scroll_unit_conversion_factor = f32(100.0)

// str gives Bevy's name.
pub fn (u MouseScrollUnit) str() string {
	return if u == .line { 'Line' } else { 'Pixel' }
}

// MouseWheel is a scroll (Bevy's `MouseWheel`).
pub struct MouseWheel {
pub:
	unit   MouseScrollUnit
	x      f32
	y      f32
	window ecs.Entity
}

// str prints like Bevy's `Debug`.
pub fn (m MouseWheel) str() string {
	return 'MouseWheel { unit: ${m.unit}, x: ${debug_f32(m.x)}, y: ${debug_f32(m.y)}, window: ${m.window} }'
}

// AccumulatedMouseMotion is the sum of this frame's `MouseMotion` (Bevy's
// `AccumulatedMouseMotion`).
pub struct AccumulatedMouseMotion {
pub mut:
	delta math.Vec2
}

// AccumulatedMouseScroll is the sum of this frame's `MouseWheel`, in lines
// unless a pixel scroll arrived (Bevy's `AccumulatedMouseScroll`).
pub struct AccumulatedMouseScroll {
pub mut:
	unit  MouseScrollUnit
	delta math.Vec2
}

// MouseButtonInputSystem updates `ButtonInput[MouseButton]` (Bevy's
// `mouse_button_input_system`).
pub struct MouseButtonInputSystem {
mut:
	buttons ecs.ResMut[ButtonInput[MouseButton]]
	inputs  ecs.MessageReader[MouseButtonInput]
}

// run applies the frame's button messages.
pub fn (mut s MouseButtonInputSystem) run() ! {
	mut b := s.buttons.bypass()
	b.clear()
	msgs := s.inputs.read()
	if msgs.len > 0 {
		b = s.buttons.get_mut()
	}
	for m in msgs {
		if m.state == .pressed {
			b.press(m.button)
		} else {
			b.release(m.button)
		}
	}
}

// AccumulateMouseMotionSystem fills `AccumulatedMouseMotion` (Bevy's
// `accumulate_mouse_motion_system`).
pub struct AccumulateMouseMotionSystem {
mut:
	motion ecs.MessageReader[MouseMotion]
	acc    ecs.ResMut[AccumulatedMouseMotion]
}

// run sums the frame's motion.
pub fn (mut s AccumulateMouseMotionSystem) run() ! {
	mut d := math.Vec2{}
	for m in s.motion.read() {
		d = math.vec2(d.x + m.delta.x, d.y + m.delta.y)
	}
	if s.acc.get().delta != d {
		mut acc := s.acc.get_mut()
		acc.delta = d
	}
}

// AccumulateMouseScrollSystem fills `AccumulatedMouseScroll` (Bevy's
// `accumulate_mouse_scroll_system`).
pub struct AccumulateMouseScrollSystem {
mut:
	wheel ecs.MessageReader[MouseWheel]
	acc   ecs.ResMut[AccumulatedMouseScroll]
}

// run sums the frame's scrolls.
pub fn (mut s AccumulateMouseScrollSystem) run() ! {
	mut d := math.Vec2{}
	mut unit := MouseScrollUnit.line
	for m in s.wheel.read() {
		if m.unit == .pixel {
			unit = .pixel
			d = math.vec2(d.x + m.x / scroll_unit_conversion_factor, d.y +
				m.y / scroll_unit_conversion_factor)
		} else {
			d = math.vec2(d.x + m.x, d.y + m.y)
		}
	}
	cur := s.acc.get()
	if cur.delta != d || cur.unit != unit {
		mut acc := s.acc.get_mut()
		acc.delta = d
		acc.unit = unit
	}
}
