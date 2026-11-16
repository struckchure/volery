// parallel_query (Bevy's `examples/ecs/parallel_query.rs`, adapted): velocities
// move positions with `par_iter_mut`, and the bounce check runs in parallel
// too.
import volery
import volery.pkg.app
import volery.pkg.ecs

struct Pos {
mut:
	x f32
	y f32
}

struct Vel {
mut:
	x f32
	y f32
}

struct Moving {
	v &Vel
mut:
	p &Pos
}

struct MoveSys {
mut:
	q ecs.Query[Moving]
}

fn (mut s MoveSys) run() ! {
	s.q.par_iter_mut().for_each(fn (mut m Moving, _ int) {
		m.p.x += m.v.x
		m.p.y += m.v.y
	})
}

struct Bouncing {
	p &Pos
mut:
	v &Vel
}

struct BounceSys {
mut:
	q ecs.Query[Bouncing]
}

fn (mut s BounceSys) run() ! {
	s.q.par_iter_mut().batching_strategy(ecs.BatchingStrategy{
		min_batch_size: 32
	}).for_each(fn (mut b Bouncing, _ int) {
		if b.p.x > 100 || b.p.x < -100 {
			b.v.x = -b.v.x
		}
	})
}

struct Report {
mut:
	q     ecs.Query[Bouncing]
	frame int
}

fn (mut s Report) run() ! {
	s.frame++
	mut sum := f32(0)
	for b in s.q.iter() {
		sum += b.p.x
	}
	println('frame ${s.frame}: ${s.q.count()} entities, sum of x ${sum}')
}

struct Spawn {
mut:
	commands ecs.Commands
}

@[volery.ecs.Bundle]
struct Body {
	p Pos
	v Vel
}

fn (mut s Spawn) run() ! {
	for i in 0 .. 128 {
		s.commands.spawn(Body{Pos{0, 0}, Vel{f32(i % 7) - 3, 1}})
	}
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.minimal_plugins().disable[app.ScheduleRunnerPlugin]())
		.add_systems(app.startup, ecs.system(Spawn{}))
		.add_systems(app.update, ecs.chain([
			ecs.IntoSystemConfigs(ecs.system(MoveSys{})),
			ecs.system(BounceSys{}),
			ecs.system(Report{}),
		]))
	for _ in 0 .. 3 {
		a.update()
	}
}
