module render

import log
import strings
import volery.internal.sokol_gfx as sg
import volery.pkg.shader as shaders

// Compute pipelines and passes (Bevy's `ComputePipelineDescriptor`,
// `PipelineCache::queue_compute_pipeline` / `get_compute_pipeline` and
// `ComputePass`). A compute program is a module with `@cs` and
// `@program name cs`; its variant compiles at run time like a render
// program's. Compute needs `Capability.compute` (Metal, D3D11, GL 4.3+):
// effects check `RenderContext.supports` first and are off without it, as
// Bevy's are on WebGL2.

// CachedComputePipelineId names a compute pipeline in the cache.
pub type CachedComputePipelineId = u32

// ComputePipelineDescriptor describes a compute pipeline: the program's
// module and its shader defs (Bevy's `ComputePipelineDescriptor`; the bind
// group layouts are the variant's reflection).
pub struct ComputePipelineDescriptor {
pub:
	label         string
	shader_module string
	shader_defs   []shaders.ShaderDefVal
}

// key identifies descriptors that share one cached pipeline.
pub fn (d &ComputePipelineDescriptor) key() string {
	mut b := strings.new_builder(64)
	b.write_string('${d.label}|${d.shader_module}[${shaders.defs_string(d.shader_defs)}]')
	return b.str()
}

struct CachedComputePipeline {
	descriptor ComputePipelineDescriptor
mut:
	state    CachedPipelineState
	pipeline sg.Pipeline
	error    string
}

// queue_compute_pipeline returns the id of the compute pipeline for `d`,
// queueing it for creation when it is new.
pub fn (mut c PipelineCache) queue_compute_pipeline(d ComputePipelineDescriptor) CachedComputePipelineId {
	k := d.key()
	if id := c.compute_by_key[k] {
		return id
	}
	id := u32(c.compute.len)
	c.compute << CachedComputePipeline{
		descriptor: d
	}
	c.compute_by_key[k] = id
	c.compute_waiting << id
	return id
}

// get_compute_pipeline returns the sokol pipeline of `id` once it is made.
pub fn (c &PipelineCache) get_compute_pipeline(id CachedComputePipelineId) ?sg.Pipeline {
	if int(id) >= c.compute.len {
		return none
	}
	p := &c.compute[int(id)]
	if p.state != .ok {
		return none
	}
	return p.pipeline
}

// get_compute_pipeline_state returns the state of compute pipeline `id`.
pub fn (c &PipelineCache) get_compute_pipeline_state(id CachedComputePipelineId) CachedPipelineState {
	return c.compute[int(id)].state
}

// get_compute_pipeline_error returns why compute pipeline `id` failed
// ('' if not).
pub fn (c &PipelineCache) get_compute_pipeline_error(id CachedComputePipelineId) string {
	return c.compute[int(id)].error
}

// block_on_compute_pipeline creates compute pipeline `id` now if it is
// queued.
pub fn (mut c PipelineCache) block_on_compute_pipeline(id CachedComputePipelineId) {
	if c.compute[int(id)].state != .queued || !sg.is_valid() {
		return
	}
	c.create_compute(id)
	i := c.compute_waiting.index(id)
	if i >= 0 {
		c.compute_waiting.delete(i)
	}
}

fn (mut c PipelineCache) process_compute_queue() {
	if c.compute_waiting.len == 0 || !sg.is_valid() {
		return
	}
	for id in c.compute_waiting {
		c.create_compute(id)
	}
	c.compute_waiting.clear()
}

fn (mut c PipelineCache) create_compute(id u32) {
	mut p := &c.compute[int(id)]
	d := p.descriptor
	ctx_ptr := contexts[render_app.name] or {
		p.fail('render: compute pipeline `${d.label}`: no render context')
		return
	}
	ctx := unsafe { &RenderContext(ctx_ptr) }
	if !ctx.capabilities.has(.compute) {
		p.fail('render: compute pipeline `${d.label}`: the device has no compute shaders')
		return
	}
	shader := ctx.cached_shader(d.shader_module, d.shader_defs) or {
		p.fail('render: compute pipeline `${d.label}`: ${err.msg()}')
		return
	}
	desc := sg.PipelineDesc{
		compute: true
		shader:  shader
		label:   &char(d.label.str)
	}
	pip := sg.make_pipeline(&desc)
	if sg.query_pipeline_state(pip) != .valid {
		sg.destroy_pipeline(pip)
		p.fail('render: creating compute pipeline `${d.label}` failed')
		return
	}
	p.pipeline = pip
	p.state = .ok
}

fn (mut p CachedComputePipeline) fail(msg string) {
	p.state = .err
	p.error = msg
	log.error(msg)
}

fn (mut c PipelineCache) reset_compute_device() {
	c.compute_waiting.clear()
	for i, mut p in c.compute {
		if p.state == .ok {
			sg.destroy_pipeline(p.pipeline)
		}
		p.pipeline = sg.Pipeline{}
		p.error = ''
		p.state = .queued
		c.compute_waiting << u32(i)
	}
}

fn (mut c PipelineCache) destroy_compute() {
	for p in c.compute {
		if p.state == .ok {
			sg.destroy_pipeline(p.pipeline)
		}
	}
	c.compute.clear()
	c.compute_by_key.clear()
	c.compute_waiting.clear()
}

// ComputePass records compute dispatches (Bevy's `ComputePass`). Views,
// samplers and uniforms may be set before the pipeline; they are applied
// at the next dispatch. Storage images are views made with
// `Texture.storage_view`.
pub struct ComputePass {
mut:
	pipeline_set bool
	bindings     sg.Bindings
	has_bindings bool
	uniforms     map[int][]u8
}

