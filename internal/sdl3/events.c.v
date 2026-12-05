// Events. SDL_Event is a C union; only the members the engine reads are
// declared, and the header supplies the size.
module sdl3

@[typedef]
pub struct C.SDL_CommonEvent {
pub mut:
	type      u32
	timestamp u64
}

@[typedef]
pub struct C.SDL_WindowEvent {
pub mut:
	type      u32
	timestamp u64
	windowID  u32
	data1     i32
	data2     i32
}

@[typedef]
pub struct C.SDL_KeyboardEvent {
pub mut:
	type      u32
	timestamp u64
	windowID  u32
	which     u32
	scancode  u32
	key       u32
	mod       u16
	down      bool
	repeat    bool
}

@[typedef]
pub struct C.SDL_GamepadDeviceEvent {
pub mut:
	type      u32
	timestamp u64
	which     u32
}

@[typedef]
pub struct C.SDL_GamepadAxisEvent {
pub mut:
	type      u32
	timestamp u64
	which     u32
	axis      u8
	value     i16
}

@[typedef]
pub struct C.SDL_GamepadButtonEvent {
pub mut:
	type      u32
	timestamp u64
	which     u32
	button    u8
	down      bool
}

@[typedef]
pub struct C.SDL_PinchFingerEvent {
pub mut:
	type      u32
	timestamp u64
	scale     f32
	windowID  u32
}

@[typedef]
pub union C.SDL_Event {
pub mut:
	type    u32
	common  C.SDL_CommonEvent
	window  C.SDL_WindowEvent
	key     C.SDL_KeyboardEvent
	gdevice C.SDL_GamepadDeviceEvent
	gaxis   C.SDL_GamepadAxisEvent
	gbutton C.SDL_GamepadButtonEvent
	pinch   C.SDL_PinchFingerEvent
	motion  C.SDL_MouseMotionEvent
	button  C.SDL_MouseButtonEvent
	wheel   C.SDL_MouseWheelEvent
	text    C.SDL_TextInputEvent
	tfinger C.SDL_TouchFingerEvent
	drop    C.SDL_DropEvent
	user    C.SDL_UserEvent
}

// Event is one SDL event; read `type` first, then the matching member.
pub type Event = C.SDL_Event

pub const event_quit = u32(C.SDL_EVENT_QUIT)
pub const event_will_enter_background = u32(C.SDL_EVENT_WILL_ENTER_BACKGROUND)
pub const event_did_enter_background = u32(C.SDL_EVENT_DID_ENTER_BACKGROUND)
pub const event_will_enter_foreground = u32(C.SDL_EVENT_WILL_ENTER_FOREGROUND)
pub const event_did_enter_foreground = u32(C.SDL_EVENT_DID_ENTER_FOREGROUND)
pub const event_window_close_requested = u32(C.SDL_EVENT_WINDOW_CLOSE_REQUESTED)
pub const event_window_pixel_size_changed = u32(C.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED)
pub const event_key_down = u32(C.SDL_EVENT_KEY_DOWN)
pub const event_key_up = u32(C.SDL_EVENT_KEY_UP)
pub const event_gamepad_added = u32(C.SDL_EVENT_GAMEPAD_ADDED)
pub const event_gamepad_removed = u32(C.SDL_EVENT_GAMEPAD_REMOVED)
pub const event_pinch_begin = u32(C.SDL_EVENT_PINCH_BEGIN)
pub const event_pinch_update = u32(C.SDL_EVENT_PINCH_UPDATE)
pub const event_pinch_end = u32(C.SDL_EVENT_PINCH_END)
pub const event_gamepad_axis_motion = u32(C.SDL_EVENT_GAMEPAD_AXIS_MOTION)
pub const event_gamepad_button_down = u32(C.SDL_EVENT_GAMEPAD_BUTTON_DOWN)
pub const event_gamepad_button_up = u32(C.SDL_EVENT_GAMEPAD_BUTTON_UP)

// Event-type range starts, for sorting events into classes (display,
// keyboard and mouse device changes, joysticks and gamepads, audio,
// sensors, pens, cameras, render, user).
pub const event_display_first = u32(C.SDL_EVENT_DISPLAY_FIRST)
pub const event_display_last = u32(C.SDL_EVENT_DISPLAY_LAST)
pub const event_keymap_changed = u32(C.SDL_EVENT_KEYMAP_CHANGED)
pub const event_keyboard_added = u32(C.SDL_EVENT_KEYBOARD_ADDED)
pub const event_keyboard_removed = u32(C.SDL_EVENT_KEYBOARD_REMOVED)
pub const event_mouse_added = u32(C.SDL_EVENT_MOUSE_ADDED)
pub const event_mouse_removed = u32(C.SDL_EVENT_MOUSE_REMOVED)
pub const event_joystick_axis_motion = u32(C.SDL_EVENT_JOYSTICK_AXIS_MOTION)
pub const event_audio_device_added = u32(C.SDL_EVENT_AUDIO_DEVICE_ADDED)
pub const event_pen_proximity_in = u32(C.SDL_EVENT_PEN_PROXIMITY_IN)
pub const event_camera_device_added = u32(C.SDL_EVENT_CAMERA_DEVICE_ADDED)
pub const event_private0 = u32(C.SDL_EVENT_PRIVATE0)

fn C.SDL_PollEvent(event &C.SDL_Event) bool
fn C.SDL_PushEvent(event &C.SDL_Event) bool

// poll_event takes the next pending event into `event`; false when none.
pub fn poll_event(mut event Event) bool {
	return C.SDL_PollEvent(&event)
}

// push_event adds an event to the queue.
pub fn push_event(event &Event) bool {
	return C.SDL_PushEvent(event)
}

// push_user_event queues an `SDL_EVENT_USER` event with `code`, waking a
// thread blocked in `wait_event_timeout`. Safe from any thread.
pub fn push_user_event(code int) bool {
	mut ev := Event{}
	unsafe {
		ev.user.type = event_user
		ev.user.code = i32(code)
	}
	return C.SDL_PushEvent(&ev)
}
