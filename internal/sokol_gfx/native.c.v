// V side of the native-API escape hatch (native_metal.m on Metal,
// native_stub.c elsewhere). `volery.pkg.render` wraps it as `render.native_*`.
module sokol_gfx

fn C.volery_native_features() int
fn C.volery_native_submit(f fn (cmd voidptr, user voidptr), user voidptr, wait bool) bool
fn C.volery_native_buffer(buf Buffer) voidptr
fn C.volery_native_image(img Image) voidptr
fn C.volery_native_release(obj voidptr)
fn C.volery_native_library(msl &char, err &&char) voidptr
fn C.volery_native_compute_pipeline(lib voidptr, entry &char, err &&char) voidptr
fn C.volery_native_new_buffer(size uint, data voidptr) voidptr
fn C.volery_native_buffer_contents(buf voidptr) voidptr
fn C.volery_native_dispatch(cmd voidptr, pipeline voidptr, buffers &voidptr, n int, gx int, gy int, gz int, tx int, ty int, tz int)
fn C.volery_native_copy_buffer(cmd voidptr, src voidptr, dst voidptr, size uint)
fn C.sg_mtl_render_command_encoder() voidptr
fn C.sg_mtl_compute_command_encoder() voidptr
fn C.sg_reset_state_cache()

// NativeCommandsFn records native commands on `cmd` (an id<MTLCommandBuffer>).
pub type NativeCommandsFn = fn (cmd voidptr, user voidptr)

// native_features is a bit set of the device's native features (see
// `render.NativeFeature`); 0 without a native backend or before setup.
pub fn native_features() int {
	return C.volery_native_features()
}

// native_submit records `f` on a new command buffer on sokol's queue and
// commits it, waiting for the GPU when `wait` is set.
pub fn native_submit(f NativeCommandsFn, user voidptr, wait bool) bool {
	return C.volery_native_submit(f, user, wait)
}

// native_buffer returns `buf`'s current native buffer (id<MTLBuffer>).
pub fn native_buffer(buf Buffer) voidptr {
	return C.volery_native_buffer(buf)
}

// native_image returns `img`'s current native texture (id<MTLTexture>).
pub fn native_image(img Image) voidptr {
	return C.volery_native_image(img)
}

// native_release releases an object the native_* functions created.
pub fn native_release(obj voidptr) {
	C.volery_native_release(obj)
}

fn native_error(err &char, what string) IError {
	if err == unsafe { nil } {
		return error('${what}: no native backend')
	}
	msg := unsafe { cstring_to_vstring(err) }
	unsafe { C.free(err) }
	return error('${what}: ${msg}')
}

// native_library compiles MSL source into a library (id<MTLLibrary>).
pub fn native_library(msl string) !voidptr {
	mut err := &char(unsafe { nil })
	lib := C.volery_native_library(&char(msl.str), &err)
	if lib == unsafe { nil } {
		return native_error(err, 'native library')
	}
	return lib
}

// native_compute_pipeline makes a compute pipeline from `entry` in `lib`.
pub fn native_compute_pipeline(lib voidptr, entry string) !voidptr {
	mut err := &char(unsafe { nil })
	p := C.volery_native_compute_pipeline(lib, &char(entry.str), &err)
	if p == unsafe { nil } {
		return native_error(err, 'native compute pipeline `${entry}`')
	}
	return p
}

// native_new_buffer makes a CPU-visible native buffer, copied from `data`
// when it is not empty, else `size` zeroed bytes.
pub fn native_new_buffer(size int, data []u8) voidptr {
	return C.volery_native_new_buffer(uint(size), if data.len > 0 {
		data.data
	} else {
		unsafe { nil }
	})
}

// native_buffer_contents is the CPU address of a buffer from native_new_buffer.
pub fn native_buffer_contents(buf voidptr) voidptr {
	return C.volery_native_buffer_contents(buf)
}

// native_dispatch encodes one compute dispatch on `cmd`, `buffers[i]` at
// buffer index i.
pub fn native_dispatch(cmd voidptr, pipeline voidptr, buffers []voidptr, groups [3]int, threads [3]int) {
	C.volery_native_dispatch(cmd, pipeline, buffers.data, buffers.len, groups[0], groups[1],
		groups[2], threads[0], threads[1], threads[2])
}

// native_copy_buffer encodes a copy of `size` bytes from `src` to `dst`.
pub fn native_copy_buffer(cmd voidptr, src voidptr, dst voidptr, size int) {
	C.volery_native_copy_buffer(cmd, src, dst, uint(size))
}

// native_render_encoder is sokol's open render encoder, nil outside a pass
// or without Metal. Call `native_reset_state` after using it.
pub fn native_render_encoder() voidptr {
	return C.sg_mtl_render_command_encoder()
}

// native_compute_encoder is sokol's open compute encoder (see
// `native_render_encoder`).
pub fn native_compute_encoder() voidptr {
	return C.sg_mtl_compute_command_encoder()
}

// native_reset_state makes sokol forget its cached bindings and pipeline
// after native calls changed them.
pub fn native_reset_state() {
	C.sg_reset_state_cache()
}

