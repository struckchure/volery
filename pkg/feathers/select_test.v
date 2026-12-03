module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Select tests (Bevy's Feathers has none).

fn select_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	// Menus focus their items once visibility has propagated.
	a.add_plugins(camera.VisibilityPlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	a.init_resource[SelectChanges]()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

struct SelectChanges {
mut:
	indices []int
}

struct OptionIndexItem {
	option &OptionIndex
}

// RecordSelectChange records the option index of a select's
// `ValueChange[ecs.Entity]` (the gallery logs it).
struct RecordSelectChange {
mut:
	ev      ecs.On[ui_widgets.ValueChange[ecs.Entity]]
	q       ecs.Query[OptionIndexItem]
	changes ecs.ResMut[SelectChanges]
}

fn (mut o RecordSelectChange) run() ! {
	it := o.q.get(o.ev.event().value) or { return }
	o.changes.get_mut().indices << it.option.index
}

struct GallerySelect {
	sel    ecs.Entity
	button ecs.Entity
	popup  ecs.Entity
	list   ecs.Entity
	rows   []ecs.Entity
}

// spawn_gallery_select spawns the gallery's string select: "One", "Two" and
// "Three", the first selected, growing in its row.
fn spawn_gallery_select(mut a app.App) GallerySelect {
	mut c := a.world_mut().commands()
	s := patch_node(select_box(mut c,
		options: list_rows_from_strings(['One', 'Two', 'Three'],
			0)
	), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow: 1
		}
	})
		.observe(ecs.observer(RecordSelectChange{}))
		.id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	kids := w.children(s)
	popup := kids[1]
	list := w.children(popup)[0]
	return GallerySelect{s, kids[0], popup, list, w.children(w.children(list)[0])}
}

fn select_caption_text(w &ecs.World, g GallerySelect) string {
	return w.get[ui.Text](w.children(g.button)[0]) or { return '?' }.text
}

fn select_popup_visibility(w &ecs.World, e ecs.Entity) camera.Visibility {
	v := w.get[camera.Visibility](e) or { return .inherited }
	return *v
}

fn select_focus(w &ecs.World) ?ecs.Entity {
	f := w.get_resource[input_focus.InputFocus]() or { return none }
	return f.get()
}

fn test_select_spawns_menu_with_list() {
	mut a := select_app()
	g := spawn_gallery_select(mut a)
	w := a.world()
	assert w.get[FeathersSelect](g.sel) != none
	assert w.get[FeathersMenu](g.sel) != none
	assert w.get[ui.Node](g.sel)?.flex_grow == 1
	assert w.get[FeathersMenuButton](g.button) != none
	assert w.get[ui.Node](g.button)?.flex_grow == 1
	assert w.get[SelectCaption](w.children(g.button)[0]) != none
	assert w.get[FeathersMenuPopup](g.popup) != none
	assert w.get[FeathersListView](g.list) != none
	assert w.get[ui.Node](g.list)?.max_height == ui.px(8 * select_row_px)
	assert g.rows.len == 3
	assert w.get[OptionIndex](g.rows[2])?.index == 2
	assert w.get[ui.Selected](g.rows[0]) != none
	assert w.get[ui.Selected](g.rows[1]) == none
	// The caption shows the selected row.
	assert select_caption_text(w, g) == 'One'
}

fn test_select_max_visible() {
	mut a := select_app()
	mut c := a.world_mut().commands()
	s := select_box(mut c, options: list_rows_from_strings(['a', 'b'], none), max_visible: 6).id()
	z := select_box(mut c, max_visible: 0).id()
	a.world_mut().flush_commands()
	w := a.world()
	list := w.children(w.children(s)[1])[0]
	assert w.get[ui.Node](list)?.max_height == ui.px(6 * select_row_px)
	zlist := w.children(w.children(z)[1])[0]
	assert w.get[ui.Node](zlist)?.max_height == ui.px(select_row_px)
}

fn test_select_set_selected_emits_value_change() {
	mut a := select_app()
	g := spawn_gallery_select(mut a)
	mut w := a.world_mut()
	w.trigger(ui_widgets.SetSelected{
		entity: g.sel
		row:    g.rows[2]
	})
	a.update()
	assert w.get[ui.Selected](g.rows[2]) != none
	assert w.get[ui.Selected](g.rows[0]) == none
	assert w.get_resource[SelectChanges]()?.indices == [2]
	assert select_caption_text(w, g) == 'Three'
}

fn test_select_choosing_a_row_closes_popup_and_refocuses_button() {
	mut a := select_app()
	g := spawn_gallery_select(mut a)
	mut w := a.world_mut()
	w.trigger(ui_widgets.Activate{g.button})
	a.update()
	assert select_popup_visibility(w, g.popup) == .visible
	assert select_focus(w)? == g.list
	// The list box chooses the second row.
	w.trigger(ui_widgets.ValueChange[ecs.Entity]{
		entity:   g.list
		value:    g.rows[1]
		is_final: true
	})
	a.update()
	assert select_popup_visibility(w, g.popup) == .hidden
	assert w.get_resource[SelectChanges]()?.indices == [1]
	assert select_caption_text(w, g) == 'Two'
	assert select_focus(w)? == g.button
	// Choosing the selected row again only closes the popup.
	w.trigger(ui_widgets.Activate{g.button})
	a.update()
	assert select_popup_visibility(w, g.popup) == .visible
	w.trigger(ui_widgets.ReselectListRow{
		entity: g.list
		row:    g.rows[1]
	})
	a.update()
	assert select_popup_visibility(w, g.popup) == .hidden
	assert w.get_resource[SelectChanges]()?.indices == [1]
}

fn test_select_popup_min_width_follows_select() {
	mut a := select_app()
	g := spawn_gallery_select(mut a)
	mut w := a.world_mut()
	w.insert(g.sel, ui.ComputedNode{
		size:                 math.vec2(240, 24)
		inverse_scale_factor: 0.5
	})!
	a.update()
	assert w.get[ui.Node](g.popup)?.min_width == ui.px(120)
}
