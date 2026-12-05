module sdl

import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.window

// Backend events in plain V. The runner translates each SDL event into one
// of these (native.v), and `Converter.apply` turns them into window and
// input messages and `Window` updates. Keeping the conversion free of SDL
// types makes it testable without a display.

// RawWindowKind is the kind of a `RawWindow` event.
pub enum RawWindowKind {
	close_requested
	pixel_size_changed // x, y: the new size in physical pixels
	moved              // x, y: the new position
	focus_gained
	focus_lost
	mouse_enter
	mouse_leave
	scale_changed // scale: the new scale factor
	occluded
	exposed
}

// RawWindow is a window state change.
pub struct RawWindow {
pub:
	window u32
	kind   RawWindowKind
	x      i32
	y      i32
	scale  f32
}

// RawKey is a key press or release.
pub struct RawKey {
pub:
	window   u32
	scancode u32
	keycode  u32
	down     bool
	repeat   bool
}

// RawText is committed text.
pub struct RawText {
pub:
	window u32
	text   string
}

// RawMouseMotion is a mouse move: position in physical pixels and the
// relative motion.
pub struct RawMouseMotion {
pub:
	window u32
	x      f32
	y      f32
	dx     f32
	dy     f32
}

// RawMouseButton is a mouse button press or release (SDL's numbering:
// 1 left, 2 middle, 3 right, 4 back, 5 forward).
pub struct RawMouseButton {
pub:
	window u32
	button u8
	down   bool
}

// RawMouseWheel is a scroll in lines.
pub struct RawMouseWheel {
pub:
	window u32
	x      f32
	y      f32
}

// RawTouch is a finger event; position in physical pixels.
pub struct RawTouch {
pub:
	window   u32
	finger   u64
	phase    input.TouchPhase
	x        f32
	y        f32
	pressure f32
}

// RawDropKind is the kind of a `RawDrop`.
pub enum RawDropKind {
	begin
	file
	complete
}

// RawDrop is a drag-and-drop event.
pub struct RawDrop {
pub:
	window u32
	kind   RawDropKind
	path   string
}

// RawQuit is the OS asking the app to quit.
pub struct RawQuit {}

// RawLifecycle is the OS moving the app to or from the background (iOS,
// Android: SDL's `WILL_ENTER_BACKGROUND` ... `DID_ENTER_FOREGROUND`).
pub struct RawLifecycle {
pub:
	phase window.AppLifecycle
}

// RawEvent is one backend event.
pub type RawEvent = RawDrop
	| RawKey
	| RawLifecycle
	| RawMouseButton
	| RawMouseMotion
	| RawMouseWheel
	| RawQuit
	| RawText
	| RawTouch
	| RawWindow

// react_to_resize applies a new physical size (Bevy's `react_to_resize`).
pub fn react_to_resize(e ecs.Entity, mut win window.Window, width u32, height u32) window.WindowResized {
	win.resolution.set_physical_resolution(width, height)
	return window.WindowResized{
		window: e
		width:  win.width()
		height: win.height()
	}
}

// react_to_scale_factor_change applies a new OS scale factor (Bevy's
// `react_to_scale_factor_change`): the backend message always, the
// effective one when the factor changed and is not overridden.
pub fn react_to_scale_factor_change(e ecs.Entity, mut win window.Window, scale_factor f64) (window.WindowBackendScaleFactorChanged, ?window.WindowScaleFactorChanged) {
	prior := win.resolution.scale_factor()
	win.resolution.set_scale_factor(f32(scale_factor))
	backend := window.WindowBackendScaleFactorChanged{
		window:       e
		scale_factor: scale_factor
	}
	if _ := win.resolution.scale_factor_override() {
		return backend, none
	}
	diff := f32(scale_factor) - prior
	if diff <= f32(1e-6) && diff >= f32(-1e-6) {
		return backend, none
	}
	return backend, window.WindowScaleFactorChanged{
		window:       e
		scale_factor: scale_factor
	}
}

