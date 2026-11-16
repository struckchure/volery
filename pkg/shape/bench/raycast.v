// T17: the `Aabb3d` ray slab test of the spec §6 benchmark set, which waited
// for `shape` (T8b). One ray against 1M boxes, and 1M rays against one box,
// with `RayCast3d.aabb_intersection_at` (Bevy's raycast3d.rs). Run with:
//
//   v run tools/bench.vsh shape
//
// Kernels are `@[noinline]` with `@[direct_array_access]`, as in
// math/bench/math.v, so the timings are the slab test, not V's bounds checks.
module main

import time
import volery.pkg.math
import volery.pkg.shape

const n = 1_000_000
const runs = 9

fn best(f fn ()) f64 {
	mut min := f64(1e18)
	for _ in 0 .. runs {
		sw := time.new_stopwatch()
		f()
		ms := f64(sw.elapsed().nanoseconds()) / 1e6
		if ms < min {
			min = ms
		}
	}
	return min
}

@[direct_array_access; noinline]
fn one_ray_many_boxes(ray shape.RayCast3d, boxes []shape.Aabb3d, mut out []f32) {
	for i in 0 .. boxes.len {
		out[i] = ray.aabb_intersection_at(boxes[i]) or { -1 }
	}
}

@[direct_array_access; noinline]
fn many_rays_one_box(rays []shape.RayCast3d, b shape.Aabb3d, mut out []f32) {
	for i in 0 .. rays.len {
		out[i] = rays[i].aabb_intersection_at(b) or { -1 }
	}
}

fn main() {
	mut s := u64(0x9e37_79b9_7f4a_7c15)
	mut boxes := []shape.Aabb3d{cap: n}
	mut rays := []shape.RayCast3d{cap: n}
	for i in 0 .. n {
		s = s * 6364136223846793005 + 1442695040888963407
		x := f32(s >> 40) / f32(1 << 24) * 20.0 - 10.0
		y := f32(i % 13) - 6.0
		z := f32(i % 7) * 3.0 + 2.0
		boxes << shape.aabb3d(math.vec3a(x, y, z), math.vec3a(0.5, 1.0, 1.5))
		// Some rays run parallel to an axis (a zero component), which the
		// NaN-ignoring min/max must handle.
		dx := if i % 5 == 0 { f32(0) } else { x * 0.1 }
		dir := math.dir3a(math.vec3a(dx, y * 0.1, 1.0)) or { panic(err) }
		rays << shape.ray_cast3d(math.vec3a(0, 0, -5), dir, 100.0)
	}
	ray := shape.ray_cast3d(math.vec3a(0, 0, -5), math.dir3a(math.vec3a(0.1, 0.05, 1.0)) or {
		panic(err)
	}, 100.0)
	target := shape.aabb3d(math.vec3a(0, 0, 10), math.vec3a(4, 4, 4))
	mut out := []f32{len: n}
	t1 := best(fn [ray, boxes, mut out] () {
		one_ray_many_boxes(ray, boxes, mut out)
	})
	mut hits1 := 0
	for v in out {
		if v >= 0 {
			hits1++
		}
	}
	t2 := best(fn [rays, target, mut out] () {
		many_rays_one_box(rays, target, mut out)
	})
	mut hits2 := 0
	for v in out {
		if v >= 0 {
			hits2++
		}
	}
	println('| Operation | ms (best of ${runs}) | hits |')
	println('|---|---|---|')
	println('| `RayCast3d.aabb_intersection_at`, 1 ray x 1M boxes | ${t1:.2f} | ${hits1} |')
	println('| `RayCast3d.aabb_intersection_at`, 1M rays x 1 box | ${t2:.2f} | ${hits2} |')
}
