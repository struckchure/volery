module ui

import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.ui.layout

// The UI layout tree, ported from Bevy 0.20 `bevy_ui/src/layout/ui_surface.rs`.

// LayoutNode is a UI entity's layout node, plus the implicit viewport node when the
// entity is a UI root.
pub struct LayoutNode {
pub mut:
	id           layout.NodeId
	viewport_id  layout.NodeId
	has_viewport bool
}

// is_root reports a UI root node.
pub fn (n LayoutNode) is_root() bool {
	return n.has_viewport
}

// UiSurface maps UI entities to layout nodes (Bevy's `UiSurface` resource).
pub struct UiSurface {
pub mut:
	root_entity_to_viewport_node map[u64]layout.NodeId
	entity_to_taffy              map[u64]LayoutNode
	taffy                        layout.TaffyTree[NodeMeasure]
}

// upsert_node creates or updates the layout node of `entity`; a new measure
// replaces the node's context.
pub fn (mut s UiSurface) upsert_node(c &LayoutContext, entity ecs.Entity, node &Node, new_measure ?NodeMeasure) {
	key := entity.to_bits()
	style := from_node(node, c)
	if key in s.entity_to_taffy {
		n := s.entity_to_taffy[key]
		if m := new_measure {
			s.taffy.set_node_context(n.id, m) or {}
		}
		s.taffy.set_style(n.id, style) or {}
		return
	}
	id := if m := new_measure {
		s.taffy.new_leaf_with_context(style, m)
	} else {
		s.taffy.new_leaf(style)
	}
	s.entity_to_taffy[key] = LayoutNode{
		id: id
	}
}

// update_children sets the layout children of `entity` (detaching viewport nodes of
// children that stop being roots).
pub fn (mut s UiSurface) update_children(entity ecs.Entity, children []ecs.Entity) {
	mut ids := []layout.NodeId{cap: children.len}
	for child in children {
		ck := child.to_bits()
		if ck in s.entity_to_taffy {
			mut n := s.entity_to_taffy[ck]
			ids << n.id
			if n.has_viewport {
				s.taffy.remove_node(n.viewport_id) or {}
				n.has_viewport = false
				s.entity_to_taffy[ck] = n
			}
			s.root_entity_to_viewport_node.delete(ck)
		}
	}
	n := s.entity_to_taffy[entity.to_bits()] or { return }
	current := s.taffy.children(n.id) or { []layout.NodeId{} }
	if current != ids {
		s.taffy.set_children(n.id, ids) or {}
	}
}

// try_remove_children detaches all layout children of `entity`.
pub fn (mut s UiSurface) try_remove_children(entity ecs.Entity) {
	if n := s.entity_to_taffy[entity.to_bits()] {
		s.taffy.set_children(n.id, []) or {}
	}
}

// try_remove_node_context removes the measure of `entity`.
pub fn (mut s UiSurface) try_remove_node_context(entity ecs.Entity) {
	if n := s.entity_to_taffy[entity.to_bits()] {
		s.taffy.set_node_context(n.id, none) or {}
	}
}

// get_or_insert_taffy_viewport_node returns the implicit viewport (a 100% × 100%
// grid) that parents a UI root.
pub fn (mut s UiSurface) get_or_insert_taffy_viewport_node(root ecs.Entity) layout.NodeId {
	key := root.to_bits()
	if key in s.root_entity_to_viewport_node {
		return s.root_entity_to_viewport_node[key]
	}
	mut n := s.entity_to_taffy[key] or { return layout.NodeId(0) }
	if parent := s.taffy.parent(n.id) {
		s.taffy.remove_child(parent, n.id) or {}
	}
	implicit_root := s.taffy.new_leaf(layout.Style{
		display:       .grid
		size:          layout.DimensionSize{layout.percent(1), layout.percent(1)}
		align_items:   layout.AlignItems{.start, .unsafe}
		justify_items: layout.AlignItems{.start, .unsafe}
	})
	s.taffy.add_child(implicit_root, n.id) or {}
	n.viewport_id = implicit_root
	n.has_viewport = true
	s.entity_to_taffy[key] = n
	s.root_entity_to_viewport_node[key] = implicit_root
	return implicit_root
}

