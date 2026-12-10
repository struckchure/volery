module sdl

import volery.pkg.input
import volery.pkg.math
import volery.internal.sdl3
import volery.pkg.window
import log

// The only part of volery.sdl that calls SDL: translating SDL events,
// creating, updating and destroying OS windows, cursors and surfaces.

// use_gl mirrors the render side's backend choice: GL on Linux and with
// `-d volery_gl`, OpenGL ES 3.0 on Android and the web (WebGL2), Metal on
// macOS and iOS, D3D11 on Windows.
const use_gl = $if volery_gl ?|| linux || android || wasm32_emscripten { true } $else { false }

// NativeWindow is an OS window owned by the runner (Bevy's `WinitWindows`
// entry), on the main thread.
struct NativeWindow {
mut:
	win        &sdl3.Window = unsafe { nil }
	id         u32
	density    f32 = 1.0
	metal_view voidptr
	gl_context voidptr
	cursor     &sdl3.Cursor = unsafe { nil }
	cache      window.Window
	cursor_opt window.CursorOptions
	icon       ?window.SystemCursorIcon
	custom_key string // the custom cursor in use, if any
	closing    bool
	display    u32 // the display the window is on, for `OnMonitor`
}

// translate converts an SDL event to a raw event; none for events the
// engine ignores. Positions become physical pixels.
fn (s &SdlState) translate(ev &sdl3.Event) ?RawEvent {
	t := unsafe { ev.type }
	match t {
		sdl3.event_quit {
			return RawQuit{}
		}
		sdl3.event_will_enter_background {
			return RawLifecycle{.will_suspend}
		}
		sdl3.event_did_enter_background {
			return RawLifecycle{.suspended}
		}
		sdl3.event_will_enter_foreground {
			return RawLifecycle{.will_resume}
		}
		sdl3.event_did_enter_foreground {
			return RawLifecycle{.running}
		}
		sdl3.event_key_down, sdl3.event_key_up {
			k := unsafe { ev.key }
			return RawKey{
				window:   k.windowID
				scancode: k.scancode
				keycode:  k.key
				down:     k.down
				repeat:   k.repeat
			}
		}
		sdl3.event_text_input {
			te := unsafe { ev.text }
			if te.text == unsafe { nil } {
				return none
			}
			return RawText{
				window: te.windowID
				text:   unsafe { cstring_to_vstring(te.text) }
			}
		}
		sdl3.event_mouse_motion {
			m := unsafe { ev.motion }
			d := s.density(m.windowID)
			return RawMouseMotion{
				window: m.windowID
				x:      m.x * d
				y:      m.y * d
				dx:     m.xrel
				dy:     m.yrel
			}
		}
		sdl3.event_mouse_button_down, sdl3.event_mouse_button_up {
			b := unsafe { ev.button }
			return RawMouseButton{
				window: b.windowID
				button: b.button
				down:   b.down
			}
		}
		sdl3.event_mouse_wheel {
			wh := unsafe { ev.wheel }
			sign := if wh.direction == sdl3.mouse_wheel_flipped { f32(-1) } else { f32(1) }
			return RawMouseWheel{
				window: wh.windowID
				x:      wh.x * sign
				y:      wh.y * sign
			}
		}
		sdl3.event_finger_down, sdl3.event_finger_up, sdl3.event_finger_motion,
		sdl3.event_finger_canceled {
			f := unsafe { ev.tfinger }
			pw, ph := s.pixel_size(f.windowID)
			phase := match t {
				sdl3.event_finger_down { input.TouchPhase.started }
				sdl3.event_finger_up { input.TouchPhase.ended }
				sdl3.event_finger_motion { input.TouchPhase.moved }
				else { input.TouchPhase.canceled }
			}
			return RawTouch{
				window:   f.windowID
				finger:   f.fingerID
				phase:    phase
				x:        f.x * pw
				y:        f.y * ph
				pressure: f.pressure
			}
		}
		sdl3.event_drop_begin, sdl3.event_drop_file, sdl3.event_drop_complete {
			d := unsafe { ev.drop }
			kind := match t {
				sdl3.event_drop_begin { RawDropKind.begin }
				sdl3.event_drop_file { RawDropKind.file }
				else { RawDropKind.complete }
			}
			path := if d.data == unsafe { nil } {
				''
			} else {
				unsafe { cstring_to_vstring(d.data) }
			}
			return RawDrop{
				window: d.windowID
				kind:   kind
				path:   path
			}
		}
		else {}
	}
	we := unsafe { ev.window }
	kind := match t {
		sdl3.event_window_close_requested { RawWindowKind.close_requested }
		sdl3.event_window_pixel_size_changed { RawWindowKind.pixel_size_changed }
		sdl3.event_window_moved { RawWindowKind.moved }
		sdl3.event_window_focus_gained { RawWindowKind.focus_gained }
		sdl3.event_window_focus_lost { RawWindowKind.focus_lost }
		sdl3.event_window_mouse_enter { RawWindowKind.mouse_enter }
		sdl3.event_window_mouse_leave { RawWindowKind.mouse_leave }
		sdl3.event_window_display_scale_changed { RawWindowKind.scale_changed }
		sdl3.event_window_occluded, sdl3.event_window_hidden, sdl3.event_window_minimized {
			RawWindowKind.occluded
		}
		sdl3.event_window_exposed, sdl3.event_window_shown, sdl3.event_window_restored {
			RawWindowKind.exposed
		}
		else { return none }
	}
	mut scale := f32(0)
	if kind == .scale_changed {
		if nw := s.by_id(we.windowID) {
			scale = sdl3.get_window_display_scale(nw.win)
		}
	}
	return RawWindow{
		window: we.windowID
		kind:   kind
		x:      we.data1
		y:      we.data2
		scale:  scale
	}
}

