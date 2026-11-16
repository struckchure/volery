// relationships (Bevy's `examples/ecs/relationships.rs`, adapted): a custom
// `Targeting` relationship with its `TargetedBy` target.
import volery.pkg.app
import volery.pkg.ecs

struct Name {
	n string
}

struct Targeting {
	target ecs.Entity
}

fn (t Targeting) relationship_target() TargetedBy {
	return TargetedBy{}
}

struct TargetedBy {
mut:
	sources []ecs.Entity
}

fn (t TargetedBy) relationship() Targeting {
	return Targeting{}
}

fn main() {
	mut a := app.App.new()
	mut w := a.world_mut()
	alice := w.spawn(Name{'Alice'})
	bob := w.spawn(Name{'Bob'})
	charlie := w.spawn(Name{'Charlie'})
	w.insert(alice, Targeting{bob})!
	w.insert(charlie, Targeting{bob})!
	by := w.get[TargetedBy](bob)?.sources.map(w.get[Name](it)?.n)
	println('Bob is targeted by ${by}')
	w.insert(charlie, Targeting{alice})!
	println('Bob is now targeted by ${w.get[TargetedBy](bob)?.sources.len} entity')
	w.despawn(alice)
	println('Charlie still targets: ${w.get[Targeting](charlie) != none}')
}
