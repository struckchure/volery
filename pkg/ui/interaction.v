module ui

import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.window

// Pointer interaction states for UI nodes: Bevy 0.20's `Hovered`
// (`bevy_picking::hover`), `Pressed` and `InteractionDisabled`
// (`bevy_ui::interaction_states`). A minimal hit test over the UI stack stands in
// for `bevy_picking`: the topmost visible node under the primary window's cursor
// is hit, and it blocks the nodes below it.

// Hovered is true while the cursor is over the node or one of its descendants
// (Bevy's `Hovered`). Add it to the nodes whose hover state you need.
pub struct Hovered {
pub mut:
	hovered bool
}

// Pressed marks a node held down by the primary mouse button (Bevy's `Pressed`).
// The press goes to the nearest node with `Hovered` at or above the hit node and
// ends when the button is released.
pub struct Pressed {}

// InteractionDisabled stops a node from being pressed (Bevy's
// `InteractionDisabled`).
pub struct InteractionDisabled {}

// UiHitTestSystem updates `Hovered` and `Pressed` from the cursor and the primary
// mouse button, in `PreUpdate` after input (on last frame's layout, as Bevy's
// picking does).
pub struct UiHitTestSystem {
mut:
	world ecs.WorldAccess
}

// ui_hit_test returns the topmost visible node of `stack` (back to front) whose
// border box contains `point` (physical pixels) and is not clipped there.
pub fn ui_hit_test(w &ecs.World, stack []ecs.Entity, point math.Vec2) ?ecs.Entity {
	computed_id := w.component_id[ComputedNode]()?
	global_id := w.component_id[UiGlobalTransform]()?
	clip_id := w.component_id[CalculatedClip]()
	vis_id := w.component_id[camera.InheritedVisibility]()
	for i := stack.len - 1; i >= 0; i-- {
		e := stack[i]
		cp := w.get_by_id(e, computed_id) or { continue }
		gp := w.get_by_id(e, global_id) or { continue }
		node := unsafe { &ComputedNode(cp) }
		if node.is_empty() {
			continue
		}
		if vid := vis_id {
			if vp := w.get_by_id(e, vid) {
				if !unsafe { &camera.InheritedVisibility(vp) }.visible {
					continue
				}
			}
		}
		inverse := unsafe { &UiGlobalTransform(gp) }.try_inverse() or { continue }
		local := inverse.transform_point2(point)
		if !node.border_box().contains(local) {
			continue
		}
		if cid := clip_id {
			if p := w.get_by_id(e, cid) {
				if !unsafe { &CalculatedClip(p) }.contains_point(point) {
					continue
				}
			}
		}
		return e
	}
	return none
}

fn primary_cursor(w &ecs.World) ?math.Vec2 {
	pid := w.component_id[window.PrimaryWindow]()?
	wid := w.component_id[window.Window]()?
	for e in w.entities_with_id(pid) {
		if p := w.get_by_id(e, wid) {
			return unsafe { &window.Window(p) }.physical_cursor_position()
		}
	}
	return none
}

fn (mut s UiHitTestSystem) run() ! {
	mut w := s.world.get_mut()
	hovered_id := w.register_component[Hovered]()
	pressed_id := w.register_component[Pressed]()
	disabled_id := w.register_component[InteractionDisabled]()
	stack := if st := w.get_resource[UiStack]() { st.uinodes.clone() } else { []ecs.Entity{} }
	mut hit := ?ecs.Entity(none)
	if cursor := primary_cursor(w) {
		hit = ui_hit_test(w, stack, cursor)
	}
	// The hit node and its ancestors are hovered
	mut over := map[u64]bool{}
	mut target := ?ecs.Entity(none)
	if h := hit {
		mut cur := ?ecs.Entity(h)
		for {
			e := cur or { break }
			over[e.to_bits()] = true
			if target == none && has(w, e, hovered_id) {
				target = e
			}
			cur = w.parent(e)
		}
	}
	for e in w.entities_with_id(hovered_id) {
		now := e.to_bits() in over
		if p := w.get_by_id(e, hovered_id) {
			if unsafe { &Hovered(p) }.hovered != now {
				mut m := w.get_mut[Hovered](e) or { continue }
				m.get_mut().hovered = now
			}
		}
	}
	buttons := w.get_resource[input.ButtonInput[input.MouseButton]]() or { return }
	just_pressed := buttons.just_pressed(.left)
	held := buttons.pressed(.left)
	if just_pressed {
		if t := target {
			if !has(w, t, disabled_id) && !has(w, t, pressed_id) {
				w.insert(t, Pressed{})!
			}
		}
	}
	if !held {
		for e in w.entities_with_id(pressed_id) {
			w.remove[Pressed](e)!
		}
	}
}
