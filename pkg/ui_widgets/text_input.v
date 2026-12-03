module ui_widgets

import volery.pkg.a11y
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.ui
import volery.pkg.window

// The headless text input, ported from Bevy 0.20
// `bevy_ui_widgets/src/text_input.rs`: keyboard, pointer, IME, focus and
// autoscroll handling that queue `text.TextEdit`s on a focused
// `text.EditableText` (applied by `text.ApplyTextEdits`). Observers take
// params; the systems are exclusive (world access) and read messages with a
// local cursor. Differences from Bevy: V has no `register_required_components`,
// so `TextInput` itself requires the UI components Bevy registers on
// `EditableText` (`Node`, `TextNodeFlags`, `ContentSize`,
// `EditableTextContentSizeState`); macOS shortcuts are chosen at compile time
// (Volery has no web target).

const mod_none = u8(0)
const mod_super = u8(1)
const mod_ctrl = u8(2)
const mod_alt = u8(4)
const mod_shift = u8(8)

// Autoscroll speed is proportional to the input size; the maximum speed is
// reached at half the input size outside it.
const autoscroll_base_speed = f32(0.75)
const autoscroll_max_speed = f32(2.0)
const autoscroll_ramp_distance = f32(0.5)

fn mac_host() bool {
	$if macos {
		return true
	} $else {
		return false
	}
}

// TextInput is an editable text widget (Bevy's `TextInput`).
pub struct TextInput {}

// required supplies `EditableText`, its accessibility node (role text input)
// and the UI components Bevy registers as required by `EditableText`.
pub fn (t TextInput) required() []ecs.Required {
	return [ecs.require(text.EditableText{}), ecs.require(a11y.AccessibilityNode{
		role: .text_input
	}), ecs.require(ui.Node{}), ecs.require(ui.TextNodeFlags{}), ecs.require(ui.ContentSize{}),
		ecs.require(ui.EditableTextContentSizeState{})]
}

// SelectAllOnFocus makes a text input select all its text when focused; after
// a pointer press, only on release and only if nothing got selected (Bevy's
// `SelectAllOnFocus`).
pub struct SelectAllOnFocus {}

// QueuedSelectAll is the input waiting for a pointer release to select all
// (Bevy's `QueuedSelectAll`).
pub struct QueuedSelectAll {
pub mut:
	entity ?ecs.Entity
}

// ImeSystems are the IME system sets of `TextInputPlugin` (Bevy's
// `ImeSystems`).
pub enum ImeSystems {
	toggle_window_ime_input // PreUpdate
	handle_events           // PreUpdate
	update_position         // PostUpdate
}

// TextInputPlugin adds the text input observers and systems (Bevy's
// `TextInputPlugin`).
pub struct TextInputPlugin {}

// build adds the resource, observers and systems.
pub fn (p TextInputPlugin) build(mut a app.App) {
	a.init_resource[QueuedSelectAll]()
	a.add_observer(ecs.observer(TextInputOnKeyboardInput{}))
	a.add_observer(ecs.observer(TextInputOnPointerDrag{}))
	a.add_observer(ecs.observer(TextInputOnPointerPress{}))
	a.add_observer(ecs.observer(TextInputOnFocusLost{}))
	a.add_observer(ecs.observer(TextInputOnFocusSelectAll{}))
	toggle := ecs.set(ImeSystems.toggle_window_ime_input)
	handle := ecs.set(ImeSystems.handle_events)
	a.configure_sets(app.pre_update, ecs.chain_sets([toggle, handle]))
	a.add_systems(app.pre_update, ecs.system(ListenForImeInputWhenTextInputFocused{}).in_set(toggle)
		.after(ecs.set(input.InputSystems{})).after(ecs.set(input_focus.InputFocusSystems.dispatch)))
	a.add_systems(app.pre_update, ecs.system(TextInputOnImeInput{}).in_set(handle).after(ecs.set(input.InputSystems{}))
		.after(ecs.set(input_focus.InputFocusSystems.dispatch)))
	a.add_systems(app.post_update, ecs.system(UpdateImePosition{}).in_set(ecs.set(ImeSystems.update_position))
		.in_set(ecs.set(ui.UiSystems.post_layout)).after(ecs.system_set[ui.UpdateEditableTextLayout]()))
	a.add_systems(app.post_update, ecs.system(TextInputAutoscroll{}).after(ecs.system_set[ui.SyncEditableTextViewports]())
		.before(ecs.set(text.EditableTextSystems.apply)))
	a.add_systems(app.post_update, ecs.system(ApplyQueuedSelectAll{}).in_set(ecs.set(ui.UiSystems.post_layout))
		.before(ecs.system_set[ui.UpdateEditableTextLayout]()))
}

