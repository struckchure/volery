module render

import volery.internal.sokol_gfx as sg

// CPU batching (Bevy's `batching/no_gpu_preprocessing.rs`) and the
// per-instance buffer it fills (Bevy's `GpuArrayBuffer`). Per-instance
// data takes one of two paths, picked from the backend:
// - storage: a read-only storage buffer indexed by `instance_index`,
//   drawn with a base instance (Metal, D3D11, GL 4.3);
// - uniform batch: arrays of `batch_size` elements in a uniform block,
//   one block per batch, for backends without storage buffers (macOS GL
//   4.1, GLES3; Bevy's WebGL2 fallback).
// Both paths draw from instance 0 and pass the draw's first instance in
// the first 16 bytes of the uniform block (`ivec4 first_instance`, see
// shaders/pbr/render/mesh_bindings.glsl): sokol rejects a base instance
// for pipelines without per-instance vertex buffers
// (VALIDATE_DRAW_EX_BASEINSTANCE_VS_INSTANCED), and GL's gl_InstanceID and
// D3D11's SV_InstanceID leave it out anyway. On the storage path the block
// is only that header; on the uniform path the batch's elements follow it.

// uniform_batch_bytes caps a uniform batch, Bevy's WebGL2 limit: GL
// uploads uniform blocks as plain uniforms, and 4 KiB fits every GL
// implementation's minimum.
pub const uniform_batch_bytes = 4096

// InstancePath is how instances find their data.
pub enum InstancePath {
	storage
	uniform_batch
}

// instance_path returns the path the backend supports.
pub fn instance_path() InstancePath {
	f := sg.query_features()
	return if storage_buffers_supported() && f.draw_base_instance {
		.storage
	} else {
		.uniform_batch
	}
}

// uniform_batch_size returns the elements per uniform batch for
// `element_size`-byte elements (std140 array stride), when the shaders do
// not fix it; shaders declare their batch arrays with the buffer's
// `batch_size` (Bevy's `PER_OBJECT_BUFFER_BATCH_SIZE`).
pub fn uniform_batch_size(element_size int) int {
	return uniform_batch_bytes / element_size
}

// first_instance_header is the size of the block's `first_instance`.
pub const first_instance_header = 16

// GpuArrayBufferIndex is where an element went: its index (in the batch
// on the uniform-batch path) and its batch (`no_extra_index` on the
// storage path; Bevy's dynamic offset).
pub struct GpuArrayBufferIndex {
pub:
	index          u32
	dynamic_offset u32 = 0xffff_ffff
}

// GpuArrayBuffer is an array of per-instance elements for shaders (Bevy's
// `GpuArrayBuffer`). It is refilled every frame: `clear`, `push`, then
// `write` once (sokol allows one write per buffer per frame).
@[heap]
pub struct GpuArrayBuffer {
pub:
	element_size int
	path         InstancePath
	batch_size   int // elements per uniform batch; 0 on the storage path
	label        string
pub mut:
	// uniform_slot is the uniform block holding the first instance (and
	// the batch, on the uniform path); view_slot the storage buffer's view
	// on the storage path. The binding-slot map (T10, shader/slots.v)
	// fixes both for the mesh bindings.
	uniform_slot int = 2
	view_slot    int = 16
	// gpu_built marks a storage-path frame whose elements a compute shader
	// writes (Bevy's GPU preprocessing): `push` only counts, `write` uploads
	// nothing and `bind` binds `gpu_output`.
	gpu_built  bool
	gpu_output sg.View
mut:
	// data holds the elements; on the uniform path each batch is a whole
	// block, header first.
	data  []u8
	count int
	gpu   ?GpuBuffer
	view  sg.View
	// header is the storage path's per-draw block.
	header [4]i32
}

// GpuArrayBuffer.new makes a buffer of `element_size`-byte elements on the
// backend's instance path.
pub fn GpuArrayBuffer.new(element_size int, label string) &GpuArrayBuffer {
	return GpuArrayBuffer.with_path(element_size, instance_path(), label)
}

// GpuArrayBuffer.with_path makes a buffer on a given path (tests, or a
// backend override).
pub fn GpuArrayBuffer.with_path(element_size int, path InstancePath, label string) &GpuArrayBuffer {
	return GpuArrayBuffer.with_batch_size(element_size, path, uniform_batch_size(element_size),
		label)
}

// GpuArrayBuffer.with_batch_size makes a buffer whose uniform batches hold
// `batch_size` elements, the length the shaders declare (the mesh
// bindings' `PER_OBJECT_BUFFER_BATCH_SIZE`); ignored on the storage path.
pub fn GpuArrayBuffer.with_batch_size(element_size int, path InstancePath, batch_size int, label string) &GpuArrayBuffer {
	assert element_size > 0 && batch_size > 0
	return &GpuArrayBuffer{
		element_size: element_size
		path:         path
		batch_size:   if path == .uniform_batch { batch_size } else { 0 }
		label:        label
	}
}

