module ui

import volery.pkg.app
import volery.pkg.ecs

// Tests ported from Bevy 0.20 `bevy_ui/src/stack.rs`.

struct StackLabel {
	name string
}

struct StackMarker {}

fn stack_app() &app.App {
	mut a := app.App.new()
	a.init_resource[UiStack]()
	a.add_systems(app.update, ecs.system(UiStackSystem{}))
	return a
}

fn spawn_label(mut w ecs.World, name string, global_z ?int, z ?int, parent ?ecs.Entity) ecs.Entity {
	e := w.spawn(Node{})
	w.insert(e, StackLabel{name}) or { panic(err) }
	if g := global_z {
		w.insert(e, GlobalZIndex{g}) or { panic(err) }
	}
	if l := z {
		w.insert(e, ZIndex{l}) or { panic(err) }
	}
	if p := parent {
		w.insert(e, ecs.ChildOf{p}) or { panic(err) }
	}
	return e
}

fn labels(mut w ecs.World, entities []ecs.Entity) []string {
	return entities.map((w.get[StackLabel](it) or { panic('no label') }).name)
}

fn test_ui_stack_system() {
	mut a := stack_app()
	mut w := a.world_mut()
	spawn_label(mut w, '0', 2, none, none)
	n1 := spawn_label(mut w, '1', none, 1, none)
	n10 := spawn_label(mut w, '1-0', none, none, n1)
	spawn_label(mut w, '1-0-0', none, none, n10)
	spawn_label(mut w, '1-0-1', none, none, n10)
	spawn_label(mut w, '1-0-2', none, -1, n10)
	spawn_label(mut w, '1-1', none, none, n1)
	n12 := spawn_label(mut w, '1-2', -1, none, n1)
	spawn_label(mut w, '1-2-0', none, none, n12)
	spawn_label(mut w, '1-2-1', -3, none, n12)
	spawn_label(mut w, '1-2-2', none, none, n12)
	spawn_label(mut w, '1-2-3', none, none, n12)
	spawn_label(mut w, '1-3', none, none, n1)
	n2 := spawn_label(mut w, '2', none, none, none)
	spawn_label(mut w, '2-0', none, none, n2)
	n21 := spawn_label(mut w, '2-1', none, none, n2)
	spawn_label(mut w, '2-1-0', none, none, n21)
	spawn_label(mut w, '3', -2, none, none)
	a.update()
	stack := w.resource_ptr[UiStack]()
	assert labels(mut w, stack.uinodes) == ['1-2-1', '3', '1-2', '1-2-0', '1-2-2', '1-2-3', '2',
		'2-0', '2-1', '2-1-0', '1', '1-0', '1-0-2', '1-0-0', '1-0-1', '1-1', '1-3', '0']
	last := stack.partition.last()
	assert last.end - last.start == 1
	assert labels(mut w, [stack.uinodes[last.start]]) == ['0']
	p := stack.partition[4]
	assert labels(mut w, stack.uinodes[p.start..p.end]) == ['1', '1-0', '1-0-2', '1-0-0', '1-0-1',
		'1-1', '1-3']
}

fn test_with_equal_global_zindex_zindex_decides_order() {
	mut a := stack_app()
	mut w := a.world_mut()
	spawn_label(mut w, '0', -1, 1, none)
	spawn_label(mut w, '1', -1, 2, none)
	spawn_label(mut w, '2', 1, 3, none)
	spawn_label(mut w, '3', 1, -3, none)
	n4 := spawn_label(mut w, '4', none, none, none)
	spawn_label(mut w, '5', 0, -1, n4)
	spawn_label(mut w, '6', 0, 1, n4)
	spawn_label(mut w, '7', -1, -1, n4)
	spawn_label(mut w, '8', 1, none, n4)
	a.update()
	stack := w.resource_ptr[UiStack]()
	expected := ['7', '0', '1', '5', '4', '6', '3', '8', '2']
	assert labels(mut w, stack.uinodes) == expected
	assert stack.partition.len == expected.len
	for i, part in stack.partition {
		assert part == StackRange{i, i + 1}
	}
}

fn test_order_of_stack_roots_should_be_preserved_between_frames() {
	mut a := stack_app()
	mut w := a.world_mut()
	for _ in 0 .. 10 {
		spawn_label(mut w, '', 0, none, none)
	}
	a.update()
	uinodes := w.resource_ptr[UiStack]().uinodes.clone()
	for e in uinodes[..3] {
		w.insert(e, StackMarker{}) or { panic(err) }
	}
	a.update()
	assert uinodes == w.resource_ptr[UiStack]().uinodes
}

fn test_last_updated_stack_root_should_be_on_top() {
	mut a := stack_app()
	mut w := a.world_mut()
	for _ in 0 .. 10 {
		spawn_label(mut w, '', 0, none, none)
	}
	a.update()
	mut first := w.resource_ptr[UiStack]().uinodes[0]
	w.insert(first, GlobalZIndex{0}) or { panic(err) }
	a.update()
	assert first == w.resource_ptr[UiStack]().uinodes.last()
	first = w.resource_ptr[UiStack]().uinodes[0]
	w.insert(first, ZIndex{0}) or { panic(err) }
	a.update()
	assert first == w.resource_ptr[UiStack]().uinodes.last()
}

fn test_order_of_parented_stack_roots_should_be_preserved_between_frames() {
	mut a := stack_app()
	mut w := a.world_mut()
	parent := w.spawn(Node{})
	for _ in 0 .. 10 {
		spawn_label(mut w, '', 0, none, parent)
	}
	a.update()
	uinodes := w.resource_ptr[UiStack]().uinodes.clone()
	mut marked := 0
	for e in uinodes {
		if e != parent && marked < 3 {
			w.insert(e, StackMarker{}) or { panic(err) }
			marked++
		}
	}
	a.update()
	assert uinodes == w.resource_ptr[UiStack]().uinodes
}

// A child with a `ComputedStackIndex` but no `Node` (a scrollbar thumb) is
// stacked above its parent, as Bevy's `ui_stack_system` does; a child with
// neither is not.
fn test_stack_includes_children_without_node() {
	mut a := stack_app()
	mut w := a.world_mut()
	root := spawn_label(mut w, 'root', none, none, none)
	thumb := w.spawn(ComputedStackIndex{})
	w.insert(thumb, StackLabel{'thumb'}) or { panic(err) }
	w.insert(thumb, ecs.ChildOf{root}) or { panic(err) }
	other := w.spawn(StackLabel{'other'})
	w.insert(other, ecs.ChildOf{root}) or { panic(err) }
	spawn_label(mut w, 'sibling', none, none, root)
	a.update()
	stack := w.get_resource[UiStack]() or { panic('no stack') }
	assert labels(mut w, stack.uinodes) == ['root', 'thumb', 'sibling']
	assert (w.get[ComputedStackIndex](thumb) or { panic('none') }).index == 1
}
