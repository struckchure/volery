// ECS benchmarks (T8a): ports of Bevy's `benches/bevy_ecs` cases with the
// same data shapes, plus a hand-written baseline. Run with:
//
//   v -prod run tools/bench.vsh ecs
//
// Each case runs a warm-up, then 11 samples of enough iterations to take
// at least 20 ms; it prints the median time per iteration and the spread
// (fastest–slowest sample).
module main

import os
import time
import volery.spikes.ecs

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

struct PosVelMut {
	vel &Velocity
mut:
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
	mut q1 := ecs.Query.new[PosVel](mut w1)
	out << measure('iter_simple/cursor', n, fn [mut q1] () {
		for mut m in q1.iter_mut() {
			m.pos.x += m.vel.x
			m.pos.y += m.vel.y
			m.pos.z += m.vel.z
		}
	})

	mut w2 := body_world(n)
	mut q2 := ecs.Query.new[PosVel](mut w2)
	out << measure('iter_simple/foreach', n, fn [mut q2] () {
		q2.each(fn (mut m PosVel) {
			m.pos.x += m.vel.x
			m.pos.y += m.vel.y
			m.pos.z += m.vel.z
		})
	})

	mut w3 := body_world(n)
	mut q3 := ecs.Query.new[PosVelMut](mut w3)
	out << measure('iter_simple/no_detection', n, fn [mut q3] () {
		for mut m in q3.iter_mut() {
			mut p := m.pos.bypass()
			p.x += m.vel.x
			p.y += m.vel.y
			p.z += m.vel.z
		}
	})

	mut w4 := body_world(n)
	mut q4 := ecs.Query.new[PosVel](mut w4)
	out << measure('iter_simple/contiguous', n, fn [mut q4] () {
		for ch in q4.chunks_mut() {
			mut pos := ch.column[Position]()
			vel := ch.column[Velocity]()
			chunk_loop(mut pos, vel)
		}
	})

