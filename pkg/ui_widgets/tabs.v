module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui

// Headless tabs, ported from Bevy 0.20 `bevy_ui_widgets/src/tabs.rs`. A
// `TabList`'s direct `Tab` children are selected by a click, Enter or Space
// (or by focus, with automatic activation), which triggers
// `ValueChange[?ecs.Entity]` on the list; the app (or `TablistSelfUpdate`)
// inserts the new `SelectedTab`. The list keeps one roving tab focusable
// (`TabIndex` 0) and moves the focus with the arrow keys, Home and End;
// `UpdateTablistDerivedState` keeps `ui.Selected` and the tab indices in
// step with the selection and the focus.

// TabActivation says whether moving the focus selects the tab (`automatic`)
// or only Enter and Space do (`manual`) (Bevy's `TabActivation`).
pub enum TabActivation {
	manual
	automatic
}

// TabList marks a list of tabs (Bevy's `TabList`); it is horizontal by
// default and requires `SelectedTab`.
pub struct TabList {
pub mut:
	orientation ControlOrientation = .horizontal
	activation  TabActivation
}

// required returns the components a tab list requires.
pub fn (t TabList) required() []ecs.Required {
	return [ecs.require(SelectedTab{})]
}

// SelectedTab is the list's selected tab, if any (Bevy's
// `SelectedTab(Option<Entity>)`).
pub struct SelectedTab {
pub mut:
	tab ?ecs.Entity
}

// Tab marks a tab, a direct child of its `TabList` (Bevy's `Tab`). It
// requires `ui.Selectable` and `TabIndex{-1}`.
pub struct Tab {}

// required returns the components a tab requires.
pub fn (t Tab) required() []ecs.Required {
	return [ecs.require(ui.Selectable{}), ecs.require(input_focus.TabIndex{-1})]
}

// TabPlugin adds the tab observers and the derived state system (Bevy's
// `TabPlugin`).
pub struct TabPlugin {}

// build adds the observers and `UpdateTablistDerivedState` in `PostUpdate`.
pub fn (p TabPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(TablistOnClick{}))
	a.add_observer(ecs.observer(TabOnKeyInput{}))
	a.add_systems(app.post_update, ecs.system(UpdateTablistDerivedState{}).after(ecs.set(MenuFocusSystem{}))
		.before(ecs.set(input_focus.InputFocusSystems.focus_change_events)))
}

fn same_entity(a ?ecs.Entity, b ecs.Entity) bool {
	if e := a {
		return e == b
	}
	return false
}

fn trigger_tab_selection(mut commands ecs.Commands, list ecs.Entity, tab ecs.Entity) {
	commands.trigger(ValueChange[?ecs.Entity]{
		entity:   list
		value:    ?ecs.Entity(tab)
		is_final: true
	})
}

struct TabListItem {
	entity ecs.Entity
	_      ecs.With[TabList]
}

// TablistSelfUpdate inserts the `SelectedTab` of a list's
// `ValueChange[?ecs.Entity]` (Bevy's `tablist_self_update` observer).
pub struct TablistSelfUpdate {
mut:
	ev       ecs.On[ValueChange[?ecs.Entity]]
	q_lists  ecs.Query[TabListItem]
	commands ecs.Commands
}

fn (mut o TablistSelfUpdate) run() ! {
	ev := o.ev.event()
	if o.q_lists.contains(ev.entity) {
		o.commands.entity(ev.entity).insert(SelectedTab{ev.value})
	}
}

struct TabListClickItem {
	selection &SelectedTab
	disabled  ecs.Has[ui.InteractionDisabled]
	_         ecs.With[TabList]
}

struct TabState {
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[Tab]
}

struct TablistOnClick {
mut:
	ev        ecs.On[picking.PointerClick]
	q_lists   ecs.Query[TabListClickItem]
	q_tabs    ecs.Query[TabState]
	q_parents ecs.Query[ParentItem]
	commands  ecs.Commands
}

// run selects the clicked tab of the list (Bevy's `tablist_on_click`); the
// click is handled at the list, so the tab is found from the original target.
fn (mut o TablistOnClick) run() ! {
	if o.ev.event().button != .primary {
		return
	}
	list := o.ev.entity()
	l := o.q_lists.get(list) or { return }
	target := o.ev.original_entity()
	mut tab := ?ecs.Entity(none)
	if o.q_tabs.contains(target) {
		tab = target
	} else {
		for ancestor in ancestors_of(mut o.q_parents, target) {
			if ancestor == list {
				break
			}
			if o.q_tabs.contains(ancestor) {
				tab = ancestor
				break
			}
		}
	}
	t := tab or { return }
	parent := o.q_parents.get(t) or { return }
	if parent.child_of.parent != list {
		return
	}
	ts := o.q_tabs.get(t) or { return }
	if l.disabled.value || ts.disabled.value {
		return
	}
	o.ev.propagate(false)
	if !same_entity(l.selection.tab, t) {
		trigger_tab_selection(mut o.commands, list, t)
	}
}

struct TabListKeyItem {
	list      &TabList
	selection &SelectedTab
	children  &ecs.Children
	disabled  ecs.Has[ui.InteractionDisabled]
}

