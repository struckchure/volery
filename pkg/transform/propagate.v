module transform

import volery.pkg.ecs

// PropagateTransforms computes `GlobalTransform` from `Transform` down the
// hierarchy (Bevy's `mark_dirty_trees`, `propagate_parent_transforms` and
// `sync_simple_transforms` in one exclusive system). Only subtrees that
// contain a changed `Transform`, a changed or removed `ChildOf`, or a new
// entity are visited; static subtrees cost nothing.
struct PropagateTransforms {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
}

fn (mut s PropagateTransforms) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	t_id := w.register_component[Transform]()
	c_id := w.register_component[ecs.ChildOf]()
	g_id := w.register_component[GlobalTransform]()
	mut changed := map[u64]bool{}
	mut dirty := map[u64]bool{}
	for e in w.entities_with_id(t_id) {
		mut hit := first
		if !hit {
			if ticks := w.ticks_by_id(e, t_id) {
				hit = ticks.is_changed(last, this)
			}
		}
		if !hit {
			if ticks := w.ticks_by_id(e, c_id) {
				hit = ticks.is_changed(last, this)
			}
		}
		if hit {
			changed[e.to_bits()] = true
		}
	}
	for e in w.removed[ecs.ChildOf]() {
		if w.contains(e) {
			changed[e.to_bits()] = true
		}
	}
	if changed.len == 0 {
		return
	}
	// Mark every ancestor of a changed entity dirty, so the walk from the
	// roots reaches it.
	for bits, _ in changed {
		e := ecs.Entity.from_bits(bits)
		dirty[bits] = true
		for a in w.ancestors(e) {
			if dirty[a.to_bits()] {
				break
			}
			dirty[a.to_bits()] = true
		}
	}
	for bits, _ in dirty {
		e := ecs.Entity.from_bits(bits)
		// `if x := …` guards, not `== none`: comparing these options with
		// none was always false here on the pinned V.
		if _ := w.parent(e) {
			continue
		}
		if _ := w.get_by_id(e, t_id) {
			propagate(mut w, e, GlobalTransform{}, false, changed, dirty, true, t_id, g_id)
		}
	}
}

// propagate works through component ids: generic world calls made from
// this helper (rather than from the system's `run`) resolved the wrong
// component on the pinned V.
fn propagate(mut w ecs.World, e ecs.Entity, parent GlobalTransform, parent_changed bool, changed map[u64]bool, dirty map[u64]bool, root bool, t_id ecs.ComponentId, g_id ecs.ComponentId) {
	tp := w.get_by_id(e, t_id) or { return }
	t := unsafe { &Transform(tp) }
	is_changed := parent_changed || changed[e.to_bits()]
	mut gt := GlobalTransform{}
	if is_changed {
		gt = if root { GlobalTransform.from(*t) } else { parent.mul_transform(*t) }
		if op := w.get_by_id(e, g_id) {
			old := unsafe { &GlobalTransform(op) }
			if old.affine != gt.affine {
				if p := w.get_mut_by_id(e, g_id) {
					unsafe {
						*(&GlobalTransform(p)) = gt
					}
				}
			}
		}
	} else {
		gp := w.get_by_id(e, g_id) or { return }
		gt = unsafe { *(&GlobalTransform(gp)) }
	}
	for c in w.children(e) {
		if is_changed || dirty[c.to_bits()] {
			propagate(mut w, c, gt, is_changed, changed, dirty, false, t_id, g_id)
		}
	}
}
