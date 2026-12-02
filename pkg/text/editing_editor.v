module text

// A plain text editor, ported from Parley 0.11 `editing/editor.rs`
// (`PlainEditor`, `PlainEditorDriver`, `Generation`), without AccessKit.
// The layout is a `ShapedParagraph` built with `FontCx.shape`; the editor's
// single style is a `TextStyle` plus the line breaking, where Parley keeps a
// `StyleSet` of properties. `text` returns a joined string rather than
// Parley's `SplitString`, and the IME preedit is not underlined through a
// style: the UI layout draws its underline from `raw_compose` (as Bevy does).

// Generation changes whenever the editor's layout or selection does (Parley's
// `Generation`); compare it with a stored one to decide whether to redraw.
pub struct Generation {
pub:
	value u32
}

fn (g Generation) nudge() Generation {
	return Generation{g.value + 1}
}

// TextRange is a byte range `start..end`.
pub struct TextRange {
pub:
	start int
	end   int
}

// len returns the number of bytes.
pub fn (r TextRange) len() int {
	return r.end - r.start
}

// PlainEditor holds a text buffer, its layout and a selection, and applies
// edits to them (Parley's `PlainEditor`). Operations that need an up-to-date
// layout go through a `PlainEditorDriver` (`driver`).
pub struct PlainEditor {
mut:
	layout       ShapedParagraph
	buffer       string
	style        TextStyle
	linebreak    LineBreak
	selection    Selection
	compose      ?TextRange // the IME preedit, bytes of `buffer`
	show_cursor  bool = true
	width        ?f32
	font_size    f32        = 16
	scale        f32        = 1
	layout_dirty bool       = true
	alignment    Justify    = .start
	gen          Generation = Generation{1}
}

// PlainEditor.new returns an empty editor with a default font size of
// `font_size` logical pixels. The generation starts at 1 so that a consumer
// storing the default generation draws it once.
pub fn PlainEditor.new(font_size f32) PlainEditor {
	return PlainEditor{
		style:     TextStyle{
			font_size: font_size
		}
		font_size: font_size
	}
}

// PlainEditorDriver is a short-lived editor plus font context; it refreshes
// the layout as operations need it (Parley's `PlainEditorDriver`).
pub struct PlainEditorDriver {
pub mut:
	editor  &PlainEditor
	font_cx &FontCx
}

// driver returns a driver editing `e` with the fonts of `cx`.
pub fn (mut e PlainEditor) driver(mut cx FontCx) PlainEditorDriver {
	return PlainEditorDriver{
		editor:  unsafe { &e }
		font_cx: unsafe { &cx }
	}
}

fn is_char_boundary(s string, i int) bool {
	if i == 0 || i == s.len {
		return true
	}
	return i > 0 && i < s.len && s[i] & 0xc0 != 0x80
}

fn replace_range(s string, start int, end int, with string) string {
	return s[..start] + with + s[end..]
}

// --- Driver: edits (relayout) ---

// insert_or_replace_selection inserts `s` at the caret or replaces the
// selection with it.
pub fn (mut d PlainEditorDriver) insert_or_replace_selection(s string) {
	d.editor.replace_selection(mut d.font_cx, s)
}

// delete_selection deletes the selection.
pub fn (mut d PlainEditorDriver) delete_selection() {
	d.insert_or_replace_selection('')
}

// delete_bytes_before_selection deletes `len` bytes before the selection and
// moves the selection back by as many bytes; no-op when the range does not
// start on a character boundary.
pub fn (mut d PlainEditorDriver) delete_bytes_before_selection(len int) {
	old := d.editor.selection
	sel_start, _ := old.text_range()
	start := max_int(sel_start - len, 0)
	if start == sel_start || !is_char_boundary(d.editor.buffer, start) {
		return
	}
	n := sel_start - start
	d.editor.buffer = replace_range(d.editor.buffer, start, sel_start, '')
	d.editor.update_compose_for_replaced_range(TextRange{start, sel_start}, 0)
	d.update_layout()
	anchor_aff, focus_aff := if old.is_collapsed() {
		Affinity.downstream, Affinity.downstream
	} else {
		old.anchor.affinity, old.focus.affinity
	}
	d.editor.set_selection(Selection.new(Cursor.from_byte_index(&d.editor.layout, old.anchor.index - n,
		anchor_aff), Cursor.from_byte_index(&d.editor.layout, old.focus.index - n, focus_aff)))
}

