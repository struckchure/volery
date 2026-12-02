module animation

import math as stdmath
import volery.pkg.asset
import volery.pkg.curve
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.transform

// TestEvent is Bevy's test event `A` (renamed: `A` is asset's generic parameter name).
struct TestEvent {}

fn clip_events_root(c &AnimationClip) []TimedAnimationEvent {
	return c.root_events
}

fn assert_triggered(a &ActiveAnimation, c &AnimationClip, expected []f32) {
	got := triggered_events(clip_events_root(c), a).map(it.time)
	assert got == expected, 'got ${got}, want ${expected} (last ${a.last_seek_time}, this ${a.seek_time})'
}

// Bevy: test_multiple_events_triggers
fn test_multiple_events_triggers() {
	mut a := ActiveAnimation{
		repeat: repeat_forever
	}
	mut clip := AnimationClip{
		duration: 1.0
	}
	clip.add_event(0.5, TestEvent{})
	clip.add_event(0.5, TestEvent{})
	clip.add_event(0.5, TestEvent{})
	assert_triggered(a, clip, [])
	a.update(0.8, clip.duration)
	assert_triggered(a, clip, [f32(0.5), 0.5, 0.5])
	clip.add_event(1.0, TestEvent{})
	clip.add_event(0.0, TestEvent{})
	clip.add_event(1.0, TestEvent{})
	clip.add_event(0.0, TestEvent{})
	a.update(0.4, clip.duration)
	assert_triggered(a, clip, [f32(1.0), 1.0, 0.0, 0.0])
}

// Bevy: test_events_triggers
fn test_events_triggers() {
	mut a := ActiveAnimation{}
	mut clip := AnimationClip{}
	clip.add_event(0.2, TestEvent{})
	clip.add_event(0.0, TestEvent{})
	assert clip.duration == f32(0.2)
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.2)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	a.speed = -1.0
	a.completions = 0
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.2)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
}

// Bevy: test_events_triggers_looping
fn test_events_triggers_looping() {
	mut a := ActiveAnimation{
		repeat: repeat_forever
	}
	mut clip := AnimationClip{}
	clip.add_event(0.3, TestEvent{})
	clip.add_event(0.0, TestEvent{})
	clip.add_event(0.2, TestEvent{})
	assert clip.duration == f32(0.3)
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.2), 0.3])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	a.speed = -1.0
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.2)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0), 0.3])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.2)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	a.replay()
	a.update(clip.duration, clip.duration)
	assert_triggered(a, clip, [f32(0.0), 0.3, 0.2])
	a.replay()
	a.seek_time = clip.duration
	a.last_seek_time = clip.duration
	a.update(clip.duration, clip.duration)
	assert_triggered(a, clip, [f32(0.3), 0.2])
}

// Bevy: active_animation_duration_zero::test_events_triggers
fn test_zero_duration_events_triggers() {
	mut a := ActiveAnimation{}
	mut clip := AnimationClip{}
	clip.add_event(0.0, TestEvent{})
	assert clip.duration == f32(0.0)
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	assert a.seek_time == 0.0
	a = ActiveAnimation{
		speed: -1.0
	}
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	assert a.seek_time == 0.0
}

// Bevy: active_animation_duration_zero::test_events_triggers_looping
fn test_zero_duration_events_triggers_looping() {
	mut a := ActiveAnimation{
		repeat: repeat_forever
	}
	mut clip := AnimationClip{}
	clip.add_event(0.0, TestEvent{})
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	assert a.seek_time == 0.0
	a = ActiveAnimation{
		repeat: repeat_forever
		speed:  -1.0
	}
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	assert a.seek_time == 0.0
}

// Bevy: active_animation_duration_zero::test_events_triggers_looping_after_seek_to
fn test_zero_duration_events_triggers_looping_after_seek_to() {
	mut a := ActiveAnimation{
		repeat: repeat_forever
	}
	mut clip := AnimationClip{}
	clip.add_event(0.0, TestEvent{})
	a.seek_to(11.0)
	assert_triggered(a, clip, [f32(0.0)])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [])
	a.update(0.1, clip.duration)
	assert_triggered(a, clip, [f32(0.0)])
	assert a.seek_time == 0.0
}

