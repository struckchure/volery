// Module sdl is Volery's window backend (Bevy's `bevy_winit`, on SDL3 per
// D2): the app runner that polls SDL events once a frame, turns them into
// `volery.window` and `volery.input` messages, runs `app.update()`, and
// keeps OS windows in step with the `Window` components. It is the only
// engine module that imports `volery.internal.sdl3` (besides audio).
module sdl

import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.internal.sdl3
import volery.pkg.window

const log = vlog.target('volery.sdl')

// UpdateContinuous updates as fast as possible (Bevy's
// `UpdateMode::Continuous`).
pub struct UpdateContinuous {}

// UpdateReactive updates when `wait` has passed since the previous
// scheduled update, `RequestRedraw` is written, or an event of a kind it
// reacts to arrives (Bevy's `UpdateMode::Reactive`). Device events are
// gamepads, joysticks, sensors, displays and audio devices (winit's raw
// `DeviceEvent`s have no SDL equivalent, so the SDL device classes stand
// in); user events are `SDL_EVENT_USER` and up; window events are the rest.
pub struct UpdateReactive {
pub:
	wait                   time.Duration = 5 * time.second
	react_to_device_events bool          = true
	react_to_user_events   bool          = true
	react_to_window_events bool          = true
}

// UpdateMode is when the runner updates the app (Bevy's `UpdateMode`).
pub type UpdateMode = UpdateContinuous | UpdateReactive

// reactive reacts to every kind of event (Bevy's `UpdateMode::reactive`).
pub fn reactive(wait time.Duration) UpdateMode {
	return UpdateReactive{
		wait: wait
	}
}

// reactive_low_power ignores device events (Bevy's
// `UpdateMode::reactive_low_power`).
pub fn reactive_low_power(wait time.Duration) UpdateMode {
	return UpdateReactive{
		wait:                   wait
		react_to_device_events: false
	}
}

// SdlSettings sets the update mode with and without focus (Bevy's
// `WinitSettings`). `SdlPlugin` inserts it as a resource; the runner reads
// it every frame, so systems may change it. The default is `game()`.
pub struct SdlSettings {
pub mut:
	focused_mode   UpdateMode = UpdateContinuous{}
	unfocused_mode UpdateMode = UpdateReactive{
		wait:                   time.second / 60
		react_to_device_events: false
	}
}

// SdlSettings.game updates continuously with focus and at 60 Hz in low
// power without (Bevy's `WinitSettings::game`).
pub fn SdlSettings.game() SdlSettings {
	return SdlSettings{}
}

// SdlSettings.desktop_app updates on events only, at least every 5 s when
// focused and every 60 s in low power otherwise (Bevy's
// `WinitSettings::desktop_app`).
pub fn SdlSettings.desktop_app() SdlSettings {
	return SdlSettings{
		focused_mode:   reactive(5 * time.second)
		unfocused_mode: reactive_low_power(60 * time.second)
	}
}

// SdlSettings.mobile updates reactively at 60 Hz with focus and every
// second in low power without (Bevy's `WinitSettings::mobile`).
pub fn SdlSettings.mobile() SdlSettings {
	return SdlSettings{
		focused_mode:   reactive(time.second / 60)
		unfocused_mode: reactive_low_power(time.second)
	}
}

// SdlSettings.continuous updates as fast as possible with or without focus
// (Bevy's `WinitSettings::continuous`).
pub fn SdlSettings.continuous() SdlSettings {
	return SdlSettings{
		focused_mode:   UpdateContinuous{}
		unfocused_mode: UpdateContinuous{}
	}
}

// update_mode returns the mode for the focus state (Bevy's
// `WinitSettings::update_mode`).
pub fn (s SdlSettings) update_mode(focused bool) UpdateMode {
	return if focused { s.focused_mode } else { s.unfocused_mode }
}

// EventLoopProxy wakes the runner from any thread (Bevy's
// `EventLoopProxyWrapper`): `wake_up` queues an SDL user event, which
// counts as a user event for `UpdateReactive`. `SdlPlugin` inserts it.
pub struct EventLoopProxy {}

// wake_up sends Bevy's `WinitUserEvent::WakeUp`; false if SDL's queue is
// not running.
pub fn (p EventLoopProxy) wake_up() bool {
	return sdl3.push_user_event(0)
}

// GamepadBackend gives access to the SDL gamepad state (scripted virtual
// gamepads and the rumble they received, for tests).
pub struct GamepadBackend {
pub:
	state &SdlGamepads = unsafe { nil }
}

// SdlPlugin is the SDL3 window backend and app runner (Bevy's
// `WinitPlugin`). Add it after `WindowPlugin` and `InputPlugin`, and after
// a plugin group with `ScheduleRunnerPlugin`, whose runner it replaces.
pub struct SdlPlugin {
pub:
	settings SdlSettings
	// Native surfaces for the render side; off for input-only apps keeps
	// windows plain (and works with SDL's dummy driver).
	surfaces bool = true
	// Synthetic input for headless runs (see `ScriptedInput`).
	script ?ScriptedInput
}

// build inserts `SdlSettings` and sets the runner.
pub fn (p SdlPlugin) build(mut a app.App) {
	a.insert_resource(p.settings)
	a.insert_resource(EventLoopProxy{})
	gamepads := &SdlGamepads{}
	a.insert_resource(GamepadBackend{gamepads})
	a.add_systems(app.post_update, ecs.system(PlayRumble{
		gamepads: gamepads
	}))
	settings := p.settings
	surfaces := p.surfaces
	script := p.script
	a.set_runner(fn [settings, surfaces, script, gamepads] (mut a app.App) app.AppExit {
		return run(mut a, settings, surfaces, script, gamepads)
	})
}

