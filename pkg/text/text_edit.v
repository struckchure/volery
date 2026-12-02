module text

import volery.internal.harfbuzz
import volery.pkg.clipboard
import volery.pkg.math

// Deferred edits of an `EditableText`, ported from Bevy 0.20
// `bevy_text/src/text_edit.rs`. Bevy's `TextEdit` enum with payloads is a
// `kind` plus the payload fields one kind uses (`extend`, `text`, `point`,
// `cursor`, `lines`, `delta`); the constructors below name Bevy's variants.

// PreeditCursor is a selection within IME preedit text, byte offsets from its
// start (Bevy's `PreeditCursor`).
pub struct PreeditCursor {
pub:
	anchor int
	focus  int
}

// TextEditKind names a `TextEdit` (Bevy's `TextEdit` variants).
pub enum TextEditKind {
	copy
	cut
	paste
	insert
	backspace
	backspace_word
	delete
	delete_word
	left
	right
	word_left
	word_right
	up
	down
	text_start
	text_end
	hard_line_start
	hard_line_end
	line_start
	line_end
	collapse_selection
	select_all
	select_all_if_collapsed
	move_to_point
	select_word_at_point
	select_line_at_point
	select_hard_line_at_point
	extend_selection_to_point
	shift_click_extension
	ime_set_compose
	ime_commit
	scroll_by_lines
	scroll_to
	scroll_by
}

// TextEdit is a deferred edit or caret movement, applied by `ApplyTextEdits`
// (Bevy's `TextEdit`).
pub struct TextEdit {
pub:
	kind   TextEditKind
	extend bool           // moves: extend the selection
	text   string         // insert, ime_set_compose, ime_commit
	point  math.Vec2      // point edits (layout coordinates); scroll_to, scroll_by
	cursor ?PreeditCursor // ime_set_compose
	lines  f32            // scroll_by_lines
}

// TextEdit.new returns an edit without payload, or a move with `extend`.
pub fn TextEdit.new(kind TextEditKind, extend bool) TextEdit {
	return TextEdit{
		kind:   kind
		extend: extend
	}
}

// TextEdit.insert inserts `text` at the caret (Bevy's `TextEdit::Insert`).
pub fn TextEdit.insert(text string) TextEdit {
	return TextEdit{
		kind: .insert
		text: text
	}
}

// TextEdit.at_point returns a point edit (`move_to_point`, the select-at-point
// kinds, `extend_selection_to_point`, `shift_click_extension`, `scroll_to`,
// `scroll_by`).
pub fn TextEdit.at_point(kind TextEditKind, point math.Vec2) TextEdit {
	return TextEdit{
		kind:  kind
		point: point
	}
}

// TextEdit.scroll_by_lines scrolls by `n` visual lines.
pub fn TextEdit.scroll_by_lines(n f32) TextEdit {
	return TextEdit{
		kind:  .scroll_by_lines
		lines: n
	}
}

// TextEdit.ime_set_compose sets (or with an empty `value` clears) the IME
// preedit.
pub fn TextEdit.ime_set_compose(value string, cursor ?PreeditCursor) TextEdit {
	return TextEdit{
		kind:   .ime_set_compose
		text:   value
		cursor: cursor
	}
}

// TextEdit.ime_commit inserts committed IME text.
pub fn TextEdit.ime_commit(value string) TextEdit {
	return TextEdit{
		kind: .ime_commit
		text: value
	}
}

// TextEdit.clear_ime_compose clears the IME preedit.
pub fn TextEdit.clear_ime_compose() TextEdit {
	return TextEdit.ime_set_compose('', none)
}

// is_destructive reports whether the edit changes the text rather than only
// the caret or the view.
pub fn (e TextEdit) is_destructive() bool {
	return e.kind in [.cut, .paste, .insert, .backspace, .backspace_word, .delete, .delete_word,
		.ime_set_compose, .ime_commit]
}

// CharFilter accepts or rejects one character (Bevy's `char_filter` closure).
pub type CharFilter = fn (c rune) bool

fn accepts_all(filter ?CharFilter, s string) bool {
	f := filter or { return true }
	for r in s.runes() {
		if !f(r) {
			return false
		}
	}
	return true
}

