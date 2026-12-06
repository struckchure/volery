module input_focus

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log
import volery.pkg.window

// Tab navigation, ported from Bevy 0.20 `bevy_input_focus/src/tab_navigation.rs`.
// Entities with `TabIndex` inside `TabGroup`s are visited in group order, then
// index order, with Tab and Shift+Tab. A modal group keeps navigation inside it.

// TabIndex makes an entity focusable by Tab; negative values are skipped
// (Bevy's `TabIndex`).
pub struct TabIndex {
pub:
	index int
}

// TabGroup groups focusable entities; groups are visited by `order` (Bevy's
// `TabGroup`).
pub struct TabGroup {
pub:
	order int
	modal bool
}

// tab_group returns a group with `order` (Bevy's `TabGroup::new`).
pub fn tab_group(order int) TabGroup {
	return TabGroup{
		order: order
	}
}

// modal_tab_group returns a modal group (Bevy's `TabGroup::modal`).
pub fn modal_tab_group() TabGroup {
	return TabGroup{
		modal: true
	}
}

// NavAction is where to move the focus (Bevy's `NavAction`).
pub enum NavAction {
	next
	previous
	first
	last
}

// TabNavigationErrorKind is why navigation failed (Bevy's
// `TabNavigationError` variants).
pub enum TabNavigationErrorKind {
	no_tab_groups
	no_focusable_entities
	failed_to_navigate_to_next_focusable_entity
	no_tab_group_for_current_focus
}

// TabNavigationError is a failed navigation (Bevy's `TabNavigationError`).
// For `no_tab_group_for_current_focus`, `new_focus` is still the entity to
// focus.
pub struct TabNavigationError {
	Error
pub:
	kind           TabNavigationErrorKind
	previous_focus ecs.Entity
	new_focus      ecs.Entity
}

// msg prints Bevy's message.
pub fn (e TabNavigationError) msg() string {
	return match e.kind {
		.no_tab_groups {
			'No tab groups found'
		}
		.no_focusable_entities {
			'No focusable entities found'
		}
		.failed_to_navigate_to_next_focusable_entity {
			'Failed to navigate to next focusable entity'
		}
		.no_tab_group_for_current_focus {
			'No tab group found for currently focused entity ${e.previous_focus}. Users will not be able to navigate back to this entity.'
		}
	}
}

fn nav_error(kind TabNavigationErrorKind) IError {
	return TabNavigationError{
		kind: kind
	}
}

// TabNavigation finds the next entity to focus (Bevy's `TabNavigation`
// system param, here a view of the world).
pub struct TabNavigation {
	w &ecs.World
}

// tab_navigation returns the navigation view of `w`.
pub fn tab_navigation(w &ecs.World) TabNavigation {
	return TabNavigation{w}
}

fn (n TabNavigation) groups() []ecs.Entity {
	cid := n.w.component_id[TabGroup]() or { return [] }
	return n.w.entities_with_id(cid).filter(n.w.get[ecs.Children](it) != none)
}

// navigate returns the entity `action` moves the focus to.
pub fn (n TabNavigation) navigate(focus &InputFocus, action NavAction) !ecs.Entity {
	if n.groups().len == 0 {
		return nav_error(.no_tab_groups)
	}
	mut group := ?ecs.Entity(none)
	if f := focus.get() {
		for a in n.w.ancestors(f) {
			if n.w.get[TabGroup](a) != none && n.w.get[ecs.Children](a) != none {
				group = a
				break
			}
		}
	}
	return n.navigate_internal(focus.get(), action, group)
}

// initialize returns the entity `action` focuses first inside group `parent`.
pub fn (n TabNavigation) initialize(parent ecs.Entity, action NavAction) !ecs.Entity {
	if n.groups().len == 0 || n.w.get[TabGroup](parent) == none {
		return nav_error(.no_tab_groups)
	}
	return n.navigate_internal(none, action, parent)
}

fn (n TabNavigation) navigate_internal(focus ?ecs.Entity, action NavAction, group ?ecs.Entity) !ecs.Entity {
	e := n.navigate_in_group(group, focus, action)!
	if previous := focus {
		if group == none {
			return TabNavigationError{
				kind:           .no_tab_group_for_current_focus
				previous_focus: previous
				new_focus:      e
			}
		}
	}
	return e
}

struct Focusable {
	entity ecs.Entity
	index  int
	group  int
}

fn (n TabNavigation) navigate_in_group(group ?ecs.Entity, focus ?ecs.Entity, action NavAction) !ecs.Entity {
	mut focusable := []Focusable{}
	mut modal := false
	if g := group {
		if tg := n.w.get[TabGroup](g) {
			if tg.modal {
				modal = true
				for child in n.w.children(g) {
					n.gather_focusable(mut focusable, child, 0)
				}
			}
		}
	}
	if !modal {
		mut groups := n.groups().filter(!(n.w.get[TabGroup](it) or { &TabGroup{} }).modal)
		groups.sort_with_compare(fn [n] (a &ecs.Entity, b &ecs.Entity) int {
			oa := (n.w.get[TabGroup](*a) or { &TabGroup{} }).order
			ob := (n.w.get[TabGroup](*b) or { &TabGroup{} }).order
			return oa - ob
		})
		for i, g in groups {
			n.gather_focusable(mut focusable, g, i)
		}
	}
	if focusable.len == 0 {
		return nav_error(.no_focusable_entities)
	}
	// Stable: by group, then index (Bevy's `sort_by` is stable too).
	focusable.sort_with_compare(fn (a &Focusable, b &Focusable) int {
		if a.group != b.group {
			return a.group - b.group
		}
		return a.index - b.index
	})
	mut index := -1
	if f := focus {
		for i, it in focusable {
			if it.entity == f {
				index = i
				break
			}
		}
	}
	count := focusable.len
	next := match action {
		.next {
			if index >= 0 { (index + 1) % count } else { 0 }
		}
		.previous {
			if index >= 0 { (index + count - 1) % count } else { count - 1 }
		}
		.first { 0 }
		.last { count - 1 }
	}
	if next < 0 || next >= count {
		return nav_error(.failed_to_navigate_to_next_focusable_entity)
	}
	return focusable[next].entity
}