enum TabNav {
	previous
	next
	first
	last
	activate
}

struct TabOnKeyInput {
mut:
	ev        ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q_lists   ecs.Query[TabListKeyItem]
	q_tabs    ecs.Query[TabState]
	q_parents ecs.Query[ParentItem]
	focus     ecs.ResMut[input_focus.InputFocus]
	visible   ecs.ResMut[input_focus.InputFocusVisible]
	commands  ecs.Commands
}

// run moves the focus between the list's enabled tabs, or selects the focused
// tab on Enter or Space (Bevy's `tab_on_key_input`).
fn (mut o TabOnKeyInput) run() ! {
	e := o.ev.entity()
	ts := o.q_tabs.get(e) or { return }
	parent := o.q_parents.get(e) or { return }
	list_id := parent.child_of.parent
	l := o.q_lists.get(list_id) or { return }
	if l.disabled.value {
		return
	}
	k := o.ev.event().input
	if k.state != .pressed || k.repeat {
		return
	}
	horizontal := l.list.orientation == .horizontal
	nav := match k.key_code {
		.arrow_left {
			if !horizontal {
				return
			}
			TabNav.previous
		}
		.arrow_right {
			if !horizontal {
				return
			}
			TabNav.next
		}
		.arrow_up {
			if horizontal {
				return
			}
			TabNav.previous
		}
		.arrow_down {
			if horizontal {
				return
			}
			TabNav.next
		}
		.home {
			TabNav.first
		}
		.end {
			TabNav.last
		}
		.enter, .space {
			TabNav.activate
		}
		else {
			return
		}
	}
	if nav == .activate {
		if ts.disabled.value {
			return
		}
		o.ev.propagate(false)
		if !same_entity(l.selection.tab, e) {
			trigger_tab_selection(mut o.commands, list_id, e)
		}
		return
	}
	o.ev.propagate(false)
	mut enabled := []ecs.Entity{}
	for child in l.children.entities {
		st := o.q_tabs.get(child) or { continue }
		if !st.disabled.value {
			enabled << child
		}
	}
	if enabled.len == 0 {
		return
	}
	mut current := enabled.index(e)
	if current < 0 {
		if sel := l.selection.tab {
			current = enabled.index(sel)
		}
	}
	next_index := match nav {
		.previous {
			if current > 0 { current - 1 } else { enabled.len - 1 }
		}
		.next {
			if current < 0 { 0 } else { (current + 1) % enabled.len }
		}
		.first { 0 }
		else { enabled.len - 1 }
	}
	next := enabled[next_index]
	if !same_entity(o.focus.get().get(), next) {
		o.focus.get_mut().set(next, .navigated)
	}
	o.visible.get_mut().visible = true
	if l.list.activation == .automatic && !same_entity(l.selection.tab, next) {
		trigger_tab_selection(mut o.commands, list_id, next)
	}
}

struct TabListDerivedItem {
	selection &SelectedTab
	children  &ecs.Children
	_         ecs.With[TabList]
}

struct TabDerivedItem {
	disabled  ecs.Has[ui.InteractionDisabled]
	selected  ecs.Has[ui.Selected]
	tab_index &input_focus.TabIndex
	_         ecs.With[Tab]
}

// UpdateTablistDerivedState keeps each list's `ui.Selected` on its valid
// selection and `TabIndex` 0 on its roving tab (the focused tab, else the
// selected one, else the first enabled one) (Bevy's
// `update_tablist_derived_state`).
pub struct UpdateTablistDerivedState {
mut:
	q_lists  ecs.Query[TabListDerivedItem]
	q_tabs   ecs.Query[TabDerivedItem]
	focus    ecs.Res[input_focus.InputFocus] @[optional]
	commands ecs.Commands
}

fn (mut s UpdateTablistDerivedState) run() ! {
	mut focus_e := ?ecs.Entity(none)
	if f := s.focus.opt() {
		focus_e = f.get()
	}
	for l in s.q_lists.iter() {
		kids := l.children.entities
		mut selected := ?ecs.Entity(none)
		if sel := l.selection.tab {
			if sel in kids && s.is_enabled_tab(sel) {
				selected = sel
			}
		}
		mut roving := ?ecs.Entity(none)
		if fe := focus_e {
			if fe in kids && s.is_enabled_tab(fe) {
				roving = fe
			}
		}
		if roving == none {
			roving = selected
		}
		if roving == none {
			for child in kids {
				if s.is_enabled_tab(child) {
					roving = child
					break
				}
			}
		}
		for child in kids {
			t := s.q_tabs.get(child) or { continue }
			should_select := same_entity(selected, child)
			if should_select && !t.selected.value {
				s.commands.entity(child).insert(ui.Selected{})
			} else if !should_select && t.selected.value {
				s.commands.entity(child).remove[ui.Selected]()
			}
			desired := if same_entity(roving, child) { 0 } else { -1 }
			if t.tab_index.index != desired {
				s.commands.entity(child).insert(input_focus.TabIndex{desired})
			}
		}
	}
}

fn (mut s UpdateTablistDerivedState) is_enabled_tab(e ecs.Entity) bool {
	t := s.q_tabs.get(e) or { return false }
	return !t.disabled.value
}
