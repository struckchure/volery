module transform

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math

// Transform tests (adapted from Bevy's `bevy_transform` systems tests).

fn approx(a math.Vec3, b math.Vec3) bool {
	return (a - b).length() < 1e-4
}

fn new_app() app.App {
	mut a := app.App.new()
	a.add_plugins(TransformPlugin{})
	return a
}

fn test_root_and_children_propagate() {
	mut a := new_app()
	mut w := a.world_mut()
	root := w.spawn(from_xyz(1, 0, 0))
	child := w.spawn(from_xyz(0, 2, 0))
	w.insert(child, ecs.ChildOf{root})!
	grand := w.spawn(from_xyz(0, 0, 3))
	w.insert(grand, ecs.ChildOf{child})!
	a.update()
	w = a.world_mut()
	assert approx(w.get[GlobalTransform](grand)?.translation(), math.Vec3{1, 2, 3})
	// Moving the root moves the whole tree.
	w.insert(root, from_xyz(10, 0, 0))!
	a.update()
	w = a.world_mut()
	assert approx(w.get[GlobalTransform](grand)?.translation(), math.Vec3{10, 2, 3})
	// Detaching makes the child a root.
	w.remove[ecs.ChildOf](child)!
	a.update()
	w = a.world_mut()
	assert approx(w.get[GlobalTransform](child)?.translation(), math.Vec3{0, 2, 0})
	assert approx(w.get[GlobalTransform](grand)?.translation(), math.Vec3{0, 2, 3})
}

fn test_static_scene_untouched() {
	mut a := new_app()
	mut w := a.world_mut()
	e := w.spawn(from_xyz(1, 1, 1))
	a.update()
	w = a.world_mut()
	before := w.ticks_by_id(e, w.component_id[GlobalTransform]()?)?.changed
	a.update()
	a.update()
	w = a.world_mut()
	assert w.ticks_by_id(e, w.component_id[GlobalTransform]()?)?.changed == before
}

fn test_transform_helpers() {
	t := from_xyz(0, 0, 5).looking_at(math.vec3_zero, math.vec3_y)
	assert approx(t.forward(), math.Vec3{0, 0, -1})
	mut r := Transform{}
	r.rotate_y(f32(1.5707964))
	assert approx(r.forward(), math.Vec3{-1, 0, 0})
	p := from_xyz(1, 0, 0).mul_transform(from_xyz(0, 1, 0))
	assert approx(p.translation, math.Vec3{1, 1, 0})
	g := GlobalTransform.from(from_xyz(1, 2, 3))
	assert approx(g.compute_transform().translation, math.Vec3{1, 2, 3})
}
