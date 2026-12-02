module picking

import volery.pkg.ecs

// Hover, ported from Bevy 0.20 `bevy_picking/src/hover.rs`.
//
// `GenerateHoverMap` merges the backends' `PointerHits` into `HoverMap`: per
// pointer, the entities it is over, taking layers from the top (highest
// `order`) and, inside a layer, nearest first, until an entity blocks the
// ones below (`Pickable`). The previous frame's map is kept in
// `PreviousHoverMap` to find what the pointer entered and left.

// PointerHovered is what one pointer hovers: entity bits to hit, in the order
// the hover map added them.
pub struct PointerHovered {
pub mut:
	pointer PointerId
	hits    map[u64]HitData
}

// entities returns the hovered entities.
pub fn (p &PointerHovered) entities() []ecs.Entity {
	mut out := []ecs.Entity{cap: p.hits.len}
	for k, _ in p.hits {
		out << ecs.Entity.from_bits(k)
	}
	return out
}

// entity_hits returns the hovered entities with their hits.
pub fn (p &PointerHovered) entity_hits() []EntityHit {
	mut out := []EntityHit{cap: p.hits.len}
	for k, h in p.hits {
		out << EntityHit{ecs.Entity.from_bits(k), h}
	}
	return out
}

// HoverMap is what each pointer hovers this frame (Bevy's `HoverMap`).
pub struct HoverMap {
pub mut:
	map map[string]PointerHovered
}

// get returns pointer `p`'s hovered entities.
pub fn (m &HoverMap) get(p PointerId) ?&PointerHovered {
	if p.key() in m.map {
		return unsafe { &m.map[p.key()] }
	}
	return none
}

// contains reports whether pointer `p` directly hovers `e` (Bevy's
// `is_directly_hovered`).
pub fn (m &HoverMap) contains(p PointerId, e ecs.Entity) bool {
	if h := m.get(p) {
		return e.to_bits() in h.hits
	}
	return false
}

// entity_hits returns pointer `p`'s hovered entities with their hits.
pub fn (m &HoverMap) entity_hits(p PointerId) []EntityHit {
	if h := m.get(p) {
		return h.entity_hits()
	}
	return []
}

// hovered_set returns pointer `p`'s hovered entities as a set of entity bits
// (Bevy's `get_hovered_entities`).
pub fn (m &HoverMap) hovered_set(p PointerId) map[u64]bool {
	mut out := map[u64]bool{}
	if h := m.get(p) {
		for k, _ in h.hits {
			out[k] = true
		}
	}
	return out
}

// insert sets pointer `p`'s hovered entities (for backends and tests).
pub fn (mut m HoverMap) insert(p PointerId, hits []EntityHit) {
	mut ph := PointerHovered{
		pointer: p
	}
	for h in hits {
		ph.hits[h.entity.to_bits()] = h.hit
	}
	m.map[p.key()] = ph
}

// PreviousHoverMap is last frame's `HoverMap` (Bevy's `PreviousHoverMap`).
pub struct PreviousHoverMap {
	HoverMap
}

// CapturedHit is a pointer held on one entity.
pub struct CapturedHit {
pub:
	pointer PointerId
	entity  ecs.Entity
	hit     HitData
}

// PointerCaptureMap pins pointers to entities until release or cancel (Bevy's
// `PointerCaptureMap`): a captured pointer hovers only its entity.
pub struct PointerCaptureMap {
pub mut:
	map map[string]CapturedHit
}

// capture pins `pointer` to `entity`.
pub fn (mut m PointerCaptureMap) capture(pointer PointerId, entity ecs.Entity, hit HitData) {
	m.map[pointer.key()] = CapturedHit{pointer, entity, hit}
}

// release unpins `pointer`, returning what it held.
pub fn (mut m PointerCaptureMap) release(pointer PointerId) ?CapturedHit {
	c := m.map[pointer.key()] or { return none }
	m.map.delete(pointer.key())
	return c
}

// get returns what `pointer` is pinned to.
pub fn (m &PointerCaptureMap) get(pointer PointerId) ?CapturedHit {
	return m.map[pointer.key()] or { return none }
}

// is_captured reports whether `pointer` is pinned.
pub fn (m &PointerCaptureMap) is_captured(pointer PointerId) bool {
	return pointer.key() in m.map
}

// Pickable says how an entity takes part in picking (Bevy's `Pickable`).
// Entities without it hover and block what is below them.
pub struct Pickable {
pub mut:
	should_block_lower bool = true
	is_hoverable       bool = true
}

// pickable_ignore neither hovers nor blocks (`Pickable::IGNORE`).
pub const pickable_ignore = Pickable{
	should_block_lower: false
	is_hoverable:       false
}

struct LayeredHit {
	order f32
	seq   int
	entry EntityHit
}

