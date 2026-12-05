module render

import volery.pkg.mesh
import volery.pkg.shader as shaders
import volery.internal.sokol_gfx as sg
import log

// PipelineCache (Bevy's `PipelineCache`) and the specialisers on top of it
// (`SpecializedRenderPipelines`, `SpecializedMeshPipelines`). Queueing
// returns an id at once; pipelines are created by `process_queue` on the
// render thread, at most `budget` per call. An item whose pipeline is not
// ready is skipped that frame, as in Bevy: there is no fallback pipeline.
// Shaders are compiled at build time, so creation is `sg.make_shader` from
// a generated descriptor (once per descriptor function or variant) plus
// `sg.make_pipeline`. Each pipeline remembers which uniform blocks its
// shader declares: sokol rejects uniforms for the others, while Bevy's
// render commands set whole bind groups whether the shader reads every
// binding or not, so `TrackedRenderPass` drops the undeclared blocks.

// CachedRenderPipelineId names a pipeline in the cache.
pub type CachedRenderPipelineId = u32

// CachedPipelineState is where a queued pipeline is.
pub enum CachedPipelineState {
	queued
	ok
	err
}

struct CachedPipeline {
	descriptor RenderPipelineDescriptor
mut:
	state    CachedPipelineState
	pipeline sg.Pipeline
	error    string
	// A borrowed raw shader cannot survive device reset. Specializers must
	// ask their owner for a fresh descriptor, even if numeric handles recycle.
	device_lost bool
	// uniform_blocks has a bit per uniform block slot the shader declares
	// (all bits for a ready `sg.Shader`, whose blocks are unknown).
	uniform_blocks u8 = 0xff
}

// PipelineCache holds every render pipeline, keyed by descriptor.
@[heap]
pub struct PipelineCache {
pub mut:
	// budget is how many pipelines `process_queue` creates per call; 0
	// means no limit.
	budget int = 64
mut:
	pipelines []CachedPipeline
	by_key    map[string]u32
	waiting   []u32
	shaders   map[u64]sg.Shader // shaders made from descriptor functions
	// compute pipelines (compute.v), a separate id space as in Bevy
	compute         []CachedComputePipeline
	compute_by_key  map[string]u32
	compute_waiting []u32
}

// queue_render_pipeline returns the id of the pipeline for `d`, queueing
// it for creation when it is new.
pub fn (mut c PipelineCache) queue_render_pipeline(d RenderPipelineDescriptor) CachedRenderPipelineId {
	k := d.key()
	if id := c.by_key[k] {
		return id
	}
	id := u32(c.pipelines.len)
	c.pipelines << CachedPipeline{
		descriptor: d
	}
	c.by_key[k] = id
	c.waiting << id
	return id
}

// len returns the number of pipelines, created or not.
pub fn (c &PipelineCache) len() int {
	return c.pipelines.len
}

// waiting_len returns the number of pipelines not created yet.
pub fn (c &PipelineCache) waiting_len() int {
	return c.waiting.len
}

// get_render_pipeline_state returns the state of pipeline `id`.
pub fn (c &PipelineCache) get_render_pipeline_state(id CachedRenderPipelineId) CachedPipelineState {
	return c.pipelines[int(id)].state
}

// get_render_pipeline returns the sokol pipeline of `id` once it is made.
@[inline]
pub fn (c &PipelineCache) get_render_pipeline(id CachedRenderPipelineId) ?sg.Pipeline {
	if int(id) >= c.pipelines.len {
		return none
	}
	p := &c.pipelines[int(id)]
	if p.state != .ok {
		return none
	}
	return p.pipeline
}

// uniform_blocks returns a bit per uniform block slot pipeline `id`'s
// shader declares, once it is made (all bits when unknown).
@[inline]
pub fn (c &PipelineCache) uniform_blocks(id CachedRenderPipelineId) u8 {
	if int(id) >= c.pipelines.len {
		return 0xff
	}
	return c.pipelines[int(id)].uniform_blocks
}

// get_render_pipeline_descriptor returns the descriptor of `id`.
pub fn (c &PipelineCache) get_render_pipeline_descriptor(id CachedRenderPipelineId) &RenderPipelineDescriptor {
	return &c.pipelines[int(id)].descriptor
}

