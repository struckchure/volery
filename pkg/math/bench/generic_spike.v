// T1 spike: does a generic vector family (`Vec3T[T]` with aliases) cost run
// time against a hand-written concrete type? Same methods, same bodies,
// `@[inline]` on both, as glam marks its methods. Run with:
//
//   v run tools/bench.vsh math-spike
module main

import time

#include <math.h>

fn C.sqrtf(x f32) f32
fn C.sqrt(x f64) f64

// --- generic family ---------------------------------------------------------

struct Vec3T[T] {
mut:
	x T
	y T
	z T
}

type GVec3 = Vec3T[f32]

@[inline]
fn (a Vec3T[T]) + (b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{a.x + b.x, a.y + b.y, a.z + b.z}
}

@[inline]
fn (a Vec3T[T]) dot(b Vec3T[T]) T {
	return a.x * b.x + a.y * b.y + a.z * b.z
}

@[inline]
fn (a Vec3T[T]) length() T {
	$if T is f32 {
		return C.sqrtf(a.dot(a))
	} $else $if T is f64 {
		return C.sqrt(a.dot(a))
	} $else {
		$compile_error('length is defined for float vectors only')
	}
}

@[inline]
fn (a Vec3T[T]) mul_scalar(s T) Vec3T[T] {
	return Vec3T[T]{a.x * s, a.y * s, a.z * s}
}

@[inline]
fn (a Vec3T[T]) normalize() Vec3T[T] {
	return a.mul_scalar(T(1) / a.length())
}

@[inline]
fn (a Vec3T[T]) cross(b Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}
}

// --- hand-written concrete type -------------------------------------------

struct CVec3 {
mut:
	x f32
	y f32
	z f32
}

@[inline]
fn (a CVec3) + (b CVec3) CVec3 {
	return CVec3{a.x + b.x, a.y + b.y, a.z + b.z}
}

@[inline]
fn (a CVec3) dot(b CVec3) f32 {
	return a.x * b.x + a.y * b.y + a.z * b.z
}

@[inline]
fn (a CVec3) length() f32 {
	return C.sqrtf(a.dot(a))
}

@[inline]
fn (a CVec3) mul_scalar(s f32) CVec3 {
	return CVec3{a.x * s, a.y * s, a.z * s}
}

@[inline]
fn (a CVec3) normalize() CVec3 {
	return a.mul_scalar(1 / a.length())
}

@[inline]
fn (a CVec3) cross(b CVec3) CVec3 {
	return CVec3{a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}
}

// --- kernels: identical bodies over the two types ---------------------------

@[direct_array_access]
fn g_add(a []GVec3, b []GVec3, mut out []GVec3) {
	for i in 0 .. a.len {
		out[i] = a[i] + b[i]
	}
}

@[direct_array_access]
fn c_add(a []CVec3, b []CVec3, mut out []CVec3) {
	for i in 0 .. a.len {
		out[i] = a[i] + b[i]
	}
}

@[direct_array_access]
fn g_dot(a []GVec3, b []GVec3) f32 {
	mut s := f32(0)
	for i in 0 .. a.len {
		s += a[i].dot(b[i])
	}
	return s
}

@[direct_array_access]
fn c_dot(a []CVec3, b []CVec3) f32 {
	mut s := f32(0)
	for i in 0 .. a.len {
		s += a[i].dot(b[i])
	}
	return s
}

@[direct_array_access]
fn g_length(a []GVec3) f32 {
	mut s := f32(0)
	for i in 0 .. a.len {
		s += a[i].length()
	}
	return s
}

@[direct_array_access]
fn c_length(a []CVec3) f32 {
	mut s := f32(0)
	for i in 0 .. a.len {
		s += a[i].length()
	}
	return s
}

@[direct_array_access]
fn g_normalize(a []GVec3, mut out []GVec3) {
	for i in 0 .. a.len {
		out[i] = a[i].normalize()
	}
}

@[direct_array_access]
fn c_normalize(a []CVec3, mut out []CVec3) {
	for i in 0 .. a.len {
		out[i] = a[i].normalize()
	}
}

@[direct_array_access]
fn g_cross(a []GVec3, b []GVec3, mut out []GVec3) {
	for i in 0 .. a.len {
		out[i] = a[i].cross(b[i])
	}
}

@[direct_array_access]
fn c_cross(a []CVec3, b []CVec3, mut out []CVec3) {
	for i in 0 .. a.len {
		out[i] = a[i].cross(b[i])
	}
}

// --- harness ----------------------------------------------------------------

struct Sink {
mut:
	f f32
}

// measure returns the median of 11 samples, in ns per call.
fn measure(f fn ()) f64 {
	for _ in 0 .. 3 {
		f()
	}
	mut samples := []f64{}
	for _ in 0 .. 11 {
		t0 := time.sys_mono_now()
		f()
		samples << f64(time.sys_mono_now() - t0)
	}
	samples.sort()
	return samples[5]
}

fn main() {
	n := 1_000_000
	mut ga := []GVec3{len: n, init: GVec3{f32(index % 7) + 1, f32(index % 5) + 2, 3}}
	mut gb := []GVec3{len: n, init: GVec3{2, f32(index % 3) + 1, f32(index % 11) + 1}}
	mut ca := []CVec3{len: n, init: CVec3{f32(index % 7) + 1, f32(index % 5) + 2, 3}}
	mut cb := []CVec3{len: n, init: CVec3{2, f32(index % 3) + 1, f32(index % 11) + 1}}
	mut gout := []GVec3{len: n}
	mut cout := []CVec3{len: n}
	mut sink := &Sink{}
	rows := [
		['add', measure(fn [ga, gb, mut gout] () {
			g_add(ga, gb, mut gout)
		}).str(), measure(fn [ca, cb, mut cout] () {
			c_add(ca, cb, mut cout)
		}).str()],
		['dot', measure(fn [ga, gb, mut sink] () {
			sink.f += g_dot(ga, gb)
		}).str(), measure(fn [ca, cb, mut sink] () {
			sink.f += c_dot(ca, cb)
		}).str()],
		['length', measure(fn [ga, mut sink] () {
			sink.f += g_length(ga)
		}).str(), measure(fn [ca, mut sink] () {
			sink.f += c_length(ca)
		}).str()],
		['normalize', measure(fn [ga, mut gout] () {
			g_normalize(ga, mut gout)
		}).str(), measure(fn [ca, mut cout] () {
			c_normalize(ca, mut cout)
		}).str()],
		['cross', measure(fn [ga, gb, mut gout] () {
			g_cross(ga, gb, mut gout)
		}).str(), measure(fn [ca, cb, mut cout] () {
			c_cross(ca, cb, mut cout)
		}).str()],
	]
	// Results must agree, so neither side was optimised away differently.
	g_cross(ga, gb, mut gout)
	c_cross(ca, cb, mut cout)
	for i in [0, n / 2, n - 1] {
		if gout[i].x != cout[i].x || gout[i].z != cout[i].z {
			panic('generic and concrete results differ at ${i}')
		}
	}
	println('| Operation (1M Vec3) | Generic `Vec3T[f32]` | Concrete `Vec3` | Ratio |')
	println('|---|---|---|---|')
	for r in rows {
		g := r[1].f64()
		c := r[2].f64()
		println('| ${r[0]} | ${g / 1000:.0f} µs | ${c / 1000:.0f} µs | ${g / c:.3f} |')
	}
	if sink.f == 0 {
		println('(sink ${sink.f})')
	}
}
