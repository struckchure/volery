module text

import math as stdmath
import strings
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math

const warn_font_size = f32(1000)

// TextPipeline shapes text blocks and lays out their glyphs (Bevy's
// `TextPipeline`). Its buffer is reused scratch.
pub struct TextPipeline {
mut:
	warned map[string]bool
}

fn (mut tp TextPipeline) warn_once(key string, msg string) {
	if key !in tp.warned {
		tp.warned[key] = true
		text_log.warn(msg)
	}
}

// UpdateBufferParams are the inputs of `update_buffer`.
@[params]
pub struct UpdateBufferParams {
pub:
	linebreak             LineBreak
	justify               Justify
	bounds                TextBounds // physical pixels
	scale_factor          f32       = 1
	logical_viewport_size math.Vec2 = math.Vec2{1000, 1000}
	rem_size              RemSize
}

// update_buffer shapes a text block from its sections into
// `computed.paragraph` and breaks it at `bounds` (Bevy's
// `TextPipeline::update_buffer`). A `no_such_font` error means a font has
// not loaded yet: retry next frame.
pub fn (mut tp TextPipeline) update_buffer(fonts &asset.Assets[Font], mut cx FontCx, items []TextItem, mut computed ComputedTextBlock, p UpdateBufferParams) ! {
	computed.entities.clear()
	computed.needs_rerender = false
	computed.uses_rem_sizes = false
	computed.uses_viewport_sizes = false
	if p.scale_factor <= 0 {
		tp.warn_once('scale', 'Text scale factor is <= 0.0. No text will be displayed.')
		return text_error(.degenerate_scale_factor, '')
	}
	mut sb := strings.new_builder(64)
	mut styles := []TextStyle{}
	mut ranges := []StyleRange{}
	mut boxes := []InlineBoxItem{}
	for index, item in items {
		if item.kind == .inline_box {
			computed.entities << TextEntity{
				entity: item.entity
				depth:  item.depth
			}
			boxes << InlineBoxItem{
				id:     item.entity.to_bits()
				index:  sb.len
				width:  item.inline_box.size.x
				height: item.inline_box.size.y
				kind:   item.inline_box.kind
			}
			continue
		}
		f := item.font
		if f.font_size.uses_viewport() {
			computed.uses_viewport_sizes = true
		} else if f.font_size.unit == .rem {
			computed.uses_rem_sizes = true
		}
		computed.entities << TextEntity{
			entity:         item.entity
			depth:          item.depth
			font_smoothing: f.font_smoothing
		}
		if item.text == '' {
			continue
		}
		fams := f.font.resolve_font_family(fonts)!
		size := f.font_size.eval(p.logical_viewport_size, p.rem_size)
		if size <= 0 {
			tp.warn_once('size0:${item.entity}', 'Text span ${item.entity} has a font size <= 0.0. Nothing will be displayed.')
			continue
		}
		if size > warn_font_size {
			tp.warn_once('size1000:${item.entity}', 'Text span ${item.entity} has an excessively large font size (${size} with scale factor ${p.scale_factor}). Extremely large font sizes will cause performance issues with font atlas generation and high memory usage.')
		}
		start := sb.len
		sb.write_string(item.text)
		ranges << StyleRange{start, sb.len, styles.len}
		styles << TextStyle{
			families:       fams
			font_size:      size
			weight:         f.weight
			width:          f.width
			style:          f.style
			line_height:    item.line_height
			letter_spacing: item.letter_spacing.eval(p.rem_size)
			features:       f.font_features.features
			variations:     f.font_variations.variations
			brush:          TextBrush{
				section_index:  u32(index)
				font_smoothing: f.font_smoothing
			}
		}
	}
	text := sb.str()
	computed.paragraph = cx.shape(
		text:      text
		styles:    styles
		ranges:    ranges
		boxes:     boxes
		scale:     p.scale_factor
		linebreak: p.linebreak
	)!
	layout_with_bounds(mut computed.paragraph, p.bounds, p.justify)
}

fn layout_with_bounds(mut para ShapedParagraph, bounds TextBounds, justify Justify) {
	para.break_lines(bounds.width)
	para.align(justify)
}

fn buffer_dimensions(para &ShapedParagraph) math.Vec2 {
	w := para.full_width
	h := para.height
	if stdmath.is_inf(f64(w), 0) || stdmath.is_nan(f64(w)) || stdmath.is_inf(f64(h), 0)
		|| stdmath.is_nan(f64(h)) {
		return math.Vec2{}
	}
	return math.Vec2{ceil32(w), ceil32(h)}
}

fn ceil32(v f32) f32 {
	return f32(stdmath.ceil(f64(v)))
}

// TextMeasureInfo is a block's min- and max-content size for UI layout
// (Bevy's `TextMeasureInfo`), physical pixels.
pub struct TextMeasureInfo {
pub:
	min    math.Vec2
	max    math.Vec2
	entity ecs.Entity
}

