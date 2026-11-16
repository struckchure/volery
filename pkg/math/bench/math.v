// T5b: the spec §6 benchmark set. Each operation on a SIMD-layout type runs
// against the same operation on the generic f32 type it forwards to
// (math/README.md, "SIMD-layout types"). Run with:
//
//   v run tools/bench.vsh math
//
// Every kernel is a `@[noinline]` function with `@[direct_array_access]`, so
// the loops index the arrays without V's bounds checks and the timings are
// the maths, not `array__get` / `array__set`. Outputs go to arrays so clang
// cannot drop the work. The `Aabb3d` ray slab test of §6 waits for `shape`
// (T8b).
module main

import time
import volery.pkg.math

const n = 1_000_000
const n_mat = 200_000
const runs = 9

// best returns the fastest of `runs` timings of f, in milliseconds.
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

struct Data {
mut:
	v3a     []math.Vec3A
	v3a_b   []math.Vec3A
	v3a_out []math.Vec3A
	v3      []math.Vec3
	v3_b    []math.Vec3
	v3_out  []math.Vec3
	f_out   []f32
	v4      []math.Vec4
	v4_b    []math.Vec4
	v4_out  []math.Vec4
	v4t     []math.Vec4T[f32]
	v4t_b   []math.Vec4T[f32]
	v4t_out []math.Vec4T[f32]
	q       []math.Quat
	q_b     []math.Quat
	q_out   []math.Quat
	qt      []math.QuatT[f32]
	qt_b    []math.QuatT[f32]
	qt_out  []math.QuatT[f32]
	m4      []math.Mat4
	m4_b    []math.Mat4
	m4_out  []math.Mat4
	m4t     []math.Mat4T[f32]
	m4t_b   []math.Mat4T[f32]
	m4t_out []math.Mat4T[f32]
	a3a     []math.Affine3A
	a3      []math.Affine3
}

fn make_data() Data {
	mut d := Data{}
	mut s := u64(0x9e37_79b9_7f4a_7c15)
	for i in 0 .. n {
		s = s * 6364136223846793005 + 1442695040888963407
		x := f32(s >> 40) / f32(1 << 24) * 10.0 + 0.5
		y := f32(i % 13) * 0.25 + 1
		z := f32(i % 7) - 3.5
		d.v3a << math.vec3a(x, y, z)
		d.v3a_b << math.vec3a(z, x, y)
		d.v3 << math.vec3(x, y, z)
		d.v3_b << math.vec3(z, x, y)
		v4t := math.Vec4T[f32]{x, y, z, 1}
		v4t_b := math.Vec4T[f32]{z, x, y, 2}
		d.v4t << v4t
		d.v4t_b << v4t_b
		d.v4 << v4t.as_vec4()
		d.v4_b << v4t_b.as_vec4()
		qt := math.quatt_from_axis_angle(math.vec3(x, y, z).normalize(), x)
		qt_b := math.quatt_from_axis_angle(math.vec3(z, x, y).normalize(), y)
		d.qt << qt
		d.qt_b << qt_b
		d.q << qt.as_quat()
		d.q_b << qt_b.as_quat()
	}
	for i in 0 .. n_mat {
		t := d.v3[i]
		m := math.mat4t_from_scale_rotation_translation(math.vec3(1.5, 2, 0.5), d.qt[i],
			t)
		m_b := math.mat4t_from_scale_rotation_translation(math.vec3(0.5, 1, 3), d.qt_b[i],
			d.v3_b[i])
		d.m4t << m
		d.m4t_b << m_b
		d.m4 << m.as_mat4()
		d.m4_b << m_b.as_mat4()
		a := math.affine3t_from_scale_rotation_translation(math.vec3(1.5, 2, 0.5), d.qt[i],
			t)
		d.a3 << a
		d.a3a << a.as_affine3a()
	}
	d.v3a_out = []math.Vec3A{len: n}
	d.v3_out = []math.Vec3{len: n}
	d.f_out = []f32{len: n}
	d.v4_out = []math.Vec4{len: n}
	d.v4t_out = []math.Vec4T[f32]{len: n}
	d.q_out = []math.Quat{len: n}
	d.qt_out = []math.QuatT[f32]{len: n}
	d.m4_out = []math.Mat4{len: n_mat}
	d.m4t_out = []math.Mat4T[f32]{len: n_mat}
	return d
}

