module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Dialog tests (Bevy's Feathers has none): the modal dialog and its sections,
// the close button and the self-despawning floating dialog.

fn dialog_app() &app.App {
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

struct RequestCloseLog {
mut:
	closed []ecs.Entity
}

struct RecordRequestClose {
mut:
	ev  ecs.On[ui_widgets.RequestClose]
	rec ecs.ResMut[RequestCloseLog]
}

fn (mut o RecordRequestClose) run() ! {
	o.rec.get_mut().closed << o.ev.entity()
}

struct ModalDialogParts {
	barrier ecs.Entity
	header  ecs.Entity
	close   ecs.Entity
	body    ecs.Entity
	footer  ecs.Entity
}

fn spawn_modal_dialog(mut a app.App) ModalDialogParts {
	mut c := a.world_mut().commands()
	mut parts := &ModalDialogParts{}
	barrier := dialog(mut c,
		width:    ui.px(400)
		contents: fn [mut parts] (mut c ecs.Commands, parent ecs.Entity) {
			h := dialog_header(mut c).insert(ecs.ChildOf{parent}).id()
			c.spawn(ui.Text{'Title'}).insert(ThemedText{}).insert(ecs.ChildOf{h})
			x := dialog_close(mut c).insert(ecs.ChildOf{h}).id()
			b := dialog_body(mut c).insert(ecs.ChildOf{parent}).id()
			f := dialog_footer(mut c).insert(ecs.ChildOf{parent}).id()
			unsafe {
				*parts = ModalDialogParts{ecs.Entity{}, h, x, b, f}
			}
		}
	).id()
	a.world_mut().flush_commands()
	a.update()
	return ModalDialogParts{barrier, parts.header, parts.close, parts.body, parts.footer}
}

fn test_dialog_spawns_barrier_box_and_sections() {
	mut a := dialog_app()
	p := spawn_modal_dialog(mut a)
	w := a.world()
	assert w.get[FeathersDialog](p.barrier) != none
	assert w.get[ui_widgets.ModalDialogBarrier](p.barrier) != none
	assert w.get[ui.FixedNode](p.barrier) != none
	assert w.get[ui.OverrideClip](p.barrier) != none
	assert w.get[ui.GlobalZIndex](p.barrier)?.z == 99
	assert w.get[ui.Node](p.barrier)?.position_type == .absolute
	kids := w.children(p.barrier)
	assert kids.len == 1
	b := kids[0]
	assert w.get[ui_widgets.ModalDialog](b) != none
	assert w.get[ui_widgets.Dialog](b) != none
	assert w.get[ui.Node](b)?.width == ui.px(400)
	assert w.get[ThemeBackgroundColor](b)?.token == tokens.dialog_bg
	assert w.get[ThemeBorderColor](b)?.token == tokens.dialog_border
	assert w.get[InheritableThemeTextColor](b)?.token == tokens.dialog_text
	assert w.get[ui.BoxShadow](b)?.shadows.len == 1
	assert w.children(b) == [p.header, p.body, p.footer]
	// Sections.
	assert w.get[FeathersDialogHeader](p.header) != none
	assert w.get[ThemeBackgroundColor](p.header)?.token == tokens.dialog_header_bg
	assert w.get[ThemeContext](p.header)?.level == .higher
	assert w.get[InheritableFont](p.header)?.font_size == size_header_font
	assert w.get[InheritableFont](p.header)?.weight == text.font_weight_bold
	assert w.get[FeathersDialogBody](p.body) != none
	assert w.get[ThemeContext](p.body)?.level == .floating
	assert w.get[FeathersDialogFooter](p.footer) != none
	assert w.get[ui.Node](p.footer)?.justify_content == .flex_end
	// The close button: a plain tool button with an icon.
	assert w.get[FeathersDialogClose](p.close) != none
	assert w.get[FeathersToolButton](p.close) != none
	bv := button_variant_of(w, p.close)
	assert bv == .plain
	assert w.get[ThemedIcon](w.children(p.close)[0]) != none
}

fn button_variant_of(w &ecs.World, e ecs.Entity) ButtonVariant {
	v := w.get[ButtonVariant](e) or { return .normal }
	return *v
}

fn test_dialog_close_requests_close() {
	mut a := dialog_app()
	a.init_resource[RequestCloseLog]()
	p := spawn_modal_dialog(mut a)
	mut w := a.world_mut()
	mut c := w.commands()
	c.entity(p.barrier).observe(ecs.observer(RecordRequestClose{}))
	w.flush_commands()
	w.trigger(ui_widgets.Activate{p.close})
	a.update()
	// `RequestClose` bubbles from the button up to the barrier.
	assert w.get_resource[RequestCloseLog]()?.closed == [p.barrier]
	// The modal dialog itself stays: closing is up to the app.
	assert w.contains(p.barrier)
}

fn test_floating_dialog_despawns_on_close() {
	mut a := dialog_app()
	mut c := a.world_mut().commands()
	mut content := &ecs.Entity{}
	d := floating_dialog(mut c,
		title:    'Floating'
		width:    ui.px(300)
		contents: fn [mut content] (mut c ecs.Commands, parent ecs.Entity) {
			unsafe {
				*content = label(mut c, 'Hello').insert(ecs.ChildOf{parent}).id()
			}
		}
	).id()
	mut w := a.world_mut()
	w.flush_commands()
	a.update()
	assert w.get[FeathersFloatingDialog](d) != none
	assert w.get[ui_widgets.Dialog](d) != none
	assert w.get[ui_widgets.ModalDialog](d) == none
	n := w.get[ui.Node](d)?
	assert n.left == ui.px(120) && n.top == ui.px(120) && n.width == ui.px(300)
	assert w.get[ThemeBackgroundColor](d)?.token == tokens.dialog_bg
	// A floating dialog joins the dialog stack and gets a z-index.
	assert w.get_resource[ui_widgets.DialogStack]()?.entities.contains(d)
	assert w.get[ui.GlobalZIndex](d) != none
	kids := w.children(d)
	assert kids.len == 2
	bar := kids[0]
	assert w.get[ui_widgets.DialogDragHandle](bar) != none
	assert w.get[ThemeBackgroundColor](bar)?.token == tokens.dialog_header_bg
	assert w.get[InheritableThemeTextColor](bar)?.token == tokens.dialog_header_text
	assert w.get[ThemeContext](bar)?.level == .higher
	bk := w.children(bar)
	assert bk.len == 2
	assert w.get[ui.Text](bk[0])?.text == 'Floating'
	assert w.get[FeathersDialogClose](bk[1]) != none
	body := kids[1]
	assert w.get[FeathersDialogBody](body) != none
	assert w.children(body) == [*content]
	// The close button despawns the whole window.
	w.trigger(ui_widgets.Activate{bk[1]})
	a.update()
	assert !w.contains(d)
	assert !w.contains(bar)
	assert !w.contains(*content)
	assert !w.get_resource[ui_widgets.DialogStack]()?.entities.contains(d)
}
