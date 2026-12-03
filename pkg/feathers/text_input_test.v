module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Text input tests (Bevy's Feathers has none).

fn text_input_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

// spawn_hex_input spawns the gallery's hex colour input: a container with
// `flex_grow: 0` and a left padding, holding a text input 10 wide with at
// most 9 characters.
fn spawn_hex_input(mut a app.App) (ecs.Entity, ecs.Entity) {
	mut c := a.world_mut().commands()
	cont := patch_node(text_input_container(mut c), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow: 0
			padding:   ui.UiRect{
				left: ui.px(4)
			}
		}
	}).id()
	ti := text_input(mut c, visible_width: 10, max_characters: 9)
		.insert(InheritableFont{
			font: fonts_mono
		})
		.insert(ecs.ChildOf{cont})
		.id()
	a.world_mut().flush_commands()
	a.update()
	return cont, ti
}

fn test_text_input_spawns_container_and_input() {
	mut a := text_input_app()
	cont, ti := spawn_hex_input(mut a)
	w := a.world()
	th := UiTheme{create_dark_theme()}
	// The container, with the patched node.
	assert w.get[FeathersTextInputContainer](cont) != none
	assert w.get[FocusWithinIndicator](cont) != none
	n := w.get[ui.Node](cont)?
	assert n.flex_grow == 0
	assert n.padding.left == ui.px(4)
	assert n.height == size_row_height
	assert n.column_gap == ui.px(4)
	assert w.get[ui.BackgroundColor](cont)?.color == th.color(tokens.text_input_bg)
	assert w.get[InheritableThemeTextColor](cont)?.token == tokens.text_input_text
	assert w.get[InheritableFont](cont)?.font_size == size_compact_font
	// The input.
	assert w.get[FeathersTextInput](ti) != none
	assert w.get[ui_widgets.TextInput](ti) != none
	et := w.get[text.EditableText](ti)?
	assert et.cursor_width == 0.3
	assert et.visible_width? == 10
	assert et.max_characters? == 9
	assert w.get[ui.Node](ti)?.flex_grow == 0
	assert w.get[text.TextLayout](ti)?.linebreak == .no_wrap
	assert w.get[input_focus.TabIndex](ti) != none
	assert w.get[ThemedText](ti) != none
	assert w.get[text.TextFont](ti)?.font_size == size_compact_font
	cur := w.get[picking.EntityCursor](ti)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.text))
	// The text colour comes from the container.
	assert w.get[text.TextColor](ti)?.color == th.color(tokens.text_input_text)
	// Without a visible width, the input grows.
	mut c := a.world_mut().commands()
	grow := text_input(mut c).id()
	a.world_mut().flush_commands()
	assert a.world().get[ui.Node](grow)?.flex_grow == 1
}

fn test_text_input_container_focus_within_outline() {
	mut a := text_input_app()
	cont, ti := spawn_hex_input(mut a)
	mut w := a.world_mut()
	mut focus := w.resource_mut[input_focus.InputFocus]()
	focus.get_mut().set(ti, .navigated)
	mut visible := w.resource_mut[input_focus.InputFocusVisible]()
	visible.get_mut().visible = true
	a.update()
	assert w.get[ui.Outline](cont)?.color == palette.accent.with_alpha(0.5)
	assert w.get[ui.Outline](ti) == none
	mut focus2 := w.resource_mut[input_focus.InputFocus]()
	focus2.get_mut().clear()
	a.update()
	assert w.get[ui.Outline](cont) == none
}

fn read_write_mode(w &ecs.World, e ecs.Entity) text.TextReadWriteMode {
	m := w.get[text.TextReadWriteMode](e) or { return .static }
	return *m
}

// Bevy's style systems read the input's own `InheritableThemeTextColor`,
// which the scene does not add; with one, disabling dims the text and makes
// the input read-only.
fn test_text_input_disabled_styles() {
	mut a := text_input_app()
	_, ti := spawn_hex_input(mut a)
	mut w := a.world_mut()
	w.insert(ti, InheritableThemeTextColor{tokens.text_input_text})!
	w.insert(ti, ui.InteractionDisabled{})!
	a.update()
	assert w.get[InheritableThemeTextColor](ti)?.token == tokens.text_input_text_disabled
	assert read_write_mode(w, ti) == .read_only
	cur := w.get[picking.EntityCursor](ti)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.not_allowed))
	w.remove[ui.InteractionDisabled](ti)!
	a.update()
	assert w.get[InheritableThemeTextColor](ti)?.token == tokens.text_input_text
	assert read_write_mode(w, ti) == .editable
}

fn test_text_input_cursor_colors_follow_theme() {
	mut a := text_input_app()
	_, ti := spawn_hex_input(mut a)
	mut t := create_dark_theme()
	t.semantic_base[tokens.semantic_fill_accent_pressed.name] = palette.white
	a.insert_resource(UiTheme{t})
	a.update()
	w := a.world()
	th := UiTheme{t}
	style := w.get[text.TextCursorStyle](ti)?
	assert style.color == palette.white
	assert style.selection_color == th.color(tokens.text_input_selection)
	assert style.unfocused_selection_color == th.color(tokens.text_input_selection_unfocused)
}