// delete_bytes_after_selection deletes `len` bytes after the selection; no-op
// when the range does not end on a character boundary.
pub fn (mut d PlainEditorDriver) delete_bytes_after_selection(len int) {
	_, sel_end := d.editor.selection.text_range()
	end := min_int(sel_end + len, d.editor.buffer.len)
	if end == sel_end || !is_char_boundary(d.editor.buffer, end) {
		return
	}
	d.editor.buffer = replace_range(d.editor.buffer, sel_end, end, '')
	d.editor.update_compose_for_replaced_range(TextRange{sel_end, end}, 0)
	d.update_layout()
}

// delete deletes the selection or the next cluster (the Delete key).
pub fn (mut d PlainEditorDriver) delete() {
	if !d.editor.selection.is_collapsed() {
		d.delete_selection()
		return
	}
	pair := d.editor.selection.focus.logical_clusters(&d.editor.layout)
	if c := pair.second {
		if c.text_end > c.text_start {
			d.editor.buffer = replace_range(d.editor.buffer, c.text_start, c.text_end, '')
			d.editor.update_compose_for_replaced_range(TextRange{c.text_start, c.text_end},
				0)
			d.update_layout()
		}
	}
}

// delete_word deletes the selection or up to the next word boundary.
pub fn (mut d PlainEditorDriver) delete_word() {
	if !d.editor.selection.is_collapsed() {
		d.delete_selection()
		return
	}
	focus := d.editor.selection.focus
	start := focus.index
	end := focus.next_logical_word(&d.editor.layout).index
	if start <= end && end <= d.editor.buffer.len && is_char_boundary(d.editor.buffer, start)
		&& is_char_boundary(d.editor.buffer, end) {
		d.editor.buffer = replace_range(d.editor.buffer, start, end, '')
		d.editor.update_compose_for_replaced_range(TextRange{start, end}, 0)
		d.update_layout()
		d.editor.set_selection(Selection.collapsed(Cursor.from_byte_index(&d.editor.layout,
			start, .downstream)))
	}
}

// backdelete deletes the selection or the previous character (the whole
// cluster for a newline or an emoji): the Backspace key.
pub fn (mut d PlainEditorDriver) backdelete() {
	if !d.editor.selection.is_collapsed() {
		d.delete_selection()
		return
	}
	pair := d.editor.selection.focus.logical_clusters(&d.editor.layout)
	c := pair.first or { return }
	end := c.text_end
	if end > d.editor.buffer.len {
		return
	}
	mut start := c.text_start
	if !(c.is_hard_line_break() || is_emoji(d.editor.buffer[c.text_start..end])) {
		if end == 0 {
			return
		}
		start = end - 1
		for start > 0 && d.editor.buffer[start] & 0xc0 == 0x80 {
			start--
		}
	}
	d.editor.buffer = replace_range(d.editor.buffer, start, end, '')
	d.editor.update_compose_for_replaced_range(TextRange{start, end}, 0)
	d.update_layout()
	d.editor.set_selection(Selection.collapsed(Cursor.from_byte_index(&d.editor.layout,
		start, .downstream)))
}

// backdelete_word deletes the selection or back to the previous word boundary.
pub fn (mut d PlainEditorDriver) backdelete_word() {
	if !d.editor.selection.is_collapsed() {
		d.delete_selection()
		return
	}
	focus := d.editor.selection.focus
	end := focus.index
	start := focus.previous_logical_word(&d.editor.layout).index
	if start <= end && end <= d.editor.buffer.len && is_char_boundary(d.editor.buffer, start)
		&& is_char_boundary(d.editor.buffer, end) {
		d.editor.buffer = replace_range(d.editor.buffer, start, end, '')
		d.editor.update_compose_for_replaced_range(TextRange{start, end}, 0)
		d.update_layout()
		d.editor.set_selection(Selection.collapsed(Cursor.from_byte_index(&d.editor.layout,
			start, .downstream)))
	}
}

