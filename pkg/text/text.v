module text

import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.math

// TextEntity is one section of a text block: the entity it came from, its
// depth below the root and its smoothing (Bevy's `TextEntity`).
pub struct TextEntity {
pub:
	entity         ecs.Entity
	depth          int
	font_smoothing FontSmoothing
}

// ComputedTextBlock holds a block's shaped paragraph and sections (Bevy's
// `ComputedTextBlock`). `needs_rerender` is set by
// `DetectTextNeedsRerender` and cleared by the layout systems.
pub struct ComputedTextBlock {
pub mut:
	paragraph           ShapedParagraph
	entities            []TextEntity
	needs_rerender      bool = true
	uses_viewport_sizes bool
	uses_rem_sizes      bool
}

// needs_rerender_for reports whether the block must be laid out again,
// also when the viewport or rem size it depends on changed (Bevy's
// `ComputedTextBlock::needs_rerender`).
pub fn (c &ComputedTextBlock) needs_rerender_for(viewport_changed bool, rem_changed bool) bool {
	return c.needs_rerender || (viewport_changed && c.uses_viewport_sizes)
		|| (rem_changed && c.uses_rem_sizes)
}

// TextLayout is a text block's justification and line breaking (Bevy's
// `TextLayout`); it requires `ComputedTextBlock` and `TextLayoutInfo`.
pub struct TextLayout {
pub:
	justify   Justify
	linebreak LineBreak
}

// TextLayout.justify returns a layout with `justify`.
pub fn TextLayout.justify(justify Justify) TextLayout {
	return TextLayout{
		justify: justify
	}
}

// TextLayout.no_wrap returns a layout that breaks only at newlines.
pub fn TextLayout.no_wrap() TextLayout {
	return TextLayout{
		linebreak: .no_wrap
	}
}

// required supplies the computed block and layout info.
pub fn (l TextLayout) required() []ecs.Required {
	return [ecs.require(ComputedTextBlock{}), ecs.require(TextLayoutInfo{})]
}

// TextSpan is a run of text below a text root (Bevy's `TextSpan`); it
// requires `TextFont`, `TextColor`, `LineHeight` and `LetterSpacing`.
pub struct TextSpan {
pub mut:
	text string
}

// required supplies the span's style components.
pub fn (s TextSpan) required() []ecs.Required {
	return [ecs.require(TextFont{}), ecs.require(TextColor{}), ecs.require(LineHeight{}),
		ecs.require(LetterSpacing{})]
}

// TextColor is a span's text colour (Bevy's `TextColor`); white by default.
pub struct TextColor {
pub mut:
	color color.Color = color.color_white
}

// TextBackgroundColor fills behind a span's glyph runs (Bevy's
// `TextBackgroundColor`); black by default.
pub struct TextBackgroundColor {
pub:
	color color.Color = color.color_black
}

// Strikethrough draws a line through a span (Bevy's `Strikethrough`).
pub struct Strikethrough {}

// StrikethroughColor colours a strikethrough; the text colour otherwise.
pub struct StrikethroughColor {
pub:
	color color.Color = color.color_white
}

// Underline draws a line under a span (Bevy's `Underline`).
pub struct Underline {}

// UnderlineColor colours an underline; the text colour otherwise.
pub struct UnderlineColor {
pub:
	color color.Color = color.color_white
}

// InlineBox reserves a box inside the text of its parent span or root
// (Bevy's `InlineBox`), size in logical pixels.
pub struct InlineBox {
pub:
	kind InlineBoxKind
	size math.Vec2
}

// TextBounds bounds a text block's layout, in logical pixels (Bevy's
// `TextBounds`); none is unbounded.
pub struct TextBounds {
pub:
	width  ?f32
	height ?f32
}

// TextBounds.new returns bounds of `width` × `height`.
pub fn TextBounds.new(width f32, height f32) TextBounds {
	return TextBounds{
		width:  width
		height: height
	}
}

// TextBounds.new_horizontal bounds only the width.
pub fn TextBounds.new_horizontal(width f32) TextBounds {
	return TextBounds{
		width: width
	}
}