// mouse_button converts SDL's button number.
pub fn mouse_button(b u8) input.MouseButton {
	return match b {
		1 { .left }
		2 { .middle }
		3 { .right }
		4 { .back }
		5 { .forward }
		else { input.MouseButton.other(u16(b)) }
	}
}

// Converter turns raw events into messages. It maps SDL window ids to
// entities; ids it does not know go to the primary window, so synthetic
// and headless events still land somewhere.
pub struct Converter {
pub mut:
	windows    map[u32]ecs.Entity
	primary    ecs.Entity = ecs.entity_placeholder
	focused    map[u64]bool
	occluded   map[u64]bool
	quit       bool
	lifecycle  window.AppLifecycle // the last `AppLifecycle` written
	window_id  ecs.ComponentId     // the `Window` component id, set by `bind`
	has_window bool
}

// bind looks up the `Window` component id and the primary window; call it
// once a frame before `apply`.
pub fn (mut c Converter) bind(mut w ecs.World) {
	c.window_id = w.register_component[window.Window]()
	c.has_window = true
	if c.lifecycle == .idle {
		// The app starts as winit's `resumed` starts it in Bevy: will
		// resume, then running.
		c.write_lifecycle(mut w, .will_resume)
		c.write_lifecycle(mut w, .running)
	}
	pid := w.register_component[window.PrimaryWindow]()
	for e in w.entities_with_id(pid) {
		c.primary = e
		return
	}
	c.primary = ecs.entity_placeholder
}

fn (c &Converter) entity(id u32) ecs.Entity {
	return c.windows[id] or { c.primary }
}

// window_of returns the window component of `e`, by component id: the
// pinned V resolves generic world calls made outside a system's `run()`
// unreliably (spikes/v_capabilities).
fn (c &Converter) window_of(mut w ecs.World, e ecs.Entity) ?&window.Window {
	if !c.has_window || !w.contains(e) {
		return none
	}
	p := w.get_mut_by_id(e, c.window_id) or { return none }
	return unsafe { &window.Window(p) }
}

// apply writes the messages for one raw event and updates the windows.
pub fn (mut c Converter) apply(mut w ecs.World, ev RawEvent) {
	match ev {
		RawQuit {
			c.quit = true
		}
		RawLifecycle {
			c.write_lifecycle(mut w, ev.phase)
		}
		RawWindow {
			c.apply_window(mut w, ev)
		}
		RawKey {
			e := c.entity(ev.window)
			key := logical_key(ev.keycode)
			m := input.KeyboardInput{
				key_code:    key_code_from_scancode(ev.scancode)
				logical_key: key
				state:       if ev.down { .pressed } else { .released }
				text:        if ev.down { key_text(key) } else { none }
				repeat:      ev.repeat
				window:      e
			}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
		}
		RawText {
			e := c.entity(ev.window)
			if win := c.window_of(mut w, e) {
				if win.ime_enabled {
					m := window.Ime(window.ImeCommit{
						window: e
						value:  ev.text
					})
					w.write_message(m)
					w.write_message(window.WindowEvent(m))
				}
			}
		}
		RawMouseMotion {
			e := c.entity(ev.window)
			mut sf := f32(1)
			mut delta := ?math.Vec2(none)
			if mut win := c.window_of(mut w, e) {
				sf = win.scale_factor()
				if prev := win.cursor_position() {
					delta = math.vec2(ev.x / sf - prev.x, ev.y / sf - prev.y)
				}
				win.set_physical_cursor_position(math.dvec2(ev.x, ev.y))
			}
			moved := window.CursorMoved{
				window:   e
				position: math.vec2(ev.x / sf, ev.y / sf)
				delta:    delta
			}
			w.write_message(moved)
			w.write_message(window.WindowEvent(moved))
			if ev.dx != 0 || ev.dy != 0 {
				motion := input.MouseMotion{math.vec2(ev.dx, ev.dy)}
				w.write_message(motion)
				w.write_message(window.WindowEvent(motion))
			}
		}
		RawMouseButton {
			m := input.MouseButtonInput{
				button: mouse_button(ev.button)
				state:  if ev.down { .pressed } else { .released }
				window: c.entity(ev.window)
			}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
		}
		RawMouseWheel {
			m := input.MouseWheel{
				unit:   .line
				x:      ev.x
				y:      ev.y
				window: c.entity(ev.window)
			}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
		}
		RawTouch {
			e := c.entity(ev.window)
			mut sf := f32(1)
			if win := c.window_of(mut w, e) {
				sf = win.scale_factor()
			}
			m := input.TouchInput{
				phase:    ev.phase
				position: math.vec2(ev.x / sf, ev.y / sf)
				window:   e
				force:    if ev.pressure > 0 {
					input.ForceTouch(input.ForceNormalized{f64(ev.pressure)})
				} else {
					none
				}
				id:       ev.finger
			}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
		}
		RawDrop {
			if ev.kind == .file {
				m := window.FileDragAndDrop(window.DroppedFile{
					window:   c.entity(ev.window)
					path_buf: ev.path
				})
				w.write_message(m)
				w.write_message(window.WindowEvent(m))
			}
		}
	}
}

