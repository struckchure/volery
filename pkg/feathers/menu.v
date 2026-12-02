module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// Feathers menus, ported from Bevy 0.20
// `bevy_feathers/src/controls/menu.rs`.
//
// A menu is a `menu` (or `lazy_menu`) container holding a `menu_button` (or
// `menu_tool_button`) and a `menu_popup` with `menu_item`s and
// `menu_divider`s. The button's `ui_widgets.MenuEvent`s bubble up to the
// container, which shows and hides the popup.

// FeathersMenu marks a top-level menu container. This wraps the menu button
// and provides an anchor for the popover (Bevy's `FeathersMenu`).
pub struct FeathersMenu {}

// menu spawns a menu container whose popup is a `menu_popup` child, shown
// and hidden (Bevy's `FeathersMenu` scene).
pub fn menu(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		height:          size_row_height
		justify_content: .stretch
		align_items:     .stretch
	})
		.insert(FeathersMenu{})
		.observe(ecs.observer(OnMenuEvent{}))
}

struct MenuPopupVisItem {
	visibility &camera.Visibility
	_          ecs.With[FeathersMenuPopup]
}

struct FeathersMenuButtonOnly {
	_ ecs.With[FeathersMenuButton]
}

// OnMenuEvent opens, toggles and closes a menu's popup, or focuses its
// button (Bevy's `on_menu_event`).
struct OnMenuEvent {
mut:
	ev              ecs.On[ui_widgets.MenuEvent]
	q_menu_children ecs.Query[FeathersChildrenItem]
	q_popovers      ecs.Query[MenuPopupVisItem]
	q_buttons       ecs.Query[FeathersMenuButtonOnly]
	commands        ecs.Commands
	focus           ecs.ResMut[input_focus.InputFocus]
}

fn (mut o OnMenuEvent) run() ! {
	source := o.ev.entity()
	action := o.ev.event().action
	match action.kind {
		.open {
			children := o.q_menu_children.get(source) or { return }
			o.ev.propagate(false)
			for child in children.children.entities {
				if o.q_popovers.contains(child) {
					o.commands.entity(child).try_insert(camera.Visibility.visible).try_insert(ui_widgets.menu_opening(action.nav))
					return
				}
			}
			feathers_log.warn('Menu popup not found')
		}
		.toggle {
			children := o.q_menu_children.get(source) or { return }
			for child in children.children.entities {
				if p := o.q_popovers.get(child) {
					o.ev.propagate(false)
					// Read the enum into a typed local first (pinned compiler bug:
					// comparing a dereferenced enum inline miscompiles).
					vis := visibility_value(p.visibility)
					if vis == camera.Visibility.visible {
						o.commands.entity(child).try_insert(camera.Visibility.hidden)
					} else {
						o.commands.entity(child).try_insert(camera.Visibility.visible).try_insert(ui_widgets.menu_opening(.first))
					}
					return
				}
			}
			feathers_log.warn('Menu popup not found')
		}
		.close_all {
			children := o.q_menu_children.get(source) or { return }
			for child in children.children.entities {
				if o.q_popovers.contains(child) {
					o.ev.propagate(false)
					o.commands.entity(child).try_insert(camera.Visibility.hidden)
				}
			}
		}
		.focus_root {
			children := o.q_menu_children.get(source) or { return }
			for child in children.children.entities {
				if o.q_buttons.contains(child) {
					o.ev.propagate(false)
					o.focus.get_mut().set(child, .navigated)
					break
				}
			}
		}
	}
}

fn visibility_value(v &camera.Visibility) camera.Visibility {
	return *v
}

// MenuPopupScene spawns a lazy menu's popup and returns it; its root should
// be a `menu_popup` (Bevy's `Fn() -> Box<dyn Scene>`).
pub type MenuPopupScene = fn (mut c ecs.Commands) ecs.EntityCommands

// FeathersLazyMenu is a top-level menu container that spawns its popup when
// the menu is shown and despawns it when it is closed, instead of hiding it
// (Bevy's `FeathersLazyMenu`). This is the recommended approach for popups
// which are large, expensive to keep around, or whose items are dynamically
// generated.
pub struct FeathersLazyMenu {
pub:
	// popup constructs the popup; its root should be a `menu_popup`.
	popup ?MenuPopupScene
}

// LazyMenuProps are the props of `lazy_menu`.
@[params]
pub struct LazyMenuProps {
pub:
	popup ?MenuPopupScene // constructs the popup
}

// lazy_menu spawns a menu container whose popup `props.popup` spawns on
// opening (Bevy's `FeathersLazyMenu` scene).
pub fn lazy_menu(mut c ecs.Commands, props LazyMenuProps) ecs.EntityCommands {
	return c.spawn(ui.Node{
		height:          size_row_height
		justify_content: .stretch
		align_items:     .stretch
	})
		.insert(FeathersLazyMenu{props.popup})
		.insert(FeathersMenu{})
		.observe(ecs.observer(OnLazyMenuEvent{}))
}

