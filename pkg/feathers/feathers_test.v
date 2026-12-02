module feathers

import volery.pkg.app
import volery.pkg.color
import volery.pkg.color.palettes.basic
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

// Theme, propagation and button tests (Bevy's Feathers has no tests for
// these). V compiles each test file on its own, so the app helpers are
// repeated in each control's test file.

fn feathers_app() &app.App {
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

fn test_dark_theme_resolves_tokens() {
	t := UiTheme{create_dark_theme()}
	assert t.color(tokens.window_bg) == palette.gray_0
	assert t.color(tokens.button_bg) == palette.gray_3
	assert t.color(tokens.button_primary_bg) == palette.accent
	assert t.color(tokens.button_text) == palette.white
	assert t.color(tokens.focus_ring) == palette.accent.with_alpha(0.5)
}

fn test_context_overrides_semantic_colors() {
	t := UiTheme{create_dark_theme()}
	// `fill.solid.default` is overridden on the highest surface only.
	assert t.context_color(tokens.button_bg, .base) == palette.gray_3
	assert t.context_color(tokens.button_bg, .higher) == palette.gray_3
	assert t.context_color(tokens.button_bg, .highest) == palette.gray_3.lighter(0.05)
	assert t.context_color(tokens.button_bg, .floating) == palette.gray_3
}

fn test_unknown_token_is_fuchsia() {
	t := UiTheme{create_dark_theme()}
	assert t.color(tokens.ThemeToken{'no.such.token'}) == color.Color(basic.fuchsia)
	nc := ThemeProps.new_non_contextual({
		'a': color.color_white
	})
	assert nc.color(tokens.ThemeToken{'a'}) == color.color_white
}

fn test_rounded_corners() {
	r := RoundedCorners.left.to_border_radius(4)
	assert r.top_left.x == ui.px(4)
	assert r.bottom_left.x == ui.px(4)
	assert r.top_right.x == ui.px(0)
	assert RoundedCorners.all.to_border_radius(2).bottom_right.x == ui.px(2)
}

fn test_theme_background_follows_token_and_theme() {
	mut a := feathers_app()
	mut w := a.world_mut()
	e := w.spawn(ui.Node{})
	w.insert(e, ThemeBackgroundColor{tokens.window_bg})!
	assert w.get[ui.BackgroundColor](e)?.color == palette.gray_0
	w.insert(e, ThemeBorderColor{tokens.button_bg})!
	assert w.get[ui.BorderColor](e)?.left == palette.gray_3
	// A new theme recolours themed entities.
	a.insert_resource(UiTheme{ThemeProps.new_non_contextual({
		tokens.window_bg.name: color.color_white
		tokens.button_bg.name: color.color_black
	})})
	a.update()
	assert w.get[ui.BackgroundColor](e)?.color == color.color_white
	assert w.get[ui.BorderColor](e)?.top == color.color_black
}

fn test_theme_context_propagates_and_recolours() {
	mut a := feathers_app()
	mut c := a.world_mut().commands()
	g := group(mut c).id()
	b := button(mut c, caption: text_caption('B')).insert(ecs.ChildOf{g}).id()
	a.world_mut().flush_commands()
	a.update()
	a.update()
	w := a.world()
	assert w.get[ThemeContext](g)?.level == .highest
	assert w.get[ThemeContext](b)?.level == .highest
	assert w.get[ui.BackgroundColor](b)?.color == palette.gray_3.lighter(0.05)
}

fn test_button_spawns_with_theme_and_caption() {
	mut a := feathers_app()
	mut c := a.world_mut().commands()
	b := button(mut c, caption: text_caption('Hello'), variant: .primary).id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	assert w.get[ui_widgets.Button](b) != none
	assert *w.get[ButtonVariant](b)? == .primary
	assert w.get[input_focus.TabIndex](b) != none
	kids := w.children(b)
	assert kids.len == 1
	assert w.get[ui.Text](kids[0])?.text == 'Hello'
	// The caption inherits the button's font and text colour.
	assert w.get[text.TextColor](kids[0])?.color == palette.white
	assert w.get[text.TextFont](kids[0])?.font_size == size_medium_font
	// The button itself keeps its own (PropagateOver).
	assert w.get[text.TextFont](b) == none
	assert w.get[ui.BackgroundColor](b)?.color == palette.accent
}

fn test_button_styles_follow_state() {
	mut a := feathers_app()
	mut c := a.world_mut().commands()
	b := button(mut c, caption: text_caption('B')).id()
	a.world_mut().flush_commands()
	a.update()
	mut w := a.world_mut()
	w.insert(b, picking.Hovered{true})!
	a.update()
	assert w.get[ThemeBackgroundColor](b)?.token == tokens.button_bg_hover
	w.insert(b, ui.Pressed{})!
	a.update()
	assert w.get[ThemeBackgroundColor](b)?.token == tokens.button_bg_pressed
	assert w.get[ui.BackgroundColor](b)?.color == palette.gray_3.lighter(0.1)
	w.remove[ui.Pressed](b)!
	a.update()
	assert w.get[ThemeBackgroundColor](b)?.token == tokens.button_bg_hover
	w.insert(b, ui.InteractionDisabled{})!
	a.update()
	assert w.get[ThemeBackgroundColor](b)?.token == tokens.button_bg_disabled
	assert w.get[InheritableThemeTextColor](b)?.token == tokens.button_text_disabled
	cur := w.get[picking.EntityCursor](b)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.not_allowed))
	// The caption's colour follows the inherited token.
	kid := w.children(b)[0]
	assert w.get[text.TextColor](kid)?.color == palette.light_gray_1.with_alpha(0.4)
}

