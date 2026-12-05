module sdl

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.window

// The converter: raw events in, messages out, without SDL. In its own
// file: next to the react tests above, the pinned V emitted ecs's
// `component_id[MessageRegistry]` under a wrong C name (the cross-module
// generic bug in spikes/v_capabilities).

fn converter_app() (&app.App, ecs.Entity) {
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{})
	a.add_plugins(input.InputPlugin{})
	mut w := a.world_mut()
	pid := w.register_component[window.PrimaryWindow]()
	e := w.entities_with_id(pid)[0]
	return a, e
}

fn test_converter_keyboard_and_mouse() {
	mut a, e := converter_app()
	mut c := Converter{}
	mut w := a.world_mut()
	c.bind(mut w)
	assert c.primary == e
	c.apply(mut w, RawKey{
		scancode: 4
		keycode:  u32(`a`)
		down:     true
	})
	c.apply(mut w, RawMouseButton{
		button: 1
		down:   true
	})
	c.apply(mut w, RawMouseMotion{
		x:  10
		y:  20
		dx: 1
		dy: 2
	})
	c.apply(mut w, RawMouseMotion{
		x:  14
		y:  22
		dx: 4
		dy: 2
	})
	keys := w.resource[ecs.Messages[input.KeyboardInput]]().iter_current_update_messages()
	assert keys.len == 1
	assert keys[0].str() == 'KeyboardInput { key_code: KeyA, logical_key: Character("a"), state: Pressed, text: Some("a"), repeat: false, window: ${e} }'
	moved := w.resource[ecs.Messages[window.CursorMoved]]().iter_current_update_messages()
	assert moved.len == 2
	assert moved[1].str() == 'CursorMoved { window: ${e}, position: Vec2(14.0, 22.0), delta: Some(Vec2(4.0, 2.0)) }'
	a.update()
	w = a.world_mut()
	assert w.resource[input.ButtonInput[input.KeyCode]]().just_pressed(.key_a)
	assert w.resource[input.ButtonInput[input.Key]]().pressed(input.Key.character('a'))
	assert w.resource[input.ButtonInput[input.MouseButton]]().pressed(.left)
	assert w.resource[input.AccumulatedMouseMotion]().delta.x == 5
	win := w.get[window.Window](e) or { panic('no window') }
	pos := win.cursor_position() or { panic('no cursor') }
	assert pos.x == 14
}

fn test_converter_window_events() {
	mut a, e := converter_app()
	mut c := Converter{}
	mut w := a.world_mut()
	c.bind(mut w)
	c.apply(mut w, RawWindow{
		kind:  .scale_changed
		scale: 2
	})
	c.apply(mut w, RawWindow{
		kind: .pixel_size_changed
		x:    1600
		y:    1000
	})
	c.apply(mut w, RawWindow{
		kind: .focus_lost
	})
	c.apply(mut w, RawWindow{
		kind: .close_requested
	})
	win := w.get[window.Window](e) or { panic('no window') }
	assert win.width() == 800
	assert !win.focused
	resized := w.resource[ecs.Messages[window.WindowResized]]().iter_current_update_messages()
	assert resized == [window.WindowResized{
		window: e
		width:  800
		height: 500
	}]
	assert w.resource[ecs.Messages[input.KeyboardFocusLost]]().len() == 1
	// Six from the events above, two from startup (will resume, running).
	assert w.resource[ecs.Messages[window.WindowEvent]]().len() == 8
	// close_when_requested: closing this frame, despawned the next, then the
	// app exits as no window is left.
	a.update()
	a.update()
	w = a.world_mut()
	assert !w.contains(e)
	exit := a.should_exit() or { panic('no exit') }
	assert exit.is_success()
}

fn test_logical_keys() {
	assert logical_key(u32(`?`)).str() == 'Character("?")'
	assert logical_key(0x0d).str() == 'Enter'
	assert logical_key(225 | sdlk_scancode_mask).str() == 'Shift'
	assert logical_key(80 | sdlk_scancode_mask).str() == 'ArrowLeft'
	assert logical_key(59 | sdlk_scancode_mask).str() == 'F2'
	assert key_code_from_scancode(56) == .slash
	assert scancode_from_key_code(.slash) == 56
	assert us_keycode(.slash, true) == u32(`?`)
	assert us_keycode(.key_a, true) == u32(`A`)
	assert mouse_button(4) == .back
}

// The app starts as winit starts it in Bevy (will resume, running); SDL's
// background events (iOS, Android) pass through, each phase written once.
fn test_converter_app_lifecycle() {
	mut a, _ := converter_app()
	mut c := Converter{}
	mut w := a.world_mut()
	c.bind(mut w)
	c.bind(mut w)
	c.apply(mut w, RawLifecycle{.will_suspend})
	c.apply(mut w, RawLifecycle{.suspended})
	c.apply(mut w, RawLifecycle{.suspended})
	c.apply(mut w, RawLifecycle{.will_resume})
	c.apply(mut w, RawLifecycle{.running})
	got := w.resource[ecs.Messages[window.AppLifecycle]]().iter_current_update_messages()
	assert got == [window.AppLifecycle.will_resume, .running, .will_suspend, .suspended, .will_resume,
		.running]
}
