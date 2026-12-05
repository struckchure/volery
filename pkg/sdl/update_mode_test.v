module sdl

import time
import volery.pkg.app
import volery.pkg.ecs
import volery.internal.sdl3
import volery.pkg.input
import volery.pkg.window

// Update modes (Bevy's `UpdateMode`, `WinitSettings` presets and the
// runner's `should_update`), checked on the runner's state without a
// display.

fn test_event_classes() {
	assert event_class(sdl3.event_key_down) == .window
	assert event_class(sdl3.event_window_close_requested) == .window
	assert event_class(sdl3.event_quit) == .window
	assert event_class(sdl3.event_finger_down) == .window
	assert event_class(sdl3.event_gamepad_added) == .device
	assert event_class(sdl3.event_joystick_axis_motion) == .device
	assert event_class(sdl3.event_display_first) == .device
	assert event_class(sdl3.event_audio_device_added) == .device
	assert event_class(sdl3.event_keyboard_added) == .device
	assert event_class(sdl3.event_user) == .user
	assert event_class(sdl3.event_user + 5) == .user
}

fn test_presets_match_bevy() {
	game := SdlSettings.game()
	assert game.focused_mode is UpdateContinuous
	assert same_mode(game.unfocused_mode, reactive_low_power(time.second / 60))
	desktop := SdlSettings.desktop_app()
	assert same_mode(desktop.focused_mode, reactive(5 * time.second))
	assert same_mode(desktop.unfocused_mode, reactive_low_power(60 * time.second))
	mobile := SdlSettings.mobile()
	assert same_mode(mobile.focused_mode, reactive(time.second / 60))
	assert same_mode(mobile.unfocused_mode, reactive_low_power(time.second))
	cont := SdlSettings.continuous()
	assert cont.focused_mode is UpdateContinuous
	assert cont.unfocused_mode is UpdateContinuous
	assert same_mode(game.update_mode(true), UpdateContinuous{})
	assert !same_mode(reactive(time.second), reactive_low_power(time.second))
}

fn idle_runner(mut a app.App, mode UpdateMode) &Runner {
	mut r := Runner.new(mut a, SdlSettings{}, false, none, &SdlGamepads{})
	r.mode = mode
	r.redraw_requested = false
	r.wait_elapsed = false
	r.scheduled_start = time.now().add(time.hour)
	return r
}

fn test_reactive_low_power_ignores_device_events() {
	mut a := app.App.new()
	mut r := idle_runner(mut a, reactive_low_power(time.hour))
	assert !r.should_update()
	r.device_event = true
	assert !r.should_update()
	r.window_event = true
	assert r.should_update()

	mut full := idle_runner(mut a, reactive(time.hour))
	full.device_event = true
	assert full.should_update()

	mut user := idle_runner(mut a, UpdateReactive{
		wait:                 time.hour
		react_to_user_events: false
	})
	user.user_event = true
	assert !user.should_update()
	user.wait_elapsed = true
	assert user.should_update()
}

fn test_continuous_always_updates_and_never_waits() {
	mut a := app.App.new()
	r := idle_runner(mut a, UpdateContinuous{})
	assert r.should_update()
	assert r.wait_ms() == 0
}

fn test_reactive_waits_until_the_scheduled_update() {
	mut a := app.App.new()
	mut r := idle_runner(mut a, reactive(time.hour))
	r.scheduled_start = time.now().add(200 * time.millisecond)
	ms := r.wait_ms()
	assert ms > 0 && ms <= 201
	r.redraw_requested = true
	assert r.wait_ms() == 0
	r.redraw_requested = false
	r.scheduled_start = time.now().add(-time.second)
	assert r.wait_ms() == 0
}

struct ModeSwitch {
mut:
	settings ecs.ResMut[SdlSettings]
	frames   int
}

fn (mut s ModeSwitch) run() ! {
	s.frames++
	if s.frames == 2 {
		desktop := SdlSettings.desktop_app()
		mut p := s.settings.get_mut()
		p.focused_mode = desktop.focused_mode
		p.unfocused_mode = desktop.unfocused_mode
	}
}

// The runner reads `SdlSettings` as a resource every turn, so a system can
// switch modes, as Bevy's `window/low_power` does; the change forces one
// update (Bevy restarts the schedule on a mode change).
fn test_settings_resource_changes_the_mode() {
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(SdlPlugin{
		script: ScriptedInput{
			exit_after: 4
		}
	})
	a.add_systems(app.update, ecs.system(ModeSwitch{}))
	exit := a.run()
	assert exit.is_success()
	s := a.world().resource[SdlSettings]()
	assert same_mode(s.focused_mode, reactive(5 * time.second))
}

// `EventLoopProxy.wake_up` reaches a waiting loop as a user event (Bevy's
// `WinitUserEvent::WakeUp`).
fn test_wake_up_is_a_user_event() {
	assert sdl3.init(sdl3.init_events)
	defer {
		sdl3.quit()
	}
	assert EventLoopProxy{}.wake_up()
	mut ev := sdl3.Event{}
	start := time.now()
	assert sdl3.wait_event_timeout(mut ev, 2000)
	assert time.since(start) < time.second
	assert event_class(unsafe { ev.type }) == .user
}
