@[has_globals]
module sdl

// The web's loop (Phase 12, docs/phases/phase-12-platform-breadth.md §3.4):
// the browser owns the main loop, so `run` hands the runner's turns to it
// (tools/platform.vsh web builds this; tools/web/main.c is the entry).
import volery.pkg.app
import volery.internal.sdl3
import log

$if wasm32_emscripten {
	#include <emscripten.h>
}

fn C.emscripten_set_main_loop_arg(func voidptr, arg voidptr, fps i32, simulate_infinite_loop i32)
fn C.emscripten_cancel_main_loop()

// volery_web_runner keeps the web runner reachable for the collector: the
// browser holds the main-loop argument in JavaScript, where Boehm cannot
// see it, and a global is a root.
__global volery_web_runner = &Runner(unsafe { nil })

// volery_web_in_frame is set while `web_frame` runs. A panic in a frame
// calls `exit`, which on the web unwinds the frame but keeps the browser
// loop going; the next frame finds the flag still set and stops the loop
// instead of running (and failing) again.
__global volery_web_in_frame = false

// run_web starts the runner and hands its turns to the browser
// (`emscripten_set_main_loop_arg`, one call of `web_frame` per animation
// frame), as winit's web backend does for Bevy. It does not return: the
// call unwinds `main` with emscripten's `unwind` exception and leaves its
// stack in place, so the app on `main`'s stack stays valid.
fn run_web(mut a app.App, settings SdlSettings, surfaces bool, script ?ScriptedInput, gamepads &SdlGamepads) app.AppExit {
	mut r := Runner.new(mut a, settings, surfaces, script, gamepads)
	r.init() or {
		log.error(err.msg())
		r.quit()
		return app.AppExit.error()
	}
	volery_web_runner = r
	C.emscripten_set_main_loop_arg(voidptr(web_frame), voidptr(r), 0, 1)
	return app.AppExit.success()
}

// web_frame is one turn of the browser's loop: collect garbage, apply the
// pending SDL events, iterate. Boehm collects only here, between frames
// (tools/web/main.c disables it before `main`): the conservative scan sees
// the shadow stack and globals but not wasm locals, so a collection in
// the middle of a frame could free objects only a local still holds.
fn web_frame(arg voidptr) {
	mut r := unsafe { &Runner(arg) }
	if volery_web_in_frame {
		C.emscripten_cancel_main_loop()
		log.error('the previous frame did not finish (a panic or exit); stopping the main loop')
		return
	}
	volery_web_in_frame = true
	gc_enable()
	gc_collect()
	gc_disable()
	mut ev := sdl3.Event{}
	for sdl3.poll_event(mut ev) {
		r.event(&ev)
	}
	if exit := r.iterate() {
		C.emscripten_cancel_main_loop()
		r.quit()
		volery_web_runner = unsafe { nil }
		log.info('app exited: ${exit}')
	}
	volery_web_in_frame = false
}
