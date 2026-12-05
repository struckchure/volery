module input

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math

struct Counter {
mut:
	n int
}

struct CountSystem {
mut:
	c ecs.ResMut[Counter]
}

fn (mut s CountSystem) run() ! {
	mut c := s.c.get_mut()
	c.n++
}

fn new_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(InputPlugin{})
	return a
}

fn key(code KeyCode, state ButtonState) KeyboardInput {
	return KeyboardInput{
		key_code:    code
		logical_key: Key.character('a')
		state:       state
	}
}

fn test_keyboard_input_system() {
	mut a := new_app()
	mut w := a.world_mut()
	w.write_message(key(.key_a, .pressed))
	a.update()
	w = a.world_mut()
	codes := w.resource[ButtonInput[KeyCode]]()
	assert codes.just_pressed(.key_a)
	assert codes.pressed(.key_a)
	keys := w.resource[ButtonInput[Key]]()
	assert keys.just_pressed(Key.character('a'))
	a.update()
	w = a.world_mut()
	codes2 := w.resource[ButtonInput[KeyCode]]()
	assert !codes2.just_pressed(.key_a)
	assert codes2.pressed(.key_a)
	w.write_message(KeyboardFocusLost{})
	a.update()
	w = a.world_mut()
	codes3 := w.resource[ButtonInput[KeyCode]]()
	assert !codes3.pressed(.key_a)
	assert codes3.just_released(.key_a)
}

fn test_mouse_systems() {
	mut a := new_app()
	mut w := a.world_mut()
	w.write_message(MouseButtonInput{
		button: .left
		state:  .pressed
	})
	w.write_message(MouseMotion{math.vec2(1, 2)})
	w.write_message(MouseMotion{math.vec2(3, 4)})
	w.write_message(MouseWheel{
		unit: .pixel
		y:    200
	})
	w.write_message(MouseWheel{
		unit: .line
		y:    1
	})
	a.update()
	w = a.world_mut()
	assert w.resource[ButtonInput[MouseButton]]().just_pressed(.left)
	assert w.resource[AccumulatedMouseMotion]().delta == math.vec2(4, 6)
	scroll := w.resource[AccumulatedMouseScroll]()
	assert scroll.unit == .pixel
	assert scroll.delta == math.vec2(0, 3)
	a.update()
	w = a.world_mut()
	assert w.resource[AccumulatedMouseMotion]().delta == math.vec2(0, 0)
}

fn test_touch_system() {
	mut a := new_app()
	mut w := a.world_mut()
	w.write_message(TouchInput{
		phase:    .started
		position: math.vec2(1, 1)
		id:       7
	})
	a.update()
	w = a.world_mut()
	assert w.resource[Touches]().just_pressed(7)
	a.update()
	w = a.world_mut()
	assert !w.resource[Touches]().just_pressed(7)
	assert w.resource[Touches]().iter().len == 1
}

fn test_conditions() {
	mut a := new_app()
	a.init_resource[Counter]()
	a.add_systems(app.update, ecs.system(CountSystem{}).run_if(input_just_pressed(KeyCode.escape)))
	a.add_systems(app.update, ecs.system(CountSystem{}).run_if(input_toggle_active(false,
		MouseButton.left)))
	a.update()
	mut w := a.world_mut()
	assert w.resource[Counter]().n == 0
	w.write_message(key(.escape, .pressed))
	w.write_message(MouseButtonInput{
		button: .left
		state:  .pressed
	})
	a.update()
	w = a.world_mut()
	assert w.resource[Counter]().n == 2
	a.update()
	w = a.world_mut()
	// Escape is no longer just pressed; the toggle stays on.
	assert w.resource[Counter]().n == 3
	_ = input_pressed(KeyCode.escape)
	_ = input_just_released(KeyCode.escape)
}

fn test_debug_strings() {
	assert KeyCode.key_a.str() == 'KeyA'
	assert KeyCode.@fn.str() == 'Fn'
	assert KeyCode.f35.str() == 'F35'
	assert MouseButton.other(3).str() == 'Other(3)'
	assert Key.character('?').str() == 'Character("?")'
	assert Key.named(.arrow_left).str() == 'ArrowLeft'
	assert MouseMotion{math.vec2(1, -2.5)}.str() == 'MouseMotion { delta: Vec2(1.0, -2.5) }'
}

fn test_gamepad_systems() {
	mut a := new_app()
	mut w := a.world_mut()
	pad := w.spawn_empty()
	w.write_message(RawGamepadEvent(GamepadConnectionEvent.new(pad, GamepadConnected{
		name:      'Pad'
		vendor_id: 0x054c
	})))
	w.write_message(GamepadConnectionEvent.new(pad, GamepadConnected{
		name:      'Pad'
		vendor_id: 0x054c
	}))
	w.write_message(RawGamepadEvent(RawGamepadButtonChangedEvent.new(pad, .south, 1.0)))
	w.write_message(RawGamepadEvent(RawGamepadAxisChangedEvent.new(pad, .left_stick_x, -0.5)))
	a.update()
	w = a.world_mut()
	g := w.get[Gamepad](pad) or { panic('no gamepad') }
	assert g.vendor_id() or { 0 } == 0x054c
	assert g.product_id() == none
	assert g.just_pressed(.south)
	assert g.get(GamepadButton.south) or { 0 } == 1.0
	assert g.left_stick().x == -0.5
	assert w.get[GamepadSettings](pad) != none
	assert (w.get[ecs.Name](pad) or { panic('no name') }).as_str() == 'Pad'
	events := w.resource[ecs.Messages[GamepadEvent]]().iter_current_update_messages()
	assert events.len == 3
	assert events[0] is GamepadConnectionEvent
	assert events[1] is GamepadButtonChangedEvent
	assert events[2] is GamepadAxisChangedEvent
}

fn test_gamepad_debug_strings() {
	assert GamepadButton.south.str() == 'South'
	assert GamepadButton.@select.str() == 'Select'
	assert GamepadButton.d_pad_right.str() == 'DPadRight'
	assert GamepadButton.other(3).str() == 'Other(3)'
	assert GamepadButton.other(3).other_code() or { 99 } == 3
	assert GamepadButton.all().len == 19
	assert GamepadAxis.right_z.str() == 'RightZ'
	assert GamepadAxis.other(0).str() == 'Other(0)'
	assert GamepadAxis.all().len == 6
	assert debug_gamepad_input(GamepadAxis.left_stick_x) == 'Axis(LeftStickX)'
	assert debug_gamepad_connection(GamepadConnected{ name: 'X', vendor_id: 1 }) == 'Connected { name: "X", vendor_id: Some(1), product_id: None }'
	r := GamepadRumbleRequest(GamepadRumbleStop{})
	assert r.gamepad() == ecs.Entity{}
	assert gamepad_rumble_weak_max == GamepadRumbleIntensity.weak_motor(1.0)
	err := AxisSettingsError{
		kind:      .threshold
		threshold: 3.0
	}
	assert err.msg() == 'invalid threshold 3, expected 0.0 <= threshold <= 2.0'
}
