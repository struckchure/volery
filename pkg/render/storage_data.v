module render

import volery.pkg.mesh
import volery.internal.sokol_gfx as sg

// StorageData is a storage buffer rewritten each frame it is used, with
// its view (Bevy's `RawBufferVec` of storage usage): skin joint matrices
// and morph weights. It grows by recreation, as `GpuArrayBuffer` does.
pub struct StorageData {
pub:
	label string
mut:
	gpu  ?GpuBuffer
	view sg.View
}

// StorageData.new names the buffer.
pub fn StorageData.new(label string) &StorageData {
	return &StorageData{
		label: label
	}
}

// write uploads `data` (at most once per frame); an empty slice keeps the
// buffer. Without storage buffers it does nothing.
pub fn (mut s StorageData) write(data []u8) ! {
	if data.len == 0 || !storage_buffers_supported() {
		return
	}
	mut buf := s.gpu or { GpuBuffer{} }
	if buf.size < data.len {
		if buf.size > 0 {
			sg.destroy_view(s.view)
			buf.destroy()
		}
		mut size := if buf.size > 0 { buf.size } else { 256 }
		for size < data.len {
			size *= 2
		}
		buf = create_transient_buffer(.storage, size, s.label)!
		s.view = storage_view(buf)
		s.gpu = buf
	}
	buf.write(data, 0)!
}

// view returns the storage view (zero before the first write).
pub fn (s &StorageData) view() sg.View {
	return s.view
}

// destroy frees the buffer.
pub fn (mut s StorageData) destroy() {
	if buf := s.gpu {
		sg.destroy_view(s.view)
		buf.destroy()
	}
	s.gpu = none
}

fn storage_view(buf GpuBuffer) sg.View {
	return sg.make_view(&sg.ViewDesc{
		storage_buffer: C.sg_buffer_view_desc{
			buffer: buf.handle
		}
	})
}

// GpuMorphTargets are a mesh's morph target displacements in a storage
// buffer (Bevy 0.20's storage path: `MorphAttributes` target by target,
// vertex by vertex).
pub struct GpuMorphTargets {
pub:
	buffer       GpuBuffer
	view         sg.View
	target_count int
}

// has_gpu_morph_targets reports whether a mesh's morph targets are
// uploaded: it has some and the backend has storage buffers.
pub fn has_gpu_morph_targets(m &mesh.Mesh) bool {
	return m.has_morph_targets() && storage_buffers_supported()
}

// prepare_morph_targets uploads a mesh's morph targets.
pub fn prepare_morph_targets(m &mesh.Mesh) !GpuMorphTargets {
	size := m.morph_targets.len * int(sizeof(mesh.MorphAttributes))
	data := unsafe { (&u8(m.morph_targets.data)).vbytes(size) }
	buf := create_buffer_with_data(.storage, data, 'mesh_morph_targets')!
	return GpuMorphTargets{
		buffer:       buf
		view:         storage_view(buf)
		target_count: m.morph_target_count()
	}
}

fn destroy_storage_view(v sg.View) {
	sg.destroy_view(v)
}

// StorageBuffer is a storage buffer that compute shaders read and write,
// created with its initial contents, and its view (Bevy's `StorageBuffer`
// written once): auto exposure's histogram and per-view state.
pub struct StorageBuffer {
pub:
	buffer GpuBuffer
	view   sg.View
}

// create_storage_buffer creates a GPU-writable storage buffer holding
// `data`. It fails without storage buffers.
pub fn create_storage_buffer(data []u8, label string) !StorageBuffer {
	buf := create_buffer_with_data(.storage, data, label)!
	view := storage_view(buf)
	if sg.query_view_state(view) != .valid {
		buf.destroy()
		return error('render: storage view of `${label}` failed')
	}
	return StorageBuffer{
		buffer: buf
		view:   view
	}
}

// destroy frees the view and the buffer.
pub fn (s &StorageBuffer) destroy() {
	sg.destroy_view(s.view)
	s.buffer.destroy()
}
