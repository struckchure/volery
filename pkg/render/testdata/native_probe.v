// Native-API escape hatch probe on the real backend (T14a). Built and run by
// `native_test.v` with VOLERY_NATIVE_PROBE=1; `v test` itself always uses
// sokol's dummy backend. Prints one `ok <check>` or `fail <check>: <why>`
// line per check and exits within 60 s.
module main

import os
import time
import encoding.binary
import math as stdmath
import volery.pkg.math
import volery.pkg.render

const compute_src = '#version 460
layout(local_size_x = 64) in;
layout(std430, binding = 0) buffer Data {
	uint v[];
};
void main() {
	v[gl_GlobalInvocationID.x] = gl_GlobalInvocationID.x * 3u + 1u;
}
'

const slow_src = '#version 460
layout(local_size_x = 64) in;
layout(std430, binding = 0) buffer Data {
	float v[];
};
void main() {
	float x = float(gl_GlobalInvocationID.x);
	for (int i = 0; i < 20000; i++) {
		x = sin(x) * 1.0001 + 0.5;
	}
	v[gl_GlobalInvocationID.x] = x;
}
'

struct SlowJob {
	pipeline render.NativeComputePipeline
	data     render.NativeBuffer
}

fn record_slow(cmd voidptr, user voidptr) {
	j := unsafe { &SlowJob(user) }
	render.native_dispatch(cmd, &j.pipeline, [j.data.handle], [1024, 1, 1]!, [64, 1, 1]!)
}

// gpu_timer marks a frame around a slow native dispatch and reads it back.
fn gpu_timer() {
	mut t := render.GpuTimer.new() or {
		println('fail gpu timer: no timer on this backend')
		return
	}
	lib := render.NativeLibrary.compile(slow_src, .compute, 'slow') or { panic(err) }
	j := &SlowJob{
		pipeline: render.NativeComputePipeline.new(&lib) or { panic(err) }
		data:     render.NativeBuffer.new(1024 * 64 * 4, []) or { panic(err) }
	}
	sw := time.new_stopwatch()
	t.begin_frame(unsafe { nil })
	render.native_submit(record_slow, j, false) or { panic(err) }
	t.end_frame(j.data.handle)
	mut times := []render.RenderStageTime{}
	for _ in 0 .. 400 {
		times = t.collect()
		if times.len > 0 {
			break
		}
		time.sleep(5 * time.millisecond)
	}
	wall := f64(sw.elapsed().microseconds()) / 1000.0
	println('gpu frame ${times} wall ${wall:.2f} ms')
	// The dispatch takes about 8 ms on an M4; the marks must cover it.
	check('gpu timer', times.len == 1 && times[0].stage == 'frame' && times[0].ms > 1.0
		&& times[0].ms <= wall, 'times ${times}, wall ${wall} ms')
	t.destroy()
	j.data.release()
	j.pipeline.release()
	lib.release()
}

// mesh_pipeline builds the mesh_shader_intro example's pipeline (T14e).
fn mesh_pipeline() {
	dir := os.join_path(os.dir(@FILE), '..', '..', '..', 'assets', 'shaders', 'mesh_shader_intro')
	task := render.NativeLibrary.compile(os.read_file(os.join_path(dir, 'task.glsl')) or {
		panic(err)
	}, .task, 'task') or {
		println('fail mesh pipeline: ${err}')
		return
	}
	mesh := render.NativeLibrary.compile(os.read_file(os.join_path(dir, 'mesh.glsl')) or {
		panic(err)
	}, .mesh, 'mesh') or {
		println('fail mesh pipeline: ${err}')
		return
	}
	frag := render.NativeLibrary.compile(os.read_file(os.join_path(dir, 'fragment.glsl')) or {
		panic(err)
	}, .fragment, 'fragment') or {
		println('fail mesh pipeline: ${err}')
		return
	}
	p := render.NativeMeshPipeline.new(render.NativeMeshPipelineDescriptor{
		task:     &task
		mesh:     &mesh
		fragment: &frag
		color:    .rgba16_float
		depth:    .depth24_plus_stencil8
	}) or {
		println('fail mesh pipeline: ${err}')
		return
	}
	check('mesh pipeline', p.handle != unsafe { nil }, 'nil pipeline')
	check('mesh draw outside a pass', !render.native_draw_mesh_tasks(&p, []u8{len: 80},
		[1, 1, 1]!, 1, 1), 'drew without a pass')
	p.release()
	task.release()
	mesh.release()
	frag.release()
}

const rt_src = '#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x = 4) in;
layout(binding = 0) uniform accelerationStructureEXT scene;
layout(std430, binding = 1) buffer Hits {
	vec4 hits[];
};
void main() {
	uint i = gl_GlobalInvocationID.x;
	float xs[4] = float[](0.0, 3.0, 10.0, 0.5);
	rayQueryEXT q;
	rayQueryInitializeEXT(q, scene, gl_RayFlagsOpaqueEXT, 0xff, vec3(xs[i], 0.0, 0.0), 0.001,
		vec3(0.0, 0.0, 1.0), 100.0);
	while (rayQueryProceedEXT(q)) {
	}
	if (rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		hits[i] = vec4(rayQueryGetIntersectionTEXT(q, true),
			float(rayQueryGetIntersectionInstanceCustomIndexEXT(q, true)),
			float(rayQueryGetIntersectionInstanceIdEXT(q, true)), 1.0);
	} else {
		hits[i] = vec4(-1.0);
	}
}
'

