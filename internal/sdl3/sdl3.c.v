// volery.internal.sdl3: thin bindings to SDL 3.4 (D2). Only `volery.sdl` and
// `volery.audio` may import this module (docs/modules.md allowlist).
//
// Written here because vlang/sdl (branch 3.4.0) does not compile on the
// pinned V; see spikes/sdl3_sokol/README.md. Every C `int` is declared as
// `i32`: V's `int` is 64-bit on the pinned compiler, and that mismatch is
// what breaks vlang/sdl's callbacks.
//
// Where SDL3 comes from: vendor/bin/sdl3/3.4.20/, set up by
// `v run tools/deps.vsh` (vendor/README.md). Keep the version in step with
// `sdl3_version` there.
// - macOS: the official release's SDL3.framework, found at run time through
//   an rpath.
// - iOS: the release's xcframework slices (`deps.vsh --ios`), built and
//   bundled by tools/platform.vsh.
// - Android: libSDL3.so built from the vendor/SDL submodule with the NDK
//   (`deps.vsh --android`), packed into the APK by tools/platform.vsh.
// - The web (`-os wasm32_emscripten`): a static libSDL3.a built from the
//   vendor/SDL submodule with emscripten (`deps.vsh --web`), linked by
//   tools/platform.vsh.
// - Windows: the official mingw build; SDL3.dll is in its bin/ and must be
//   next to the program or on PATH.
// - Linux: built from the vendor/SDL submodule, found through an rpath.
// - With `-d volery_system_sdl3`, or on other OSes: an installed SDL3,
//   through pkg-config or, on Windows, the release archive at $SDL3_DIR.
module sdl3

$if volery_system_sdl3 ? {
	$if windows {
		// The VC zip's SDL3-<version>/ (lib/x64) or the mingw tarball's
		// x86_64-w64-mingw32/ (lib).
		#flag windows -I $env('SDL3_DIR')/include
		#flag windows -L $env('SDL3_DIR')/lib/x64
		#flag windows -L $env('SDL3_DIR')/lib
		#flag windows -lSDL3
	} $else {
		#pkgconfig --cflags --libs sdl3
	}
} $else $if macos {
	#flag darwin -F@DIR/../../vendor/bin/sdl3/3.4.20/macos
	#flag darwin -framework SDL3
	#flag darwin -Wl,-rpath,@DIR/../../vendor/bin/sdl3/3.4.20/macos
} $else $if ios {
	// The device slice of the release's xcframework; tools/platform.vsh
	// points this at the simulator slice (ios-simulator/) for simulator
	// builds, and embeds the framework in the app bundle.
	#flag -F@DIR/../../vendor/bin/sdl3/3.4.20/ios
	#flag -framework SDL3
} $else $if android {
	// libSDL3.so built for arm64-v8a (`deps.vsh --android`);
	// tools/platform.vsh packs it into the APK beside the app's libmain.so.
	#flag -I @DIR/../../vendor/bin/sdl3/3.4.20/android-arm64/include
	#flag -L @DIR/../../vendor/bin/sdl3/3.4.20/android-arm64/lib
	#flag -lSDL3
} $else $if wasm32_emscripten {
	// A static libSDL3.a built with emscripten (`deps.vsh --web`).
	#flag -I @DIR/../../vendor/bin/sdl3/3.4.20/web/include
	#flag -L @DIR/../../vendor/bin/sdl3/3.4.20/web/lib
	#flag -lSDL3
} $else $if windows {
	#flag windows -I @DIR/../../vendor/bin/sdl3/3.4.20/windows/include
	#flag windows -L @DIR/../../vendor/bin/sdl3/3.4.20/windows/lib
	#flag windows -lSDL3
} $else $if linux {
	#flag linux -I @DIR/../../vendor/bin/sdl3/3.4.20/linux/include
	#flag linux -L @DIR/../../vendor/bin/sdl3/3.4.20/linux/lib
	#flag linux -lSDL3
	#flag linux -Wl,-rpath,@DIR/../../vendor/bin/sdl3/3.4.20/linux/lib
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
fn C.SDL_InitSubSystem(flags u32) bool
fn C.SDL_QuitSubSystem(flags u32)
fn C.SDL_WasInit(flags u32) u32
fn C.SDL_Quit()
fn C.SDL_GetError() &char
fn C.SDL_GetVersion() i32
fn C.SDL_SetHint(name &char, value &char) bool
fn C.SDL_free(mem voidptr)

// init initialises the given subsystems (`init_video | init_audio`).
pub fn init(flags u32) bool {
	return C.SDL_Init(flags)
}

// init_sub_system initialises subsystems; each successful call needs a
// matching `quit_sub_system` (SDL counts them).
pub fn init_sub_system(flags u32) bool {
	return C.SDL_InitSubSystem(flags)
}

// quit_sub_system releases subsystems initialised with `init_sub_system`.
pub fn quit_sub_system(flags u32) {
	C.SDL_QuitSubSystem(flags)
}

// was_init returns which of `flags`' subsystems are initialised (all of
// them for 0).
pub fn was_init(flags u32) u32 {
	return C.SDL_WasInit(flags)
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