// is_emoji approximates Parley's per-cluster emoji flag: an emoji
// presentation selector, a joiner or keycap, or a pictographic first character.
fn is_emoji(s string) bool {
	runes := s.runes()
	if runes.len == 0 {
		return false
	}
	for r in runes {
		if u32(r) in [u32(0xfe0f), 0x200d, 0x20e3] {
			return true
		}
	}
	c := u32(runes[0])
	return (c >= 0x1f000 && c <= 0x1faff) || (c >= 0x2600 && c <= 0x27bf)
		|| (c >= 0x2b00 && c <= 0x2bff)
}

// --- Driver: IME ---

// set_compose sets the IME preedit text, replacing the selection when it
// starts composing; `cursor` is the selection within the preedit (bytes), or
// none to hide the caret.
pub fn (mut d PlainEditorDriver) set_compose(text string, cursor ?TextRange) {
	mut start := 0
	if pr := d.editor.compose {
		d.editor.buffer = replace_range(d.editor.buffer, pr.start, pr.end, text)
		start = pr.start
	} else {
		s, e := d.editor.selection.text_range()
		d.editor.buffer = replace_range(d.editor.buffer, s, e, text)
		start = s
	}
	d.editor.compose = TextRange{start, start + text.len}
	d.editor.show_cursor = cursor != none
	d.update_layout()
	c := cursor or { TextRange{} }
	d.editor.set_selection(Selection.new(d.editor.cursor_at(start + c.start), d.editor.cursor_at(start +
		c.end)))
}

// set_compose_byte_range marks bytes `start..end` as the preedit; no-op off
// character boundaries.
pub fn (mut d PlainEditorDriver) set_compose_byte_range(start int, end int) {
	if is_char_boundary(d.editor.buffer, start) && is_char_boundary(d.editor.buffer, end) {
		d.editor.compose = TextRange{start, end}
		d.update_layout()
	}
}

// clear_compose removes the preedit text and puts the caret where it began.
pub fn (mut d PlainEditorDriver) clear_compose() {
	pr := d.editor.compose or { return }
	d.editor.compose = none
	d.editor.buffer = replace_range(d.editor.buffer, pr.start, pr.end, '')
	d.editor.show_cursor = true
	d.update_layout()
	d.editor.set_selection(Selection.collapsed(d.editor.cursor_at(pr.start)))
}

// finish_compose commits the preedit text as typed text.
pub fn (mut d PlainEditorDriver) finish_compose() {
	if d.editor.compose != none {
		d.editor.compose = none
		d.editor.show_cursor = true
		d.update_layout()
	}
}

// --- Driver: cursor movement ---

fn (mut d PlainEditorDriver) set(s Selection) {
	d.editor.set_selection(s)
}

// move_to_point moves the caret to the cluster boundary nearest the point.
pub fn (mut d PlainEditorDriver) move_to_point(x f32, y f32) {
	d.refresh_layout()
	d.set(Selection.from_point(&d.editor.layout, x, y))
}

// move_to_byte moves the caret to byte `index`; no-op off a character
// boundary.
pub fn (mut d PlainEditorDriver) move_to_byte(index int) {
	if is_char_boundary(d.editor.buffer, index) {
		d.refresh_layout()
		d.set(Selection.collapsed(d.editor.cursor_at(index)))
	}
}

// move_to_text_start moves the caret to the start of the text.
pub fn (mut d PlainEditorDriver) move_to_text_start() {
	d.refresh_layout()
	d.set(d.editor.selection.move_lines(&d.editor.layout, min_int_value, false))
}

// move_to_hard_line_start moves the caret after the previous newline.
pub fn (mut d PlainEditorDriver) move_to_hard_line_start() {
	d.refresh_layout()
	d.set(d.editor.selection.hard_line_start(&d.editor.layout, false))
}

