module render

import volery.mesh
import volery.sys.sokol_gfx as sg
import log

// PipelineCache (Bevy's `PipelineCache`) and the specialisers on top of it
// (`SpecializedRenderPipelines`, `SpecializedMeshPipelines`). Queueing
// returns an id at once; pipelines are created by `process_queue` on the
// render thread, at most `budget` per call. An item whose pipeline is not
// ready is skipped that frame, as in Bevy: there is no fallback pipeline.
// Shaders are compiled at build time, so creation is `sg.make_shader` from
// a generated descriptor (once per descriptor function) plus
// `sg.make_pipeline`.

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

fn (mut c PipelineCache) shader_for(d &RenderPipelineDescriptor) !sg.Shader {
	f := d.shader_desc or {
		if d.shader.id == 0 {
			return error('render: pipeline `${d.label}` has no shader')
		}
		return d.shader
	}
	k := u64(voidptr(f))
	if s := c.shaders[k] {
		return s
	}
	s := sg.make_shader(f(sg.query_backend()))
	if sg.query_shader_state(s) != .valid {
		sg.destroy_shader(s)
		return error('render: creating the shader of pipeline `${d.label}` failed')
	}
	c.shaders[k] = s
	return s
}

fn (mut c PipelineCache) create(id u32) {
	mut p := &c.pipelines[int(id)]
	shader := c.shader_for(&p.descriptor) or {
		p.fail(err.msg())
		return
	}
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

// destroy frees every pipeline and the shaders the cache made.
pub fn (mut c PipelineCache) destroy() {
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
		return id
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
			return id
		}
	} else {
		s.cache[r] = map[u64]CachedRenderPipelineId{}
	}
	d := specializer.specialize(key, layout)!
	id := cache.queue_render_pipeline(d)
	s.cache[r][key] = id
	return id
}
