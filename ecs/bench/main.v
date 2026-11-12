// ECS benchmarks: ports of Bevy's `benches/benches/bevy_ecs` cases with the
// same data shapes, plus a hand-written baseline. Run with:
//
//	v run tools/bench.vsh ecs           # default sizes
//	v run tools/bench.vsh ecs 10000     # iter_simple at 10k entities only
//
// Each case runs a warm-up, then 11 samples of enough iterations to take at
// least 20 ms; it prints the median time per iteration and the spread
// (fastest–slowest sample).
module main

import os
import time
import volery.ecs

// Bevy's iter_simple data: Transform(Mat4), Position, Rotation, Velocity
// (Vec3 = three f32, scalar in glam).
struct Transform {
	m [16]f32
}

struct Position {
mut:
	x f32
	y f32
	z f32
}

struct Rotation {
	x f32
	y f32
	z f32
}

struct Velocity {
	x f32
	y f32
	z f32
}

@[ecs.Bundle]
struct Body {
	t Transform = Transform{
		m: [f32(1), 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]!
	}
	p Position = Position{1, 0, 0}
	r Rotation = Rotation{1, 0, 0}
	v Velocity = Velocity{1, 0, 0}
}

struct PosVel {
	vel &Velocity
mut:
	pos &Position
}

struct PosVelRead {
	vel &Velocity
	pos &Position
}

struct PosVelMut {
	vel &Velocity
	pos ecs.Mut[Position]
}

struct Result {
	name    string
	n       int
	median  f64 // ns per iteration
	fastest f64
	slowest f64
}

fn measure(name string, n int, f fn ()) Result {
	for _ in 0 .. 3 {
		f()
	}
	// Pick an iteration count that makes one sample take at least 20 ms.
	mut iters := 1
	for {
		t0 := time.sys_mono_now()
		for _ in 0 .. iters {
			f()
		}
		if time.sys_mono_now() - t0 >= 20_000_000 || iters >= 1 << 20 {
			break
		}
		iters *= 2
	}
	mut samples := []f64{}
	for _ in 0 .. 11 {
		t0 := time.sys_mono_now()
		for _ in 0 .. iters {
			f()
		}
		samples << f64(time.sys_mono_now() - t0) / iters
	}
	samples.sort()
	return Result{name, n, samples[5], samples[0], samples[10]}
}

fn body_world(n int) &ecs.World {
	mut w := ecs.World.new()
	for _ in 0 .. n {
		w.spawn(Body{})
	}
	return w
}

// --- iter_simple ------------------------------------------------------

fn bench_iter_simple(n int) []Result {
	mut out := []Result{}

	// Hand-written baseline: two plain arrays.
	mut hp := []Position{len: n, init: Position{1, 0, 0}}
	hv := []Velocity{len: n, init: Velocity{1, 0, 0}}
	out << measure('iter_simple/hand_loop', n, fn [mut hp, hv] () {
		hand_loop(mut hp, hv)
	})

	mut w1 := body_world(n)
	mut q1 := w1.query[PosVel]().query(w1)
	out << measure('iter_simple/cursor', n, fn [mut q1] () {
		for mut m in q1.iter_mut() {
			m.pos.x += m.vel.x
			m.pos.y += m.vel.y
			m.pos.z += m.vel.z
		}
	})

	mut w2 := body_world(n)
	mut q2 := w2.query[PosVel]().query(w2)
	out << measure('iter_simple/foreach', n, fn [mut q2] () {
		q2.each(fn (mut m PosVel) {
			m.pos.x += m.vel.x
			m.pos.y += m.vel.y
			m.pos.z += m.vel.z
		})
	})

	mut w3 := body_world(n)
	mut q3 := w3.query[PosVelMut]().query(w3)
	out << measure('iter_simple/no_detection', n, fn [mut q3] () {
		for mut m in q3.iter_mut() {
			mut p := m.pos.bypass()
			p.x += m.vel.x
			p.y += m.vel.y
			p.z += m.vel.z
		}
	})

	mut w5 := body_world(n)
	mut q5 := w5.query[PosVelRead]().query(w5)
	out << measure('iter_simple/no_marking', n, fn [mut q5] () {
		// `iter` never marks; read-only fields are shallow, so writing
		// through a copied pointer measures the cursor without marking.
		for m in q5.iter() {
			mut p := m.pos
			p.x += m.vel.x
			p.y += m.vel.y
			p.z += m.vel.z
		}
	})

	mut w4 := body_world(n)
	mut q4 := w4.query[PosVel]().query(w4)
	out << measure('iter_simple/contiguous', n, fn [mut q4] () {
		mut chunks := q4.chunks_mut() or { panic(err) }
		for {
			ch := chunks.next() or { break }
			mut pos := ch.column[Position]()
			vel := ch.column[Velocity]()
			chunk_loop(mut pos, vel)
		}
	})
	return out
}

@[direct_array_access]
fn hand_loop(mut p []Position, v []Velocity) {
	for i in 0 .. p.len {
		p[i].x += v[i].x
		p[i].y += v[i].y
		p[i].z += v[i].z
	}
}

@[direct_array_access]
fn chunk_loop(mut p []Position, v []Velocity) {
	for i in 0 .. p.len {
		p[i].x += v[i].x
		p[i].y += v[i].y
		p[i].z += v[i].z
	}
}

fn format_ns(ns f64) string {
	if ns >= 1_000_000 {
		return '${ns / 1_000_000:.2f} ms'
	}
	if ns >= 1_000 {
		return '${ns / 1_000:.2f} µs'
	}
	return '${ns:.0f} ns'
}

fn main() {
	mut sizes := [10_000, 1_000_000]
	if os.args.len > 1 {
		sizes = [os.args[1].int()]
	}
	mut results := []Result{}
	for n in sizes {
		results << bench_iter_simple(n)
	}
	println('| Benchmark | Entities | Median | Fastest – slowest |')
	println('|---|---|---|---|')
	for r in results {
		println('| ${r.name} | ${r.n} | ${format_ns(r.median)} | ${format_ns(r.fastest)} – ${format_ns(r.slowest)} |')
	}
}
