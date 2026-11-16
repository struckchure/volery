module input

import volery.pkg.ecs
import volery.pkg.math

// TouchPhase is the stage of a touch (Bevy's `TouchPhase`).
pub enum TouchPhase {
	started
	moved
	ended
	canceled
}

// str gives Bevy's name.
pub fn (p TouchPhase) str() string {
	return match p {
		.started { 'Started' }
		.moved { 'Moved' }
		.ended { 'Ended' }
		.canceled { 'Canceled' }
	}
}

// ForceCalibrated is a touch force with the device's maximum (Bevy's
// `ForceTouch::Calibrated`; iOS).
pub struct ForceCalibrated {
pub:
	force              f64
	max_possible_force f64
	altitude_angle     ?f64
}

// ForceNormalized is a touch force in [0, 1] (Bevy's
// `ForceTouch::Normalized`).
pub struct ForceNormalized {
pub:
	value f64
}

// ForceTouch is the pressure of a touch (Bevy's `ForceTouch`).
pub type ForceTouch = ForceCalibrated | ForceNormalized

fn debug_force(f ?ForceTouch) string {
	if v := f {
		return match v {
			ForceCalibrated {
				angle := if a := v.altitude_angle { 'Some(${a})' } else { 'None' }
				'Some(Calibrated { force: ${v.force}, max_possible_force: ${v.max_possible_force}, altitude_angle: ${angle} })'
			}
			ForceNormalized {
				'Some(Normalized(${v.value}))'
			}
		}
	}
	return 'None'
}

// TouchInput is one touch event (Bevy's `TouchInput`).
pub struct TouchInput {
pub:
	phase    TouchPhase
	position math.Vec2 // logical pixels, from the window's top left
	window   ecs.Entity
	force    ?ForceTouch
	id       u64 // the finger, stable from start to end
}

// str prints like Bevy's `Debug`.
pub fn (t TouchInput) str() string {
	return 'TouchInput { phase: ${t.phase}, position: ${debug_vec2(t.position)}, window: ${t.window}, force: ${debug_force(t.force)}, id: ${t.id} }'
}

// Touch is the state of one finger (Bevy's `Touch`).
pub struct Touch {
pub mut:
	id                u64
	start_position    math.Vec2
	start_force       ?ForceTouch
	previous_position math.Vec2
	previous_force    ?ForceTouch
	position          math.Vec2
	force             ?ForceTouch
}

// Touch.from_input starts a touch at an event's position.
pub fn Touch.from_input(t TouchInput) Touch {
	return Touch{
		id:                t.id
		start_position:    t.position
		start_force:       t.force
		previous_position: t.position
		previous_force:    t.force
		position:          t.position
		force:             t.force
	}
}

// delta is the movement since the previous frame.
pub fn (t &Touch) delta() math.Vec2 {
	return math.vec2(t.position.x - t.previous_position.x, t.position.y - t.previous_position.y)
}

// distance is the movement since the touch started.
pub fn (t &Touch) distance() math.Vec2 {
	return math.vec2(t.position.x - t.start_position.x, t.position.y - t.start_position.y)
}

// str prints like Bevy's `Debug`.
pub fn (t Touch) str() string {
	return 'Touch { id: ${t.id}, start_position: ${debug_vec2(t.start_position)}, start_force: ${debug_force(t.start_force)}, previous_position: ${debug_vec2(t.previous_position)}, previous_force: ${debug_force(t.previous_force)}, position: ${debug_vec2(t.position)}, force: ${debug_force(t.force)} }'
}

// Touches is the state of every finger (Bevy's `Touches`): pressed, and
// just pressed, released or canceled this frame. Iteration follows
// insertion order.
pub struct Touches {
mut:
	pressed       map[u64]Touch
	just_pressed  map[u64]Touch
	just_released map[u64]Touch
	just_canceled map[u64]Touch
}

// iter returns the pressed touches.
pub fn (t &Touches) iter() []Touch {
	return t.pressed.values()
}

// get_pressed returns a pressed touch.
pub fn (t &Touches) get_pressed(id u64) ?Touch {
	return t.pressed[id] or { return none }
}

// any_just_pressed reports whether a touch started this frame.
pub fn (t &Touches) any_just_pressed() bool {
	return t.just_pressed.len > 0
}

// release ends a pressed touch.
pub fn (mut t Touches) release(id u64) {
	if touch := t.pressed[id] {
		t.pressed.delete(id)
		t.just_released[id] = touch
	}
}

// release_all ends every pressed touch.
pub fn (mut t Touches) release_all() {
	for id, touch in t.pressed {
		t.just_released[id] = touch
	}
	t.pressed.clear()
}

