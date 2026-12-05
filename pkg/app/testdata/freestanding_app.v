// Freestanding build check (Phase 14 T14c; Bevy's `no_std` crates): built
// with `-freestanding` and run by `freestanding_test.v`. Exercises `math`,
// `ecs` (spawn, queries, an observer, closures, sorting) and `app` (plugins,
// schedules, updates) with the host's clock from `platform.set_elapsed`.
// Prints `ok <check>` or `fail <check>` per check.
module main

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.platform
import volery.pkg.tasks

struct Pos {
mut:
	v math.Vec3
}

struct Vel {
	v math.Vec3
}

struct Hit {
	entity ecs.Entity
}

struct Hits {
mut:
	n int
}

struct PosItem {
	pos &Pos
}

struct Moving {
	pos ecs.Mut[Pos]
	vel &Vel
}

struct Integrate {
mut:
	q ecs.Query[Moving]
}

fn (mut s Integrate) run() ! {
	for mut m in s.q.iter_mut() {
		mut p := m.pos.get_mut()
		p.v = p.v + m.vel.v
	}
}

struct Spawn {
mut:
	commands ecs.Commands
}

fn (mut s Spawn) run() ! {
	for i in 0 .. 4 {
		e := s.commands.spawn(Pos{}).insert(Vel{math.vec3(f32(i), 1, 0)}).id()
		if i == 2 {
			s.commands.trigger(Hit{e})
		}
	}
}

struct CountHits {
mut:
	ev   ecs.On[Hit]
	hits ecs.ResMut[Hits]
}

fn (mut o CountHits) run() ! {
	o.hits.get_mut().n++
}

struct Clock {
mut:
	ns u64
}

const clock = &Clock{}

fn host_clock() u64 {
	mut c := unsafe { clock }
	c.ns += 1000
	return c.ns
}

fn check(name string, ok bool) {
	println(if ok { 'ok ${name}' } else { 'fail ${name}' })
}

fn main() {
	platform.set_elapsed(host_clock)
	t0 := platform.instant_now()
	t1 := platform.instant_now()
	check('clock', t1.duration_since(t0) == 1000)
	check('single threaded', tasks.compute_pool().thread_num() == 0)
	// math: a quarter turn of x around z is y
	r := math.affine3t_from_rotation_z[f32](f32(1.5707964)).transform_vector3(math.vec3(1,
		0, 0))
	check('math', r.distance(math.vec3(0, 1, 0)) < 1e-5
		&& math.vec3(1, 0, 0).cross(math.vec3(0, 1, 0)) == math.vec3(0, 0, 1))
	mut a := app.App.new()
	a.insert_resource(Hits{})
	a.add_observer(ecs.observer(CountHits{}))
	a.add_systems(app.startup, ecs.system(Spawn{}))
	a.add_systems(app.update, ecs.system(Integrate{}))
	for _ in 0 .. 3 {
		a.update()
	}
	mut w := a.world()
	check('observer', w.resource[Hits]().n == 1)
	mut xs := []f32{}
	mut q := w.query[PosItem]()
	for p in q.iter(w) {
		xs << p.pos.v.x
	}
	xs.sort()
	check('ecs', xs == [f32(0), 3, 6, 9])
}
