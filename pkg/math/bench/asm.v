// T5a: hardware square root and fused multiply-add (math/libm/asm.v) against
// the pure-V functions they replace. Run with:
//
//   v run tools/bench.vsh math-asm
//
// which builds this file twice with -prod: once as is (assembly on arm64 and
// amd64) and once with `-d volery_scalar_math` (pure V everywhere).
//
// - Scalar loops call `libm.sqrtf` (the dispatching function) and
//   `libm.soft_sqrtf` side by side in one binary.
// - Vector loops (`Vec3A.normalize`, `DVec3.length`, `Vec4.mul_add`) go
//   through the whole math library, so they compare the two builds; they
//   also show whether an `asm` block keeps clang from vectorising a loop.
module main

import time
import volery.pkg.math
import volery.pkg.math.libm

const n = 1_000_000
const runs = 7

// best returns the fastest of `runs` timings of f, in milliseconds.
fn best(f fn () f64) (f64, f64) {
	mut min := f64(1e18)
	mut sink := 0.0
	for _ in 0 .. runs {
		sw := time.new_stopwatch()
		sink += f()
		ms := f64(sw.elapsed().microseconds()) / 1000.0
		if ms < min {
			min = ms
		}
	}
	return min, sink
}

struct Data {
mut:
	f32s  []f32
	f64s  []f64
	v3a   []math.Vec3A
	dv3   []math.DVec3
	v4    []math.Vec4
	out3a []math.Vec3A
	out4  []math.Vec4
}

fn make_data() Data {
	mut d := Data{}
	mut s := u64(0x9e37_79b9_7f4a_7c15)
	for i in 0 .. n {
		s = s * 6364136223846793005 + 1442695040888963407
		x := f32(s >> 40) / f32(1 << 24) * 100.0 + 0.001
		d.f32s << x
		d.f64s << f64(x) * 1.000001
		d.v3a << math.vec3a(x, x * 0.5 + 1, f32(i % 7) + 0.25)
		d.dv3 << math.dvec3(f64(x), f64(x) * 0.5 + 1, f64(i % 7) + 0.25)
		d.v4 << math.vec4(x, x * 0.5, 1.5, f32(i % 5))
	}
	d.out3a = []math.Vec3A{len: n}
	d.out4 = []math.Vec4{len: n}
	return d
}

fn main() {
	mut d := make_data()
	println('math-asm: assembly ${if libm.asm_active() { 'on' } else { 'off' }}, ${n} elements, best of ${runs} (ms)')

	// --- scalar loops: the dispatching function vs the pure-V one -----------
	if libm.asm_active() {
		t1, _ := best(fn [d] () f64 {
			mut acc := f32(0)
			for x in d.f32s {
				acc += libm.sqrtf(x)
			}
			return acc
		})
		t2, _ := best(fn [d] () f64 {
			mut acc := f32(0)
			for x in d.f32s {
				acc += libm.soft_sqrtf(x)
			}
			return acc
		})
		println('sqrtf   hardware ${t1:7.3f}   pure V ${t2:7.3f}   ${t2 / t1:5.1f}x')
		t3, _ := best(fn [d] () f64 {
			mut acc := 0.0
			for x in d.f64s {
				acc += libm.sqrt(x)
			}
			return acc
		})
		t4, _ := best(fn [d] () f64 {
			mut acc := 0.0
			for x in d.f64s {
				acc += libm.soft_sqrt(x)
			}
			return acc
		})
		println('sqrt    hardware ${t3:7.3f}   pure V ${t4:7.3f}   ${t4 / t3:5.1f}x')
		t5, _ := best(fn [d] () f64 {
			mut acc := f32(0)
			for x in d.f32s {
				acc = libm.fmaf(x, 0.5, acc)
			}
			return acc
		})
		t6, _ := best(fn [d] () f64 {
			mut acc := f32(0)
			for x in d.f32s {
				acc = libm.soft_fmaf(x, 0.5, acc)
			}
			return acc
		})
		println('fmaf    hardware ${t5:7.3f}   pure V ${t6:7.3f}   ${t6 / t5:5.1f}x')
		t7, _ := best(fn [d] () f64 {
			mut acc := 0.0
			for x in d.f64s {
				acc = libm.fma(x, 0.5, acc)
			}
			return acc
		})
		t8, _ := best(fn [d] () f64 {
			mut acc := 0.0
			for x in d.f64s {
				acc = libm.soft_fma(x, 0.5, acc)
			}
			return acc
		})
		println('fma     hardware ${t7:7.3f}   pure V ${t8:7.3f}   ${t8 / t7:5.1f}x')
	}

	// --- whole-library loops: compare against the other build ---------------
	tn, _ := best(fn [mut d] () f64 {
		for i in 0 .. n {
			d.out3a[i] = d.v3a[i].normalize()
		}
		return f64(d.out3a[n / 2].x)
	})
	println('Vec3A.normalize   ${tn:7.3f}')
	tl, _ := best(fn [d] () f64 {
		mut acc := 0.0
		for v in d.dv3 {
			acc += v.length()
		}
		return acc
	})
	println('DVec3.length      ${tl:7.3f}')
	tm, _ := best(fn [mut d] () f64 {
		for i in 0 .. n {
			d.out4[i] = d.v4[i].mul_add(d.v4[i], d.v4[n - 1 - i])
		}
		return f64(d.out4[n / 2].x)
	})
	println('Vec4.mul_add      ${tm:7.3f}')
}