fn (s &SdlState) by_id(id u32) ?&NativeWindow {
	for _, nw in s.natives {
		if nw.id == id {
			return nw
		}
	}
	return none
}

fn (s &SdlState) density(id u32) f32 {
	if nw := s.by_id(id) {
		return nw.density
	}
	return 1
}

fn (s &SdlState) pixel_size(id u32) (f32, f32) {
	if nw := s.by_id(id) {
		w, h := sdl3.get_window_size_in_pixels(nw.win)
		return f32(w), f32(h)
	}
	return 1, 1
}

// create_native opens the OS window for a `Window` component and returns
// it with the component updated to the real size and scale factor.
fn (mut s SdlState) create_native(mut win window.Window) ?&NativeWindow {
	if window.bench_enabled() && win.present_mode !in [.auto_no_vsync, .immediate] {
		// Bench mode measures the app, not the display: no vsync. Written
		// to the component, so the render side presents the same way.
		win.present_mode = .auto_no_vsync
	}
	mut flags := sdl3.window_high_pixel_density
	if win.resizable {
		flags |= sdl3.window_resizable
	}
	if !win.visible {
		flags |= sdl3.window_hidden
	}
	if !win.decorations {
		flags |= sdl3.window_borderless
	}
	if win.transparent {
		flags |= sdl3.window_transparent
	}
	if win.window_level == .always_on_top {
		flags |= sdl3.window_always_on_top
	}
	if s.surfaces {
		if use_gl {
			$if android || wasm32_emscripten {
				// sokol's GLES3 backend: an OpenGL ES 3.0 context (WebGL2
				// on the web).
				sdl3.gl_set_attribute(.context_major_version, 3)
				sdl3.gl_set_attribute(.context_minor_version, 0)
				sdl3.gl_set_attribute(.context_profile_mask, sdl3.gl_context_profile_es)
			} $else {
				minor := $if macos { 1 } $else { 3 }
				sdl3.gl_set_attribute(.context_major_version, 4)
				sdl3.gl_set_attribute(.context_minor_version, minor)
				sdl3.gl_set_attribute(.context_profile_mask, sdl3.gl_context_profile_core)
				sdl3.gl_set_attribute(.context_flags, sdl3.gl_context_forward_compatible_flag)
			}
			sdl3.gl_set_attribute(.doublebuffer, 1)
			sdl3.gl_set_attribute(.depth_size, 24)
			sdl3.gl_set_attribute(.stencil_size, 8)
			flags |= sdl3.window_opengl
		} else {
			$if macos || ios {
				flags |= sdl3.window_metal
			}
		}
	}
	lw := int(win.resolution.width())
	lh := int(win.resolution.height())
	handle := sdl3.create_window(win.title, lw, lh, flags)
	if handle == unsafe { nil } {
		log.error('could not create window: ${sdl3.get_error()}')
		return none
	}
	mut nw := &NativeWindow{
		win: handle
		id:  sdl3.get_window_id(handle)
	}
	$if wasm32_emscripten {
		if win.fit_canvas_to_parent {
			sdl3.set_window_fill_document(handle, true)
		}
	}
	d := sdl3.get_window_pixel_density(handle)
	nw.density = if d > 0 { d } else { 1 }
	if _ := win.resolution.scale_factor_override() {
		// Bevy creates the window at logical size × override in physical
		// pixels; SDL sizes windows in points (pixels / density).
		sdl3.set_window_size(handle, int(f32(win.resolution.physical_width()) / nw.density),
			int(f32(win.resolution.physical_height()) / nw.density))
		sdl3.sync_window(handle)
	}
	scale := sdl3.get_window_display_scale(handle)
	if scale > 0 {
		win.resolution.set_scale_factor(scale)
	}
	pw, ph := sdl3.get_window_size_in_pixels(handle)
	win.resolution.set_physical_resolution(u32(pw), u32(ph))
	match win.position {
		window.WindowPositionAt {
			sdl3.set_window_position(handle, win.position.position.x, win.position.position.y)
		}
		window.WindowPositionCentered {
			p := s.centered_position(handle, win.position.monitor)
			sdl3.set_window_position(handle, p, p)
		}
		window.WindowPositionAutomatic {}
	}
	apply_constraints(handle, win)
	if !win.mode.is_windowed() {
		s.apply_mode(handle, win.mode)
	}
	if win.ime_enabled {
		sdl3.start_text_input(handle)
	}
	if s.surfaces {
		if use_gl {
			// One context for every window (sokol keeps one GL state): the
			// first window creates it, later windows borrow it.
			if s.gl_context == unsafe { nil } {
				s.gl_context = sdl3.gl_create_context(handle)
			}
			nw.gl_context = s.gl_context
			if nw.gl_context == unsafe { nil } {
				log.warn('no GL context: ${sdl3.get_error()}')
			} else {
				sdl3.gl_make_current(handle, nw.gl_context)
				sdl3.gl_set_swap_interval(if win.present_mode in [.auto_no_vsync, .immediate] {
					0
				} else {
					1
				})
			}
		} else {
			$if macos || ios {
				nw.metal_view = sdl3.metal_create_view(handle)
				if win.transparent && win.composite_alpha_mode != .opaque {
					sdl3.set_layer_opaque(sdl3.metal_get_layer(nw.metal_view), false)
				}
				if win.present_mode in [.auto_no_vsync, .immediate] {
					sdl3.set_layer_display_sync(sdl3.metal_get_layer(nw.metal_view), false)
				}
			}
		}
	}
	nw.cache = *win
	return nw
}