// block_size is the size of one uniform batch block, header included.
@[inline]
fn (b &GpuArrayBuffer) block_size() int {
	return first_instance_header + b.batch_size * b.element_size
}

// clear empties the buffer for a new frame, keeping its memory.
pub fn (mut b GpuArrayBuffer) clear() {
	b.data.clear()
	b.count = 0
}

// len returns the number of elements.
pub fn (b &GpuArrayBuffer) len() int {
	return b.count
}

// push appends `element_size` bytes from `data`.
pub fn (mut b GpuArrayBuffer) push(data voidptr) GpuArrayBufferIndex {
	n := b.count
	b.count++
	if b.path == .storage {
		if b.gpu_built {
			return GpuArrayBufferIndex{
				index: u32(n)
			}
		}
		off := b.data.len
		unsafe { b.data.grow_len(b.element_size) }
		unsafe { vmemcpy(&u8(b.data.data) + off, data, b.element_size) }
		return GpuArrayBufferIndex{
			index: u32(n)
		}
	}
	batch := n / b.batch_size
	i := n % b.batch_size
	block := b.block_size()
	if i == 0 {
		// A new batch: the whole block, zeroed, so it can be applied as is.
		old := b.data.len
		unsafe { b.data.grow_len(block) }
		unsafe { vmemset(&u8(b.data.data) + old, 0, block) }
	}
	off := batch * block + first_instance_header + i * b.element_size
	unsafe { vmemcpy(&u8(b.data.data) + off, data, b.element_size) }
	return GpuArrayBufferIndex{
		index:          u32(i)
		dynamic_offset: u32(batch)
	}
}

// push_value appends a plain-value element.
pub fn (mut b GpuArrayBuffer) push_value[T](v &T) GpuArrayBufferIndex {
	assert int(sizeof(T)) == b.element_size
	return b.push(voidptr(v))
}

// element returns the bytes of an element.
pub fn (b &GpuArrayBuffer) element(i GpuArrayBufferIndex) []u8 {
	off := if b.path == .storage {
		int(i.index) * b.element_size
	} else {
		int(i.dynamic_offset) * b.block_size() + first_instance_header + int(i.index) * b.element_size
	}
	return b.data[off..off + b.element_size]
}

// batch_count returns the number of uniform batches.
pub fn (b &GpuArrayBuffer) batch_count() int {
	return if b.path == .uniform_batch { (b.count + b.batch_size - 1) / b.batch_size } else { 0 }
}

// write uploads this frame's elements (storage path; uniform batches are
// applied per draw). The buffer grows by recreation.
pub fn (mut b GpuArrayBuffer) write() ! {
	if b.path != .storage || b.gpu_built || b.data.len == 0 {
		return
	}
	mut buf := b.gpu or { GpuBuffer{} }
	if buf.size < b.data.len {
		if buf.size > 0 {
			sg.destroy_view(b.view)
			buf.destroy()
		}
		mut size := if buf.size > 0 { buf.size } else { 256 }
		for size < b.data.len {
			size *= 2
		}
		buf = create_transient_buffer(.storage, size, b.label)!
		b.view = sg.make_view(&sg.ViewDesc{
			storage_buffer: C.sg_buffer_view_desc{
				buffer: buf.handle
			}
		})
		b.gpu = buf
	}
	buf.write(b.data, 0)!
}

// storage_view returns the storage buffer's view (storage path, after
// `write`), for the mesh bind group.
pub fn (b &GpuArrayBuffer) storage_view() sg.View {
	return b.view
}

// bind sets the instance data of a draw whose instances start at element
// `first` of batch `batch` (`no_extra_index` on the storage path): the
// uniform block with the first instance (and the batch on the uniform
// path), and the storage view. Draws then start at instance 0. Custom
// draw functions call it before drawing with their own instance count
// (Bevy's `SetMeshBindGroup`).
pub fn (mut b GpuArrayBuffer) bind(mut pass TrackedRenderPass, first u32, batch u32) {
	if b.path == .storage {
		b.header = [i32(first), 0, 0, 0]!
		pass.set_uniforms(b.uniform_slot, unsafe { (&u8(&b.header[0])).vbytes(first_instance_header) })
		pass.set_view(b.view_slot, if b.gpu_built { b.gpu_output } else { b.view })
		return
	}
	bi := if batch == no_extra_index { 0 } else { int(batch) }
	block := b.block_size()
	if (bi + 1) * block > b.data.len {
		return
	}
	// The header lives in the batch's block; it is applied (copied) at the
	// next draw, so rewriting it for the next draw is safe.
	p := unsafe { &u8(b.data.data) + bi * block }
	unsafe {
		*(&i32(p)) = i32(first)
	}
	pass.set_uniforms(b.uniform_slot, unsafe { p.vbytes(block) })
}

