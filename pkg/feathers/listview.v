module feathers

import volery.pkg.a11y
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers list view, ported from Bevy 0.20
// `bevy_feathers/src/controls/listview.rs`.

// FeathersListView marks a container that displays a scrolling list of
// rows (Bevy's `FeathersListView`). It is a `ui_widgets.ListBox`: it
// triggers `ui_widgets.ValueChange[ecs.Entity]` when a row is chosen; add
// `ui_widgets.ListboxUpdateSelection` (or an observer of your own) to move
// `ui.Selected`. See `ui_widgets.ListBox` for how to control this widget.
pub struct FeathersListView {}

// ListViewProps are the props of `list_view` (Bevy's
// `FeathersListViewProps`).
@[params]
pub struct ListViewProps {
pub:
	// rows spawns the rows (usually `list_row`s) under the scrolling part.
	rows ?Contents
}

// list_view spawns a list view: an outer frame holding the scrolling part
// with the rows and a vertical scrollbar (Bevy's `FeathersListView` scene).
pub fn list_view(mut c ecs.Commands, props ListViewProps) ecs.EntityCommands {
	// Outer frame that holds the scrollbar
	lv := c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .column
		align_items:     .stretch
		justify_content: .start
		padding:         ui.UiRect{
			right: ui.px(14) // Room for scrollbar
		}
	})
		.insert(FeathersListView{})
		.insert(ScrollbarGutter{ui.px(14)})
		.insert(ui_widgets.ListBox{})
		.insert(a11y.AccessibilityNode{
			role: .list_box
		})
		.insert(input_focus.TabIndex{0})
	// Inner part that scrolls
	inner := c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .column
		align_items:     .stretch
		justify_content: .start
		overflow:        ui.overflow_scroll_y()
	})
		.insert(ui_widgets.ScrollArea{})
		.insert(ecs.ChildOf{lv.id()})
	spawn_contents(mut c, inner.id(), props.rows)
	scrollbar(mut c, target: inner.id(), orientation: .vertical)
		.insert(ui.Node{
			position_type: .absolute
			right:         ui.px(4)
			top:           ui.px(0)
			bottom:        ui.px(0)
			width:         ui.px(6)
			border_radius: ui.border_radius_all(ui.px(3))
		})
		.insert(ecs.ChildOf{lv.id()})
	return lv
}

// FeathersListRow marks a selectable row in a list of items (Bevy's
// `FeathersListRow`).
pub struct FeathersListRow {}

// list_row spawns a list row; add its contents (such as a `caption`) as its
// children (Bevy's `FeathersListRow` scene).
pub fn list_row(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		min_height:      size_row_height
		min_width:       size_row_height
		display:         .flex
		flex_direction:  .row
		justify_content: .start
		align_items:     .center
		padding:         ui.ui_rect_axes(ui.px(8), ui.px(2))
	})
		.insert(FeathersListRow{})
		.insert(a11y.AccessibilityNode{
			role: .list_box_option
		})
		.insert(InheritableThemeTextColor{tokens.listrow_text})
		.insert(ThemeBackgroundColor{tokens.listrow_bg})
		.insert(InheritableFont{
			font:      fonts_regular
			font_size: text.FontSize.px(14)
			weight:    text.font_weight_normal
		})
		.insert(picking.Hovered{})
		.insert(ui_widgets.ListItem{})
}

// ActiveRowOutline marks the focus outline of a list's active row (Bevy's
// `ActiveRowOutline`).
struct ActiveRowOutline {}

struct ListRowStyleChanged {
	hovered  ecs.Changed[picking.Hovered]
	selected ecs.Added[ui.Selected]
	disabled ecs.Added[ui.InteractionDisabled]
}

struct ListRowStyleItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	selected   ecs.Has[ui.Selected]
	hovered    &picking.Hovered
	bg_color   &ThemeBackgroundColor
	font_color &InheritableThemeTextColor
	row        ecs.With[FeathersListRow]
}

struct ListRowStyleChangedItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	selected   ecs.Has[ui.Selected]
	hovered    &picking.Hovered
	bg_color   &ThemeBackgroundColor
	font_color &InheritableThemeTextColor
	row        ecs.With[FeathersListRow]
	changed    ecs.Or[ListRowStyleChanged]
}

// UpdateListrowStyles restyles rows whose state changed (Bevy's
// `update_listrow_styles`).
struct UpdateListrowStyles {
mut:
	q_listrows ecs.Query[ListRowStyleChangedItem]
	commands   ecs.Commands
}

fn (mut s UpdateListrowStyles) run() ! {
	for it in s.q_listrows.iter() {
		set_listrow_styles(it.entity, it.disabled.value, it.selected.value, it.hovered.hovered,
			it.bg_color.token, it.font_color.token, mut s.commands)
	}
}

