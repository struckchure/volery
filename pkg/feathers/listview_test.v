module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// List view tests (Bevy's Feathers has none).

fn listview_app() &app.App {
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

const gallery_list_names = ['First World', 'Second Nature', 'Third Degree', 'Fourth Wall',
	'Fifth Column', 'Sixth Sense', 'Seventh Heaven', 'Eighth Wonder', 'Ninth Inning', 'Tenth Amendment',
	'Eleventh Hour', 'Twelfth Night']

// spawn_gallery_list spawns the gallery's list view: twelve rows, the second
// selected and the fourth disabled, in a 130 pixel high list that updates
// its selection (`on(listbox_update_selection)`).
fn spawn_gallery_list(mut a app.App) ecs.Entity {
	mut c := a.world_mut().commands()
	lv := patch_node(list_view(mut c,
		rows: fn (mut rc ecs.Commands, parent ecs.Entity) {
			for i, name in gallery_list_names {
				row := list_row(mut rc).insert(ecs.ChildOf{parent})
				if i == 1 {
					row.insert(ui.Selected{})
				}
				if i == 3 {
					row.insert(ui.InteractionDisabled{})
				}
				caption(mut rc, name).insert(ecs.ChildOf{row.id()})
			}
		}
	), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			max_height: ui.px(130)
		}
	})
		.observe(ecs.observer(ui_widgets.ListboxUpdateSelection{}))
		.id()
	a.world_mut().flush_commands()
	a.update()
	return lv
}

fn list_rows_of(w &ecs.World, lv ecs.Entity) []ecs.Entity {
	return w.children(w.children(lv)[0])
}

fn row_bg(w &ecs.World, row ecs.Entity) tokens.ThemeToken {
	return w.get[ThemeBackgroundColor](row) or { return tokens.ThemeToken{} }.token
}

fn test_list_view_spawns_rows_and_scrollbar() {
	mut a := listview_app()
	lv := spawn_gallery_list(mut a)
	w := a.world()
	assert w.get[FeathersListView](lv) != none
	assert w.get[ui_widgets.ListBox](lv) != none
	assert w.get[ui_widgets.ActiveDescendant](lv) != none
	assert w.get[input_focus.TabIndex](lv) != none
	assert w.get[ScrollbarGutter](lv)?.size == ui.px(14)
	n := w.get[ui.Node](lv)?
	assert n.max_height == ui.px(130)
	assert n.flex_direction == .column
	// Without layout the content fits: the scrollbar hides and the gutter is
	// reclaimed.
	assert n.padding.right == ui.px(0)
	kids := w.children(lv)
	assert kids.len == 2
	inner := kids[0]
	assert w.get[ui_widgets.ScrollArea](inner) != none
	assert w.get[ui.Node](inner)?.overflow == ui.overflow_scroll_y()
	rows := list_rows_of(w, lv)
	assert rows.len == 12
	assert w.get[FeathersListRow](rows[0]) != none
	assert w.get[ui_widgets.ListItem](rows[0]) != none
	assert w.get[ui.Text](w.children(rows[11])[0])?.text == 'Twelfth Night'
	assert w.get[text.TextFont](w.children(rows[0])[0])?.font_size == text.FontSize.px(14)
	sb := kids[1]
	assert w.get[ui_widgets.Scrollbar](sb)?.target == inner
	sn := w.get[ui.Node](sb)?
	assert sn.position_type == .absolute
	assert sn.width == ui.px(6)
	assert sn.border_radius == ui.border_radius_all(ui.px(3))
}

fn test_list_row_styles_follow_state() {
	mut a := listview_app()
	lv := spawn_gallery_list(mut a)
	mut w := a.world_mut()
	rows := list_rows_of(w, lv)
	assert row_bg(w, rows[0]) == tokens.listrow_bg
	assert row_bg(w, rows[1]) == tokens.listrow_bg_selected
	assert w.get[InheritableThemeTextColor](rows[3])?.token == tokens.listrow_text_disabled
	cur := w.get[picking.EntityCursor](rows[3])?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.not_allowed))
	w.insert(rows[0], picking.Hovered{true})!
	w.insert(rows[3], picking.Hovered{true})!
	a.update()
	assert row_bg(w, rows[0]) == tokens.listrow_bg_hover
	assert row_bg(w, rows[3]) == tokens.listrow_bg, 'disabled rows do not highlight'
	w.remove[ui.InteractionDisabled](rows[3])!
	a.update()
	assert row_bg(w, rows[3]) == tokens.listrow_bg_hover
	assert w.get[InheritableThemeTextColor](rows[3])?.token == tokens.listrow_text
	th := UiTheme{create_dark_theme()}
	assert w.get[ui.BackgroundColor](rows[1])?.color == th.color(tokens.listrow_bg_selected)
}

fn test_list_view_selection_through_list_box() {
	mut a := listview_app()
	lv := spawn_gallery_list(mut a)
	mut w := a.world_mut()
	rows := list_rows_of(w, lv)
	// `SetSelected` selects a row; the self-update moves `Selected`.
	w.trigger(ui_widgets.SetSelected{
		entity: lv
		row:    rows[4]
	})
	a.update()
	assert w.get[ui.Selected](rows[4]) != none
	assert w.get[ui.Selected](rows[1]) == none
	assert row_bg(w, rows[4]) == tokens.listrow_bg_selected
	assert row_bg(w, rows[1]) == tokens.listrow_bg
	// So does a `ValueChange` from the list box.
	w.trigger(ui_widgets.ValueChange[ecs.Entity]{
		entity:   lv
		value:    rows[0]
		is_final: true
	})
	a.update()
	assert w.get[ui.Selected](rows[0]) != none
	assert w.get[ui.Selected](rows[4]) == none
	assert row_bg(w, rows[0]) == tokens.listrow_bg_selected
	// A disabled row is not selected.
	w.trigger(ui_widgets.SetSelected{
		entity: lv
		row:    rows[3]
	})
	a.update()
	assert w.get[ui.Selected](rows[3]) == none
}

fn row_outlines(w &ecs.World, row ecs.Entity) int {
	return w.children(row).filter(w.get[ActiveRowOutline](it) != none).len
}

fn test_list_view_outlines_active_row_while_focused() {
	mut a := listview_app()
	lv := spawn_gallery_list(mut a)
	mut w := a.world_mut()
	rows := list_rows_of(w, lv)
	w.insert(lv, ui_widgets.ActiveDescendant{rows[2]})!
	mut focus := w.resource_mut[input_focus.InputFocus]()
	focus.get_mut().set(lv, .navigated)
	mut visible := w.resource_mut[input_focus.InputFocusVisible]()
	visible.get_mut().visible = true
	a.update()
	assert row_outlines(w, rows[2]) == 1
	outline := w.children(rows[2]).filter(w.get[ActiveRowOutline](it) != none)[0]
	assert w.get[ThemeBorderColor](outline)?.token == tokens.focus_ring
	mut focus2 := w.resource_mut[input_focus.InputFocus]()
	focus2.get_mut().clear()
	a.update()
	assert row_outlines(w, rows[2]) == 0
}