// create_text_measure shapes a block once and measures its min-content
// (width 0) and max-content (unbounded) sizes (Bevy's
// `create_text_measure`).
pub fn (mut tp TextPipeline) create_text_measure(entity ecs.Entity, fonts &asset.Assets[Font], mut cx FontCx, items []TextItem, mut computed ComputedTextBlock, p UpdateBufferParams) !TextMeasureInfo {
	computed.needs_rerender = false
	tp.update_buffer(fonts, mut cx, items, mut computed, UpdateBufferParams{
		...p
		bounds: TextBounds.new_horizontal(0)
	})!
	min := buffer_dimensions(&computed.paragraph)
	layout_with_bounds(mut computed.paragraph, TextBounds{}, p.justify)
	max := buffer_dimensions(&computed.paragraph)
	return TextMeasureInfo{
		min:    min
		max:    max
		entity: entity
	}
}

// compute_size re-breaks the block at `bounds` and returns its size; it
// never reshapes (Bevy's `TextMeasureInfo::compute_size`).
pub fn (m &TextMeasureInfo) compute_size(bounds TextBounds, mut computed ComputedTextBlock) math.Vec2 {
	computed.paragraph.break_lines(bounds.width)
	computed.paragraph.align(.start)
	return buffer_dimensions(&computed.paragraph)
}

// update_text_layout_info breaks the block at `bounds`, rasterises missing
// glyphs into the atlases and fills `info` (Bevy's
// `TextPipeline::update_text_layout_info`).
pub fn (mut tp TextPipeline) update_text_layout_info(mut info TextLayoutInfo, mut atlases FontAtlasSet, mut textures asset.Assets[image.Image], mut computed ComputedTextBlock, cx &FontCx, bounds TextBounds, justify Justify, hinting FontHinting) ! {
	computed.needs_rerender = false
	info.clear()
	layout_with_bounds(mut computed.paragraph, bounds, justify)
	tp.write_layout_info(mut info, mut atlases, mut textures, &computed.paragraph, cx,
		hinting)!
}

// write_layout_info rasterises missing glyphs of an already broken paragraph
// into the atlases and fills `info`'s glyphs, run geometry, inline boxes and
// size (the loop of Bevy's `update_text_layout_info`, which
// `update_editable_text_layout` repeats for an `EditableText`'s layout).
pub fn (mut tp TextPipeline) write_layout_info(mut info TextLayoutInfo, mut atlases FontAtlasSet, mut textures asset.Assets[image.Image], para &ShapedParagraph, cx &FontCx, hinting FontHinting) ! {
	info.glyphs.clear()
	info.run_geometry.clear()
	info.inline_boxes.clear()
	info.scale_factor = para.scale
	pos := para.positioned()
	for gr in pos.runs {
		run := para.runs[gr.run]
		st := para.styles[gr.style_index]
		section_index := st.brush.section_index
		smoothing := st.brush.font_smoothing
		face := cx.face(run.face_id) or { return text_error(.no_such_font, '') }
		coords := para.coords[run.coords_start..run.coords_end]
		for g in pos.glyphs[gr.glyph_start..gr.glyph_end] {
			atlas_info := atlases.glyph_info(mut textures, GlyphRaster{
				face:      face
				coords:    coords
				font_size: run.font_size
				glyph:     g.id
				hinting:   hinting
				smoothing: smoothing
			})!
			mut gp := math.Vec2{g.x, g.y}
			if smoothing == .none {
				gp = math.Vec2{f32(stdmath.floor(g.x)), f32(stdmath.floor(g.y))}
			}
			size := atlas_info.rect.size()
			info.glyphs << PositionedGlyph{
				position:      math.Vec2{size.x / 2 + gp.x + atlas_info.offset.x, size.y / 2 +
					gp.y + atlas_info.offset.y}
				atlas_info:    atlas_info
				section_index: section_index
				line_index:    u32(gr.line_index)
			}
		}
		line := para.lines[gr.line_index].metrics
		m := run.metrics
		info.run_geometry << RunGeometry{
			section_index:           section_index
			bounds:                  math.rect(gr.offset, line.block_min_coord, gr.offset +
				gr.advance, line.block_max_coord)
			strikethrough_y:         gr.baseline - m.strikethrough_offset
			strikethrough_thickness: m.strikethrough_size
			underline_y:             gr.baseline - m.underline_offset
			underline_thickness:     m.underline_size
		}
	}
	for b in pos.boxes {
		info.inline_boxes << PlacedInlineBox{
			entity: ecs.Entity.from_bits(b.id)
			kind:   b.kind
			rect:   math.rect(b.x, b.y, b.x + b.width, b.y + b.height)
		}
	}
	info.size = math.Vec2{ceil32(para.full_width), ceil32(para.height)}
}
