module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.text
import volery.pkg.window

// Bevy 0.20 `bevy_ui_widgets/src/text_input.rs` tests that do not need a
// window backend, plus keyboard and IME dispatch checks.

fn text_input_app() (&app.App, ecs.Entity, ecs.Entity) {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_message[window.Ime]()
	a.add_plugins(TextInputPlugin{})
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	e := w.spawn(TextInput{})
	mut f := w.resource_mut[input_focus.InputFocus]()
	f.get_mut().set(e, .navigated)
	return a, win, e
}

fn pending(mut a app.App, e ecs.Entity) []text.TextEdit {
	w := a.world_mut()
	et := w.get[text.EditableText](e) or { panic('no editable text') }
	return et.pending_edits.clone()
}

fn clear_pending(mut a app.App, e ecs.Entity) {
	mut w := a.world_mut()
	mut m := w.get_mut[text.EditableText](e) or { panic('gone') }
	m.get_mut().pending_edits.clear()
}

fn key_event(logical input.Key, code input.KeyCode, t ?string, win ecs.Entity) input.KeyboardInput {
	return input.KeyboardInput{
		key_code:    code
		logical_key: logical
		state:       .pressed
		text:        t
		window:      win
	}
}

fn test_steam_osk_unidentified_keys_insert_produced_text() {
	mut a, win, e := text_input_app()
	a.update()
	clear_pending(mut a, e)
	mut w := a.world_mut()
	w.write_message(key_event(input.Key.named(.unidentified), .unidentified, 'J', win))
	w.write_message(input.KeyboardInput{
		...key_event(input.Key.named(.unidentified), .unidentified, '#', win)
		repeat: true
	})
	a.update()
	edits := pending(mut a, e)
	assert edits.len == 2
	assert edits[0].kind == .insert && edits[0].text == 'J'
	assert edits[1].kind == .insert && edits[1].text == '#'
}

fn test_arrow_and_backspace_keys_queue_edits() {
	mut a, win, e := text_input_app()
	a.update()
	clear_pending(mut a, e)
	mut w := a.world_mut()
	w.write_message(key_event(input.Key.named(.arrow_left), .arrow_left, none, win))
	w.write_message(key_event(input.Key.named(.backspace), .backspace, none, win))
	a.update()
	edits := pending(mut a, e)
	assert edits.len == 2
	assert edits[0].kind == .left && !edits[0].extend
	assert edits[1].kind == .backspace
}

fn test_escape_blurs_field() {
	mut a, win, e := text_input_app()
	a.update()
	clear_pending(mut a, e)
	mut w := a.world_mut()
	w.write_message(key_event(input.Key.named(.escape), .escape, none, win))
	a.update()
	w = a.world_mut()
	f := w.get_resource[input_focus.InputFocus]() or { panic('no focus') }
	assert f.get() == none
	edits := pending(mut a, e)
	// Escape collapses the selection; losing the focus also drops the
	// composition and collapses again.
	assert edits.len >= 1
	assert edits[0].kind == .collapse_selection
}

fn test_ime_messages_queue_compose_edits_and_enable_ime() {
	mut a, win, e := text_input_app()
	a.update()
	clear_pending(mut a, e)
	mut w := a.world_mut()
	w.write_message(window.Ime(window.ImePreedit{
		window: win
		value:  'ka'
		cursor: [2, 2]!
	}))
	w.write_message(window.Ime(window.ImeCommit{
		window: win
		value:  'K'
	}))
	a.update()
	edits := pending(mut a, e)
	assert edits.len == 2
	assert edits[0].kind == .ime_set_compose && edits[0].text == 'ka'
	assert edits[1].kind == .ime_commit && edits[1].text == 'K'
	w = a.world_mut()
	win_c := w.get[window.Window](win) or { panic('no window') }
	assert win_c.ime_enabled
}

fn test_autoscroll_speed_is_zero_inside_then_ramps_and_caps() {
	assert autoscroll_axis(0, 100, 1) == 0
	assert autoscroll_axis(25, 100, 1) == 137.5
	assert autoscroll_axis(-25, 100, 1) == -137.5
	assert autoscroll_axis(50, 100, 1) == 200
	assert autoscroll_axis(-100, 100, 1) == -200
}

fn test_autoscroll_displacement_is_frame_rate_independent() {
	one := autoscroll_axis(25, 100, 1.0 / 30.0)
	two := autoscroll_axis(25, 100, 1.0 / 60.0) * 2
	d := one - two
	assert d < 1e-5 && d > -1e-5
}

fn shortcut(logical input.Key, code input.KeyCode) input.KeyboardInput {
	return input.KeyboardInput{
		key_code:    code
		logical_key: logical
		state:       .pressed
	}
}

fn test_logical_key_wins_on_latin_layouts() {
	assert matches_edit_shortcut(shortcut(input.Key.character('c'), .key_c), 'c', .key_c)
	// AZERTY: the logical "a" is on the physical Q key.
	ev := shortcut(input.Key.character('a'), .key_q)
	assert matches_edit_shortcut(ev, 'a', .key_a)
	assert !matches_edit_shortcut(ev, 'q', .key_q)
}

fn test_physical_fallback_on_non_latin_layouts() {
	// Cyrillic layout: the C key types "с".
	ev := shortcut(input.Key.character('с'), .key_c)
	assert matches_edit_shortcut(ev, 'c', .key_c)
	assert !matches_edit_shortcut(ev, 'a', .key_a)
}

fn test_named_keys_never_match() {
	assert !matches_edit_shortcut(shortcut(input.Key.named(.enter), .enter), 'c', .key_c)
}
