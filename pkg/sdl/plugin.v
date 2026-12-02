// Module sdl is Volery's window backend (Bevy's `bevy_winit`, on SDL3 per
// D2): the app runner that polls SDL events once a frame, turns them into
// `volery.window` and `volery.input` messages, runs `app.update()`, and
// keeps OS windows in step with the `Window` components. It is the only
// engine module that imports `volery.internal.sdl3` (besides audio).
module sdl

import os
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

// UpdateReactive updates when an event arrives, `RequestRedraw` is
// written, or `wait` passes (Bevy's `UpdateMode::Reactive`).
pub struct UpdateReactive {
pub:
	wait time.Duration = 5 * time.second
}

// UpdateMode is when the runner updates the app (Bevy's `UpdateMode`).
pub type UpdateMode = UpdateContinuous | UpdateReactive

// SdlSettings sets the update mode with and without focus (Bevy's
// `WinitSettings`). The default is `game()`.
pub struct SdlSettings {
pub:
	focused_mode   UpdateMode = UpdateContinuous{}
	unfocused_mode UpdateMode = UpdateContinuous{}
}

// SdlSettings.game updates continuously (Bevy's `WinitSettings::game`).
pub fn SdlSettings.game() SdlSettings {
	return SdlSettings{}
}

// SdlSettings.desktop_app updates on events only, at least every 5 s when
// focused and every 60 s otherwise (Bevy's `WinitSettings::desktop_app`).
pub fn SdlSettings.desktop_app() SdlSettings {
	return SdlSettings{
		focused_mode:   UpdateReactive{
			wait: 5 * time.second
		}
		unfocused_mode: UpdateReactive{
			wait: 60 * time.second
		}
	}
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

// build sets the runner.
pub fn (p SdlPlugin) build(mut a app.App) {
	settings := p.settings
	surfaces := p.surfaces
	script := p.script
	a.set_runner(fn [settings, surfaces, script] (mut a app.App) app.AppExit {
		return run(mut a, settings, surfaces, script)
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
}

struct WindowItem {
	e ecs.Entity
mut:
	w &window.Window
}

fn run(mut a app.App, settings SdlSettings, surfaces bool, script_opt ?ScriptedInput) app.AppExit {
	// Early returns shut the app down too. Once SDL is up, the teardown
	// defer below shuts down first, before windows are destroyed and SDL
	// quits (`App.shutdown` runs its hooks once; defers run last-in,
	// first-out, so this one is then a no-op).
	defer {
		a.shutdown()
	}
	if a.plugins_state() != .cleaned {
		for a.plugins_state() == .adding {
		}
		a.finish()
		a.cleanup()
	}
	mut script := ScriptedInput{}
	mut scripted := false
	if !interactive() {
		if s := script_opt {
			script = s
			scripted = true
		}
	}
	mut st := &SdlState{
		surfaces: surfaces
	}
	if scripted {
		// Deterministic and headless: no real devices, no display needed.
		if os.getenv('SDL_VIDEO_DRIVER') == '' {
			sdl3.set_hint('SDL_VIDEO_DRIVER', 'dummy')
		}
		st.surfaces = false
	}
	st.video = sdl3.init(sdl3.init_video | sdl3.init_events)
	if !st.video {
		log.warn('no video (${sdl3.get_error()}); running without OS windows')
		if !sdl3.init(sdl3.init_events) {
			log.error('SDL init failed: ${sdl3.get_error()}')
			return app.AppExit.error()
		}
	}
	defer {
		// Shutdown hooks (audio) release their SDL resources while SDL and
		// the windows are still alive.
		a.shutdown()
		window.prepare_backend_shutdown()
		for _, mut nw in st.natives {
			nw.destroy()
		}
		sdl3.quit()
	}
	mut frame := 0
	mut redraw := true
	for {
		mut w := a.world_mut()
		st.create_windows(mut w)
		if scripted {
			wid := st.primary_id()
			for step in script.steps {
				if step.frame == frame {
					st.shift = push_script_event(step.event, wid, st.shift)
				}
			}
		}
		// Reactive modes wait for an event, a redraw request or the timeout.
		focused := st.conv.focused.values().contains(true) || st.conv.focused.len == 0
		mode := if focused { settings.focused_mode } else { settings.unfocused_mode }
		mut ev := sdl3.Event{}
		mut have := false
		if mode is UpdateReactive && !redraw && !scripted {
			have = sdl3.wait_event_timeout(mut ev, int(mode.wait.milliseconds()))
		}
		w = a.world_mut()
		st.conv.bind(mut w)
		if have {
			if raw := st.translate(&ev) {
				st.conv.apply(mut w, raw)
			}
		}
		for sdl3.poll_event(mut ev) {
			if raw := st.translate(&ev) {
				st.conv.apply(mut w, raw)
			}
		}
		// Backend-written fields (size, scale, position, focus, cursor) are
		// state, not requests: refresh the cache so `sync` does not send
		// them back.
		st.refresh_caches(mut w)
		if st.conv.quit {
			w.write_message(app.AppExit.success())
			st.conv.quit = false
		}
		a.update()
		w = a.world_mut()
		st.sync_windows(mut w)
		redraw = w.resource[ecs.Messages[window.RequestRedraw]]().len() > 0
		if scripted && script.exit_after > 0 && frame + 1 >= script.exit_after {
			return a.should_exit() or { app.AppExit.success() }
		}
		if exit := a.should_exit() {
			return exit
		}
		frame++
	}
	return app.AppExit.success()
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
		nw := s.create_native(mut win) or { continue }
		s.natives[e.to_bits()] = nw
		s.conv.windows[nw.id] = e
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
			mp := w.get_mut_by_id(e, wid) or { continue }
			mut mwin := unsafe { &window.Window(mp) }
			nw.sync(mut mwin)
		}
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
		w.write_message(window.WindowClosed{e})
		w.write_message(window.WindowDestroyed{e})
		w.write_message(window.WindowEvent(window.WindowDestroyed{e}))
	}
}
