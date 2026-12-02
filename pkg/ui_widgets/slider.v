module ui_widgets

import math as fmath
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.log
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui

// The headless slider, ported from Bevy 0.20 `bevy_ui_widgets/src/slider.rs`.
// `SliderValue`, `SliderRange`, `SliderStep` and `SliderPrecision` are its
// state; dragging the thumb, clicking the track, the arrow keys, Home and End
// trigger `ValueChange[f32]` with the proposed value. The app (or
// `SliderSelfUpdate`) inserts the new `SliderValue`. Positioning the thumb is
// the stylist's job; the travel is the track minus the thumb's size.

// SliderOrientation is the slider's axis (Bevy's `SliderOrientation`): `auto`
// is vertical when the node is taller than wide.
pub enum SliderOrientation {
	auto
	horizontal
	vertical
}

// is_vertical resolves the orientation for `node`.
pub fn (o SliderOrientation) is_vertical(node &ui.ComputedNode) bool {
	return match o {
		.auto { node.size.y > node.size.x }
		.horizontal { false }
		.vertical { true }
	}
}

// TrackClick is what clicking the track (not the thumb) does (Bevy's
// `TrackClick`): start a drag, step towards the click, or snap to it.
pub enum TrackClick {
	drag
	step
	snap
}

// Slider marks a headless slider (Bevy's `Slider`). It requires
// `SliderDragState`, `SliderValue`, `SliderRange` and `SliderStep`.
pub struct Slider {
pub mut:
	track_click TrackClick
	orientation SliderOrientation
}

// required returns the components a slider requires.
pub fn (s Slider) required() []ecs.Required {
	return [ecs.require(SliderDragState{}), ecs.require(SliderValue{}), ecs.require(SliderRange{}),
		ecs.require(SliderStep{})]
}

// SliderThumb marks the slider's thumb, a descendant of the slider (Bevy's
// `SliderThumb`).
pub struct SliderThumb {}

// SliderValue is the slider's value (Bevy's `SliderValue(f32)`); insert a new
// one to change it.
pub struct SliderValue {
pub:
	value f32
}

// SliderRange is the slider's allowed range, 0 to 1 by default (Bevy's
// `SliderRange`).
pub struct SliderRange {
	start f32
	end   f32 = 1
}

// SliderRange.new returns the range from `start` to `end`, warning once when
// `end < start` (Bevy's `SliderRange::new`).
pub fn SliderRange.new(start f32, end f32) SliderRange {
	if end < start {
		log.target('volery_ui_widgets').warn_once('Expected SliderRange::start (${start}) <= SliderRange::end (${end})')
	}
	return SliderRange{start, end}
}

// start is the minimum value.
pub fn (r SliderRange) start() f32 {
	return r.start
}

// with_start returns the range with a new start.
pub fn (r SliderRange) with_start(start f32) SliderRange {
	return SliderRange.new(start, r.end)
}

// end is the maximum value.
pub fn (r SliderRange) end() f32 {
	return r.end
}

// with_end returns the range with a new end.
pub fn (r SliderRange) with_end(end f32) SliderRange {
	return SliderRange.new(r.start, end)
}

// span is `end - start`.
pub fn (r SliderRange) span() f32 {
	return r.end - r.start
}

// center is the middle of the range.
pub fn (r SliderRange) center() f32 {
	return (r.start + r.end) / 2
}

// clamp constrains `value` to the range.
pub fn (r SliderRange) clamp(value f32) f32 {
	return if value < r.start {
		r.start
	} else if value > r.end {
		r.end
	} else {
		value
	}
}

// thumb_position is `value`'s position in the range, from 0 to 1 (0.5 for an
// empty range).
pub fn (r SliderRange) thumb_position(value f32) f32 {
	return if r.end > r.start { (value - r.start) / (r.end - r.start) } else { 0.5 }
}

// SliderStep is the change per arrow key or track step, 1 by default (Bevy's
// `SliderStep(f32)`).
pub struct SliderStep {
pub:
	step f32 = 1
}

// SliderPrecision rounds dragged values to `digits` decimal places; negative
// values round to tens, hundreds and so on (Bevy's `SliderPrecision(i32)`).
pub struct SliderPrecision {
pub mut:
	digits int
}

// round rounds `value` to the precision.
pub fn (p SliderPrecision) round(value f32) f32 {
	factor := f32(fmath.pow(10.0, f64(p.digits)))
	return f32(fmath.round(f64(value * factor))) / factor
}