// TextBounds.from_size bounds both sides (Bevy's `From<Vec2>`).
pub fn TextBounds.from_size(size math.Vec2) TextBounds {
	return TextBounds.new(size.x, size.y)
}

// PositionedGlyph is a laid-out glyph (Bevy's `PositionedGlyph`):
// `position` is its quad's centre in pixels from the block's top-left, y
// down.
pub struct PositionedGlyph {
pub:
	position      math.Vec2
	atlas_info    GlyphAtlasInfo
	section_index u32
	line_index    u32
}

// RunGeometry is a glyph run's box and decoration lines (Bevy's
// `RunGeometry`), pixels, y down.
pub struct RunGeometry {
pub:
	section_index           u32
	bounds                  math.Rect
	strikethrough_y         f32
	strikethrough_thickness f32
	underline_y             f32
	underline_thickness     f32
}

// strikethrough_position returns the strikethrough's centre.
pub fn (r RunGeometry) strikethrough_position() math.Vec2 {
	return math.Vec2{r.bounds.center().x, r.strikethrough_y + 0.5 * r.strikethrough_thickness}
}

// strikethrough_size returns the strikethrough's size.
pub fn (r RunGeometry) strikethrough_size() math.Vec2 {
	return math.Vec2{r.bounds.size().x, r.strikethrough_thickness}
}

// underline_position returns the underline's centre.
pub fn (r RunGeometry) underline_position() math.Vec2 {
	return math.Vec2{r.bounds.center().x, r.underline_y + 0.5 * r.underline_thickness}
}

// underline_size returns the underline's size.
pub fn (r RunGeometry) underline_size() math.Vec2 {
	return math.Vec2{r.bounds.size().x, r.underline_thickness}
}

// PlacedInlineBox is an inline box's entity, kind and rectangle in the
// laid-out block.
pub struct PlacedInlineBox {
pub:
	entity ecs.Entity
	kind   InlineBoxKind
	rect   math.Rect
}

// TextLayoutInfo is a laid-out block ready to draw (Bevy's
// `TextLayoutInfo`); sizes are physical pixels (`scale_factor` × logical).
pub struct TextLayoutInfo {
pub mut:
	scale_factor f32 = 1
	glyphs       []PositionedGlyph
	run_geometry []RunGeometry
	size         math.Vec2
	inline_boxes []PlacedInlineBox
	// cursor is an `EditableText`'s caret: whether it shows this blink phase,
	// and its rectangle.
	cursor ?TextLayoutCursor
	// selection_rects are an `EditableText`'s selection rectangles.
	selection_rects []math.Rect
	// preedit_underline_rects underline the IME preedit text.
	preedit_underline_rects []math.Rect
}

// TextLayoutCursor is a caret rectangle and whether it is drawn now (Bevy's
// `(bool, Rect)` in `TextLayoutInfo::cursor`).
pub struct TextLayoutCursor {
pub:
	visible bool
	rect    math.Rect
}

// clear empties the info.
pub fn (mut i TextLayoutInfo) clear() {
	i.scale_factor = 1
	i.glyphs.clear()
	i.run_geometry.clear()
	i.inline_boxes.clear()
	i.size = math.Vec2{}
	i.cursor = none
	i.selection_rects.clear()
	i.preedit_underline_rects.clear()
}

// DetectTextNeedsRerender sets `ComputedTextBlock.needs_rerender` on roots
// whose `TextFont`, `TextLayout`, `LineHeight`, `LetterSpacing` or
// `Children` changed, and on the nearest block above every changed span or
// inline box (Bevy's `detect_text_needs_rerender`).
pub struct DetectTextNeedsRerender {
mut:
	world    ecs.WorldAccess
	last_run u32
	warned   map[string]bool
}

fn changed_since(w &ecs.World, e ecs.Entity, id ecs.ComponentId, last u32, this u32) bool {
	t := w.ticks_by_id(e, id) or { return false }
	return t.is_changed(last, this)
}

fn added_since(w &ecs.World, e ecs.Entity, id ecs.ComponentId, last u32, this u32) bool {
	t := w.ticks_by_id(e, id) or { return false }
	return t.is_added(last, this)
}

fn (mut s DetectTextNeedsRerender) warn_once(key string, msg string) {
	if key !in s.warned {
		s.warned[key] = true
		text_log.warn('${msg}; this warning only prints once')
	}
}

