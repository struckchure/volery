module sdl

import os
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.internal.sdl3
import volery.pkg.window
import volery.pkg.log as vlog
import log

// EventClass is what an SDL event counts as for `UpdateReactive`.
pub enum EventClass {
	window // window, keyboard, mouse, touch, pen, text, drop, quit
	device // displays, device hot-plug, joysticks, gamepads, audio, sensors, cameras, render
	user   // SDL_EVENT_USER and up
}

// event_class sorts an SDL event type into its class.
pub fn event_class(t u32) EventClass {
	if t >= sdl3.event_user {
		return .user
	}
	if (t >= sdl3.event_display_first && t <= sdl3.event_display_last)
		|| t == sdl3.event_keymap_changed || t == sdl3.event_keyboard_added
		|| t == sdl3.event_keyboard_removed || t == sdl3.event_mouse_added
		|| t == sdl3.event_mouse_removed
		|| (t >= sdl3.event_joystick_axis_motion && t < sdl3.event_finger_down)
		|| (t >= sdl3.event_audio_device_added && t < sdl3.event_pen_proximity_in)
		|| (t >= sdl3.event_camera_device_added && t < sdl3.event_private0) {
		return .device
	}
	return .window
}

// Runner drives the app in the shape of SDL's main callbacks (the role of
// winit's `ApplicationHandler` in Bevy): `init` once, `event` for each SDL
// event, `iterate` once per turn of the platform's loop, `quit` once. The
// desktop loop in `run` calls them in order; platforms that own the loop
// (the web, iOS, Android) call them from their callbacks.
@[heap]
pub struct Runner {
mut:
	a        &app.App  = unsafe { nil }
	st       &SdlState = unsafe { nil }
	settings SdlSettings
	script   ScriptedInput
	scripted bool
	frame    int
	mode     UpdateMode = UpdateContinuous{}
	// Bevy's `WinitAppRunnerState` flags.
	redraw_requested bool = true
	wait_elapsed     bool = true
	scheduled_start  ?time.Time
	device_event     bool
	window_event     bool
	user_event       bool
	sdl_up           bool
	quit_done        bool
	settings_id      ecs.ComponentId
	has_settings_id  bool
	// Bench mode (`VOLERY_BENCH_SECS`): bench_on is read once; a quit
	// request still ends a bench run early.
	bench_on       bool
	bench          BenchRun
	bench_finished bool
	quit_requested bool
}

// Runner.new prepares a runner for `a`; `init` starts it.
pub fn Runner.new(mut a app.App, settings SdlSettings, surfaces bool, script ?ScriptedInput, gamepads &SdlGamepads) &Runner {
	mut r := &Runner{
		a:        unsafe { &a }
		settings: settings
		mode:     settings.focused_mode
		st:       &SdlState{
			surfaces: surfaces
			gamepads: gamepads
		}
	}
	bench := window.bench_config()
	if bench.enabled() {
		r.bench_on = true
		r.bench = BenchRun{
			config: bench
		}
		// Time the frame's stages too (`VOLERY_BENCH_STAGES`); with
		// `VOLERY_BENCH_SYSTEMS=<n>` every system as well, the n slowest
		// listed (1 lists `bench_top_systems`).
		systems := os.getenv('VOLERY_BENCH_SYSTEMS').int()
		if systems > 0 {
			r.bench.top_systems = if systems == 1 { bench_top_systems } else { systems }
		}
		vlog.set_bench_spans(if systems > 0 {
			vlog.BenchSpanLevel.systems
		} else {
			vlog.BenchSpanLevel.stages
		})
	}
	if !interactive() {
		if s := script {
			r.script = s
			r.scripted = true
		}
	}
	return r
}

// init finishes the plugins, starts SDL and opens the first windows
// (SDL's `SDL_AppInit`).
pub fn (mut r Runner) init() ! {
	mut a := r.a
	if a.plugins_state() != .cleaned {
		for a.plugins_state() == .adding {
		}
		a.finish()
		a.cleanup()
	}
	if r.scripted {
		// Deterministic and headless: no real devices, no display needed.
		if os.getenv('SDL_VIDEO_DRIVER') == '' {
			sdl3.set_hint('SDL_VIDEO_DRIVER', 'dummy')
		}
		r.st.surfaces = false
	}
	r.st.video = sdl3.init(sdl3.init_video | sdl3.init_events)
	if !r.st.video {
		log.warn('no video (${sdl3.get_error()}); running without OS windows')
		if !sdl3.init(sdl3.init_events) {
			return error('SDL init failed: ${sdl3.get_error()}')
		}
	}
	r.sdl_up = true
	if r.st.video && !r.scripted {
		sdl3.install_gesture_monitor()
	}
	if sdl3.init_sub_system(sdl3.init_gamepad) {
		r.st.gamepads.ready = true
	} else {
		log.warn('no gamepads: ${sdl3.get_error()}')
	}
	r.prepare()
}