// get_render_pipeline_error returns why pipeline `id` failed ('' if not).
pub fn (c &PipelineCache) get_render_pipeline_error(id CachedRenderPipelineId) string {
	return c.pipelines[int(id)].error
}

// process_queue creates queued pipelines, at most `budget` of them
// (Bevy's `process_pipeline_queue_system`). It needs a device.
pub fn (mut c PipelineCache) process_queue() {
	c.process_compute_queue()
	if c.waiting.len == 0 || !sg.is_valid() {
		return
	}
	n := if c.budget > 0 && c.budget < c.waiting.len { c.budget } else { c.waiting.len }
	for i in 0 .. n {
		c.create(c.waiting[i])
	}
	c.waiting.delete_many(0, n)
}

// block_on_render_pipeline creates pipeline `id` now if it is queued
// (Bevy's `block_on_render_pipeline`).
pub fn (mut c PipelineCache) block_on_render_pipeline(id CachedRenderPipelineId) {
	if c.pipelines[int(id)].state != .queued || !sg.is_valid() {
		return
	}
	c.create(id)
	i := c.waiting.index(id)
	if i >= 0 {
		c.waiting.delete(i)
	}
}

// shader_for returns the shader of a descriptor and the uniform blocks it
// declares.
fn (mut c PipelineCache) shader_for(d &RenderPipelineDescriptor) !(sg.Shader, u8) {
	if d.shader_module != '' {
		p := contexts[render_app.name] or {
			return error('render: pipeline `${d.label}`: no render context for shader ${d.shader_module}')
		}
		ctx := unsafe { &RenderContext(p) }
		s := ctx.cached_shader(d.shader_module, d.shader_defs)!
		v := ctx.shader_variant(d.shader_module, d.shader_defs)!
		mut mask := u8(0)
		for ub in v.uniform_blocks {
			mask |= u8(1) << ub.slot
		}
		return s, mask
	}
	f := d.shader_desc or {
		if d.shader.id == 0 {
			return error('render: pipeline `${d.label}` has no shader')
		}
		return d.shader, u8(0xff)
	}
	k := u64(voidptr(f))
	desc := f(sg.query_backend())
	mut mask := u8(0)
	for i, ub in desc.uniform_blocks {
		if ub.stage != .none && i < 8 {
			mask |= u8(1) << i
		}
	}
	if s := c.shaders[k] {
		return s, mask
	}
	s := sg.make_shader(desc)
	if sg.query_shader_state(s) != .valid {
		sg.destroy_shader(s)
		return error('render: creating the shader of pipeline `${d.label}` failed')
	}
	c.shaders[k] = s
	return s, mask
}

fn (mut c PipelineCache) create(id u32) {
	mut p := &c.pipelines[int(id)]
	shader, blocks := c.shader_for(&p.descriptor) or {
		p.fail(err.msg())
		return
	}
	p.uniform_blocks = blocks
	desc := p.descriptor.to_sg(shader) or {
		p.fail(err.msg())
		return
	}
	pip := sg.make_pipeline(&desc)
	if sg.query_pipeline_state(pip) != .valid {
		sg.destroy_pipeline(pip)
		p.fail('render: creating pipeline `${p.descriptor.label}` failed')
		return
	}
	p.pipeline = pip
	p.state = .ok
}

fn (mut p CachedPipeline) fail(msg string) {
	p.state = .err
	p.error = msg
	log.error(msg)
}

// reset_device releases GPU state but preserves ids referenced by specializers.
// Descriptor-backed pipelines are queued again on the next device.
pub fn (mut c PipelineCache) reset_device() {
	c.reset_compute_device()
	c.waiting.clear()
	for i, mut p in c.pipelines {
		if p.state == .ok {
			sg.destroy_pipeline(p.pipeline)
		}
		p.pipeline = sg.Pipeline{}
		p.error = ''
		if p.descriptor.shader_module == '' && p.descriptor.shader_desc == none {
			// A caller-owned raw shader belongs to the old device. Never
			// feed that stale handle to the reopened device.
			p.state = .err
			p.error = 'render: caller-owned shader must be recreated after device shutdown'
			p.device_lost = true
			c.by_key.delete(p.descriptor.key())
			continue
		}
		p.state = .queued
		c.waiting << u32(i)
	}
	for _, shader in c.shaders {
		sg.destroy_shader(shader)
	}
	c.shaders.clear()
}

