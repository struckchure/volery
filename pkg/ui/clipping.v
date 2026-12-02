module ui

import volery.pkg.ecs

// Clipping, ported from Bevy 0.20 `bevy_ui/src/layout/clipping.rs`.

// UpdateClippingSystem sets `CalculatedClip` from the overflow of ancestors (Bevy's
// `update_clipping_system`). Each clipping ancestor adds its clip rect in its own
// local space with the inverse of its transform, so rotated clips stay exact.
pub struct UpdateClippingSystem {
mut:
	world ecs.WorldAccess
}

struct ClipIds {
	node     ecs.ComponentId
	computed ecs.ComponentId
	global   ecs.ComponentId
	clip     ecs.ComponentId
	override ecs.ComponentId
	fixed    ecs.ComponentId
}

fn (mut s UpdateClippingSystem) run() ! {
	mut w := s.world.get_mut()
	ids := ui_ids(mut w)
	c := ClipIds{
		node:     ids.node
		computed: w.register_component[ComputedNode]()
		global:   w.register_component[UiGlobalTransform]()
		clip:     w.register_component[CalculatedClip]()
		override: w.register_component[OverrideClip]()
		fixed:    ids.fixed
	}
	mut to_remove := []ecs.Entity{}
	for root in ui_root_nodes(w, ids) {
		update_clipping(mut w, ids, c, root, none, mut to_remove)
	}
	for e in to_remove {
		w.remove[CalculatedClip](e)!
	}
}

fn update_clipping(mut w ecs.World, ids UiIds, c ClipIds, e ecs.Entity, inherited ?CalculatedClip, mut to_remove []ecs.Entity) {
	np := w.get_by_id(e, c.node) or { return }
	cp := w.get_by_id(e, c.computed) or { return }
	gp := w.get_by_id(e, c.global) or { return }
	node := unsafe { &Node(np) }
	computed := unsafe { &ComputedNode(cp) }
	global := unsafe { &UiGlobalTransform(gp) }
	mut maybe_inherited := inherited
	// OverrideClip and FixedNode discard the inherited clip.
	if has(w, e, c.override) || has(w, e, c.fixed) {
		maybe_inherited = none
	}
	// Display none clips the node and all its descendants.
	if node.display == .none {
		maybe_inherited = CalculatedClip{
			fully_clipped: true
		}
	}
	if existing := w.get_by_id(e, c.clip) {
		if ic := maybe_inherited {
			if !unsafe { &CalculatedClip(existing) }.equals(&ic) {
				if q := w.get_mut_by_id(e, c.clip) {
					unsafe {
						*(&CalculatedClip(q)) = CalculatedClip{
							rects:         ic.rects.clone()
							fully_clipped: ic.fully_clipped
						}
					}
				}
			}
		} else {
			to_remove << e
		}
	} else if ic := maybe_inherited {
		mut v := CalculatedClip{
			rects:         ic.rects.clone()
			fully_clipped: ic.fully_clipped
		}
		w.insert_by_id(e, c.clip, &v) or {}
	}

	// The clip for the children
	mut children_clip := maybe_inherited
	fully := if ic := maybe_inherited { ic.fully_clipped } else { false }
	if !fully && !node.overflow.is_visible() {
		if clip_from_world := global.try_inverse() {
			mut clip := maybe_inherited or { CalculatedClip{} }
			mut rects := clip.rects.clone()
			rects << CalculatedClipRect{computed.resolve_clip_rect(node.overflow, node.overflow_clip_margin), clip_from_world}
			children_clip = CalculatedClip{
				rects: rects
			}
		} else {
			children_clip = CalculatedClip{
				fully_clipped: true
			}
		}
	}
	for child in ui_children(w, ids, e) {
		update_clipping(mut w, ids, c, child, children_clip, mut to_remove)
	}
}
