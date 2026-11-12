// volery.pkg.sys.sdl3: thin bindings to SDL 3.4 (D2). Only `volery.pkg.sdl` and
// `volery.pkg.audio` may import this module (docs/modules.md allowlist).
//
// Written here because vlang/sdl (branch 3.4.0) does not compile on the
// pinned V; see spikes/sdl3_sokol/README.md. Every C `int` is declared as
// `i32`: V's `int` is 64-bit on the pinned compiler, and that mismatch is
// what breaks vlang/sdl's callbacks.
//
// SDL3 comes from pkg-config (Homebrew on macOS, a source build on Linux)
// or, on Windows, from the release archive at $SDL3_DIR.
module sdl3

$if windows {
	// An SDL3 release archive at $SDL3_DIR: the VC zip's SDL3-<version>/
	// (lib/x64) or the mingw tarball's x86_64-w64-mingw32/ (lib). SDL3.dll
	// must be on PATH or next to the program.
	#flag windows -I $env('SDL3_DIR')/include
	#flag windows -L $env('SDL3_DIR')/lib/x64
	#flag windows -L $env('SDL3_DIR')/lib
	#flag windows -lSDL3
} $else {
	#pkgconfig --cflags --libs sdl3
}

#include <SDL3/SDL.h>

pub const init_audio = u32(C.SDL_INIT_AUDIO)
pub const init_video = u32(C.SDL_INIT_VIDEO)
pub const init_joystick = u32(C.SDL_INIT_JOYSTICK)
pub const init_gamepad = u32(C.SDL_INIT_GAMEPAD)
pub const init_events = u32(C.SDL_INIT_EVENTS)

fn C.SDL_Init(flags u32) bool
fn C.SDL_Quit()
fn C.SDL_GetError() &char
fn C.SDL_GetVersion() i32
fn C.SDL_SetHint(name &char, value &char) bool
fn C.SDL_free(mem voidptr)

// init initialises the given subsystems (`init_video | init_audio`).
pub fn init(flags u32) bool {
	return C.SDL_Init(flags)
}

// quit shuts every subsystem down.
pub fn quit() {
	C.SDL_Quit()
}

// get_error returns the message of the last failed SDL call.
pub fn get_error() string {
	return unsafe { cstring_to_vstring(C.SDL_GetError()) }
}

// get_version returns the linked SDL version as major * 1000000 + minor *
// 1000 + micro.
pub fn get_version() int {
	return C.SDL_GetVersion()
}

// set_hint sets a configuration hint, such as `SDL_AUDIO_DRIVER`.
pub fn set_hint(name string, value string) bool {
	return C.SDL_SetHint(&char(name.str), &char(value.str))
}

// take_string copies an SDL-allocated C string and frees it.
fn take_string(s &char) string {
	if s == unsafe { nil } {
		return ''
	}
	out := unsafe { cstring_to_vstring(s) }
	C.SDL_free(s)
	return out
}
