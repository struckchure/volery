module animation

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.math
import volery.pkg.time as vtime
import volery.pkg.transform

// The plugin's systems in an App: a clip played through `PostUpdate`,
// before transform propagation, so `GlobalTransform` sees the new value.
fn test_plugin_animates_before_propagation() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(vtime.TimePlugin{})
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(AnimationPlugin{})
	a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{vtime.duration_from_secs_f32(0.25)}))
	mut w := a.world_mut()
	id := target_id_from_name('cube')
	mut clips := unsafe { &asset.Assets[AnimationClip](w.resource_ptr[asset.Assets[AnimationClip]]()) }
	mut graphs := unsafe { &asset.Assets[AnimationGraph](w.resource_ptr[asset.Assets[AnimationGraph]]()) }
	mut c := AnimationClip{}
	c.add_curve_to_target(id, animatable_curve(animated_field[transform.Transform, math.Vec3]('translation'),
		keyframe_curve[math.Vec3]([f32(0), 4], [math.vec3(0, 0, 0), math.vec3(8, 0, 0)])!))
	g, n := animation_graph_from_clip(clips.add(c))
	mut p := AnimationPlayer{}
	p.play(n).repeat()
	e := w.spawn(transform.Transform{})
	w.insert(e, AnimationGraphHandle{graphs.add(g)})!
	w.insert(e, p)!
	w.insert(e, id)!
	w.insert(e, AnimatedBy{e})!
	for _ in 0 .. 5 {
		a.update()
	}
	w = a.world_mut()
	x := (w.get[transform.Transform](e) or { panic('x') }).translation.x
	gx := (w.get[transform.GlobalTransform](e) or { panic('x') }).translation().x
	assert x > 0 && x == gx
}