fn apply_constraints(handle &sdl3.Window, win &window.Window) {
	c := win.resize_constraints.check_constraints()
	sdl3.set_window_minimum_size(handle, int(c.min_width), int(c.min_height))
	maxw := if c.max_width == math.f32_infinity { 0 } else { int(c.max_width) }
	maxh := if c.max_height == math.f32_infinity { 0 } else { int(c.max_height) }
	sdl3.set_window_maximum_size(handle, maxw, maxh)
}

// surface returns the native handles of a window, if the backend has them.
fn (nw &NativeWindow) surface() ?window.SurfaceHandles {
	if use_gl {
		if nw.gl_context == unsafe { nil } {
			return none
		}
		win := nw.win
		ctx := nw.gl_context
		return window.GlSurface{
			swap:              fn [win] () {
				sdl3.gl_swap_window(win)
			}
			make_current:      fn [win, ctx] () {
				sdl3.gl_make_current(win, ctx)
			}
			set_swap_interval: fn (interval int) {
				sdl3.gl_set_swap_interval(interval)
			}
		}
	}
	$if windows {
		props := sdl3.get_window_properties(nw.win)
		return window.D3d11Surface{
			hwnd: sdl3.get_pointer_property(props, sdl3.prop_window_win32_hwnd_pointer)
		}
	}
	if nw.metal_view == unsafe { nil } {
		return none
	}
	return window.MetalSurface{
		layer: sdl3.metal_get_layer(nw.metal_view)
	}
}