struct RtJob {
	pipeline render.NativeComputePipeline
	tlas     render.NativeTlas
	out      render.NativeBuffer
}

fn record_rt(cmd voidptr, user voidptr) {
	j := unsafe { &RtJob(user) }
	render.native_dispatch_with_tlas(cmd, &j.pipeline, [unsafe { nil }, j.out.handle], &j.tlas,
		0, [1, 1, 1]!, [4, 1, 1]!)
}

// ray_query traces four rays at a quad instanced twice (T14f).
fn ray_query() {
	quad := [math.vec3(-1, -1, 0), math.vec3(1, -1, 0), math.vec3(1, 1, 0), math.vec3(-1, 1, 0)]
	blas := render.NativeBlas.build(quad, [u32(0), 1, 2, 2, 3, 0]) or {
		println('fail ray query: ${err}')
		return
	}
	a := render.NativeTlasInstance{
		blas:      &blas
		transform: math.affine3_from_translation(math.vec3(0, 0, 5))
		user_id:   7
	}
	b := render.NativeTlasInstance{
		blas:      &blas
		transform: math.affine3_from_translation(math.vec3(3, 0, 10))
		user_id:   9
	}
	tlas := render.NativeTlas.build([a, b]) or {
		println('fail ray query: ${err}')
		return
	}
	lib := render.NativeLibrary.compile(rt_src, .compute, 'ray_query') or {
		println('fail ray query: ${err}')
		return
	}
	j := &RtJob{
		pipeline: render.NativeComputePipeline.new(&lib) or { panic(err) }
		tlas:     tlas
		out:      render.NativeBuffer.new(64, []) or { panic(err) }
	}
	render.native_submit(record_rt, j, true) or { panic(err) }
	raw := j.out.bytes()
	mut v := []f32{len: 16}
	for i in 0 .. 16 {
		v[i] = stdmath.f32_from_bits(binary.little_endian_u32_at(raw, i * 4))
	}
	println('ray hits ${v}')
	near := fn (a f32, b f32) bool {
		return a - b < 1e-3 && b - a < 1e-3
	}
	check('ray query', near(v[0], 5) && v[1] == 7 && v[2] == 0 && near(v[4], 10) && v[5] == 9
		&& v[6] == 1 && v[8] == -1 && near(v[12], 5) && v[13] == 7, 'hits ${v}')
	j.out.release()
	j.pipeline.release()
	lib.release()
	tlas.release()
	blas.release()
}

struct Job {
	pipeline render.NativeComputePipeline
	data     render.NativeBuffer
	src      voidptr
	copy     render.NativeBuffer
}

fn record(cmd voidptr, user voidptr) {
	j := unsafe { &Job(user) }
	render.native_dispatch(cmd, &j.pipeline, [j.data.handle], [1, 1, 1]!, [64, 1, 1]!)
	if j.src != unsafe { nil } {
		render.native_copy_buffer(cmd, j.src, j.copy.handle, j.copy.size)
	}
}

fn check(name string, ok bool, why string) {
	if ok {
		println('ok ${name}')
	} else {
		println('fail ${name}: ${why}')
	}
}

fn main() {
	spawn fn () {
		time.sleep(60 * time.second)
		eprintln('native_probe: watchdog')
		exit(2)
	}()
	mut ctx := render.RenderContext{}
	ctx.init_headless() or {
		println('fail setup: ${err}')
		exit(1)
	}
	features := render.native_supported()
	println('features ${features}')
	check('features', features.len > 0, 'no native features')
	lib := render.NativeLibrary.compile(compute_src, .compute, 'probe') or {
		println('fail library: ${err}')
		exit(1)
	}
	pipeline := render.NativeComputePipeline.new(&lib) or {
		println('fail pipeline: ${err}')
		exit(1)
	}
	mut sokol_data := []u8{len: 256}
	for i in 0 .. 64 {
		binary.little_endian_put_u32_at(mut sokol_data, u32(1000 + i), i * 4)
	}
	sokol_buf := render.create_buffer_with_data(.storage, sokol_data, 'probe') or {
		println('fail sokol buffer: ${err}')
		exit(1)
	}
	j := &Job{
		pipeline: pipeline
		data:     render.NativeBuffer.new(256, []) or { panic(err) }
		src:      sokol_buf.native_handle()
		copy:     render.NativeBuffer.new(256, []) or { panic(err) }
	}
	check('sokol handle', j.src != unsafe { nil }, 'nil MTLBuffer')
	render.native_submit(record, j, true) or {
		println('fail submit: ${err}')
		exit(1)
	}
	out := j.data.bytes()
	mut dispatch_ok := true
	for i in 0 .. 64 {
		if binary.little_endian_u32_at(out, i * 4) != u32(i * 3 + 1) {
			dispatch_ok = false
		}
	}
	check('dispatch', dispatch_ok, 'unexpected values ${out[..16]}')
	copied := j.copy.bytes()
	check('copy from sokol buffer', copied == sokol_data, 'got ${copied[..16]}')
	check('encoders outside passes', render.native_render_encoder() == unsafe { nil }
		&& render.native_compute_encoder() == unsafe { nil }, 'an encoder is open')
	gpu_timer()
	mesh_pipeline()
	ray_query()
	j.data.release()
	j.copy.release()
	pipeline.release()
	lib.release()
	sokol_buf.destroy()
	render.shutdown()
	os.flush()
}
