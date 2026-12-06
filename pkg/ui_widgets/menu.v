module ui_widgets

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.log
import volery.pkg.picking
import volery.pkg.ui

// Headless menus, ported from Bevy 0.20 `bevy_ui_widgets/src/menu.rs`. A
// `MenuButton` toggles its menu with `MenuEvent`s; the app opens and closes the
// `MenuPopup` (usually a `Popover`) in response. An opening popup focuses its
// first or last item; a popup that loses the focus closes; items activate on
// click, Enter or Space and close the menu; the arrow keys, Home and End move
// between items.

// MenuActionKind is what a `MenuEvent` asks for (Bevy's `MenuAction`
// variants).
pub enum MenuActionKind {
	open
	toggle
	close_all
	focus_root
}

// MenuAction is a `MenuEvent`'s request; `nav` is which item an `open`
// focuses (Bevy's `MenuAction`, an enum with data).
pub struct MenuAction {
pub:
	kind MenuActionKind
	nav  input_focus.NavAction
}

// menu_open asks to open the menu, focusing the item `nav` picks (Bevy's
// `MenuAction::Open`).
pub fn menu_open(nav input_focus.NavAction) MenuAction {
	return MenuAction{.open, nav}
}

// menu_toggle asks to open or close the menu (Bevy's `MenuAction::Toggle`).
pub const menu_toggle = MenuAction{
	kind: .toggle
}

// menu_close_all asks to close the whole menu stack (Bevy's
// `MenuAction::CloseAll`).
pub const menu_close_all = MenuAction{
	kind: .close_all
}

// menu_focus_root asks to focus the menu's button (Bevy's
// `MenuAction::FocusRoot`).
pub const menu_focus_root = MenuAction{
	kind: .focus_root
}

// MenuEvent is a menu request from `entity`, bubbling up to whoever manages
// the menu (Bevy's `MenuEvent`; its `source` is `entity` here).
@[ecs.Propagate]
pub struct MenuEvent {
pub:
	entity ecs.Entity
	action MenuAction
}

// MenuLayout is how a popup's items are laid out, for arrow navigation (Bevy's
// `MenuLayout`).
pub enum MenuLayout {
	column
	row
	grid
}

// MenuPopup marks a menu's popup (Bevy's `MenuPopup`). It requires a modal
// `TabGroup` and a closed `MenuFocusState`.
pub struct MenuPopup {
pub mut:
	layout MenuLayout
}

// required returns the components a popup requires.
pub fn (m MenuPopup) required() []ecs.Required {
	return [ecs.require(input_focus.modal_tab_group()), ecs.require(MenuFocusState{})]
}

// MenuItem marks a menu item (Bevy's `MenuItem`).
pub struct MenuItem {}

// MenuFocus is a popup's focus state (Bevy's `MenuFocusState` variants).
pub enum MenuFocus {
	closed
	opening
	open
}

// MenuFocusState is a popup's focus state: `opening` focuses the item `nav`
// picks at the next `MenuAcquireFocus` (Bevy's `MenuFocusState`, an enum with
// data).
pub struct MenuFocusState {
pub mut:
	state MenuFocus
	nav   input_focus.NavAction
}

// menu_opening returns the state of a popup that will focus the item `nav`
// picks (Bevy's `MenuFocusState::Opening`).
pub fn menu_opening(nav input_focus.NavAction) MenuFocusState {
	return MenuFocusState{.opening, nav}
}

// MenuFocusSystem is the set of `MenuAcquireFocus` (Bevy's `MenuFocusSystem`).
pub struct MenuFocusSystem {}

// MenuButton marks the button that opens a menu (Bevy's `MenuButton`). It
// requires `Button` and `ActivateOnPress`.
pub struct MenuButton {}

// required returns the components a menu button requires.
pub fn (m MenuButton) required() []ecs.Required {
	return [ecs.require(Button{}), ecs.require(ActivateOnPress{})]
}

// MenuPlugin adds the menu systems and observers (Bevy's `MenuPlugin`).
pub struct MenuPlugin {}