// draw binds the item's instance data and draws its instances:
// `num_elements` elements from `base_element` (Bevy's `DrawMesh` instance
// handling), from instance 0 with the first instance in the uniform
// block.
pub fn (mut b GpuArrayBuffer) draw(mut pass TrackedRenderPass, item &PhaseItem, base_element int, num_elements int) {
	n := int(item.batch_len())
	if n == 0 {
		return
	}
	b.bind(mut pass, item.batch_start, item.extra_index)
	pass.draw(base_element, num_elements, n)
}

// destroy frees the GPU buffer.
pub fn (mut b GpuArrayBuffer) destroy() {
	if buf := b.gpu {
		sg.destroy_view(b.view)
		buf.destroy()
	}
	b.gpu = none
}

// batch_and_prepare_binned_render_phase pushes the instance data of every
// binned entity and records the phase's draws (Bevy's CPU
// `batch_and_prepare_binned_render_phase`): one draw per batchable bin
// (split where a uniform batch ends), one per unbatchable entity, and one
// per non-mesh entity. `src` has
// `write_binned_batch_data(main_entity ecs.Entity, input_index u32, mut out []u8) bool`,
// which fills one element or returns false to leave the entity out. Call
// `phase.sort()` first.
pub fn batch_and_prepare_binned_render_phase[S](mut phase BinnedRenderPhase, mut buf GpuArrayBuffer, src &S) {
	phase.prepare_for_new_frame()
	mut scratch := []u8{len: buf.element_size}
	for bi in phase.order[int(BinnedRenderPhaseType.batchable_mesh)] {
		bin := &phase.bins[int(bi)]
		mut open := false
		for j, me in bin.main_entities {
			if !src.write_binned_batch_data(me, bin.input_indices[j], mut scratch) {
				continue
			}
			idx := buf.push(scratch.data)
			if open {
				last := phase.batches.len - 1
				lb := phase.batches[last]
				if lb.instance_end == idx.index && lb.extra_index == idx.dynamic_offset {
					phase.batches[last] = BinnedBatch{
						...lb
						instance_end: idx.index + 1
					}
					continue
				}
			}
			phase.batches << BinnedBatch{
				bin:            bi
				entity:         bin.entities[j]
				main_entity:    me
				instance_start: idx.index
				instance_end:   idx.index + 1
				extra_index:    idx.dynamic_offset
			}
			open = true
		}
	}
	for bi in phase.order[int(BinnedRenderPhaseType.unbatchable_mesh)] {
		bin := &phase.bins[int(bi)]
		for j, me in bin.main_entities {
			if !src.write_binned_batch_data(me, bin.input_indices[j], mut scratch) {
				continue
			}
			idx := buf.push(scratch.data)
			phase.batches << BinnedBatch{
				bin:            bi
				entity:         bin.entities[j]
				main_entity:    me
				instance_start: idx.index
				instance_end:   idx.index + 1
				extra_index:    idx.dynamic_offset
			}
		}
	}
	for bi in phase.order[int(BinnedRenderPhaseType.non_mesh)] {
		bin := &phase.bins[int(bi)]
		for j, me in bin.main_entities {
			phase.batches << BinnedBatch{
				bin:            bi
				entity:         bin.entities[j]
				main_entity:    me
				instance_start: 0
				instance_end:   1
			}
		}
	}
}

// batch_and_prepare_sorted_render_phase pushes each sorted item's instance
// data and merges neighbours with the same pipeline, draw function, batch
// and compare data into one draw (Bevy's CPU
// `batch_and_prepare_sorted_render_phase`). `src` has
// `write_sorted_batch_data(item &PhaseItem, mut out []u8) ?u64`, which
// fills one element and returns the compare data (`no_batching` never
// merges), or none to leave the item as it is. Call `phase.sort()` first.
pub fn batch_and_prepare_sorted_render_phase[S](mut phase SortedRenderPhase, mut buf GpuArrayBuffer, src &S) {
	mut scratch := []u8{len: buf.element_size}
	mut prev := -1 // item index of the open batch
	mut prev_cmp := no_batching
	for oi in phase.order {
		mut item := &phase.items[int(oi)]
		cmp := src.write_sorted_batch_data(item, mut scratch) or {
			prev = -1
			continue
		}
		idx := buf.push(scratch.data)
		item.batch_start = idx.index
		item.batch_end = idx.index + 1
		item.extra_index = idx.dynamic_offset
		if prev >= 0 && cmp != no_batching && cmp == prev_cmp {
			mut p := &phase.items[prev]
			if p.pipeline == item.pipeline && p.draw_fn == item.draw_fn
				&& p.extra_index == item.extra_index && p.batch_end == idx.index {
				p.batch_end = idx.index + 1
				continue
			}
		}
		prev = int(oi)
		prev_cmp = cmp
	}
}

// no_batching is compare data that never merges with a neighbour.
pub const no_batching = u64(0xffff_ffff_ffff_ffff)

// write_batched_instance_buffer uploads the buffer once per frame (Bevy's
// `write_batched_instance_buffer`, in `WritePhaseBuffers`).
pub fn write_batched_instance_buffer(mut buf GpuArrayBuffer) ! {
	buf.write()!
}
