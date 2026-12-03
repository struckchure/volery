module app

import volery.pkg.ecs

// Hierarchy propagation, ported from Bevy 0.20 `bevy_app/src/propagate.rs`:
// `Propagate[C]` on an entity copies `C` to it and to its descendants (along
// `ChildOf`), stopping at entities with their own `Propagate[C]` and below
// `PropagateStop[C]`; `PropagateOver[C]` passes `C` on without inserting it.
// Each reached entity holds `Inherited[C]`, and `C` is written only when its
// inherited value changes, as in Bevy.
//
// Differences from Bevy: Bevy's four chained systems and two `ChildOf`
// observers track changes incrementally through `Changed`,
// `RemovedComponents` and the relationship hooks; here one exclusive system,
// `PropagateSystem[C, F]`, recomputes the inherited values of the propagated
// subtrees each run and applies only the differences (same results, without
// generic query structs, which V cannot express). Bevy's `QueryFilter`
// parameter `F` is a component type that every entity on the path must have
// (Bevy's `With<F>`); `NoFilter` stands for Bevy's `()`. The relationship is
// always `ChildOf`.

// Propagate makes `value` propagate to the entity and its descendants (Bevy's
// `Propagate<C>`).
pub struct Propagate[C] {
pub:
	value C
}

// PropagateOver stops `C` from being written on this entity, while still
// passing it to the children (Bevy's `PropagateOver<C>`).
pub struct PropagateOver[C] {}

// PropagateStop stops `C` from propagating past this entity; the entity
// itself still receives it (Bevy's `PropagateStop<C>`).
pub struct PropagateStop[C] {}

// Inherited is the value an entity inherits from the nearest `Propagate[C]`
// above it (Bevy's `Inherited<C>`).
pub struct Inherited[C] {
pub:
	value C
}

// PropagateSet is the system set of the propagation of `C` (Bevy's
// `PropagateSet<C>`); `propagate_set[C]()` returns it.
pub struct PropagateSet[C] {}

// propagate_set returns the set in which `C` propagates.
pub fn propagate_set[C]() ecs.SystemSet {
	return ecs.set(PropagateSet[C]{})
}

// NoFilter is the absent propagation filter (Bevy's `()`).
pub struct NoFilter {}

// HierarchyPropagatePlugin propagates `C` in `schedule` (Bevy's
// `HierarchyPropagatePlugin<C, F>`).
pub struct HierarchyPropagatePlugin[C, F] {
pub:
	schedule ecs.ScheduleLabel = update
}

// build adds the propagation system in `propagate_set[C]()`.
pub fn (p HierarchyPropagatePlugin[C, F]) build(mut a App) {
	a.add_systems(p.schedule, ecs.system(PropagateSystem[C, F]{}).in_set(propagate_set[C]()))
}

// PropagateSystem recomputes and applies the inherited values of `C` (Bevy's
// `update_source`, `update_removed_limit`, `propagate_inherited` and
// `propagate_output`, with `on_r_inserted` and `on_r_removed`).
pub struct PropagateSystem[C, F] {
mut:
	world      ecs.WorldAccess
	unfiltered map[u64]bool // sources that failed the filter when last seen
}

struct PropagateVisit[C] {
	entity ecs.Entity
	value  C
}

// passes_filter reports whether `e` has the filter component `F`.
fn passes_filter[F](w &ecs.World, e ecs.Entity) bool {
	$if F is NoFilter {
		return true
	} $else {
		return has_component[F](w, e)
	}
}

// has_component reports whether `e` has component `K`.
fn has_component[K](w &ecs.World, e ecs.Entity) bool {
	if _ := w.get[K](e) {
		return true
	}
	return false
}

// run applies the propagation.
pub fn (mut s PropagateSystem[C, F]) run() ! {
	mut w := s.world.get_mut()
	mut desired := map[u64]C{}
	mut order := []ecs.Entity{}
	mut stack := []PropagateVisit[C]{}
	for src in w.entities_with[Propagate[C]]() {
		value := src.component.value
		desired[src.entity.to_bits()] = value
		order << src.entity
		if !has_component[PropagateStop[C]](w, src.entity) && passes_filter[F](w, src.entity) {
			for child in w.children(src.entity) {
				stack << PropagateVisit[C]{child, value}
			}
		}
	}
	for stack.len > 0 {
		v := stack.pop()
		if has_component[Propagate[C]](w, v.entity) || !passes_filter[F](w, v.entity) {
			continue
		}
		key := v.entity.to_bits()
		if key in desired {
			continue
		}
		desired[key] = v.value
		order << v.entity
		if !has_component[PropagateStop[C]](w, v.entity) {
			for child in w.children(v.entity) {
				stack << PropagateVisit[C]{child, v.value}
			}
		}
	}
	// Entities that no longer inherit lose `Inherited` and, unless `C` was
	// passed over them, `C` (Bevy's `propagate_output` on removal).
	for item in w.entities_with[Inherited[C]]() {
		if item.entity.to_bits() !in desired {
			w.remove[Inherited[C]](item.entity) or {}
			if !has_component[PropagateOver[C]](w, item.entity) {
				w.remove[C](item.entity) or {}
			}
		}
	}
	mut over_removed := map[u64]bool{}
	for e in w.removed[PropagateOver[C]]() {
		over_removed[e.to_bits()] = true
	}
	for e in order {
		key := e.to_bits()
		value := desired[key] or { continue }
		mut changed := true
		if cur := w.get[Inherited[C]](e) {
			changed = cur.value != value
		}
		if changed {
			w.insert(e, Inherited[C]{value}) or { continue }
		}
		if has_component[PropagateOver[C]](w, e) {
			continue
		}
		if !passes_filter[F](w, e) {
			s.unfiltered[key] = true
			continue
		}
		if !changed && key !in over_removed && key !in s.unfiltered {
			continue
		}
		s.unfiltered.delete(key)
		if cur := w.get[C](e) {
			if *cur == value {
				continue
			}
		}
		w.insert(e, value) or {}
	}
}