// move_to_line_start moves the caret to the start of the visual line.
pub fn (mut d PlainEditorDriver) move_to_line_start() {
	d.refresh_layout()
	d.set(d.editor.selection.line_start(&d.editor.layout, false))
}

// move_to_text_end moves the caret to the end of the text.
pub fn (mut d PlainEditorDriver) move_to_text_end() {
	d.refresh_layout()
	d.set(d.editor.selection.move_lines(&d.editor.layout, max_int_value, false))
}

// move_to_hard_line_end moves the caret before the next newline.
pub fn (mut d PlainEditorDriver) move_to_hard_line_end() {
	d.refresh_layout()
	d.set(d.editor.selection.hard_line_end(&d.editor.layout, false))
}

// move_to_line_end moves the caret to the end of the visual line.
pub fn (mut d PlainEditorDriver) move_to_line_end() {
	d.refresh_layout()
	d.set(d.editor.selection.line_end(&d.editor.layout, false))
}

// move_up moves the caret up a line, keeping its horizontal position.
pub fn (mut d PlainEditorDriver) move_up() {
	d.refresh_layout()
	d.set(d.editor.selection.previous_line(&d.editor.layout, false))
}

// move_down moves the caret down a line, keeping its horizontal position.
pub fn (mut d PlainEditorDriver) move_down() {
	d.refresh_layout()
	d.set(d.editor.selection.next_line(&d.editor.layout, false))
}

// move_left moves the caret one cluster left in visual order.
pub fn (mut d PlainEditorDriver) move_left() {
	d.refresh_layout()
	d.set(d.editor.selection.previous_visual(&d.editor.layout, false))
}

// move_right moves the caret one cluster right in visual order.
pub fn (mut d PlainEditorDriver) move_right() {
	d.refresh_layout()
	d.set(d.editor.selection.next_visual(&d.editor.layout, false))
}

// move_word_left moves the caret to the previous word boundary on the left.
pub fn (mut d PlainEditorDriver) move_word_left() {
	d.refresh_layout()
	d.set(d.editor.selection.previous_visual_word(&d.editor.layout, false))
}

// move_word_right moves the caret to the next word boundary on the right.
pub fn (mut d PlainEditorDriver) move_word_right() {
	d.refresh_layout()
	d.set(d.editor.selection.next_visual_word(&d.editor.layout, false))
}

// select_all selects the whole text.
pub fn (mut d PlainEditorDriver) select_all() {
	d.refresh_layout()
	d.set(Selection.from_byte_index(&d.editor.layout, 0, .downstream).move_lines(&d.editor.layout,
		max_int_value, true))
}

// collapse_selection turns the selection into a caret at its focus.
pub fn (mut d PlainEditorDriver) collapse_selection() {
	d.set(d.editor.selection.collapse())
}

// select_to_text_start extends the selection to the start of the text.
pub fn (mut d PlainEditorDriver) select_to_text_start() {
	d.refresh_layout()
	d.set(d.editor.selection.move_lines(&d.editor.layout, min_int_value, true))
}

// select_to_hard_line_start extends the selection to after the previous
// newline.
pub fn (mut d PlainEditorDriver) select_to_hard_line_start() {
	d.refresh_layout()
	d.set(d.editor.selection.hard_line_start(&d.editor.layout, true))
}

// select_to_line_start extends the selection to the start of the visual line.
pub fn (mut d PlainEditorDriver) select_to_line_start() {
	d.refresh_layout()
	d.set(d.editor.selection.line_start(&d.editor.layout, true))
}

// select_to_text_end extends the selection to the end of the text.
pub fn (mut d PlainEditorDriver) select_to_text_end() {
	d.refresh_layout()
	d.set(d.editor.selection.move_lines(&d.editor.layout, max_int_value, true))
}

// select_to_hard_line_end extends the selection to before the next newline.
pub fn (mut d PlainEditorDriver) select_to_hard_line_end() {
	d.refresh_layout()
	d.set(d.editor.selection.hard_line_end(&d.editor.layout, true))
}

