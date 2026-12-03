module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Menu tests: Bevy's test (`close_all_ignores_popup_despawned_during_menu_event`)
// plus focused tests of the menus, lazy menus and items.

fn menu_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	// Menus focus their items once visibility has propagated.
	a.add_plugins(camera.VisibilityPlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

struct DespawnMenu {
mut:
	ev       ecs.On[ui_widgets.MenuEvent]
	commands ecs.Commands
}

fn (mut o DespawnMenu) run() ! {
	o.commands.entity(o.ev.entity()).queue(fn (e ecs.Entity, mut w ecs.World) ! {
		w.try_despawn(e) or {}
	})
}

fn test_close_all_ignores_popup_despawned_during_menu_event() {
	mut w := ecs.World.new()
	w.init_resource[input_focus.InputFocus]()
	menu_ent := w.spawn_empty()
	popup := w.spawn(FeathersMenuPopup{})
	w.insert(popup, camera.Visibility.visible)!
	w.insert(popup, ecs.ChildOf{menu_ent})!
	mut c := w.commands()
	c.entity(menu_ent).observe(ecs.observer(DespawnMenu{}))
	c.entity(menu_ent).observe(ecs.observer(OnMenuEvent{}))
	w.flush_commands()
	mut c2 := w.commands()
	c2.trigger(ui_widgets.MenuEvent{menu_ent, ui_widgets.menu_close_all})
	w.flush_commands()
	assert !w.contains(menu_ent)
	assert !w.contains(popup)
}

fn visibility_of(w &ecs.World, e ecs.Entity) camera.Visibility {
	v := w.get[camera.Visibility](e) or { return .inherited }
	return *v
}

fn focused_entity(w &ecs.World) ?ecs.Entity {
	f := w.get_resource[input_focus.InputFocus]() or { return none }
	return f.get()
}

struct GalleryMenu {
	menu   ecs.Entity
	button ecs.Entity
	popup  ecs.Entity
	items  []ecs.Entity
}

// spawn_gallery_menu spawns the gallery's menu: a button captioned "Menu"
// and a popup with items 1 and 2, a divider and item 3.
fn spawn_gallery_menu(mut a app.App) GalleryMenu {
	mut c := a.world_mut().commands()
	m := menu(mut c).id()
	b := patch_node(menu_button(mut c, caption: text_caption('Menu')), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow: 1
		}
	}).insert(ecs.ChildOf{m}).id()
	p := menu_popup(mut c).insert(ecs.ChildOf{m}).id()
	i1 := menu_item(mut c, caption: text_caption('MenuItem 1')).insert(ecs.ChildOf{p}).id()
	i2 := menu_item(mut c, caption: text_caption('MenuItem 2')).insert(ecs.ChildOf{p}).id()
	menu_divider(mut c).insert(ecs.ChildOf{p})
	i3 := menu_item(mut c, caption: text_caption('MenuItem 3')).insert(ecs.ChildOf{p}).id()
	a.world_mut().flush_commands()
	a.update()
	return GalleryMenu{m, b, p, [i1, i2, i3]}
}

fn test_menu_spawns_button_and_popup() {
	mut a := menu_app()
	g := spawn_gallery_menu(mut a)
	w := a.world()
	assert w.get[FeathersMenu](g.menu) != none
	assert w.get[ui.Node](g.menu)?.height == size_row_height
	// The button: caption, spacer and chevron.
	assert w.get[FeathersMenuButton](g.button) != none
	assert w.get[FeathersButton](g.button) != none
	assert w.get[ui_widgets.MenuButton](g.button) != none
	assert w.get[ui_widgets.ActivateOnPress](g.button) != none
	assert w.get[ui.Node](g.button)?.flex_grow == 1
	bk := w.children(g.button)
	assert bk.len == 3
	assert w.get[ui.Text](bk[0])?.text == 'Menu'
	assert w.get[ui.Node](bk[1])?.flex_grow == 1
	assert w.get[ThemedIcon](bk[2]) != none
	// The popup: hidden, floating, placed below or above.
	assert w.get[FeathersMenuPopup](g.popup) != none
	assert w.get[ui_widgets.MenuPopup](g.popup) != none
	assert visibility_of(w, g.popup) == .hidden
	assert w.get[ui.GlobalZIndex](g.popup)?.z == 100
	assert w.get[ui.OverrideClip](g.popup) != none
	assert w.get[ui.BoxShadow](g.popup)?.shadows.len == 1
	pop := w.get[ui_widgets.Popover](g.popup)?
	assert pop.positions.len == 2
	assert pop.positions[0].side == .bottom && pop.positions[0].align == .start
	assert pop.positions[1].side == .top
	assert pop.window_margin == 10
	assert w.get[ThemeBorderColor](g.popup)?.token == tokens.menu_border
	assert w.children(g.popup).len == 4
	assert w.get[FeathersMenuDivider](w.children(g.popup)[2]) != none
	// Items sit on a floating surface.
	assert w.get[ThemeContext](g.items[0])?.level == .floating
	assert w.get[ui_widgets.MenuItem](g.items[0]) != none
	assert w.get[ui.Text](w.children(g.items[2])[0])?.text == 'MenuItem 3'
	th := UiTheme{create_dark_theme()}
	assert w.get[ThemeBackgroundColor](g.items[0])?.token == tokens.menuitem_bg
	assert w.get[ui.BackgroundColor](g.items[0])?.color == th.context_color(tokens.menuitem_bg,
		.floating)
}

