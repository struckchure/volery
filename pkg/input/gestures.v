module input

import volery.pkg.math

// PinchGesture is a two-finger pinch on a touchpad, positive to zoom in
// (Bevy's `PinchGesture`; macOS and iOS).
pub struct PinchGesture {
pub:
	value f32
}

// str prints like Bevy's `Debug`.
pub fn (g PinchGesture) str() string {
	return 'PinchGesture(${debug_f32(g.value)})'
}

// RotationGesture is a two-finger rotation in degrees (winit's unit),
// positive anticlockwise (Bevy's `RotationGesture`; macOS and iOS).
pub struct RotationGesture {
pub:
	value f32
}

// str prints like Bevy's `Debug`.
pub fn (g RotationGesture) str() string {
	return 'RotationGesture(${debug_f32(g.value)})'
}

// DoubleTapGesture is a double tap (Bevy's `DoubleTapGesture`).
pub struct DoubleTapGesture {}

// str prints like Bevy's `Debug`.
pub fn (g DoubleTapGesture) str() string {
	return 'DoubleTapGesture'
}

// PanGesture is a pan, in pixels (Bevy's `PanGesture`; iOS).
pub struct PanGesture {
pub:
	value math.Vec2
}

// str prints like Bevy's `Debug`.
pub fn (g PanGesture) str() string {
	return 'PanGesture(${debug_vec2(g.value)})'
}
