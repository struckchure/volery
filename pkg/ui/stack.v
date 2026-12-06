module ui

import volery.pkg.ecs

// The UI stack (draw order), ported from Bevy 0.20 `bevy_ui/src/stack.rs`.

// StackRange is a range of `UiStack.uinodes` (one stack root and its descendants).
pub struct StackRange {
pub:
	start int
	end   int
}

// UiStack lists UI nodes back to front (resource). Each partition starts with a
// stack root: a UI root or a node with `GlobalZIndex`.
pub struct UiStack {
pub mut:
	partition []StackRange
	uinodes   []ecs.Entity
}

struct StackRoot {
	entity         ecs.Entity
	global_z       int
	local_z        int
	new_or_changed bool
	previous_index int
}

fn stack_root_less(a StackRoot, b StackRoot) int {
	if a.global_z != b.global_z {
		return if a.global_z < b.global_z { -1 } else { 1 }
	}
	if a.local_z != b.local_z {
		return if a.local_z < b.local_z { -1 } else { 1 }
	}
	if a.new_or_changed != b.new_or_changed {
		return if !a.new_or_changed { -1 } else { 1 }
	}
	if a.previous_index != b.previous_index {
		return if a.previous_index < b.previous_index { -1 } else { 1 }
	}
	return 0
}

// UiStackSystem rebuilds `UiStack` and writes `ComputedStackIndex` (Bevy's
// `ui_stack_system`). Roots sort by global z, then local z; unchanged roots keep
// their order and new or changed ones go on top of equal roots.
// Children with a `ComputedStackIndex` but no `Node` (a scrollbar thumb) are
// stacked too, as in Bevy.
pub struct UiStackSystem {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
}

fn (mut s UiStackSystem) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	ids := ui_ids(mut w)
	gz_id := w.register_component[GlobalZIndex]()
	z_id := w.register_component[ZIndex]()
	si_id := w.register_component[ComputedStackIndex]()
	if !w.contains_resource[UiStack]() {
		w.init_resource[UiStack]()
	}
	mut stack := w.resource_ptr[UiStack]()

	mut previous_order := map[u64]int{}
	for order, p in stack.partition {
		previous_order[stack.uinodes[p.start].to_bits()] = order
	}
	stack.partition.clear()
	stack.uinodes.clear()

	mut roots := []StackRoot{}
	mut visited := map[u64]bool{}
	for e in ui_root_nodes(w, ids) {
		previous := previous_order[e.to_bits()] or { -1 }
		gz := z_index_of(w, e, gz_id)
		lz := z_index_of(w, e, z_id)
		roots << StackRoot{
			entity:         e
			global_z:       gz or { 0 }
			local_z:        lz or { 0 }
			new_or_changed: previous < 0 || (gz != none && component_changed(w, last, this, first, e, gz_id))
				|| (lz != none && component_changed(w, last, this, first, e, z_id))
			previous_index: if previous < 0 { max_int_value } else { previous }
		}
		visited[e.to_bits()] = true
	}
	for e in w.entities_with_id(gz_id) {
		if visited[e.to_bits()] || !has(w, e, si_id) {
			continue
		}
		previous := previous_order[e.to_bits()] or { -1 }
		lz := z_index_of(w, e, z_id)
		roots << StackRoot{
			entity:         e
			global_z:       z_index_of(w, e, gz_id) or { 0 }
			local_z:        lz or { 0 }
			new_or_changed: previous < 0 || component_changed(w, last, this, first, e, gz_id) || (lz != none && component_changed(w, last, this, first, e, z_id))
			previous_index: if previous < 0 { max_int_value } else { previous }
		}
	}
	roots.sort_with_compare(fn (a &StackRoot, b &StackRoot) int {
		return stack_root_less(*a, *b)
	})
	for r in roots {
		start := stack.uinodes.len
		update_uistack_recursive(w, ids, gz_id, z_id, si_id, r.entity, mut stack.uinodes)
		stack.partition << StackRange{start, stack.uinodes.len}
	}
	for i, e in stack.uinodes {
		if p := w.get_by_id(e, si_id) {
			if unsafe { &ComputedStackIndex(p) }.index != u32(i) {
				if q := w.get_mut_by_id(e, si_id) {
					// Bound first: `-W` rejects the cast as an assignment target
					// even inside `unsafe`.
					mut sp := unsafe { &ComputedStackIndex(q) }
					sp.index = u32(i)
				}
			}
		}
	}
}

const max_int_value = 2147483647

struct ZChild {
	entity ecs.Entity
	z      int
}

fn update_uistack_recursive(w &ecs.World, ids UiIds, gz_id ecs.ComponentId, z_id ecs.ComponentId, si_id ecs.ComponentId, e ecs.Entity, mut out []ecs.Entity) {
	out << e
	mut children := []ZChild{}
	for c in ui_stack_children(w, ids, si_id, e) {
		// Nodes with GlobalZIndex are stack roots of their own.
		if !has(w, c, si_id) || has(w, c, gz_id) {
			continue
		}
		z := if p := w.get_by_id(c, z_id) { unsafe { &ZIndex(p) }.z } else { 0 }
		children << ZChild{c, z}
	}
	// A stable sort by z index (siblings keep their order).
	for i in 1 .. children.len {
		mut j := i
		for j > 0 && children[j - 1].z > children[j].z {
			children[j - 1], children[j] = children[j], children[j - 1]
			j--
		}
	}
	for c in children {
		update_uistack_recursive(w, ids, gz_id, z_id, si_id, c.entity, mut out)
	}
}

// z_index_of reads a `ZIndex` or `GlobalZIndex` (same layout) by component id.
fn z_index_of(w &ecs.World, e ecs.Entity, id ecs.ComponentId) ?int {
	p := w.get_by_id(e, id) or { return none }
	return unsafe { &ZIndex(p) }.z
}