fn C.volery_native_mesh_pipeline(object_lib voidptr, object_entry &char, mesh_lib voidptr, mesh_entry &char, frag_lib voidptr, frag_entry &char, color_format int, depth_format int, samples int, payload_bytes int, max_mesh_groups int, err &&char) voidptr
fn C.volery_native_draw_mesh(pipeline voidptr, bytes voidptr, len int, gx int, gy int, gz int, object_threads int, mesh_threads int) bool

// NativeMeshStage is one stage of a mesh pipeline: a library and its entry.
pub struct NativeMeshStage {
pub:
	lib   voidptr
	entry string
}

// native_mesh_pipeline makes a mesh render pipeline (object stage optional)
// for a pass's colour and depth formats (depth `.none` for none).
pub fn native_mesh_pipeline(object ?NativeMeshStage, mesh NativeMeshStage, fragment NativeMeshStage, color PixelFormat, depth PixelFormat, samples int, payload_bytes int, max_mesh_groups int) !voidptr {
	mut err := &char(unsafe { nil })
	obj := object or { NativeMeshStage{} }
	p := C.volery_native_mesh_pipeline(obj.lib, &char(obj.entry.str), mesh.lib, &char(mesh.entry.str),
		fragment.lib, &char(fragment.entry.str), int(color), int(depth), samples, payload_bytes,
		max_mesh_groups, &err)
	if p == unsafe { nil } {
		return native_error(err, 'native mesh pipeline')
	}
	return p
}

// native_draw_mesh dispatches mesh work inside the open render pass with
// `bytes` at buffer 0 of every stage; false outside a pass or without Metal.
pub fn native_draw_mesh(pipeline voidptr, bytes []u8, groups [3]int, object_threads int, mesh_threads int) bool {
	return C.volery_native_draw_mesh(pipeline, bytes.data, bytes.len, groups[0], groups[1],
		groups[2], object_threads, mesh_threads)
}

fn C.volery_native_blas(positions &f32, vertex_count int, indices &u32, index_count int, err &&char) voidptr
fn C.volery_native_tlas(blas &voidptr, transforms &f32, user_ids &u32, masks &u8, count int, err &&char) voidptr
fn C.volery_native_dispatch_tlas(cmd voidptr, pipeline voidptr, buffers &voidptr, n int, tlas voidptr, tlas_index int, gx int, gy int, gz int, tx int, ty int, tz int)

// native_blas builds a bottom-level acceleration structure over indexed
// triangles (`positions` as x, y, z triples).
pub fn native_blas(positions []f32, indices []u32) !voidptr {
	mut err := &char(unsafe { nil })
	h := C.volery_native_blas(positions.data, positions.len / 3, indices.data, indices.len, &err)
	if h == unsafe { nil } {
		return native_error(err, 'native BLAS')
	}
	return h
}

// native_tlas builds a top-level acceleration structure; `transforms` holds
// 12 floats per instance (3x3 columns, then the translation).
pub fn native_tlas(blas []voidptr, transforms []f32, user_ids []u32, masks []u8) !voidptr {
	mut err := &char(unsafe { nil })
	h := C.volery_native_tlas(blas.data, transforms.data, user_ids.data, masks.data, blas.len,
		&err)
	if h == unsafe { nil } {
		return native_error(err, 'native TLAS')
	}
	return h
}

// native_dispatch_tlas encodes a compute dispatch with `tlas` at buffer
// index `tlas_index` (nil entries in `buffers` leave a slot unset).
pub fn native_dispatch_tlas(cmd voidptr, pipeline voidptr, buffers []voidptr, tlas voidptr, tlas_index int, groups [3]int, threads [3]int) {
	C.volery_native_dispatch_tlas(cmd, pipeline, buffers.data, buffers.len, tlas, tlas_index,
		groups[0], groups[1], groups[2], threads[0], threads[1], threads[2])
}

fn C.volery_native_dispatch_in_pass(pipeline voidptr, buffers &voidptr, nbuf int, textures &voidptr, ntex int, sampler_index int, bytes voidptr, bytes_len int, bytes_index int, tlas voidptr, tlas_index int, gx int, gy int, gz int, tx int, ty int, tz int) bool

// NativePassDispatch is one compute dispatch on sokol's open compute pass.
pub struct NativePassDispatch {
pub:
	pipeline      voidptr
	buffers       []voidptr // buffer i, nil to skip
	textures      []voidptr // texture i, nil to skip
	sampler_index int = -1 // a linear, repeating sampler there
	bytes         []u8
	bytes_index   int = -1
	tlas          voidptr // or nil
	tlas_index    int
	groups        [3]int
	threads       [3]int
}

// native_dispatch_in_pass runs `d` inside the open compute pass; false
// outside one or without Metal.
pub fn native_dispatch_in_pass(d NativePassDispatch) bool {
	return C.volery_native_dispatch_in_pass(d.pipeline, d.buffers.data, d.buffers.len,
		d.textures.data, d.textures.len, d.sampler_index, d.bytes.data, d.bytes.len, d.bytes_index,
		d.tlas, d.tlas_index, d.groups[0], d.groups[1], d.groups[2], d.threads[0], d.threads[1],
		d.threads[2])
}