// Bevy: test_animation_target_id
fn test_animation_target_id() {
	paths := [[]string{}, [''], ['', ''], ['a'], ['a', 'a'], ['a', 'b'], ['b', 'a'], ['aa'], ['ab'],
		['ba'], ['abc'], ['a', 'b', 'c'], ['ab', 'c'], ['a', 'bc']]
	for li, lp in paths {
		for rp in paths[li + 1..] {
			assert target_id_from_names(lp) != target_id_from_names(rp), '${lp} and ${rp} collided'
		}
	}
	for p in paths {
		assert target_id_from_names(p) == target_id_from_ecs_names(p.map(ecs.Name.new(it)))
	}
	// A version 5 UUID with the RFC 4122 variant, as uuid's from_sha1_bytes.
	s := target_id_from_name('Target 1').str()
	assert s.len == 36 && s[14] == `5`
	assert s[19] in [`8`, `9`, `a`, `b`]
}

fn translation_field() AnimatedField {
	return animated_field[transform.Transform, math.Vec3]('translation')
}

// Bevy: test_sample_at_time
fn test_sample_at_time() {
	mut clip := AnimationClip{}
	kf := keyframe_curve[math.Vec3]([f32(0), 1], [math.vec3(0, 0, 1), math.vec3(1, 0, 0)])!
	t1 := target_id_from_name('Target 1')
	t2 := target_id_from_name('Target 2')
	clip.add_curve_to_target(t1, animatable_curve(translation_field(), kf))
	v := clip.sample_clamped(translation_field(), t1, 1.0) or { panic('none') }
	assert value_of[math.Vec3](v) == math.vec3(1, 0, 0)
	scale := animated_field[transform.Transform, math.Vec3]('scale')
	assert clip.sample_clamped(scale, t1, 1.0) == none
	assert clip.sample_clamped(translation_field(), t2, 1.0) == none
}

// Bevy: test_sample_animation_curve
fn test_sample_animation_curve() {
	kf := keyframe_curve[math.Vec3]([f32(0), 1], [math.vec3(0, 0, 1), math.vec3(1, 0, 0)])!
	vc := animatable_curve(translation_field(), kf)
	assert value_of[math.Vec3](vc.data.sample_clamped(0)) == math.vec3(0, 0, 1)
	assert value_of[math.Vec3](vc.data.sample_clamped(1)) == math.vec3(1, 0, 0)
}

struct TupleLike {
mut:
	f0 f32
	f1 f64
	f2 f32
}

// Bevy: test_animated_field_tuple_struct_simple_uses (V has no tuple
// structs; the fields are found by name and indexed in order).
fn test_animated_field_simple_uses() {
	a := animated_field[TupleLike, f32]('f0')
	b := animated_field[TupleLike, f32]('f2')
	assert a.field_index == 0 && b.field_index == 2
	assert a.offset == 0 && b.offset == 16
	assert a.evaluator_key() != b.evaluator_key()
	t := animated_field[transform.Transform, math.Quat]('rotation')
	assert t.kind == .quat && t.offset == 16
}

const epsilon = f32(1e-5)

// Bevy: test_rot2_shortest_path
fn test_rot2_shortest_path() {
	a := anim_value(math.rot2_radians(f32(stdmath.pi / 2) - epsilon))
	b := anim_value(math.rot2_radians(epsilon - f32(stdmath.pi / 2)))
	mid := value_of[math.Rot2](interpolate(a, b, 0.5))
	assert stdmath.abs(mid.as_radians()) < epsilon
}