// SliderDragState is the slider's drag in progress (Bevy's
// `SliderDragState`).
pub struct SliderDragState {
pub mut:
	dragging bool
mut:
	offset f32
}

// SliderValueChangeKind is how `SetSliderValue` changes the value (Bevy's
// `SliderValueChange` variants).
pub enum SliderValueChangeKind {
	absolute
	relative
	relative_step
}

// SliderValueChange is a value to set, a delta, or a delta in steps (Bevy's
// `SliderValueChange`).
pub struct SliderValueChange {
pub:
	kind  SliderValueChangeKind
	value f32
}

// SetSliderValue changes a slider's value from other inputs, such as a
// gamepad; the result is clamped and sent as `ValueChange[f32]` (Bevy's
// `SetSliderValue`).
pub struct SetSliderValue {
pub:
	entity ecs.Entity
	change SliderValueChange
}

// SliderPlugin adds the slider observers (Bevy's `SliderPlugin`).
pub struct SliderPlugin {}

// build adds the observers.
pub fn (p SliderPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(SliderOnPointerDown{}))
	a.add_observer(ecs.observer(SliderOnPointerUp{}))
	a.add_observer(ecs.observer(SliderOnPointerCancel{}))
	a.add_observer(ecs.observer(SliderOnDragStart{}))
	a.add_observer(ecs.observer(SliderOnDragEnd{}))
	a.add_observer(ecs.observer(SliderOnDrag{}))
	a.add_observer(ecs.observer(SliderOnKeyInput{}))
	a.add_observer(ecs.observer(SliderOnSetValue{}))
}

struct SliderGeometry {
	entity    ecs.Entity
	slider    &Slider
	value     &SliderValue
	range     &SliderRange
	step      &SliderStep
	precision ?&SliderPrecision
	node      &ui.ComputedNode
	target    &ui.ComputedUiRenderTargetInfo
	transform &ui.UiGlobalTransform
	disabled  ecs.Has[ui.InteractionDisabled]
}

struct SliderThumbNode {
	node &ui.ComputedNode
	_    ecs.With[SliderThumb]
}

// normalize_point maps `point` (physical pixels) into `node`'s space, scaled
// so the node spans -0.5 to 0.5 (Bevy's `ComputedNode::normalize_point`).
fn normalize_point(node &ui.ComputedNode, transform &ui.UiGlobalTransform, point math.Vec2) ?math.Vec2 {
	if node.size.x <= 0 || node.size.y <= 0 {
		return none
	}
	inverse := transform.try_inverse()?
	return inverse.transform_point2(point) / node.size
}

// thumb_size is the size along the slider's axis of its first `SliderThumb`
// descendant, or 0.
fn thumb_size(mut q_thumb ecs.Query[SliderThumbNode], mut q_kids ecs.Query[ChildrenItem], slider ecs.Entity, vertical bool) f32 {
	for child in descendants_of(mut q_kids, slider) {
		t := q_thumb.get(child) or { continue }
		return if vertical { t.node.size.y } else { t.node.size.x }
	}
	return 0
}

fn ui_scale_of(r ecs.Res[ui.UiScale]) f32 {
	s := r.opt() or { return 1 }
	return s.scale
}

struct SliderOnPointerDown {
mut:
	ev       ecs.On[picking.PointerPress]
	q_slider ecs.Query[SliderGeometry]
	q_thumb  ecs.Query[SliderThumbNode]
	q_kids   ecs.Query[ChildrenItem]
	ui_scale ecs.Res[ui.UiScale] @[optional]
	commands ecs.Commands
}

// run handles a press on the thumb (stopped here) or on the track (Bevy's
// `slider_on_pointer_down`).
fn (mut o SliderOnPointerDown) run() ! {
	e := o.ev.entity()
	if o.q_thumb.contains(e) {
		o.ev.propagate(false)
		return
	}
	s := o.q_slider.get(e) or { return }
	o.ev.propagate(false)
	if s.disabled.value {
		return
	}
	o.commands.entity(e).insert(ui.Pressed{})
	vertical := s.slider.orientation.is_vertical(s.node)
	thumb := thumb_size(mut o.q_thumb, mut o.q_kids, e, vertical)
	pos := o.ev.event().pointer.position.mul_scalar(s.target.scale_factor / ui_scale_of(o.ui_scale))
	normalized := normalize_point(s.node, s.transform, pos) or { return }
	size := s.node.size
	track := if vertical { size.y - thumb } else { size.x - thumb }
	click_val := if track > 0 {
		if vertical {
			// Bottom to top: normalized y runs from -0.5 (top) to 0.5 (bottom).
			((0.5 - normalized.y) * size.y - thumb / 2) * s.range.span() / track + s.range.start
		} else {
			((normalized.x + 0.5) * size.x - thumb / 2) * s.range.span() / track + s.range.start
		}
	} else {
		s.range.center()
	}
	new_value := match s.slider.track_click {
		.drag {
			return
		}
		.step {
			if click_val < s.value.value {
				s.value.value - s.step.step
			} else {
				s.value.value + s.step.step
			}
		}
		.snap {
			if p := s.precision { p.round(click_val) } else { click_val }
		}
	}
	o.commands.trigger(ValueChange[f32]{
		entity:   e
		value:    s.range.clamp(new_value)
		is_final: false
	})
}

