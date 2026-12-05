module render

import volery.pkg.mesh
import volery.internal.sokol_gfx as sg

// data_texture_width is the width in texels of the data textures that
// stand in for storage buffers on GL 4.1. Shaders read the width with
// `textureSize`.
pub const data_texture_width = 1024

// StorageData is a storage buffer rewritten each frame it is used, with
// its view (Bevy's `RawBufferVec` of storage usage): skin joint matrices
// and morph weights. It grows by recreation, as `GpuArrayBuffer` does.
// Without storage buffers (GL 4.1, Bevy's WebGL2 limits) the same bytes go
// into an `Rgba32Float` data texture, `data_texture_width` texels wide and
// read with `texelFetch`, in the same view slot. Bevy's WebGL2 fallback is
// a uniform buffer for joints and a texture for morph targets, but sokol's
// GL uniform blocks are plain uniforms, and the 64-mesh batch already takes
// 705 of GL 4.1's 1024 vertex uniform vectors.
pub struct StorageData {
pub:
	label string
mut:
	gpu     ?GpuBuffer
	texture ?Texture
	view    sg.View
}

// StorageData.new names the buffer.
pub fn StorageData.new(label string) &StorageData {
	return &StorageData{
		label: label
	}
}

// write uploads `data` (at most once per frame); an empty slice keeps the
// buffer. Without storage buffers it writes the data texture.
pub fn (mut s StorageData) write(data []u8) ! {
	if data.len == 0 {
		return
	}
	if !storage_buffers_supported() {
		s.write_texture(data)!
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

// data_texture_rows is how many rows of `data_texture_width` Rgba32Float
// texels hold `bytes` bytes (at least one).
pub fn data_texture_rows(bytes int) int {
	row := data_texture_width * 16
	return if bytes <= 0 { 1 } else { (bytes + row - 1) / row }
}

// data_texture_bytes pads `data` to whole rows of the data texture.
fn data_texture_bytes(data []u8) []u8 {
	size := data_texture_rows(data.len) * data_texture_width * 16
	if data.len == size {
		return data
	}
	mut out := []u8{len: size}
	unsafe { vmemcpy(out.data, data.data, data.len) }
	return out
}

fn (mut s StorageData) write_texture(data []u8) ! {
	rows := data_texture_rows(data.len)
	mut current := 0
	if t := s.texture {
		current = t.descriptor.height
	}
	if current < rows {
		mut height := if current > 0 { current } else { 1 }
		for height < rows {
			height *= 2
		}
		if t := s.texture {
			t.destroy()
			s.texture = none
		}
		s.texture = create_texture(TextureDescriptor{
			label:  s.label
			width:  data_texture_width
			height: height
			format: .rgba32_float
			usage:  TextureUsages{
				transient: true
			}
		}, [])!
	}
	tex := s.texture or { return }
	s.view = tex.view
	bytes := data_texture_bytes(data)
	sg.write_image_transient(&sg.WriteImageDesc{
		src:  C.sg_write_image_source{
			data:          sg.array_range(bytes)
			bytes_per_row: data_texture_width * 16
		}
		dst:  C.sg_image_location{
			image: tex.image
		}
		size: C.sg_image_extent{
			width:      data_texture_width
			height:     rows
			num_slices: 1
		}
	})
}

// view returns the storage view, or the data texture's view without
// storage buffers (zero before the first write).
pub fn (s &StorageData) view() sg.View {
	return s.view
}

// destroy frees the buffer.
pub fn (mut s StorageData) destroy() {
	if buf := s.gpu {
		sg.destroy_view(s.view)
		buf.destroy()
	}
	if t := s.texture {
		t.destroy()
	}
	s.gpu = none
	s.texture = none
	s.view = sg.View{}
}

fn storage_view(buf GpuBuffer) sg.View {
	return sg.make_view(&sg.ViewDesc{
		storage_buffer: C.sg_buffer_view_desc{
			buffer: buf.handle
		}
	})
}

// GpuMorphTargets are a mesh's morph target displacements (Bevy 0.20's
// storage path: `MorphAttributes` target by target, vertex by vertex) in a
// storage buffer, or without storage buffers in an `Rgba32Float` data
// texture of the same bytes, three texels per displacement (Bevy's morph
// texture on WebGL2, here a 2D texture read by index).
pub struct GpuMorphTargets {
pub:
	buffer       ?GpuBuffer
	texture      ?Texture
	view         sg.View
	target_count int
}

// has_gpu_morph_targets reports whether a mesh's morph targets are
// uploaded: whether it has some.
pub fn has_gpu_morph_targets(m &mesh.Mesh) bool {
	return m.has_morph_targets()
}

// prepare_morph_targets uploads a mesh's morph targets.
pub fn prepare_morph_targets(m &mesh.Mesh) !GpuMorphTargets {
	size := m.morph_targets.len * int(sizeof(mesh.MorphAttributes))
	data := unsafe { (&u8(m.morph_targets.data)).vbytes(size) }
	if !storage_buffers_supported() {
		bytes := data_texture_bytes(data)
		tex := create_texture(TextureDescriptor{
			label:  'mesh_morph_targets'
			width:  data_texture_width
			height: data_texture_rows(bytes.len)
			format: .rgba32_float
		}, bytes)!
		return GpuMorphTargets{
			texture:      tex
			view:         tex.view
			target_count: m.morph_target_count()
		}
	}
	buf := create_buffer_with_data(.storage, data, 'mesh_morph_targets')!
	return GpuMorphTargets{
		buffer:       buf
		view:         storage_view(buf)
		target_count: m.morph_target_count()
	}
}

// destroy frees the buffer and its view, or the texture.
pub fn (g &GpuMorphTargets) destroy() {
	if buf := g.buffer {
		sg.destroy_view(g.view)
		buf.destroy()
	}
	if t := g.texture {
		t.destroy()
	}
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
