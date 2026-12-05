module pbr

import hash.fnv1a
import volery.pkg.ecs
import volery.pkg.render

// GPU mesh preprocessing (Bevy's `gpu_preprocess.rs` in
// `GpuPreprocessingMode::PreprocessingOnly`, T11ai). On backends with
// compute, the CPU still bins, batches and culls, but writes one small
// `MeshInputUniform` per entity and a work item per instance slot instead
// of a full `MeshUniform`; `pbr::render::mesh_preprocess` then builds the
// mesh array the draws read (inverse transpose included) in one dispatch
// before the views draw. Without compute (GL 4.1) the CPU path is
// unchanged.

// MeshInputUniform is one mesh entity's per-frame input (Bevy's
// `MeshInputUniform`): 112 bytes, the shader's `MeshInput`.
pub struct MeshInputUniform {
pub mut:
	// world_from_local is the affine transform transposed to three rows.
	world_from_local     [12]f32
	lightmap_uv_rect     [2]u32
	flags                u32
	previous_input_index u32 = 0xffff_ffff
	first_vertex_index   u32
	first_index_index    u32
	index_count          u32
	current_skin_index   u32 = 0xffff_ffff
	// material_and_lightmap_bind_group_slot: low 16 bits the material
	// slot, high 16 bits the lightmap's.
	material_and_lightmap_bind_group_slot u32
	timestamp                             u32
	tag                                   u32
	morph_descriptor_index                u32 = 0xffff_ffff
	metadata_index                        u32
	// visibility_range takes Bevy's first two padding words, as in
	// `MeshUniform`.
	visibility_range [2]u32
	pad              u32
}

// mesh_input_uniform_size is the byte size the shader expects.
pub const mesh_input_uniform_size = 112

// mesh_preprocess_workgroup_size is Bevy's `WORKGROUP_SIZE`.
const mesh_preprocess_workgroup_size = 64

// mesh_preprocess views: Bevy's bindings 3 (current input), 5 (work
// items) and 6 (output); the work-item count is in uniform block 0.
const mesh_preprocess_input_view = 3
const mesh_preprocess_work_items_view = 5
const mesh_preprocess_output_view = 6

// MeshInputUniform.from_instance builds an instance's input (Bevy's
// `RenderMeshInstanceGpuBuilder::prepare`), with the flags the CPU path's
// `MeshUniform` gets.
pub fn MeshInputUniform.from_instance(inst &RenderMeshInstance) MeshInputUniform {
	mut flags := if inst.receives_shadows { mesh_flags_shadow_receiver_bit } else { u32(0) }
	if inst.transmitted_shadow_receiver {
		flags |= mesh_flags_transmitted_shadow_receiver_bit
	}
	if inst.transform.matrix3.determinant() > 0 {
		flags |= mesh_flags_sign_determinant_model_3x3_bit
	}
	mut input := MeshInputUniform{
		world_from_local:                      affine_rows(inst.transform)
		flags:                                 flags
		current_skin_index:                    inst.skin_index
		material_and_lightmap_bind_group_slot: inst.material_slot
		morph_descriptor_index:                inst.morph_index
		tag:                                   inst.tag
	}
	if r := inst.visibility_range {
		if r.use_aabb {
			input.flags |= mesh_flags_aabb_based_visibility_range_bit
		}
		input.visibility_range = pack_visibility_range(r)
	}
	return input
}

// MeshPreprocessState holds a frame's inputs and work items and the buffers
// the preprocessing dispatch reads and writes (Bevy's
// `BatchedInstanceBuffers` and `PreprocessWorkItemBuffers`, direct mode).
@[heap]
struct MeshPreprocessState {
mut:
	inputs []MeshInputUniform
	// input_lookup finds an entity's input, by core pipeline (2D and 3D
	// instances of one entity differ).
	input_lookup    map[u64]u32
	input_lookup_2d map[u64]u32
	work_items      []render.PreprocessWorkItem
	input_data      &render.StorageData = render.StorageData.new('mesh_preprocess_input')
	work_data       &render.StorageData = render.StorageData.new('mesh_preprocess_work_items')
	output          ?render.StorageBuffer
	pipeline        render.CachedComputePipelineId
	queued          bool
	supported       ?bool
	enabled         bool = true
	// built_on_gpu reports whether the last prepared frame was.
	built_on_gpu bool
	// pending is set when this frame's dispatch has not run yet.
	pending bool
}

// begin_frame clears the frame's inputs and reports whether the frame's
// instances are built on the GPU: on backends with compute and once the
// pipeline is ready (before then, the CPU builds them).
fn (mut p MeshPreprocessState) begin_frame(mut buf render.GpuArrayBuffer) bool {
	p.inputs.clear()
	p.input_lookup.clear()
	p.input_lookup_2d.clear()
	p.work_items.clear()
	p.pending = false
	supported := p.supported or {
		s := p.enabled && buf.path == .storage
			&& render.gpu_preprocessing_mode() == .preprocessing_only
		p.supported = s
		s
	}
	mut ready := false
	if supported {
		mut cache := render.pipeline_cache()
		if !p.queued {
			p.pipeline = cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
				label:         'mesh_preprocess_direct'
				shader_module: 'pbr::render::mesh_preprocess'
			})
			p.queued = true
		}
		ready = cache.get_compute_pipeline(p.pipeline) != none
	}
	buf.gpu_built = ready
	p.built_on_gpu = ready
	return ready
}