// apply applies the edit to the driver's editor and the viewport (Bevy's
// `TextEdit::apply`). A paste reads the clipboard at once; prefer queuing it on
// an `EditableText`.
pub fn (e TextEdit) apply(mut d PlainEditorDriver, mut viewport TextViewport, cursor_margin math.Vec2, mut cb clipboard.Clipboard, max_characters ?int, filter ?CharFilter) {
	match e.kind {
		.copy {
			if t := d.editor.selected_text() {
				cb.set_text(t) or {
					text_log.warn('Failed to write selection to clipboard: ${err.msg()}')
				}
			}
			return
		}
		.cut {
			if t := d.editor.selected_text() {
				if _ := cb.set_text(t) {
					d.delete()
				} else {
					text_log.warn('Failed to write selection to clipboard: ${err.msg()}')
				}
			}
		}
		.paste {
			mut read := cb.fetch_text()
			poll_and_apply_paste(mut read, mut d, max_characters, filter)
		}
		.insert {
			insert_filtered(mut d, e.text, max_characters, filter)
		}
		.backspace {
			d.backdelete()
		}
		.backspace_word {
			d.backdelete_word()
		}
		.delete {
			d.delete()
		}
		.delete_word {
			d.delete_word()
		}
		.left {
			if e.extend { d.select_left() } else { d.move_left() }
		}
		.right {
			if e.extend { d.select_right() } else { d.move_right() }
		}
		.word_left {
			if e.extend { d.select_word_left() } else { d.move_word_left() }
		}
		.word_right {
			if e.extend { d.select_word_right() } else { d.move_word_right() }
		}
		.up {
			if e.extend { d.select_up() } else { d.move_up() }
		}
		.down {
			if e.extend { d.select_down() } else { d.move_down() }
		}
		.text_start {
			if e.extend { d.select_to_text_start() } else { d.move_to_text_start() }
		}
		.text_end {
			if e.extend { d.select_to_text_end() } else { d.move_to_text_end() }
		}
		.hard_line_start {
			if e.extend { d.select_to_hard_line_start() } else { d.move_to_hard_line_start() }
		}
		.hard_line_end {
			if e.extend { d.select_to_hard_line_end() } else { d.move_to_hard_line_end() }
		}
		.line_start {
			if e.extend { d.select_to_line_start() } else { d.move_to_line_start() }
		}
		.line_end {
			if e.extend { d.select_to_line_end() } else { d.move_to_line_end() }
		}
		.collapse_selection {
			d.collapse_selection()
		}
		.select_all {
			d.select_all()
		}
		.select_all_if_collapsed {
			if d.editor.selection.is_collapsed() {
				d.select_all()
			}
		}
		.move_to_point {
			d.move_to_point(e.point.x, e.point.y)
			return
		}
		.select_word_at_point {
			d.select_word_at_point(e.point.x, e.point.y)
			return
		}
		.select_line_at_point {
			d.select_line_at_point(e.point.x, e.point.y)
			return
		}
		.select_hard_line_at_point {
			d.select_hard_line_at_point(e.point.x, e.point.y)
			return
		}
		.extend_selection_to_point {
			d.extend_selection_to_point(e.point.x, e.point.y)
			return
		}
		.shift_click_extension {
			d.shift_click_extension(e.point.x, e.point.y)
			return
		}
		.ime_set_compose {
			if e.text == '' {
				d.clear_compose()
			} else {
				c := e.cursor or { PreeditCursor{} }
				d.set_compose(e.text, if e.cursor != none {
					?TextRange(TextRange{c.anchor, c.focus})
				} else {
					none
				})
			}
		}
		.ime_commit {
			d.clear_compose()
			count := d.editor.text().runes().len + e.text.runes().len
			fits := if max := max_characters { count <= max } else { true }
			if accepts_all(filter, e.text) && fits {
				d.insert_or_replace_selection(e.text)
			}
		}
		.scroll_by_lines {
			d.refresh_layout()
			content := scroll_content_size(mut d)
			viewport.scroll_by_lines(e.lines, content, d.editor.layout.line_y_bounds())
			return
		}
		.scroll_to {
			d.refresh_layout()
			viewport.scroll_to(e.point, scroll_content_size(mut d))
			return
		}
		.scroll_by {
			d.refresh_layout()
			viewport.scroll_by(e.point, scroll_content_size(mut d))
			return
		}
	}
	reveal_cursor(mut d, mut viewport, cursor_margin)
}

