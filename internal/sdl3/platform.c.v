// Window operations SDL3 lacks (volery_sdl_platform.c): drag move and drag
// resize as winit does them, and CAMetalLayer opacity.
module sdl3

#flag darwin -lobjc
#flag linux -ldl
#flag -I @DIR
// Built by V as their own objects; the generated C sees only the header.
#flag @DIR/volery_sdl_platform.o
#flag @DIR/volery_sdl_virtual.o
#include "volery_sdl_platform.h"

fn C.volery_sdl_drag_move(window &C.SDL_Window) bool
fn C.volery_sdl_drag_resize(window &C.SDL_Window, direction i32) bool
fn C.volery_sdl_set_layer_opaque(layer voidptr, opaque bool)
fn C.volery_sdl_set_layer_display_sync(layer voidptr, sync bool)
fn C.volery_sdl_pool_push() voidptr
fn C.volery_sdl_pool_pop(pool voidptr)
fn C.volery_sdl_install_gesture_monitor()
fn C.volery_sdl_push_gesture(kind i32, x f32, y f32)
fn C.volery_sdl_take_gesture(kind &i32, x &f32, y &f32) bool

// Gesture kinds in the platform gesture queue.
pub const gesture_rotation = 1 // x: degrees, counterclockwise positive
pub const gesture_double_tap = 2
pub const gesture_pan = 3 // x, y: pixels

// install_gesture_monitor starts reporting the trackpad's rotation and
// double-tap gestures (macOS; no-op elsewhere).
pub fn install_gesture_monitor() {
	C.volery_sdl_install_gesture_monitor()
}

// push_gesture queues a gesture (platform code; scripts and tests).
pub fn push_gesture(kind int, x f32, y f32) {
	C.volery_sdl_push_gesture(i32(kind), x, y)
}

// take_gesture pops the oldest queued gesture: kind, x, y.
pub fn take_gesture() ?(int, f32, f32) {
	mut kind := i32(0)
	mut x := f32(0)
	mut y := f32(0)
	if !C.volery_sdl_take_gesture(&kind, &x, &y) {
		return none
	}
	return int(kind), x, y
}

// drag_move starts moving the window with the pressed left button (macOS,
// Windows, X11); false where the platform cannot (Wayland).
pub fn drag_move(window &Window) bool {
	return C.volery_sdl_drag_move(window)
}

// drag_resize starts resizing the window from edge or corner `direction`
// (Bevy's `CompassOctant` index) with the pressed left button (Windows,
// X11); false where the platform cannot (macOS, Wayland).
pub fn drag_resize(window &Window, direction int) bool {
	return C.volery_sdl_drag_resize(window, i32(direction))
}

// set_layer_opaque sets a CAMetalLayer's `opaque` (macOS); no-op elsewhere.
pub fn set_layer_opaque(layer voidptr, opaque bool) {
	C.volery_sdl_set_layer_opaque(layer, opaque)
}

// set_layer_display_sync sets a CAMetalLayer's `displaySyncEnabled`
// (macOS): false presents without waiting for the display. No-op elsewhere.
pub fn set_layer_display_sync(layer voidptr, sync bool) {
	C.volery_sdl_set_layer_display_sync(layer, sync)
}

// pool_push opens an autorelease pool (Apple; nil elsewhere): the runner
// wraps each frame in one, as an AppKit run loop would.
pub fn pool_push() voidptr {
	return C.volery_sdl_pool_push()
}

// pool_pop drains and closes the pool `pool_push` returned.
pub fn pool_pop(pool voidptr) {
	C.volery_sdl_pool_pop(pool)
}