// compute_layout lays out the UI tree of `root` in a target of `resolution` physical
// pixels.
pub fn (mut s UiSurface) compute_layout(root ecs.Entity, resolution math.UVec2) {
	viewport := s.get_or_insert_taffy_viewport_node(root)
	avail := layout.AvailableSize{layout.definite(f32(resolution.x)), layout.definite(f32(resolution.y))}
	s.taffy.compute_layout_with_context(viewport, avail, fn (inputs layout.LayoutInput, _ layout.NodeId, ctx ?&NodeMeasure, style &layout.Style) layout.LayoutOutput {
		// The context goes to a plain function: a capturing closure here
		// would be made for every measured leaf on every layout.
		measure := ctx or { unsafe { &NodeMeasure(nil) } }
		return layout.compute_leaf_layout_with[&NodeMeasure](inputs, style, measure, measure_leaf)
	}) or {}
}

// measure_leaf measures a leaf with its `NodeMeasure`; nil: no content.
fn measure_leaf(c &NodeMeasure, known layout.Size, available layout.AvailableSize) layout.Size {
	if c == unsafe { nil } {
		return layout.size_zero
	}
	size := c.measure(MeasureArgs{
		known_width:      if layout.is_some(known.width) { known.width } else { none }
		known_height:     if layout.is_some(known.height) { known.height } else { none }
		available_width:  available.width
		available_height: available.height
	})
	return layout.Size{size.x, size.y}
}

// remove_entities removes the layout nodes of `entities`.
pub fn (mut s UiSurface) remove_entities(entities []ecs.Entity) {
	for e in entities {
		key := e.to_bits()
		if n := s.entity_to_taffy[key] {
			s.entity_to_taffy.delete(key)
			if parent := s.taffy.parent(n.id) {
				s.taffy.remove_child(parent, n.id) or {}
			}
			s.taffy.remove_node(n.id) or {}
			if n.has_viewport {
				s.taffy.remove_node(n.viewport_id) or {}
			}
		}
		s.root_entity_to_viewport_node.delete(key)
	}
}

// get_layout returns the layout of `entity` (rounded or not) and its unrounded size.
pub fn (mut s UiSurface) get_layout(entity ecs.Entity, use_rounding bool) !(layout.Layout, math.Vec2) {
	n := s.entity_to_taffy[entity.to_bits()] or {
		return error('ui: there is no layout node associated with entity ${entity}')
	}
	if use_rounding {
		s.taffy.enable_rounding()
	} else {
		s.taffy.disable_rounding()
	}
	l := s.taffy.layout(n.id)!
	unrounded := s.taffy.unrounded_layout(n.id)!
	s.taffy.enable_rounding()
	return l, math.vec2(unrounded.size.width, unrounded.size.height)
}

// child_count is the number of layout children of `entity`.
pub fn (s &UiSurface) child_count(entity ecs.Entity) !int {
	n := s.entity_to_taffy[entity.to_bits()] or {
		return error('ui: there is no layout node associated with entity ${entity}')
	}
	return s.taffy.child_count(n.id)
}

// total_count is the number of layout nodes (viewport nodes included).
pub fn (s &UiSurface) total_count() int {
	return s.taffy.total_node_count()
}

// root_count is the number of UI roots.
pub fn (s &UiSurface) root_count() int {
	return s.root_entity_to_viewport_node.len
}

// count is the number of UI entities with layout nodes.
pub fn (s &UiSurface) count() int {
	return s.entity_to_taffy.len
}

// is_node reports whether `entity` has a layout node.
pub fn (s &UiSurface) is_node(entity ecs.Entity) bool {
	return entity.to_bits() in s.entity_to_taffy
}

// is_root reports whether `entity` is a UI root.
pub fn (s &UiSurface) is_root(entity ecs.Entity) bool {
	return entity.to_bits() in s.root_entity_to_viewport_node
}

// get returns the layout node of `entity`.
pub fn (s &UiSurface) get(entity ecs.Entity) ?LayoutNode {
	return s.entity_to_taffy[entity.to_bits()] or { return none }
}

// get_style returns the layout style of `entity`.
pub fn (s &UiSurface) get_style(entity ecs.Entity) !layout.Style {
	n := s.entity_to_taffy[entity.to_bits()] or {
		return error('ui: there is no layout node associated with entity ${entity}')
	}
	return s.taffy.style(n.id)
}

// parent returns the layout parent of `entity`'s node.
pub fn (s &UiSurface) parent(entity ecs.Entity) ?layout.NodeId {
	n := s.entity_to_taffy[entity.to_bits()] or { return none }
	return s.taffy.parent(n.id)
}
