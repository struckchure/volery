module ui

import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.transform

// Ghost nodes and UI hierarchy traversal, ported from Bevy 0.20
// `bevy_ui/src/experimental/ghost_hierarchy.rs` (`UiChildren`, `UiRootNodes`).

// GhostNode is an entity in the UI hierarchy without a layout node of its own: its
// children are laid out as children of its nearest non-ghost ancestor.
pub struct GhostNode {}

// required returns the components a ghost node requires.
pub fn (g GhostNode) required() []ecs.Required {
	return [ecs.require(camera.Visibility.inherited), ecs.require(transform.Transform{}),
		ecs.require(ComputedUiTargetCamera{})]
}

// UiIds caches the component ids the UI systems use. Helpers work through ids:
// generic world calls made from helpers resolved the wrong component on the
// pinned V (see transform/propagate.v).
struct UiIds {
	node  ecs.ComponentId
	ghost ecs.ComponentId
	fixed ecs.ComponentId
}

fn ui_ids(mut w ecs.World) UiIds {
	return UiIds{
		node:  w.register_component[Node]()
		ghost: w.register_component[GhostNode]()
		fixed: w.register_component[FixedNode]()
	}
}

@[inline]
fn has(w &ecs.World, e ecs.Entity, id ecs.ComponentId) bool {
	if _ := w.get_by_id(e, id) {
		return true
	}
	return false
}

// ui_children returns the UI children of `e`: its child nodes, with ghost
// children replaced by their own UI children (depth first, in order).
fn ui_children(w &ecs.World, ids UiIds, e ecs.Entity) []ecs.Entity {
	mut out := []ecs.Entity{}
	if !has(w, e, ids.node) && !has(w, e, ids.ghost) {
		return out
	}
	collect_ui_children(w, ids, e, mut out)
	return out
}

fn collect_ui_children(w &ecs.World, ids UiIds, e ecs.Entity, mut out []ecs.Entity) {
	for c in w.children(e) {
		if has(w, c, ids.ghost) {
			collect_ui_children(w, ids, c, mut out)
		} else if has(w, c, ids.node) {
			out << c
		}
	}
}

// ui_stack_children returns the children of `e` that take part in the UI
// stack: its child nodes and its children with a `ComputedStackIndex` but no
// `Node` (such as a scrollbar thumb), with ghost children replaced by their
// own (depth first, in order). Bevy's `UiChildren::iter_ui_children` returns
// every child of a node, and `ui_stack_system` keeps those with a
// `ComputedStackIndex`.
fn ui_stack_children(w &ecs.World, ids UiIds, si_id ecs.ComponentId, e ecs.Entity) []ecs.Entity {
	mut out := []ecs.Entity{}
	if !has(w, e, ids.node) && !has(w, e, ids.ghost) {
		return out
	}
	collect_ui_stack_children(w, ids, si_id, e, mut out)
	return out
}

fn collect_ui_stack_children(w &ecs.World, ids UiIds, si_id ecs.ComponentId, e ecs.Entity, mut out []ecs.Entity) {
	for c in w.children(e) {
		if has(w, c, ids.ghost) {
			collect_ui_stack_children(w, ids, si_id, c, mut out)
		} else if has(w, c, ids.node) || has(w, c, si_id) {
			out << c
		}
	}
}

// ui_parent returns the nearest non-ghost ancestor of `e`.
fn ui_parent(w &ecs.World, ids UiIds, e ecs.Entity) ?ecs.Entity {
	for a in w.ancestors(e) {
		if !has(w, a, ids.ghost) {
			return a
		}
	}
	return none
}

// ui_root_nodes returns the nodes without a parent, and the UI children of root
// ghost nodes, in entity order.
fn ui_root_nodes(w &ecs.World, ids UiIds) []ecs.Entity {
	mut out := []ecs.Entity{}
	for e in w.entities_with_id(ids.node) {
		if _ := w.parent(e) {
			continue
		}
		out << e
	}
	for g in w.entities_with_id(ids.ghost) {
		if _ := w.parent(g) {
			continue
		}
		out << ui_children(w, ids, g)
	}
	return out
}
