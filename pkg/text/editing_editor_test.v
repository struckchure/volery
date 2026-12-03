module text

import os

// Tests of the editing core (Parley's `PlainEditor`, `Cursor`, `Selection`
// and cluster navigation) with Fira Mono, whose glyphs all advance 0.6 em.

fn mono_cx() FontCx {
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	return cx
}

fn mono_editor(text string) PlainEditor {
	mut e := PlainEditor.new(20)
	e.set_style(TextStyle{
		families:  [FamilyName('Fira Mono')]
		font_size: 20
	})
	e.set_text(text)
	return e
}

fn test_insert_and_backspace() {
	mut cx := mono_cx()
	mut e := mono_editor('')
	mut d := e.driver(mut cx)
	d.insert_or_replace_selection('hello')
	assert e.text() == 'hello'
	assert e.raw_selection().focus.index == 5
	d.backdelete()
	assert e.text() == 'hell'
	assert e.raw_selection().focus.index == 4
	d.move_to_text_start()
	d.delete()
	assert e.text() == 'ell'
	assert e.raw_selection().focus.index == 0
	d.backdelete()
	assert e.text() == 'ell'
}

fn test_backspace_multibyte_char() {
	mut cx := mono_cx()
	mut e := mono_editor('aé')
	mut d := e.driver(mut cx)
	d.move_to_text_end()
	assert e.raw_selection().focus.index == 3
	d.backdelete()
	assert e.text() == 'a'
}

fn test_move_left_right_and_select() {
	mut cx := mono_cx()
	mut e := mono_editor('abc def')
	mut d := e.driver(mut cx)
	d.move_to_text_start()
	d.move_right()
	d.move_right()
	assert e.raw_selection().focus.index == 2
	d.select_right()
	d.select_right()
	s, t := e.raw_selection().text_range()
	assert s == 2 && t == 4
	assert e.selected_text() or { '' } == 'c '
	d.move_left()
	assert e.raw_selection().is_collapsed()
	assert e.raw_selection().focus.index == 2
	d.insert_or_replace_selection('X')
	assert e.text() == 'abXc def'
}

fn test_word_movement_and_deletion() {
	mut cx := mono_cx()
	mut e := mono_editor('hello brave world')
	mut d := e.driver(mut cx)
	d.move_to_text_start()
	d.move_word_right()
	assert e.raw_selection().focus.index == 5
	d.move_word_right()
	assert e.raw_selection().focus.index == 11
	d.move_word_left()
	assert e.raw_selection().focus.index == 6
	d.select_word_right()
	assert e.selected_text() or { '' } == 'brave'
	d.move_to_text_end()
	d.backdelete_word()
	assert e.text() == 'hello brave '
	d.move_to_text_start()
	d.delete_word()
	// UAX #29 also has a boundary before the space, as ICU's segmenter does.
	assert e.text() == ' brave '
}

fn test_hit_test_and_cursor_geometry() {
	mut cx := mono_cx()
	mut e := mono_editor('abcd')
	mut d := e.driver(mut cx)
	p := d.layout()
	adv := p.clusters[0].advance
	assert adv > 0
	// The left half of "c" puts the caret before it, the right half after.
	d.move_to_point(adv * 2.2, 5)
	assert e.raw_selection().focus.index == 2
	d.move_to_point(adv * 2.8, 5)
	assert e.raw_selection().focus.index == 3
	// Past the end of the line.
	d.move_to_point(adv * 50, 5)
	assert e.raw_selection().focus.index == 4
	g := e.cursor_geometry(2) or { panic('no caret') }
	assert g.x0 == adv * 4
	assert g.x1 == adv * 4 + 2
	assert g.y1 > g.y0
}

fn test_select_word_and_line_at_point() {
	mut cx := mono_cx()
	mut e := mono_editor('one two\nthree')
	mut d := e.driver(mut cx)
	p := d.layout()
	adv := p.clusters[0].advance
	h := p.lines[0].metrics.block_max_coord
	d.select_word_at_point(adv * 5, 2)
	assert e.selected_text() or { '' } == 'two'
	d.select_line_at_point(adv, h + 2)
	assert e.selected_text() or { '' } == 'three'
	d.select_hard_line_at_point(adv, 2)
	assert e.selected_text() or { '' } == 'one two'
	d.select_all()
	assert e.selected_text() or { '' } == 'one two\nthree'
}

