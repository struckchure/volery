module text

import volery.pkg.color
import volery.pkg.ecs

// TextElementKind says whether a text item is text or an inline box.
pub enum TextElementKind {
	text
	inline_box
}

// TextItem is one section of a text block: the root or a span with its
// style, or an inline box (Bevy's `TextElement` with its entity and
// depth).
pub struct TextItem {
pub:
	entity         ecs.Entity
	depth          int
	kind           TextElementKind
	text           string
	font           TextFont
	color          color.Color = color.color_white
	line_height    LineHeight
	letter_spacing LetterSpacing
	inline_box     InlineBox
}

// text_iter walks a text block depth-first: the root (component `R`, which
// has a `text` field: `Text2d`, UI `Text`), then its `TextSpan` and
// `InlineBox` descendants in child order; an inline box's children are not
// part of the text. It replaces Bevy's `TextReader` system param.
pub fn text_iter[R](w &ecs.World, root ecs.Entity) []TextItem {
	r := w.get[R](root) or { return [] }
	mut out := []TextItem{}
	out << styled_item(w, root, 0, r.text)
	walk_spans(w, root, 1, mut out)
	return out
}

fn styled_item(w &ecs.World, e ecs.Entity, depth int, s string) TextItem {
	f := w.get[TextFont](e) or { &TextFont{} }
	c := w.get[TextColor](e) or { &TextColor{} }
	lh := w.get[LineHeight](e) or { &LineHeight{} }
	ls := w.get[LetterSpacing](e) or { &LetterSpacing{} }
	return TextItem{
		entity:         e
		depth:          depth
		kind:           .text
		text:           s
		font:           *f
		color:          c.color
		line_height:    *lh
		letter_spacing: *ls
	}
}

fn walk_spans(w &ecs.World, parent ecs.Entity, depth int, mut out []TextItem) {
	for child in w.children(parent) {
		if span := w.get[TextSpan](child) {
			out << styled_item(w, child, depth, span.text)
			walk_spans(w, child, depth + 1, mut out)
		} else if ib := w.get[InlineBox](child) {
			out << TextItem{
				entity:     child
				depth:      depth
				kind:       .inline_box
				inline_box: *ib
			}
		}
	}
}
