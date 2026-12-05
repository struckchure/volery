module animation

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.time as vtime
import volery.pkg.transform

const anim_log = vlog.target('volery.animation')

// store_ids caches the asset store resources' ids (see `clips_of`).
const store_ids = &StoreIds{}

// AnimationSystems is the animation system set (Bevy's
// `bevy_app::AnimationSystems`; defined here as `app` has none yet).
pub enum AnimationSystems {
	animation
}

// AnimationPlugin registers the clip and graph assets, the components and
// the animation systems in `PostUpdate`, chained, before transform
// propagation (Bevy's `AnimationPlugin`). Needs `asset.AssetPlugin`.
pub struct AnimationPlugin {}

// build installs the plugin.
pub fn (p AnimationPlugin) build(mut a app.App) {
	asset.init_asset[AnimationClip](mut a)
	asset.init_asset[AnimationGraph](mut a)
	asset.register_loader[AnimationGraphLoader, AnimationGraph, AnimationGraphLoaderSettings](mut a,
		AnimationGraphLoader{})
	mut w := a.world_mut()
	w.register_component[AnimationPlayer]()
	w.register_component[AnimationGraphHandle]()
	w.register_component[AnimationTargetId]()
	w.register_component[AnimatedBy]()
	w.register_component[AnimationTransitions]()
	a.init_resource[ThreadedAnimationGraphs]()
	a.add_systems(app.post_update, ecs.chain([
		ecs.system(ThreadAnimationGraphs{}),
		ecs.system(AdvanceTransitions{}),
		ecs.system(AdvanceAnimations{}),
		ecs.system(AnimateTargets{}),
		ecs.system(TriggerUntargetedAnimationEvents{}),
		ecs.system(ExpireCompletedTransitions{}),
	]).in_set(ecs.set(AnimationSystems.animation)).before(ecs.set(transform.TransformSystems.propagate)))
}

// clips_of and graphs_of find the asset stores by their component's name,
// not with `get_resource[asset.Assets[AnimationClip]]`: in a program whose
// main module is another one, the pinned V emits that nested generic call
// with an unqualified type (`Assets_AnimationGraph`) whose type index
// matches no registered component, so the lookup fails. The ids are found
// once and kept.
fn clips_of(w &ecs.World) ?&asset.Assets[AnimationClip] {
	p := store_ptr(w, false)?
	return unsafe { &asset.Assets[AnimationClip](p) }
}

fn graphs_of(w &ecs.World) ?&asset.Assets[AnimationGraph] {
	p := store_ptr(w, true)?
	return unsafe { &asset.Assets[AnimationGraph](p) }
}

struct StoreIds {
mut:
	world_ptr voidptr
	clips     ecs.ComponentId
	graphs    ecs.ComponentId
	found     u8
}

fn store_ptr(w &ecs.World, graphs bool) ?voidptr {
	mut ids := unsafe { &StoreIds(store_ids) }
	if ids.world_ptr != voidptr(w) {
		ids.world_ptr = voidptr(w)
		ids.found = 0
	}
	bit := if graphs { u8(2) } else { u8(1) }
	if ids.found & bit == 0 {
		suffix := if graphs { '.AnimationGraph]' } else { '.AnimationClip]' }
		comps := w.components()
		for i in 0 .. comps.len() {
			info := comps.info(ecs.ComponentId(i))
			if info.name.contains('Assets[') && info.name.ends_with('animation${suffix}') {
				if graphs {
					ids.graphs = info.id
				} else {
					ids.clips = info.id
				}
				ids.found |= bit
				break
			}
		}
		if ids.found & bit == 0 {
			return none
		}
	}
	return w.resource_ptr_by_id(if graphs { ids.graphs } else { ids.clips }) or {
		ids.found &= ~bit
		return none
	}
}

fn delta_secs(w &ecs.World) f32 {
	t := w.get_resource[vtime.Time[vtime.Empty]]() or { return 0 }
	return unsafe { &vtime.Time[vtime.Empty](t) }.delta_secs()
}

// ThreadAnimationGraphs rebuilds the threaded form of a graph when the
// graph or one of its clips changed (Bevy's `thread_animation_graphs`,
// which reacts to asset events; here asset revisions are compared, so a
// clip edited in place is seen too).
pub struct ThreadAnimationGraphs {
mut:
	world ecs.WorldAccess
}

// run rebuilds what changed.
pub fn (mut s ThreadAnimationGraphs) run() ! {
	mut w := s.world.get_mut()
	update_threaded_graphs(mut w)
}