// GenerateHoverMap builds `HoverMap` from this frame's `PointerHits` (Bevy's
// `generate_hovermap`).
pub struct GenerateHoverMap {
mut:
	world        ecs.WorldAccess
	hits_cursor  ecs.MessageCursor
	input_cursor ecs.MessageCursor
}

fn (mut s GenerateHoverMap) run() ! {
	mut w := s.world.get_mut()
	settings := w.get_resource[PickingSettings]() or { return }
	if !settings.is_enabled || !settings.is_hover_enabled {
		return
	}
	pointers := active_pointers(w)
	hits := read_messages[PointerHits](w, mut s.hits_cursor)
	inputs := read_messages[PointerInput](w, mut s.input_cursor)
	// reset_maps: last frame's map becomes the previous one.
	mut hover_r := w.resource_mut[HoverMap]()
	mut hover := hover_r.get_mut()
	mut prev_r := w.resource_mut[PreviousHoverMap]()
	mut prev := prev_r.get_mut()
	prev.map = hover.map.clone()
	mut fresh := map[string]PointerHovered{}
	for p in pointers {
		fresh[p.key()] = PointerHovered{
			pointer: p
		}
	}
	mut capture_r := w.resource_mut[PointerCaptureMap]()
	mut capture := capture_r.get_mut()
	for k in capture.map.keys() {
		if k !in fresh {
			capture.map.delete(k)
		}
	}
	release_captures_on_release_or_cancel(inputs, mut capture)
	mut cancelled := map[string]bool{}
	for ev in inputs {
		if ev.action is PointerActionCancel {
			cancelled[ev.pointer_id.key()] = true
		}
	}
	// build_over_map: layers by order, nearest first inside a layer.
	mut over := map[string][]LayeredHit{}
	mut seq := 0
	for h in hits {
		if h.pointer.key() in cancelled {
			continue
		}
		for pick in h.picks {
			over[h.pointer.key()] << LayeredHit{h.order, seq, pick}
			seq++
		}
	}
	// build_hover_map
	pick_cid := w.component_id[Pickable]()
	for p in pointers {
		mut layered := over[p.key()] or { []LayeredHit{} }
		// Highest order first; nearest first inside a layer; stable.
		layered.sort_with_compare(fn (a &LayeredHit, b &LayeredHit) int {
			if a.order != b.order {
				return if a.order > b.order { -1 } else { 1 }
			}
			if a.entry.hit.depth != b.entry.hit.depth {
				return if a.entry.hit.depth < b.entry.hit.depth { -1 } else { 1 }
			}
			return a.seq - b.seq
		})
		mut set := fresh[p.key()] or { continue }
		for lh in layered {
			e := lh.entry.entity
			if pc := pick_cid {
				if pp := w.get_by_id(e, pc) {
					pk := unsafe { &Pickable(pp) }
					if pk.is_hoverable {
						set.hits[e.to_bits()] = lh.entry.hit
					}
					if pk.should_block_lower {
						break
					}
					continue
				}
			}
			set.hits[e.to_bits()] = lh.entry.hit
			break
		}
		fresh[p.key()] = set
	}
	hover.map = fresh.move()
	apply_pointer_captures(capture, mut hover)
}

// release_captures_on_release_or_cancel unpins pointers that were released
// or cancelled.
fn release_captures_on_release_or_cancel(inputs []PointerInput, mut capture PointerCaptureMap) {
	for ev in inputs {
		if ev.action is PointerActionRelease || ev.action is PointerActionCancel {
			capture.release(ev.pointer_id)
		}
	}
}

// apply_pointer_captures makes each captured pointer hover only its entity.
fn apply_pointer_captures(capture &PointerCaptureMap, mut hover HoverMap) {
	for _, c in capture.map {
		mut ph := PointerHovered{
			pointer: c.pointer
		}
		ph.hits[c.entity.to_bits()] = c.hit
		hover.map[c.pointer.key()] = ph
	}
}

// active_pointers returns the ids of the pointer entities.
fn active_pointers(w &ecs.World) []PointerId {
	cid := w.component_id[PointerId]() or { return [] }
	mut out := []PointerId{}
	for e in w.entities_with_id(cid) {
		if p := w.get[PointerId](e) {
			out << *p
		}
	}
	return out
}

// PickingInteraction is the strongest interaction of any pointer with an
// entity (Bevy's `PickingInteraction`).
pub enum PickingInteraction {
	none
	hovered
	pressed
}

// UpdateInteractions updates each pointer's `PointerInteraction` and the
// `PickingInteraction` of hovered entities (Bevy's `update_interactions`).
pub struct UpdateInteractions {
mut:
	world ecs.WorldAccess
}

