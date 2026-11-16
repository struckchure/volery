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
pub union C.SDL_Event {
pub mut:
	type    u32
	common  C.SDL_CommonEvent
	window  C.SDL_WindowEvent
	key     C.SDL_KeyboardEvent
	gdevice C.SDL_GamepadDeviceEvent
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
pub const event_window_close_requested = u32(C.SDL_EVENT_WINDOW_CLOSE_REQUESTED)
pub const event_window_pixel_size_changed = u32(C.SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED)
pub const event_key_down = u32(C.SDL_EVENT_KEY_DOWN)
pub const event_key_up = u32(C.SDL_EVENT_KEY_UP)
pub const event_gamepad_added = u32(C.SDL_EVENT_GAMEPAD_ADDED)
pub const event_gamepad_removed = u32(C.SDL_EVENT_GAMEPAD_REMOVED)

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