// update_threaded_graphs is `ThreadAnimationGraphs` as a function.
pub fn update_threaded_graphs(mut w ecs.World) {
	anim_graphs := graphs_of(w) or { return }
	anim_clips := clips_of(w) or { return }
	mut tg := unsafe { &ThreadedAnimationGraphs(w.resource_ptr[ThreadedAnimationGraphs]()) }
	mut live := map[u64]bool{}
	// The graphs of the players (Bevy threads every graph asset on its
	// events; a graph no player uses is threaded when one starts to).
	handle_id := w.register_component[AnimationGraphHandle]()
	for e in w.entities_with_id(handle_id) {
		hp := w.get_by_id(e, handle_id) or { continue }
		id := unsafe { (&AnimationGraphHandle(hp)).handle.id }
		key := asset_key(id)
		if key in live {
			continue
		}
		g := anim_graphs.get(id) or { continue }
		live[key] = true
		mut sig := [anim_graphs.revision(id) or { u64(0) }]
		for node in g.nodes {
			if node.node_type == .clip {
				sig << anim_clips.revision(node.clip.id) or { u64(0) }
			}
		}
		if old := tg.revisions[key] {
			if old == sig {
				continue
			}
		}
		tg.threaded_graphs[key] = thread_graph(g, anim_clips)
		tg.revisions[key] = sig
	}
	for key in tg.threaded_graphs.keys() {
		if key !in live {
			tg.threaded_graphs.delete(key)
			tg.revisions.delete(key)
		}
	}
}

// AdvanceAnimations ticks every player's active clip animations by the
// frame's delta (Bevy's `advance_animations`).
pub struct AdvanceAnimations {
mut:
	world ecs.WorldAccess
}

// run ticks the players.
pub fn (mut s AdvanceAnimations) run() ! {
	mut w := s.world.get_mut()
	advance_animations(mut w, delta_secs(w))
}

// advance_animations ticks every player by `delta` seconds.
pub fn advance_animations(mut w ecs.World, delta f32) {
	anim_graphs := graphs_of(w) or { return }
	anim_clips := clips_of(w) or { return }
	player_id := w.register_component[AnimationPlayer]()
	handle_id := w.register_component[AnimationGraphHandle]()
	for e in w.entities_with_id(player_id) {
		hp := w.get_by_id(e, handle_id) or { continue }
		gh := unsafe { &AnimationGraphHandle(hp) }
		g := anim_graphs.get(gh.handle.id) or { continue }
		pp := w.get_mut_by_id(e, player_id) or { continue }
		player := unsafe { &AnimationPlayer(pp) }
		for i, node in g.nodes {
			mut a := player.active_animations[u32(i)] or { continue }
			if a.paused || node.node_type != .clip {
				continue
			}
			clip := anim_clips.get(node.clip.id) or { continue }
			a.update(delta, clip.duration)
		}
	}
}

// AnimateTargets evaluates each target's pruned subgraph and writes the
// results into its components (Bevy's `animate_targets`, one thread; it
// writes any component, so it is exclusive).
pub struct AnimateTargets {
mut:
	world ecs.WorldAccess
	state EvaluationState
}

// run animates the targets.
pub fn (mut s AnimateTargets) run() ! {
	mut w := s.world.get_mut()
	animate_targets(mut w, mut s.state)
}

// animate_targets animates every target with an `AnimationTargetId` and an
// `AnimatedBy`.
pub fn animate_targets(mut w ecs.World, mut state EvaluationState) {
	anim_graphs := graphs_of(w) or { return }
	anim_clips := clips_of(w) or { return }
	tg := unsafe { &ThreadedAnimationGraphs(w.resource_ptr[ThreadedAnimationGraphs]()) }
	target_cid := w.register_component[AnimationTargetId]()
	by_cid := w.register_component[AnimatedBy]()
	player_cid := w.register_component[AnimationPlayer]()
	handle_cid := w.register_component[AnimationGraphHandle]()
	mut commands := w.commands()
	for entity in w.entities_with_id(target_cid) {
		tp := w.get_by_id(entity, target_cid) or { continue }
		target := unsafe { *(&AnimationTargetId(tp)) }
		bp := w.get_by_id(entity, by_cid) or { continue }
		player_entity := unsafe { (&AnimatedBy(bp)).entity }
		pp := w.get_by_id(player_entity, player_cid) or { continue }
		hp := w.get_by_id(player_entity, handle_cid) or { continue }
		player := unsafe { &AnimationPlayer(pp) }
		gid := unsafe { (&AnimationGraphHandle(hp)).handle.id }
		g := anim_graphs.get(gid) or { continue }
		threaded := tg.threaded_graphs[asset_key(gid)] or { continue }
		sub := threaded.subgraphs[target.key()] or { continue }
		target_mask := g.mask_groups[target.key()] or { u64(0) }
		for si, node_index in sub.threaded_graph {
			node := g.nodes[node_index]
			start := sub.sorted_edge_list_offsets[si]
			end := if si + 1 < sub.sorted_edge_list_offsets.len {
				sub.sorted_edge_list_offsets[si + 1]
			} else {
				u32(sub.sorted_edges.len)
			}
			match node.node_type {
				.blend {
					for ei in start .. end {
						state.blend_all(sub.sorted_edges[ei])
					}
					state.push_blend_register_all(node.weight, node_index)
				}
				.add {
					for ei in start .. end {
						state.add_all(sub.sorted_edges[ei])
					}
					state.push_blend_register_all(node.weight, node_index)
				}
				.clip {
					active := player.active_animations[node_index] or { continue }
					if active.weight == 0.0 || target_mask & threaded.computed_masks[node_index] != 0 {
						continue
					}
					clip := anim_clips.get(node.clip.id) or { continue }
					if !active.paused {
						if events := clip.target_events[target.key()] {
							for ev in triggered_events(events, active) {
								ev.trigger(mut commands, entity, ev.time, active.weight)
							}
						}
					}
					tc := clip.curves[target.key()] or { continue }
					weight := active.weight * node.weight
					// By index: `&vc` of a `for vc in` copy is heap-allocated
					// each iteration.
					for ci in 0 .. tc.curves.len {
						vc := &tc.curves[ci]
						i := state.evaluator_for(vc)
						state.evaluators[i].apply(vc, active.seek_time, weight, node_index)
					}
				}
			}
		}
		state.commit_all(mut w, entity)
	}
	w.flush_commands()
}

