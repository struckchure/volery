module ui

import math as stdmath
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.text
import volery.pkg.time as vtime

// Layout of `text.EditableText` in UI nodes, ported from Bevy 0.20
// `bevy_ui/src/widget/text_input_layout.rs`: the node's content size from
// `visible_width` / `visible_lines`, the editor's style from `TextFont`,
// `LineHeight` and `TextLayout`, the viewport from the node's content box, and
// the glyphs, selection, caret (with blinking) and IME preedit underline written
// to `TextLayoutInfo` for rendering. Systems are exclusive (world access), as the
// other UI text systems are.

// EditableTextContentSizeState caches what an editable node's content size
// was computed from (Bevy's `EditableTextContentSizeState`).
pub struct EditableTextContentSizeState {
pub mut:
	visible_width ?f32
	visible_lines ?f32
}

// text_input_measure is Bevy's `TextInputMeasure::measure`: the known size, or
// the visible width and height, or the definite available space, or zero.
fn text_input_measure(has_w bool, w f32, has_h bool, h f32) NodeMeasure {
	return custom_measure(fn [has_w, w, has_h, h] (args MeasureArgs) math.Vec2 {
		x := args.known_width or {
			if has_w {
				w
			} else if args.available_width.kind == .definite {
				args.available_width.value
			} else {
				f32(0)
			}
		}
		y := args.known_height or {
			if has_h {
				h
			} else if args.available_height.kind == .definite {
				args.available_height.value
			} else {
				f32(0)
			}
		}
		return math.vec2(f32(stdmath.ceil(f64(x))), f32(stdmath.ceil(f64(y))))
	})
}

fn changed_at(w &ecs.World, e ecs.Entity, id ecs.ComponentId, last u32, this u32) bool {
	t := w.ticks_by_id(e, id) or { return false }
	return t.is_changed(last, this)
}

fn resource_changed[T](w &ecs.World, last u32, this u32) bool {
	t := w.resource_ticks[T]() or { return false }
	return t.is_changed(last, this)
}

fn line_height_px(lh text.LineHeight, font_size f32) f32 {
	return if lh.kind == .px { lh.value } else { lh.value * font_size }
}

// UpdateEditableTextContentSize sets the `ContentSize` of editable nodes with a
// `visible_width` or `visible_lines` (Bevy's `update_editable_text_content_size`).
pub struct UpdateEditableTextContentSize {
mut:
	world ecs.WorldAccess
	last  u32
}

fn (mut s UpdateEditableTextContentSize) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	s.last = this
	et_id := w.register_component[text.EditableText]()
	font_id := w.register_component[text.TextFont]()
	lh_id := w.register_component[text.LineHeight]()
	info_id := w.register_component[ComputedUiRenderTargetInfo]()
	if !w.contains_resource[text.FontCx]() || !w.contains_resource[asset.Assets[text.Font]]() {
		return
	}
	rem_changed := resource_changed[text.RemSize](w, last, this)
	rem := *(w.get_resource[text.RemSize]() or { &text.RemSize{} })
	mut fonts_ref := w.resource_mut[asset.Assets[text.Font]]()
	fonts := fonts_ref.bypass()
	mut cx_ref := w.resource_mut[text.FontCx]()
	mut cx := cx_ref.bypass()
	for e in w.entities_with_id(et_id) {
		et := unsafe { &text.EditableText(w.get_by_id(e, et_id) or { continue }) }
		state := w.get[EditableTextContentSizeState](e) or { continue }
		if w.get[ContentSize](e) == none {
			continue
		}
		sizing_changed := state.visible_width != et.visible_width
			|| state.visible_lines != et.visible_lines
		if !(sizing_changed || changed_at(w, e, font_id, last, this)
			|| changed_at(w, e, lh_id, last, this) || changed_at(w, e, info_id, last, this)
			|| rem_changed) {
			continue
		}
		visible_width := et.visible_width
		visible_lines := et.visible_lines
		mut st := w.get_mut[EditableTextContentSizeState](e) or { continue }
		mut stm := st.get_mut()
		stm.visible_width = visible_width
		stm.visible_lines = visible_lines
		tf := *(w.get[text.TextFont](e) or { &text.TextFont{} })
		lh := *(w.get[text.LineHeight](e) or { &text.LineHeight{} })
		target := *(w.get[ComputedUiRenderTargetInfo](e) or { &ComputedUiRenderTargetInfo{} })
		font_size := tf.font_size.eval(target.logical_size(), rem)
		mut has_w := false
		mut width := f32(0)
		if vw := visible_width {
			if fams := tf.font.resolve_font_family(fonts) {
				if adv := cx.zero_advance_for_style(text.TextStyle{
					families:  fams
					font_size: font_size
					weight:    tf.weight
					width:     tf.width
					style:     tf.style
				})
				{
					has_w = true
					width = adv * vw * target.scale_factor
				}
			}
		}
		mut has_h := false
		mut height := f32(0)
		if vl := visible_lines {
			has_h = true
			height = vl * line_height_px(lh, font_size) * target.scale_factor
		}
		mut cs := w.get_mut[ContentSize](e) or { continue }
		if has_w || has_h {
			cs.get_mut().set(text_input_measure(has_w, width, has_h, height))
		} else {
			cs.get_mut().measure = none
		}
	}
}

