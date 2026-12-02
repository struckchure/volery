module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.ui

// Popover placement, ported from Bevy 0.20 `bevy_ui_widgets/src/popover.rs`:
// after layout, a `Popover` node is moved next to its parent, at the first of
// its `positions` that is least clipped by the window, by setting its
// `ui.UiTransform` translation (absolutely positioned) and shifting its and its
// descendants' `ui.UiGlobalTransform` for this frame.

// PopoverSide is the side of the parent a popover goes on (Bevy's
// `PopoverSide`).
pub enum PopoverSide {
	top
	bottom
	left
	right
}

// mirror returns the opposite side.
pub fn (s PopoverSide) mirror() PopoverSide {
	return match s {
		.top { .bottom }
		.bottom { .top }
		.left { .right }
		.right { .left }
	}
}

// PopoverAlign aligns the popover with the parent's start, centre or end
// along the side (Bevy's `PopoverAlign`).
pub enum PopoverAlign {
	start
	center
	end
}

// PopoverPlacement is one candidate position: side, alignment and gap (Bevy's
// `PopoverPlacement`). The side defaults to `.bottom`, as Bevy's.
pub struct PopoverPlacement {
pub mut:
	side  PopoverSide = .bottom
	align PopoverAlign
	gap   f32
}

// Popover places its node next to its parent (Bevy's `Popover`); the
// candidates are tried in order and the least clipped wins. `window_margin`
// keeps it that far from the window's edges.
pub struct Popover {
pub mut:
	positions     []PopoverPlacement
	window_margin f32
}

// PopoverPlugin adds `PositionPopover` after layout (Bevy's `PopoverPlugin`).
pub struct PopoverPlugin {}

// build schedules the system.
pub fn (p PopoverPlugin) build(mut a app.App) {
	a.add_systems(app.post_update, ecs.system(PositionPopover{}).in_set(ecs.set(ui.UiSystems.layout))
		.after(ecs.system_set[ui.UiLayoutSystem]()).before(ecs.system_set[UpdateScrollbarThumb]()))
}

struct PopoverItem {
	entity   ecs.Entity
	computed &ui.ComputedNode
	target   &ui.ComputedUiRenderTargetInfo
	popover  &Popover
	child_of &ecs.ChildOf
mut:
	node      ecs.Mut[ui.Node]
	transform ecs.Mut[ui.UiTransform]
	global_tf ecs.Mut[ui.UiGlobalTransform]
}

struct OtherNodeTransform {
	computed ?&ui.ComputedNode
	_        ecs.Without[Popover]
mut:
	global_tf ecs.Mut[ui.UiGlobalTransform]
}

// PositionPopover places each popover (Bevy's `position_popover`).
pub struct PositionPopover {
mut:
	q_popover ecs.Query[PopoverItem]
	q_other   ecs.Query[OtherNodeTransform]
	q_kids    ecs.Query[ChildrenItem]
}

fn scale_rect(r math.Rect, f f32) math.Rect {
	return math.Rect{r.min.mul_scalar(f), r.max.mul_scalar(f)}
}

// popover_rect is the popover's rect at `pos` next to `parent`.
fn popover_rect(pos PopoverPlacement, parent math.Rect, size math.Vec2) math.Rect {
	mut r := math.Rect{}
	match pos.side {
		.top {
			r.max.y = parent.min.y - pos.gap
			r.min.y = r.max.y - size.y
		}
		.bottom {
			r.min.y = parent.max.y + pos.gap
			r.max.y = r.min.y + size.y
		}
		.left {
			r.max.x = parent.min.x - pos.gap
			r.min.x = r.max.x - size.x
		}
		.right {
			r.min.x = parent.max.x + pos.gap
			r.max.x = r.min.x + size.x
		}
	}
	vertical_side := pos.side == .top || pos.side == .bottom
	match pos.align {
		.start {
			if vertical_side {
				r.min.x = parent.min.x
				r.max.x = r.min.x + size.x
			} else {
				r.min.y = parent.min.y
				r.max.y = r.min.y + size.y
			}
		}
		.end {
			if vertical_side {
				r.max.x = parent.max.x
				r.min.x = r.max.x - size.x
			} else {
				r.max.y = parent.max.y
				r.min.y = r.max.y - size.y
			}
		}
		.center {
			if vertical_side {
				r.min.x = parent.min.x + (parent.width() - size.x) * 0.5
				r.max.x = r.min.x + size.x
			} else {
				r.min.y = parent.min.y + (parent.height() - size.y) * 0.5
				r.max.y = r.min.y + size.y
			}
		}
	}
	return r
}

fn (mut s PositionPopover) run() ! {
	for mut p in s.q_popover.iter_mut() {
		target := p.target
		window_rect := math.Rect{math.vec2(0, 0), target.logical_size()}.inflate(-p.popover.window_margin)
		parent := s.q_other.get(p.child_of.parent) or { continue }
		parent_node := parent.computed or { continue }
		parent_tf := parent.global_tf.get()
		parent_size := parent_node.size - parent_node.border.min_inset - parent_node.border.max_inset
		parent_rect := scale_rect(math.rect_from_center_size(parent_tf.affine.translation,
			parent_size), parent_node.inverse_scale_factor)
		parent_matrix := parent_tf.affine.matrix2
		mut best_occluded := max_f32_value
		mut best_rect := math.Rect{}
		size := p.computed.size.mul_scalar(p.computed.inverse_scale_factor)
		for position in p.popover.positions {
			rect := popover_rect(position, parent_rect, size)
			occlusion := rect.area() - rect.intersect(window_rect).area()
			if occlusion < best_occluded {
				best_occluded = occlusion
				best_rect = rect
			}
		}
		if best_occluded >= max_f32_value {
			continue
		}
		best_center := (best_rect.min + best_rect.max).mul_scalar(0.5)
		current_center := p.global_tf.get().affine.translation.mul_scalar(p.computed.inverse_scale_factor)
		scale := target.scale_factor
		physical := (best_center - current_center).mul_scalar(scale)
		if parent_matrix.determinant() == 0 {
			continue
		}
		target_size := math.vec2(f32(target.physical_size.x), f32(target.physical_size.y))
		resolved := p.transform.get().translation.resolve(scale, p.computed.size, target_size,
			p.computed.em_size, p.computed.rem_size)
		logical := (resolved + parent_matrix.inverse().mul_vec2(physical)).div_scalar(scale)
		ui_translation := ui.Val2{ui.px(logical.x), ui.px(logical.y)}
		if p.transform.get().translation != ui_translation {
			mut tr := p.transform.get_mut()
			tr.translation = ui_translation
		}
		if p.node.get().position_type != .absolute {
			mut n := p.node.get_mut()
			n.position_type = .absolute
		}
		if physical != math.vec2(0, 0) {
			mut g := p.global_tf.get_mut()
			g.affine.translation = g.affine.translation + physical
			kids := s.q_kids.get(p.entity) or { continue }
			for child in kids.children.entities {
				s.translate_recursive(child, physical)
			}
		}
	}
}

// translate_recursive shifts a popover descendant's global transform (Bevy's
// `translate_ui_children_recursive`).
fn (mut s PositionPopover) translate_recursive(e ecs.Entity, translation math.Vec2) {
	mut o := s.q_other.get_mut(e) or { return }
	mut g := o.global_tf.get_mut()
	g.affine = g.affine * math.affine2_from_translation(translation)
	kids := s.q_kids.get(e) or { return }
	for child in kids.children.entities {
		s.translate_recursive(child, translation)
	}
}

const max_f32_value = f32(3.40282347e+38)
