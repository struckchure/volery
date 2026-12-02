module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui

// The headless list box, ported from Bevy 0.20 `bevy_ui_widgets/src/list.rs`.
// The list box is focusable; its `ListItem` descendants are not. The arrow
// keys, Home and End move the `ActiveDescendant` (and scroll it into view);
// Enter, Space or a click select a row, which triggers
// `ValueChange[ecs.Entity]` on the list box (or `ReselectListRow` for the
// selected row). The app (or `ListboxUpdateSelection`) moves `ui.Selected`.

// ListBox marks a list box (Bevy's `ListBox`). It requires
// `ActiveDescendant`.
pub struct ListBox {}

// required returns the components a list box requires.
pub fn (l ListBox) required() []ecs.Required {
	return [ecs.require(ActiveDescendant{})]
}

// ListBoxMultiSelect marks a list box that allows several selected rows
// (Bevy's `ListBoxMultiSelect`; like Bevy's, the observers do not use it yet).
pub struct ListBoxMultiSelect {}

// ListItem marks a list row (Bevy's `ListItem`). It requires
// `ui.Selectable`.
pub struct ListItem {}

// required returns the components a row requires.
pub fn (l ListItem) required() []ecs.Required {
	return [ecs.require(ui.Selectable{})]
}

// ActiveDescendant is the row the keyboard acts on while the list box is
// focused (Bevy's `ActiveDescendant(Option<Entity>)`); insert a new one to
// change it.
pub struct ActiveDescendant {
pub:
	active ?ecs.Entity
}

// ReselectListRow tells the list box at `entity` that its selected `row` was
// selected again (Bevy's `ReselectListRow`; its `source` is `entity` here).
pub struct ReselectListRow {
pub:
	entity ecs.Entity
	row    ecs.Entity
}

// SetSelected selects `row` of the list box at `entity` from other inputs
// (Bevy's `SetSelected`).
pub struct SetSelected {
pub:
	entity ecs.Entity
	row    ecs.Entity
}

// ListBoxPlugin adds the list box observers (Bevy's `ListBoxPlugin`).
pub struct ListBoxPlugin {}

// build adds the observers.
pub fn (p ListBoxPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(ListboxOnKeyInput{}))
	a.add_observer(ecs.observer(ListboxOnRowClick{}))
	a.add_observer(ecs.observer(ListboxFocusGained{}))
	a.add_observer(ecs.observer(ListboxFocusLost{}))
	a.add_observer(ecs.observer(ListboxOnSetSelected{}))
}

struct ListBoxItem {
	entity ecs.Entity
	active &ActiveDescendant
	_      ecs.With[ListBox]
}

struct ListRowState {
	selected ecs.Has[ui.Selected]
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[ListItem]
}

struct ListRow {
	id       ecs.Entity
	selected bool
	disabled bool
}

// list_rows returns the list box's rows, breadth first; with `enabled_only`,
// disabled rows are left out.
fn list_rows(mut q_kids ecs.Query[ChildrenItem], mut q_rows ecs.Query[ListRowState], listbox ecs.Entity, enabled_only bool) []ListRow {
	mut out := []ListRow{}
	for child in descendants_of(mut q_kids, listbox) {
		st := q_rows.get(child) or { continue }
		if enabled_only && st.disabled.value {
			continue
		}
		out << ListRow{
			id:       child
			selected: st.selected.value
			disabled: st.disabled.value
		}
	}
	return out
}

fn select_row(mut commands ecs.Commands, listbox ecs.Entity, row ListRow) {
	if row.selected {
		commands.trigger(ReselectListRow{listbox, row.id})
	} else {
		commands.trigger(ValueChange[ecs.Entity]{
			entity:   listbox
			value:    row.id
			is_final: true
		})
	}
}

struct ListboxOnKeyInput {
mut:
	ev       ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q_list   ecs.Query[ListBoxItem]
	q_rows   ecs.Query[ListRowState]
	q_kids   ecs.Query[ChildrenItem]
	commands ecs.Commands
	visible  ecs.ResMut[input_focus.InputFocusVisible]
}

// run moves the active row, or selects it on Enter or Space (Bevy's
// `listbox_on_key_input`). Unlike the other keys, these consider disabled rows
// too, as Bevy does.
fn (mut o ListboxOnKeyInput) run() ! {
	listbox := o.ev.entity()
	l := o.q_list.get(listbox) or { return }
	k := o.ev.event().input
	if k.state != .pressed || k.repeat {
		return
	}
	if k.key_code !in [.arrow_up, .arrow_down, .arrow_left, .arrow_right, .home, .end, .space,
		.enter] {
		return
	}
	o.ev.propagate(false)
	rows := list_rows(mut o.q_kids, mut o.q_rows, listbox, false)
	if rows.len == 0 {
		return
	}
	mut prev := -1
	if active := l.active.active {
		for i, r in rows {
			if r.id == active {
				prev = i
				break
			}
		}
	}
	if prev < 0 {
		for i, r in rows {
			if r.selected {
				prev = i
				break
			}
		}
	}
	last := rows.len - 1
	next := match k.key_code {
		.arrow_up, .arrow_left {
			if prev <= 0 { last } else { prev - 1 }
		}
		.arrow_down, .arrow_right {
			if prev < 0 || prev >= last { 0 } else { prev + 1 }
		}
		.home {
			0
		}
		.end {
			last
		}
		else {
			if prev >= 0 && !rows[prev].disabled {
				select_row(mut o.commands, listbox, rows[prev])
			}
			return
		}
	}
	next_id := rows[next].id
	if prev != next {
		o.visible.get_mut().visible = true
		o.commands.entity(listbox).insert(ActiveDescendant{next_id})
	}
	o.commands.trigger(ScrollIntoView{next_id})
}

