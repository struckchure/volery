module render

import os
import volery.pkg.math

// Under `v test` the device is sokol's dummy backend: no native features,
// and every hatch entry point fails cleanly.
fn test_native_hatch_on_dummy_backend() {
	assert native_supported() == []
	assert !native_supports(.ray_query)
	assert native_render_encoder() == unsafe { nil }
	NativeBuffer.new(16, []) or {
		assert err.msg().contains('no native backend')
		return
	}
	assert false
}

// The real-backend checks build and run testdata/native_probe.v (about a
// minute of compiling), so they run only with VOLERY_NATIVE_PROBE=1, on
// macOS.
fn test_native_probe_on_metal() {
	$if !macos {
		return
	}
	if os.getenv('VOLERY_NATIVE_PROBE') != '1' {
		eprintln('skipped: set VOLERY_NATIVE_PROBE=1 to run the Metal probe')
		return
	}
	probe := os.join_path(os.dir(@FILE), 'testdata', 'native_probe.v')
	res := os.exec([@VEXE, 'run', probe])
	println(res.output)
	assert res.exit_code == 0
	assert !res.output.contains('\nfail ') && !res.output.starts_with('fail ')
	for c in ['features', 'sokol handle', 'dispatch', 'copy from sokol buffer',
		'encoders outside passes', 'gpu timer', 'mesh pipeline', 'mesh draw outside a pass', 'ray query'] {
		assert res.output.contains('ok ${c}\n'), c
	}
	assert res.output.contains('ray_query')
	assert res.output.contains('mesh_shader')
}

// The dummy backend has no timestamp queries: no timer, CPU times only.
fn test_gpu_timer_absent_on_dummy_backend() {
	assert GpuTimer.new() == none
}

// Ray tracing needs the native `ray_query` feature; the dummy backend has none.
fn test_ray_tracing_absent_on_dummy_backend() {
	NativeBlas.build([math.vec3(0, 0, 0), math.vec3(1, 0, 0), math.vec3(0, 1, 0)], [
		u32(0),
		1,
		2,
	]) or {
		assert err.msg().contains('ray_query')
		return
	}
	assert false
}
