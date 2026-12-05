// Window operations SDL3 lacks (volery_sdl_platform.c): drag move and drag
// resize as winit does them, and CAMetalLayer opacity.
module sdl3

#flag darwin -lobjc
#flag linux -ldl
#include "@DIR/volery_sdl_platform.c"

fn C.volery_sdl_drag_move(window &C.SDL_Window) bool
fn C.volery_sdl_drag_resize(window &C.SDL_Window, direction i32) bool
fn C.volery_sdl_set_layer_opaque(layer voidptr, opaque bool)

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