struct LazyMenuItem {
	lazy &FeathersLazyMenu
}

struct FeathersMenuPopupOnly {
	_ ecs.With[FeathersMenuPopup]
}

// OnLazyMenuEvent spawns, despawns or focuses a lazy menu's popup (Bevy's
// `on_lazy_menu_event`).
struct OnLazyMenuEvent {
mut:
	ev              ecs.On[ui_widgets.MenuEvent]
	q_menu_lazy     ecs.Query[LazyMenuItem]
	q_menu_children ecs.Query[FeathersChildrenItem]
	q_popovers      ecs.Query[FeathersMenuPopupOnly]
	q_buttons       ecs.Query[FeathersMenuButtonOnly]
	commands        ecs.Commands
	focus           ecs.ResMut[input_focus.InputFocus]
}

fn spawn_lazy_popup(mut commands ecs.Commands, menu_ent ecs.Entity, popup ?MenuPopupScene, nav input_focus.NavAction) {
	f := popup or {
		feathers_log.warn('Menu content not specified')
		return
	}
	f(mut commands).insert(ui_widgets.menu_opening(nav)).insert(camera.Visibility.visible).insert(ecs.ChildOf{menu_ent})
}

fn (mut o OnLazyMenuEvent) run() ! {
	source := o.ev.entity()
	action := o.ev.event().action
	match action.kind {
		.open {
			lazy := o.q_menu_lazy.get(source) or { return }
			o.ev.propagate(false)
			spawn_lazy_popup(mut o.commands, source, lazy.lazy.popup, action.nav)
		}
		.toggle {
			lazy := o.q_menu_lazy.get(source) or { return }
			children := o.q_menu_children.get(source) or { return }
			mut menu_open := false
			for child in children.children.entities {
				if o.q_popovers.contains(child) {
					o.ev.propagate(false)
					menu_open = true
					o.commands.entity(child).despawn()
				}
			}
			if !menu_open {
				spawn_lazy_popup(mut o.commands, source, lazy.lazy.popup, .first)
			}
		}
		.close_all {
			children := o.q_menu_children.get(source) or { return }
			for child in children.children.entities {
				if o.q_popovers.contains(child) {
					o.ev.propagate(false)
					o.commands.entity(child).despawn()
				}
			}
		}
		.focus_root {
			feathers_log.info('FocusRoot')
			children := o.q_menu_children.get(source) or { return }
			for child in children.children.entities {
				if o.q_buttons.contains(child) {
					o.ev.propagate(false)
					o.focus.get_mut().set(child, .navigated)
					break
				}
			}
		}
	}
}

// FeathersMenuButton marks a menu button: a button with a dropdown arrow
// that opens its menu (Bevy's `FeathersMenuButton`).
pub struct FeathersMenuButton {}

// FeathersMenuToolButton marks a menu button with the tool button form
// factor (Bevy's `FeathersMenuToolButton`).
pub struct FeathersMenuToolButton {}

// MenuButtonProps are the props of `menu_button` and `menu_tool_button`
// (Bevy's `FeathersMenuButtonProps`).
@[params]
pub struct MenuButtonProps {
pub:
	caption ?Contents      // the label for this menu button
	corners RoundedCorners // rounded corners options
	arrow   bool = true // include the standard downward-pointing chevron
}

// menu_button spawns a menu button, a button with a dropdown arrow (Bevy's
// `FeathersMenuButton` scene).
pub fn menu_button(mut c ecs.Commands, props MenuButtonProps) ecs.EntityCommands {
	b := button(mut c,
		caption: props.caption
		variant: .normal
		corners: props.corners
	)
		.insert(ui_widgets.ActivateOnPress{})
		.insert(ui_widgets.MenuButton{})
		.insert(FeathersMenuButton{})
	// Additional children for menu chevron
	if props.arrow {
		c.spawn(ui.Node{
			flex_grow: 1
		}).insert(ecs.ChildOf{b.id()})
		icon(mut c, icons_chevron_down).insert(ecs.ChildOf{b.id()})
	}
	return b
}

// menu_tool_button spawns a menu button with the tool button form factor
// (Bevy's `FeathersMenuToolButton` scene).
pub fn menu_tool_button(mut c ecs.Commands, props MenuButtonProps) ecs.EntityCommands {
	b := tool_button(mut c,
		caption: props.caption
		variant: .normal
		corners: props.corners
	)
		.insert(ui_widgets.ActivateOnPress{})
		.insert(ui_widgets.MenuButton{})
		.insert(FeathersMenuButton{})
		.insert(FeathersMenuToolButton{})
	// Additional children for menu chevron
	if props.arrow {
		c.spawn(ui.Node{
			min_width: ui.px(2)
		}).insert(ecs.ChildOf{b.id()})
		icon(mut c, icons_chevron_down).insert(ecs.ChildOf{b.id()})
	}
	return b
}