// UpdateEditableTextStyles copies `TextFont`, `LineHeight` and `TextLayout`
// into each `EditableText`'s editor, and the target's scale factor (Bevy's
// `update_editable_text_styles`). A font that is not loaded yet keeps the
// previous families.
pub struct UpdateEditableTextStyles {
mut:
	world ecs.WorldAccess
	last  u32
}

fn (mut s UpdateEditableTextStyles) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	s.last = this
	et_id := w.register_component[text.EditableText]()
	font_id := w.register_component[text.TextFont]()
	lh_id := w.register_component[text.LineHeight]()
	info_id := w.register_component[ComputedUiRenderTargetInfo]()
	layout_id := w.register_component[text.TextLayout]()
	if !w.contains_resource[asset.Assets[text.Font]]() {
		return
	}
	rem_changed := resource_changed[text.RemSize](w, last, this)
	rem := *(w.get_resource[text.RemSize]() or { &text.RemSize{} })
	mut fonts_ref := w.resource_mut[asset.Assets[text.Font]]()
	fonts := fonts_ref.bypass()
	for e in w.entities_with_id(et_id) {
		tf := *(w.get[text.TextFont](e) or { continue })
		lh := *(w.get[text.LineHeight](e) or { &text.LineHeight{} })
		target := *(w.get[ComputedUiRenderTargetInfo](e) or { &ComputedUiRenderTargetInfo{} })
		tl := *(w.get[text.TextLayout](e) or { &text.TextLayout{} })
		target_changed := changed_at(w, e, info_id, last, this)
		font_changed := changed_at(w, e, font_id, last, this)
		lh_changed := changed_at(w, e, lh_id, last, this)
		layout_changed := changed_at(w, e, layout_id, last, this)
		size_changed := font_changed || (tf.font_size.unit == .rem && rem_changed)
			|| (tf.font_size.uses_viewport() && target_changed)
		mut m := w.get_mut[text.EditableText](e) or { continue }
		mut et := m.bypass()
		scale_differs := stdmath.abs(target.scale_factor - et.editor.get_scale()) > 1.1920929e-07
		if !(scale_differs || size_changed || font_changed || lh_changed || layout_changed) {
			continue
		}
		et = m.get_mut()
		if scale_differs {
			et.editor.set_scale(target.scale_factor)
		}
		if size_changed || font_changed || lh_changed {
			old := et.editor.get_styles()
			fams := if font_changed {
				tf.font.resolve_font_family(fonts) or { old.families }
			} else {
				old.families
			}
			et.editor.set_style(text.TextStyle{
				families:    fams
				font_size:   if size_changed {
					tf.font_size.eval(target.logical_size(), rem)
				} else {
					old.font_size
				}
				weight:      tf.weight
				width:       tf.width
				style:       tf.style
				line_height: lh
				features:    tf.font_features.features
				variations:  tf.font_variations.variations
				brush:       text.TextBrush{
					section_index:  0
					font_smoothing: tf.font_smoothing
				}
			})
		}
		if layout_changed {
			et.editor.set_linebreak(tl.linebreak)
			et.editor.set_alignment(tl.justify)
		}
	}
}

// SyncEditableTextViewports sets each `EditableText`'s viewport size and wrap
// width to its node's content box before edits are applied (Bevy's
// `sync_editable_text_viewports`).
pub struct SyncEditableTextViewports {
mut:
	world ecs.WorldAccess
}

fn (mut s SyncEditableTextViewports) run() ! {
	mut w := s.world.get_mut()
	et_id := w.register_component[text.EditableText]()
	for e in w.entities_with_id(et_id) {
		node := w.get[ComputedNode](e) or { continue }
		cb := node.content_box()
		size := math.vec2(cb.max.x - cb.min.x, cb.max.y - cb.min.y)
		et := unsafe { &text.EditableText(w.get_by_id(e, et_id) or { continue }) }
		if et.viewport.size.x == size.x && et.viewport.size.y == size.y {
			continue
		}
		mut m := w.get_mut[text.EditableText](e) or { continue }
		mut t := m.get_mut()
		t.viewport.size = size
		t.editor.set_width(size.x)
	}
}

// UpdateEditableTextLayout refreshes each `EditableText`'s layout and writes
// it to `TextLayoutInfo` (glyphs, run geometry, selection rectangles, IME
// preedit underlines), sets the caret with its blink phase, reveals the caret
// when focus changes and keeps the viewport inside the layout (Bevy's
// `update_editable_text_layout`).
pub struct UpdateEditableTextLayout {
mut:
	world          ecs.WorldAccess
	last           u32
	cursor_timer   f32 // seconds
	previous_focus ?ecs.Entity
}

