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
import volery.pkg.ecs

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

// --- iter_frag (iteration/iter_frag.rs) -----------------------------------
// 26 archetypes of 20 entities, each with `Data` and one marker; the query
// writes `Data` (`data *= 2`).

struct Data {
mut:
	v f32
}

struct DataMut {
mut:
	data &Data
}

struct FragA {
	v f32
}

struct FragB {
	v f32
}

struct FragC {
	v f32
}

struct FragD {
	v f32
}

struct FragE {
	v f32
}

struct FragF {
	v f32
}

struct FragG {
	v f32
}

struct FragH {
	v f32
}

struct FragI {
	v f32
}

struct FragJ {
	v f32
}

struct FragK {
	v f32
}

struct FragL {
	v f32
}

struct FragM {
	v f32
}

struct FragN {
	v f32
}

struct FragO {
	v f32
}

struct FragP {
	v f32
}

struct FragQ {
	v f32
}

struct FragR {
	v f32
}

struct FragS {
	v f32
}

struct FragT {
	v f32
}

struct FragU {
	v f32
}

struct FragV {
	v f32
}

struct FragW {
	v f32
}

struct FragX {
	v f32
}

struct FragY {
	v f32
}

struct FragZ {
	v f32
}

fn spawn_frag[K](mut w ecs.World, marker K) {
	for _ in 0 .. 20 {
		e := w.spawn(Data{1.0})
		w.insert(e, marker) or { panic(err) }
	}
}

fn bench_iter_frag() Result {
	mut w := ecs.World.new()
	spawn_frag(mut w, FragA{})
	spawn_frag(mut w, FragB{})
	spawn_frag(mut w, FragC{})
	spawn_frag(mut w, FragD{})
	spawn_frag(mut w, FragE{})
	spawn_frag(mut w, FragF{})
	spawn_frag(mut w, FragG{})
	spawn_frag(mut w, FragH{})
	spawn_frag(mut w, FragI{})
	spawn_frag(mut w, FragJ{})
	spawn_frag(mut w, FragK{})
	spawn_frag(mut w, FragL{})
	spawn_frag(mut w, FragM{})
	spawn_frag(mut w, FragN{})
	spawn_frag(mut w, FragO{})
	spawn_frag(mut w, FragP{})
	spawn_frag(mut w, FragQ{})
	spawn_frag(mut w, FragR{})
	spawn_frag(mut w, FragS{})
	spawn_frag(mut w, FragT{})
	spawn_frag(mut w, FragU{})
	spawn_frag(mut w, FragV{})
	spawn_frag(mut w, FragW{})
	spawn_frag(mut w, FragX{})
	spawn_frag(mut w, FragY{})
	spawn_frag(mut w, FragZ{})
	q := w.query[DataMut]()
	return measure('iter_frag', 26 * 20, fn [mut w, q] () {
		for mut item in q.iter_mut(mut w) {
			item.data.v *= 2.0
		}
	})
}

// --- bundles/spawn_many.rs -------------------------------------------------
// 2,000 entities of 15 components, then `clear_entities`.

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
	return measure('spawn_many', 2000, fn [mut w] () {
		for _ in 0 .. 2000 {
			w.spawn(Fifteen{})
		}
		w.clear_entities()
	})
}

// --- components/add_remove_table.rs, add_remove_sparse_set.rs -------------
// 10,000 entities with `A`; insert `B` on each, then remove it.

struct AddA {
	v f32
}

struct AddB {
	v f32
}

@[ecs.SparseSet]
struct AddBSparse {
	v f32
}

fn bench_add_remove[K](name string, b K) Result {
	mut w := ecs.World.new()
	mut entities := []ecs.Entity{cap: 10_000}
	for _ in 0 .. 10_000 {
		entities << w.spawn(AddA{0})
	}
	return measure(name, 10_000, fn [mut w, entities, b] [K]() {
		for e in entities {
			w.insert(e, b) or { panic(err) }
		}
		for e in entities {
			w.remove[K](e) or { panic(err) }
		}
	})
}