// sync applies the fields the app changed since the last frame to the OS
// window (Bevy's `changed_windows`), comparing with the cached copy.
fn (mut nw NativeWindow) sync(s &SdlState, mut win window.Window) {
	old := nw.cache
	h := nw.win
	if win.title != old.title {
		sdl3.set_window_title(h, win.title)
	}
	if win.resizable != old.resizable {
		sdl3.set_window_resizable(h, win.resizable)
	}
	if win.decorations != old.decorations {
		sdl3.set_window_bordered(h, win.decorations)
	}
	if win.window_level != old.window_level {
		sdl3.set_window_always_on_top(h, win.window_level == .always_on_top)
	}
	if win.visible != old.visible {
		if win.visible {
			sdl3.show_window(h)
		} else {
			sdl3.hide_window(h)
		}
	}
	if win.mode != old.mode {
		s.apply_mode(h, win.mode)
	}
	if win.resolution.physical_width() != old.resolution.physical_width()
		|| win.resolution.physical_height() != old.resolution.physical_height() {
		// SDL sizes windows in window coordinates: physical / density. A
		// scale-factor change alone keeps the physical size (Bevy's
		// `changed_windows`).
		lw := int(f32(win.resolution.physical_width()) / nw.density)
		lh := int(f32(win.resolution.physical_height()) / nw.density)
		sdl3.set_window_size(h, lw, lh)
	}
	if win.position != old.position {
		match win.position {
			window.WindowPositionAt {
				sdl3.set_window_position(h, win.position.position.x, win.position.position.y)
			}
			window.WindowPositionCentered {
				p := s.centered_position(h, win.position.monitor)
				sdl3.set_window_position(h, p, p)
			}
			window.WindowPositionAutomatic {}
		}
	}
	if win.resize_constraints != old.resize_constraints {
		apply_constraints(h, win)
	}
	if win.present_mode != old.present_mode && nw.metal_view != unsafe { nil } {
		// GL follows the mode at each present; a Metal layer is told here.
		sdl3.set_layer_display_sync(sdl3.metal_get_layer(nw.metal_view), win.present_mode !in [
			.auto_no_vsync,
			.immediate,
		])
	}
	if win.ime_enabled != old.ime_enabled {
		if win.ime_enabled {
			sdl3.start_text_input(h)
		} else {
			sdl3.stop_text_input(h)
		}
	}
	if win.internal.take_move_request() {
		if !sdl3.drag_move(h) {
			log.warn('start_drag_move is not supported on this platform or outside a left-button press')
		}
	}
	if dir := win.internal.take_resize_request() {
		if !sdl3.drag_resize(h, int(dir)) {
			log.warn('start_drag_resize is not supported on this platform')
		}
	}
	if m := win.internal.take_maximize_request() {
		if m {
			sdl3.maximize_window(h)
		} else {
			sdl3.restore_window(h)
		}
	}
	if m := win.internal.take_minimize_request() {
		if m {
			sdl3.minimize_window(h)
		} else {
			sdl3.restore_window(h)
		}
	}
	if win.focused && !old.focused {
		sdl3.raise_window(h)
	}
	nw.cache = *win
}

// sync_cursor applies `CursorOptions` (Bevy's cursor grab and visibility).
fn (mut nw NativeWindow) sync_cursor(c window.CursorOptions) {
	if c == nw.cursor_opt {
		return
	}
	old := nw.cursor_opt
	nw.cursor_opt = c
	if c.grab_mode != old.grab_mode {
		sdl3.set_window_relative_mouse_mode(nw.win, c.grab_mode == .locked)
		sdl3.set_window_mouse_grab(nw.win, c.grab_mode == .confined)
	}
	if c.visible != old.visible {
		if c.visible {
			sdl3.show_cursor()
		} else {
			sdl3.hide_cursor()
		}
	}
}

// sdl_system_cursor maps Bevy's icon to SDL_SystemCursor; shapes SDL lacks
// take the nearest one.
fn sdl_system_cursor(i window.SystemCursorIcon) int {
	return match i {
		.default, .context_menu, .help, .alias, .copy, .vertical_text, .zoom_in, .zoom_out { 0 }
		.text { 1 }
		.wait { 2 }
		.crosshair, .cell { 3 }
		.progress { 4 }
		.nwse_resize { 5 }
		.nesw_resize { 6 }
		.ew_resize, .col_resize { 7 }
		.ns_resize, .row_resize { 8 }
		.move, .all_scroll, .grab, .grabbing { 9 }
		.not_allowed, .no_drop { 10 }
		.pointer { 11 }
		.nw_resize { 12 }
		.n_resize { 13 }
		.ne_resize { 14 }
		.e_resize { 15 }
		.se_resize { 16 }
		.s_resize { 17 }
		.sw_resize { 18 }
		.w_resize { 19 }
	}
}

