module text

import volery.pkg.clipboard
import volery.pkg.color
import volery.pkg.color.palettes.tailwind
import volery.pkg.ecs
import volery.pkg.math

// Editable text, ported from Bevy 0.20 `bevy_text/src/editing.rs` (and
// `cursor.rs`): the `EditableText` component wraps a `PlainEditor` (Parley's,
// ported in editing_editor.v) and queues `TextEdit`s that `ApplyTextEdits`
// applies in `PostUpdate`. Input handling is in `volery.pkg.ui_widgets`
// (`TextInputPlugin`); UI layout and caret geometry in `volery.pkg.ui`.
// Differences: the blink period is seconds as an f32 (Bevy's `Duration`), the
// filter is an optional V fn (Bevy's `Arc<dyn Fn(char) -> bool>`), and clipboard
// reads are always ready (Volery has no web clipboard), so a paste never waits.

// EditableText is a plain-text input field (Bevy's `EditableText`). Queue edits
// with `queue_edit`; `ApplyTextEdits` applies them.
pub struct EditableText {
pub mut:
	// editor holds the text, its layout and the selection (Bevy's `editor`);
	// `PlainEditor.new(100)` as in Bevy, spelled as a literal (a static method in
	// a field default is not emitted by the pinned compiler).
	editor PlainEditor = PlainEditor{
		style:     TextStyle{
			font_size: 100
		}
		font_size: 100
	}
	// viewport is the visible part of the layout.
	viewport TextViewport
	// pending_edits are applied first in, first out.
	pending_edits []TextEdit
	// pending_paste is a paste waiting for the clipboard (never set on the
	// desktop, where reads are ready at once).
	pending_paste ?clipboard.ClipboardRead
	// cursor_margin is the caret reveal margin, a fraction of the viewport
	// size per axis (0 to 0.5).
	cursor_margin math.Vec2 = math.vec2(0.2, 0.2)
	// cursor_width is the caret width relative to the font size.
	cursor_width f32 = 0.2
	// cursor_blink_period is the caret blink period in seconds.
	cursor_blink_period f32 = 1
	// max_characters limits the number of characters; edits that would exceed it
	// are ignored (`set_text` is not limited).
	max_characters ?int
	// visible_lines sets the node height in lines.
	visible_lines ?f32 = f32(1)
	// visible_width sets the node width in advances of `0`.
	visible_width ?f32
	// allow_newlines lets Enter insert a newline.
	allow_newlines bool
}

// EditableText.new returns an input holding `initial_text`, the caret at its
// end.
pub fn EditableText.new(initial_text string) EditableText {
	mut t := EditableText{}
	t.editor.set_text(initial_text)
	t.queue_edit(TextEdit.new(.text_end, false))
	return t
}

// required supplies Bevy's required components.
pub fn (t EditableText) required() []ecs.Required {
	return [ecs.require(TextLayout{}), ecs.require(TextFont{}), ecs.require(TextColor{}),
		ecs.require(LineHeight{}), ecs.require(FontHinting.disabled),
		ecs.require(EditableTextGeneration{}), ecs.require(TextReadWriteMode.editable)]
}

// value returns the text, without IME preedit text.
pub fn (t &EditableText) value() string {
	return t.editor.text()
}

// queue_edit queues an edit for `ApplyTextEdits`.
pub fn (mut t EditableText) queue_edit(edit TextEdit) {
	t.pending_edits << edit
}

// apply_pending_edits applies the queued edits now (Bevy's
// `EditableText::apply_pending_edits`). A paste whose read is still pending
// holds back the edits after it until a later call.
pub fn (mut t EditableText) apply_pending_edits(mut cx FontCx, mut cb clipboard.Clipboard, filter ?CharFilter) {
	mut d := t.editor.driver(mut cx)
	if mut read := t.pending_paste {
		t.pending_paste = none
		gen := d.editor.generation()
		if !poll_and_apply_paste(mut read, mut d, t.max_characters, filter) {
			t.pending_paste = read
			return
		}
		if gen != d.editor.generation() {
			reveal_cursor(mut d, mut t.viewport, t.cursor_margin)
		}
	}
	edits := t.pending_edits.clone()
	t.pending_edits.clear()
	for i, edit in edits {
		if edit.kind == .paste {
			gen := d.editor.generation()
			mut read := cb.fetch_text()
			if !poll_and_apply_paste(mut read, mut d, t.max_characters, filter) {
				t.pending_paste = read
				t.pending_edits << edits[i + 1..]
				return
			}
			if gen != d.editor.generation() {
				reveal_cursor(mut d, mut t.viewport, t.cursor_margin)
			}
			continue
		}
		edit.apply(mut d, mut t.viewport, t.cursor_margin, mut cb, t.max_characters, filter)
	}
}

