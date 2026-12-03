module a11y

import volery.pkg.ecs

fn test_node_setters() {
	mut n := accessibility_node(.check_box)
	assert n.label == none && n.toggled == none && !n.disabled
	n.set_label('Accept')
	n.set_toggled(.true_)
	n.set_disabled()
	n.add_action(.click)
	n.add_action(.click)
	assert n.label? == 'Accept'
	assert n.toggled? == .true_
	assert n.disabled && n.actions == [.click]
	n.clear_label()
	n.clear_toggled()
	n.clear_disabled()
	assert n.label == none && n.toggled == none && !n.disabled
}

struct Plain {}

fn test_tree_skips_inaccessible_entities() {
	mut w := ecs.World.new()
	root := w.spawn(accessibility_node(.window))
	middle := w.spawn(Plain{}) // not accessible: its children hang off root
	button := w.spawn(accessibility_node(.button))
	label := w.spawn(accessibility_node(.label))
	other := w.spawn(accessibility_node(.image))
	w.entity(root).add_child(middle)
	w.entity(middle).add_child(button)
	w.entity(button).add_child(label)
	t := build_tree(w)
	assert t.roots.len == 2 && root in t.roots && other in t.roots
	assert t.nodes.len == 4
	assert t.find(root)?.children == [button]
	assert t.find(button)?.children == [label]
	assert t.find(button)?.node.role == .button
	assert t.find(middle) == none
}