// run marks the blocks.
pub fn (mut s DetectTextNeedsRerender) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last_run
	s.last_run = this
	font_id := w.register_component[TextFont]()
	layout_id := w.register_component[TextLayout]()
	lh_id := w.register_component[LineHeight]()
	ls_id := w.register_component[LetterSpacing]()
	children_id := w.register_component[ecs.Children]()
	child_of_id := w.register_component[ecs.ChildOf]()
	span_id := w.register_component[TextSpan]()
	box_id := w.register_component[InlineBox]()
	block_id := w.register_component[ComputedTextBlock]()
	for e in w.entities_with_id(layout_id) {
		if _ := w.get_by_id(e, font_id) {
		} else {
			continue
		}
		if changed_since(w, e, font_id, last, this) || changed_since(w, e, layout_id, last, this)
			|| changed_since(w, e, lh_id, last, this) || changed_since(w, e, ls_id, last, this)
			|| changed_since(w, e, children_id, last, this) {
			if p := w.get_mut_by_id(e, block_id) {
				unsafe {
					(&ComputedTextBlock(p)).needs_rerender = true
				}
			} else {
				s.warn_once('root', 'found entity ${e} with a root text component but no ComputedTextBlock')
			}
		}
	}
	mut spans := w.entities_with_id(span_id)
	for e in w.entities_with_id(box_id) {
		if e !in spans {
			spans << e
		}
	}
	for e in spans {
		is_span := w.get_by_id(e, span_id) != none
		if is_span && w.get_by_id(e, font_id) == none {
			continue
		}
		if !(changed_since(w, e, span_id, last, this) || changed_since(w, e, box_id, last, this)
			|| changed_since(w, e, font_id, last, this) || changed_since(w, e, lh_id, last, this)
			|| changed_since(w, e, ls_id, last, this)
			|| changed_since(w, e, children_id, last, this)
			|| changed_since(w, e, child_of_id, last, this)
			|| added_since(w, e, layout_id, last, this)) {
			continue
		}
		if w.get_by_id(e, layout_id) != none {
			s.warn_once('span-root', 'found entity ${e} with a TextSpan or InlineBox that has a TextLayout, which should only be on root text entities')
		}
		mut parent := w.parent(e) or {
			s.warn_once('orphan', 'found entity ${e} with a TextSpan or InlineBox that has no parent; it should have an ancestor with a root text component')
			continue
		}
		for {
			if !w.contains(parent) {
				s.warn_once('broken', 'found entity ${e} with a TextSpan or InlineBox that is part of a broken hierarchy')
				break
			}
			if p := w.get_mut_by_id(parent, block_id) {
				unsafe {
					(&ComputedTextBlock(p)).needs_rerender = true
				}
				break
			}
			if w.get_by_id(parent, span_id) == none {
				s.warn_once('no-span-ancestor', 'found entity ${e} with a TextSpan or InlineBox that has an ancestor (${parent}) that does not have a text span component or a ComputedTextBlock component')
				break
			}
			parent = w.parent(parent) or {
				s.warn_once('no-root', 'found entity ${e} with a TextSpan or InlineBox that has no ancestor with the root text component')
				break
			}
		}
	}
}

// clone returns a copy of the block whose paragraph can be re-broken without
// touching this one (the arrays line breaking writes are copied; styles are
// only read and stay shared). UI text measures keep such a copy.
pub fn (c &ComputedTextBlock) clone() ComputedTextBlock {
	p := &c.paragraph
	return ComputedTextBlock{
		paragraph:           ShapedParagraph{
			...*p
			runs:          p.runs.clone()
			items:         p.items.clone()
			clusters:      p.clusters.clone()
			glyphs:        p.glyphs.clone()
			coords:        p.coords.clone()
			boxes:         p.boxes.clone()
			lines:         p.lines.clone()
			line_items:    p.line_items.clone()
			base_advances: p.base_advances.clone()
		}
		entities:            c.entities.clone()
		needs_rerender:      c.needs_rerender
		uses_viewport_sizes: c.uses_viewport_sizes
		uses_rem_sizes:      c.uses_rem_sizes
	}
}
