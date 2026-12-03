module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui

// The headless scroll area, ported from Bevy 0.20
// `bevy_ui_widgets/src/scrollarea.rs`: the mouse wheel scrolls a `ScrollArea`
// along its `overflow: scroll` axes, and `ScrollIntoView` scrolls the nearest
// enclosing area by the least amount that shows the target.

// ScrollArea marks a node scrolled by the wheel (Bevy's `ScrollArea`). It
// requires `ui.ScrollPosition`.
pub struct ScrollArea {}

// required returns the components a scroll area requires.
pub fn (s ScrollArea) required() []ecs.Required {
	return [ecs.require(ui.ScrollPosition{})]
}

// ScrollAreaPlugin adds the scroll area observers (Bevy's `ScrollAreaPlugin`).
pub struct ScrollAreaPlugin {}

// build adds the observers.
pub fn (p ScrollAreaPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(ScrollAreaOnScroll{}))
	a.add_observer(ecs.observer(OnScrollIntoView{}))
}

struct ScrollAreaItem {
	node     &ui.Node
	computed &ui.ComputedNode
	_        ecs.With[ScrollArea]
mut:
	pos &ui.ScrollPosition
}

struct ScrollAreaOnScroll {
mut:
	ev     ecs.On[picking.PointerScroll]
	q_area ecs.Query[ScrollAreaItem]
}

// run scrolls the area by the wheel, in pixels (Bevy's
// `scrollarea_on_scroll`).
fn (mut o ScrollAreaOnScroll) run() ! {
	mut s := o.q_area.get_mut(o.ev.entity()) or { return }
	o.ev.propagate(false)
	n := s.computed
	visible := n.size.mul_scalar(n.inverse_scale_factor)
	content := n.content_size.mul_scalar(n.inverse_scale_factor)
	delta := o.ev.event().to_pixels(picking.scroll_pixels_per_line)
	max_range := (content - visible).max(math.vec2(0, 0))
	if s.node.overflow.x == .scroll {
		s.pos.offset.x = clamp_f32(s.pos.offset.x - delta.x, 0, max_range.x)
	}
	if s.node.overflow.y == .scroll {
		s.pos.offset.y = clamp_f32(s.pos.offset.y - delta.y, 0, max_range.y)
	}
}

struct NodeGeometry {
	node      &ui.Node
	transform &ui.UiGlobalTransform
	computed  &ui.ComputedNode
}

struct ScrollAreaPos {
	_ ecs.With[ScrollArea]
mut:
	pos &ui.ScrollPosition
}

struct OnScrollIntoView {
mut:
	ev        ecs.On[ScrollIntoView]
	q_node    ecs.Query[NodeGeometry]
	q_parents ecs.Query[ParentItem]
	q_area    ecs.Query[ScrollAreaPos]
}

// top_left_and_size returns a node's top-left corner and size, in logical
// pixels.
fn top_left_and_size(g &NodeGeometry) (math.Vec2, math.Vec2) {
	inv := g.computed.inverse_scale_factor
	size := g.computed.size.mul_scalar(inv)
	return g.transform.affine.translation.mul_scalar(inv) - size.mul_scalar(0.5), size
}

fn enclosing_scroll_area(mut q_parents ecs.Query[ParentItem], mut q_area ecs.Query[ScrollAreaPos], e ecs.Entity) ?ecs.Entity {
	for ancestor in ancestors_of(mut q_parents, e) {
		if q_area.contains(ancestor) {
			return ancestor
		}
	}
	return none
}

// run scrolls the nearest enclosing scroll area so the target is fully
// visible (Bevy's `on_scroll_into_view`).
fn (mut o OnScrollIntoView) run() ! {
	e := o.ev.entity()
	target := o.q_node.get(e) or { return }
	o.ev.propagate(false)
	target_pos, target_size := top_left_and_size(&target)
	area_id := enclosing_scroll_area(mut o.q_parents, mut o.q_area, e) or { return }
	area := o.q_node.get(area_id) or { return }
	area_pos, area_size := top_left_and_size(&area)
	mut s := o.q_area.get_mut(area_id) or { return }
	top_left := target_pos - area_pos + s.pos.offset
	bottom_right := top_left + target_size
	content := area.computed.content_size.mul_scalar(area.computed.inverse_scale_factor)
	max_range := (content - area_size).max(math.vec2(0, 0))
	if area.node.overflow.x == .scroll {
		if top_left.x < s.pos.offset.x {
			s.pos.offset.x = clamp_f32(top_left.x, 0, max_range.x)
		} else if bottom_right.x > s.pos.offset.x + area_size.x {
			s.pos.offset.x = clamp_f32(bottom_right.x - area_size.x, 0, max_range.x)
		}
	}
	if area.node.overflow.y == .scroll {
		if top_left.y < s.pos.offset.y {
			s.pos.offset.y = clamp_f32(top_left.y, 0, max_range.y)
		} else if bottom_right.y > s.pos.offset.y + area_size.y {
			s.pos.offset.y = clamp_f32(bottom_right.y - area_size.y, 0, max_range.y)
		}
	}
}