// select_to_line_end extends the selection to the end of the visual line.
pub fn (mut d PlainEditorDriver) select_to_line_end() {
	d.refresh_layout()
	d.set(d.editor.selection.line_end(&d.editor.layout, true))
}

// select_up extends the selection up a line.
pub fn (mut d PlainEditorDriver) select_up() {
	d.refresh_layout()
	d.set(d.editor.selection.previous_line(&d.editor.layout, true))
}

// select_down extends the selection down a line.
pub fn (mut d PlainEditorDriver) select_down() {
	d.refresh_layout()
	d.set(d.editor.selection.next_line(&d.editor.layout, true))
}

// select_left extends the selection one cluster left.
pub fn (mut d PlainEditorDriver) select_left() {
	d.refresh_layout()
	d.set(d.editor.selection.previous_visual(&d.editor.layout, true))
}

// select_right extends the selection one cluster right.
pub fn (mut d PlainEditorDriver) select_right() {
	d.refresh_layout()
	d.set(d.editor.selection.next_visual(&d.editor.layout, true))
}

// select_word_left extends the selection to the previous word boundary.
pub fn (mut d PlainEditorDriver) select_word_left() {
	d.refresh_layout()
	d.set(d.editor.selection.previous_visual_word(&d.editor.layout, true))
}

// select_word_right extends the selection to the next word boundary.
pub fn (mut d PlainEditorDriver) select_word_right() {
	d.refresh_layout()
	d.set(d.editor.selection.next_visual_word(&d.editor.layout, true))
}

// select_word_at_point selects the word at the point.
pub fn (mut d PlainEditorDriver) select_word_at_point(x f32, y f32) {
	d.refresh_layout()
	d.set(Selection.word_from_point(&d.editor.layout, x, y))
}

// select_line_at_point selects the visual line at the point.
pub fn (mut d PlainEditorDriver) select_line_at_point(x f32, y f32) {
	d.refresh_layout()
	d.set(Selection.line_from_point(&d.editor.layout, x, y))
}

// select_hard_line_at_point selects the text between the newlines around
// the point.
pub fn (mut d PlainEditorDriver) select_hard_line_at_point(x f32, y f32) {
	d.refresh_layout()
	d.set(Selection.hard_line_from_point(&d.editor.layout, x, y))
}

// extend_selection_to_point moves the focus to the point, keeping a word or
// line selection's granularity.
pub fn (mut d PlainEditorDriver) extend_selection_to_point(x f32, y f32) {
	d.refresh_layout()
	d.set(d.editor.selection.extend_to_point(&d.editor.layout, x, y))
}

// shift_click_extension moves the focus to the point.
pub fn (mut d PlainEditorDriver) shift_click_extension(x f32, y f32) {
	d.refresh_layout()
	d.set(d.editor.selection.shift_click_extension(&d.editor.layout, x, y))
}

// extend_selection_to_byte moves the focus to byte `index`.
pub fn (mut d PlainEditorDriver) extend_selection_to_byte(index int) {
	if is_char_boundary(d.editor.buffer, index) {
		d.refresh_layout()
		d.set(d.editor.selection.extend(d.editor.cursor_at(index)))
	}
}

// select_byte_range selects bytes `start..end`.
pub fn (mut d PlainEditorDriver) select_byte_range(start int, end int) {
	if is_char_boundary(d.editor.buffer, start) && is_char_boundary(d.editor.buffer, end) {
		d.refresh_layout()
		d.set(Selection.new(d.editor.cursor_at(start), d.editor.cursor_at(end)))
	}
}

// layout returns the up-to-date layout.
pub fn (mut d PlainEditorDriver) layout() &ShapedParagraph {
	d.refresh_layout()
	return &d.editor.layout
}

// refresh_layout lays the text out again if it changed.
pub fn (mut d PlainEditorDriver) refresh_layout() {
	d.editor.refresh_layout(mut d.font_cx)
}

fn (mut d PlainEditorDriver) update_layout() {
	d.editor.update_layout(mut d.font_cx)
}

// --- Editor ---

