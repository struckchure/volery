module ui

import volery.pkg.a11y
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.text

// UI accessibility, ported from Bevy 0.20 `bevy_ui/src/accessibility.rs` and
// the accessibility hooks of `interaction_states.rs`: labels, images and
// interaction states fill each node's `a11y.AccessibilityNode`, and bounds and
// transforms follow the layout. Bevy's deprecated `Button` path is not ported
// (Volery never had that `Button`).
//
// Bevy's systems run on change detection; these compare and write only on a
// difference, which gives the same results.

// Label marks a text node as a label for accessibility (Bevy's
// `widget::Label`).
pub struct Label {}

// AccessibleLabel gives a node an accessible name (Bevy's `AccessibleLabel`);
// it requires an `AccessibilityNode`. Replace it to change the name.
pub struct AccessibleLabel {
pub:
	label string
}

// required supplies the accessibility node.
pub fn (l AccessibleLabel) required() []ecs.Required {
	return [ecs.require(a11y.AccessibilityNode{})]
}

// on_insert copies the label into the accessibility node.
pub fn (l &AccessibleLabel) on_insert(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	label := (dw.get[AccessibleLabel](ctx.entity) or { return }).label
	mut n := dw.get_mut[a11y.AccessibilityNode](ctx.entity) or { return }
	n.get_mut().set_label(label)
}

// on_remove clears the accessibility node's label.
pub fn (l &AccessibleLabel) on_remove(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	mut n := dw.get_mut[a11y.AccessibilityNode](ctx.entity) or { return }
	n.get_mut().clear_label()
}

// AccessibilityUiSystems is the set of the UI accessibility systems (Bevy's
// `AccessibilityUiSystems`).
pub struct AccessibilityUiSystems {}

// UiAccessibilityPlugin adds the UI accessibility systems and the interaction
// state observers (Bevy's `bevy_ui::accessibility::AccessibilityPlugin`, added
// by `UiPlugin`).
pub struct UiAccessibilityPlugin {}

// build adds the systems and observers.
pub fn (p UiAccessibilityPlugin) build(mut a app.App) {
	a.add_systems(app.post_update, ecs.system(UiAccessibilitySystem{}).in_set(uset(.post_layout)).in_set(ecs.set(AccessibilityUiSystems{})).before(ecs.set(a11y.AccessibilitySystems.update)))
	for o in interaction_state_observers() {
		a.add_observer(o)
	}
}

// node_text joins the text of `e` and its spans (Bevy's `TextUiReader`).
fn node_text(w &ecs.World, e ecs.Entity) ?string {
	mut parts := []string{}
	if t := w.get[Text](e) {
		parts << t.text
	}
	for d in w.descendants(e) {
		if s := w.get[text.TextSpan](d) {
			parts << s.text
		}
	}
	if parts.len == 0 {
		return none
	}
	return parts.join(' ')
}

// calc_label is the text of the last child that has text (Bevy's
// `calc_label`).
fn calc_label(w &ecs.World, e ecs.Entity) ?string {
	mut name := ?string(none)
	for c in w.children(e) {
		if t := node_text(w, c) {
			name = t
		}
	}
	return name
}

// UiAccessibilitySystem is Bevy's `image_changed`, `label_changed` and
// `sync_bounds_and_transforms`.
pub struct UiAccessibilitySystem {
mut:
	world ecs.WorldAccess
}

fn (mut s UiAccessibilitySystem) run() ! {
	mut w := s.world.get_mut()
	if cid := w.component_id[ImageNode]() {
		for e in w.entities_with_id(cid) {
			label := calc_label(w, e)
			update_node(mut w, e, .image, NodeEdit{
				label:     label
				set_label: true
			})
		}
	}
	if cid := w.component_id[Label]() {
		for e in w.entities_with_id(cid) {
			value := node_text(w, e) or { '' }
			update_node(mut w, e, .label, NodeEdit{
				value: value
			})
		}
	}
	sync_bounds_and_transforms(mut w)
}

// NodeEdit is what `update_node` changes: the label (set, or cleared when
// none) or the value. Data, not a closure: this runs every frame for every
// image and label node.
struct NodeEdit {
	set_label bool
	label     ?string
	value     string
}

fn (ed NodeEdit) apply(mut n a11y.AccessibilityNode) {
	if ed.set_label {
		if l := ed.label {
			n.set_label(l)
		} else {
			n.clear_label()
		}
	} else {
		n.set_value(ed.value)
	}
}

// update_node applies `ed` to `e`'s accessibility node with `role` (a new
// node if it has none), writing only when something changed.
fn update_node(mut w ecs.World, e ecs.Entity, role a11y.Role, ed NodeEdit) {
	if cur := w.get[a11y.AccessibilityNode](e) {
		mut next := *cur
		next.set_role(role)
		ed.apply(mut next)
		if !same_node(cur, next) {
			mut m := w.get_mut[a11y.AccessibilityNode](e) or { return }
			mut p := m.get_mut()
			unsafe {
				*p = next
			}
		}
		return
	}
	mut n := a11y.accessibility_node(role)
	ed.apply(mut n)
	w.insert(e, n) or {}
}