// event applies one SDL event (SDL's `SDL_AppEvent`).
pub fn (mut r Runner) event(ev &sdl3.Event) {
	t := unsafe { ev.type }
	if t >= sdl3.event_display_first && t <= sdl3.event_display_last {
		r.st.monitors_dirty = true
	}
	match event_class(t) {
		.window { r.window_event = true }
		.device { r.device_event = true }
		.user { r.user_event = true }
	}
	if r.st.gamepads.ready {
		mut gw := r.a.world_mut()
		if r.st.apply_gamepad_event(mut gw, ev) {
			return
		}
	}
	mut pw := r.a.world_mut()
	if apply_pinch(mut pw, ev) {
		return
	}
	raw := r.st.translate(ev) or { return }
	if raw is RawQuit {
		// A quit request always gets an update to write `AppExit`.
		r.redraw_requested = true
	}
	mut w := r.a.world_mut()
	r.st.conv.apply(mut w, raw)
}

// should_update is Bevy's `should_update`: always for continuous mode and
// scripted runs; otherwise when the wait passed, a redraw was requested,
// or an event of a class the mode reacts to arrived.
fn (r &Runner) should_update() bool {
	if r.scripted || r.redraw_requested || r.wait_elapsed {
		return true
	}
	return match r.mode {
		UpdateContinuous {
			true
		}
		UpdateReactive {
			(r.mode.react_to_device_events && r.device_event)
				|| (r.mode.react_to_user_events && r.user_event)
				|| (r.mode.react_to_window_events && r.window_event)
		}
	}
}

// current_settings reads `SdlSettings` from the world (systems may change
// it), falling back to the plugin's.
fn (mut r Runner) current_settings() SdlSettings {
	mut w := r.a.world_mut()
	// By component id: a generic `get_resource[SdlSettings]` called from
	// here was not instantiated by the pinned V in some programs
	// (cross-module generic bug, as for `Converter.window_of`).
	if !r.has_settings_id {
		r.settings_id = w.register_component[SdlSettings]()
		r.has_settings_id = true
	}
	if p := w.resource_ptr_by_id(r.settings_id) {
		return *unsafe { &SdlSettings(p) }
	}
	return r.settings
}

// iterate runs one turn: the app update when `should_update` says so,
// then window sync and scheduling (SDL's `SDL_AppIterate`). It returns the
// exit code once the app should exit.
pub fn (mut r Runner) iterate() ?app.AppExit {
	mut a := r.a
	focused := r.st.conv.focused.values().contains(true) || r.st.conv.focused.len == 0
	// Bench windows are rarely frontmost: bench mode always updates.
	mode := if r.bench_on {
		UpdateMode(UpdateContinuous{})
	} else {
		r.current_settings().update_mode(focused)
	}
	if !same_mode(mode, r.mode) {
		// Bevy: a mode change forces an update and restarts the schedule.
		r.redraw_requested = true
		r.wait_elapsed = true
		r.scheduled_start = none
		r.mode = mode
	}
	begin := time.now()
	if r.mode is UpdateReactive {
		if next := r.scheduled_start {
			if begin >= next {
				r.wait_elapsed = true
			}
		}
	}
	if r.should_update() {
		mut w := a.world_mut()
		// Backend-written fields (size, scale, position, focus, cursor)
		// are state, not requests: refresh the cache so `sync` does not
		// send them back.
		r.st.refresh_caches(mut w)
		drain_gestures(mut w)
		if r.st.conv.quit {
			w.write_message(app.AppExit.success())
			r.st.conv.quit = false
			r.quit_requested = true
		}
		r.redraw_requested = false
		r.device_event = false
		r.window_event = false
		r.user_event = false
		a.update()
		w = a.world_mut()
		r.st.sync_windows(mut w)
		if w.resource[ecs.Messages[window.RequestRedraw]]().len() > 0 {
			r.redraw_requested = true
		}
		if r.mode is UpdateReactive && r.wait_elapsed {
			start := r.scheduled_start or { begin }
			next := start.add(r.mode.wait)
			now := time.now()
			r.scheduled_start = if next < now { now } else { next }
		}
		r.wait_elapsed = false
		if r.bench_on {
			if done := r.bench_update() {
				return done
			}
			r.frame++
			r.prepare()
			return none
		}
		if r.scripted && r.script.exit_after > 0 && r.frame + 1 >= r.script.exit_after {
			return a.should_exit() or { app.AppExit.success() }
		}
		if exit := a.should_exit() {
			return exit
		}
		r.frame++
	}
	r.prepare()
	return none
}