// matches_edit_shortcut reports whether a key press is the editing shortcut
// `character` (like the C of Ctrl+C): the layout's character when it is ASCII,
// else the physical key (Bevy's `matches_edit_shortcut`).
fn matches_edit_shortcut(k input.KeyboardInput, character string, code input.KeyCode) bool {
	if k.logical_key.name != .character {
		return false
	}
	c := k.logical_key.text
	if c.bytes().all(it < 0x80) {
		return c.to_lower() == character
	}
	return k.key_code == code
}

fn key_pressed(keys ecs.Res[input.ButtonInput[input.Key]], name input.NamedKey) bool {
	b := keys.opt() or { return false }
	return b.pressed(input.Key.named(name))
}

struct TextInputEditItem {
	mode     &text.TextReadWriteMode
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[TextInput]
mut:
	et &text.EditableText
}

struct TextInputOnKeyboardInput {
mut:
	ev    ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q     ecs.Query[TextInputEditItem]
	focus ecs.ResMut[input_focus.InputFocus]    @[optional]
	keys  ecs.Res[input.ButtonInput[input.Key]] @[optional]
}

// run maps a key press on the focused input to a `TextEdit` (Bevy's
// `on_focused_keyboard_input`).
fn (mut o TextInputOnKeyboardInput) run() ! {
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	// While the IME composes, every key belongs to it (also Tab).
	if item.et.is_composing() {
		o.ev.propagate(false)
		return
	}
	k := o.ev.event().input
	mods := (if key_pressed(o.keys, .super) { mod_super } else { mod_none }) | (if key_pressed(o.keys,
		.control) {
		mod_ctrl
	} else {
		mod_none
	}) | (if key_pressed(o.keys, .alt) { mod_alt } else { mod_none }) | (if key_pressed(o.keys,
		.shift) {
		mod_shift
	} else {
		mod_none
	})
	shift := mods & mod_shift != 0
	mac := mac_host()
	command := if mac { mod_super } else { mod_ctrl }
	word := if mac { mod_alt } else { mod_ctrl }
	shift_command := mod_shift | command
	shift_word := mod_shift | word
	name := k.logical_key.name
	is_char := name == .character
	mut edit := ?text.TextEdit(none)
	mut handled := true
	mut propagate := false
	if mods == mod_none && name == .copy {
		edit = text.TextEdit.new(.copy, false)
	} else if mods == mod_none && name == .cut {
		edit = text.TextEdit.new(.cut, false)
	} else if mods == mod_none && name == .paste {
		edit = text.TextEdit.new(.paste, false)
	} else if is_char && mods == command && matches_edit_shortcut(k, 'a', .key_a) {
		edit = text.TextEdit.new(.select_all, false)
	} else if is_char && mods == command && matches_edit_shortcut(k, 'c', .key_c) {
		edit = text.TextEdit.new(.copy, false)
	} else if is_char && mods == command && matches_edit_shortcut(k, 'x', .key_x) {
		edit = text.TextEdit.new(.cut, false)
	} else if is_char && mods == command && matches_edit_shortcut(k, 'v', .key_v) {
		edit = text.TextEdit.new(.paste, false)
	} else if mods == mod_shift && name == .delete && !mac {
		edit = text.TextEdit.new(.cut, false)
	} else if mods == word && name == .backspace {
		edit = text.TextEdit.new(.backspace_word, false)
	} else if mods == word && name == .delete {
		edit = text.TextEdit.new(.delete_word, false)
	} else if mac && (mods == mod_super || mods == mod_shift | mod_super) && name == .arrow_left {
		edit = text.TextEdit.new(.hard_line_start, shift)
	} else if mac && (mods == mod_super || mods == mod_shift | mod_super) && name == .arrow_right {
		edit = text.TextEdit.new(.hard_line_end, shift)
	} else if !mac && (mods == mod_alt || mods == mod_shift | mod_alt) && name == .home {
		edit = text.TextEdit.new(.hard_line_start, shift)
	} else if !mac && (mods == mod_alt || mods == mod_shift | mod_alt) && name == .end {
		edit = text.TextEdit.new(.hard_line_end, shift)
	} else if (mods == word || mods == shift_word) && name == .arrow_left {
		edit = text.TextEdit.new(.word_left, shift)
	} else if (mods == word || mods == shift_word) && name == .arrow_right {
		edit = text.TextEdit.new(.word_right, shift)
	} else if (mods == mod_none || mods == mod_shift) && name == .arrow_left {
		edit = text.TextEdit.new(.left, shift)
	} else if (mods == mod_none || mods == mod_shift) && name == .arrow_right {
		edit = text.TextEdit.new(.right, shift)
	} else if mac && (mods == command || mods == shift_command) && name == .arrow_up {
		edit = text.TextEdit.new(.text_start, shift)
	} else if mac && (mods == command || mods == shift_command) && name == .arrow_down {
		edit = text.TextEdit.new(.text_end, shift)
	} else if (mods == mod_none || mods == mod_shift) && name == .arrow_up {
		edit = text.TextEdit.new(.up, shift)
	} else if (mods == mod_none || mods == mod_shift) && name == .arrow_down {
		edit = text.TextEdit.new(.down, shift)
	} else if !mac && mods == mod_ctrl && name == .arrow_up {
		edit = text.TextEdit.scroll_by_lines(-1)
	} else if !mac && mods == mod_ctrl && name == .arrow_down {
		edit = text.TextEdit.scroll_by_lines(1)
	} else if (mods == command || mods == shift_command) && name == .home {
		edit = text.TextEdit.new(.text_start, shift)
	} else if (mods == command || mods == shift_command) && name == .end {
		edit = text.TextEdit.new(.text_end, shift)
	} else if (mods == mod_none || mods == mod_shift) && name == .home {
		edit = text.TextEdit.new(.line_start, shift)
	} else if (mods == mod_none || mods == mod_shift) && name == .end {
		edit = text.TextEdit.new(.line_end, shift)
	} else if (mods == mod_none || mods == mod_shift) && name == .backspace {
		edit = text.TextEdit.new(.backspace, false)
	} else if mods == mod_none && name == .delete {
		edit = text.TextEdit.new(.delete, false)
	} else if mods == mod_none && name == .escape {
		edit = text.TextEdit.new(.collapse_selection, false)
		if k.state == .pressed {
			if mut f := o.focus.opt() {
				f.clear()
			}
		}
		// Escape belongs to the surrounding context too: collapse and blur, but
		// keep bubbling.
		propagate = true
	} else if ((mods == mod_none || mods == mod_shift) && name in [.character, .unidentified])
		|| (mods == mod_none && name == .space) {
		t := k.text or { '' }
		if t != '' {
			edit = text.TextEdit.insert(t)
		}
	} else if mods == mod_none && name == .enter && item.et.allow_newlines {
		edit = text.TextEdit.insert('\n')
	} else {
		// Unhandled: propagate for tab navigation and submit actions.
		handled = false
	}
	if e := edit {
		mode := *item.mode
		if (mode == .editable || (!e.is_destructive() && (!item.disabled.value
			|| mode == .read_only))) && k.state == .pressed {
			item.et.queue_edit(e)
		}
	}
	o.ev.propagate(!handled || propagate)
}