fn same_node(a &a11y.AccessibilityNode, b a11y.AccessibilityNode) bool {
	return a.role == b.role && a.label == b.label && a.value == b.value
}

// sync_bounds_and_transforms sets each accessible UI node's bounds (its size,
// centred) and its transform relative to its accessible parent (Bevy's
// `sync_bounds_and_transforms`).
fn sync_bounds_and_transforms(mut w ecs.World) {
	cid := w.component_id[a11y.AccessibilityNode]() or { return }
	for e in w.entities_with_id(cid) {
		node := w.get[ComputedNode](e) or { continue }
		tf := w.get[UiGlobalTransform](e) or { continue }
		bounds := math.Rect{node.size.mul_scalar(-0.5), node.size.mul_scalar(0.5)}
		mut transform := tf.affine
		if parent := w.parent(e) {
			if w.get[a11y.AccessibilityNode](parent) != none {
				if ptf := w.get[UiGlobalTransform](parent) {
					if inv := ptf.try_inverse() {
						transform = inv * tf.affine
					}
				}
			}
		}
		keep := transform.is_finite() && transform != math.affine2_identity
		cur := w.get[a11y.AccessibilityNode](e) or { continue }
		same_bounds := if b := cur.bounds { b == bounds } else { false }
		if same_bounds && opt_affine_eq(cur.transform, if keep { transform } else { none }) {
			continue
		}
		mut m := w.get_mut[a11y.AccessibilityNode](e) or { continue }
		mut n := m.get_mut()
		n.set_bounds(bounds)
		if keep {
			n.set_transform(transform)
		} else {
			n.clear_transform()
		}
	}
}

fn opt_affine_eq(a ?math.Affine2, b ?math.Affine2) bool {
	if x := a {
		if y := b {
			return x == y
		}
		return false
	}
	return b == none
}

// The accessibility side of Bevy's interaction states (`on_add_disabled`,
// `on_add_checkable`, `on_add_checked`, `on_add_selectable` and their removals).

struct OnAddDisabled {
mut:
	ev ecs.On[ecs.Add[InteractionDisabled]]
	q  ecs.Query[AccessItem]
}

struct AccessItem {
mut:
	n &a11y.AccessibilityNode
}

fn (mut o OnAddDisabled) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.set_disabled()
}

struct OnRemoveDisabled {
mut:
	ev ecs.On[ecs.Remove[InteractionDisabled]]
	q  ecs.Query[AccessItem]
}

fn (mut o OnRemoveDisabled) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.clear_disabled()
}

struct CheckableItem {
	checked ecs.Has[Checked]
mut:
	n &a11y.AccessibilityNode
}

struct OnAddCheckable {
mut:
	ev ecs.On[ecs.Add[Checkable]]
	q  ecs.Query[CheckableItem]
}

fn (mut o OnAddCheckable) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.set_toggled(if it.checked.value { .true_ } else { .false_ })
}

struct OnRemoveCheckable {
mut:
	ev ecs.On[ecs.Remove[Checkable]]
	q  ecs.Query[AccessItem]
}

fn (mut o OnRemoveCheckable) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.clear_toggled()
}

struct OnAddChecked {
mut:
	ev ecs.On[ecs.Add[Checked]]
	q  ecs.Query[AccessItem]
}

fn (mut o OnAddChecked) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.set_toggled(.true_)
}

struct OnRemoveChecked {
mut:
	ev ecs.On[ecs.Remove[Checked]]
	q  ecs.Query[AccessItem]
}

fn (mut o OnRemoveChecked) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.set_toggled(.false_)
}

struct SelectableItem {
	selected ecs.Has[Selected]
mut:
	n &a11y.AccessibilityNode
}

struct OnAddSelectable {
mut:
	ev ecs.On[ecs.Add[Selectable]]
	q  ecs.Query[SelectableItem]
}

fn (mut o OnAddSelectable) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.set_selected(it.selected.value)
}

struct OnRemoveSelectable {
mut:
	ev ecs.On[ecs.Remove[Selectable]]
	q  ecs.Query[AccessItem]
}

fn (mut o OnRemoveSelectable) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.clear_selected()
}

struct OnAddSelected {
mut:
	ev ecs.On[ecs.Add[Selected]]
	q  ecs.Query[AccessItem]
}

fn (mut o OnAddSelected) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.set_selected(true)
}

struct OnRemoveSelected {
mut:
	ev ecs.On[ecs.Remove[Selected]]
	q  ecs.Query[AccessItem]
}

fn (mut o OnRemoveSelected) run() ! {
	mut it := o.q.get_mut(o.ev.entity()) or { return }
	it.n.set_selected(false)
}

fn interaction_state_observers() []ecs.ObserverConfig {
	return [ecs.observer(OnAddDisabled{}), ecs.observer(OnRemoveDisabled{}),
		ecs.observer(OnAddCheckable{}), ecs.observer(OnRemoveCheckable{}),
		ecs.observer(OnAddChecked{}), ecs.observer(OnRemoveChecked{}), ecs.observer(OnAddSelectable{}),
		ecs.observer(OnRemoveSelectable{}), ecs.observer(OnAddSelected{}),
		ecs.observer(OnRemoveSelected{})]
}