fn test_menu_opens_and_closes_through_menu_button() {
	mut a := menu_app()
	g := spawn_gallery_menu(mut a)
	mut w := a.world_mut()
	// Activating the button toggles the popup open, focusing its first item.
	w.trigger(ui_widgets.Activate{g.button})
	a.update()
	assert visibility_of(w, g.popup) == .visible
	assert focused_entity(w)? == g.items[0]
	w.trigger(ui_widgets.Activate{g.button})
	a.update()
	assert visibility_of(w, g.popup) == .hidden
	// `MenuEvent`s bubble up from the items to the menu.
	w.trigger(ui_widgets.MenuEvent{g.button, ui_widgets.menu_open(.last)})
	a.update()
	assert visibility_of(w, g.popup) == .visible
	assert focused_entity(w)? == g.items[2]
	w.trigger(ui_widgets.MenuEvent{g.items[1], ui_widgets.menu_focus_root})
	w.trigger(ui_widgets.MenuEvent{g.items[1], ui_widgets.menu_close_all})
	a.update()
	assert visibility_of(w, g.popup) == .hidden
	assert focused_entity(w)? == g.button
}

fn test_menu_item_styles_follow_state() {
	mut a := menu_app()
	g := spawn_gallery_menu(mut a)
	mut w := a.world_mut()
	item := g.items[1]
	// The scene's `menu_bg` is restyled at once.
	assert w.get[ThemeBackgroundColor](item)?.token == tokens.menuitem_bg
	w.insert(item, picking.Hovered{true})!
	a.update()
	assert w.get[ThemeBackgroundColor](item)?.token == tokens.menuitem_bg_hover
	w.insert(item, ui.Pressed{})!
	a.update()
	assert w.get[ThemeBackgroundColor](item)?.token == tokens.menuitem_bg_pressed
	w.remove[ui.Pressed](item)!
	a.update()
	assert w.get[ThemeBackgroundColor](item)?.token == tokens.menuitem_bg_hover
	w.insert(item, ui.InteractionDisabled{})!
	a.update()
	assert w.get[InheritableThemeTextColor](item)?.token == tokens.menuitem_text_disabled
	w.remove[ui.InteractionDisabled](item)!
	a.update()
	assert w.get[InheritableThemeTextColor](item)?.token == tokens.menuitem_text
	// The focused item, while the focus is visible.
	mut focus := w.resource_mut[input_focus.InputFocus]()
	focus.get_mut().set(item, .navigated)
	mut visible := w.resource_mut[input_focus.InputFocusVisible]()
	visible.get_mut().visible = true
	a.update()
	assert w.get[ThemeBackgroundColor](item)?.token == tokens.menuitem_bg_focused
	assert w.get[ThemeBackgroundColor](g.items[0])?.token == tokens.menuitem_bg
}

// lazy_gallery_popup is the gallery's lazily built popup: right-aligned,
// with items 4 to 6.
fn lazy_gallery_popup(mut c ecs.Commands) ecs.EntityCommands {
	p := menu_popup(mut c).insert(ui_widgets.Popover{
		positions:     [
			ui_widgets.PopoverPlacement{
				side:  .bottom
				align: .end
				gap:   2
			},
			ui_widgets.PopoverPlacement{
				side:  .top
				align: .end
				gap:   2
			},
		]
		window_margin: 10
	})
	for name in ['MenuItem 4', 'MenuItem 5', 'MenuItem 6'] {
		menu_item(mut c, caption: text_caption(name)).insert(ecs.ChildOf{p.id()})
	}
	return p
}

fn lazy_popups(w &ecs.World, m ecs.Entity) []ecs.Entity {
	return w.children(m).filter(w.get[FeathersMenuPopup](it) != none)
}

fn test_lazy_menu_spawns_and_despawns_popup() {
	mut a := menu_app()
	mut c := a.world_mut().commands()
	m := lazy_menu(mut c, popup: lazy_gallery_popup).id()
	b := menu_tool_button(mut c, caption: text_caption('Θ')).insert(ecs.ChildOf{m}).id()
	a.world_mut().flush_commands()
	a.update()
	mut w := a.world_mut()
	assert w.get[FeathersMenu](m) != none
	assert w.get[FeathersToolButton](b) != none
	assert w.get[FeathersMenuButton](b) != none
	assert w.children(b).len == 3
	assert w.get[ui.Node](w.children(b)[1])?.min_width == ui.px(2)
	assert lazy_popups(w, m).len == 0
	// Open: the popup is spawned, visible, with its own placement.
	w.trigger(ui_widgets.Activate{b})
	a.update()
	mut popups := lazy_popups(w, m)
	assert popups.len == 1
	assert visibility_of(w, popups[0]) == .visible
	assert w.get[ui_widgets.Popover](popups[0])?.positions[0].align == .end
	assert w.children(popups[0]).len == 3
	assert focused_entity(w)? == w.children(popups[0])[0]
	// Toggle again: the popup is despawned.
	w.trigger(ui_widgets.Activate{b})
	a.update()
	assert lazy_popups(w, m).len == 0
	// Open and close all.
	w.trigger(ui_widgets.MenuEvent{b, ui_widgets.menu_open(.first)})
	a.update()
	popups = lazy_popups(w, m)
	assert popups.len == 1
	w.trigger(ui_widgets.MenuEvent{b, ui_widgets.menu_close_all})
	a.update()
	assert lazy_popups(w, m).len == 0
	assert !w.contains(popups[0])
}
