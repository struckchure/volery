module ui_widgets

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui

// The headless scrollbar, ported from Bevy 0.20
// `bevy_ui_widgets/src/scrollbar.rs`. A scrollbar scrolls its `target` (a
// node with `ui.ScrollPosition`) directly rather than sending events: a press
// on the track pages, a drag of the thumb scrolls. `UpdateScrollbarThumb`
// sizes and places the thumb, which is not a layout node, after layout.

// ControlOrientation is a control's axis (Bevy's `ControlOrientation`);
// fields default to `.vertical`, as Bevy's `Default`.
pub enum ControlOrientation {
	horizontal
	vertical
}

// ScrollIntoView asks the enclosing `ScrollArea` to scroll `entity` into view;
// it bubbles up `ChildOf` (Bevy's `ScrollIntoView`).
@[ecs.Propagate]
pub struct ScrollIntoView {
pub:
	entity ecs.Entity
}

// Scrollbar scrolls `target` along `orientation`; the thumb is at least
// `min_thumb_length` logical pixels long (Bevy's `Scrollbar`).
pub struct Scrollbar {
pub mut:
	target           ecs.Entity
	orientation      ControlOrientation = .vertical
	min_thumb_length f32
}

// Scrollbar.new returns a scrollbar (Bevy's `Scrollbar::new`).
pub fn Scrollbar.new(target ecs.Entity, orientation ControlOrientation, min_thumb_length f32) Scrollbar {
	return Scrollbar{target, orientation, min_thumb_length}
}

// ScrollbarThumb marks the scrollbar's thumb, a direct child of the scrollbar
// sized and placed by `UpdateScrollbarThumb` (Bevy's `ScrollbarThumb`); it
// keeps its own `border_radius` and `border` because it is not a layout node.
pub struct ScrollbarThumb {
pub mut:
	border_radius ui.BorderRadius
	border        ui.UiRect
}

// required returns the components a thumb requires (Bevy's, less
// `FocusPolicy`, which Volery does not have yet; `ui.ComputedStackIndex`
// stands for Bevy's `ComputedNode` requirement).
pub fn (t ScrollbarThumb) required() []ecs.Required {
	return [ecs.require(ScrollbarDragState{}), ecs.require(ui.ComputedNode{}),
		ecs.require(ui.ComputedStackIndex{}), ecs.require(ui.ComputedUiTargetCamera{}),
		ecs.require(ui.ComputedUiRenderTargetInfo{}), ecs.require(ui.UiTransform{}),
		ecs.require(ui.BackgroundColor{}), ecs.require(ui.BorderColor{}),
		ecs.require(camera.Visibility.inherited), ecs.require(ui.ZIndex{})]
}

// ScrollbarDragState is the thumb's drag in progress (Bevy's
// `ScrollbarDragState`).
pub struct ScrollbarDragState {
pub mut:
	dragging bool
mut:
	drag_origin f32
}

// ScrollbarPlugin adds the scrollbar observers and thumb system (Bevy's
// `ScrollbarPlugin`).
pub struct ScrollbarPlugin {}

// build adds the observers and `UpdateScrollbarThumb` after layout.
pub fn (p ScrollbarPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(ScrollbarOnPointerDown{}))
	a.add_observer(ecs.observer(ScrollbarOnDragStart{}))
	a.add_observer(ecs.observer(ScrollbarOnDragEnd{}))
	a.add_observer(ecs.observer(ScrollbarOnDragCancel{}))
	a.add_observer(ecs.observer(ScrollbarOnDrag{}))
	a.add_systems(app.post_update, ecs.system(UpdateScrollbarThumb{}).in_set(ecs.set(ui.UiSystems.layout))
		.after(ecs.system_set[ui.UiLayoutSystem]()))
}

struct ThumbParent {
	child_of &ecs.ChildOf
	_        ecs.With[ScrollbarThumb]
}

struct ScrollbarTrack {
	scrollbar &Scrollbar
	node      &ui.ComputedNode
	target    &ui.ComputedUiRenderTargetInfo
	transform &ui.UiGlobalTransform
}

struct ScrollContent {
	node &ui.ComputedNode
	_    ecs.Without[Scrollbar]
mut:
	pos &ui.ScrollPosition
}

// visible_and_content returns a scroll area's visible and content sizes in
// logical pixels.
fn visible_and_content(n &ui.ComputedNode) (math.Vec2, math.Vec2) {
	visible := (n.size - n.scrollbar_size).mul_scalar(n.inverse_scale_factor)
	return visible, n.content_size.mul_scalar(n.inverse_scale_factor)
}

struct ScrollbarOnPointerDown {
mut:
	ev          ecs.On[picking.PointerPress]
	q_thumb     ecs.Query[ThumbParent]
	q_scrollbar ecs.Query[ScrollbarTrack]
	q_scroll    ecs.Query[ScrollContent]
	ui_scale    ecs.Res[ui.UiScale] @[optional]
}