struct TextInputPointerItem {
	mode      &text.TextReadWriteMode
	node      &ui.ComputedNode
	target    &ui.ComputedUiRenderTargetInfo
	transform &ui.UiGlobalTransform
	_         ecs.With[TextInput]
mut:
	et &text.EditableText
}

fn ui_scale_value(r ecs.Res[ui.UiScale]) f32 {
	s := r.opt() or { return 1 }
	return s.scale
}

struct TextInputOnPointerPress {
mut:
	ev       ecs.On[picking.PointerPress]
	q        ecs.Query[TextInputPointerItem]
	keys     ecs.Res[input.ButtonInput[input.Key]] @[optional]
	ui_scale ecs.Res[ui.UiScale]                   @[optional]
}

// run places the caret, selects a word (double press) or all (triple press)
// (Bevy's `on_pointer_press`).
fn (mut o TextInputOnPointerPress) run() ! {
	ev := o.ev.event()
	if ev.button != .primary {
		return
	}
	// A press elsewhere blurs through `PointerFocusPlugin`; nothing to do here.
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	if *item.mode == .static {
		return
	}
	o.ev.propagate(false)
	if item.et.is_composing() {
		return
	}
	inverse := item.transform.try_inverse() or { return }
	pos := ev.pointer.position.mul_scalar(item.target.scale_factor / ui_scale_value(o.ui_scale))
	local := inverse.transform_point2(pos)
	cb := item.node.content_box()
	if !cb.contains(local) {
		return
	}
	off := item.et.viewport.offset
	point := math.vec2(local.x - cb.min.x + off.x, local.y - cb.min.y + off.y)
	match ev.count {
		1 {
			kind := if key_pressed(o.keys, .shift) {
				text.TextEditKind.shift_click_extension
			} else {
				text.TextEditKind.move_to_point
			}
			item.et.queue_edit(text.TextEdit.at_point(kind, point))
		}
		2 {
			item.et.queue_edit(text.TextEdit.at_point(.select_word_at_point, point))
		}
		else {
			item.et.queue_edit(text.TextEdit.new(.select_all, false))
		}
	}
}