// ComputePass.begin starts a compute pass; end it with `end`.
pub fn ComputePass.begin(label string) ComputePass {
	sg.begin_pass(&sg.Pass{
		compute: true
		label:   &char(label.str)
	})
	return ComputePass{}
}

// set_pipeline applies a compute pipeline; sokol forgets bindings and
// uniforms with it, so they are applied again at the next dispatch.
pub fn (mut p ComputePass) set_pipeline(pip sg.Pipeline) {
	sg.apply_pipeline(pip)
	p.pipeline_set = true
}

// set_cached_pipeline applies compute pipeline `id` of `cache`; false when
// it is not ready (the dispatch should be skipped).
pub fn (mut p ComputePass) set_cached_pipeline(cache &PipelineCache, id CachedComputePipelineId) bool {
	pip := cache.get_compute_pipeline(id) or { return false }
	p.set_pipeline(pip)
	return true
}

// set_view binds a texture or storage-image view to a view slot.
pub fn (mut p ComputePass) set_view(slot int, view sg.View) {
	p.bindings.views[slot] = view
	p.has_bindings = true
}

// set_sampler binds a sampler to a sampler slot.
pub fn (mut p ComputePass) set_sampler(slot int, s sg.Sampler) {
	p.bindings.samplers[slot] = s
	p.has_bindings = true
}

// set_uniforms sets a uniform block's data (copied).
pub fn (mut p ComputePass) set_uniforms(slot int, data []u8) {
	p.uniforms[slot] = data.clone()
}

// dispatch applies the pending bindings and uniforms and runs the pipeline
// over `x` by `y` by `z` workgroups.
pub fn (mut p ComputePass) dispatch(x int, y int, z int) {
	if !p.pipeline_set {
		return
	}
	if p.has_bindings {
		sg.apply_bindings(&p.bindings)
	}
	for slot, data in p.uniforms {
		r := sg.Range{
			ptr:  data.data
			size: uint(data.len)
		}
		sg.apply_uniforms(slot, &r)
	}
	sg.dispatch(x, y, z)
}

// clear_bindings forgets every view and sampler (before binding another
// pass's set).
pub fn (mut p ComputePass) clear_bindings() {
	p.bindings = sg.Bindings{}
	p.has_bindings = false
	p.uniforms.clear()
}

// end ends the compute pass.
pub fn (mut p ComputePass) end() {
	sg.end_pass()
}

// StorageTexture is a texture compute shaders write (`usage.storage_binding`)
// and later passes sample, with a storage-image view of each mip (Bevy's
// texture with `STORAGE_BINDING | TEXTURE_BINDING` and its per-mip views).
pub struct StorageTexture {
pub:
	texture Texture
	mips    []sg.View
	// slices holds, for array textures made by
	// `create_layered_storage_texture`, a storage view of each slice of
	// each mip at mip * layers + slice: sokol storage-image views cover one
	// slice.
	slices []sg.View
}

// create_storage_texture creates a sampled, storage-writable texture and a
// storage view of each of its mips.
pub fn create_storage_texture(d TextureDescriptor) !StorageTexture {
	t := create_texture(TextureDescriptor{
		...d
		usage: TextureUsages{
			texture_binding: true
			storage_binding: true
		}
	}, [])!
	mut mips := []sg.View{}
	for i in 0 .. d.mip_levels {
		v := sg.make_view(&sg.ViewDesc{
			storage_image: C.sg_image_view_desc{
				image:     t.image
				mip_level: i
			}
		})
		if sg.query_view_state(v) != .valid {
			sg.destroy_view(v)
			for m in mips {
				sg.destroy_view(m)
			}
			t.destroy()
			return error('render: storage view of `${d.label}` mip ${i} failed')
		}
		mips << v
	}
	return StorageTexture{
		texture: t
		mips:    mips
	}
}

// create_layered_storage_texture is `create_storage_texture` for an array
// texture, with a storage view of every slice of every mip (sokol's storage
// views hold one slice, so a compute pass writes an array layer at a time).
pub fn create_layered_storage_texture(d TextureDescriptor) !StorageTexture {
	base := create_storage_texture(d)!
	mut slices := []sg.View{}
	for mip in 0 .. d.mip_levels {
		for slice in 0 .. d.layers {
			v := sg.make_view(&sg.ViewDesc{
				storage_image: C.sg_image_view_desc{
					image:     base.texture.image
					mip_level: mip
					slice:     slice
				}
			})
			if sg.query_view_state(v) != .valid {
				sg.destroy_view(v)
				for s in slices {
					sg.destroy_view(s)
				}
				base.destroy()
				return error('render: storage view of `${d.label}` mip ${mip} slice ${slice} failed')
			}
			slices << v
		}
	}
	return StorageTexture{
		texture: base.texture
		mips:    base.mips
		slices:  slices
	}
}

// storage_slice returns the storage view of slice `slice` of mip `level`
// (layered storage textures).
pub fn (t &StorageTexture) storage_slice(level int, slice int) sg.View {
	return t.slices[level * t.texture.descriptor.layers + slice]
}

// storage returns the storage-image view of mip `level` (for
// `ComputePass.set_view`).
pub fn (t &StorageTexture) storage(level int) sg.View {
	return t.mips[level]
}

// destroy frees the views and the texture.
pub fn (t &StorageTexture) destroy() {
	for m in t.mips {
		sg.destroy_view(m)
	}
	for s in t.slices {
		sg.destroy_view(s)
	}
	t.texture.destroy()
}

// storage_filterable reports whether compute shaders can write texture
// format `f` and later passes filter it (Bevy picks R16Float for SSAO where
// it is storage-capable).
pub fn storage_filterable(f TextureFormat) bool {
	info := sg.query_pixelformat(f.pixel_format())
	return info.write && info.filter
}
