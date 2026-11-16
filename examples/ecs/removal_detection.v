// removal_detection (Bevy's `examples/ecs/removal_detection.rs`, adapted): a
// component is removed in one frame and the removal is seen by
// `RemovedComponents` in the next.
import volery.pkg.app
import volery.pkg.ecs

struct MyComponent {}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(MyComponent{})
}

struct Item {
	e ecs.Entity
	c &MyComponent
}

struct RemoveIt {
mut:
	q        ecs.Query[Item]
	commands ecs.Commands
	frame    int
}

fn (mut s RemoveIt) run() ! {
	s.frame++
	if s.frame == 2 {
		for it in s.q.iter() {
			println('Removing MyComponent from ${it.e}')
			s.commands.entity(it.e).remove[MyComponent]()
		}
	}
}

struct React {
mut:
	removed ecs.RemovedComponents[MyComponent]
}

fn (mut s React) run() ! {
	for e in s.removed.read() {
		println('${e} had MyComponent removed')
	}
}

fn main() {
	mut a := app.App.new()
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(RemoveIt{}))
		.add_systems(app.post_update, ecs.system(React{}))
	for _ in 0 .. 4 {
		a.update()
	}
}
