// entity_disabling (Bevy's `examples/ecs/entity_disabling.rs`, adapted):
// disabled entities disappear from queries unless they `Allow[Disabled]`.
import volery.pkg.app
import volery.pkg.ecs

struct Thing {
	id int
}

struct Visible {
	t &Thing
}

struct All {
	t     &Thing
	allow ecs.Allow[ecs.Disabled]
}

fn main() {
	mut a := app.App.new()
	mut w := a.world_mut()
	for i in 0 .. 4 {
		w.spawn(Thing{i})
	}
	e := w.spawn(Thing{99})
	w.insert(e, ecs.Disabled{})!
	println('visible: ${w.query[Visible]().count(w)}')
	println('all: ${w.query[All]().count(w)}')
	w.remove[ecs.Disabled](e)!
	println('visible after enabling: ${w.query[Visible]().count(w)}')
}