struct SliderDragItem {
	value    &SliderValue
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[Slider]
mut:
	drag &SliderDragState
}

struct SliderOnDragStart {
mut:
	ev       ecs.On[picking.PointerDragStart]
	q_slider ecs.Query[SliderDragItem]
	capture  ecs.ResMut[picking.PointerCaptureMap] @[optional]
}

// run starts a drag and captures the pointer (Bevy's `slider_on_drag_start`).
fn (mut o SliderOnDragStart) run() ! {
	e := o.ev.entity()
	mut s := o.q_slider.get_mut(e) or { return }
	o.ev.propagate(false)
	if s.disabled.value {
		return
	}
	s.drag.dragging = true
	s.drag.offset = s.value.value
	if mut m := o.capture.opt() {
		ev := o.ev.event()
		m.capture(ev.pointer.id, e, ev.hit)
	}
}

struct SliderDragGeometry {
	slider    &Slider
	node      &ui.ComputedNode
	range     &SliderRange
	precision ?&SliderPrecision
	transform &ui.UiGlobalTransform
	disabled  ecs.Has[ui.InteractionDisabled]
mut:
	drag &SliderDragState
}

// emit_drag_change triggers the value for a drag of `distance` (logical
// pixels) from the drag's start (Bevy's `emit_slider_drag_value_change`).
fn emit_drag_change(mut commands ecs.Commands, mut q_thumb ecs.Query[SliderThumbNode], mut q_kids ecs.Query[ChildrenItem], e ecs.Entity, s &SliderDragGeometry, scale f32, distance_in math.Vec2, is_final bool) {
	vertical := s.slider.orientation.is_vertical(s.node)
	mut d := distance_in.div_scalar(scale)
	d.y = -d.y
	distance := s.transform.affine.transform_vector2(d)
	thumb := thumb_size(mut q_thumb, mut q_kids, e, vertical)
	size := s.node.size
	track := if vertical { size.y - thumb } else { size.x - thumb }
	slider_size := max_f32(track * s.node.inverse_scale_factor, 1)
	drag_distance := if vertical { distance.y } else { distance.x }
	span := s.range.span()
	new_value := if span > 0 {
		s.drag.offset + (drag_distance * span) / slider_size
	} else {
		s.range.start + span * 0.5
	}
	rounded := if p := s.precision { p.round(new_value) } else { new_value }
	commands.trigger(ValueChange[f32]{
		entity:   e
		value:    s.range.clamp(rounded)
		is_final: is_final
	})
}

