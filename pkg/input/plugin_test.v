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