// bench_update counts one update of a bench run. It returns the exit once
// the measurement is done, after printing the result line. Until then an
// `AppExit` the app wrote is ignored (examples end their probe runs after a
// fixed number of frames), except an error, a quit request, or when no
// window is left.
fn (mut r Runner) bench_update() ?app.AppExit {
	now := window.bench_now()
	was_measuring := r.bench.measuring
	if was_measuring {
		if true in r.st.conv.occluded.values() {
			r.bench.hidden_frames++
		}
		if true !in r.st.conv.focused.values() {
			r.bench.unfocused_frames++
		}
	}
	if res := r.bench.tick(now, window.bench_display_wait()) {
		eprintln(res.line())
		times := vlog.bench_span_times()
		eprintln(vlog.bench_stages_line(times, res.frames) + r.bench.state_fields() +
			bench_cpu_fields(r.bench.cpu_start, bench_cpu_now(), res.frames))
		if times.any(it.system) {
			eprintln(vlog.bench_systems_line(times, res.frames, r.bench.top_systems))
		}
		r.bench_finished = true
		return app.AppExit.success()
	}
	if r.bench.measuring && !was_measuring {
		// The warm-up just ended: the stage totals start with the count.
		vlog.reset_bench_spans()
		r.bench.cpu_start = bench_cpu_now()
	}
	if code := r.a.should_exit() {
		if code.is_error() || r.quit_requested || r.st.natives.len == 0 {
			eprintln(r.bench.aborted_line(now))
			return code
		}
	}
	return none
}

// prepare opens windows for new `Window` entities, pushes the script's
// events for the next update and binds the converter, so events that
// arrive before the next `iterate` reach the right windows.
fn (mut r Runner) prepare() {
	mut w := r.a.world_mut()
	r.st.create_monitors(mut w)
	r.st.create_windows(mut w)
	if r.scripted {
		wid := r.st.primary_id()
		for step in r.script.steps {
			if step.frame == r.frame {
				match step.event {
					ScriptGamepadAxis, ScriptGamepadButton, ScriptGamepadConnect,
					ScriptGamepadDisconnect {
						r.st.apply_gamepad_script(step.event)
					}
					ScriptDoubleTap, ScriptPan, ScriptPinch, ScriptRotation {
						push_gesture_script(step.event, wid)
					}
					else {
						r.st.shift = push_script_event(step.event, wid, r.st.shift)
					}
				}
			}
		}
	}
	w = r.a.world_mut()
	r.st.conv.bind(mut w)
}

// wait_ms is how long the desktop loop may block waiting for an event
// before the next `iterate`: zero in continuous mode, for scripted runs
// and with a pending redraw; otherwise until the next scheduled update.
pub fn (r &Runner) wait_ms() int {
	if r.scripted || r.redraw_requested || r.wait_elapsed || r.mode is UpdateContinuous {
		return 0
	}
	next := r.scheduled_start or { return 0 }
	left := next - time.now()
	if left <= 0 {
		return 0
	}
	ms := left.milliseconds()
	return if ms > max_i32 { max_i32 } else { int(ms) + 1 }
}

// quit shuts the app down and releases SDL (SDL's `SDL_AppQuit`).
// Shutdown hooks (audio) release their SDL resources while SDL and the
// windows are still alive. Safe to call more than once.
pub fn (mut r Runner) quit() {
	if r.quit_done {
		return
	}
	r.quit_done = true
	mut a := r.a
	a.shutdown()
	if !r.sdl_up {
		return
	}
	window.prepare_backend_shutdown()
	for _, mut nw in r.st.natives {
		nw.destroy()
	}
	r.st.release_gl()
	r.st.close_gamepads()
	sdl3.quit()
}

fn same_mode(a UpdateMode, b UpdateMode) bool {
	if a is UpdateContinuous {
		return b is UpdateContinuous
	}
	if a is UpdateReactive && b is UpdateReactive {
		return a.wait == b.wait && a.react_to_device_events == b.react_to_device_events
			&& a.react_to_user_events == b.react_to_user_events
			&& a.react_to_window_events == b.react_to_window_events
	}
	return false
}

// run is the desktop loop over the runner's callbacks: wait for an event
// or the next scheduled update, apply the pending events, iterate. On the
// web the browser owns the loop instead (`run_web`).
fn run(mut a app.App, settings SdlSettings, surfaces bool, script ?ScriptedInput, gamepads &SdlGamepads) app.AppExit {
	$if wasm32_emscripten {
		return run_web(mut a, settings, surfaces, script, gamepads)
	}
	mut r := Runner.new(mut a, settings, surfaces, script, gamepads)
	defer {
		r.quit()
	}
	r.init() or {
		log.error(err.msg())
		return app.AppExit.error()
	}
	mut ev := sdl3.Event{}
	for {
		// Each frame in its own autorelease pool (macOS, iOS): Metal's
		// autoreleased per-frame objects are freed every frame, not at exit.
		pool := sdl3.pool_push()
		wait := r.wait_ms()
		if wait > 0 && sdl3.wait_event_timeout(mut ev, wait) {
			r.event(&ev)
		}
		for sdl3.poll_event(mut ev) {
			r.event(&ev)
		}
		exit_code := r.iterate()
		sdl3.pool_pop(pool)
		if code := exit_code {
			if r.bench_finished {
				// The result is printed: end here with status 0, whatever
				// the app would check or report after `run`.
				r.quit()
				exit(0)
			}
			return code
		}
	}
	return app.AppExit.success()
}