fn max_f32(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

fn min_f32(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

fn clamp_f32(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

struct SliderOnDrag {
mut:
	ev       ecs.On[picking.PointerDrag]
	q_slider ecs.Query[SliderDragGeometry]
	q_thumb  ecs.Query[SliderThumbNode]
	q_kids   ecs.Query[ChildrenItem]
	ui_scale ecs.Res[ui.UiScale] @[optional]
	commands ecs.Commands
}

// run triggers non-final values while dragging (Bevy's `slider_on_drag`).
fn (mut o SliderOnDrag) run() ! {
	e := o.ev.entity()
	s := o.q_slider.get(e) or { return }
	o.ev.propagate(false)
	if s.drag.dragging && !s.disabled.value {
		emit_drag_change(mut o.commands, mut o.q_thumb, mut o.q_kids, e, &s, ui_scale_of(o.ui_scale),
			o.ev.event().distance, false)
	}
}

struct SliderOnDragEnd {
mut:
	ev       ecs.On[picking.PointerDragEnd]
	capture  ecs.ResMut[picking.PointerCaptureMap] @[optional]
	q_slider ecs.Query[SliderDragGeometry]
	q_thumb  ecs.Query[SliderThumbNode]
	q_kids   ecs.Query[ChildrenItem]
	ui_scale ecs.Res[ui.UiScale] @[optional]
	commands ecs.Commands
}

// run triggers the final value, ends the drag and releases the pointer (Bevy's
// `slider_on_drag_end`).
fn (mut o SliderOnDragEnd) run() ! {
	e := o.ev.entity()
	mut s := o.q_slider.get_mut(e) or { return }
	o.ev.propagate(false)
	if !s.drag.dragging {
		return
	}
	if !s.disabled.value {
		emit_drag_change(mut o.commands, mut o.q_thumb, mut o.q_kids, e, &s, ui_scale_of(o.ui_scale),
			o.ev.event().distance, true)
	}
	o.commands.entity(e).remove[ui.Pressed]()
	s.drag.dragging = false
	if mut m := o.capture.opt() {
		m.release(o.ev.event().pointer.id)
	}
}

struct SliderPressState {
	disabled ecs.Has[ui.InteractionDisabled]
	pressed  ecs.Has[ui.Pressed]
	_        ecs.With[Slider]
}

// release_slider removes `Pressed` from an enabled, pressed slider.
fn release_slider(mut q ecs.Query[SliderPressState], mut commands ecs.Commands, e ecs.Entity) bool {
	st := q.get(e) or { return false }
	if !st.disabled.value && st.pressed.value {
		commands.entity(e).remove[ui.Pressed]()
	}
	return true
}

struct SliderOnPointerUp {
mut:
	ev       ecs.On[picking.PointerRelease]
	q        ecs.Query[SliderPressState]
	commands ecs.Commands
}

fn (mut o SliderOnPointerUp) run() ! {
	if release_slider(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct SliderOnPointerCancel {
mut:
	ev       ecs.On[picking.PointerCancel]
	q        ecs.Query[SliderPressState]
	commands ecs.Commands
}

fn (mut o SliderOnPointerCancel) run() ! {
	if release_slider(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct SliderKeyItem {
	value    &SliderValue
	range    &SliderRange
	step     &SliderStep
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[Slider]
}

struct SliderOnKeyInput {
mut:
	ev       ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q_slider ecs.Query[SliderKeyItem]
	commands ecs.Commands
}

// run steps the focused slider with the arrow keys and jumps with Home and
// End (Bevy's `slider_on_key_input`).
fn (mut o SliderOnKeyInput) run() ! {
	e := o.ev.entity()
	s := o.q_slider.get(e) or { return }
	k := o.ev.event().input
	if s.disabled.value || k.state != .pressed {
		return
	}
	v := s.value.value
	new_value := match k.key_code {
		.arrow_left { s.range.clamp(v - s.step.step) }
		.arrow_right { s.range.clamp(v + s.step.step) }
		.home { s.range.start }
		.end { s.range.end }
		else { return }
	}
	o.ev.propagate(false)
	o.commands.trigger(ValueChange[f32]{
		entity:   e
		value:    new_value
		is_final: true
	})
}

struct SliderSetItem {
	value &SliderValue
	range &SliderRange
	step  ?&SliderStep
	_     ecs.With[Slider]
}

struct SliderOnSetValue {
mut:
	ev       ecs.On[SetSliderValue]
	q_slider ecs.Query[SliderSetItem]
	commands ecs.Commands
}

fn (mut o SliderOnSetValue) run() ! {
	e := o.ev.entity()
	s := o.q_slider.get(e) or { return }
	change := o.ev.event().change
	v := s.value.value
	new_value := match change.kind {
		.absolute {
			s.range.clamp(change.value)
		}
		.relative {
			s.range.clamp(v + change.value)
		}
		.relative_step {
			step := if st := s.step { st.step } else { f32(0) }
			s.range.clamp(v + change.value * step)
		}
	}
	if new_value != v {
		o.commands.trigger(ValueChange[f32]{
			entity:   e
			value:    new_value
			is_final: true
		})
	}
}

// SliderSelfUpdate inserts the `SliderValue` of a slider's
// `ValueChange[f32]` (Bevy's `slider_self_update` observer).
pub struct SliderSelfUpdate {
mut:
	ev       ecs.On[ValueChange[f32]]
	commands ecs.Commands
}

fn (mut o SliderSelfUpdate) run() ! {
	ev := o.ev.event()
	o.commands.entity(ev.entity).insert(SliderValue{ev.value})
}