// destroy frees every pipeline and the shaders the cache made.
pub fn (mut c PipelineCache) destroy() {
	c.destroy_compute()
	for p in c.pipelines {
		if p.state == .ok {
			sg.destroy_pipeline(p.pipeline)
		}
	}
	for _, s in c.shaders {
		sg.destroy_shader(s)
	}
	c.pipelines.clear()
	c.by_key.clear()
	c.waiting.clear()
	c.shaders.clear()
}

// SpecializedRenderPipelines caches the pipeline of each key (Bevy's
// `SpecializedRenderPipelines<S>`). Keys are packed `u64`s; the
// specialiser is any value with
// `specialize(key u64) !RenderPipelineDescriptor`.
pub struct SpecializedRenderPipelines {
mut:
	cache map[u64]CachedRenderPipelineId
}

// specialize returns the pipeline of `key`, asking `specializer` for its
// descriptor the first time.
pub fn (mut s SpecializedRenderPipelines) specialize[S](mut cache PipelineCache, specializer &S, key u64) !CachedRenderPipelineId {
	if id := s.cache[key] {
		if !cache.needs_recreation(id) {
			return id
		}
	}
	d := specializer.specialize(key)!
	id := cache.queue_render_pipeline(d)
	s.cache[key] = id
	return id
}

// len returns the number of cached keys.
pub fn (s &SpecializedRenderPipelines) len() int {
	return s.cache.len
}

// SpecializedMeshPipelines caches the pipeline of each key and mesh vertex
// layout (Bevy's `SpecializedMeshPipelines<S>`). The specialiser has
// `specialize(key u64, layout &mesh.MeshVertexBufferLayout) !RenderPipelineDescriptor`.
pub struct SpecializedMeshPipelines {
mut:
	cache map[u32]map[u64]CachedRenderPipelineId // layout ref → key → id
}

// specialize returns the pipeline of `key` for the interned layout
// `layout_ref` (whose layout is `layout`).
pub fn (mut s SpecializedMeshPipelines) specialize[S](mut cache PipelineCache, specializer &S, key u64, layout_ref mesh.MeshVertexBufferLayoutRef, layout &mesh.MeshVertexBufferLayout) !CachedRenderPipelineId {
	r := u32(layout_ref)
	if r in s.cache {
		if id := s.cache[r][key] {
			if !cache.needs_recreation(id) {
				return id
			}
		}
	} else {
		s.cache[r] = map[u64]CachedRenderPipelineId{}
	}
	d := specializer.specialize(key, layout)!
	id := cache.queue_render_pipeline(d)
	s.cache[r][key] = id
	return id
}

fn (c &PipelineCache) needs_recreation(id CachedRenderPipelineId) bool {
	return int(id) >= c.pipelines.len || c.pipelines[int(id)].device_lost
}

// rebuild_shader_pipelines creates again the pipelines of shader `module`
// with canonical defs `defs` (after a reload), keeping a pipeline's old
// version when the new one fails; it returns how many were rebuilt.
pub fn (mut c PipelineCache) rebuild_shader_pipelines(module string, defs string) int {
	mut n := 0
	for i in 0 .. c.pipelines.len {
		d := c.pipelines[i].descriptor
		if d.shader_module != module || shaders.defs_string(shaders.canonical_defs(d.shader_defs)) != defs
			|| c.pipelines[i].state == .queued {
			continue
		}
		old, was := c.pipelines[i].pipeline, c.pipelines[i].state
		c.create(u32(i))
		if c.pipelines[i].state == .ok {
			if was == .ok {
				sg.destroy_pipeline(old)
			}
			n++
		} else if was == .ok {
			c.pipelines[i].pipeline = old
			c.pipelines[i].state = .ok
		}
	}
	for i in 0 .. c.compute.len {
		d := c.compute[i].descriptor
		if d.shader_module != module || shaders.defs_string(shaders.canonical_defs(d.shader_defs)) != defs
			|| c.compute[i].state == .queued {
			continue
		}
		old, was := c.compute[i].pipeline, c.compute[i].state
		c.create_compute(u32(i))
		if c.compute[i].state == .ok {
			if was == .ok {
				sg.destroy_pipeline(old)
			}
			n++
		} else if was == .ok {
			c.compute[i].pipeline = old
			c.compute[i].state = .ok
		}
	}
	return n
}
