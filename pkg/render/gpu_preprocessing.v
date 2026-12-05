module render

import volery.internal.sokol_gfx as sg

// GPU preprocessing (Bevy's `batching/gpu_preprocessing.rs`) within D14:
// sokol has no indirect draws, so the CPU keeps culling, binning and
// batching, and a compute shader only builds the per-instance data the CPU
// batches point at (Bevy's `GpuPreprocessingMode::PreprocessingOnly`).

// GpuPreprocessingMode is how much GPU preprocessing a backend does (Bevy's
// `GpuPreprocessingMode` without `Culling`, which needs indirect draws).
pub enum GpuPreprocessingMode {
	// none builds per-instance data on the CPU (no compute: GL 4.1, GLES3).
	none
	// preprocessing_only builds it with compute; the CPU culls and draws.
	preprocessing_only
}

// gpu_preprocessing_mode returns the mode the backend supports (Bevy's
// `GpuPreprocessingSupport`): preprocessing on backends with compute and
// the storage instance path. Bevy also turns it off on its GL backend;
// Volery keeps it on GL 4.3, whose compute sokol supports like the others.
pub fn gpu_preprocessing_mode() GpuPreprocessingMode {
	if storage_buffers_supported() && instance_path() == .storage {
		return .preprocessing_only
	}
	return .none
}

// PreprocessWorkItem is one invocation of the preprocessing shader: one
// mesh instance in a view (Bevy's `PreprocessWorkItem`, direct mode).
pub struct PreprocessWorkItem {
pub:
	// input_index is the instance's input in the current input buffer.
	input_index u32
	// output_index is the element of the instance buffer it fills.
	output_index u32
}

// create_compute_storage_buffer creates a storage buffer of `size` bytes
// that compute shaders fill (sokol allows immutable storage buffers without
// initial data for this). It fails without storage buffers.
pub fn create_compute_storage_buffer(size int, label string) !StorageBuffer {
	check_kind(.storage, label)!
	desc := sg.BufferDesc{
		size:  uint(size)
		usage: buffer_usage(.storage, .immutable)
		label: &char(label.str)
	}
	h := sg.make_buffer(&desc)
	if sg.query_buffer_state(h) != .valid {
		return error('render: creating buffer `${label}` failed')
	}
	buf := GpuBuffer{
		handle: h
		size:   size
		kind:   .storage
		update: .immutable
	}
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
