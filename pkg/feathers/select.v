module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input_focus
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers select, ported from Bevy 0.20
// `bevy_feathers/src/controls/select.rs`.

const select_row_px = f32(28)

// FeathersSelect marks a select control: a menu whose popup is a list of
// options, with the selected option as the button's caption (Bevy's
// `FeathersSelect`). It triggers `ui_widgets.ValueChange[ecs.Entity]`, whose
// value is the chosen row, when the selected option is changed. Trigger
// `ui_widgets.SetSelected` on it to select a row from code.
pub struct FeathersSelect {}

// OptionIndex is an optional index stored on a `list_row` (Bevy's
// `OptionIndex`). `list_rows_from_strings` adds it, so a string based select
// tells which of its strings was selected.
pub struct OptionIndex {
pub:
	index int
}

// list_rows_from_strings returns contents of one `list_row` per string, each
// with a caption and its `OptionIndex`; the row at `selected` is
// `ui.Selected` (Bevy's `list_rows_from_strings`).
pub fn list_rows_from_strings(options []string, selected ?int) Contents {
	return fn [options, selected] (mut c ecs.Commands, parent ecs.Entity) {
		sel := selected or { -1 }
		for i, label in options {
			row := list_row(mut c).insert(OptionIndex{i}).insert(ecs.ChildOf{parent})
			if i == sel {
				row.insert(ui.Selected{})
			}
			caption(mut c, label).insert(ecs.ChildOf{row.id()})
		}
	}
}

// SelectCaption marks the caption which changes with the selected item
// (Bevy's `SelectCaption`).
struct SelectCaption {}

// SelectProps are the props of `select_box` (Bevy's `FeathersSelectProps`).
@[params]
pub struct SelectProps {
pub:
	options     ?Contents      // the option rows (`list_row`s)
	corners     RoundedCorners // corner roundedness
	max_visible int = 8 // maximum visible options before it scrolls
}

// patch_node replaces the entity's `ui.Node` with `f`'s copy of it in a
// queued command, as Bevy's BSN does when a scene adds `Node { … }` on top
// of an inherited one: `patch_node(feathers.list_view(mut c), fn (n ui.Node)
// ui.Node { return ui.Node{ ...n, max_height: ui.px(130) } })`.
pub fn patch_node(ec ecs.EntityCommands, f fn (n ui.Node) ui.Node) ecs.EntityCommands {
	return ec.queue_command(PatchNode{f})
}

struct PatchNode {
	f fn (n ui.Node) ui.Node @[required]
}

fn (c PatchNode) apply(e ecs.Entity, mut w ecs.World) ! {
	mut m := w.get_mut[ui.Node](e) or { return }
	n := c.f(*m.get())
	mut dst := m.get_mut()
	unsafe {
		*dst = n
	}
}

// select_box spawns a select (`select` is a V keyword): a `menu` with a `menu_button` showing the selected
// option and a `menu_popup` holding a `list_view` of the options (Bevy's
// `FeathersSelect` scene).
pub fn select_box(mut c ecs.Commands, props SelectProps) ecs.EntityCommands {
	max_visible := if props.max_visible > 1 { props.max_visible } else { 1 }
	max_height := ui.px(f32(max_visible) * select_row_px)
	s := menu(mut c).insert(FeathersSelect{})
	mb := menu_button(mut c,
		caption: fn (mut cc ecs.Commands, parent ecs.Entity) {
			caption(mut cc, '').insert(SelectCaption{}).insert(ecs.ChildOf{parent})
		}
		corners: props.corners
	)
	patch_node(mb, fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow: 1
		}
	}).insert(ecs.ChildOf{s.id()})
	popup := menu_popup(mut c).insert(ecs.ChildOf{s.id()})
	lv := list_view(mut c, rows: props.options)
		.observe(ecs.observer(ui_widgets.ListboxUpdateSelection{}))
		.observe(ecs.observer(ReEmitListboxValue{}))
		.observe(ecs.observer(ClosePopupOnReselect{}))
	patch_node(lv, fn [max_height] (n ui.Node) ui.Node {
		return ui.Node{
			...n
			max_height: max_height
		}
	}).insert(ecs.ChildOf{popup.id()})
	return s
}

struct FeathersParentItem {
	child_of &ecs.ChildOf
}