// raw_selection returns the selection; its indices count the preedit text.
pub fn (e &PlainEditor) raw_selection() Selection {
	return e.selection
}

// raw_compose returns the IME preedit range, if composing.
pub fn (e &PlainEditor) raw_compose() ?TextRange {
	return e.compose
}

// selected_text returns the selected text, none for a caret or while
// composing.
pub fn (e &PlainEditor) selected_text() ?string {
	if e.is_composing() || e.selection.is_collapsed() {
		return none
	}
	s, t := e.selection.text_range()
	if t > e.buffer.len {
		return none
	}
	return e.buffer[s..t]
}

// selection_geometry returns the selection's rectangles and their lines.
pub fn (e &PlainEditor) selection_geometry() []SelectionRect {
	return e.selection.geometry(&e.layout)
}

// cursor_geometry returns the caret rectangle `size` wide, none when the IME
// hides the caret.
pub fn (e &PlainEditor) cursor_geometry(size f32) ?BoundingBox {
	if !e.show_cursor {
		return none
	}
	return e.selection.focus.geometry(&e.layout, size)
}

// ime_cursor_area returns the area around the text being edited, for the IME
// candidate window: the preedit, or the selection on the focused line,
// widened by about three characters each side.
pub fn (e &PlainEditor) ime_cursor_area() BoundingBox {
	mut area := BoundingBox{}
	mut focus := e.selection.focus
	if pr := e.compose {
		sel := Selection.new(e.cursor_at(pr.start), e.cursor_at(pr.end))
		rects := sel.geometry(&e.layout)
		if rects.len > 0 {
			area = rects[0].rect
			for r in rects[1..] {
				area = area.union(r.rect)
			}
		} else {
			area = sel.focus.geometry(&e.layout, 0)
		}
		focus = sel.focus
	} else {
		fg := e.selection.focus.geometry(&e.layout, 0)
		area = fg
		for r in e.selection.geometry(&e.layout) {
			if r.rect.y0 == fg.y0 {
				area = area.union(r.rect)
			}
		}
	}
	pair := focus.logical_clusters(&e.layout)
	font_size := if c := pair.second {
		e.layout.runs[e.layout.line_items[e.layout.lines[c.path.line_index].item_start + c.path.run_index].index].font_size
	} else if c := pair.first {
		e.layout.runs[e.layout.line_items[e.layout.lines[c.path.line_index].item_start + c.path.run_index].index].font_size
	} else {
		e.font_size * e.scale
	}
	inflate := 3 * 0.6 * font_size
	editor_width := e.width or { max_f32_value }
	return BoundingBox{max_f32(area.x0 - inflate, 0), area.y0, min_f32(area.x1 + inflate, editor_width), area.y1}
}

const max_f32_value = f32(3.4028234663852886e+38)
const min_int_value = -0x7fffffff - 1

// text returns the text without the IME preedit.
pub fn (e &PlainEditor) text() string {
	if pr := e.compose {
		return e.buffer[..pr.start] + e.buffer[pr.end..]
	}
	return e.buffer
}

// raw_text returns the text including the IME preedit.
pub fn (e &PlainEditor) raw_text() string {
	return e.buffer
}

// generation returns the current generation.
pub fn (e &PlainEditor) generation() Generation {
	return e.gen
}

// set_text replaces the whole text.
pub fn (mut e PlainEditor) set_text(s string) {
	e.buffer = s
	e.layout_dirty = true
	e.compose = none
}

// set_width sets the wrapping width in layout (physical) pixels; none does
// not wrap.
pub fn (mut e PlainEditor) set_width(width ?f32) {
	e.width = width
	e.layout_dirty = true
}

// set_alignment sets the line alignment.
pub fn (mut e PlainEditor) set_alignment(alignment Justify) {
	e.alignment = alignment
	e.layout_dirty = true
}

// set_scale sets the scale factor from logical to layout pixels.
pub fn (mut e PlainEditor) set_scale(scale f32) {
	e.scale = scale
	e.layout_dirty = true
}

