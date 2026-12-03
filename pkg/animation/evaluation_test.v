module animation

import math as stdmath
import time
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.transform

struct Rig {
mut:
	w      &ecs.World                    = unsafe { nil }
	clips  &asset.Assets[AnimationClip]  = unsafe { nil }
	graphs &asset.Assets[AnimationGraph] = unsafe { nil }
	state  EvaluationState
}

fn new_rig() Rig {
	mut w := ecs.World.new()
	w.insert_resource(asset.Assets.new[AnimationClip]())
	w.insert_resource(asset.Assets.new[AnimationGraph]())
	w.insert_resource(ThreadedAnimationGraphs{})
	return Rig{
		w:      w
		clips:  unsafe { &asset.Assets[AnimationClip](w.resource_ptr[asset.Assets[AnimationClip]]()) }
		graphs: unsafe { &asset.Assets[AnimationGraph](w.resource_ptr[asset.Assets[AnimationGraph]]()) }
	}
}

fn (mut r Rig) frame(delta f32) {
	update_threaded_graphs(mut r.w)
	tcid := r.w.register_component[AnimationTransitions]()
	pcid := r.w.register_component[AnimationPlayer]()
	for e in r.w.entities_with_id(tcid) {
		mut t := unsafe { &AnimationTransitions(r.w.get_mut_by_id(e, tcid) or { continue }) }
		t.advance(mut unsafe { &AnimationPlayer(r.w.get_mut_by_id(e, pcid) or { continue }) },
			delta)
	}
	advance_animations(mut r.w, delta)
	animate_targets(mut r.w, mut r.state)
	trigger_untargeted_animation_events(mut r.w)
	for e in r.w.entities_with_id(tcid) {
		mut t := unsafe { &AnimationTransitions(r.w.get_mut_by_id(e, tcid) or { continue }) }
		t.expire(mut unsafe { &AnimationPlayer(r.w.get_mut_by_id(e, pcid) or { continue }) })
	}
}

fn x_clip(id AnimationTargetId, from f32, to f32) AnimationClip {
	mut c := AnimationClip{}
	field := animated_field[transform.Transform, math.Vec3]('translation')
	kf := keyframe_curve[math.Vec3]([f32(0), 1], [math.vec3(from, 0, 0), math.vec3(to, 0, 0)]) or {
		panic(err)
	}
	c.add_curve_to_target(id, animatable_curve(field, kf))
	return c
}

fn (r &Rig) x(e ecs.Entity) f32 {
	return (r.w.get[transform.Transform](e) or { panic('no transform') }).translation.x
}

fn spawn_player(mut r Rig, g AnimationGraph, player AnimationPlayer) ecs.Entity {
	gh := r.graphs.add(g)
	e := r.w.spawn(transform.Transform{})
	r.w.insert(e, AnimationGraphHandle{gh}) or { panic(err) }
	r.w.insert(e, player) or { panic(err) }
	return e
}

fn make_target(mut r Rig, player ecs.Entity, id AnimationTargetId) ecs.Entity {
	e := r.w.spawn(transform.Transform{})
	r.w.insert(e, id) or { panic(err) }
	r.w.insert(e, AnimatedBy{player}) or { panic(err) }
	return e
}

fn approx(a f32, b f32) bool {
	return stdmath.abs(a - b) < 1e-4
}

fn test_single_clip_animates_target_field() {
	mut r := new_rig()
	id := target_id_from_name('cube')
	g, n := animation_graph_from_clip(r.clips.add(x_clip(id, 0, 10)))
	mut p := AnimationPlayer{}
	p.play(n)
	pe := spawn_player(mut r, g, p)
	r.w.insert(pe, id) or { panic(err) }
	r.w.insert(pe, AnimatedBy{pe}) or { panic(err) }
	r.frame(0.25)
	assert approx(r.x(pe), 2.5)
	r.frame(0.5)
	assert approx(r.x(pe), 7.5)
	r.frame(1.0) // finished: seek time stays past the end, sampling clamps
	assert approx(r.x(pe), 10)
}