// build adds the focus systems in `PostUpdate` and the observers.
pub fn (p MenuPlugin) build(mut a app.App) {
	a.add_systems(app.post_update, ecs.chain([
		ecs.system(MenuAcquireFocus{}).in_set(ecs.set(MenuFocusSystem{})),
		ecs.system(MenuOnLoseFocus{}),
	]).after(ecs.set(camera.VisibilitySystems.visibility_propagate)).before(ecs.set(input_focus.InputFocusSystems.focus_change_events))
		.before(ecs.set(ui.UiSystems.post_layout)))
	a.add_observer(ecs.observer(MenuOnKeyEvent{}))
	a.add_observer(ecs.observer(MenuItemOnPointerDown{}))
	a.add_observer(ecs.observer(MenuItemOnPointerUp{}))
	a.add_observer(ecs.observer(MenuItemOnPointerClick{}))
	a.add_observer(ecs.observer(MenuItemOnPointerDragEnd{}))
	a.add_observer(ecs.observer(MenuItemOnPointerCancel{}))
	a.add_observer(ecs.observer(MenuButtonOnKeyEvent{}))
	a.add_observer(ecs.observer(MenuButtonOnActivate{}))
}

struct MenuStateItem {
	entity ecs.Entity
	state  &MenuFocusState
	_      ecs.With[MenuPopup]
}

// MenuAcquireFocus focuses the first or last item of each opening popup
// (Bevy's `menu_acquire_focus`). It is exclusive: tab navigation reads the
// world.
pub struct MenuAcquireFocus {
mut:
	world ecs.WorldAccess
}

fn (mut s MenuAcquireFocus) run() ! {
	mut w := s.world.get_mut()
	qs := w.query[MenuStateItem]()
	mut opening := []MenuStateItem{}
	for m in qs.iter(w) {
		if m.state.state == .opening {
			opening << m
		}
	}
	for m in opening {
		next := input_focus.tab_navigation(w).initialize(m.entity, m.state.nav) or {
			log.target('volery_ui_widgets').warn('No focusable menu items for popup menu: ${m.entity}, error: ${err.msg()}')
			continue
		}
		w.insert(m.entity, MenuFocusState{
			state: .open
		}) or {}
		mut f := w.resource_mut[input_focus.InputFocus]()
		f.get_mut().set(next, .navigated)
	}
}

struct MenuStateMut {
	entity ecs.Entity
	_      ecs.With[MenuPopup]
mut:
	state &MenuFocusState
}

// MenuOnLoseFocus closes each open popup that no longer holds the focus
// (Bevy's `menu_on_lose_focus`).
pub struct MenuOnLoseFocus {
mut:
	q_menus   ecs.Query[MenuStateMut]
	q_parents ecs.Query[ParentItem]
	focus     ecs.Res[input_focus.InputFocus]
	commands  ecs.Commands
}

fn (mut s MenuOnLoseFocus) run() ! {
	focus := s.focus.get().get()
	for mut m in s.q_menus.iter_mut() {
		if m.state.state == .closed {
			continue
		}
		mut contains := false
		if fe := focus {
			contains = fe == m.entity || m.entity in ancestors_of(mut s.q_parents, fe)
		}
		if !contains {
			unsafe {
				*m.state = MenuFocusState{}
			}
			s.commands.trigger(MenuEvent{m.entity, menu_close_all})
		}
	}
}

// close_menu_from_item triggers the item's `Activate`, then focuses the menu
// button and closes the stack.
fn close_menu_from_item(mut commands ecs.Commands, e ecs.Entity) {
	commands.trigger(Activate{e})
	commands.trigger(MenuEvent{e, menu_focus_root})
	commands.trigger(MenuEvent{e, menu_close_all})
}

// MenuOnKeyEvent handles keys on a focused item (Enter, Space) or popup
// (Escape, arrows, Home, End) (Bevy's `menu_on_key_event`). It reads the world
// for tab navigation and moves the focus through commands, applied when the
// key event finishes.
struct MenuOnKeyEvent {
	world ecs.WorldAccess
mut:
	ev       ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	commands ecs.Commands
}

fn (mut o MenuOnKeyEvent) run() ! {
	w := o.world.get()
	e := o.ev.entity()
	k := o.ev.event().input
	if w.get[MenuItem](e) != none {
		if w.get[ui.InteractionDisabled](e) != none || k.repeat || k.state != .pressed {
			return
		}
		if k.key_code == .enter || k.key_code == .space {
			o.ev.propagate(false)
			close_menu_from_item(mut o.commands, e)
		}
		return
	}
	menu := w.get[MenuPopup](e) or { return }
	if k.repeat || k.state != .pressed {
		return
	}
	action := match k.key_code {
		.escape {
			o.ev.propagate(false)
			o.commands.trigger(MenuEvent{e, menu_close_all})
			o.commands.trigger(MenuEvent{e, menu_focus_root})
			return
		}
		.arrow_up {
			if menu.layout != .column {
				return
			}
			input_focus.NavAction.previous
		}
		.arrow_down {
			if menu.layout != .column {
				return
			}
			input_focus.NavAction.next
		}
		.arrow_left {
			if menu.layout != .row {
				return
			}
			input_focus.NavAction.previous
		}
		.arrow_right {
			if menu.layout != .row {
				return
			}
			input_focus.NavAction.next
		}
		.home {
			input_focus.NavAction.first
		}
		.end {
			input_focus.NavAction.last
		}
		else {
			return
		}
	}
	o.ev.propagate(false)
	f := unsafe { &input_focus.InputFocus(w.get_resource[input_focus.InputFocus]() or { return }) }
	next := input_focus.tab_navigation(w).navigate(f, action) or {
		o.commands.queue_command(MenuFocusCommand{})
		return
	}
	o.commands.queue_command(MenuFocusCommand{
		next: next
		set:  true
	})
}

