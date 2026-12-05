module picking_debug

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.math
import volery.pkg.picking

fn test_display() {
	d := PointerDebug{
		location: picking.Location{
			position: math.vec2(12.345, 6)
		}
		press:    picking.PointerPressState{
			primary: true
		}
		hits:     [
			NamedHit{'b', picking.HitData{
				depth: 2
			}},
			NamedHit{'a', picking.HitData{
				depth:    1.5
				position: math.vec3(1, 2, 3)
				normal:   math.vec3(0, 1, 0)
			}},
		]
	}
	assert d.str() == 'Location: [12.35, 6.00]\nPressed: [X] [ ] [ ]\nEntity: a, Position: [1.00, 2.00, 3.00], Normal: [0.00, 1.00, 0.00], Depth: 1.50\nEntity: b, Depth: 2.00'
	assert DebugPickingMode.noisy.is_enabled() && !DebugPickingMode.disabled.is_enabled()
}

struct OverlayOfRow {
	of  &PointerDebugOverlayOf
	vis ?&camera.Visibility
}

fn test_overlays_follow_the_mode() {
	mut a := app.App.new()
	a.add_plugins(picking.DefaultPickingPlugins{})
	a.add_plugins(DebugPickingPlugin{})
	mut w := a.world_mut()
	pointer := w.spawn(picking.PointerId{})
	a.update()
	// Disabled by default: no overlay is made.
	mut q := w.query[OverlayOfRow]()
	assert q.count(w) == 0
	w.insert_resource(DebugPickingMode.normal)
	a.update()
	a.update()
	// The picking plugin's own mouse pointer gets one too.
	mut found := 0
	for r in q.iter(w) {
		if r.of.pointer != pointer {
			continue
		}
		// Without a location nothing is drawn yet, so no `Node` (and no
		// `Visibility`) is on the overlay.
		assert r.vis == none
		found++
	}
	assert found == 1
	assert w.get[PointerDebug](pointer) != none
	w.insert_resource(DebugPickingMode.disabled)
	a.update()
	for r in q.iter(w) {
		if v := r.vis {
			assert *v == .hidden
		}
	}
	// The overlay goes with its pointer.
	before := q.count(w)
	w.despawn(pointer)
	w.flush_commands()
	assert q.count(w) == before - 1
}