// TriggerUntargetedAnimationEvents fires clips' untargeted events on the
// player's entity (Bevy's `trigger_untargeted_animation_events`; Bevy
// returns from the whole system when one player's graph is missing, this
// skips that player only).
pub struct TriggerUntargetedAnimationEvents {
mut:
	world ecs.WorldAccess
}

// run fires the events.
pub fn (mut s TriggerUntargetedAnimationEvents) run() ! {
	mut w := s.world.get_mut()
	trigger_untargeted_animation_events(mut w)
}

// trigger_untargeted_animation_events fires the untargeted events.
pub fn trigger_untargeted_animation_events(mut w ecs.World) {
	anim_graphs := graphs_of(w) or { return }
	anim_clips := clips_of(w) or { return }
	player_cid := w.register_component[AnimationPlayer]()
	handle_cid := w.register_component[AnimationGraphHandle]()
	mut commands := w.commands()
	for e in w.entities_with_id(player_cid) {
		hp := w.get_by_id(e, handle_cid) or { continue }
		g := anim_graphs.get(unsafe { (&AnimationGraphHandle(hp)).handle.id }) or { continue }
		pp := w.get_by_id(e, player_cid) or { continue }
		player := unsafe { &AnimationPlayer(pp) }
		for index, active in player.active_animations {
			if active.paused || int(index) >= g.nodes.len {
				continue
			}
			node := g.nodes[index]
			if node.node_type != .clip {
				continue
			}
			clip := anim_clips.get(node.clip.id) or { continue }
			for ev in triggered_events(clip.root_events, active) {
				ev.trigger(mut commands, e, ev.time, active.weight)
			}
		}
	}
	w.flush_commands()
}

// AdvanceTransitions updates the transition weights (Bevy's
// `advance_transitions`).
pub struct AdvanceTransitions {
mut:
	world ecs.WorldAccess
}

// run updates the weights.
pub fn (mut s AdvanceTransitions) run() ! {
	mut w := s.world.get_mut()
	delta := delta_secs(w)
	tcid := w.register_component[AnimationTransitions]()
	pcid := w.register_component[AnimationPlayer]()
	for e in w.entities_with_id(tcid) {
		pp := w.get_mut_by_id(e, pcid) or { continue }
		tp := w.get_mut_by_id(e, tcid) or { continue }
		mut t := unsafe { &AnimationTransitions(tp) }
		t.advance(mut unsafe { &AnimationPlayer(pp) }, delta)
	}
}

// ExpireCompletedTransitions stops faded-out animations (Bevy's
// `expire_completed_transitions`).
pub struct ExpireCompletedTransitions {
mut:
	world ecs.WorldAccess
}

// run stops them.
pub fn (mut s ExpireCompletedTransitions) run() ! {
	mut w := s.world.get_mut()
	tcid := w.register_component[AnimationTransitions]()
	pcid := w.register_component[AnimationPlayer]()
	for e in w.entities_with_id(tcid) {
		pp := w.get_mut_by_id(e, pcid) or { continue }
		tp := w.get_mut_by_id(e, tcid) or { continue }
		mut t := unsafe { &AnimationTransitions(tp) }
		t.expire(mut unsafe { &AnimationPlayer(pp) })
	}
}