struct TextInputOnPointerDrag {
mut:
	ev       ecs.On[picking.PointerDrag]
	q        ecs.Query[TextInputPointerItem]
	ui_scale ecs.Res[ui.UiScale] @[optional]
}

// run extends the selection to the dragging pointer, clamped to the content
// box (Bevy's `on_pointer_drag`).
fn (mut o TextInputOnPointerDrag) run() ! {
	ev := o.ev.event()
	if ev.button != .primary {
		return
	}
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	if *item.mode == .static {
		return
	}
	o.ev.propagate(false)
	if item.et.is_composing() {
		return
	}
	inverse := item.transform.try_inverse() or { return }
	pos := ev.pointer.position.mul_scalar(item.target.scale_factor / ui_scale_value(o.ui_scale))
	cb := item.node.content_box()
	p := cb.clamp_point(inverse.transform_point2(pos))
	off := item.et.viewport.offset
	item.et.queue_edit(text.TextEdit.at_point(.extend_selection_to_point, math.vec2(p.x - cb.min.x +
		off.x, p.y - cb.min.y + off.y)))
}

// autoscroll_axis is the distance to scroll on one axis for a pointer
// `overflow` pixels outside a view of `view_size` (Bevy's `autoscroll_axis`).
fn autoscroll_axis(overflow f32, view_size f32, time_delta f32) f32 {
	if overflow == 0 || view_size == 0 {
		return 0
	}
	a := if overflow < 0 { -overflow } else { overflow }
	ramp := ti_min_f32(a / (view_size * autoscroll_ramp_distance), 1)
	speed := autoscroll_base_speed + ramp * (autoscroll_max_speed - autoscroll_base_speed)
	sign := if overflow < 0 { f32(-1) } else { f32(1) }
	return sign * view_size * speed * time_delta
}

