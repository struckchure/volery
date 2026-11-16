module sdl

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.window

// Bevy's `bevy_winit/src/state.rs` tests, as message-pipeline tests: a
// system calls the react functions on the window, as the runner does.

struct WindowMutItem {
	e ecs.Entity
mut:
	w &window.Window
}

struct ScaleTarget {
	scale f64
}

struct ReactToScale {
mut:
	win     ecs.Single[WindowMutItem]
	target  ecs.Res[ScaleTarget]
	backend ecs.MessageWriter[window.WindowBackendScaleFactorChanged]
	changed ecs.MessageWriter[window.WindowScaleFactorChanged]
	events  ecs.MessageWriter[window.WindowEvent]
}

fn (mut s ReactToScale) run() ! {
	item := s.win.get()
	mut w := item.w
	backend, changed := react_to_scale_factor_change(item.e, mut w, s.target.get().scale)
	s.backend.write(backend)
	s.events.write(window.WindowEvent(backend))
	if ch := changed {
		s.changed.write(ch)
		s.events.write(window.WindowEvent(ch))
	}
}

fn setup_scale_app(initial f32, changed f64) (&app.App, ecs.Entity) {
	mut a := app.App.new()
	a.add_message[window.WindowBackendScaleFactorChanged]()
	a.add_message[window.WindowScaleFactorChanged]()
	a.add_message[window.WindowEvent]()
	a.insert_resource(ScaleTarget{changed})
	a.add_systems(app.update, ecs.system(ReactToScale{}))
	mut win := window.Window{}
	win.resolution.set_scale_factor(initial)
	mut w := a.world_mut()
	e := w.spawn(win)
	return a, e
}

fn test_react_to_scale_factor_change_with_changed_scale_factor() {
	mut a, e := setup_scale_app(1.0, 2.0)
	a.update()
	w := a.world()
	win := w.get[window.Window](e) or { panic('no window') }
	assert win.resolution.scale_factor() == 2.0
	backend := w.resource[ecs.Messages[window.WindowBackendScaleFactorChanged]]()
	assert backend.len() == 1
	assert backend.iter_current_update_messages() == [
		window.WindowBackendScaleFactorChanged{
			window:       e
			scale_factor: 2.0
		},
	]
	changed := w.resource[ecs.Messages[window.WindowScaleFactorChanged]]()
	assert changed.len() == 1
	assert changed.iter_current_update_messages() == [
		window.WindowScaleFactorChanged{
			window:       e
			scale_factor: 2.0
		},
	]
	events := w.resource[ecs.Messages[window.WindowEvent]]().iter_current_update_messages()
	assert events.len == 2
	assert events[0] is window.WindowBackendScaleFactorChanged
	assert events[1] is window.WindowScaleFactorChanged
}

fn test_react_to_scale_factor_change_with_same_scale_factor() {
	mut a, e := setup_scale_app(1.0, 1.0)
	a.update()
	w := a.world()
	win := w.get[window.Window](e) or { panic('no window') }
	assert win.resolution.scale_factor() == 1.0
	assert w.resource[ecs.Messages[window.WindowBackendScaleFactorChanged]]().len() == 1
	assert w.resource[ecs.Messages[window.WindowScaleFactorChanged]]().is_empty()
	events := w.resource[ecs.Messages[window.WindowEvent]]().iter_current_update_messages()
	assert events.len == 1
	assert events[0] is window.WindowBackendScaleFactorChanged
}

struct SizeTarget {
	width  u32
	height u32
}

struct ReactToResize {
mut:
	win     ecs.Single[WindowMutItem]
	target  ecs.Res[SizeTarget]
	resized ecs.MessageWriter[window.WindowResized]
	events  ecs.MessageWriter[window.WindowEvent]
}

fn (mut s ReactToResize) run() ! {
	item := s.win.get()
	mut w := item.w
	t := s.target.get()
	m := react_to_resize(item.e, mut w, t.width, t.height)
	s.resized.write(m)
	s.events.write(window.WindowEvent(m))
}

fn setup_resize_app(w0 u32, h0 u32, w1 u32, h1 u32) (&app.App, ecs.Entity) {
	mut a := app.App.new()
	a.add_message[window.WindowResized]()
	a.add_message[window.WindowEvent]()
	a.insert_resource(SizeTarget{w1, h1})
	a.add_systems(app.update, ecs.system(ReactToResize{}))
	mut w := a.world_mut()
	e := w.spawn(window.Window{
		resolution: window.WindowResolution.new(w0, h0)
	})
	return a, e
}

fn check_resize(w0 u32, h0 u32, w1 u32, h1 u32) {
	mut a, e := setup_resize_app(w0, h0, w1, h1)
	a.update()
	w := a.world()
	win := w.get[window.Window](e) or { panic('no window') }
	assert win.resolution.physical_width() == w1
	assert win.resolution.physical_height() == h1
	expected := window.WindowResized{
		window: e
		width:  f32(w1)
		height: f32(h1)
	}
	assert w.resource[ecs.Messages[window.WindowResized]]().iter_current_update_messages() == [
		expected,
	]
	events := w.resource[ecs.Messages[window.WindowEvent]]().iter_current_update_messages()
	assert events.len == 1
	ev := events[0]
	if ev is window.WindowResized {
		assert ev == expected
	} else {
		assert false
	}
}

fn test_react_to_resize_with_changed_size() {
	check_resize(1280, 720, 1920, 1080)
}

fn test_react_to_resize_with_same_size() {
	check_resize(1280, 720, 1280, 720)
}