// --- components/insert_simple.rs --------------------------------------------
// A new world, then 10,000 `Body` entities in one `spawn_batch`.

fn bench_insert_simple() Result {
	bodies := []Body{len: 10_000}
	return measure('insert_simple', 10_000, fn [bodies] () {
		mut w := ecs.World.new()
		w.spawn_batch(bodies)
	})
}

// --- world/world_get.rs ------------------------------------------------------
// `get` of each of 50,000 entities (table and sparse storage).

struct GetTable {
	v f32
}

@[ecs.SparseSet]
struct GetSparse {
	v f32
}

fn bench_world_get[K](name string, value K) Result {
	mut w := ecs.World.new()
	entities := w.spawn_batch([]K{len: 50_000, init: value})
	return measure(name, 50_000, fn [w, entities] [K]() {
		mut sum := f32(0)
		for e in entities {
			c := w.get[K](e) or { panic('missing') }
			sum += c.v
		}
		if sum < 0 {
			println(sum)
		}
	})
}

// --- change_detection.rs (all_added_detection, all_changed_detection) -------
// 50,000 entities; count those matching `Added` or `Changed`.

struct Watched {
mut:
	v f32
}

struct AddedWatched {
	e ecs.Entity
	a ecs.Added[Watched]
}

struct ChangedWatched {
	e ecs.Entity
	c ecs.Changed[Watched]
}

struct WatchedMut {
mut:
	w &Watched
}

// The world is built once; each iteration makes a new query state, which
// has not run before and so sees every entity as added (or changed), as
// Bevy's setup does.
fn bench_added_detection() Result {
	mut w := ecs.World.new()
	w.spawn_batch([]Watched{len: 50_000})
	return measure('all_added_detection', 50_000, fn [w] () {
		q := w.query[AddedWatched]()
		if q.count(w) != 50_000 {
			panic('added count')
		}
	})
}

fn bench_changed_detection() Result {
	mut w := ecs.World.new()
	w.spawn_batch([]Watched{len: 50_000})
	w.clear_trackers()
	for mut item in w.query[WatchedMut]().iter_mut(mut w) {
		item.w.v += 1
	}
	return measure('all_changed_detection', 50_000, fn [w] () {
		q := w.query[ChangedWatched]()
		if q.count(w) != 50_000 {
			panic('changed count')
		}
	})
}

// --- scheduling/running_systems.rs (empty_systems) ------------------------
// A schedule of 100 systems that do nothing.

struct Empty0 {}

fn (mut s Empty0) run() ! {}

struct Empty1 {}

fn (mut s Empty1) run() ! {}

struct Empty2 {}

fn (mut s Empty2) run() ! {}

struct Empty3 {}

fn (mut s Empty3) run() ! {}

struct Empty4 {}

fn (mut s Empty4) run() ! {}

fn bench_empty_systems() Result {
	mut w := ecs.World.new()
	mut s := ecs.Schedule.new(ecs.schedule_label('Bench'))
	// Bevy adds `amount / 5` rounds of five systems.
	for _ in 0 .. 20 {
		s.add_systems(ecs.system(Empty0{}), ecs.system(Empty1{}), ecs.system(Empty2{}),
			ecs.system(Empty3{}), ecs.system(Empty4{}))
	}
	s.run(mut w)
	return measure('empty_systems', 100, fn [mut w, mut s] () {
		s.run(mut w)
	})
}

// --- world/commands.rs ------------------------------------------------------

struct CmdA {}

struct CmdB {}

struct CmdC {}

struct Matrix {
	m [16]f32
}

struct Vec3 {
	x f32
	y f32
	z f32
}

@[ecs.Bundle]
struct MatrixVec {
	m Matrix
	v Vec3
}