struct ListBoxOnly {
	_ ecs.With[ListBox]
}

struct ListboxOnRowClick {
mut:
	ev        ecs.On[picking.PointerClick]
	q_list    ecs.Query[ListBoxOnly]
	q_rows    ecs.Query[ListRowState]
	q_parents ecs.Query[ParentItem]
	q_kids    ecs.Query[ChildrenItem]
	commands  ecs.Commands
}

// run makes the clicked row active and selects it (Bevy's
// `listbox_on_row_click`); the click is handled at the list box, from the
// original target.
fn (mut o ListboxOnRowClick) run() ! {
	listbox := o.ev.entity()
	if !o.q_list.contains(listbox) {
		return
	}
	target := o.ev.original_entity()
	mut row := ?ecs.Entity(none)
	if o.q_rows.contains(target) {
		row = target
	} else {
		for ancestor in ancestors_of(mut o.q_parents, target) {
			if o.q_list.contains(ancestor) {
				return
			}
			if o.q_rows.contains(ancestor) {
				row = ancestor
				break
			}
		}
	}
	row_id := row or { return }
	o.commands.entity(listbox).insert(ActiveDescendant{row_id})
	st := o.q_rows.get(row_id) or { return }
	if st.disabled.value {
		return
	}
	rows := list_rows(mut o.q_kids, mut o.q_rows, listbox, true)
	if rows.len == 0 {
		return
	}
	o.ev.propagate(false)
	for r in rows {
		if r.selected {
			if r.id == row_id {
				o.commands.trigger(ReselectListRow{listbox, row_id})
				return
			}
			break
		}
	}
	o.commands.trigger(ValueChange[ecs.Entity]{
		entity:   listbox
		value:    row_id
		is_final: true
	})
}

struct ListboxFocusGained {
mut:
	ev       ecs.On[input_focus.FocusGained]
	q_list   ecs.Query[ListBoxItem]
	q_rows   ecs.Query[ListRowState]
	q_kids   ecs.Query[ChildrenItem]
	commands ecs.Commands
}

// run gives a focused list box an active row: the first selected enabled row,
// else the first enabled row (Bevy's `listbox_focus_gained`).
fn (mut o ListboxFocusGained) run() ! {
	l := o.q_list.get(o.ev.entity()) or { return }
	if l.active.active != none {
		return
	}
	rows := list_rows(mut o.q_kids, mut o.q_rows, l.entity, true)
	if rows.len == 0 {
		return
	}
	mut first := rows[0].id
	for r in rows {
		if r.selected {
			first = r.id
			break
		}
	}
	o.commands.entity(l.entity).insert(ActiveDescendant{first})
}

struct ListboxFocusLost {
mut:
	ev       ecs.On[input_focus.FocusLost]
	q_list   ecs.Query[ListBoxItem]
	commands ecs.Commands
}

// run clears the active row of a list box that lost the focus (Bevy's
// `listbox_focus_lost`).
fn (mut o ListboxFocusLost) run() ! {
	l := o.q_list.get(o.ev.entity()) or { return }
	o.commands.entity(l.entity).insert(ActiveDescendant{})
}

struct ListboxOnSetSelected {
mut:
	ev       ecs.On[SetSelected]
	q_list   ecs.Query[ListBoxOnly]
	q_rows   ecs.Query[ListRowState]
	commands ecs.Commands
}

fn (mut o ListboxOnSetSelected) run() ! {
	ev := o.ev.event()
	if !o.q_list.contains(ev.entity) {
		return
	}
	st := o.q_rows.get(ev.row) or { return }
	if st.disabled.value {
		return
	}
	select_row(mut o.commands, ev.entity, ListRow{ev.row, st.selected.value, false})
}

// ListboxUpdateSelection moves `ui.Selected` to the row of a list box's
// `ValueChange[ecs.Entity]` (Bevy's `listbox_update_selection` observer). The
// list box is the event's target, or else the row's nearest list box
// ancestor.
pub struct ListboxUpdateSelection {
mut:
	ev        ecs.On[ValueChange[ecs.Entity]]
	q_list    ecs.Query[ListBoxOnly]
	q_rows    ecs.Query[ListRowState]
	q_parents ecs.Query[ParentItem]
	q_kids    ecs.Query[ChildrenItem]
	commands  ecs.Commands
}

fn (mut o ListboxUpdateSelection) run() ! {
	ev := o.ev.event()
	row := ev.value
	mut listbox := ?ecs.Entity(none)
	if o.q_list.contains(ev.entity) {
		listbox = ev.entity
	} else {
		for ancestor in ancestors_of(mut o.q_parents, row) {
			if o.q_list.contains(ancestor) {
				listbox = ancestor
				break
			}
		}
	}
	lb := listbox or { return }
	for r in list_rows(mut o.q_kids, mut o.q_rows, lb, true) {
		if r.id == row {
			if !r.selected {
				o.commands.entity(r.id).insert(ui.Selected{})
			}
		} else if r.selected {
			o.commands.entity(r.id).remove[ui.Selected]()
		}
	}
}