// run pages the target when the track is pressed (Bevy's
// `scrollbar_on_pointer_down`); a thumb press is left to the drag.
fn (mut o ScrollbarOnPointerDown) run() ! {
	e := o.ev.entity()
	if o.q_thumb.contains(e) {
		o.ev.propagate(false)
		return
	}
	sb := o.q_scrollbar.get(e) or { return }
	o.ev.propagate(false)
	pos := o.ev.event().pointer.position.mul_scalar(sb.target.scale_factor / ui_scale_of(o.ui_scale))
	normalized := normalize_point(sb.node, sb.transform, pos) or { return }
	mut content := o.q_scroll.get_mut(sb.scrollbar.target) or { return }
	visible, size := visible_and_content(content.node)
	max_range := (size - visible).max(math.vec2(0, 0))
	match sb.scrollbar.orientation {
		.horizontal {
			click := (normalized.x + 0.5) * size.x
			content.pos.offset.x = adjust_scroll_pos(content.pos.offset.x, click, visible.x,
				max_range.x)
		}
		.vertical {
			click := (normalized.y + 0.5) * size.y
			content.pos.offset.y = adjust_scroll_pos(content.pos.offset.y, click, visible.y,
				max_range.y)
		}
	}
}

fn adjust_scroll_pos(pos f32, click f32, step f32, range f32) f32 {
	return clamp_f32(pos + if click > pos { step } else { -step }, 0, range)
}

struct ThumbDrag {
	child_of &ecs.ChildOf
	_        ecs.With[ScrollbarThumb]
mut:
	drag &ScrollbarDragState
}

struct ScrollbarOnly {
	scrollbar &Scrollbar
}

struct ScrollPositionItem {
	pos &ui.ScrollPosition
}

struct ScrollbarOnDragStart {
mut:
	ev          ecs.On[picking.PointerDragStart]
	q_thumb     ecs.Query[ThumbDrag]
	q_scrollbar ecs.Query[ScrollbarOnly]
	q_area      ecs.Query[ScrollPositionItem]
}

fn (mut o ScrollbarOnDragStart) run() ! {
	mut t := o.q_thumb.get_mut(o.ev.entity()) or { return }
	o.ev.propagate(false)
	sb := o.q_scrollbar.get(t.child_of.parent) or { return }
	area := o.q_area.get(sb.scrollbar.target) or { return }
	t.drag.dragging = true
	t.drag.drag_origin = match sb.scrollbar.orientation {
		.horizontal { area.pos.offset.x }
		.vertical { area.pos.offset.y }
	}
}

struct ScrollbarNode {
	node      &ui.ComputedNode
	scrollbar &Scrollbar
}

struct ScrollbarOnDrag {
mut:
	ev          ecs.On[picking.PointerDrag]
	q_thumb     ecs.Query[ThumbDrag]
	q_scrollbar ecs.Query[ScrollbarNode]
	q_scroll    ecs.Query[ScrollContent]
	ui_scale    ecs.Res[ui.UiScale] @[optional]
}

// run scrolls the target by the thumb's drag (Bevy's `scrollbar_on_drag`).
fn (mut o ScrollbarOnDrag) run() ! {
	t := o.q_thumb.get(o.ev.entity()) or { return }
	sb := o.q_scrollbar.get(t.child_of.parent) or { return }
	o.ev.propagate(false)
	mut content := o.q_scroll.get_mut(sb.scrollbar.target) or { return }
	if !t.drag.dragging {
		return
	}
	distance := o.ev.event().distance.div_scalar(ui_scale_of(o.ui_scale))
	visible, size := visible_and_content(content.node)
	track := sb.node.size.mul_scalar(sb.node.inverse_scale_factor).max(math.vec2(1, 1))
	match sb.scrollbar.orientation {
		.horizontal {
			range := max_f32(size.x - visible.x, 0)
			content.pos.offset.x = clamp_f32(t.drag.drag_origin + (distance.x * size.x) / track.x,
				0, range)
		}
		.vertical {
			range := max_f32(size.y - visible.y, 0)
			content.pos.offset.y = clamp_f32(t.drag.drag_origin + (distance.y * size.y) / track.y,
				0, range)
		}
	}
}

struct ThumbDragOnly {
	_ ecs.With[ScrollbarThumb]
mut:
	drag &ScrollbarDragState
}

struct ScrollbarOnDragEnd {
mut:
	ev      ecs.On[picking.PointerDragEnd]
	q_thumb ecs.Query[ThumbDragOnly]
}

fn (mut o ScrollbarOnDragEnd) run() ! {
	mut t := o.q_thumb.get_mut(o.ev.entity()) or { return }
	o.ev.propagate(false)
	t.drag.dragging = false
}

struct ScrollbarOnDragCancel {
mut:
	ev      ecs.On[picking.PointerCancel]
	q_thumb ecs.Query[ThumbDragOnly]
}

