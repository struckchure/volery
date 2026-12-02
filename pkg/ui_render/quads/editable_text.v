module quads

import volery.pkg.asset
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.text
import volery.pkg.ui

// Editable text extraction, ported from Bevy 0.20 `bevy_ui_render/src/text.rs`
// (`calculate_text_scroll_clip`, `extract_text_cursor`,
// `extract_preedit_underlines`) and the `EditableText` parts of
// `extract_text_sections`: glyphs, selection, caret and IME preedit underline,
// shifted by the viewport offset and clipped to the node's content box.

pub const z_text_selection = f32(0.055)
pub const z_text_strikethrough = f32(0.07)
pub const z_text_cursor = f32(0.08)

// text_scroll_clip adds the node's content box to the inherited clip (Bevy's
// `calculate_text_scroll_clip`).
fn text_scroll_clip(clip ?ui.CalculatedClip, computed &ui.ComputedNode, transform math.Affine2) ?ui.CalculatedClip {
	g := ui.UiGlobalTransform{
		affine: transform
	}
	inverse := g.try_inverse() or { return clip }
	mut c := clip or { ui.CalculatedClip{} }
	mut rects := c.rects.clone()
	rects << ui.CalculatedClipRect{computed.content_box(), inverse}
	return ui.CalculatedClip{
		rects:         rects
		fully_clipped: c.fully_clipped
	}
}

fn inside(outer math.Rect, inner math.Rect) bool {
	return outer.min.x <= inner.min.x && outer.min.y <= inner.min.y && outer.max.x >= inner.max.x
		&& outer.max.y >= inner.max.y
}

// extract_editable_text emits the quads of a `text.EditableText` node.
fn extract_editable_text(w &ecs.World, e ecs.Entity, computed &ui.ComputedNode, transform math.Affine2, cam ecs.Entity, z f32, clip ?ui.CalculatedClip, images ?&asset.Assets[image.Image], mut out []ExtractedUiNode) {
	etp := w.get[text.EditableText](e) or { return }
	et := unsafe { &text.EditableText(etp) }
	info := w.get[text.TextLayoutInfo](e) or { return }
	offset := et.viewport.offset
	cbox := computed.content_box()
	origin := transform * math.affine2_from_translation(math.vec2(cbox.min.x - offset.x,
		cbox.min.y - offset.y))
	scroll_clip := text_scroll_clip(clip, computed, transform)
	empty_block := text.ComputedTextBlock{}
	t := TextQuads{
		w:      w
		images: images
		block:  &empty_block
		origin: origin
		cam:    cam
		z:      z
		clip:   scroll_clip
	}
	text_color := if c := w.get[text.TextColor](e) {
		c.color
	} else {
		color.Color(color.color_white)
	}
	style := w.get[text.TextCursorStyle](e)
	mode := if m := w.get[text.TextReadWriteMode](e) { *m } else { text.TextReadWriteMode.editable }
	// Glyphs, in the selected text colour inside the selection.
	base := linear(text_color)
	mut selected := ?[4]f32(none)
	if s := style {
		if sc := s.selected_text_color {
			selected = linear(sc)
		}
	}
	for g in info.glyphs {
		mut c := base
		if sc := selected {
			if g.atlas_info.is_alpha_mask {
				size := g.atlas_info.rect.size()
				gr := math.rect(g.position.x - size.x / 2, g.position.y - size.y / 2, g.position.x +
					size.x / 2, g.position.y + size.y / 2)
				for r in info.selection_rects {
					if inside(r, gr) {
						c = sc
						break
					}
				}
			}
		}
		if q := t.glyph(g, math.vec2(0, 0), c, z_text) {
			out << q
		}
	}
	// IME preedit underlines, in the text colour.
	for r in info.preedit_underline_rects {
		if q := t.solid(r.center(), r.size(), math.vec2(0, 0), base, z_text_strikethrough) {
			out << q
		}
	}
	s := style or { return }
	if mode == .static {
		return
	}
	mut focused := false
	if fp := w.get_resource[input_focus.InputFocus]() {
		f := unsafe { &input_focus.InputFocus(fp) }
		if fe := f.get() {
			focused = fe == e
		}
	}
	sel_color := if focused && mode == .editable {
		s.selection_color
	} else {
		s.unfocused_selection_color
	}
	if !sel_color.is_fully_transparent() {
		c := linear(sel_color)
		radius_scale := if s.selection_radius < 0 {
			f32(0)
		} else if s.selection_radius > 0.5 {
			f32(0.5)
		} else {
			s.selection_radius
		}
		rects := info.selection_rects
		for i, r in rects {
			radius := (r.max.y - r.min.y) * radius_scale
			// top left, top right, bottom right, bottom left
			mut rx := [radius, radius, radius, radius]!
			if i > 0 {
				prev := rects[i - 1]
				if r.min.x <= prev.max.x {
					rx[0] = clamp_f32(prev.min.x - r.min.x, 0, radius)
				}
				if prev.min.x <= r.max.x {
					rx[1] = clamp_f32(r.max.x - prev.max.x, 0, radius)
				}
			}
			if i + 1 < rects.len {
				next := rects[i + 1]
				if r.min.x <= next.max.x {
					rx[3] = clamp_f32(next.min.x - r.min.x, 0, radius)
				}
				if next.min.x <= r.max.x {
					rx[2] = clamp_f32(r.max.x - next.max.x, 0, radius)
				}
			}
			if mut q := t.solid(r.center(), r.size(), math.vec2(0, 0), c, z_text_selection) {
				q.radius_x = rx
				q.radius_y = [radius, radius, radius, radius]!
				out << q
			}
		}
	}
	if cur := info.cursor {
		if cur.visible && !s.color.is_fully_transparent() {
			if q := t.solid(cur.rect.center(), cur.rect.size(), math.vec2(0, 0), linear(s.color),
				z_text_cursor)
			{
				out << q
			}
		}
	}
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
