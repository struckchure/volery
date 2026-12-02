module a11y

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math

// Accessibility data, ported from Bevy 0.20 `bevy_a11y`. Decision (Phase 9
// spec §8 Q1): Volery builds the accessibility tree data only; there is no
// platform bridge (Bevy's AccessKit adapter in `bevy_winit`). Bevy's
// `AccessibilityNode` wraps an AccessKit `Node`; here `AccessibilityNode` holds
// the fields of AccessKit's node that Bevy's UI and widgets set.

// Role is a node's role (the AccessKit roles Bevy's UI and widgets use).
pub enum Role {
	unknown
	generic_container
	window
	label
	image
	button
	check_box
	radio_button
	radio_group
	slider
	scroll_bar
	scroll_view
	text_input
	menu
	menu_item
	menu_bar
	list_box
	list_box_option
	tab
	tab_list
	tab_panel
	dialog
	alert_dialog
	switch
	spin_button
	color_well
	group
}

// Toggled is a check box's or switch's state (AccessKit's `Toggled`).
pub enum Toggled {
	false_
	true_
	mixed
}

// Action is something assistive technology asks a node to do (the AccessKit
// actions Bevy handles).
pub enum Action {
	click
	focus
	blur
	increment
	decrement
	set_value
	scroll_into_view
	expand
	collapse
}

// AccessibilityNode is an entity's accessibility data (Bevy's
// `AccessibilityNode`, AccessKit's `Node`). Optional fields are unset by
// default, as in AccessKit.
pub struct AccessibilityNode {
pub mut:
	role          Role
	label         ?string
	value         ?string
	bounds        ?math.Rect    // in the node's own coordinates
	transform     ?math.Affine2 // relative to the parent accessibility node
	disabled      bool
	toggled       ?Toggled
	selected      ?bool
	numeric_value ?f64
	min_numeric   ?f64
	max_numeric   ?f64
	step_numeric  ?f64
	actions       []Action
}

// accessibility_node returns a node with `role` (AccessKit's `Node::new`).
pub fn accessibility_node(role Role) AccessibilityNode {
	return AccessibilityNode{
		role: role
	}
}

// set_role sets the role.
pub fn (mut n AccessibilityNode) set_role(r Role) {
	n.role = r
}

// set_label sets the label.
pub fn (mut n AccessibilityNode) set_label(s string) {
	n.label = s
}

// clear_label removes the label.
pub fn (mut n AccessibilityNode) clear_label() {
	n.label = none
}

// set_value sets the value text.
pub fn (mut n AccessibilityNode) set_value(s string) {
	n.value = s
}

// clear_value removes the value text.
pub fn (mut n AccessibilityNode) clear_value() {
	n.value = none
}

// set_bounds sets the bounds.
pub fn (mut n AccessibilityNode) set_bounds(r math.Rect) {
	n.bounds = r
}

// set_transform sets the transform to the parent node.
pub fn (mut n AccessibilityNode) set_transform(t math.Affine2) {
	n.transform = t
}

// clear_transform removes the transform (identity).
pub fn (mut n AccessibilityNode) clear_transform() {
	n.transform = none
}

// set_disabled marks the node disabled.
pub fn (mut n AccessibilityNode) set_disabled() {
	n.disabled = true
}

// clear_disabled marks the node enabled.
pub fn (mut n AccessibilityNode) clear_disabled() {
	n.disabled = false
}

// set_toggled sets the toggled state.
pub fn (mut n AccessibilityNode) set_toggled(t Toggled) {
	n.toggled = t
}

// clear_toggled removes the toggled state.
pub fn (mut n AccessibilityNode) clear_toggled() {
	n.toggled = none
}

// set_selected sets the selected state.
pub fn (mut n AccessibilityNode) set_selected(s bool) {
	n.selected = s
}

// clear_selected removes the selected state.
pub fn (mut n AccessibilityNode) clear_selected() {
	n.selected = none
}

// set_numeric_value sets a slider's value.
pub fn (mut n AccessibilityNode) set_numeric_value(v f64) {
	n.numeric_value = v
}

