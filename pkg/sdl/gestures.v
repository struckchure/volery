module sdl

import volery.pkg.ecs
import volery.pkg.input
import volery.internal.sdl3
import volery.pkg.math

// Gestures (Bevy forwards winit's): pinch from SDL's pinch events, the
// others from the platform gesture queue (macOS trackpad rotation and
// double tap; iOS recognizers). Like Bevy's, the messages carry no window.

// apply_pinch writes a `PinchGesture` for an SDL pinch update: SDL gives
// the scale change since the last update, winit (and Bevy) the
// magnification delta, positive to zoom in.
fn apply_pinch(mut w ecs.World, ev &sdl3.Event) bool {
	t := unsafe { ev.type }
	if t == sdl3.event_pinch_begin || t == sdl3.event_pinch_end {
		return true
	}
	if t != sdl3.event_pinch_update {
		return false
	}
	w.write_message(input.PinchGesture{unsafe { ev.pinch.scale } - 1})
	return true
}

// drain_gestures writes the queued platform gestures as messages.
fn drain_gestures(mut w ecs.World) {
	for {
		kind, x, y := sdl3.take_gesture() or { return }
		match kind {
			sdl3.gesture_rotation { w.write_message(input.RotationGesture{x}) }
			sdl3.gesture_double_tap { w.write_message(input.DoubleTapGesture{}) }
			sdl3.gesture_pan { w.write_message(input.PanGesture{math.vec2(x, y)}) }
			else {}
		}
	}
}

// ScriptPinch pinches with a scale change (> 1 zooms in), as SDL reports it.
pub struct ScriptPinch {
pub:
	scale f32 = 1
}

// ScriptRotation rotates by `degrees`, counterclockwise positive.
pub struct ScriptRotation {
pub:
	degrees f32
}

// ScriptDoubleTap double-taps.
pub struct ScriptDoubleTap {}

// ScriptPan pans by `delta` pixels.
pub struct ScriptPan {
pub:
	delta math.Vec2
}

// push_gesture_script plays a scripted gesture: pinches through SDL's
// event queue, the rest through the platform gesture queue.
fn push_gesture_script(ev ScriptEvent, window_id u32) {
	match ev {
		ScriptPinch {
			mut e := sdl3.Event{}
			unsafe {
				e.type = sdl3.event_pinch_update
				e.pinch.scale = ev.scale
				e.pinch.windowID = window_id
			}
			sdl3.push_event(&e)
		}
		ScriptRotation {
			sdl3.push_gesture(sdl3.gesture_rotation, ev.degrees, 0)
		}
		ScriptDoubleTap {
			sdl3.push_gesture(sdl3.gesture_double_tap, 0, 0)
		}
		ScriptPan {
			sdl3.push_gesture(sdl3.gesture_pan, ev.delta.x, ev.delta.y)
		}
		else {}
	}
}