fn test_blend_is_running_weighted_average() {
	mut r := new_rig()
	id := target_id_from_name('t')
	mut g := AnimationGraph.new()
	b := g.add_blend(1.0, g.root)
	n0 := g.add_clip(r.clips.add(x_clip(id, 2, 2)), 1.0, b)
	n1 := g.add_clip(r.clips.add(x_clip(id, 8, 8)), 1.0, b)
	n2 := g.add_clip(r.clips.add(x_clip(id, 20, 20)), 2.0, b)
	mut p := AnimationPlayer{}
	p.play(n0)
	p.play(n1).set_weight(3)
	p.play(n2).set_weight(0.5)
	pe := spawn_player(mut r, g, p)
	t := make_target(mut r, pe, id)
	r.frame(0.1)
	// weights 1, 3, 1 (0.5 x node 2.0): (2*1 + 8*3 + 20*1) / 5
	assert approx(r.x(t), 9.2)
}

fn test_additive_node_adds_weighted_values() {
	mut r := new_rig()
	id := target_id_from_name('t')
	mut g := AnimationGraph.new()
	add := g.add_additive_blend(1.0, g.root)
	base := g.add_clip(r.clips.add(x_clip(id, 3, 3)), 1.0, add)
	extra := g.add_clip(r.clips.add(x_clip(id, 4, 4)), 1.0, add)
	mut p := AnimationPlayer{}
	p.play(base)
	p.play(extra).set_weight(0.5)
	pe := spawn_player(mut r, g, p)
	t := make_target(mut r, pe, id)
	r.frame(0.1)
	assert approx(r.x(t), 3 + 0.5 * 4)
}

fn test_mask_excludes_target() {
	mut r := new_rig()
	a := target_id_from_name('a')
	bid := target_id_from_name('b')
	mut c := x_clip(a, 5, 5)
	field := animated_field[transform.Transform, math.Vec3]('translation')
	c.add_curve_to_target(bid, animatable_curve(field, keyframe_curve[math.Vec3]([
		f32(0),
		1,
	],
		[math.vec3(7, 0, 0), math.vec3(7, 0, 0)])!))
	mut g := AnimationGraph.new()
	n := g.add_clip_with_mask(r.clips.add(c), 0b1, 1.0, g.root)
	g.add_target_to_mask_group(a, 0)
	mut p := AnimationPlayer{}
	p.play(n)
	pe := spawn_player(mut r, g, p)
	ta := make_target(mut r, pe, a)
	tb := make_target(mut r, pe, bid)
	r.frame(0.1)
	assert r.x(ta) == 0
	assert approx(r.x(tb), 7)
}

fn test_transitions_greedy_weights_and_expiry() {
	mut r := new_rig()
	id := target_id_from_name('t')
	mut g := AnimationGraph.new()
	n0 := g.add_clip(r.clips.add(x_clip(id, 0, 0)), 1.0, g.root)
	n1 := g.add_clip(r.clips.add(x_clip(id, 10, 10)), 1.0, g.root)
	mut p := AnimationPlayer{}
	mut tr := AnimationTransitions{}
	tr.play(mut p, n0, time.second).repeat()
	pe := spawn_player(mut r, g, p)
	r.w.insert(pe, tr) or { panic(err) }
	t := make_target(mut r, pe, id)
	r.frame(0.1)
	assert approx(r.x(t), 0)
	mut tp := unsafe {
		&AnimationTransitions(r.w.get_mut_by_id(pe, r.w.register_component[AnimationTransitions]()) or {
			panic('x')
		})
	}
	mut pp := unsafe {
		&AnimationPlayer(r.w.get_mut_by_id(pe, r.w.register_component[AnimationPlayer]()) or {
			panic('x')
		})
	}
	tp.play(mut pp, n1, time.second).repeat()
	r.frame(0.25)
	// old: 1 - 0.25 = 0.75 of 1; new main gets 0.25
	assert approx((pp.animation(n0) or { panic('x') }).weight, 0.75)
	assert approx((pp.animation(n1) or { panic('x') }).weight, 0.25)
	assert approx(r.x(t), 2.5)
	r.frame(1.0)
	assert !pp.is_playing_animation(n0)
	assert approx(r.x(t), 10)
}