// set_min_numeric_value sets a slider's minimum.
pub fn (mut n AccessibilityNode) set_min_numeric_value(v f64) {
	n.min_numeric = v
}

// set_max_numeric_value sets a slider's maximum.
pub fn (mut n AccessibilityNode) set_max_numeric_value(v f64) {
	n.max_numeric = v
}

// set_numeric_value_step sets a slider's step.
pub fn (mut n AccessibilityNode) set_numeric_value_step(v f64) {
	n.step_numeric = v
}

// add_action allows `a`.
pub fn (mut n AccessibilityNode) add_action(a Action) {
	if a !in n.actions {
		n.actions << a
	}
}

// ActionRequest is a request from assistive technology (Bevy's
// `ActionRequest`, AccessKit's `ActionRequest`).
pub struct ActionRequest {
pub:
	action Action
	target ecs.Entity
	value  ?string
}

// AccessibilityRequested says whether assistive technology asked for the tree
// (Bevy's `AccessibilityRequested`). Without a platform bridge nothing sets it;
// apps and tests may.
pub struct AccessibilityRequested {
pub mut:
	requested bool
}

// get returns whether the tree was requested.
pub fn (r &AccessibilityRequested) get() bool {
	return r.requested
}

// set records whether the tree was requested.
pub fn (mut r AccessibilityRequested) set(v bool) {
	r.requested = v
}

// ManageAccessibilityUpdates says whether Volery builds the tree updates (true)
// or the app does (Bevy's `ManageAccessibilityUpdates`).
pub struct ManageAccessibilityUpdates {
pub mut:
	manage bool = true
}

// AccessibilitySystems are the accessibility system sets (Bevy's
// `AccessibilitySystems`).
pub enum AccessibilitySystems {
	update
}

// AccessibilityPlugin adds the accessibility resources and the request message
// (Bevy's `AccessibilityPlugin`).
pub struct AccessibilityPlugin {}

// build adds the resources and the message.
pub fn (p AccessibilityPlugin) build(mut a app.App) {
	a.init_resource[AccessibilityRequested]()
	a.init_resource[ManageAccessibilityUpdates]()
	a.add_message[ActionRequest]()
}

// TreeNode is one node of the accessibility tree: an entity, its data and its
// accessible children.
pub struct TreeNode {
pub:
	entity   ecs.Entity
	node     AccessibilityNode
	children []ecs.Entity
}

// AccessibilityTree is the whole tree, as a platform bridge would send it (the
// data of AccessKit's `TreeUpdate`): every accessible entity, and the roots.
pub struct AccessibilityTree {
pub:
	nodes []TreeNode
	roots []ecs.Entity
}

// build_tree collects the entities with `AccessibilityNode` into a tree.
// An accessible entity's parent is its nearest accessible ancestor; entities
// with none are roots (in Bevy's adapter they hang off the window).
pub fn build_tree(w &ecs.World) AccessibilityTree {
	cid := w.component_id[AccessibilityNode]() or { return AccessibilityTree{} }
	entities := w.entities_with_id(cid)
	mut accessible := map[u64]bool{}
	for e in entities {
		accessible[e.to_bits()] = true
	}
	mut children := map[u64][]ecs.Entity{}
	mut roots := []ecs.Entity{}
	for e in entities {
		mut parent := ?ecs.Entity(none)
		for a in w.ancestors(e) {
			if a.to_bits() in accessible {
				parent = a
				break
			}
		}
		if p := parent {
			children[p.to_bits()] << e
		} else {
			roots << e
		}
	}
	mut nodes := []TreeNode{cap: entities.len}
	for e in entities {
		n := w.get[AccessibilityNode](e) or { continue }
		nodes << TreeNode{e, *n, children[e.to_bits()] or { []ecs.Entity{} }}
	}
	return AccessibilityTree{nodes, roots}
}

// find returns the tree node of `e`.
pub fn (t &AccessibilityTree) find(e ecs.Entity) ?TreeNode {
	for n in t.nodes {
		if n.entity == e {
			return n
		}
	}
	return none
}
