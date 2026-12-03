module ui

import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.math.ops

// Automatic directional navigation between UI nodes, ported from Bevy 0.20
// `bevy_ui/src/auto_directional_navigation.rs`: when the navigation map has no
// neighbour in a direction, the best node by on-screen geometry is chosen among
// the nodes with `AutoDirectionalNavigation` on the same camera.

// AutoDirectionalNavigation makes a node a candidate for automatic directional
// navigation (Bevy's `AutoDirectionalNavigation`).
pub struct AutoDirectionalNavigation {
pub:
	respect_tab_order bool
}

// auto_directional_navigate moves the focus in `direction`: the map's
// neighbour if set, else the best `AutoDirectionalNavigation` node on the
// focused node's camera (Bevy's `AutoDirectionalNavigator::navigate`).
pub fn auto_directional_navigate(mut w ecs.World, direction math.CompassOctant) !ecs.Entity {
	nav_map := w.get_resource[input_focus.DirectionalNavigationMap]() or {
		&input_focus.DirectionalNavigationMap{}
	}
	config := w.get_resource[input_focus.AutoNavigationConfig]() or {
		&input_focus.AutoNavigationConfig{}
	}
	mut focus_r := w.resource_mut[input_focus.InputFocus]()
	// A typed pointer: the pinned compiler loses the type of a generic
	// resource's method chain across modules.
	mut focus := unsafe { &input_focus.InputFocus(focus_r.get_mut()) }
	current := focus.get() or {
		return input_focus.DirectionalNavigationError{
			kind: .no_focus
		}
	}
	return input_focus.directional_navigate(mut focus, nav_map, direction) or {
		if err is input_focus.DirectionalNavigationError && err.kind == .no_neighbor_in_direction {
			cam, origin := focusable_area(w, current) or { return err }
			best := input_focus.find_best_candidate(origin, direction, navigable_nodes(w, cam),
				config) or { return err }
			focus.set(best, .navigated)
			return best
		}
		return err
	}
}

fn focusable_area(w &ecs.World, e ecs.Entity) ?(ecs.Entity, input_focus.FocusableArea) {
	if w.get[AutoDirectionalNavigation](e) == none {
		return none
	}
	tc := w.get[ComputedUiTargetCamera](e)?
	cam := tc.camera?
	node := w.get[ComputedNode](e)?
	tf := w.get[UiGlobalTransform](e)?
	return cam, node_area(e, node, tf)
}

fn node_area(e ecs.Entity, node &ComputedNode, tf &UiGlobalTransform) input_focus.FocusableArea {
	scale, rotation, translation := tf.affine.to_scale_angle_translation()
	inv := node.inverse_scale_factor
	scaled := math.vec2(node.size.x * inv * scale.x, node.size.y * inv * scale.y)
	return input_focus.FocusableArea{
		entity:   e
		position: translation.mul_scalar(inv)
		size:     rotated_bounds(scaled, rotation)
	}
}

fn navigable_nodes(w &ecs.World, cam ecs.Entity) []input_focus.FocusableArea {
	cid := w.component_id[AutoDirectionalNavigation]() or { return [] }
	mut out := []input_focus.FocusableArea{}
	for e in w.entities_with_id(cid) {
		node := w.get[ComputedNode](e) or { continue }
		tf := w.get[UiGlobalTransform](e) or { continue }
		vis := w.get[camera.InheritedVisibility](e) or { continue }
		tc := w.get[ComputedUiTargetCamera](e) or { continue }
		if node.is_empty() || !vis.get() {
			continue
		}
		if c := tc.camera {
			if c == cam {
				out << node_area(e, node, tf)
			}
		}
	}
	return out
}

fn rotated_bounds(size math.Vec2, rotation f32) math.Vec2 {
	if rotation == 0 {
		return size
	}
	c := f32_abs(ops.cos(rotation))
	s := f32_abs(ops.sin(rotation))
	return math.vec2(size.x * c + size.y * s, size.x * s + size.y * c)
}