// get_scale returns the scale factor.
pub fn (e &PlainEditor) get_scale() f32 {
	return e.scale
}

// get_font_size returns the default font size given to `new`.
pub fn (e &PlainEditor) get_font_size() f32 {
	return e.font_size
}

// set_style replaces the editor's style (Parley's `edit_styles`, whose
// `StyleSet` V's read-only `TextStyle` fields replace); the layout is redone.
pub fn (mut e PlainEditor) set_style(style TextStyle) {
	e.style = style
	e.layout_dirty = true
}

// get_styles returns the editor's style.
pub fn (e &PlainEditor) get_styles() TextStyle {
	return e.style
}

// set_linebreak sets the line breaking (Parley's word break, overflow wrap
// and text wrap style properties).
pub fn (mut e PlainEditor) set_linebreak(lb LineBreak) {
	e.linebreak = lb
	e.layout_dirty = true
}

// is_composing reports whether the IME is composing.
pub fn (e &PlainEditor) is_composing() bool {
	return e.compose != none
}

// layout returns the layout, refreshed if needed.
pub fn (mut e PlainEditor) layout(mut cx FontCx) &ShapedParagraph {
	e.refresh_layout(mut cx)
	return &e.layout
}

// try_layout returns the layout if it is up to date.
pub fn (e &PlainEditor) try_layout() ?&ShapedParagraph {
	if e.layout_dirty {
		return none
	}
	return &e.layout
}

// refresh_layout lays the text out again if it changed.
pub fn (mut e PlainEditor) refresh_layout(mut cx FontCx) {
	if e.layout_dirty {
		e.update_layout(mut cx)
	}
}

fn (e &PlainEditor) cursor_at(index int) Cursor {
	if index >= e.buffer.len {
		return Cursor.from_byte_index(&e.layout, e.buffer.len, .upstream)
	}
	return Cursor.from_byte_index(&e.layout, index, .downstream)
}

fn (mut e PlainEditor) update_compose_for_replaced_range(old TextRange, new_len int) {
	if new_len == old.len() {
		return
	}
	compose := e.compose or { return }
	if compose.end <= old.start {
		return
	}
	if compose.start >= old.end {
		diff := new_len - old.len()
		e.compose = TextRange{compose.start + diff, compose.end + diff}
		return
	}
	if new_len < old.len() {
		if compose.start >= old.start + new_len {
			e.compose = none
			return
		}
		e.compose = TextRange{compose.start, min_int(compose.end, old.start + new_len)}
	}
}

fn (mut e PlainEditor) replace_selection(mut cx FontCx, s string) {
	start, end := e.selection.text_range()
	e.buffer = replace_range(e.buffer, start, end, s)
	e.update_compose_for_replaced_range(TextRange{start, end}, s.len)
	e.update_layout(mut cx)
	affinity := if s.ends_with('\n') || s.ends_with('\r') || s.ends_with(' ')
		|| s.ends_with(' ') {
		Affinity.downstream
	} else {
		Affinity.upstream
	}
	e.set_selection(Selection.collapsed(Cursor.from_byte_index(&e.layout, start + s.len,
		affinity)))
}

// set_selection updates the selection and nudges the generation when the
// anchor or focus changed.
fn (mut e PlainEditor) set_selection(s Selection) {
	if s.focus != e.selection.focus || s.anchor != e.selection.anchor {
		e.gen = e.gen.nudge()
	}
	e.selection = s
}

fn (mut e PlainEditor) update_layout(mut cx FontCx) {
	e.layout = cx.shape(
		text:      e.buffer
		styles:    [e.style]
		ranges:    [StyleRange{0, e.buffer.len, 0}]
		scale:     e.scale
		linebreak: e.linebreak
	) or {
		text_log.warn('cannot lay out editable text: ${err.msg()}')
		ShapedParagraph{
			scale:    e.scale
			text_len: e.buffer.len
		}
	}
	e.layout.break_lines(e.width)
	e.layout.align(e.alignment)
	e.selection = e.selection.refresh(&e.layout)
	e.layout_dirty = false
	e.gen = e.gen.nudge()
}