// add_work_item records that instance slot `output_index` is the instance
// of `inst`, adding its input the first time.
fn (mut p MeshPreprocessState) add_work_item(core render.CorePipeline, inst &RenderMeshInstance, output_index int) {
	key := inst.main_entity.to_bits()
	is_2d := core == .core_2d
	mut input_index := u32(p.inputs.len)
	if is_2d && key in p.input_lookup_2d {
		input_index = p.input_lookup_2d[key]
	} else if !is_2d && key in p.input_lookup {
		input_index = p.input_lookup[key]
	} else {
		p.inputs << MeshInputUniform.from_instance(inst)
		if is_2d {
			p.input_lookup_2d[key] = input_index
		} else {
			p.input_lookup[key] = input_index
		}
	}
	p.work_items << render.PreprocessWorkItem{
		input_index:  input_index
		output_index: u32(output_index)
	}
}

// upload writes the inputs and work items and makes sure the output holds
// `count` meshes; the dispatch runs before the first view draws.
fn (mut p MeshPreprocessState) upload(mut buf render.GpuArrayBuffer) ! {
	if p.work_items.len == 0 {
		return
	}
	p.input_data.write(unsafe { (&u8(p.inputs.data)).vbytes(p.inputs.len * mesh_input_uniform_size) })!
	p.work_data.write(unsafe { (&u8(p.work_items.data)).vbytes(p.work_items.len * int(sizeof(render.PreprocessWorkItem))) })!
	needed := buf.len() * mesh_uniform_size
	mut size := 0
	if out := p.output {
		size = out.buffer.size
		if size < needed {
			out.destroy()
			p.output = none
		}
	}
	if p.output == none {
		size = if size > 0 { size } else { 256 * mesh_uniform_size }
		for size < needed {
			size *= 2
		}
		p.output = render.create_compute_storage_buffer(size, 'mesh_preprocess_output')!
	}
	out := p.output or { return }
	buf.gpu_output = out.view
	p.pending = true
}

// dispatch runs this frame's preprocessing once, outside any pass (Bevy's
// `early_gpu_preprocess` direct arm): ceil(work items / 64) workgroups.
fn (mut p MeshPreprocessState) dispatch() {
	if !p.pending {
		return
	}
	p.pending = false
	cache := render.pipeline_cache()
	pip := cache.get_compute_pipeline(p.pipeline) or { return }
	out := p.output or { return }
	count := [i32(p.work_items.len), 0, 0, 0]!
	mut pass := render.ComputePass.begin('mesh_preprocess')
	pass.set_pipeline(pip)
	pass.set_view(mesh_preprocess_input_view, p.input_data.view())
	pass.set_view(mesh_preprocess_work_items_view, p.work_data.view())
	pass.set_view(mesh_preprocess_output_view, out.view)
	pass.set_uniforms(0, unsafe { (&u8(&count[0])).vbytes(16) })
	pass.dispatch((p.work_items.len + mesh_preprocess_workgroup_size - 1) / mesh_preprocess_workgroup_size,
		1, 1)
	pass.end()
}

// release frees the buffers (device cleanup); the pipeline id stays valid.
fn (mut p MeshPreprocessState) release() {
	p.input_data.destroy()
	p.work_data.destroy()
	if out := p.output {
		out.destroy()
	}
	p.output = none
	p.pending = false
}

// MeshMaterialGpuBatchData is the batching source on the GPU path: it
// records work items where `MeshMaterialBatchData` writes mesh uniforms,
// with the same batching rules.
struct MeshMaterialGpuBatchData {
	state &MeshMaterialState
	core  render.CorePipeline
	buf   &render.GpuArrayBuffer
}

fn (p &MeshMaterialGpuBatchData) add(main_entity ecs.Entity) ?RenderMeshInstance {
	inst := p.state.instance(p.core, main_entity.to_bits())?
	mut pre := unsafe { p.state.preprocess }
	pre.add_work_item(p.core, &inst, p.buf.len())
	return inst
}

// write_binned_batch_data records one instance (binned phases).
pub fn (p &MeshMaterialGpuBatchData) write_binned_batch_data(entity ecs.Entity, _ u32, mut _ []u8) bool {
	p.add(entity) or { return false }
	return true
}

// write_sorted_batch_data records one instance (sorted phases) and returns
// the CPU path's compare data.
pub fn (p &MeshMaterialGpuBatchData) write_sorted_batch_data(item &render.PhaseItem, mut _ []u8) ?u64 {
	inst := p.add(item.main_entity)?
	return fnv1a.sum64_string('${inst.mesh_key}|${inst.material_type}|${inst.material_key}|${lightmap_binding_key(inst.lightmap)}')
}

// instances_built_on_gpu reports whether the last prepared frame's mesh
// instance data was built by the preprocessing compute shader (Bevy's
// `GpuPreprocessingMode::PreprocessingOnly` in use) rather than the CPU.
pub fn (st &MeshMaterialState) instances_built_on_gpu() bool {
	return st.preprocess.built_on_gpu
}