struct Footstep {
mut:
	entity ecs.Entity
	tag    int
}

struct Log {
mut:
	items []string
}

struct OnFootstep {
mut:
	ev  ecs.On[Footstep]
	log ecs.ResMut[Log]
}

fn (mut o OnFootstep) run() ! {
	mut l := o.log.get_mut()
	l.items << '${o.ev.event().tag}@${o.ev.event().entity.index()}'
}

fn test_events_fire_as_observers_at_their_times() {
	mut r := new_rig()
	r.w.insert_resource(Log{})
	r.w.add_observer(ecs.observer(OnFootstep{}))
	id := target_id_from_name('foot')
	mut c := x_clip(id, 0, 1)
	c.add_event(0.5, Footstep{ tag: 1 })
	c.add_event_to_target(id, 0.75, Footstep{ tag: 2 })
	g, n := animation_graph_from_clip(r.clips.add(c))
	mut p := AnimationPlayer{}
	p.play(n).repeat()
	pe := spawn_player(mut r, g, p)
	t := make_target(mut r, pe, id)
	r.frame(0.4)
	assert r.w.resource[Log]().items.len == 0
	r.frame(0.2) // 0.4 -> 0.6 crosses the root event
	assert r.w.resource[Log]().items == ['1@${pe.index()}']
	r.frame(0.2) // 0.6 -> 0.8 crosses the targeted event
	assert r.w.resource[Log]().items == ['1@${pe.index()}', '2@${t.index()}']
	r.frame(0.6) // wraps: 0.8 -> 0.4, nothing in [0.8, 1) or [0, 0.4)
	assert r.w.resource[Log]().items.len == 2
}

fn test_morph_weights_curve_writes_morph_weights() {
	mut r := new_rig()
	id := target_id_from_name('face')
	mut c := AnimationClip{}
	c.add_curve_to_target(id, weights_curve(wide_keyframe_curve(.linear, [f32(0), 1], [
		f32(0),
		1,
		1,
		0,
	])!))
	g, n := animation_graph_from_clip(r.clips.add(c))
	mut p := AnimationPlayer{}
	p.play(n)
	pe := spawn_player(mut r, g, p)
	t := make_target(mut r, pe, id)
	r.w.insert(t, mesh.MorphWeights{
		weights: [f32(0), 0]
	}) or { panic(err) }
	r.frame(0.25)
	assert (r.w.get[mesh.MorphWeights](t) or { panic('x') }).weights == [f32(0.25), 0.75]
}

fn test_graph_rethreads_when_clip_changes() {
	mut r := new_rig()
	id := target_id_from_name('t')
	other := target_id_from_name('u')
	h := r.clips.add(x_clip(other, 1, 1))
	g, n := animation_graph_from_clip(h)
	mut p := AnimationPlayer{}
	p.play(n)
	pe := spawn_player(mut r, g, p)
	t := make_target(mut r, pe, id)
	r.frame(0.1)
	assert r.x(t) == 0
	mut clip := r.clips.get_mut(h.id) or { panic('x') }
	field := animated_field[transform.Transform, math.Vec3]('translation')
	clip.add_curve_to_target(id, animatable_curve(field, constant_curve(clip.curves[other.key()].curves[0].data.domain(),
		math.vec3(4, 0, 0))))
	r.frame(0.1)
	assert approx(r.x(t), 4)
}
