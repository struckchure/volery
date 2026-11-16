// hierarchy: Bevy's `examples/ecs/hierarchy.rs`, adapted to print the hierarchy
// instead of drawing sprites.
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.transform

struct Label {
	s string
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	mut w := a.world_mut()
	parent := w.spawn(transform.from_xyz(1, 0, 0))
	w.insert(parent, Label{'parent'})!
	w.entity(parent).with_children(fn (mut s ecs.ChildSpawner) {
		s.spawn(transform.from_xyz(0, 2, 0))
		s.spawn(transform.from_xyz(0, -2, 0))
	})
	a.update()
	w = a.world_mut()
	for c in w.children(parent) {
		g := w.get[transform.GlobalTransform](c)?
		println('child ${c.index()} at ${g.translation()}')
	}
	w.despawn(parent)
	println('parent and children despawned: ${w.children(parent).len == 0}')
}