// FeathersMenuPopup marks a menu popup (Bevy's `FeathersMenuPopup`).
pub struct FeathersMenuPopup {}

// menu_popup spawns a hidden menu popup placed below (or above) its menu;
// insert another `ui_widgets.Popover` to change the placement (Bevy's
// `FeathersMenuPopup` scene).
pub fn menu_popup(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		position_type:   .absolute
		display:         .flex
		flex_direction:  .column
		justify_content: .stretch
		align_items:     .stretch
		border:          ui.ui_rect_all(ui.px(1))
		padding:         ui.ui_rect_axes(ui.px(0), ui.px(4))
		border_radius:   RoundedCorners.all.to_border_radius(4)
	})
		.insert(FeathersMenuPopup{})
		.insert(ui_widgets.MenuPopup{})
		.insert(camera.Visibility.hidden)
		.insert(ThemeBackgroundColor{tokens.menu_bg})
		.insert(ThemeBorderColor{tokens.menu_border})
		.insert(app.Propagate[ThemeContext]{ThemeContext{.floating}})
		.insert(ui.box_shadow(color.color_black.with_alpha(0.9), ui.px(0), ui.px(0), ui.px(1),
			ui.px(4)))
		.insert(ui.GlobalZIndex{100})
		.insert(ui_widgets.Popover{
			positions:     [
				ui_widgets.PopoverPlacement{
					side:  .bottom
					align: .start
					gap:   2
				},
				ui_widgets.PopoverPlacement{
					side:  .top
					align: .start
					gap:   2
				},
			]
			window_margin: 10
		})
		.insert(ui.OverrideClip{})
}

// FeathersMenuItem marks a menu item (Bevy's `FeathersMenuItem`). It emits
// `ui_widgets.Activate` when chosen.
pub struct FeathersMenuItem {}

// MenuItemProps are the props of `menu_item` (Bevy's
// `FeathersMenuItemProps`).
@[params]
pub struct MenuItemProps {
pub:
	caption ?Contents // the label for this menu item
}

// menu_item spawns a menu item (Bevy's `FeathersMenuItem` scene).
pub fn menu_item(mut c ecs.Commands, props MenuItemProps) ecs.EntityCommands {
	mi := c.spawn(ui.Node{
		height:          size_row_height
		min_width:       size_row_height
		justify_content: .start
		align_items:     .center
		padding:         ui.ui_rect_horizontal(ui.px(8))
	})
		.insert(FeathersMenuItem{})
		.insert(ui_widgets.MenuItem{})
		.insert(picking.Hovered{})
		.insert(pointer_cursor(.pointer))
		.insert(input_focus.TabIndex{0})
		.insert(ThemeBackgroundColor{tokens.menu_bg}) // Same as menu
		.insert(InheritableThemeTextColor{tokens.menuitem_text})
		.insert(InheritableFont{
			font:      fonts_regular
			font_size: size_medium_font
			weight:    text.font_weight_normal
		})
	spawn_contents(mut c, mi.id(), props.caption)
	return mi
}

struct MenuItemStyleChanged {
	hovered  ecs.Changed[picking.Hovered]
	pressed  ecs.Added[ui.Pressed]
	disabled ecs.Added[ui.InteractionDisabled]
}

struct MenuItemStyleItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	pressed    ecs.Has[ui.Pressed]
	hovered    &picking.Hovered
	bg_color   &ThemeBackgroundColor
	font_color &InheritableThemeTextColor
	item       ecs.With[FeathersMenuItem]
}

struct MenuItemStyleChangedItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	pressed    ecs.Has[ui.Pressed]
	hovered    &picking.Hovered
	bg_color   &ThemeBackgroundColor
	font_color &InheritableThemeTextColor
	item       ecs.With[FeathersMenuItem]
	changed    ecs.Or[MenuItemStyleChanged]
}

// is_focused_visible reports `e` focused while the focus is visible.
fn is_focused_visible(focus &input_focus.InputFocus, visible &input_focus.InputFocusVisible, e ecs.Entity) bool {
	f := focus.get() or { return false }
	return f == e && visible.visible
}

// UpdateMenuitemStyles restyles menu items whose state changed (Bevy's
// `update_menuitem_styles`).
struct UpdateMenuitemStyles {
	focus         ecs.Res[input_focus.InputFocus]
	focus_visible ecs.Res[input_focus.InputFocusVisible]
mut:
	q_menuitems ecs.Query[MenuItemStyleChangedItem]
	commands    ecs.Commands
}