// MenuFocusCommand moves the focus to `next`, or clears it.
struct MenuFocusCommand {
	next ecs.Entity
	set  bool
}

fn (c MenuFocusCommand) apply(mut w ecs.World) ! {
	mut f := w.resource_mut[input_focus.InputFocus]()
	if c.set {
		f.get_mut().set(c.next, .navigated)
	} else {
		f.get_mut().clear()
	}
}

struct MenuItemState {
	pressed  ecs.Has[ui.Pressed]
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[MenuItem]
}

struct MenuItemOnPointerClick {
mut:
	ev       ecs.On[picking.PointerClick]
	q        ecs.Query[MenuItemState]
	commands ecs.Commands
}

// run activates a pressed, enabled item and closes the menu (Bevy's
// `menu_item_on_pointer_click`).
fn (mut o MenuItemOnPointerClick) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	o.ev.propagate(false)
	if st.pressed.value && !st.disabled.value {
		close_menu_from_item(mut o.commands, e)
	}
}

struct MenuItemOnPointerDown {
mut:
	ev       ecs.On[picking.PointerPress]
	q        ecs.Query[MenuItemState]
	commands ecs.Commands
}

fn (mut o MenuItemOnPointerDown) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	o.ev.propagate(false)
	if !st.disabled.value && !st.pressed.value {
		o.commands.entity(e).insert(ui.Pressed{})
	}
}

// release_menu_item removes `Pressed` from an enabled, pressed item.
fn release_menu_item(mut q ecs.Query[MenuItemState], mut commands ecs.Commands, e ecs.Entity) bool {
	st := q.get(e) or { return false }
	if !st.disabled.value && st.pressed.value {
		commands.entity(e).remove[ui.Pressed]()
	}
	return true
}

struct MenuItemOnPointerUp {
mut:
	ev       ecs.On[picking.PointerRelease]
	q        ecs.Query[MenuItemState]
	commands ecs.Commands
}

fn (mut o MenuItemOnPointerUp) run() ! {
	if release_menu_item(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct MenuItemOnPointerDragEnd {
mut:
	ev       ecs.On[picking.PointerDragEnd]
	q        ecs.Query[MenuItemState]
	commands ecs.Commands
}

fn (mut o MenuItemOnPointerDragEnd) run() ! {
	if release_menu_item(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct MenuItemOnPointerCancel {
mut:
	ev       ecs.On[picking.PointerCancel]
	q        ecs.Query[MenuItemState]
	commands ecs.Commands
}

fn (mut o MenuItemOnPointerCancel) run() ! {
	if release_menu_item(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct MenuButtonState {
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[MenuButton]
}

struct MenuButtonOnActivate {
mut:
	ev       ecs.On[Activate]
	q        ecs.Query[MenuButtonState]
	commands ecs.Commands
}

// run asks to toggle the menu (Bevy's `menubutton_on_activate`).
fn (mut o MenuButtonOnActivate) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	if !st.disabled.value {
		o.commands.trigger(MenuEvent{e, menu_toggle})
	}
}

struct MenuButtonOnKeyEvent {
mut:
	ev       ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q        ecs.Query[MenuButtonState]
	commands ecs.Commands
}

// run opens the menu at its last item (up, left) or first item (down, right)
// (Bevy's `menubutton_on_key_event`).
fn (mut o MenuButtonOnKeyEvent) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	k := o.ev.event().input
	if st.disabled.value || k.repeat || k.state != .pressed {
		return
	}
	nav := match k.key_code {
		.arrow_up, .arrow_left { input_focus.NavAction.last }
		.arrow_down, .arrow_right { input_focus.NavAction.first }
		else { return }
	}
	o.ev.propagate(false)
	o.commands.trigger(MenuEvent{e, menu_open(nav)})
}
