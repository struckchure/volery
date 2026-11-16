// Gamepads.
module sdl3

@[typedef]
pub struct C.SDL_Gamepad {}

// Gamepad is an opened gamepad.
pub type Gamepad = C.SDL_Gamepad

fn C.SDL_HasGamepad() bool
fn C.SDL_GetGamepads(count &i32) &u32
fn C.SDL_OpenGamepad(id u32) &C.SDL_Gamepad
fn C.SDL_CloseGamepad(gamepad &C.SDL_Gamepad)
fn C.SDL_GetGamepadName(gamepad &C.SDL_Gamepad) &char
fn C.SDL_GetGamepadAxis(gamepad &C.SDL_Gamepad, axis i32) i16
fn C.SDL_GetGamepadButton(gamepad &C.SDL_Gamepad, button i32) bool

// has_gamepad reports whether any gamepad is connected.
pub fn has_gamepad() bool {
	return C.SDL_HasGamepad()
}

// get_gamepads returns the instance ids of the connected gamepads.
pub fn get_gamepads() []u32 {
	mut count := i32(0)
	ids := C.SDL_GetGamepads(&count)
	if ids == unsafe { nil } {
		return []
	}
	mut out := []u32{cap: int(count)}
	for i in 0 .. int(count) {
		out << unsafe { ids[i] }
	}
	C.SDL_free(ids)
	return out
}

// open_gamepad opens a gamepad by instance id; nil on failure.
pub fn open_gamepad(id u32) &Gamepad {
	return C.SDL_OpenGamepad(id)
}

// close_gamepad closes a gamepad.
pub fn close_gamepad(gamepad &Gamepad) {
	C.SDL_CloseGamepad(gamepad)
}

// get_gamepad_name returns the gamepad's name.
pub fn get_gamepad_name(gamepad &Gamepad) string {
	n := C.SDL_GetGamepadName(gamepad)
	return if n == unsafe { nil } { '' } else { unsafe { cstring_to_vstring(n) } }
}

// get_gamepad_axis reads an axis (SDL_GamepadAxis value), -32768 to 32767.
pub fn get_gamepad_axis(gamepad &Gamepad, axis int) i16 {
	return C.SDL_GetGamepadAxis(gamepad, i32(axis))
}

// get_gamepad_button reads a button (SDL_GamepadButton value).
pub fn get_gamepad_button(gamepad &Gamepad, button int) bool {
	return C.SDL_GetGamepadButton(gamepad, i32(button))
}