fn ti_min_f32(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

fn max0(a f32) f32 {
	return if a > 0 { a } else { f32(0) }
}

fn clamp_range(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

// TextInputAutoscroll scrolls the focused input while the primary pointer
// drags outside it, extending the selection (Bevy's
// `text_input_autoscroll_system`).
pub struct TextInputAutoscroll {
mut:
	world ecs.WorldAccess
}

fn (mut s TextInputAutoscroll) run() ! {
	mut w := s.world.get_mut()
	fp := w.get_resource[input_focus.InputFocus]() or { return }
	focus := unsafe { &input_focus.InputFocus(fp) }
	entity := focus.get() or { return }
	psp := w.get_resource[picking.PointerState]() or { return }
	ps := unsafe { &picking.PointerState(psp) }
	mut pointer_pos := ?math.Vec2(none)
	for key, st in ps.pointer_buttons {
		if !key.ends_with('/${int(picking.PointerButton.primary)}') {
			continue
		}
		if d := st.dragging[entity.to_bits()] {
			pointer_pos = d.latest_pos
			break
		}
	}
	pointer := pointer_pos or { return }
	delta_secs := if t := w.get_resource[vtime.Time[vtime.Real]]() {
		unsafe { &vtime.Time[vtime.Real](t) }.delta_secs()
	} else {
		f32(0)
	}
	ui_scale := if u := w.get_resource[ui.UiScale]() { u.scale } else { f32(1) }
	node := w.get[ui.ComputedNode](entity) or { return }
	target := w.get[ui.ComputedUiRenderTargetInfo](entity) or { return }
	transform := w.get[ui.UiGlobalTransform](entity) or { return }
	info := w.get[text.TextLayoutInfo](entity) or { return }
	tl := w.get[text.TextLayout](entity) or { return }
	etp := w.get[text.EditableText](entity) or { return }
	et := unsafe { &text.EditableText(etp) }
	if et.is_composing() {
		return
	}
	for e in et.pending_edits {
		if e.kind == .ime_set_compose && e.text != '' {
			return
		}
	}
	vs := et.viewport.size
	if vs.x <= 0 || vs.y <= 0 {
		return
	}
	inverse := transform.try_inverse() or { return }
	local := inverse.transform_point2(pointer.mul_scalar(target.scale_factor / ui_scale))
	cb := node.content_box()
	clamped := cb.clamp_point(local)
	dx := local.x - clamped.x
	dy := local.y - clamped.y
	if dx == 0 && dy == 0 {
		return
	}
	sx := autoscroll_axis(dx, vs.x, delta_secs)
	sy := autoscroll_axis(dy, vs.y, delta_secs)
	caret := if c := info.cursor { ?math.Rect(c.rect) } else { none }
	full_x := text.scrollable_text_layout_width(tl.linebreak, info.size.x, vs.x, caret)
	off := et.viewport.offset
	nx := clamp_range(off.x + sx, 0, max0(full_x - vs.x))
	ny := clamp_range(off.y + sy, 0, max0(info.size.y - vs.y))
	if nx == off.x && ny == off.y {
		return
	}
	mut m := w.get_mut[text.EditableText](entity) or { return }
	mut t := m.get_mut()
	t.queue_edit(text.TextEdit.at_point(.scroll_by, math.vec2(nx - off.x, ny - off.y)))
	// Extend the selection with the viewport offset after the scroll.
	t.queue_edit(text.TextEdit.at_point(.extend_selection_to_point, math.vec2(clamped.x - cb.min.x +
		nx, clamped.y - cb.min.y + ny)))
}

// focused_editable returns the focused entity's `EditableText`, read and write
// mode and disabled state when it is a `TextInput`.
fn focused_text_input(w &ecs.World) ?ecs.Entity {
	fp := w.get_resource[input_focus.InputFocus]() or { return none }
	focus := unsafe { &input_focus.InputFocus(fp) }
	e := focus.get()?
	if w.get[TextInput](e) == none || w.get[text.EditableText](e) == none {
		return none
	}
	return e
}

fn read_mode(w &ecs.World, e ecs.Entity) text.TextReadWriteMode {
	m := w.get[text.TextReadWriteMode](e) or { return .editable }
	return *m
}

// TextInputOnImeInput turns `window.Ime` messages into `TextEdit`s on the
// focused input (Bevy's `on_ime_input`); the preedit is not part of the
// input's value until committed.
pub struct TextInputOnImeInput {
mut:
	world  ecs.WorldAccess
	cursor ecs.MessageCursor
}

fn (mut s TextInputOnImeInput) run() ! {
	mut w := s.world.get_mut()
	// Always read, so that stale messages do not reach the next focus.
	imes := read_ime_messages(w, mut s.cursor)
	e := focused_text_input(w) or { return }
	if read_mode(w, e) != .editable || w.get[ui.InteractionDisabled](e) != none {
		return
	}
	if imes.len == 0 {
		return
	}
	mut m := w.get_mut[text.EditableText](e) or { return }
	mut et := m.get_mut()
	for ime in imes {
		match ime {
			window.ImePreedit {
				cur := if c := ime.cursor {
					?text.PreeditCursor(text.PreeditCursor{c[0], c[1]})
				} else {
					none
				}
				et.queue_edit(text.TextEdit.ime_set_compose(ime.value, cur))
			}
			window.ImeCommit {
				et.queue_edit(text.TextEdit.ime_commit(ime.value))
			}
			window.ImeDisabled, window.ImeEnabled {
				// Cancel a composition the IME dropped, or a stale one before a new
				// composition starts.
				et.queue_edit(text.TextEdit.clear_ime_compose())
			}
		}
	}
}

fn read_ime_messages(w &ecs.World, mut cursor ecs.MessageCursor) []window.Ime {
	m := w.get_resource[ecs.Messages[window.Ime]]() or { return []window.Ime{} }
	return cursor.read[window.Ime](m)
}

fn primary_window(mut w ecs.World) ?&window.Window {
	pw_id := w.register_component[window.PrimaryWindow]()
	for e in w.entities_with_id(pw_id) {
		mut m := w.get_mut[window.Window](e) or { continue }
		return m.get_mut()
	}
	return none
}

// UpdateImePosition puts the IME candidate window under the caret or the
// preedit text of the focused input (Bevy's `update_ime_position`).
pub struct UpdateImePosition {
mut:
	world ecs.WorldAccess
}

fn (mut s UpdateImePosition) run() ! {
	mut w := s.world.get_mut()
	e := focused_text_input(w) or { return }
	if read_mode(w, e) != .editable || w.get[ui.InteractionDisabled](e) != none {
		return
	}
	etp := w.get[text.EditableText](e) or { return }
	et := unsafe { &text.EditableText(etp) }
	node := w.get[ui.ComputedNode](e) or { return }
	transform := w.get[ui.UiGlobalTransform](e) or { return }
	target := w.get[ui.ComputedUiRenderTargetInfo](e) or { return }
	ui_scale := if u := w.get_resource[ui.UiScale]() { u.scale } else { f32(1) }
	area := et.editor.ime_cursor_area()
	cb := node.content_box()
	off := et.viewport.offset
	// The bottom-left corner, so the candidate box sits below the line.
	local := math.vec2(area.x0 + cb.min.x - off.x, area.y1 + cb.min.y - off.y)
	pos := transform.affine.transform_point2(local).mul_scalar(ui_scale / target.scale_factor)
	mut win := primary_window(mut w) or { return }
	win.ime_position = pos
}

// ListenForImeInputWhenTextInputFocused turns the primary window's IME on
// while an editable `TextInput` has the focus (Bevy's
// `listen_for_ime_input_when_text_input_focused`); a focused input that stops
// being editable drops its composition.
pub struct ListenForImeInputWhenTextInputFocused {
mut:
	world     ecs.WorldAccess
	last_mode map[u64]text.TextReadWriteMode
}

fn (mut s ListenForImeInputWhenTextInputFocused) run() ! {
	mut w := s.world.get_mut()
	mut enabled := false
	if e := focused_text_input(w) {
		mode := read_mode(w, e)
		key := e.to_bits()
		changed := if old := s.last_mode[key] { old != mode } else { false }
		s.last_mode = {
			key: mode
		}
		if changed && mode != .editable {
			mut m := w.get_mut[text.EditableText](e) or { return }
			m.get_mut().queue_edit(text.TextEdit.clear_ime_compose())
		}
		enabled = mode == .editable
	} else {
		s.last_mode = map[u64]text.TextReadWriteMode{}
	}
	mut win := primary_window(mut w) or { return }
	if win.ime_enabled != enabled {
		win.ime_enabled = enabled
	}
}

struct TextInputFocusItem {
	_ ecs.With[TextInput]
mut:
	et &text.EditableText
}

struct TextInputOnFocusLost {
mut:
	ev ecs.On[input_focus.FocusLost]
	q  ecs.Query[TextInputFocusItem]
}

// run drops the composition and collapses the selection of an input that lost
// the focus (Bevy's `on_focus_lost`).
fn (mut o TextInputOnFocusLost) run() ! {
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	item.et.queue_edit(text.TextEdit.clear_ime_compose())
	item.et.queue_edit(text.TextEdit.new(.collapse_selection, false))
}

struct TextInputSelectAllItem {
	select_all ecs.Has[SelectAllOnFocus]
	_          ecs.With[TextInput]
mut:
	et &text.EditableText
}

struct TextInputOnFocusSelectAll {
mut:
	ev     ecs.On[input_focus.FocusGained]
	q      ecs.Query[TextInputSelectAllItem]
	queued ecs.ResMut[QueuedSelectAll]
}

// run selects all on focus, or after a pointer press waits for the release
// (Bevy's `on_focus_select_all`).
fn (mut o TextInputOnFocusSelectAll) run() ! {
	target := o.ev.entity()
	mut item := o.q.get_mut(target) or { return }
	if !item.select_all.value {
		return
	}
	match o.ev.event().cause {
		.pressed {
			o.queued.get_mut().entity = target
		}
		.auto, .navigated {
			item.et.queue_edit(text.TextEdit.new(.select_all, false))
		}
	}
}

// ApplyQueuedSelectAll selects all on the queued input at the next primary
// pointer release, if nothing is selected by then (Bevy's
// `apply_queued_select_all`).
pub struct ApplyQueuedSelectAll {
mut:
	world  ecs.WorldAccess
	cursor ecs.MessageCursor
}

fn (mut s ApplyQueuedSelectAll) run() ! {
	mut w := s.world.get_mut()
	m := w.get_resource[ecs.Messages[picking.PointerRelease]]() or { return }
	releases := s.cursor.read[picking.PointerRelease](m)
	qp := w.get_resource[QueuedSelectAll]() or { return }
	target := qp.entity or { return }
	for r in releases {
		if r.button != .primary || w.get[SelectAllOnFocus](target) == none {
			continue
		}
		mut em := w.get_mut[text.EditableText](target) or { continue }
		em.get_mut().queue_edit(text.TextEdit.new(.select_all_if_collapsed, false))
		mut q := w.resource_mut[QueuedSelectAll]()
		q.get_mut().entity = none
		break
	}
}
