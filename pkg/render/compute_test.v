module render

import volery.internal.sokol_gfx as sg
import volery.pkg.shader as shaders

// A compute variant's storage images and workgroup size reach sokol's
// shader description.
fn test_compute_variant_shader_desc() ! {
	v := shaders.ShaderVariant{
		module:         'test::compute'
		compute:        shaders.StageFunc{
			source: 'kernel'
			entry:  'main0'
		}
		views:          [
			shaders.ShaderView{
				kind:          .storage_image
				stage:         .compute
				slot:          3
				name:          'dst'
				access_format: 'r16f'
				writeonly:     true
				msl_texture_n: 1
			},
		]
		workgroup_size: [8, 8, 1]
	}
	d := shader_desc(&v)!
	assert d.views[3].storage_image.stage == .compute
	assert d.views[3].storage_image.access_format == .r16f
	assert d.views[3].storage_image.writeonly
	assert d.views[3].storage_image.msl_texture_n == 1
	assert d.mtl_threads_per_threadgroup.x == 8 && d.mtl_threads_per_threadgroup.y == 8
		&& d.mtl_threads_per_threadgroup.z == 1
	bad := shaders.ShaderVariant{
		...v
		views: [shaders.ShaderView{
			...v.views[0]
			access_format: 'bc1'
		}]
	}
	if _ := shader_desc(&bad) {
		assert false
	}
}

// Equal descriptors share one compute pipeline id; a device without
// compute fails the pipeline instead of creating it.
fn test_compute_pipeline_cache_on_dummy_backend() {
	mut ctx := &RenderContext{}
	ctx.init_headless() or { panic(err) }
	defer { ctx.shutdown() }
	mut cache := PipelineCache{}
	d := ComputePipelineDescriptor{
		label:         'test'
		shader_module: 'test::compute'
	}
	a := cache.queue_compute_pipeline(d)
	assert cache.queue_compute_pipeline(d) == a
	other := cache.queue_compute_pipeline(ComputePipelineDescriptor{
		...d
		shader_defs: [shaders.def_bool('X', true)]
	})
	assert other != a
	assert cache.get_compute_pipeline_state(a) == .queued
	if sg.query_features().compute {
		return
	}
	cache.process_queue()
	assert cache.get_compute_pipeline_state(a) == .err
	assert cache.get_compute_pipeline(a) == none
	cache.destroy()
}
