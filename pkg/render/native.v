module render

import volery.internal.sokol_gfx as sg
import volery.pkg.shader.compile

// Native-API escape hatch (Phase 14 T14a; Bevy reaches the backend through
// wgpu's `as_hal`). Features sokol has no API for (GPU timestamps, ray
// queries, mesh shaders, 64-bit atomics) are reached here through sokol's
// native getters, without patching sokol (D14). Only Metal has an
// implementation; elsewhere `native_supports` is false for everything and
// the rest reports errors.
//
// Ordering on Metal: sokol enqueues the frame's command buffer at the
// frame's first pass. `native_submit` before that runs before the frame;
// after it, it runs after the whole frame. Inside a sokol pass, use
// `native_render_encoder` / `native_compute_encoder` and then call
// `native_reset_state`.

// NativeFeature is a native feature behind the hatch.
pub enum NativeFeature {
	timestamps       = 1 // GPU timestamps at encoder boundaries
	ray_query        = 2 // acceleration structures and ray queries
	mesh_shader      = 4 // task (object) and mesh shaders
	atomic64         = 8 // 64-bit atomic min/max on buffers
	argument_buffers = 16 // bindless resource tables (Metal tier 2)
}

// native_supports reports whether the device has `f` (false before the
// device is set up and on backends without the hatch).
pub fn native_supports(f NativeFeature) bool {
	return sg.native_features() & int(f) != 0
}

// native_supported lists the features `native_supports` reports.
pub fn native_supported() []NativeFeature {
	mut out := []NativeFeature{}
	for f in [NativeFeature.timestamps, .ray_query, .mesh_shader, .atomic64, .argument_buffers] {
		if native_supports(f) {
			out << f
		}
	}
	return out
}

// NativeCommandsFn records native commands on `cmd` (an id<MTLCommandBuffer>).
pub type NativeCommandsFn = fn (cmd voidptr, user voidptr)

// native_submit records `f` on a new command buffer on the device's queue
// and commits it (see the ordering note above); with `wait` it blocks
// until the GPU has finished it.
pub fn native_submit(f NativeCommandsFn, user voidptr, wait bool) ! {
	if !sg.native_submit(f, user, wait) {
		return error('render: native command buffer failed (or no native backend)')
	}
}

// native_render_encoder is sokol's open render encoder (id<MTLRenderCommandEncoder>),
// nil outside a render pass or without Metal.
pub fn native_render_encoder() voidptr {
	return sg.native_render_encoder()
}

// native_compute_encoder is sokol's open compute encoder, nil outside a
// compute pass or without Metal.
pub fn native_compute_encoder() voidptr {
	return sg.native_compute_encoder()
}

// native_reset_state tells sokol its cached pipeline and bindings are
// stale; call it after native calls on a sokol encoder.
pub fn native_reset_state() {
	sg.native_reset_state()
}

// native_handle is the buffer's native object (id<MTLBuffer>) for this
// frame, nil without the hatch.
pub fn (b &GpuBuffer) native_handle() voidptr {
	return sg.native_buffer(b.handle)
}

// native_handle is the texture's native object (id<MTLTexture>) for this
// frame, nil without the hatch.
pub fn (t &Texture) native_handle() voidptr {
	return sg.native_image(t.image)
}

// NativeLibrary is a compiled native shader stage (id<MTLLibrary>).
pub struct NativeLibrary {
pub:
	handle voidptr
	entry  string
}

// NativeLibrary.compile compiles one GLSL stage (`#version 460`, Vulkan
// rules) for the hatch: GLSL → SPIR-V 1.4 → MSL 3.1 → library.
pub fn NativeLibrary.compile(source string, stage compile.NativeStage, name string) !NativeLibrary {
	s := compile.native_msl(source, stage, name)!
	h := sg.native_library(s.msl) or { return error('${name}: ${err.msg()}') }
	return NativeLibrary{
		handle: h
		entry:  s.entry
	}
}

// release frees the library.
pub fn (l &NativeLibrary) release() {
	sg.native_release(l.handle)
}

// NativeComputePipeline is a compute pipeline outside sokol
// (id<MTLComputePipelineState>).
pub struct NativeComputePipeline {
pub:
	handle voidptr
}

// NativeComputePipeline.new makes a pipeline from the library's entry point.
pub fn NativeComputePipeline.new(lib &NativeLibrary) !NativeComputePipeline {
	return NativeComputePipeline{
		handle: sg.native_compute_pipeline(lib.handle, lib.entry)!
	}
}

// release frees the pipeline.
pub fn (p &NativeComputePipeline) release() {
	sg.native_release(p.handle)
}

// NativeBuffer is a CPU-visible buffer outside sokol (id<MTLBuffer>,
// shared storage), for data the hatch's own pipelines read and write.
pub struct NativeBuffer {
pub:
	handle voidptr
	size   int
}