// Bevy: test_rot2_blend_two_equal
fn test_rot2_blend_two_equal() {
	r := value_of[math.Rot2](blend(.rot2, [
		BlendInput{0.5, anim_value(math.rot2_identity), false},
		BlendInput{0.5, anim_value(math.rot2_radians(f32(stdmath.pi / 2))), false},
	]))
	assert stdmath.abs(r.as_radians() - f32(stdmath.pi / 4)) < epsilon
}

// Bevy: test_rot2_blend_three_equal
fn test_rot2_blend_three_equal() {
	w := f32(1.0 / 3.0)
	r := value_of[math.Rot2](blend(.rot2, [
		BlendInput{w, anim_value(math.rot2_identity), false},
		BlendInput{w, anim_value(math.rot2_radians(f32(stdmath.pi / 2))), false},
		BlendInput{w, anim_value(math.rot2_radians(f32(stdmath.pi))), false},
	]))
	deg := r.as_degrees()
	assert stdmath.abs(deg - 80.0) < 5.0
}

// Bevy: test_rot2_blend_additive
fn test_rot2_blend_additive() {
	r := value_of[math.Rot2](blend(.rot2, [
		BlendInput{1.0, anim_value(math.rot2_radians(f32(stdmath.pi / 4))), false},
		BlendInput{1.0, anim_value(math.rot2_radians(f32(stdmath.pi / 2))), true},
	]))
	assert stdmath.abs(r.as_radians() - f32(3.0 * stdmath.pi / 4)) < epsilon
}

fn clip_for_target(id AnimationTargetId) AnimationClip {
	mut c := AnimationClip{}
	c.add_curve_to_target(id, animatable_curve(translation_field(), constant_curve(curve.interval_everywhere,
		math.vec3_one)))
	return c
}

fn sorted(xs []u32) []u32 {
	mut s := xs.clone()
	s.sort()
	return s
}

// Bevy: subgraph_prunes_irrelevant_clips
fn test_subgraph_prunes_irrelevant_clips() {
	mut g := AnimationGraph.new()
	mut clips := asset.Assets.new[AnimationClip]()
	mut pairs := []AnimationTargetId{}
	mut nodes := []u32{}
	for name in ['A', 'B'] {
		id := target_id_from_name(name)
		h := clips.add(clip_for_target(id))
		pairs << id
		nodes << g.add_clip(h, 1.0, g.root)
	}
	t := thread_graph(g, clips)
	assert t.subgraphs.len == 2
	for i, id in pairs {
		assert sorted(t.subgraphs[id.key()].threaded_graph) == sorted([g.root, nodes[i]])
	}
}

// Bevy: subgraph_prunes_irrelevant_blend_nodes
fn test_subgraph_prunes_irrelevant_blend_nodes() {
	mut g := AnimationGraph.new()
	mut clips := asset.Assets.new[AnimationClip]()
	mut want := map[u64][]u32{}
	for name in ['A', 'B'] {
		id := target_id_from_name(name)
		b := g.add_blend(1.0, g.root)
		c := g.add_clip(clips.add(clip_for_target(id)), 1.0, b)
		want[id.key()] = sorted([g.root, b, c])
	}
	t := thread_graph(g, clips)
	assert t.subgraphs.len == 2
	for k, nodes in want {
		assert sorted(t.subgraphs[k].threaded_graph) == nodes
	}
}

// Bevy: subgraph_includes_all_clips_for_a_target
fn test_subgraph_includes_all_clips_for_a_target() {
	mut g := AnimationGraph.new()
	mut clips := asset.Assets.new[AnimationClip]()
	b := g.add_blend(1.0, g.root)
	id := target_id_from_name('MyTarget')
	c0 := g.add_clip(clips.add(clip_for_target(id)), 1.0, b)
	c1 := g.add_clip(clips.add(clip_for_target(id)), 1.0, b)
	t := thread_graph(g, clips)
	assert t.subgraphs.len == 1
	assert sorted(t.subgraphs[id.key()].threaded_graph) == sorted([g.root, b, c0, c1])
}