// clear empties the text and the queued edits and puts the caret at the start.
pub fn (mut t EditableText) clear() {
	t.editor.set_text('')
	t.pending_edits.clear()
	t.pending_paste = none
	t.queue_edit(TextEdit.new(.text_start, false))
}

// is_composing reports whether the IME is composing text for this input.
pub fn (t &EditableText) is_composing() bool {
	return t.editor.is_composing()
}

// EditableTextGeneration is the editor generation last written to
// `TextLayoutInfo` (Bevy's `EditableTextGeneration`); the editor starts at a
// different one, so the first layout always happens.
pub struct EditableTextGeneration {
pub mut:
	generation Generation
}

// EditableTextFilter accepts or rejects each inserted or pasted character
// (Bevy's `EditableTextFilter`); text already in the input is not checked.
pub struct EditableTextFilter {
pub:
	filter ?CharFilter
}

// EditableTextFilter.new returns a filter calling `f`.
pub fn EditableTextFilter.new(f CharFilter) EditableTextFilter {
	return EditableTextFilter{
		filter: f
	}
}

// TextReadWriteMode says whether the text can be edited (Bevy's
// `TextReadWriteMode`).
pub enum TextReadWriteMode {
	editable  // the default
	read_only // caret, selection and copy only
	static    // display only: no caret movement or selection
}

// TextEditChange is triggered on an `EditableText` whose editor generation
// changed after its edits were applied, also for caret moves (Bevy's
// `TextEditChange`).
pub struct TextEditChange {
pub:
	entity ecs.Entity
}

// EditableTextSystems is the system set applying edits (Bevy's
// `EditableTextSystems`).
pub enum EditableTextSystems {
	apply
}

// ApplyTextEdits applies every `EditableText`'s pending edits and triggers
// `TextEditChange` where the generation moved (Bevy's `apply_text_edits`).
pub struct ApplyTextEdits {
mut:
	world ecs.WorldAccess
}

fn (mut s ApplyTextEdits) run() ! {
	mut w := s.world.get_mut()
	et_id := w.register_component[EditableText]()
	if !w.contains_resource[FontCx]() {
		return
	}
	if !w.contains_resource[clipboard.Clipboard]() {
		w.init_resource[clipboard.Clipboard]()
	}
	mut cx_ref := w.resource_mut[FontCx]()
	mut cx := cx_ref.bypass()
	mut cb_ref := w.resource_mut[clipboard.Clipboard]()
	mut cb := cb_ref.bypass()
	mut changed := []ecs.Entity{}
	for e in w.entities_with_id(et_id) {
		et := w.get[EditableText](e) or { continue }
		if et.pending_edits.len > 0 || et.pending_paste != none {
			filter := if f := w.get[EditableTextFilter](e) { f.filter } else { ?CharFilter(none) }
			mut m := w.get_mut[EditableText](e) or { continue }
			mut t := m.get_mut()
			t.apply_pending_edits(mut cx, mut cb, filter)
		}
		gen := if g := w.get[EditableTextGeneration](e) { g.generation } else { Generation{} }
		now := w.get[EditableText](e) or { continue }
		if gen != now.editor.generation() {
			changed << e
		}
	}
	for e in changed {
		w.trigger(TextEditChange{e})
	}
}

// TextCursorStyle sets how the caret and selection of an `EditableText` are
// drawn (Bevy's `TextCursorStyle`); without it none are drawn.
pub struct TextCursorStyle {
pub:
	color                     color.Color = tailwind.slate_700
	selection_color           color.Color = tailwind.sky_300
	unfocused_selection_color color.Color = tailwind.sky_400
	selected_text_color       ?color.Color
	// selection_radius is the corner radius of selection rectangles relative
	// to their height, 0 to 0.5.
	selection_radius f32
}