fn (mut s UpdateMenuitemStyles) run() ! {
	for it in s.q_menuitems.iter() {
		set_menuitem_colors(it.entity, it.disabled.value, it.pressed.value, it.hovered.hovered,
			is_focused_visible(s.focus.get(), s.focus_visible.get(), it.entity), it.bg_color.token,
			it.font_color.token, mut s.commands)
	}
}

// UpdateMenuitemStylesRemove restyles menu items that lost
// `InteractionDisabled` or `Pressed` (Bevy's
// `update_menuitem_styles_remove`).
struct UpdateMenuitemStylesRemove {
	focus         ecs.Res[input_focus.InputFocus]
	focus_visible ecs.Res[input_focus.InputFocusVisible]
mut:
	q_menuitems      ecs.Query[MenuItemStyleItem]
	removed_disabled ecs.RemovedComponents[ui.InteractionDisabled]
	removed_pressed  ecs.RemovedComponents[ui.Pressed]
	commands         ecs.Commands
}

fn (mut s UpdateMenuitemStylesRemove) run() ! {
	mut removed := s.removed_disabled.read()
	removed << s.removed_pressed.read()
	for e in removed {
		it := s.q_menuitems.get(e) or { continue }
		set_menuitem_colors(it.entity, it.disabled.value, it.pressed.value, it.hovered.hovered,
			is_focused_visible(s.focus.get(), s.focus_visible.get(), it.entity), it.bg_color.token,
			it.font_color.token, mut s.commands)
	}
}

// UpdateMenuitemStylesFocusChanged restyles every menu item when the focus
// or its visibility changes (Bevy's `update_menuitem_styles_focus_changed`).
struct UpdateMenuitemStylesFocusChanged {
	focus         ecs.Res[input_focus.InputFocus]
	focus_visible ecs.Res[input_focus.InputFocusVisible]
mut:
	q_menuitems ecs.Query[MenuItemStyleItem]
	commands    ecs.Commands
}

fn (mut s UpdateMenuitemStylesFocusChanged) run() ! {
	if !s.focus.is_changed() && !s.focus_visible.is_changed() {
		return
	}
	for it in s.q_menuitems.iter() {
		set_menuitem_colors(it.entity, it.disabled.value, it.pressed.value, it.hovered.hovered,
			is_focused_visible(s.focus.get(), s.focus_visible.get(), it.entity), it.bg_color.token,
			it.font_color.token, mut s.commands)
	}
}

fn menuitem_bg_token(focused bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if focused {
		tokens.menuitem_bg_focused
	} else if pressed {
		tokens.menuitem_bg_pressed
	} else if hovered {
		tokens.menuitem_bg_hover
	} else {
		tokens.menuitem_bg
	}
}

fn set_menuitem_colors(button_ent ecs.Entity, disabled bool, pressed bool, hovered bool, focused bool, bg_color tokens.ThemeToken, font_color tokens.ThemeToken, mut commands ecs.Commands) {
	bg_token := menuitem_bg_token(focused, pressed, hovered)
	font_color_token := if disabled { tokens.menuitem_text_disabled } else { tokens.menuitem_text }
	// Change background color
	if bg_color != bg_token {
		commands.entity(button_ent).insert(ThemeBackgroundColor{bg_token})
	}
	// Change font color
	if font_color != font_color_token {
		commands.entity(button_ent).insert(InheritableThemeTextColor{font_color_token})
	}
}

// FeathersMenuDivider marks a decorative divider between menu items (Bevy's
// `FeathersMenuDivider`).
pub struct FeathersMenuDivider {}

// menu_divider spawns a divider between menu items (Bevy's
// `FeathersMenuDivider` scene).
pub fn menu_divider(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		height:          ui.px(1)
		justify_content: .start
		align_self:      .stretch
		margin:          ui.ui_rect_vertical(ui.px(2))
	})
		.insert(FeathersMenuDivider{})
		.insert(ThemeBackgroundColor{tokens.menu_border}) // Same as menu
}

// MenuPlugin adds the menu item style systems (Bevy's `MenuPlugin`).
pub struct MenuPlugin {}

// build adds the systems in `PickingSystems.last`, after the input dispatch
// so that they use the most recent `InputFocus`.
pub fn (p MenuPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.group([
		ecs.system(UpdateMenuitemStyles{}),
		ecs.system(UpdateMenuitemStylesRemove{}),
		ecs.system(UpdateMenuitemStylesFocusChanged{}),
	]).in_set(ecs.set(picking.PickingSystems.last)).after(ecs.set(input_focus.InputFocusSystems.dispatch)))
}