// feathers_ancestors returns `e`'s ancestors, nearest first (Bevy's
// `iter_ancestors`), through a `ChildOf` query.
fn feathers_ancestors(mut q ecs.Query[FeathersParentItem], e ecs.Entity) []ecs.Entity {
	mut out := []ecs.Entity{}
	mut cur := e
	for {
		p := q.get(cur) or { break }
		cur = p.child_of.parent
		out << cur
	}
	return out
}

struct FeathersSelectOnly {
	_ ecs.With[FeathersSelect]
}

struct ListBoxOnly {
	_ ecs.With[ui_widgets.ListBox]
}

// ClosePopupOnReselect hides the popup when the selected row is chosen
// again; the event is sent on the list view (Bevy's
// `close_popup_on_reselect`).
struct ClosePopupOnReselect {
mut:
	ev        ecs.On[ui_widgets.ReselectListRow]
	q_popup   ecs.Query[FeathersMenuPopupOnly]
	q_parents ecs.Query[FeathersParentItem]
	commands  ecs.Commands
}

fn (mut o ClosePopupOnReselect) run() ! {
	for ancestor in feathers_ancestors(mut o.q_parents, o.ev.entity()) {
		if o.q_popup.contains(ancestor) {
			o.commands.entity(ancestor).insert(camera.Visibility.hidden)
			break
		}
	}
}

// ReEmitListboxValue triggers the list's `ValueChange[ecs.Entity]` on the
// select and hides the popup (Bevy's `re_emit_listbox_value`).
struct ReEmitListboxValue {
mut:
	ev        ecs.On[ui_widgets.ValueChange[ecs.Entity]]
	q_select  ecs.Query[FeathersSelectOnly]
	q_parents ecs.Query[FeathersParentItem]
	q_popup   ecs.Query[FeathersMenuPopupOnly]
	commands  ecs.Commands
}

fn (mut o ReEmitListboxValue) run() ! {
	mut select_ent := ?ecs.Entity(none)
	mut popup_ent := ?ecs.Entity(none)
	for ancestor in feathers_ancestors(mut o.q_parents, o.ev.entity()) {
		if o.q_select.contains(ancestor) {
			select_ent = ancestor
			break
		}
		if o.q_popup.contains(ancestor) {
			popup_ent = ancestor
		}
	}
	if se := select_ent {
		o.commands.trigger(ui_widgets.ValueChange[ecs.Entity]{
			entity:   se
			value:    o.ev.event().value
			is_final: true
		})
	}
	if pe := popup_ent {
		o.commands.entity(pe).insert(camera.Visibility.hidden)
	}
}

// SelectOnSetSelected forwards a `SetSelected` triggered on a select to its
// list box (Bevy's `select_on_set_selected`).
struct SelectOnSetSelected {
mut:
	ev         ecs.On[ui_widgets.SetSelected]
	q_select   ecs.Query[FeathersSelectOnly]
	q_listbox  ecs.Query[ListBoxOnly]
	q_children ecs.Query[FeathersChildrenItem]
	commands   ecs.Commands
}

fn (mut o SelectOnSetSelected) run() ! {
	ev := o.ev.event()
	if !o.q_select.contains(ev.entity) {
		return
	}
	for descendant in feathers_descendants(mut o.q_children, ev.entity) {
		if o.q_listbox.contains(descendant) {
			o.commands.trigger(ui_widgets.SetSelected{
				entity: descendant
				row:    ev.row
			})
			break
		}
	}
}

struct NewlySelectedRowItem {
	entity   ecs.Entity
	selected ecs.Added[ui.Selected]
	row      ecs.With[FeathersListRow]
}

struct RowTextItem {
	row_text &ui.Text
	_        ecs.Without[SelectCaption]
}

struct SelectCaptionItem {
	_ ecs.With[SelectCaption]
mut:
	caption_text ecs.Mut[ui.Text]
}

// SyncCaption shows a newly selected row's text as its select's caption
// (Bevy's `sync_caption`).
struct SyncCaption {
mut:
	q_newly_selected ecs.Query[NewlySelectedRowItem]
	q_parents        ecs.Query[FeathersParentItem]
	q_children       ecs.Query[FeathersChildrenItem]
	q_text           ecs.Query[RowTextItem]
	q_select         ecs.Query[FeathersSelectOnly]
	q_caption        ecs.Query[SelectCaptionItem]
}