fn scroll_content_size(mut d PlainEditorDriver) math.Vec2 {
	cmax := if r := cursor_reveal_rect(mut d) { r.max } else { math.vec2(0, 0) }
	p := d.layout()
	return math.vec2(max_f32(p.full_width, cmax.x), max_f32(p.height, cmax.y))
}

// zero_advance returns the advance of `0` in face `face_id` at `font_size`
// pixels, used to leave room for the next typed character.
pub fn (cx &FontCx) zero_advance(face_id u32, font_size f32) ?f32 {
	f := cx.face(face_id)?
	if f.glyph_index(`0`) == 0 || f.units_per_em <= 0 {
		return none
	}
	mut buf := harfbuzz.new_buffer() or { return none }
	defer {
		buf.free()
	}
	glyphs := buf.shape(f.hb, '0', 0, 1, direction: .ltr) or { return none }
	if glyphs.len == 0 {
		return none
	}
	return f32(glyphs[0].x_advance) * font_size / f32(f.units_per_em)
}

// cursor_reveal_rect returns the caret rectangle widened by the advance of
// `0` (Bevy's `cursor_reveal_rect`).
pub fn cursor_reveal_rect(mut d PlainEditorDriver) ?math.Rect {
	p := d.layout()
	pair := d.editor.selection.focus.logical_clusters(p)
	mut advance := f32(0)
	if c := pair.downstream_first() {
		run := p.runs[p.line_items[p.lines[c.path.line_index].item_start + c.path.run_index].index]
		advance = d.font_cx.zero_advance(run.face_id, run.font_size) or { 0.6 * run.font_size }
	} else {
		advance = 0.6 * d.editor.scale * d.editor.style.font_size
	}
	g := d.editor.cursor_geometry(advance)?
	return math.rect(g.x0, g.y0, g.x1, g.y1)
}

// reveal_cursor scrolls the viewport to show the caret (Bevy's
// `reveal_cursor`).
pub fn reveal_cursor(mut d PlainEditorDriver, mut viewport TextViewport, cursor_margin math.Vec2) {
	d.refresh_layout()
	caret := cursor_reveal_rect(mut d) or { return }
	p := d.layout()
	viewport.reveal_caret(caret, math.vec2(p.full_width, p.height), cursor_margin, p.line_y_bounds())
}

// InsertRejection is why `insert_filtered` refused an insertion.
enum InsertRejection {
	none
	char_filter
	max_length
}

// insert_filtered inserts `s` (replacing the selection) unless the filter
// rejects a character or the text would exceed `max_characters`.
fn insert_filtered(mut d PlainEditorDriver, s string, max_characters ?int, filter ?CharFilter) InsertRejection {
	if !accepts_all(filter, s) {
		return .char_filter
	}
	if max := max_characters {
		selected := if t := d.editor.selected_text() { t.runes().len } else { 0 }
		if max < d.editor.text().runes().len - selected + s.runes().len {
			return .max_length
		}
	}
	d.insert_or_replace_selection(s)
	return .none
}

// poll_and_apply_paste applies a clipboard read once it is ready; it returns
// false while the read is pending (Bevy's `poll_and_apply_paste`).
fn poll_and_apply_paste(mut read clipboard.ClipboardRead, mut d PlainEditorDriver, max_characters ?int, filter ?CharFilter) bool {
	res := read.poll_result() or { return false }
	t := res.get() or {
		text_log.warn('Failed to read clipboard for paste: ${err.msg()}')
		return true
	}
	if insert_filtered(mut d, t, max_characters, filter) == .char_filter {
		text_log.debug('Paste rejected: clipboard contents contained characters not allowed by the char filter.')
	}
	return true
}

// zero_advance_for_style returns the advance of `0` in the first face of
// `style`'s family stack that has it, at the style's font size (the font
// query of Bevy's `update_editable_text_content_size`).
pub fn (mut cx FontCx) zero_advance_for_style(style TextStyle) ?f32 {
	if cx.system.enabled {
		cx.ensure_system_families(style.families)
	}
	for f in cx.face_stack(style) {
		if a := cx.zero_advance(f.id, style.font_size) {
			return max_f32(a, 0)
		}
	}
	return none
}
