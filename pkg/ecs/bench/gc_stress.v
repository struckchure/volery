// GC stress test (Phase 2, T14b; D7's open measurement): 10,000 entities
// with plain components (`Position`, `Velocity`, in no-scan memory) and
// reference-holding ones (`Name`, `Tags`, in GC-scanned memory). Each frame
// moves every entity, despawns 5% and spawns as many, with fresh strings
// and arrays, so the collector has garbage to find; 2,000 frames. It prints
// frame time p50 / p99 / max. Run with:
//
//	v run tools/bench.vsh ecs-gc     # built with each -gc mode
module main

import time
import volery.pkg.ecs

struct Position {
mut:
	x f32
	y f32
}

struct Velocity {
	x f32
	y f32
}

struct Name {
	name string
}

struct Tags {
	tags []int
}

@[ecs.Bundle]
struct Mob {
	pos  Position
	vel  Velocity
	name Name
	tags Tags
}

struct Move {
	vel &Velocity
mut:
	pos &Position
}

struct MobEntity {
	e    ecs.Entity
	name &Name
}

fn new_mob(i int) Mob {
	return Mob{
		pos:  Position{f32(i), 0}
		vel:  Velocity{1, 0.5}
		name: Name{'mob ${i}'}
		tags: Tags{[i, i + 1, i + 2]}
	}
}

fn percentile(sorted []i64, p f64) i64 {
	return sorted[int(f64(sorted.len - 1) * p)]
}

fn main() {
	n := 10_000
	frames := 2_000
	churn := n / 20
	mut w := ecs.World.new()
	for i in 0 .. n {
		w.spawn(new_mob(i))
	}
	moves := w.query[Move]()
	mobs := w.query[MobEntity]()
	mut next := n
	mut times := []i64{cap: frames}
	mut name_bytes := 0
	for _ in 0 .. frames {
		t0 := time.sys_mono_now()
		for mut m in moves.iter_mut(mut w) {
			m.pos.x += m.vel.x
			m.pos.y += m.vel.y
		}
		mut doomed := []ecs.Entity{cap: churn}
		for m in mobs.iter(w) {
			name_bytes += m.name.name.len
			if doomed.len < churn {
				doomed << m.e
			}
		}
		for e in doomed {
			w.despawn(e)
		}
		for _ in 0 .. churn {
			w.spawn(new_mob(next))
			next++
		}
		times << i64(time.sys_mono_now() - t0)
	}
	times.sort()
	println('frames ${frames}, entities ${n}, churn ${churn}/frame (name bytes ${name_bytes})')
	println('p50 ${f64(percentile(times, 0.5)) / 1000:.1f} µs, p99 ${f64(percentile(times, 0.99)) / 1000:.1f} µs, max ${f64(times.last()) / 1000:.1f} µs')
}