fn test_multiline_up_down_and_line_ends() {
	mut cx := mono_cx()
	mut e := mono_editor('abcdef\nxy\nlmnopq')
	mut d := e.driver(mut cx)
	assert d.layout().lines.len == 3
	d.move_to_byte(4)
	d.move_down()
	// "xy" is shorter: the caret goes to its end, before the newline.
	assert e.raw_selection().focus.index == 9
	d.move_down()
	// The horizontal position is kept from the first line.
	assert e.raw_selection().focus.index == 14
	d.move_up()
	d.move_up()
	assert e.raw_selection().focus.index == 4
	d.move_to_line_end()
	assert e.raw_selection().focus.index == 6
	d.move_to_line_start()
	assert e.raw_selection().focus.index == 0
	d.move_to_text_end()
	assert e.raw_selection().focus.index == 16
	d.select_to_text_start()
	s, t := e.raw_selection().text_range()
	assert s == 0 && t == 16
	rects := e.selection_geometry()
	assert rects.len == 3
	assert rects[0].line == 0 && rects[2].line == 2
}

fn test_soft_wrap_lines_and_hard_line_ends() {
	mut cx := mono_cx()
	mut e := mono_editor('aaaa bbbb cccc')
	mut d := e.driver(mut cx)
	adv := d.layout().clusters[0].advance
	e.set_width(adv * 6)
	p := d.layout()
	assert p.lines.len == 3
	d.move_to_byte(7)
	d.move_to_line_start()
	assert e.raw_selection().focus.index == 5
	d.move_to_line_end()
	assert e.raw_selection().focus.index == 10
	d.move_to_hard_line_start()
	assert e.raw_selection().focus.index == 0
	d.move_to_hard_line_end()
	assert e.raw_selection().focus.index == 14
}

fn test_ime_compose() {
	mut cx := mono_cx()
	mut e := mono_editor('ab')
	mut d := e.driver(mut cx)
	d.move_to_text_end()
	d.set_compose('xyz', TextRange{3, 3})
	assert e.is_composing()
	assert e.raw_text() == 'abxyz'
	assert e.text() == 'ab'
	assert e.selected_text() == none
	d.clear_compose()
	assert !e.is_composing()
	assert e.text() == 'ab'
	assert e.raw_selection().focus.index == 2
	d.set_compose('q', none)
	assert e.cursor_geometry(1) == none
	d.finish_compose()
	assert e.text() == 'abq'
	assert e.cursor_geometry(1) != none
}

fn test_generation_changes_on_edit_and_move() {
	mut cx := mono_cx()
	mut e := mono_editor('abc')
	g0 := e.generation()
	mut d := e.driver(mut cx)
	d.refresh_layout()
	g1 := e.generation()
	assert g1 != g0
	d.move_to_text_end()
	g2 := e.generation()
	assert g2 != g1
	d.move_to_text_end()
	assert e.generation() == g2
}

fn test_rtl_visual_movement() {
	mut cx := mono_cx()
	cx.register_fonts(os.read_bytes(os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fixtures',
		'fonts', 'NotoSansArabic-subset.ttf')) or { panic(err) })
	mut e := mono_editor('')
	e.set_style(TextStyle{
		families:  [FamilyName('Noto Sans Arabic')]
		font_size: 20
	})
	// Three Arabic letters: visual order is reversed.
	e.set_text('ابت')
	mut d := e.driver(mut cx)
	p := d.layout()
	assert p.runs.len == 1 && p.runs[0].is_rtl()
	d.move_to_byte(0)
	// Moving left in right-to-left text goes forward in the text.
	d.move_left()
	assert e.raw_selection().focus.index == 2
	d.move_right()
	assert e.raw_selection().focus.index == 0
	// A click at the far left of the line lands at the logical end.
	d.move_to_point(0.5, 5)
	assert e.raw_selection().focus.index == 6
}

fn test_empty_text_cursor() {
	mut cx := mono_cx()
	mut e := mono_editor('')
	mut d := e.driver(mut cx)
	d.move_to_point(10, 10)
	assert e.raw_selection().focus.index == 0
	g := e.cursor_geometry(1) or { panic('no caret') }
	assert g.y1 > g.y0
	d.backdelete()
	d.delete()
	d.move_left()
	d.move_word_right()
	assert e.text() == ''
}