// --- kernels: SIMD-layout type ----------------------------------------------------

@[direct_array_access; noinline]
fn k_vec3a_add(mut out []math.Vec3A, a []math.Vec3A, b []math.Vec3A) {
	for i in 0 .. a.len {
		out[i] = a[i] + b[i]
	}
}

@[direct_array_access; noinline]
fn k_vec3a_dot(mut out []f32, a []math.Vec3A, b []math.Vec3A) {
	for i in 0 .. a.len {
		out[i] = a[i].dot(b[i])
	}
}

@[direct_array_access; noinline]
fn k_vec3a_normalize(mut out []math.Vec3A, a []math.Vec3A) {
	for i in 0 .. a.len {
		out[i] = a[i].normalize()
	}
}

@[direct_array_access; noinline]
fn k_vec4_lerp(mut out []math.Vec4, a []math.Vec4, b []math.Vec4) {
	for i in 0 .. a.len {
		out[i] = a[i].lerp(b[i], 0.25)
	}
}

@[direct_array_access; noinline]
fn k_quat_mul(mut out []math.Quat, a []math.Quat, b []math.Quat) {
	for i in 0 .. a.len {
		out[i] = a[i] * b[i]
	}
}

@[direct_array_access; noinline]
fn k_quat_mul_vec3(mut out []math.Vec3, a []math.Quat, v []math.Vec3) {
	for i in 0 .. a.len {
		out[i] = a[i].mul_vec3(v[i])
	}
}

@[direct_array_access; noinline]
fn k_mat4_mul(mut out []math.Mat4, a []math.Mat4, b []math.Mat4) {
	for i in 0 .. a.len {
		out[i] = a[i] * b[i]
	}
}

@[direct_array_access; noinline]
fn k_mat4_mul_vec4(mut out []math.Vec4, a []math.Mat4, v []math.Vec4) {
	for i in 0 .. a.len {
		out[i] = a[i].mul_vec4(v[i])
	}
}

@[direct_array_access; noinline]
fn k_mat4_inverse(mut out []math.Mat4, a []math.Mat4) {
	for i in 0 .. a.len {
		out[i] = a[i].inverse()
	}
}

@[direct_array_access; noinline]
fn k_affine3a_transform_point3(mut out []math.Vec3, a []math.Affine3A, p []math.Vec3) {
	for i in 0 .. a.len {
		out[i] = a[i].transform_point3(p[i])
	}
}

// --- kernels: generic f32 type ----------------------------------------------------

@[direct_array_access; noinline]
fn k_vec3_add(mut out []math.Vec3, a []math.Vec3, b []math.Vec3) {
	for i in 0 .. a.len {
		out[i] = a[i] + b[i]
	}
}

@[direct_array_access; noinline]
fn k_vec3_dot(mut out []f32, a []math.Vec3, b []math.Vec3) {
	for i in 0 .. a.len {
		out[i] = a[i].dot(b[i])
	}
}

@[direct_array_access; noinline]
fn k_vec3_normalize(mut out []math.Vec3, a []math.Vec3) {
	for i in 0 .. a.len {
		out[i] = a[i].normalize()
	}
}

@[direct_array_access; noinline]
fn k_vec4t_lerp(mut out []math.Vec4T[f32], a []math.Vec4T[f32], b []math.Vec4T[f32]) {
	for i in 0 .. a.len {
		out[i] = a[i].lerp(b[i], 0.25)
	}
}

@[direct_array_access; noinline]
fn k_quatt_mul(mut out []math.QuatT[f32], a []math.QuatT[f32], b []math.QuatT[f32]) {
	for i in 0 .. a.len {
		out[i] = a[i] * b[i]
	}
}

@[direct_array_access; noinline]
fn k_quatt_mul_vec3(mut out []math.Vec3, a []math.QuatT[f32], v []math.Vec3) {
	for i in 0 .. a.len {
		out[i] = a[i].mul_vec3(v[i])
	}
}

@[direct_array_access; noinline]
fn k_mat4t_mul(mut out []math.Mat4T[f32], a []math.Mat4T[f32], b []math.Mat4T[f32]) {
	for i in 0 .. a.len {
		out[i] = a[i] * b[i]
	}
}

@[direct_array_access; noinline]
fn k_mat4t_mul_vec4(mut out []math.Vec4T[f32], a []math.Mat4T[f32], v []math.Vec4T[f32]) {
	for i in 0 .. a.len {
		out[i] = a[i].mul_vec4(v[i])
	}
}

