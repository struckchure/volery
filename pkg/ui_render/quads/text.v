module quads

import volery.pkg.asset
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.text
import volery.pkg.ui

// UI text extraction, ported from Bevy 0.20 `bevy_ui_render/src/lib.rs`
// (`extract_text_sections`, `extract_text_shadows`, `extract_text_background_colors`,
// `extract_text_decorations`): glyphs become textured quads sampling the font atlas.

pub const z_text_background = f32(0.055)
pub const z_text_shadow = f32(0.058)
pub const z_text = f32(0.06)
pub const z_text_decoration = f32(0.061)

struct TextQuads {
	w      &ecs.World
	images ?&asset.Assets[image.Image]
	block  &text.ComputedTextBlock
	origin math.Affine2 // content top-left, physical pixels, y down
	cam    ecs.Entity
	z      f32
	clip   ?ui.CalculatedClip
}

fn (t &TextQuads) section_entity(section u32) ?ecs.Entity {
	if int(section) >= t.block.entities.len {
		return none
	}
	return t.block.entities[section].entity
}

fn (t &TextQuads) text_color(section u32) color.Color {
	e := t.section_entity(section) or { return color.color_white }
	c := t.w.get[text.TextColor](e) or { return color.color_white }
	return c.color
}

// solid is an untextured quad centred at `centre` (content pixels) of `size`.
fn (t &TextQuads) solid(centre math.Vec2, size math.Vec2, shift math.Vec2, c [4]f32, z f32) ?ExtractedUiNode {
	if size.x <= 0 || size.y <= 0 {
		return none
	}
	return ExtractedUiNode{
		z_order:   t.z + z
		camera:    t.cam
		transform: t.origin * math.affine2_from_translation(centre + shift)
		size:      size
		color:     c
		clip:      t.clip
	}
}

fn (t &TextQuads) glyph(g text.PositionedGlyph, shift math.Vec2, c [4]f32, z f32) ?ExtractedUiNode {
	imgs := t.images?
	img := imgs.get(g.atlas_info.texture)?
	src := img.size()
	r := g.atlas_info.rect
	if r.width() <= 0 || r.height() <= 0 {
		return none
	}
	return ExtractedUiNode{
		z_order:   t.z + z
		camera:    t.cam
		image_key: image_key(g.atlas_info.texture)
		image_id:  g.atlas_info.texture
		transform: t.origin * math.affine2_from_translation(g.position + shift)
		size:      r.size()
		uv_min:    math.vec2(r.min.x / src.x, r.min.y / src.y)
		uv_max:    math.vec2(r.max.x / src.x, r.max.y / src.y)
		color:     c
		flags:     flag_textured
		clip:      t.clip
	}
}

fn (t &TextQuads) decorations(info &text.TextLayoutInfo, shift math.Vec2, override ?[4]f32, z f32, mut out []ExtractedUiNode) {
	for run in info.run_geometry {
		se := t.section_entity(run.section_index) or { continue }
		base := t.text_color(run.section_index)
		if t.w.get[text.Strikethrough](se) != none {
			c := override or {
				linear(if sc := t.w.get[text.StrikethroughColor](se) { sc.color } else { base })
			}
			if q := t.solid(run.strikethrough_position(), run.strikethrough_size(), shift,
				c, z)
			{
				out << q
			}
		}
		if t.w.get[text.Underline](se) != none {
			c := override or {
				linear(if uc := t.w.get[text.UnderlineColor](se) { uc.color } else { base })
			}
			if q := t.solid(run.underline_position(), run.underline_size(), shift, c, z) {
				out << q
			}
		}
	}
}

// extract_text emits the quads of a `ui.Text` node: section backgrounds, the
// shadow, glyphs and decorations.
fn extract_text(w &ecs.World, e ecs.Entity, computed &ui.ComputedNode, transform math.Affine2, cam ecs.Entity, z f32, clip ?ui.CalculatedClip, images ?&asset.Assets[image.Image], mut out []ExtractedUiNode) {
	info := w.get[text.TextLayoutInfo](e) or { return }
	block := w.get[text.ComputedTextBlock](e) or { return }
	t := TextQuads{
		w:      w
		images: images
		block:  block
		origin: transform * math.affine2_from_translation(computed.content_box().min)
		cam:    cam
		z:      z
		clip:   clip
	}
	for run in info.run_geometry {
		se := t.section_entity(run.section_index) or { continue }
		bg := w.get[text.TextBackgroundColor](se) or { continue }
		if q := t.solid(run.bounds.center(), run.bounds.size(), math.vec2(0, 0), linear(bg.color),
			z_text_background)
		{
			out << q
		}
	}
	if shadow := w.get[ui.TextShadow](e) {
		sf := 1 / computed.inverse_scale_factor
		shift := math.vec2(shadow.offset.x * sf, shadow.offset.y * sf)
		c := linear(shadow.color)
		for g in info.glyphs {
			if q := t.glyph(g, shift, c, z_text_shadow) {
				out << q
			}
		}
		t.decorations(info, shift, c, z_text_shadow, mut out)
	}
	mut current := u32(0xffffffff)
	mut c := [4]f32{}
	for g in info.glyphs {
		if g.section_index != current {
			current = g.section_index
			c = linear(t.text_color(current))
		}
		if q := t.glyph(g, math.vec2(0, 0), c, z_text) {
			out << q
		}
	}
	t.decorations(info, math.vec2(0, 0), none, z_text_decoration, mut out)
}
