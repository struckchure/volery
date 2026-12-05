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
fn C.SDL_GetGamepadVendor(gamepad &C.SDL_Gamepad) u16
fn C.SDL_GetGamepadProduct(gamepad &C.SDL_Gamepad) u16
fn C.SDL_GetGamepadID(gamepad &C.SDL_Gamepad) u32
fn C.SDL_RumbleGamepad(gamepad &C.SDL_Gamepad, low u16, high u16, duration_ms u32) bool
fn C.SDL_OpenJoystick(id u32) voidptr
fn C.SDL_CloseJoystick(joystick voidptr)
fn C.SDL_SetJoystickVirtualAxis(joystick voidptr, axis i32, value i16) bool
fn C.SDL_SetJoystickVirtualButton(joystick voidptr, button i32, down bool) bool
fn C.volery_sdl_attach_virtual_gamepad(name &char, vendor u16, product u16) u32
fn C.volery_sdl_detach_virtual_gamepad(id u32) bool
fn C.volery_sdl_virtual_rumble_state(id u32, low &u16, high &u16) i32

#include "@DIR/volery_sdl_virtual.c"

// SDL_GamepadButton values.
pub const gamepad_button_south = 0
pub const gamepad_button_east = 1
pub const gamepad_button_west = 2
pub const gamepad_button_north = 3
pub const gamepad_button_back = 4
pub const gamepad_button_guide = 5
pub const gamepad_button_start = 6
pub const gamepad_button_left_stick = 7
pub const gamepad_button_right_stick = 8
pub const gamepad_button_left_shoulder = 9
pub const gamepad_button_right_shoulder = 10
pub const gamepad_button_dpad_up = 11
pub const gamepad_button_dpad_down = 12
pub const gamepad_button_dpad_left = 13
pub const gamepad_button_dpad_right = 14
pub const gamepad_button_count = int(C.SDL_GAMEPAD_BUTTON_COUNT)

// SDL_GamepadAxis values; triggers range 0 to 32767, sticks -32768 to 32767
// with +Y down.
pub const gamepad_axis_leftx = 0
pub const gamepad_axis_lefty = 1
pub const gamepad_axis_rightx = 2
pub const gamepad_axis_righty = 3
pub const gamepad_axis_left_trigger = 4
pub const gamepad_axis_right_trigger = 5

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

// get_gamepad_vendor returns the USB vendor id, 0 if unknown.
pub fn get_gamepad_vendor(gamepad &Gamepad) u16 {
	return C.SDL_GetGamepadVendor(gamepad)
}

// get_gamepad_product returns the USB product id, 0 if unknown.
pub fn get_gamepad_product(gamepad &Gamepad) u16 {
	return C.SDL_GetGamepadProduct(gamepad)
}

// rumble_gamepad drives the low-frequency (strong) and high-frequency
// (weak) motors for `duration_ms`, replacing any rumble in progress; 0 and
// 0 stop it. False when the gamepad has no rumble.
pub fn rumble_gamepad(gamepad &Gamepad, low u16, high u16, duration_ms u32) bool {
	return C.SDL_RumbleGamepad(gamepad, low, high, duration_ms)
}

// VirtualGamepad is a scripted gamepad: an SDL virtual joystick whose state
// changes come back as ordinary gamepad events.
pub struct VirtualGamepad {
pub:
	id u32
mut:
	joystick voidptr
}

// attach_virtual_gamepad adds a virtual gamepad with every standard button
// and axis; none if SDL refuses.
pub fn attach_virtual_gamepad(name string, vendor u16, product u16) ?VirtualGamepad {
	id := C.volery_sdl_attach_virtual_gamepad(&char(name.str), vendor, product)
	if id == 0 {
		return none
	}
	js := C.SDL_OpenJoystick(id)
	if js == unsafe { nil } {
		C.volery_sdl_detach_virtual_gamepad(id)
		return none
	}
	return VirtualGamepad{
		id:       id
		joystick: js
	}
}

// set_button presses or releases an SDL_GamepadButton.
pub fn (v &VirtualGamepad) set_button(button int, down bool) bool {
	return C.SDL_SetJoystickVirtualButton(v.joystick, i32(button), down)
}

// set_axis sets an SDL_GamepadAxis.
pub fn (v &VirtualGamepad) set_axis(axis int, value i16) bool {
	return C.SDL_SetJoystickVirtualAxis(v.joystick, i32(axis), value)
}

// rumble returns the last rumble SDL sent this gamepad (low, high) and how
// many times it was sent.
pub fn (v &VirtualGamepad) rumble() (u16, u16, int) {
	mut low := u16(0)
	mut high := u16(0)
	calls := C.volery_sdl_virtual_rumble_state(v.id, &low, &high)
	return low, high, int(calls)
}

// detach removes the virtual gamepad.
pub fn (mut v VirtualGamepad) detach() {
	if v.joystick != unsafe { nil } {
		C.SDL_CloseJoystick(v.joystick)
		v.joystick = unsafe { nil }
	}
	C.volery_sdl_detach_virtual_gamepad(v.id)
}