// just_pressed reports whether touch `id` started this frame.
pub fn (t &Touches) just_pressed(id u64) bool {
	return id in t.just_pressed
}

// clear_just_pressed forgets that `id` just started; true if it had.
pub fn (mut t Touches) clear_just_pressed(id u64) bool {
	if id in t.just_pressed {
		t.just_pressed.delete(id)
		return true
	}
	return false
}

// iter_just_pressed returns the touches that started this frame.
pub fn (t &Touches) iter_just_pressed() []Touch {
	return t.just_pressed.values()
}

// get_released returns a touch that ended this frame.
pub fn (t &Touches) get_released(id u64) ?Touch {
	return t.just_released[id] or { return none }
}

// any_just_released reports whether a touch ended this frame.
pub fn (t &Touches) any_just_released() bool {
	return t.just_released.len > 0
}

// just_released reports whether touch `id` ended this frame.
pub fn (t &Touches) just_released(id u64) bool {
	return id in t.just_released
}

// clear_just_released forgets that `id` just ended; true if it had.
pub fn (mut t Touches) clear_just_released(id u64) bool {
	if id in t.just_released {
		t.just_released.delete(id)
		return true
	}
	return false
}

// iter_just_released returns the touches that ended this frame.
pub fn (t &Touches) iter_just_released() []Touch {
	return t.just_released.values()
}

// any_just_canceled reports whether a touch was canceled this frame.
pub fn (t &Touches) any_just_canceled() bool {
	return t.just_canceled.len > 0
}

// just_canceled reports whether touch `id` was canceled this frame.
pub fn (t &Touches) just_canceled(id u64) bool {
	return id in t.just_canceled
}

// clear_just_canceled forgets that `id` was canceled; true if it was.
pub fn (mut t Touches) clear_just_canceled(id u64) bool {
	if id in t.just_canceled {
		t.just_canceled.delete(id)
		return true
	}
	return false
}

// iter_just_canceled returns the touches canceled this frame.
pub fn (t &Touches) iter_just_canceled() []Touch {
	return t.just_canceled.values()
}

// first_pressed_position returns the position of a pressed touch, if any.
pub fn (t &Touches) first_pressed_position() ?math.Vec2 {
	for _, touch in t.pressed {
		return touch.position
	}
	return none
}

// clear forgets this frame's starts, ends and cancels.
pub fn (mut t Touches) clear() {
	t.just_pressed.clear()
	t.just_released.clear()
	t.just_canceled.clear()
}

// reset_all forgets every touch.
pub fn (mut t Touches) reset_all() {
	t.pressed.clear()
	t.clear()
}

// process_touch_event applies one event (Bevy's `process_touch_event`).
pub fn (mut t Touches) process_touch_event(e TouchInput) {
	match e.phase {
		.started {
			t.pressed[e.id] = Touch.from_input(e)
			t.just_pressed[e.id] = Touch.from_input(e)
		}
		.moved {
			if old := t.pressed[e.id] {
				// previous_* are updated once a frame, not per event
				// (bevy#12442).
				mut n := old
				n.position = e.position
				n.force = e.force
				t.pressed[e.id] = n
			}
		}
		.ended {
			if old := t.pressed[e.id] {
				t.pressed.delete(e.id)
				t.just_released[e.id] = old
			} else {
				t.just_released[e.id] = Touch.from_input(e)
			}
		}
		.canceled {
			if old := t.pressed[e.id] {
				t.pressed.delete(e.id)
				t.just_canceled[e.id] = old
			} else {
				t.just_canceled[e.id] = Touch.from_input(e)
			}
		}
	}
}

// begin_frame copies each pressed touch's position and force to its
// previous ones (the once-a-frame step of Bevy's
// `touch_screen_input_system`).
pub fn (mut t Touches) begin_frame() {
	for id, touch in t.pressed {
		mut n := touch
		n.previous_position = touch.position
		n.previous_force = touch.force
		t.pressed[id] = n
	}
}

// TouchScreenInputSystem updates `Touches` from `TouchInput` (Bevy's
// `touch_screen_input_system`).
pub struct TouchScreenInputSystem {
mut:
	touches ecs.ResMut[Touches]
	inputs  ecs.MessageReader[TouchInput]
}

// run applies the frame's touch messages.
pub fn (mut s TouchScreenInputSystem) run() ! {
	cur := s.touches.get()
	if cur.just_pressed.len > 0 || cur.just_released.len > 0 || cur.just_canceled.len > 0 {
		mut t := s.touches.get_mut()
		t.clear()
	}
	msgs := s.inputs.read()
	if msgs.len == 0 {
		return
	}
	mut t := s.touches.get_mut()
	t.begin_frame()
	for m in msgs {
		t.process_touch_event(m)
	}
}