// sync_icon applies a system `CursorIcon` (custom images: `custom_cursor.v`).
fn (mut nw NativeWindow) sync_icon(icon window.SystemCursorIcon) {
	if cur := nw.icon {
		if cur == icon {
			return
		}
	}
	nw.icon = icon
	nw.custom_key = ''
	c := sdl3.create_system_cursor(sdl_system_cursor(icon))
	if c == unsafe { nil } {
		return
	}
	sdl3.set_cursor(c)
	if nw.cursor != unsafe { nil } {
		sdl3.destroy_cursor(nw.cursor)
	}
	nw.cursor = c
}

fn (mut nw NativeWindow) destroy() {
	if nw.metal_view != unsafe { nil } {
		sdl3.metal_destroy_view(nw.metal_view)
	}
	// The GL context is the runner's, shared by every window
	// (`SdlState.release_gl`).
	if nw.cursor != unsafe { nil } {
		sdl3.destroy_cursor(nw.cursor)
	}
	sdl3.destroy_window(nw.win)
}

// push_script_event pushes one synthetic event through SDL's queue and
// returns whether a scripted shift key is held after it.
fn push_script_event(ev ScriptEvent, window_id u32, shift_held bool) bool {
	mut shift := shift_held
	mut e := sdl3.Event{}
	unsafe {
		match ev {
			ScriptKey {
				if ev.code in [.shift_left, .shift_right] {
					shift = ev.down
				}
				e.type = if ev.down { sdl3.event_key_down } else { sdl3.event_key_up }
				e.key.windowID = window_id
				e.key.scancode = scancode_from_key_code(ev.code)
				e.key.key = if ev.key != '' {
					u32(ev.key.runes()[0])
				} else {
					us_keycode(ev.code, shift)
				}
				e.key.down = ev.down
				e.key.repeat = ev.repeat
			}
			ScriptText {
				// Text events point at SDL-owned memory; a V string stays
				// alive here because scripts are kept for the whole run.
				e.type = sdl3.event_text_input
				e.text.windowID = window_id
				e.text.text = &char(ev.text.str)
			}
			ScriptMouseButton {
				e.type = if ev.down {
					sdl3.event_mouse_button_down
				} else {
					sdl3.event_mouse_button_up
				}
				e.button.windowID = window_id
				e.button.button = match ev.button {
					.left { u8(1) }
					.middle { u8(2) }
					.right { u8(3) }
					.back { u8(4) }
					.forward { u8(5) }
					else { u8(u16(ev.button) - 5 + 1) }
				}
				e.button.down = ev.down
			}
			ScriptMouseMotion {
				e.type = sdl3.event_mouse_motion
				e.motion.windowID = window_id
				e.motion.x = ev.x
				e.motion.y = ev.y
				e.motion.xrel = ev.dx
				e.motion.yrel = ev.dy
			}
			ScriptMouseWheel {
				e.type = sdl3.event_mouse_wheel
				e.wheel.windowID = window_id
				e.wheel.x = ev.x
				e.wheel.y = ev.y
			}
			ScriptTouch {
				e.type = match ev.phase {
					.started { sdl3.event_finger_down }
					.moved { sdl3.event_finger_motion }
					.ended { sdl3.event_finger_up }
					.canceled { sdl3.event_finger_canceled }
				}
				e.tfinger.windowID = window_id
				e.tfinger.fingerID = ev.id
				e.tfinger.x = ev.x
				e.tfinger.y = ev.y
			}
			ScriptDrop {
				e.type = sdl3.event_drop_file
				e.drop.windowID = window_id
				e.drop.data = &char(ev.path.str)
			}
			ScriptCloseRequested {
				e.type = sdl3.event_window_close_requested
				e.window.windowID = window_id
			}
			else {
				// Gamepads go through virtual gamepads (`apply_gamepad_script`).
				return shift
			}
		}
	}
	sdl3.push_event(&e)
	return shift
}
