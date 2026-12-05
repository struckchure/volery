module diagnostics_overlay

import time
import volery.pkg.app
import volery.pkg.diagnostic
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.time as vtime
import volery.pkg.ui

fn overlay_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(app.FrameCountPlugin{})
	a.add_plugins(vtime.TimePlugin{})
	a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 10}))
	a.add_plugins(ui.UiPlugin{})
	a.add_plugins(diagnostic.FrameTimeDiagnosticsPlugin{})
	a.add_plugins(DiagnosticsOverlayPlugin{})
	return a
}

struct TextRow {
	t      &ui.Text
	parent &ecs.ChildOf
}

struct HeaderOf {
	e      ecs.Entity
	parent &ecs.ChildOf
	_      ecs.With[DiagnosticsOverlayHeader]
}

struct ContentsOf {
	e      ecs.Entity
	node   &ui.Node
	parent &ecs.ChildOf
	_      ecs.With[DiagnosticsOverlayContents]
}

struct OverlayOf {
	node   &ui.Node
	parent &ecs.ChildOf
	_      ecs.With[DiagnosticsOverlay]
}

struct PlaneOf {
	e ecs.Entity
	_ ecs.With[DiagnosticsOverlayPlane]
}

fn texts(mut w ecs.World) []string {
	mut q := w.query[TextRow]()
	mut out := []string{}
	for r in q.iter(w) {
		out << r.t.text
	}
	return out
}

fn test_format_value() {
	mut store := diagnostic.DiagnosticsStore{}
	store.add(diagnostic.Diagnostic.new(diagnostic.frame_time).with_suffix('ms'))
	frame := item(diagnostic.frame_time)
	assert format_value(frame, &store) == 'No samplems'
	assert format_value(item(diagnostic.fps), &store) == 'Missing'
	mut d := store.get_mut(diagnostic.frame_time) or { panic('') }
	d.add_measurement(diagnostic.DiagnosticMeasurement{0, 16.666666})
	assert format_value(frame, &store) == '16.6667ms'
	assert format_value(DiagnosticsOverlayItem{
		path:      diagnostic.frame_time
		precision: 0
	}, &store) == '17ms'
}

fn test_overlay_builds_rebuilds_collapses_and_drags() {
	mut a := overlay_app()
	a.update()
	mut w := a.world_mut()
	overlay := w.spawn(DiagnosticsOverlay.fps())
	// One second of real time triggers a rebuild.
	for _ in 0 .. 12 {
		a.update()
	}
	all := texts(mut w)
	assert 'Fps' in all
	assert 'fps' in all && 'frame_time' in all && 'frame_count' in all
	assert '10.0000' in all // 1 / 0.1 s
	assert '100.0000ms' in all
	// The overlay hangs from the plane, positioned in pixels.
	mut planes := w.query[PlaneOf]()
	plane := planes.single(w) or { panic(err) }
	mut overlays := w.query[OverlayOf]()
	o := overlays.single(w) or { panic(err) }
	assert o.parent.parent == plane.e
	assert o.node.top == ui.px(32)
	// Dragging the header moves the overlay.
	mut headers := w.query[HeaderOf]()
	h := headers.single(w) or { panic(err) }
	w.trigger(picking.PointerDrag{
		entity: h.e
		delta:  math.vec2(5, 7)
	})
	a.update()
	o2 := overlays.single(w) or { panic(err) }
	assert o2.node.top == ui.px(39) && o2.node.left == ui.px(37)
	// A short click on the header collapses the list, a second expands it.
	w.trigger(picking.PointerClick{
		entity:   h.e
		duration: 10 * time.millisecond
	})
	a.update()
	mut contents := w.query[ContentsOf]()
	assert (contents.single(w) or { panic(err) }).node.display == .none
	w.trigger(picking.PointerClick{
		entity:   h.e
		duration: 10 * time.millisecond
	})
	a.update()
	assert (contents.single(w) or { panic(err) }).node.display == .grid
	// Pressing the overlay re-parents it to the plane (to the front).
	w.trigger(picking.PointerPress{
		entity: overlay
	})
	a.update()
	assert (overlays.single(w) or { panic(err) }).parent.parent == plane.e
}