// Bevy: subgraphs_are_correct_with_arbitrarily_ordered_nodes
fn test_subgraphs_are_correct_with_arbitrarily_ordered_nodes() {
	mut g := AnimationGraph.new()
	mut clips := asset.Assets.new[AnimationClip]()
	blends := [g.add_blend(1.0, g.root), g.add_blend(1.0, g.root)]
	mut want := map[u64][]u32{}
	for i, name in ['A', 'B'] {
		id := target_id_from_name(name)
		c := g.add_clip(clips.add(clip_for_target(id)), 1.0, blends[i])
		want[id.key()] = sorted([g.root, blends[i], c])
	}
	t := thread_graph(g, clips)
	assert t.subgraphs.len == 2
	for k, nodes in want {
		assert sorted(t.subgraphs[k].threaded_graph) == nodes
	}
}

// Bevy's post-order: children of a node come in descending order, so the
// stack yields them ascending (graph.rs's worked example).
fn test_post_order_siblings_descending() {
	mut g := AnimationGraph.new()
	b := g.add_blend(1.0, g.root) // 1
	c2 := g.add_blend(1.0, g.root) // 2
	_ = g.add_blend(1.0, b) // 3
	_ = g.add_blend(1.0, b) // 4
	clips := asset.Assets.new[AnimationClip]()
	t := thread_graph(g, clips)
	assert t.threaded_graph == [c2, 4, 3, b, g.root]
	assert t.sorted_edges[t.sorted_edge_list_ranges[0][0]..t.sorted_edge_list_ranges[0][1]] == [
		u32(1),
		2,
	]
}

fn test_masks_accumulate_from_parents() {
	mut g := AnimationGraph.new()
	b := g.add_blend_with_mask(0b01, 1.0, g.root)
	c := g.add_clip_with_mask(asset.Handle[AnimationClip]{}, 0b10, 1.0, b)
	clips := asset.Assets.new[AnimationClip]()
	t := thread_graph(g, clips)
	assert t.computed_masks[c] == 0b11
	mut tid := target_id_from_name('x')
	g.add_target_to_mask_group(tid, 3)
	g.add_target_to_mask_group(tid, 0)
	assert g.mask_groups[tid.key()] == u64(0b1001)
}

fn test_keyframe_curves_step_cubic_and_quat() {
	st := stepped_keyframe_curve[f32]([f32(0), 1, 2], [f32(1), 2, 3])!
	assert st.sample(0.5).v[0] == 1
	assert st.sample(1.0).v[0] == 2
	assert st.sample(5).v[0] == 3
	// cubic: in-tangent, value, out-tangent per key; zero tangents ease
	cu := keyframes_from_flat(.f32, .cubic, [f32(0), 1], [f32(0), 0, 0, 0, 1, 0])!
	assert cu.sample(0).v[0] == 0
	assert stdmath.abs(cu.sample(0.5).v[0] - 0.5) < 1e-6
	assert cu.sample(2).v[0] == 1
	q := keyframe_curve[math.Quat]([f32(0), 1], [math.quat_identity,
		math.quat_from_rotation_y(f32(stdmath.pi / 2))])!
	mid := value_of[math.Quat](q.sample(0.5))
	want := math.quat_from_rotation_y(f32(stdmath.pi / 4))
	assert stdmath.abs(mid.y - want.y) < 1e-5 && stdmath.abs(mid.w - want.w) < 1e-5
	// unsorted and repeated keys
	u := keyframe_curve[f32]([f32(2), 0, 2], [f32(20), 0, 99])!
	assert u.times == [f32(0), 2] && u.values == [f32(0), 20]
	if _ := keyframe_curve[f32]([f32(1)], [f32(1)]) {
		assert false
	}
	w := wide_keyframe_curve(.linear, [f32(0), 1], [f32(0), 1, 1, 0])!
	assert w.width == 2
	assert w.sample_wide(0.25) == [f32(0.25), 0.75]
}

