module gizmos

import math as stdmath
import volery.pkg.color
import volery.pkg.math

// Text gizmos drawn with a stroke font (Bevy's `bevy_gizmos::stroke_text`):
// the Simplex Hershey font's glyphs become line strips. Only printable
// ASCII (0x20..0x7E) has glyphs; other characters advance by a space.

// TextSection is a run of text in one colour (Bevy's `(&str, Color)`).
pub struct TextSection {
pub:
	text string
	tint color.Color = color.color_white
}

// StrokeTextLayout lays sections out at a font size (Bevy's
// `StrokeTextLayout`): `font_size` is the cap height, in the units the
// text is drawn in.
pub struct StrokeTextLayout {
pub:
	sections      []TextSection
	scale         f32
	line_height   f32
	margin_top    f32
	space_advance f32
	tab_advance   f32
}

// StrokePolyline is one stroke of a glyph, laid out, with its colour.
pub struct StrokePolyline {
pub:
	tint   color.Color
	points []math.Vec2
}

// stroke_text_layout lays out `sections` with the Simplex font (Bevy's
// `StrokeFont::layout`).
pub fn stroke_text_layout(sections []TextSection, font_size f32) StrokeTextLayout {
	scale := font_size / simplex_cap_height
	glyph_height := simplex_height * scale
	line_height := simplex_line_height * glyph_height
	space_advance := f32(simplex_advances[0]) * scale
	return StrokeTextLayout{
		sections:      sections
		scale:         scale
		line_height:   line_height
		margin_top:    line_height - glyph_height
		space_advance: space_advance
		tab_advance:   space_advance * tab_width_in_spaces
	}
}

fn glyph_index(c rune) int {
	code := int(c)
	return if code >= 0x20 && code <= 0x7e { code - 0x20 } else { -1 }
}

fn next_tab_stop(x f32, tab_advance f32) f32 {
	return f32(stdmath.floor(x / tab_advance) + 1) * tab_advance
}

// measure is the layout's width and height (Bevy's `measure`).
pub fn (l &StrokeTextLayout) measure() math.Vec2 {
	mut size := math.Vec2{0, l.line_height}
	mut line_width := f32(0)
	for section in l.sections {
		for c in section.text.runes() {
			if c == `\n` {
				size.x = f32(stdmath.max(size.x, line_width))
				line_width = 0
				size.y += l.line_height
				continue
			}
			if c == `\t` {
				line_width = next_tab_stop(line_width, l.tab_advance)
				continue
			}
			i := glyph_index(c)
			line_width += if i < 0 { l.space_advance } else { f32(simplex_advances[i]) * l.scale }
		}
	}
	size.x = f32(stdmath.max(size.x, line_width))
	return size
}

// render is the layout's strokes as polylines (Bevy's `render`). The
// first line's top is at y = 0 and lines go down; closed strokes repeat
// their second point to join at the seam.
pub fn (l &StrokeTextLayout) render() []StrokePolyline {
	mut out := []StrokePolyline{}
	mut x := f32(0)
	mut y := -l.margin_top
	for section in l.sections {
		for c in section.text.runes() {
			if c == `\n` {
				x = 0
				y -= l.line_height
				continue
			}
			if c == `\t` {
				x = next_tab_stop(x, l.tab_advance)
				continue
			}
			i := glyph_index(c)
			if i < 0 {
				x += l.space_advance
				continue
			}
			for s in int(simplex_glyph_strokes[2 * i]) .. int(simplex_glyph_strokes[2 * i + 1]) {
				start := int(simplex_strokes[2 * s])
				end := int(simplex_strokes[2 * s + 1])
				if end - start < 2 {
					continue
				}
				mut indices := []int{len: end - start, init: start + index}
				if simplex_positions[2 * start] == simplex_positions[2 * (end - 1)]
					&& simplex_positions[2 * start + 1] == simplex_positions[2 * (end - 1) + 1] {
					indices << start + 1
				}
				out << StrokePolyline{
					tint:   section.tint
					points: indices.map(math.Vec2{x + l.scale * f32(simplex_positions[2 * it]), y - l.scale * (simplex_cap_height - f32(simplex_positions[2 * it + 1]))})
				}
			}
			x += f32(simplex_advances[i]) * l.scale
		}
	}
	return out
}

// anchor_offset moves the layout so `anchor` (normalized: (0, 0) the
// centre, (-0.5, 0.5) the top left) lands on the origin.
fn (l &StrokeTextLayout) anchor_offset(anchor math.Vec2) math.Vec2 {
	size := l.measure()
	return math.Vec2{size.x * (-0.5 - anchor.x), size.y * (0.5 - anchor.y)}
}

// text draws `text` in the local XY plane at `position` with the Simplex
// stroke font, `font_size` units tall (cap height), placed by its
// normalized `anchor` (Bevy's `text`; orient it with `with_transform`).
pub fn (mut g Gizmos) text(position math.Vec3, text string, font_size f32, anchor math.Vec2, tint color.Color) {
	g.text_sections(position, [TextSection{text, tint}], font_size, anchor)
}

// text_sections draws sections one after another on the same baseline,
// each in its colour (Bevy's `text_sections`).
pub fn (mut g Gizmos) text_sections(position math.Vec3, sections []TextSection, font_size f32, anchor math.Vec2) {
	layout := stroke_text_layout(sections, font_size)
	offset := layout.anchor_offset(anchor)
	for line in layout.render() {
		g.linestrip(line.points.map(position + math.Vec3{offset.x + it.x, offset.y + it.y, 0}),
			line.tint, false)
	}
}

// text_2d draws `text` in 2D at `position` (Bevy's `text_2d`).
pub fn (mut g Gizmos) text_2d(position math.Vec2, text string, font_size f32, anchor math.Vec2, tint color.Color) {
	g.text(math.Vec3{position.x, position.y, 0}, text, font_size, anchor, tint)
}

// text_sections_2d draws sections in 2D (Bevy's `text_sections_2d`).
pub fn (mut g Gizmos) text_sections_2d(position math.Vec2, sections []TextSection, font_size f32, anchor math.Vec2) {
	g.text_sections(math.Vec3{position.x, position.y, 0}, sections, font_size, anchor)
}
