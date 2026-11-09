// Must not compile: the system writes `vel`, which its query declared
// read-only (outside the `mut:` section).
import volery.spikes.ecs

struct Pos {
mut:
	x f32
}

struct Vel {
mut:
	x f32
}

struct Moving {
	vel &Vel
mut:
	pos &Pos
}

struct Movement {
mut:
	q ecs.Query[Moving]
}

fn (mut s Movement) run() ! {
	for mut m in s.q.iter_mut() {
		m.vel.x = m.pos.x
	}
}

fn main() {
	mut r := ecs.Runner.new()
	r.add_systems[Movement](.update)!
}