fn (mut s SyncCaption) run() ! {
	for row in s.q_newly_selected.iter() {
		mut found := ?string(none)
		for descendant in feathers_descendants(mut s.q_children, row.entity) {
			if t := s.q_text.get(descendant) {
				found = t.row_text.text
				break
			}
		}
		txt := found or { continue }
		mut select_ent := ?ecs.Entity(none)
		for ancestor in feathers_ancestors(mut s.q_parents, row.entity) {
			if s.q_select.contains(ancestor) {
				select_ent = ancestor
				break
			}
		}
		se := select_ent or { continue }
		for descendant in feathers_descendants(mut s.q_children, se) {
			if mut cap := s.q_caption.get_mut(descendant) {
				if cap.caption_text.get().text != txt {
					cap.caption_text.get_mut().text = txt
				}
				break
			}
		}
	}
}

struct PopupVisibilityChangedItem {
	entity     ecs.Entity
	visibility &camera.Visibility
	popup      ecs.With[FeathersMenuPopup]
	changed    ecs.Changed[camera.Visibility]
}

// FocusSelectPopup gives the focus back to the select's button when its
// popup closes while the focus is inside the select (Bevy's
// `focus_select_popup`).
struct FocusSelectPopup {
mut:
	q_popups   ecs.Query[PopupVisibilityChangedItem]
	q_select   ecs.Query[FeathersSelectOnly]
	q_button   ecs.Query[FeathersMenuButtonOnly]
	q_parents  ecs.Query[FeathersParentItem]
	q_children ecs.Query[FeathersChildrenItem]
	focus      ecs.ResMut[input_focus.InputFocus]
}

fn (mut s FocusSelectPopup) run() ! {
	for p in s.q_popups.iter() {
		mut select_ent := ?ecs.Entity(none)
		for ancestor in feathers_ancestors(mut s.q_parents, p.entity) {
			if s.q_select.contains(ancestor) {
				select_ent = ancestor
				break
			}
		}
		se := select_ent or { continue }
		vis := visibility_value(p.visibility)
		if vis != camera.Visibility.visible {
			mut focus_in_select := false
			if focused := s.focus.get().get() {
				focus_in_select = focused == se
					|| se in feathers_ancestors(mut s.q_parents, focused)
			}
			if focus_in_select {
				for descendant in feathers_descendants(mut s.q_children, se) {
					if s.q_button.contains(descendant) {
						s.focus.get_mut().set(descendant, .navigated)
						break
					}
				}
			}
		}
	}
}

struct SelectWidthItem {
	entity   ecs.Entity
	computed &ui.ComputedNode
	_        ecs.With[FeathersSelect]
}

struct NodeMutItem {
mut:
	node ecs.Mut[ui.Node]
}

// SyncSelectWidth makes the popup at least as wide as its select (Bevy's
// `sync_select_width`).
struct SyncSelectWidth {
mut:
	q_selects  ecs.Query[SelectWidthItem]
	q_children ecs.Query[FeathersChildrenItem]
	q_popup    ecs.Query[FeathersMenuPopupOnly]
	q_node     ecs.Query[NodeMutItem]
}

fn (mut s SyncSelectWidth) run() ! {
	for it in s.q_selects.iter() {
		width := f32(int(it.computed.size.x * it.computed.inverse_scale_factor + 0.5))
		if width <= 0 {
			continue
		}
		for descendant in feathers_descendants(mut s.q_children, it.entity) {
			if s.q_popup.contains(descendant) {
				if mut n := s.q_node.get_mut(descendant) {
					target := ui.px(width)
					if n.node.get().min_width != target {
						n.node.get_mut().min_width = target
					}
				}
				break
			}
		}
	}
}

// SelectPlugin runs the select control (Bevy's `SelectPlugin`).
pub struct SelectPlugin {}

// build adds the caption, focus and width systems in `Update` and the
// `SetSelected` forwarding observer.
pub fn (p SelectPlugin) build(mut a app.App) {
	a.add_systems(app.update, ecs.group([
		ecs.system(SyncCaption{}),
		ecs.system(FocusSelectPopup{}),
		ecs.system(SyncSelectWidth{}),
	]))
	a.add_observer(ecs.observer(SelectOnSetSelected{}))
}
