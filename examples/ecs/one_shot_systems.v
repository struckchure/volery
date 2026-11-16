// one_shot_systems (Bevy's `examples/ecs/one_shot_systems.rs`, adapted):
// registered systems run on demand, from the world and from commands.
import volery.pkg.app
import volery.pkg.ecs

struct Count {
mut:
	n int
}

struct SystemA {
mut:
	c ecs.ResMut[Count]
}

fn (mut s SystemA) run() ! {
	s.c.get_mut().n++
	println('System A ran (count ${s.c.get().n})')
}

struct SystemB {}

fn (mut s SystemB) run() ! {
	println('System B ran')
}

struct Callbacks {
	a ecs.SystemId
	b ecs.SystemId
}

struct Trigger {
	cb Callbacks
mut:
	commands ecs.Commands
	frame    int
}

fn (mut s Trigger) run() ! {
	s.frame++
	if s.frame % 2 == 1 {
		s.commands.run_system(s.cb.a)
	} else {
		s.commands.run_system(s.cb.b)
	}
}

fn main() {
	mut a := app.App.new()
	a.init_resource[Count]()
	mut w := a.world_mut()
	cb := Callbacks{w.register_system(SystemA{}), w.register_system(SystemB{})}
	w.run_system(cb.a)!
	a.add_systems(app.update, ecs.system(Trigger{ cb: cb }))
	for _ in 0 .. 3 {
		a.update()
	}
}