struct ActivateCount {
mut:
	n int
}

struct CountActivations {
mut:
	ev    ecs.On[ui_widgets.Activate]
	count ecs.ResMut[ActivateCount]
}

fn (mut o CountActivations) run() ! {
	o.count.get_mut().n++
}

fn test_button_click_activates() {
	mut a := feathers_app()
	a.init_resource[ActivateCount]()
	mut c := a.world_mut().commands()
	b := tool_button(mut c, caption: text_caption('T'), variant: .plain).observe(ecs.observer(CountActivations{})).id()
	a.world_mut().flush_commands()
	a.update()
	mut w := a.world_mut()
	assert w.get[ui.Node](b)?.min_width == size_row_height
	w.trigger(picking.PointerPress{
		entity: b
	})
	w.trigger(picking.PointerClick{
		entity: b
	})
	w.trigger(picking.PointerRelease{
		entity: b
	})
	a.update()
	assert w.get_resource[ActivateCount]()?.n == 1
}

fn test_focus_outline() {
	mut a := feathers_app()
	mut c := a.world_mut().commands()
	b := button(mut c).id()
	a.world_mut().flush_commands()
	a.update()
	mut w := a.world_mut()
	mut focus := w.resource_mut[input_focus.InputFocus]()
	focus.get_mut().set(b, .navigated)
	mut visible := w.resource_mut[input_focus.InputFocusVisible]()
	visible.get_mut().visible = true
	a.update()
	assert w.get[ui.Outline](b)?.color == palette.accent.with_alpha(0.5)
	mut focus2 := w.resource_mut[input_focus.InputFocus]()
	focus2.get_mut().clear()
	a.update()
	assert w.get[ui.Outline](b) == none
}

fn test_labels_and_containers() {
	mut a := feathers_app()
	mut c := a.world_mut().commands()
	p := pane(mut c).id()
	h := pane_header(mut c).insert(ecs.ChildOf{p}).id()
	l := label_dim(mut c, 'dim').insert(ecs.ChildOf{p}).id()
	d := pane_header_divider(mut c).insert(ecs.ChildOf{h}).id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	assert w.get[ui.BackgroundColor](h)?.color == palette.gray_0
	assert w.get[text.TextColor](l)?.color == palette.light_gray_2
	assert w.get[text.TextFont](l)?.font_size == size_medium_font
	assert w.children(d).len == 1
}
