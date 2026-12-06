module main

$if wasm32_emscripten {
	#include <emscripten.h>
}

fn C.emscripten_run_script_int(script &char) int

// pointer_lock_state is, on the web, 1 while the browser holds the pointer
// lock and 0 without it; -1 elsewhere. Esc on the web releases the lock
// without the game seeing the key, so the game watches the lock instead. The
// lock arrives a little after the click that asks for it (the browser grants
// it in a later event), so only a lock that was seen and is gone counts.
fn pointer_lock_state() int {
	$if wasm32_emscripten {
		return C.emscripten_run_script_int(c'document.pointerLockElement ? 1 : 0')
	}
	return -1
}

// pointer_lock_lost reports that the browser let go of a pointer lock seen
// earlier.
fn (mut g Game) pointer_lock_lost() bool {
	match pointer_lock_state() {
		1 {
			g.lock_seen = true
		}
		0 {
			if g.lock_seen {
				g.lock_seen = false
				return true
			}
		}
		else {}
	}
	return false
}