// NativeBuffer.new makes a buffer of `size` zeroed bytes, or a copy of
// `data` when it is not empty.
pub fn NativeBuffer.new(size int, data []u8) !NativeBuffer {
	n := if data.len > 0 { data.len } else { size }
	h := sg.native_new_buffer(n, data)
	if h == unsafe { nil } {
		return error('render: native buffer of ${n} bytes failed (or no native backend)')
	}
	return NativeBuffer{
		handle: h
		size:   n
	}
}

// bytes copies the buffer's contents out; read it after the GPU work that
// wrote it has finished.
pub fn (b &NativeBuffer) bytes() []u8 {
	mut out := []u8{len: b.size}
	unsafe { vmemcpy(out.data, sg.native_buffer_contents(b.handle), b.size) }
	return out
}

// release frees the buffer.
pub fn (b &NativeBuffer) release() {
	sg.native_release(b.handle)
}

// native_dispatch records one compute dispatch on `cmd` (from
// `native_submit`), `buffers[i]` at buffer index i (GLSL `binding = i`).
pub fn native_dispatch(cmd voidptr, p &NativeComputePipeline, buffers []voidptr, groups [3]int, threads [3]int) {
	sg.native_dispatch(cmd, p.handle, buffers, groups, threads)
}

// native_copy_buffer records a copy of `size` bytes between native buffers.
pub fn native_copy_buffer(cmd voidptr, src voidptr, dst voidptr, size int) {
	sg.native_copy_buffer(cmd, src, dst, size)
}

// NativeMeshPipelineDescriptor describes a mesh-shader pipeline (Bevy's
// `MeshPipelineDescriptor`: optional task stage, mesh stage, fragment
// stage). Formats and sample count must match the pass it draws in (a
// view's `format`). Depth testing is reverse-Z greater-equal with writes,
// culling back faces (counter-clockwise front), as Bevy's defaults.
pub struct NativeMeshPipelineDescriptor {
pub:
	task     ?&NativeLibrary
	mesh     &NativeLibrary
	fragment &NativeLibrary
	color    TextureFormat
	depth    ?TextureFormat
	samples  int = 1
	// payload_bytes is the task payload's size; max_mesh_groups caps the
	// mesh workgroups one task workgroup may launch (Metal allows 1024).
	payload_bytes   int = 256
	max_mesh_groups int = 1024
}

// NativeMeshPipeline is a mesh-shader render pipeline outside sokol.
pub struct NativeMeshPipeline {
pub:
	handle voidptr
}

// NativeMeshPipeline.new builds the pipeline; it needs `.mesh_shader`.
pub fn NativeMeshPipeline.new(d NativeMeshPipelineDescriptor) !NativeMeshPipeline {
	if !native_supports(.mesh_shader) {
		return error('render: this device has no mesh shaders (native feature `mesh_shader`)')
	}
	task := if t := d.task {
		?sg.NativeMeshStage(sg.NativeMeshStage{
			lib:   t.handle
			entry: t.entry
		})
	} else {
		?sg.NativeMeshStage(none)
	}
	depth := if f := d.depth { f.pixel_format() } else { sg.PixelFormat.none }
	h := sg.native_mesh_pipeline(task, sg.NativeMeshStage{d.mesh.handle, d.mesh.entry},
		sg.NativeMeshStage{d.fragment.handle, d.fragment.entry}, d.color.pixel_format(), depth,
		d.samples, d.payload_bytes, d.max_mesh_groups)!
	return NativeMeshPipeline{
		handle: h
	}
}

// release frees the pipeline.
pub fn (p &NativeMeshPipeline) release() {
	sg.native_release(p.handle)
}

// native_draw_mesh_tasks dispatches `groups` task workgroups (mesh
// workgroups without a task stage) inside the open render pass (a view
// draw hook), with `uniforms` at binding 0 of every stage (Bevy's
// `draw_mesh_tasks`). Returns false outside a pass or without Metal.
pub fn native_draw_mesh_tasks(p &NativeMeshPipeline, uniforms []u8, groups [3]int, task_threads int, mesh_threads int) bool {
	return sg.native_draw_mesh(p.handle, uniforms, groups, task_threads, mesh_threads)
}

// write copies `data` into the buffer at byte `offset` (CPU-visible
// storage; the GPU sees it in work submitted afterwards).
pub fn (b &NativeBuffer) write(data []u8, offset int) ! {
	if offset < 0 || offset + data.len > b.size {
		return error('render: native buffer write of ${data.len} bytes at ${offset} overruns ${b.size}')
	}
	unsafe { vmemcpy(&u8(sg.native_buffer_contents(b.handle)) + offset, data.data, data.len) }
}