fn (mut c Converter) apply_window(mut w ecs.World, ev RawWindow) {
	e := c.entity(ev.window)
	match ev.kind {
		.close_requested {
			m := window.WindowCloseRequested{e}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
		}
		.pixel_size_changed {
			if mut win := c.window_of(mut w, e) {
				m := react_to_resize(e, mut win, u32(ev.x), u32(ev.y))
				w.write_message(m)
				w.write_message(window.WindowEvent(m))
			}
		}
		.moved {
			pos := math.IVec2{ev.x, ev.y}
			if mut win := c.window_of(mut w, e) {
				win.position = window.WindowPositionAt{pos}
			}
			m := window.WindowMoved{
				window:   e
				position: pos
			}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
		}
		.focus_gained, .focus_lost {
			focused := ev.kind == .focus_gained
			c.focused[e.to_bits()] = focused
			if mut win := c.window_of(mut w, e) {
				win.focused = focused
			}
			m := window.WindowFocused{
				window:  e
				focused: focused
			}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
			if !focused && !c.focused.values().contains(true) {
				lost := input.KeyboardFocusLost{}
				w.write_message(lost)
				w.write_message(window.WindowEvent(lost))
			}
		}
		.mouse_enter {
			m := window.CursorEntered{e}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
		}
		.mouse_leave {
			if mut win := c.window_of(mut w, e) {
				win.set_physical_cursor_position(none)
			}
			m := window.CursorLeft{e}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
		}
		.scale_changed {
			if mut win := c.window_of(mut w, e) {
				backend, changed := react_to_scale_factor_change(e, mut win, f64(ev.scale))
				w.write_message(backend)
				w.write_message(window.WindowEvent(backend))
				if ch := changed {
					w.write_message(ch)
					w.write_message(window.WindowEvent(ch))
				}
			}
		}
		.occluded, .exposed {
			occluded := ev.kind == .occluded
			if c.occluded[e.to_bits()] == occluded {
				return
			}
			c.occluded[e.to_bits()] = occluded
			m := window.WindowOccluded{
				window:   e
				occluded: occluded
			}
			w.write_message(m)
			w.write_message(window.WindowEvent(m))
			$if wasm32_emscripten {
				// The page's visibility is the browser's lifecycle: a
				// hidden tab gets no animation frames until it is shown.
				if occluded {
					c.write_lifecycle(mut w, .will_suspend)
					c.write_lifecycle(mut w, .suspended)
				} else {
					c.write_lifecycle(mut w, .will_resume)
					c.write_lifecycle(mut w, .running)
				}
			}
		}
	}
}

// write_lifecycle writes `phase` as an `AppLifecycle` message, unless it
// is the last one written.
fn (mut c Converter) write_lifecycle(mut w ecs.World, phase window.AppLifecycle) {
	if c.lifecycle == phase {
		return
	}
	c.lifecycle = phase
	w.write_message(phase)
	w.write_message(window.WindowEvent(phase))
}