	mut r := ecs.Runner.new()
	for _ in 0 .. n {
		r.world.spawn(Body{})
	}
	r.add_systems[MoveSystem](.update) or { panic(err) }
	out << measure('iter_simple/system', n, fn [mut r] () {
		r.update()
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

struct MoveSystem {
mut:
	q ecs.Query[PosVel]
}

fn (mut s MoveSystem) run() ! {
	for mut m in s.q.iter_mut() {
		m.pos.x += m.vel.x
		m.pos.y += m.vel.y
		m.pos.z += m.vel.z
	}
}

// --- iter_frag: 26 archetypes x 20 entities, `&mut Data`, data *= 2 ------

struct Data {
mut:
	v f32
}

struct DataRow {
mut:
	d &Data
}

struct FA {
	v f32
}

struct FB {
	v f32
}

struct FC {
	v f32
}

struct FD {
	v f32
}

struct FE {
	v f32
}

struct FF {
	v f32
}

struct FG {
	v f32
}

struct FH {
	v f32
}

struct FI {
	v f32
}

struct FJ {
	v f32
}

struct FK {
	v f32
}

struct FL {
	v f32
}

struct FM {
	v f32
}

struct FN {
	v f32
}

struct FO {
	v f32
}

struct FP {
	v f32
}

struct FQ {
	v f32
}

struct FR {
	v f32
}

struct FS {
	v f32
}

struct FT {
	v f32
}

struct FU {
	v f32
}

struct FV {
	v f32
}

struct FW {
	v f32
}

struct FX {
	v f32
}

struct FY {
	v f32
}

struct FZ {
	v f32
}

fn frag_spawn[T](mut w ecs.World, v T) {
	for _ in 0 .. 20 {
		e := w.spawn(v)
		w.insert(e, Data{1}) or { panic(err) }
	}
}

fn bench_iter_frag() Result {
	mut w := ecs.World.new()
	frag_spawn(mut w, FA{})
	frag_spawn(mut w, FB{})
	frag_spawn(mut w, FC{})
	frag_spawn(mut w, FD{})
	frag_spawn(mut w, FE{})
	frag_spawn(mut w, FF{})
	frag_spawn(mut w, FG{})
	frag_spawn(mut w, FH{})
	frag_spawn(mut w, FI{})
	frag_spawn(mut w, FJ{})
	frag_spawn(mut w, FK{})
	frag_spawn(mut w, FL{})
	frag_spawn(mut w, FM{})
	frag_spawn(mut w, FN{})
	frag_spawn(mut w, FO{})
	frag_spawn(mut w, FP{})
	frag_spawn(mut w, FQ{})
	frag_spawn(mut w, FR{})
	frag_spawn(mut w, FS{})
	frag_spawn(mut w, FT{})
	frag_spawn(mut w, FU{})
	frag_spawn(mut w, FV{})
	frag_spawn(mut w, FW{})
	frag_spawn(mut w, FX{})
	frag_spawn(mut w, FY{})
	frag_spawn(mut w, FZ{})
	mut q := ecs.Query.new[DataRow](mut w)
	return measure('iter_frag/cursor', 520, fn [mut q] () {
		for mut m in q.iter_mut() {
			m.d.v *= 2
		}
	})
}

// --- spawn_many: 2000 entities x 15 components, then clear --------------

struct C0 {
	v u64
}

struct C1 {
	v u64
}

struct C2 {
	v u64
}

struct C3 {
	v u64
}

struct C4 {
	v u64
}

struct C5 {
	v u64
}

struct C6 {
	v u64
}

struct C7 {
	v u64
}

struct C8 {
	v u64
}

struct C9 {
	v u64
}

struct C10 {
	v u64
}

struct C11 {
	v u64
}

struct C12 {
	v u64
}

struct C13 {
	v u64
}

struct C14 {
	v u64
}

@[ecs.Bundle]
struct Fifteen {
	c0  C0  = C0{1}
	c1  C1  = C1{1}
	c2  C2  = C2{1}
	c3  C3  = C3{1}
	c4  C4  = C4{1}
	c5  C5  = C5{1}
	c6  C6  = C6{1}
	c7  C7  = C7{1}
	c8  C8  = C8{1}
	c9  C9  = C9{1}
	c10 C10 = C10{1}
	c11 C11 = C11{1}
	c12 C12 = C12{1}
	c13 C13 = C13{1}
	c14 C14 = C14{1}
}

fn bench_spawn_many() Result {
	mut w := ecs.World.new()
	return measure('spawn_many/static', 2000, fn [mut w] () {
		for _ in 0 .. 2000 {
			w.spawn(Fifteen{})
		}
		w.clear_entities()
	})
}

// --- add_remove_table: 10k entities, insert B then remove B -------------

struct A {
	v f32
}

struct B {
	v f32
}

fn bench_add_remove() Result {
	mut w := ecs.World.new()
	mut es := []ecs.Entity{}
	for _ in 0 .. 10_000 {
		es << w.spawn(A{0})
	}
	return measure('add_remove/table', 10_000, fn [mut w, es] () {
		for e in es {
			w.insert(e, B{0}) or { panic(err) }
		}
		for e in es {
			w.remove[B](e) or { panic('missing B') }
		}
	})
}

// --- change detection: count Added / Changed rows -------------------------

struct Table {
mut:
	v f32
}

struct AddedRow {
	e ecs.Entity
	f ecs.Added[Table]
}

struct ChangedRow {
	e ecs.Entity
	f ecs.Changed[Table]
}

struct Sink {
mut:
	total i64
}

fn bench_change_detection(n int) []Result {
	mut out := []Result{}
	mut w := ecs.World.new()
	for _ in 0 .. n {
		w.spawn(Table{})
	}
	// `assert` is removed under -prod, so counts go to a sink checked after.
	mut sink := &Sink{}
	mut qa := ecs.Query.new[AddedRow](mut w)
	out << measure('all_added_detection', n, fn [mut qa, mut sink] () {
		sink.total += qa.count()
	})
	mut qc := ecs.Query.new[ChangedRow](mut w)
	out << measure('all_changed_detection', n, fn [mut qc, mut sink] () {
		sink.total += qc.count()
	})
	if sink.total % n != 0 || sink.total == 0 {
		panic('change detection counted ${sink.total}, not a multiple of ${n}')
	}
	return out
}

fn main() {
	sizes := if os.args.len > 1 { os.args[1..].map(it.int()) } else { [10_000, 1_000_000] }
	mut results := []Result{}
	for n in sizes {
		results << bench_iter_simple(n)
	}
	results << bench_iter_frag()
	results << bench_spawn_many()
	results << bench_add_remove()
	results << bench_change_detection(5000)
	results << bench_change_detection(50_000)
	println('| Benchmark | Entities | Median | Fastest – slowest |')
	println('|---|---|---|---|')
	for r in results {
		println('| ${r.name} | ${r.n} | ${fmt_ns(r.median)} | ${fmt_ns(r.fastest)} – ${fmt_ns(r.slowest)} |')
	}
}

fn fmt_ns(ns f64) string {
	return if ns >= 1_000_000 {
		'${ns / 1_000_000:.2f} ms'
	} else if ns >= 1000 {
		'${ns / 1000:.2f} µs'
	} else {
		'${ns:.0f} ns'
	}
}
