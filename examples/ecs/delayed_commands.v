// delayed_commands (Bevy's `examples/ecs/delayed_commands.rs`, adapted):
// commands queued with a delay run once virtual time has passed it.
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.time as vtime

struct Bomb {}

struct Queue {
mut:
	commands ecs.Commands
	done     bool
}

fn (mut s Queue) run() ! {
	if s.done {
		return
	}
	s.done = true
	println('queueing a bomb in 0.5 s')
	vtime.delayed_secs(mut s.commands, 0.5, fn (mut c ecs.Commands) {
		c.spawn(Bomb{})
	})
}

struct BombItem {
	e ecs.Entity
	b &Bomb
}

struct Watch {
	t ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q    ecs.Query[BombItem]
	seen bool
}

fn (mut s Watch) run() ! {
	if !s.seen && s.q.count() > 0 {
		s.seen = true
		println('bomb spawned at ${s.t.get().elapsed_secs():.1f} s')
	}
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.millisecond * 100}))
		.add_systems(app.update, ecs.system(Queue{}), ecs.system(Watch{}))
	for _ in 0 .. 10 {
		a.update()
	}
}