fn (mut o ScrollbarOnDragCancel) run() ! {
	mut t := o.q_thumb.get_mut(o.ev.entity()) or { return }
	o.ev.propagate(false)
	t.drag.dragging = false
}

struct ScrollAreaGeometry {
	pos  &ui.ScrollPosition
	node &ui.ComputedNode
	_    ecs.Without[ScrollbarThumb]
}

struct ScrollbarLayout {
	scrollbar &Scrollbar
	node      &ui.ComputedNode
	transform &ui.UiGlobalTransform
	children  &ecs.Children
	_         ecs.Without[ScrollbarThumb]
}

struct ThumbLayout {
	thumb     &ScrollbarThumb
	ui_tf     &ui.UiTransform
	target    &ui.ComputedUiRenderTargetInfo
	with_mark ecs.With[ScrollbarThumb]
mut:
	node      ecs.Mut[ui.ComputedNode]
	global_tf ecs.Mut[ui.UiGlobalTransform]
}

// UpdateScrollbarThumb sizes and places each scrollbar's thumb from its
// target's scroll position, after layout (Bevy's `update_scrollbar_thumb`).
pub struct UpdateScrollbarThumb {
mut:
	q_area      ecs.Query[ScrollAreaGeometry]
	q_scrollbar ecs.Query[ScrollbarLayout]
	q_thumb     ecs.Query[ThumbLayout]
}

// thumb_size_and_pos is the thumb's length and offset along the track.
fn thumb_size_and_pos(content f32, visible f32, track f32, min_size f32, offset_in f32) (f32, f32) {
	if content <= visible {
		return track, 0
	}
	size := min_f32(max_f32(track * visible / content, min_size), track)
	offset := clamp_f32(offset_in, 0, content - visible)
	return size, offset * (track - size) / (content - visible)
}

fn (mut s UpdateScrollbarThumb) run() ! {
	for sb in s.q_scrollbar.iter() {
		area := s.q_area.get(sb.scrollbar.target) or { continue }
		visible, content := visible_and_content(area.node)
		track := sb.node.size.mul_scalar(sb.node.inverse_scale_factor)
		for child in sb.children.entities {
			mut t := s.q_thumb.get_mut(child) or { continue }
			logical_size, center := match sb.scrollbar.orientation {
				.horizontal {
					size, pos := thumb_size_and_pos(content.x, visible.x, track.x, sb.scrollbar.min_thumb_length,
						area.pos.offset.x)
					math.vec2(size, track.y), math.vec2(pos + 0.5 * (size - track.x), 0)
				}
				.vertical {
					size, pos := thumb_size_and_pos(content.y, visible.y, track.y, sb.scrollbar.min_thumb_length,
						area.pos.offset.y)
					math.vec2(track.x, size), math.vec2(0, pos + 0.5 * (size - track.y))
				}
			}
			scale := t.target.scale_factor
			physical := logical_size.mul_scalar(scale)
			target_size := math.vec2(f32(t.target.physical_size.x), f32(t.target.physical_size.y))
			old := t.node.get()
			if old.size != physical || old.unrounded_size != physical
				|| old.inverse_scale_factor != 1 / scale {
				mut n := t.node.get_mut()
				n.size = physical
				n.unrounded_size = physical
				n.inverse_scale_factor = 1 / scale
			}
			em, rem := t.node.get().em_size, t.node.get().rem_size
			radius := t.thumb.border_radius.resolve(scale, physical, target_size, em, rem)
			if t.node.get().border_radius != radius {
				t.node.get_mut().border_radius = radius
			}
			b := t.thumb.border
			mut border := ui.BorderRect{
				min_inset: math.vec2(resolve_border(b.left, scale, physical.x, target_size, em,
					rem), resolve_border(b.top, scale, physical.x, target_size, em, rem))
				max_inset: math.vec2(resolve_border(b.right, scale, physical.x, target_size,
					em, rem), resolve_border(b.bottom, scale, physical.x, target_size, em, rem))
			}
			sum := border.min_inset + border.max_inset
			if physical.x < sum.x {
				r := physical.x / sum.x
				border.min_inset.x *= r
				border.max_inset.x *= r
			}
			if physical.y < sum.y {
				r := physical.y / sum.y
				border.min_inset.y *= r
				border.max_inset.y *= r
			}
			t.node.bypass().border = border
			affine := sb.transform.affine * t.ui_tf.compute_affine(scale, physical, target_size,
				em, rem) * math.affine2_from_translation(center.mul_scalar(scale))
			if t.global_tf.get().affine != affine {
				t.global_tf.get_mut().affine = affine
			}
		}
	}
}

fn resolve_border(v ui.Val, scale f32, base f32, target math.Vec2, em f32, rem f32) f32 {
	return v.resolve(scale, base, target, em, rem) or { 0 }
}
