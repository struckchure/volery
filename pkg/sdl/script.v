module sdl

import os
import volery.pkg.input
import volery.pkg.window

// Scripted input (spec §3.8): synthetic SDL events pushed through
// `SDL_PushEvent` at given frames, so input examples run headless in CI
// with deterministic output. The script goes through the same SDL queue
// and conversion as real input. Set `VOLERY_INTERACTIVE=1` to ignore
// scripts and use the real devices; the bench mode ignores them too.

// ScriptKey presses or releases a key. `key` overrides the logical key's
// text; by default it follows a US layout and the scripted shift keys.
pub struct ScriptKey {
pub:
	code   input.KeyCode
	down   bool
	repeat bool
	key    string
}

// ScriptText is committed text (an IME commit when `ime_enabled`).
pub struct ScriptText {
pub:
	text string
}

// ScriptMouseButton presses or releases a mouse button.
pub struct ScriptMouseButton {
pub:
	button input.MouseButton
	down   bool
}

// ScriptMouseMotion moves the mouse to (x, y) in window coordinates, with
// relative motion (dx, dy).
pub struct ScriptMouseMotion {
pub:
	x  f32
	y  f32
	dx f32
	dy f32
}

// ScriptMouseWheel scrolls by lines.
pub struct ScriptMouseWheel {
pub:
	x f32
	y f32
}

// ScriptTouch is a finger event; x and y are normalised to [0, 1] across
// the window, as SDL's.
pub struct ScriptTouch {
pub:
	id    u64
	phase input.TouchPhase
	x     f32
	y     f32
}

// ScriptDrop drops a file on the window.
pub struct ScriptDrop {
pub:
	path string
}

// ScriptCloseRequested clicks the window's close button.
pub struct ScriptCloseRequested {}

// ScriptEvent is one synthetic event.
pub type ScriptEvent = ScriptCloseRequested
	| ScriptDoubleTap
	| ScriptDrop
	| ScriptGamepadAxis
	| ScriptGamepadButton
	| ScriptGamepadConnect
	| ScriptGamepadDisconnect
	| ScriptKey
	| ScriptMouseButton
	| ScriptMouseMotion
	| ScriptMouseWheel
	| ScriptPan
	| ScriptPinch
	| ScriptRotation
	| ScriptText
	| ScriptTouch

// ScriptStep is an event pushed before the update of frame `frame` (the
// first update is frame 0).
pub struct ScriptStep {
pub:
	frame int
	event ScriptEvent
}

// ScriptedInput is a script for the SDL runner, given as
// `SdlPlugin.script`. The app exits after
// `exit_after` frames (0: never).
pub struct ScriptedInput {
pub:
	steps      []ScriptStep
	exit_after int
}

// at returns a step: `event` before the update of `frame`.
pub fn at(frame int, event ScriptEvent) ScriptStep {
	return ScriptStep{
		frame: frame
		event: event
	}
}

// key_press returns the press and release of `code` at `frame` and
// `frame + 1`.
pub fn key_press(frame int, code input.KeyCode) []ScriptStep {
	return [at(frame, ScriptKey{
		code: code
		down: true
	}), at(frame + 1, ScriptKey{
		code: code
	})]
}

// interactive reports whether scripts are switched off: by
// `VOLERY_INTERACTIVE`, or by the bench mode (`VOLERY_BENCH_SECS`), which
// measures the app as a user would run it. Examples also skip their own
// probe checks and bounded exit when it is true.
pub fn interactive() bool {
	if window.bench_enabled() {
		return true
	}
	v := os.getenv('VOLERY_INTERACTIVE')
	return v != '' && v != '0'
}