fn (mut s UpdateInteractions) run() ! {
	mut w := s.world.get_mut()
	settings := w.get_resource[PickingSettings]() or { return }
	if !settings.is_enabled || !settings.is_hover_enabled {
		return
	}
	hover := w.get_resource[HoverMap]() or { return }
	prev := w.get_resource[PreviousHoverMap]() or { return }
	pid := w.component_id[PointerId]() or { return }
	mut state := map[u64]PickingInteraction{}
	pointer_entities := w.entities_with_id(pid)
	for pe in pointer_entities {
		id := *(w.get[PointerId](pe) or { continue })
		press := *(w.get[PointerPressState](pe) or { continue })
		h := hover.get(id) or { continue }
		mut sorted := h.entity_hits()
		sorted.sort_with_compare(fn (a &EntityHit, b &EntityHit) int {
			return if a.hit.depth < b.hit.depth {
				-1
			} else if a.hit.depth > b.hit.depth {
				1
			} else {
				0
			}
		})
		if mut pi := w.get_mut[PointerInteraction](pe) {
			pi.get_mut().sorted_entities = sorted
		}
		new := if press.is_any_pressed() {
			PickingInteraction.pressed
		} else {
			PickingInteraction.hovered
		}
		for eh in sorted {
			k := eh.entity.to_bits()
			if old := state[k] {
				if int(new) > int(old) {
					state[k] = new
				}
			} else {
				state[k] = new
			}
		}
	}
	for k, v in state {
		e := ecs.Entity.from_bits(k)
		if cur := w.get[PickingInteraction](e) {
			if *cur != v {
				mut m := w.get_mut[PickingInteraction](e) or { continue }
				mut ptr := m.get_mut()
				unsafe {
					*ptr = v
				}
			}
		} else if w.contains(e) {
			w.insert(e, v) or {}
		}
	}
	for pe in pointer_entities {
		id := *(w.get[PointerId](pe) or { continue })
		ph := prev.get(id) or { continue }
		for k, _ in ph.hits {
			if k in state {
				continue
			}
			e := ecs.Entity.from_bits(k)
			if cur := w.get[PickingInteraction](e) {
				if *cur != .none {
					mut m := w.get_mut[PickingInteraction](e) or { continue }
					mut ptr := m.get_mut()
					unsafe {
						*ptr = .none
					}
				}
			}
		}
	}
}

// Hovered is true while the mouse is over the entity or one of its
// descendants (Bevy's `Hovered`). Add it to the entities whose hover state
// you need; it is replaced (not changed in place) when it flips.
pub struct Hovered {
pub:
	hovered bool
}

// get returns whether the entity is hovered.
pub fn (h Hovered) get() bool {
	return h.hovered
}

// DirectlyHovered is true while the mouse is over the entity itself, not
// only a descendant (Bevy's `DirectlyHovered`).
pub struct DirectlyHovered {
pub:
	hovered bool
}

// get returns whether the entity is directly hovered.
pub fn (h DirectlyHovered) get() bool {
	return h.hovered
}

// UpdateIsHovered updates `Hovered` from the mouse's hover map (Bevy's
// `update_is_hovered`).
pub struct UpdateIsHovered {
mut:
	world ecs.WorldAccess
}

fn (mut s UpdateIsHovered) run() ! {
	mut w := s.world.get_mut()
	hover := w.get_resource[HoverMap]() or { return }
	cid := w.component_id[Hovered]() or { return }
	entities := w.entities_with_id(cid)
	if entities.len == 0 {
		return
	}
	mut ancestors := map[u64]bool{}
	if h := hover.get(pointer_mouse) {
		for k, _ in h.hits {
			ancestors[k] = true
			for a in w.ancestors(ecs.Entity.from_bits(k)) {
				ancestors[a.to_bits()] = true
			}
		}
	}
	for e in entities {
		now := e.to_bits() in ancestors
		cur := w.get[Hovered](e) or { continue }
		if cur.hovered != now {
			w.insert(e, Hovered{now}) or {}
		}
	}
}

// UpdateIsDirectlyHovered updates `DirectlyHovered` from the mouse's hover
// map (Bevy's `update_is_directly_hovered`).
pub struct UpdateIsDirectlyHovered {
mut:
	world ecs.WorldAccess
}

fn (mut s UpdateIsDirectlyHovered) run() ! {
	mut w := s.world.get_mut()
	hover := w.get_resource[HoverMap]() or { return }
	cid := w.component_id[DirectlyHovered]() or { return }
	entities := w.entities_with_id(cid)
	if entities.len == 0 {
		return
	}
	for e in entities {
		now := hover.contains(pointer_mouse, e)
		cur := w.get[DirectlyHovered](e) or { continue }
		if cur.hovered != now {
			w.insert(e, DirectlyHovered{now}) or {}
		}
	}
}
