// observers is Bevy's `examples/ecs/observers.rs`, adapted: mines are
// entities; an `Explode` event is triggered on a mine, a global observer
// logs it and an entity observer despawns the mine. Lifecycle observers
// report `Mine` being added and removed. Runs headless, deterministic.
import volery.app
import volery.ecs

struct Mine {
	x      f32
	y      f32
	radius f32
}

struct Explode {
	entity ecs.Entity
}

struct OnAddMine {
mut:
	ev ecs.On[ecs.Add[Mine]]
	q  ecs.Query[MineItem]
}

struct MineItem {
	e ecs.Entity
	m &Mine
}

fn (mut o OnAddMine) run() ! {
	m := o.q.get(o.ev.entity())!
	println('Mine added at (${m.m.x}, ${m.m.y}) with radius ${m.m.radius}')
}

struct OnRemoveMine {
mut:
	ev ecs.On[ecs.Remove[Mine]]
}

fn (mut o OnRemoveMine) run() ! {
	println('Mine ${o.ev.entity().index()} removed')
}

struct LogExplosion {
mut:
	ev ecs.On[Explode]
}

fn (mut o LogExplosion) run() ! {
	println('Boom! Mine ${o.ev.entity().index()} exploded.')
}

struct DespawnOnExplode {
mut:
	ev       ecs.On[Explode]
	commands ecs.Commands
}

fn (mut o DespawnOnExplode) run() ! {
	o.commands.entity(o.ev.entity()).despawn()
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	for i in 0 .. 3 {
		s.commands.spawn(Mine{f32(i) * 10, 5, 2}).observe(ecs.observer(DespawnOnExplode{}))
	}
}

struct ExplodeFirst {
mut:
	q        ecs.Query[MineItem]
	commands ecs.Commands
}

fn (mut s ExplodeFirst) run() ! {
	for m in s.q.iter() {
		s.commands.trigger(Explode{m.e})
		break
	}
}

fn main() {
	mut a := app.App.new()
	a.add_observer(ecs.observer(OnAddMine{}))
		.add_observer(ecs.observer(OnRemoveMine{}))
		.add_observer(ecs.observer(LogExplosion{}))
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(ExplodeFirst{}))
	for _ in 0 .. 2 {
		a.update()
	}
}
