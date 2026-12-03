module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Scrollbar tests (Bevy's Feathers has none).

fn scrollbar_app() &app.App {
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

// spawn_scrolling spawns a parent with a gutter holding a scroll area and a
// vertical scrollbar targeting it.
fn spawn_scrolling(mut a app.App) (ecs.Entity, ecs.Entity, ecs.Entity) {
	mut c := a.world_mut().commands()
	parent := c.spawn(ui.Node{}).insert(ScrollbarGutter{ui.px(14)}).id()
	area := c.spawn(ui.Node{
		overflow: ui.overflow_scroll_y()
	})
		.insert(ui_widgets.ScrollArea{})
		.insert(ecs.ChildOf{parent})
		.id()
	sb := scrollbar(mut c, target: area).insert(ecs.ChildOf{parent}).id()
	a.world_mut().flush_commands()
	a.update()
	return parent, area, sb
}

fn sb_visibility(w &ecs.World, e ecs.Entity) camera.Visibility {
	v := w.get[camera.Visibility](e) or { return .visible }
	return *v
}

fn test_scrollbar_spawns_track_and_thumb() {
	mut a := scrollbar_app()
	_, area, sb := spawn_scrolling(mut a)
	w := a.world()
	assert w.get[FeathersScrollbar](sb)?.auto_hide
	bar := w.get[ui_widgets.Scrollbar](sb)?
	assert bar.target == area
	assert bar.orientation == .vertical
	assert bar.min_thumb_length == 8
	assert w.get[ui.Node](sb)?.border_radius == ui.border_radius_all(ui.px(3))
	assert w.get[ThemeBackgroundColor](sb)?.token == tokens.scrollbar_bg
	thumb := w.children(sb)[0]
	assert w.get[FeathersScrollbarThumb](thumb) != none
	assert w.get[ui.Node](thumb) == none, 'the thumb is not a layout node'
	assert w.get[ui_widgets.ScrollbarThumb](thumb)?.border_radius == ui.border_radius_all(ui.px(3))
	assert w.get[ThemeBackgroundColor](thumb)?.token == tokens.scrollbar_thumb
	assert w.get[ui.BackgroundColor](thumb)?.color == palette.accent
	cur := w.get[picking.EntityCursor](thumb)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.pointer))
}

fn test_scrollbar_thumb_hover_and_drag_tokens() {
	mut a := scrollbar_app()
	_, _, sb := spawn_scrolling(mut a)
	mut w := a.world_mut()
	thumb := w.children(sb)[0]
	w.insert(thumb, picking.Hovered{true})!
	a.update()
	assert w.get[ThemeBackgroundColor](thumb)?.token == tokens.scrollbar_thumb_hover
	w.insert(thumb, picking.Hovered{false})!
	a.update()
	assert w.get[ThemeBackgroundColor](thumb)?.token == tokens.scrollbar_thumb
	// A drag in progress highlights the thumb too.
	w.trigger(picking.PointerDragStart{
		entity: thumb
	})
	a.update()
	assert w.get[ui_widgets.ScrollbarDragState](thumb)?.dragging
	assert w.get[ThemeBackgroundColor](thumb)?.token == tokens.scrollbar_thumb_hover
}

fn test_scrollbar_auto_hides_and_reclaims_gutter() {
	mut a := scrollbar_app()
	parent, area, sb := spawn_scrolling(mut a)
	mut w := a.world_mut()
	// The content fits: hidden, no gutter.
	w.insert(area, ui.ComputedNode{
		size:         math.vec2(100, 100)
		content_size: math.vec2(100, 80)
	})!
	a.update()
	assert sb_visibility(w, sb) == .hidden
	assert w.get[ui.Node](parent)?.padding.right == ui.px(0)
	// The content overflows: shown, with the gutter.
	w.insert(area, ui.ComputedNode{
		size:         math.vec2(100, 100)
		content_size: math.vec2(100, 400)
	})!
	a.update()
	assert sb_visibility(w, sb) == .inherited
	assert w.get[ui.Node](parent)?.padding.right == ui.px(14)
}