@[direct_array_access; noinline]
fn k_mat4t_inverse(mut out []math.Mat4T[f32], a []math.Mat4T[f32]) {
	for i in 0 .. a.len {
		out[i] = a[i].inverse()
	}
}

@[direct_array_access; noinline]
fn k_affine3_transform_point3(mut out []math.Vec3, a []math.Affine3, p []math.Vec3) {
	for i in 0 .. a.len {
		out[i] = a[i].transform_point3(p[i])
	}
}

fn row(name string, simd f64, generic f64) {
	println('${name:-34s} ${simd:8.3f} ${generic:8.3f}   ${simd / generic:5.2f}')
}

fn main() {
	mut d := make_data()
	println('math: best of ${runs} (ms); SIMD-layout type vs the generic f32 type; ratio > 1 means the SIMD type is slower')
	println('${'operation':-34s} ${'SIMD':>8s} ${'generic':>8s}   ratio')
	unsafe {
		row('Vec3A + Vec3A (1M)', best(fn [mut d] () {
			k_vec3a_add(mut d.v3a_out, d.v3a, d.v3a_b)
		}), best(fn [mut d] () {
			k_vec3_add(mut d.v3_out, d.v3, d.v3_b)
		}))
		row('Vec3A.dot (1M)', best(fn [mut d] () {
			k_vec3a_dot(mut d.f_out, d.v3a, d.v3a_b)
		}), best(fn [mut d] () {
			k_vec3_dot(mut d.f_out, d.v3, d.v3_b)
		}))
		row('Vec3A.normalize (1M)', best(fn [mut d] () {
			k_vec3a_normalize(mut d.v3a_out, d.v3a)
		}), best(fn [mut d] () {
			k_vec3_normalize(mut d.v3_out, d.v3)
		}))
		row('Vec4.lerp (1M)', best(fn [mut d] () {
			k_vec4_lerp(mut d.v4_out, d.v4, d.v4_b)
		}), best(fn [mut d] () {
			k_vec4t_lerp(mut d.v4t_out, d.v4t, d.v4t_b)
		}))
		row('Quat * Quat (1M)', best(fn [mut d] () {
			k_quat_mul(mut d.q_out, d.q, d.q_b)
		}), best(fn [mut d] () {
			k_quatt_mul(mut d.qt_out, d.qt, d.qt_b)
		}))
		row('Quat.mul_vec3 (1M)', best(fn [mut d] () {
			k_quat_mul_vec3(mut d.v3_out, d.q, d.v3)
		}), best(fn [mut d] () {
			k_quatt_mul_vec3(mut d.v3_out, d.qt, d.v3)
		}))
		row('Mat4 * Mat4 (200k)', best(fn [mut d] () {
			k_mat4_mul(mut d.m4_out, d.m4, d.m4_b)
		}), best(fn [mut d] () {
			k_mat4t_mul(mut d.m4t_out, d.m4t, d.m4t_b)
		}))
		row('Mat4.mul_vec4 (200k)', best(fn [mut d] () {
			k_mat4_mul_vec4(mut d.v4_out, d.m4, d.v4)
		}), best(fn [mut d] () {
			k_mat4t_mul_vec4(mut d.v4t_out, d.m4t, d.v4t)
		}))
		row('Mat4.inverse (200k)', best(fn [mut d] () {
			k_mat4_inverse(mut d.m4_out, d.m4)
		}), best(fn [mut d] () {
			k_mat4t_inverse(mut d.m4t_out, d.m4t)
		}))
		row('Affine3A.transform_point3 (200k)', best(fn [mut d] () {
			k_affine3a_transform_point3(mut d.v3_out, d.a3a, d.v3)
		}), best(fn [mut d] () {
			k_affine3_transform_point3(mut d.v3_out, d.a3, d.v3)
		}))
	}
	// Keep the outputs alive.
	mut sink := f64(0)
	sink += d.v3a_out[7].x + d.v3_out[7].x + d.f_out[7] + d.v4_out[7].x + d.v4t_out[7].x
	sink += d.q_out[7].x + d.qt_out[7].x + d.m4_out[7].x_axis.x + d.m4t_out[7].x_axis.x
	println('(sink ${sink:.3f})')
}
