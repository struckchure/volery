module text

import volery.pkg.app
import volery.pkg.clipboard
import volery.pkg.ecs
import volery.pkg.math

// Bevy 0.20 `bevy_text/src/editing.rs` and `text_edit.rs` tests, plus checks
// of the queued edit path (filter, max characters, clipboard, the system).

fn mono_style(size f32) TextStyle {
	return TextStyle{
		families:  [FamilyName('Fira Mono')]
		font_size: size
	}
}

fn edit_after_clear(setup TextEdit, edit TextEdit) string {
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	mut cb := clipboard.Clipboard{}
	mut t := EditableText.new('hello world')
	t.editor.set_style(mono_style(100))
	t.queue_edit(setup)
	t.apply_pending_edits(mut cx, mut cb, none)
	t.clear()
	t.queue_edit(edit)
	t.apply_pending_edits(mut cx, mut cb, none)
	return t.value()
}

fn test_insert_after_clear_uses_a_fresh_cursor() {
	assert edit_after_clear(TextEdit.new(.text_end, false), TextEdit.insert('x')) == 'x'
}

fn test_delete_after_clear_ignores_the_old_selection() {
	assert edit_after_clear(TextEdit.new(.select_all, false), TextEdit.new(.backspace, false)) == ''
}

fn fira_editor(text string) (PlainEditor, FontCx) {
	mut e := PlainEditor.new(20)
	e.set_style(mono_style(20))
	e.set_text(text)
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	return e, cx
}

fn apply_edit(edit TextEdit, mut d PlainEditorDriver, mut v TextViewport) {
	mut cb := clipboard.Clipboard{}
	edit.apply(mut d, mut v, math.vec2(0, 0), mut cb, none, none)
}

fn test_scroll_right_includes_caret_reveal() {
	mut e, mut cx := fira_editor('A long line of text that can be scrolled horizontally.')
	mut d := e.driver(mut cx)
	mut v := TextViewport{
		size: math.vec2(40, 40)
	}
	apply_edit(TextEdit.new(.text_end, false), mut d, mut v)
	reveal := v.offset.x
	apply_edit(TextEdit.at_point(.scroll_by, math.vec2(-1000, 0)), mut d, mut v)
	assert v.offset.x == 0
	apply_edit(TextEdit.at_point(.scroll_by, math.vec2(1000, 0)), mut d, mut v)
	assert v.offset.x == reveal
}

fn test_cursor_navigation_reveals_cursor() {
	mut e, mut cx := fira_editor('A long line of text that can be scrolled horizontally.')
	mut d := e.driver(mut cx)
	mut v := TextViewport{
		size: math.vec2(40, 40)
	}
	apply_edit(TextEdit.at_point(.scroll_by, math.vec2(1000, 0)), mut d, mut v)
	assert v.offset.x > 0
	apply_edit(TextEdit.new(.text_start, false), mut d, mut v)
	assert v.offset.x == 0
}

fn test_reveal_cursor_on_right() {
	mut e, mut cx := fira_editor('A line of text')
	mut d := e.driver(mut cx)
	d.refresh_layout()
	mut v := TextViewport{
		size: math.vec2(d.layout().full_width, d.layout().height)
	}
	apply_edit(TextEdit.new(.text_end, false), mut d, mut v)
	caret_x := (d.editor.cursor_geometry(0) or { panic('no caret') }).x0
	assert v.offset.x > 0
	assert caret_x < v.rect().max.x
	v.clamp_inside(math.vec2(d.layout().full_width, d.layout().height))
	assert v.offset.x == 0
	reveal_cursor(mut d, mut v, math.vec2(0, 0))
	assert v.offset.x > 0
	assert caret_x < v.rect().max.x
}

fn test_empty_right_aligned_caret_is_scrolled_inside_view() {
	mut e, mut cx := fira_editor('')
	e.set_alignment(.right)
	e.set_width(100)
	mut d := e.driver(mut cx)
	mut v := TextViewport{
		size: math.vec2(100, 40)
	}
	apply_edit(TextEdit.new(.text_end, false), mut d, mut v)
	caret_x := (d.editor.cursor_geometry(0) or { panic('no caret') }).x0
	assert v.offset.x > 0
	assert caret_x < v.rect().max.x
}

fn test_filter_and_max_characters() {
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	mut cb := clipboard.Clipboard{}
	mut t := EditableText.new('12')
	t.editor.set_style(mono_style(20))
	t.max_characters = 4
	digits := fn (c rune) bool {
		return c >= `0` && c <= `9`
	}
	t.queue_edit(TextEdit.insert('3'))
	t.queue_edit(TextEdit.insert('a'))
	t.queue_edit(TextEdit.insert('45'))
	t.queue_edit(TextEdit.insert('4'))
	t.apply_pending_edits(mut cx, mut cb, digits)
	assert t.value() == '1234'
	t.queue_edit(TextEdit.new(.select_all, false))
	t.queue_edit(TextEdit.insert('9876'))
	t.apply_pending_edits(mut cx, mut cb, digits)
	assert t.value() == '9876'
}

fn test_copy_cut_paste_through_the_clipboard() {
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	mut cb := clipboard.Clipboard{}
	mut t := EditableText.new('hello world')
	t.editor.set_style(mono_style(20))
	t.queue_edit(TextEdit.new(.word_left, true))
	t.queue_edit(TextEdit.new(.cut, false))
	t.queue_edit(TextEdit.new(.text_start, false))
	t.queue_edit(TextEdit.new(.paste, false))
	t.apply_pending_edits(mut cx, mut cb, none)
	assert t.value() == 'worldhello '
	assert t.pending_edits.len == 0
	assert t.pending_paste == none
}

fn test_ime_edits_exclude_preedit_from_value() {
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	mut cb := clipboard.Clipboard{}
	mut t := EditableText.new('ab')
	t.editor.set_style(mono_style(20))
	t.queue_edit(TextEdit.ime_set_compose('ka', PreeditCursor{2, 2}))
	t.apply_pending_edits(mut cx, mut cb, none)
	assert t.is_composing()
	assert t.value() == 'ab'
	t.queue_edit(TextEdit.ime_commit('K'))
	t.apply_pending_edits(mut cx, mut cb, none)
	assert !t.is_composing()
	assert t.value() == 'abK'
	assert TextEdit.clear_ime_compose().is_destructive()
	assert !TextEdit.new(.left, true).is_destructive()
}

struct ChangeCount {
mut:
	n int
}

struct CountChanges {
mut:
	ev    ecs.On[TextEditChange]
	count ecs.ResMut[ChangeCount]
}

fn (mut o CountChanges) run() ! {
	o.count.get_mut().n++
}

fn test_apply_text_edits_system_triggers_change() {
	mut a := app.App.new()
	a.add_plugins(TextPlugin{})
	a.init_resource[ChangeCount]()
	a.add_observer(ecs.observer(CountChanges{}))
	mut w := a.world_mut()
	mut t := EditableText.new('hi')
	t.editor.set_style(mono_style(20))
	e := w.spawn(t)
	a.update()
	w = a.world_mut()
	assert (w.get[EditableText](e) or { panic('gone') }).value() == 'hi'
	assert (w.get_resource[ChangeCount]() or { panic('no count') }).n == 1
	mut m := w.get_mut[EditableText](e) or { panic('gone') }
	m.get_mut().queue_edit(TextEdit.insert('!'))
	a.update()
	w = a.world_mut()
	assert (w.get[EditableText](e) or { panic('gone') }).value() == 'hi!'
}