// spawn_commands: 10,000 `spawn_empty` with conditional inserts, every
// fifth despawned, applied at the end.
fn bench_spawn_commands() Result {
	mut w := ecs.World.new()
	mut queue := ecs.CommandQueue{}
	return measure('spawn_commands', 10_000, fn [mut w, mut queue] () {
		mut commands := ecs.Commands.new(mut queue, w)
		for i in 0 .. 10_000 {
			entity := commands.spawn_empty()
			entity.insert_if(CmdA{}, fn [i] () bool {
				return i % 2 == 0
			}).insert_if(CmdB{}, fn [i] () bool {
				return i % 3 == 0
			}).insert_if(CmdC{}, fn [i] () bool {
				return i % 4 == 0
			})
			if i % 5 == 0 {
				entity.despawn()
			}
		}
		queue.apply(mut w)
	})
}

// insert_commands: insert (Matrix, Vec3) on 10,000 entities through
// commands.
fn bench_insert_commands() Result {
	mut w := ecs.World.new()
	mut entities := []ecs.Entity{cap: 10_000}
	for _ in 0 .. 10_000 {
		entities << w.spawn_empty()
	}
	mut queue := ecs.CommandQueue{}
	return measure('insert_commands', 10_000, fn [mut w, mut queue, entities] () {
		mut commands := ecs.Commands.new(mut queue, w)
		for e in entities {
			commands.entity(e).insert(MatrixVec{})
		}
		queue.apply(mut w)
	})
}

struct CmdAQuery {
	e ecs.Entity
	a &CmdA
}

// despawn_commands: despawn 10,000 entities through commands.
fn bench_despawn_commands() Result {
	return measure('despawn_commands', 10_000, fn () {
		mut w := ecs.World.new()
		w.spawn_batch([]CmdA{len: 10_000})
		mut queue := ecs.CommandQueue{}
		mut commands := ecs.Commands.new(mut queue, w)
		for item in w.query[CmdAQuery]().iter(w) {
			commands.entity(item.e).despawn()
		}
		queue.apply(mut w)
	})
}

// --- events/write.rs, events/iter.rs (messages, size 4) ---------------------

struct BenchMessage {
	b [4]u8
}

fn bench_messages_write() Result {
	mut msgs := ecs.Messages[BenchMessage]{}
	for _ in 0 .. 2 {
		for _ in 0 .. 10_000 {
			msgs.write(BenchMessage{})
		}
		msgs.update()
	}
	return measure('messages_write', 10_000, fn [mut msgs] () {
		for _ in 0 .. 10_000 {
			msgs.write(BenchMessage{})
		}
		msgs.update()
	})
}

fn bench_messages_iter() Result {
	mut msgs := ecs.Messages[BenchMessage]{}
	for _ in 0 .. 10_000 {
		msgs.write(BenchMessage{})
	}
	return measure('messages_iter', 10_000, fn [msgs] () {
		mut cursor := ecs.MessageCursor{}
		mut n := 0
		for m in cursor.read(msgs) {
			n += m.b[0]
		}
		if n < 0 {
			println(n)
		}
	})
}

fn baseline_benches() []Result {
	mut out := []Result{}
	out << bench_iter_frag()
	out << bench_spawn_many()
	out << bench_add_remove('add_remove_table', AddB{0})
	out << bench_add_remove('add_remove_sparse_set', AddBSparse{0})
	out << bench_insert_simple()
	out << bench_world_get('world_get_table', GetTable{1})
	out << bench_world_get('world_get_sparse', GetSparse{1})
	out << bench_added_detection()
	out << bench_changed_detection()
	out << bench_empty_systems()
	out << bench_spawn_commands()
	out << bench_insert_commands()
	out << bench_despawn_commands()
	out << bench_messages_write()
	out << bench_messages_iter()
	return out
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
	if os.args.len <= 1 {
		results << baseline_benches()
	}
	println('| Benchmark | Entities | Median | Fastest – slowest |')
	println('|---|---|---|---|')
	for r in results {
		println('| ${r.name} | ${r.n} | ${format_ns(r.median)} | ${format_ns(r.fastest)} – ${format_ns(r.slowest)} |')
	}
}
