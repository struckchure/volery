module sdl

import time
import volery.pkg.app
import volery.pkg.ecs
import volery.internal.sdl3
import volery.pkg.input
import volery.pkg.window

// The SDL gamepad backend end to end with a scripted virtual gamepad on
// the dummy video driver: connection, buttons, sticks, triggers, rumble
// and disconnection.

fn test_axis_and_button_conversion() {
	assert gamepad_button(sdl3.gamepad_button_south) == .south
	assert gamepad_button(sdl3.gamepad_button_back) == .@select
	assert gamepad_button(sdl3.gamepad_button_guide) == .mode
	assert gamepad_button(sdl3.gamepad_button_left_shoulder) == .left_trigger
	assert gamepad_button(sdl3.gamepad_button_right_stick) == .right_thumb
	assert gamepad_button(20) == input.GamepadButton.other(20)
	assert sdl_gamepad_button(.d_pad_left)? == sdl3.gamepad_button_dpad_left
	assert sdl_gamepad_button(.left_trigger2) == none
	k, v := gamepad_axis(sdl3.gamepad_axis_lefty, -32768)
	assert k == GamepadAxisValue(input.GamepadAxis.left_stick_y) && v == 1
	t, tv := gamepad_axis(sdl3.gamepad_axis_right_trigger, 32767)
	assert t == GamepadAxisValue(input.GamepadButton.right_trigger2) && tv == 1
	assert trigger_raw(0) == -32768 && trigger_raw(1) == 32767
	assert axis_raw(1) == 32767 && axis_raw(-1) == -32768 && axis_raw(0) == 0
	assert rumble_strength(0.5) == 32767 && rumble_strength(2) == 65535
}

struct PadLog {
mut:
	connected    int
	disconnected int
	south        []string
	stick_x      f32
	trigger      f32
	left_trigger f32
	still_pad    bool
}

struct PadItem {
	id  ecs.Entity
	pad &input.Gamepad
}

struct PadWatch {
mut:
	frame  int
	log    ecs.ResMut[PadLog]
	pads   ecs.Query[PadItem]
	conns  ecs.MessageReader[input.GamepadConnectionEvent]
	rumble ecs.MessageWriter[input.GamepadRumbleRequest]
}

fn (mut s PadWatch) run() ! {
	s.frame++
	mut l := s.log.get_mut()
	for c in s.conns.read() {
		if c.connected() {
			l.connected++
		} else {
			l.disconnected++
		}
	}
	l.still_pad = false
	l.left_trigger = 0
	for p in s.pads.iter() {
		l.still_pad = true
		if p.pad.just_pressed(.south) {
			l.south << 'pressed'
		}
		if p.pad.just_released(.south) {
			l.south << 'released'
		}
		l.stick_x = p.pad.get(input.GamepadAxis.left_stick_x) or { 0 }
		l.trigger = p.pad.get(input.GamepadButton.right_trigger2) or { 0 }
		l.left_trigger = p.pad.get(input.GamepadButton.left_trigger2) or { 0 }
		if s.frame == 10 {
			s.rumble.write(input.GamepadRumbleRequest(input.GamepadRumbleAdd{
				gamepad:   p.id
				duration:  time.second
				intensity: input.GamepadRumbleIntensity.strong_motor(0.5)
			}))
		}
	}
}

struct Rumbled {
mut:
	low   u16
	high  u16
	calls int
}

fn test_virtual_gamepad_end_to_end() {
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(SdlPlugin{
		script: ScriptedInput{
			steps:      [
				at(1, ScriptGamepadConnect{}),
				at(3, ScriptGamepadButton{ button: .south, down: true }),
				at(5, ScriptGamepadButton{ button: .south }),
				at(6, ScriptGamepadAxis{ input: input.GamepadAxis.left_stick_x, value: 0.5 }),
				at(7, ScriptGamepadAxis{ input: input.GamepadButton.right_trigger2, value: 0.8 }),
				at(8, ScriptGamepadButton{ button: .left_trigger2, down: true }),
			]
			exit_after: 14
		}
	})
	a.init_resource[PadLog]()
	a.add_systems(app.update, ecs.system(PadWatch{}))
	mut rumbled := &Rumbled{}
	a.add_shutdown_hook('gamepad_test', fn [mut rumbled] (mut a app.App) {
		backend := a.world().resource[GamepadBackend]()
		rumbled.low, rumbled.high, rumbled.calls = backend.state.virtual_rumble(0)
	})!
	assert a.run().is_success()
	l := a.world().resource[PadLog]()
	assert l.connected == 1
	assert l.south == ['pressed', 'released']
	assert l.stick_x > 0.49 && l.stick_x < 0.51
	assert l.trigger > 0.79 && l.trigger < 0.81
	assert l.left_trigger > 0.99
	assert l.still_pad
	assert rumbled.calls >= 1
	assert rumbled.low > 32000 && rumbled.low < 33000
	assert rumbled.high == 0
}

// Bevy's `magnitude_conversion` (bevy_gilrs rumble.rs).
fn test_magnitude_conversion() {
	assert rumble_strength(1.0) == max_u16
	assert rumble_strength(0.0) == 0
	assert rumble_strength(2.0) == max_u16
	assert rumble_strength(-1.0) == 0
	assert rumble_strength(-0.1) == 0
}

// Bevy's `motors_map_to_their_own_effects`: strong drives SDL's
// low-frequency motor, weak the high-frequency one, MAX both; Stop clears.
fn test_motors_map_to_their_own_motors() {
	sdl3.set_hint('SDL_VIDEO_DRIVER', 'dummy')
	assert sdl3.init(sdl3.init_events | sdl3.init_gamepad)
	defer {
		sdl3.quit()
	}
	mut g := &SdlGamepads{
		ready: true
	}
	mut v := sdl3.attach_virtual_gamepad('test pad', 1, 2) or { panic('no virtual gamepad') }
	defer {
		v.detach()
	}
	pad := sdl3.open_gamepad(v.id)
	assert pad != unsafe { nil }
	defer {
		sdl3.close_gamepad(pad)
	}
	e := ecs.Entity.from_bits(42)
	g.by_id[v.id] = GamepadEntry{e, pad}
	now := time.now()
	cases := [input.GamepadRumbleIntensity.strong_motor(1), input.GamepadRumbleIntensity.weak_motor(1),
		input.gamepad_rumble_max]
	for i, intensity in cases {
		g.play([input.GamepadRumbleRequest(input.GamepadRumbleStop{ gamepad: e }), input.GamepadRumbleRequest(input.GamepadRumbleAdd{
			gamepad:   e
			duration:  10 * time.millisecond
			intensity: intensity
		})], now)
		low, high, _ := v.rumble()
		match i {
			0 {
				assert low == max_u16 && high == 0
			}
			1 {
				assert low == 0 && high == max_u16
			}
			else {
				assert low == max_u16 && high == max_u16
			}
		}
	}
	// Once the effect's time has passed, the motors stop.
	g.play([], now.add(time.second))
	low, high, _ := v.rumble()
	assert low == 0 && high == 0
}