fn rect_of(b text.BoundingBox) math.Rect {
	return math.rect(b.x0, b.y0, b.x1, b.y1)
}

fn (mut s UpdateEditableTextLayout) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	s.last = this
	et_id := w.register_component[text.EditableText]()
	hint_id := w.register_component[text.FontHinting]()
	if !w.contains_resource[text.TextPipeline]() {
		return
	}
	if t := w.get_resource[vtime.Time[vtime.Real]]() {
		tp := unsafe { &vtime.Time[vtime.Real](t) }
		s.cursor_timer += tp.delta_secs()
	}
	mut current_focus := ?ecs.Entity(none)
	if fp := w.get_resource[input_focus.InputFocus]() {
		f := unsafe { &input_focus.InputFocus(fp) }
		current_focus = f.get()
	}
	focus_changed := s.previous_focus != current_focus
	rem := *(w.get_resource[text.RemSize]() or { &text.RemSize{} })
	mut cx_ref := w.resource_mut[text.FontCx]()
	mut cx := cx_ref.bypass()
	mut atlas_ref := w.resource_mut[text.FontAtlasSet]()
	mut atlases := atlas_ref.bypass()
	mut images_ref := w.resource_mut[asset.Assets[image.Image]]()
	mut images := images_ref.bypass()
	mut tp_ref := w.resource_mut[text.TextPipeline]()
	mut tp := tp_ref.bypass()
	for e in w.entities_with_id(et_id) {
		tf := *(w.get[text.TextFont](e) or { continue })
		tl := *(w.get[text.TextLayout](e) or { continue })
		hinting := *(w.get[text.FontHinting](e) or { &text.FontHinting(text.FontHinting.disabled) })
		hinting_changed := changed_at(w, e, hint_id, last, this)
		target := *(w.get[ComputedUiRenderTargetInfo](e) or { &ComputedUiRenderTargetInfo{} })
		if w.get[text.TextLayoutInfo](e) == none || w.get[text.EditableTextGeneration](e) == none {
			continue
		}
		mut et_mut := w.get_mut[text.EditableText](e) or { continue }
		// Written without change detection; marked below when it really changed.
		mut et := et_mut.bypass()
		cursor_width := et.cursor_width
		blink := et.cursor_blink_period
		margin := et.cursor_margin
		viewport_before := et.viewport
		mut d := et.editor.driver(mut cx)
		d.refresh_layout()
		compose := et.editor.raw_compose()
		mut gen_mut := w.get_mut[text.EditableTextGeneration](e) or { continue }
		mut gen := gen_mut.bypass()
		layout_changed := et.editor.generation() != gen.generation
		if layout_changed {
			gen = gen_mut.get_mut()
			gen.generation = et.editor.generation()
		}
		mut info_mut := w.get_mut[text.TextLayoutInfo](e) or { continue }
		mut info := info_mut.get_mut()
		p := d.layout()
		if layout_changed || hinting_changed {
			tp.write_layout_info(mut info, mut atlases, mut images, p, cx, hinting) or {}
			info.size = math.vec2(p.full_width, p.height)
			info.preedit_underline_rects.clear()
			if c := compose {
				info.preedit_underline_rects << p.underline_rects(c.start, c.end)
			}
			info.selection_rects = et.editor.selection_geometry().map(rect_of(it.rect))
			for i in 0 .. info.selection_rects.len - 1 {
				if info.selection_rects[i].max.y < info.selection_rects[i + 1].min.y {
					info.selection_rects[i].max.y = info.selection_rects[i + 1].min.y
				}
			}
		}
		full := math.vec2(p.full_width, p.height)
		is_focused := if f := current_focus { f == e } else { false }
		reveal := if is_focused { text.cursor_reveal_rect(mut d) } else { none }
		if is_focused {
			if focus_changed || layout_changed || s.cursor_timer >= blink {
				s.cursor_timer = 0
			}
			size := cursor_width * tf.font_size.eval(target.logical_size(), rem)
			info.cursor = if g := et.editor.cursor_geometry(size) {
				text.TextLayoutCursor{s.cursor_timer < blink / 2, rect_of(g)}
			} else {
				none
			}
		} else {
			info.cursor = if g := et.editor.cursor_geometry(0) {
				text.TextLayoutCursor{false, rect_of(g)}
			} else {
				none
			}
		}
		if focus_changed {
			if r := reveal {
				et.viewport.reveal_caret(r, full, margin, p.line_y_bounds())
			}
		}
		et.viewport.clamp_inside(math.vec2(text.scrollable_text_layout_width(tl.linebreak,
			full.x, et.viewport.size.x, reveal), full.y))
		if layout_changed || et.viewport != viewport_before {
			et_mut.set_changed()
		}
	}
	s.previous_focus = current_focus
}