// UpdateListrowStylesRemove restyles rows that lost `InteractionDisabled` or
// `Selected` (Bevy's `update_listrow_styles_remove`).
struct UpdateListrowStylesRemove {
mut:
	q_listrows       ecs.Query[ListRowStyleItem]
	removed_disabled ecs.RemovedComponents[ui.InteractionDisabled]
	removed_selected ecs.RemovedComponents[ui.Selected]
	commands         ecs.Commands
}

fn (mut s UpdateListrowStylesRemove) run() ! {
	mut removed := s.removed_disabled.read()
	removed << s.removed_selected.read()
	for e in removed {
		it := s.q_listrows.get(e) or { continue }
		set_listrow_styles(it.entity, it.disabled.value, it.selected.value, it.hovered.hovered,
			it.bg_color.token, it.font_color.token, mut s.commands)
	}
}

fn listrow_bg_token(disabled bool, selected bool, hovered bool) tokens.ThemeToken {
	return if !disabled && selected {
		tokens.listrow_bg_selected
	} else if !disabled && hovered {
		tokens.listrow_bg_hover
	} else {
		tokens.listrow_bg
	}
}

fn set_listrow_styles(listrow_ent ecs.Entity, disabled bool, selected bool, hovered bool, bg_color tokens.ThemeToken, font_color tokens.ThemeToken, mut commands ecs.Commands) {
	outline_bg_token := listrow_bg_token(disabled, selected, hovered)
	font_color_token := if disabled { tokens.listrow_text_disabled } else { tokens.listrow_text }
	// Change outline background
	if bg_color != outline_bg_token {
		commands.entity(listrow_ent).insert(ThemeBackgroundColor{outline_bg_token})
	}
	// Change font color
	if font_color != font_color_token {
		commands.entity(listrow_ent).insert(InheritableThemeTextColor{font_color_token})
	}
	// Change cursor shape
	commands.entity(listrow_ent).insert(disabled_cursor(disabled))
}

struct ListBoxActiveItem {
	active &ui_widgets.ActiveDescendant
	_      ecs.With[ui_widgets.ListBox]
}

struct RowOutlineItem {
	entity   ecs.Entity
	child_of &ecs.ChildOf
	_        ecs.With[ActiveRowOutline]
}

// ListViewOnChangeFocus outlines the active row of the focused list box
// while the focus is visible (Bevy's `on_change_focus`).
struct ListViewOnChangeFocus {
	focus         ecs.Res[input_focus.InputFocus]
	focus_visible ecs.Res[input_focus.InputFocusVisible]
mut:
	q_listbox     ecs.Query[ListBoxActiveItem]
	q_row_outline ecs.Query[RowOutlineItem]
	commands      ecs.Commands
}

fn (mut s ListViewOnChangeFocus) run() ! {
	if !s.focus.is_changed() && !s.focus_visible.is_changed() {
		return
	}
	show := s.focus_visible.get().visible
	mut active := ?ecs.Entity(none)
	if focus_entity := s.focus.get().get() {
		if l := s.q_listbox.get(focus_entity) {
			// Highlight the active descendant of the current focused listbox,
			// clear all others.
			active = l.active.active
		}
	}
	highlight_active(mut s.q_row_outline, mut s.commands, active, show)
}

fn highlight_active(mut q_row_outline ecs.Query[RowOutlineItem], mut commands ecs.Commands, active_row ?ecs.Entity, show_highlight bool) {
	// Despawn all active outlines that aren't the current active descendant.
	mut needs_spawn := show_highlight
	for it in q_row_outline.iter() {
		is_active := if a := active_row { a == it.child_of.parent } else { false }
		if is_active && show_highlight {
			// If we already have a highlight for the active element, then do
			// nothing.
			needs_spawn = false
		} else {
			// If this isn't the active highlight, or we are not showing
			// highlights, then despawn any highlight entities.
			commands.entity(it.entity).despawn()
		}
	}
	if active_item := active_row {
		if needs_spawn {
			commands.spawn(ui.Node{
				position_type: .absolute
				left:          ui.px(0)
				right:         ui.px(0)
				top:           ui.px(0)
				bottom:        ui.px(0)
				border:        ui.ui_rect_all(ui.px(2))
				border_radius: ui.border_radius_all(ui.px(3))
			})
				.insert(ThemeBorderColor{tokens.focus_ring})
				.insert(ActiveRowOutline{})
				.insert(ecs.ChildOf{active_item})
		}
	}
}

// ListViewPlugin adds the list row style systems and the active row outline
// (Bevy's `ListViewPlugin`).
pub struct ListViewPlugin {}

// build adds the style systems in `PickingSystems.last` and the outline
// after the menu focus, before the focus change events.
pub fn (p ListViewPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.group([ecs.system(UpdateListrowStyles{}),
		ecs.system(UpdateListrowStylesRemove{})]).in_set(ecs.set(picking.PickingSystems.last)))
	a.add_systems(app.post_update, ecs.system(ListViewOnChangeFocus{}).after(ecs.set(ui_widgets.MenuFocusSystem{}))
		.before(ecs.set(input_focus.InputFocusSystems.focus_change_events)))
}
