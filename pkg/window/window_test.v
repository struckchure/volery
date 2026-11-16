module window

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math

// Bevy's `window.rs` tests.

fn test_cursor_position_within_window_bounds() {
	mut w := Window{
		resolution: WindowResolution.new(800, 600)
	}
	w.set_physical_cursor_position(math.dvec2(0, 300))
	assert w.physical_cursor_position() or { panic('none') } == math.vec2(0, 300)
	w.set_physical_cursor_position(math.dvec2(400, 0))
	assert w.physical_cursor_position() or { panic('none') } == math.vec2(400, 0)
	w.set_physical_cursor_position(math.dvec2(799.999, 300))
	assert w.physical_cursor_position() or { panic('none') } == math.vec2(799.999, 300)
	w.set_physical_cursor_position(math.dvec2(400, 599.999))
	assert w.physical_cursor_position() or { panic('none') } == math.vec2(400, 599.999)
}

fn test_cursor_position_not_within_window_bounds() {
	mut w := Window{
		resolution: WindowResolution.new(800, 600)
	}
	for p in [math.dvec2(-0.001, 300), math.dvec2(400, -0.001), math.dvec2(800, 300),
		math.dvec2(400, 600)] {
		w.set_physical_cursor_position(p)
		if _ := w.physical_cursor_position() {
			assert false, '${p}'
		}
	}
}

fn test_resolution_scale_factor() {
	mut r := WindowResolution.new(1600, 1200)
	r.set_scale_factor(2)
	assert r.width() == 800
	r = r.with_scale_factor_override(4)
	assert r.width() == 400
	assert r.base_scale_factor() == 2
	r.set(100, 50)
	assert r.physical_width() == 400
}

struct WindowEntity {
	e ecs.Entity
	w &Window
}

fn test_plugin_spawns_primary_window_with_cursor_options() {
	mut a := app.App.new()
	a.add_plugins(WindowPlugin{})
	mut w := a.world_mut()
	mut q := w.query[WindowEntity]()
	items := q.iter(w).collect()
	assert items.len == 1
	e := items[0].e
	if _ := w.get[PrimaryWindow](e) {
	} else {
		assert false
	}
	if _ := w.get[CursorOptions](e) {
	} else {
		assert false
	}
}

fn test_close_when_requested_then_exit() {
	mut a := app.App.new()
	a.add_plugins(WindowPlugin{})
	mut w := a.world_mut()
	mut q := w.query[WindowEntity]()
	e := q.iter(w).collect()[0].e
	a.update()
	assert a.should_exit() == none
	w = a.world_mut()
	w.write_message(WindowCloseRequested{e})
	a.update()
	w = a.world_mut()
	if _ := w.get[ClosingWindow](e) {
	} else {
		assert false
	}
	a.update()
	w = a.world_mut()
	assert !w.contains(e)
	exit := a.should_exit() or { panic('no exit') }
	assert exit.is_success()
}