fn (n TabNavigation) gather_focusable(mut out []Focusable, parent ecs.Entity, group_idx int) {
	is_group := n.w.get[TabGroup](parent) != none && n.w.get[ecs.Children](parent) != none
	if n.w.get[TabGroup](parent) == none {
		if v := n.w.get[camera.InheritedVisibility](parent) {
			if !v.get() {
				return
			}
		}
		if ti := n.w.get[TabIndex](parent) {
			if ti.index >= 0 {
				out << Focusable{parent, ti.index, group_idx}
			}
		}
		for child in n.w.children(parent) {
			if n.w.get[TabGroup](child) == none || n.w.get[ecs.Children](child) == none {
				n.gather_focusable(mut out, child, group_idx)
			}
		}
	} else if is_group {
		tg := n.w.get[TabGroup](parent) or { return }
		if !tg.modal {
			for child in n.w.children(parent) {
				n.gather_focusable(mut out, child, group_idx)
			}
		}
	}
}

// AcquireFocusTabIndex focuses an entity with `TabIndex` that asked for focus
// (Bevy's `acquire_focus_tab_index`). It is idempotent, since both
// `TabNavigationPlugin` and `PointerFocusPlugin` add it, as in Bevy.
pub struct AcquireFocusTabIndex {
mut:
	ev        ecs.On[AcquireFocus]
	focusable ecs.Query[TabIndexItem]
	focus     ecs.ResMut[InputFocus]
}

struct TabIndexItem {
	entity    ecs.Entity
	with_tab  ecs.With[TabIndex]
	no_window ecs.Without[window.Window]
}

fn (mut o AcquireFocusTabIndex) run() ! {
	e := o.ev.entity()
	if _ := o.focusable.get(e) {
		o.ev.propagate(false)
		if cur := o.focus.get().get() {
			if cur == e {
				return
			}
		}
		o.focus.get_mut().set(e, .navigated)
	}
}

// TabNavigationPlugin adds Tab handling on the primary window and focus on
// `AcquireFocus` (Bevy's `TabNavigationPlugin`).
pub struct TabNavigationPlugin {}

// build adds the setup system and the observer.
pub fn (p TabNavigationPlugin) build(mut a app.App) {
	a.add_systems(app.startup, ecs.system(SetupTabNavigation{}))
	a.add_observer(ecs.observer(AcquireFocusTabIndex{}))
}

// SetupTabNavigation watches each primary window for Tab (Bevy's
// `setup_tab_navigation`).
pub struct SetupTabNavigation {
mut:
	windows  ecs.Query[PrimaryWindowItem]
	commands ecs.Commands
}

fn (mut s SetupTabNavigation) run() ! {
	for win in s.windows.iter() {
		s.commands.entity(win.entity).observe(ecs.observer(HandleTabNavigation{}))
	}
}

// HandleTabNavigation moves the focus on Tab and Shift+Tab (Bevy's
// `handle_tab_navigation`). It reads the world for navigation and changes the
// focus through commands, applied when the event finishes.
pub struct HandleTabNavigation {
	world ecs.WorldAccess // read-only: with `mut:` it would be exclusive and conflict with Commands
mut:
	ev       ecs.On[FocusedInput[input.KeyboardInput]]
	commands ecs.Commands
}

fn (mut o HandleTabNavigation) run() ! {
	key := o.ev.event().input
	if key.key_code != .tab || key.state != .pressed || key.repeat {
		return
	}
	w := o.world.get()
	focus := w.get_resource[InputFocus]() or { return }
	keys := w.get_resource[input.ButtonInput[input.KeyCode]]() or { return }
	action := if keys.pressed(.shift_left) || keys.pressed(.shift_right) {
		NavAction.previous
	} else {
		NavAction.next
	}
	next := tab_navigation(w).navigate(focus, action) or {
		log.target('volery_input_focus').warn('Tab navigation error: ${err.msg()}')
		if err is TabNavigationError && err.kind == .no_tab_group_for_current_focus {
			o.ev.propagate(false)
			set_focus_visible(mut o.commands, err.new_focus)
		}
		return
	}
	o.ev.propagate(false)
	set_focus_visible(mut o.commands, next)
}

// set_focus_visible queues focusing `e` by navigation, with the focus drawn.
fn set_focus_visible(mut c ecs.Commands, e ecs.Entity) {
	c.queue_command(FocusVisibleCommand{e})
}

struct FocusVisibleCommand {
	e ecs.Entity
}

fn (c FocusVisibleCommand) apply(mut w ecs.World) ! {
	mut f := w.resource_mut[InputFocus]()
	f.get_mut().set(c.e, .navigated)
	mut v := w.resource_mut[InputFocusVisible]()
	v.get_mut().visible = true
}