fn test_custom_curve_adapter_and_duration() {
	ec := curve.easing_curve(f32(0), f32(10), curve.ease(.linear))
	re := curve.reparametrize_linear(ec, curve.interval(0, 4)!)!
	field := animated_field[TupleLike, f32]('f0')
	vc := animatable_curve_from[f32](field, re)
	mut clip := AnimationClip{}
	clip.add_curve_to_target(target_id_from_name('a'), vc)
	assert clip.duration == 4
	assert vc.data.sample_clamped(2).v[0] == 5
	assert vc.data.sample_clamped(9).v[0] == 10
}

fn test_blend_bool_takes_heaviest_and_float_additive() {
	t := anim_value(true)
	f := anim_value(false)
	assert blend(.boolean, [BlendInput{0.7, t, false}, BlendInput{0.3, f, false}]).v[0] == 1
	assert blend(.boolean, [BlendInput{0.3, t, false}, BlendInput{0.7, f, false}]).v[0] == 0
	assert blend(.f32, [BlendInput{1.0, anim_value(f32(2)), false},
		BlendInput{0.5, anim_value(f32(4)), true}]).v[0] == 4
	q := blend(.quat, [BlendInput{1.0, anim_value(math.quat_from_rotation_z(0.5)), true}])
	assert stdmath.abs(value_of[math.Quat](q).z - math.quat_from_rotation_z(0.5).z) < 1e-6
}

fn test_active_animation_wrap_and_completion() {
	mut a := ActiveAnimation{}
	a.update(1.5, 1.0)
	assert a.is_finished() && a.just_completed && a.seek_time == 1.5
	a.update(0.1, 1.0)
	assert !a.just_completed && a.seek_time == 1.5
	mut r := ActiveAnimation{
		repeat: repeat_count(2)
	}
	r.update(1.25, 1.0)
	assert r.completions == 1 && r.seek_time == 0.25
	r.update(1.0, 1.0)
	assert r.is_finished() && r.seek_time == 1.25
	mut b := ActiveAnimation{
		repeat: repeat_forever
		speed:  -1
	}
	b.update(0.25, 1.0)
	assert b.seek_time == 0.75 && b.just_completed
}

fn test_player_play_and_controls() {
	mut p := AnimationPlayer{}
	p.play(3).repeat().set_speed(2)
	assert p.is_playing_animation(3)
	a := p.animation(3) or { panic('none') }
	assert a.speed == 2 && a.repeat.kind == .forever
	p.pause_all()
	assert p.all_paused()
	p.adjust_speeds(0.5)
	assert a.speed == 1
	p.seek_all_by(0.5)
	assert a.seek_time == 0.5 && a.last_seek_time or { -1 } == 0
	p.stop(3)
	assert !p.is_playing_animation(3)
}

// eased_motion's curve chains over `math.Vec3` and `math.Quat`.
fn test_custom_curve_adapter_vectors() {
	eased := curve.easing_curve(math.vec3(-6, 2, 0), math.vec3(6, 2, 0), curve.ease(.cubic_in_out))
	stretched := curve.reparametrize_linear(eased, curve.interval(0, 3)!)!
	pp := curve.ping_pong(stretched)!
	vc := animatable_curve_from[math.Vec3](translation_field(), pp)
	assert vc.data.domain().end() == 6
	assert approx_eq(value_of[math.Vec3](vc.data.sample_clamped(3)).x, 6)
	assert approx_eq(value_of[math.Vec3](vc.data.sample_clamped(6)).x, -6)
	turn := curve.easing_curve(math.quat_identity, math.quat_from_rotation_y(f32(stdmath.pi / 2)),
		curve.ease(.elastic_in_out))
	rc := curve.reparametrize_linear(turn, curve.interval(0, 4)!)!
	qv := animatable_curve_from[math.Quat](animated_field[transform.Transform, math.Quat]('rotation'),
		rc)
	assert qv.data.sample_clamped(0).kind == .quat
}

fn approx_eq(a f32, b f32) bool {
	return stdmath.abs(a - b) < 1e-3
}
