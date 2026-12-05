module render

import volery.internal.sokol_gfx as sg
import volery.pkg.math

// Hardware ray tracing through the native-API escape hatch (Phase 14 T14f;
// Bevy reaches it through wgpu's `EXPERIMENTAL_RAY_QUERY`): bottom-level
// structures over meshes, top-level structures over instances, and compute
// shaders with GLSL `GL_EXT_ray_query` (`NativeLibrary.compile`). Metal only
// (`native_supports(.ray_query)`).

// NativeBlas is a bottom-level acceleration structure over one mesh's
// triangles (Bevy's `Blas`).
pub struct NativeBlas {
pub:
	handle    voidptr
	triangles int
}

// NativeBlas.build builds the structure (waits for the GPU).
pub fn NativeBlas.build(positions []math.Vec3, indices []u32) !NativeBlas {
	if !native_supports(.ray_query) {
		return error('render: this device has no ray tracing (native feature `ray_query`)')
	}
	if indices.len < 3 || indices.len % 3 != 0 {
		return error('render: a BLAS needs whole triangles, got ${indices.len} indices')
	}
	for i in indices {
		if int(i) >= positions.len {
			return error('render: BLAS index ${i} out of ${positions.len} positions')
		}
	}
	mut flat := []f32{cap: positions.len * 3}
	for p in positions {
		flat << p.x
		flat << p.y
		flat << p.z
	}
	return NativeBlas{
		handle:    sg.native_blas(flat, indices)!
		triangles: indices.len / 3
	}
}

// release frees the structure; TLASes built over it keep it alive.
pub fn (b &NativeBlas) release() {
	sg.native_release(b.handle)
}

// NativeTlasInstance places a BLAS in a TLAS. `user_id` is what GLSL's
// `rayQueryGetIntersectionInstanceCustomIndexEXT` returns.
pub struct NativeTlasInstance {
pub:
	blas      &NativeBlas
	transform math.Affine3 = math.Affine3{
		matrix3: math.Mat3{
			x_axis: math.Vec3{1, 0, 0}
			y_axis: math.Vec3{0, 1, 0}
			z_axis: math.Vec3{0, 0, 1}
		}
	}
	user_id   u32
	mask      u8 = 0xff
}

// NativeTlas is a top-level acceleration structure (Bevy's `Tlas`).
pub struct NativeTlas {
pub:
	handle    voidptr
	instances int
}

// NativeTlas.build builds the structure over `instances` (waits for the GPU).
pub fn NativeTlas.build(instances []NativeTlasInstance) !NativeTlas {
	if !native_supports(.ray_query) {
		return error('render: this device has no ray tracing (native feature `ray_query`)')
	}
	if instances.len == 0 {
		return error('render: a TLAS needs at least one instance')
	}
	mut blas := []voidptr{cap: instances.len}
	mut transforms := []f32{cap: instances.len * 12}
	mut ids := []u32{cap: instances.len}
	mut masks := []u8{cap: instances.len}
	for inst in instances {
		blas << inst.blas.handle
		t := inst.transform
		for col in [t.matrix3.x_axis, t.matrix3.y_axis, t.matrix3.z_axis, t.translation] {
			transforms << col.x
			transforms << col.y
			transforms << col.z
		}
		ids << inst.user_id
		masks << inst.mask
	}
	return NativeTlas{
		handle:    sg.native_tlas(blas, transforms, ids, masks)!
		instances: instances.len
	}
}

// release frees the structure.
pub fn (t &NativeTlas) release() {
	sg.native_release(t.handle)
}

// native_dispatch_with_tlas records a compute dispatch on `cmd` (from
// `native_submit`) with `buffers[i]` at buffer index i and `tlas` at
// `tlas_index` (leave that slot nil in `buffers`).
pub fn native_dispatch_with_tlas(cmd voidptr, p &NativeComputePipeline, buffers []voidptr, tlas &NativeTlas, tlas_index int, groups [3]int, threads [3]int) {
	sg.native_dispatch_tlas(cmd, p.handle, buffers, tlas.handle, tlas_index, groups, threads)
}

// NativeComputeBindings are the resources of a native compute dispatch
// inside a sokol compute pass: GLSL `binding = i` is buffer i for storage
// and uniform blocks and the TLAS, texture i for images and textures.
pub struct NativeComputeBindings {
pub:
	buffers  []voidptr // native buffers by index, nil to skip
	textures []voidptr // native textures by index (`Texture.native_handle`), nil to skip
	// sampler_index binds a linear, repeating sampler (-1 for none).
	sampler_index int = -1
	// uniforms are set inline at uniforms_index (-1 for none).
	uniforms       []u8
	uniforms_index int = -1
	tlas           ?&NativeTlas
	tlas_index     int
}

// native_dispatch_in_compute_pass dispatches `p` inside the open sokol
// compute pass (`ComputePass.begin`), so it is ordered with the frame's
// other passes. Returns false outside a compute pass or without Metal.
pub fn native_dispatch_in_compute_pass(p &NativeComputePipeline, b NativeComputeBindings, groups [3]int, threads [3]int) bool {
	tlas := if t := b.tlas { t.handle } else { unsafe { nil } }
	return sg.native_dispatch_in_pass(sg.NativePassDispatch{
		pipeline:      p.handle
		buffers:       b.buffers
		textures:      b.textures
		sampler_index: b.sampler_index
		bytes:         b.uniforms
		bytes_index:   b.uniforms_index
		tlas:          tlas
		tlas_index:    b.tlas_index
		groups:        groups
		threads:       threads
	})
}