// SdlState is the runner's state: the OS windows by entity and the event
// converter.
@[heap]
struct SdlState {
mut:
	natives  map[u64]&NativeWindow
	conv     Converter
	video    bool
	surfaces bool
	shift    bool
	// custom_cursors caches custom cursor images by their parameters (Bevy's
	// `WinitCustomCursorCache`).
	custom_cursors map[string]&sdl3.Cursor
	// monitors are the displays as entities, in discovery order;
	// monitors_dirty rescans them (at start and after display events).
	monitors       []MonitorEntry
	monitors_dirty bool = true
	// gl_context is the one GL context every window shares (GL builds).
	gl_context voidptr
	// gamepads is shared with the `PlayRumble` system.
	gamepads &SdlGamepads = unsafe { nil }
}

struct WindowItem {
	e ecs.Entity
mut:
	w &window.Window
}

fn (s &SdlState) primary_id() u32 {
	if nw := s.natives[s.conv.primary.to_bits()] {
		return nw.id
	}
	return 0
}

// create_windows opens OS windows for new `Window` entities (Bevy's
// `create_windows`) and writes `WindowCreated`.
fn (mut s SdlState) create_windows(mut w ecs.World) {
	if !s.video {
		return
	}
	wid := w.register_component[window.Window]()
	for e in w.entities_with_id(wid) {
		if e.to_bits() in s.natives {
			continue
		}
		p := w.get_mut_by_id(e, wid) or { continue }
		mut win := unsafe { &window.Window(p) }
		mut nw := s.create_native(mut win) or { continue }
		s.natives[e.to_bits()] = nw
		s.conv.windows[nw.id] = e
		s.update_on_monitor(mut w, e, mut nw)
		if handles := nw.surface() {
			w.insert(e, window.WindowSurface{handles}) or {}
		}
		w.write_message(window.WindowCreated{e})
		w.write_message(window.WindowEvent(window.WindowCreated{e}))
	}
}

fn (mut s SdlState) refresh_caches(mut w ecs.World) {
	wid := w.register_component[window.Window]()
	for bits, mut nw in s.natives {
		e := ecs.Entity.from_bits(bits)
		p := w.get_by_id(e, wid) or { continue }
		win := unsafe { &window.Window(p) }
		nw.cache.resolution = win.resolution
		nw.cache.position = win.position
		nw.cache.focused = win.focused
		nw.cache.internal.physical_cursor_position = win.internal.physical_cursor_position
	}
}

// sync_windows applies component changes to the OS windows and closes the
// windows whose entity is gone (Bevy's `changed_windows`,
// `despawn_windows`).
fn (mut s SdlState) sync_windows(mut w ecs.World) {
	wid := w.register_component[window.Window]()
	cid := w.register_component[window.CursorOptions]()
	iid := w.register_component[window.CursorIcon]()
	clid := w.register_component[window.ClosingWindow]()
	mut gone := []u64{}
	for bits, mut nw in s.natives {
		e := ecs.Entity.from_bits(bits)
		p := w.get_by_id(e, wid) or {
			gone << bits
			continue
		}
		win := unsafe { &window.Window(p) }
		if *win != nw.cache {
			old_scale := nw.cache.scale_factor()
			mp := w.get_mut_by_id(e, wid) or { continue }
			mut mwin := unsafe { &window.Window(mp) }
			nw.sync(s, mut mwin)
			if mwin.scale_factor() != old_scale {
				// The app changed the scale factor (an override): tell the
				// camera and UI systems (Bevy's `changed_windows`).
				m := window.WindowScaleFactorChanged{
					window:       e
					scale_factor: f64(mwin.scale_factor())
				}
				w.write_message(m)
				w.write_message(window.WindowEvent(m))
			}
		}
		s.update_on_monitor(mut w, e, mut nw)
		if cp := w.get_by_id(e, cid) {
			nw.sync_cursor(*unsafe { &window.CursorOptions(cp) })
		}
		if ip := w.get_by_id(e, iid) {
			icon := *unsafe { &window.CursorIcon(ip) }
			if icon is window.SystemCursorIcon {
				nw.sync_icon(icon)
			} else if icon is window.CustomCursorImage {
				nw.sync_custom_icon(w, mut s.custom_cursors, &icon)
			}
		}
		if !nw.closing {
			if _ := w.get_by_id(e, clid) {
				nw.closing = true
				w.write_message(window.WindowClosing{e})
			}
		}
	}
	for bits in gone {
		mut nw := s.natives[bits] or { continue }
		e := ecs.Entity.from_bits(bits)
		s.conv.windows.delete(nw.id)
		s.conv.focused.delete(bits)
		window.prepare_surface_destruction(e)
		nw.destroy()
		s.natives.delete(bits)
		if s.natives.len == 0 {
			s.release_gl()
		}
		w.write_message(window.WindowClosed{e})
		w.write_message(window.WindowDestroyed{e})
		w.write_message(window.WindowEvent(window.WindowDestroyed{e}))
	}
}

// release_gl destroys the shared GL context once no window uses it.
fn (mut s SdlState) release_gl() {
	if s.gl_context != unsafe { nil } {
		sdl3.gl_destroy_context(s.gl_context)
		s.gl_context = unsafe { nil }
	}
}
