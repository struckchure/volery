module render

import volery.internal.sokol_gfx as sg

// TrackedRenderPass wraps a sokol pass and drops redundant state changes
// (Bevy's `TrackedRenderPass` and `DrawState`): a pipeline already
// applied, bindings equal to the applied ones, and uniform blocks with the
// same data. Bindings and uniforms are applied lazily at the next draw, so
// they may be set before the pipeline. sokol forgets bindings and
// uniforms when the pipeline changes, so a pipeline change marks them all
// for re-application. Uniform blocks a cached pipeline's shader does not
// declare are dropped (sokol rejects them; Bevy sets whole bind groups).

// BindGroup is a cached partial set of views and samplers in its group's
// slot range (sokol has one flat `sg.Bindings` per draw). Its `id` is a
// hash of the contents, so equal groups compare equal.
pub struct BindGroup {
pub:
	id       u64
	views    []BindGroupView
	samplers []BindGroupSampler
}

// BindGroupView is a view in a bind slot.
pub struct BindGroupView {
pub:
	slot int
	view sg.View
}

// BindGroupSampler is a sampler in a bind slot.
pub struct BindGroupSampler {
pub:
	slot    int
	sampler sg.Sampler
}

// BindGroup.new makes a bind group and its content hash.
pub fn BindGroup.new(views []BindGroupView, samplers []BindGroupSampler) BindGroup {
	mut h := u64(0xcbf2_9ce4_8422_2325)
	for v in views {
		h = (h ^ (u64(v.slot) << 32 | u64(v.view.id))) * 0x100_0000_01b3
	}
	h = (h ^ 0xff) * 0x100_0000_01b3
	for s in samplers {
		h = (h ^ (u64(s.slot) << 32 | u64(s.sampler.id))) * 0x100_0000_01b3
	}
	return BindGroup{
		id:       h | 1 // never 0, the "no group" id
		views:    views
		samplers: samplers
	}
}

// PassStats counts what a pass applied and what it skipped.
pub struct PassStats {
pub mut:
	pipelines         int
	pipelines_skipped int
	bindings          int
	bindings_skipped  int
	uniforms          int
	uniforms_skipped  int
	draws             int
}

struct UniformSlot {
mut:
	applied       []u8
	applied_ptr   voidptr
	valid         bool
	dirty         bool
	pending       voidptr
	pending_len   int
	pending_owned []u8 // opt-in ownership for callback-produced temporary bytes
	retained      bool // compare by pointer, not by bytes
}

// TrackedRenderPass is an open render pass with state tracking.
pub struct TrackedRenderPass {
mut:
	pipeline       u32 // applied sokol pipeline id, 0 = none
	pending        sg.Bindings
	applied        sg.Bindings
	bindings_valid bool
	bind_groups    [4]u64
	uniforms       [8]UniformSlot
	// uniform_mask has a bit per uniform block the pipeline declares.
	uniform_mask u8 = 0xff
pub mut:
	stats PassStats
}

// TrackedRenderPass.begin starts a sokol pass.
pub fn TrackedRenderPass.begin(pass &sg.Pass) TrackedRenderPass {
	sg.begin_pass(pass)
	return TrackedRenderPass{}
}

// end ends the pass.
pub fn (mut p TrackedRenderPass) end() {
	sg.end_pass()
}

// set_viewport sets the viewport (origin top left, as wgpu). Tracked
// passes draw into textures.
pub fn (mut p TrackedRenderPass) set_viewport(x int, y int, width int, height int) {
	sg.apply_viewport(x, y, width, height, offscreen_top_left())
}

// set_scissor_rect sets the scissor rectangle (origin top left).
pub fn (mut p TrackedRenderPass) set_scissor_rect(x int, y int, width int, height int) {
	sg.apply_scissor_rect(x, y, width, height, offscreen_top_left())
}

// gl_y_flipped reports D18's GL convention (naga's, for Bevy on GL): GL
// vertex shaders flip clip-space y, so GL stores render targets top row
// first, like the other backends. Only the pass into the window's default
// framebuffer is built without the flip (`VOLERY_GL_WINDOW`).
fn gl_y_flipped() bool {
	return sg.compiled_gl()
}

// offscreen_top_left is sokol's `origin_top_left` for a top-left rectangle
// in a pass that draws into a texture. sokol would convert it to GL's
// bottom-left origin, but with the flip the rectangle's rows are already
// GL's. Passes into the window use `true`.
fn offscreen_top_left() bool {
	return !gl_y_flipped()
}

// set_render_pipeline applies a pipeline unless it is the current one.
pub fn (mut p TrackedRenderPass) set_render_pipeline(pip sg.Pipeline) {
	if pip.id == p.pipeline {
		p.stats.pipelines_skipped++
		return
	}
	sg.apply_pipeline(pip)
	p.pipeline = pip.id
	p.uniform_mask = 0xff
	p.stats.pipelines++
	// sokol needs bindings and uniforms again after a pipeline change.
	p.bindings_valid = false
	// Vertex and index buffers are the item's, set after its pipeline:
	// sokol rejects an index buffer for a non-indexed pipeline
	// (VALIDATE_ABND_EXPECTED_NO_IBUF) and extra vertex buffers.
	p.pending.index_buffer = sg.Buffer{}
	p.pending.index_buffer_offset = 0
	for i in 0 .. p.pending.vertex_buffers.len {
		p.pending.vertex_buffers[i] = sg.Buffer{}
		p.pending.vertex_buffer_offsets[i] = 0
	}
	for mut u in p.uniforms {
		u.valid = false
	}
}

// set_cached_pipeline applies pipeline `id` of the cache; false when it is
// not ready, in which case the item is skipped (Bevy's `SetItemPipeline`).
pub fn (mut p TrackedRenderPass) set_cached_pipeline(cache &PipelineCache, id CachedRenderPipelineId) bool {
	pip := cache.get_render_pipeline(id) or { return false }
	p.set_render_pipeline(pip)
	p.uniform_mask = cache.uniform_blocks(id)
	return true
}

// set_vertex_buffer binds a vertex buffer at `slot`.
pub fn (mut p TrackedRenderPass) set_vertex_buffer(slot int, buf sg.Buffer, offset int) {
	p.pending.vertex_buffers[slot] = buf
	p.pending.vertex_buffer_offsets[slot] = offset
}

// set_index_buffer binds the index buffer.
pub fn (mut p TrackedRenderPass) set_index_buffer(buf sg.Buffer, offset int) {
	p.pending.index_buffer = buf
	p.pending.index_buffer_offset = offset
}

// set_view binds a texture or storage view at `slot`.
pub fn (mut p TrackedRenderPass) set_view(slot int, view sg.View) {
	p.pending.views[slot] = view
}

// set_sampler binds a sampler at `slot`.
pub fn (mut p TrackedRenderPass) set_sampler(slot int, s sg.Sampler) {
	p.pending.samplers[slot] = s
}

// set_bind_group copies a bind group's views and samplers into the
// draw's bindings, unless group `index` already holds it.
pub fn (mut p TrackedRenderPass) set_bind_group(index int, g &BindGroup) {
	if p.bind_groups[index] == g.id {
		return
	}
	p.bind_groups[index] = g.id
	for v in g.views {
		p.pending.views[v.slot] = v.view
	}
	for s in g.samplers {
		p.pending.samplers[s.slot] = s.sampler
	}
}

// clear_bindings drops the pending views, samplers and bind groups, for a
// draw whose pipeline binds none: sokol requires the applied bindings to
// match the pipeline's exactly, so a fullscreen pass drawn after material
// items must not re-apply their leftover views.
pub fn (mut p TrackedRenderPass) clear_bindings() {
	for i in 0 .. p.pending.views.len {
		p.pending.views[i] = sg.View{}
	}
	for i in 0 .. p.pending.samplers.len {
		p.pending.samplers[i] = sg.Sampler{}
	}
	p.bind_groups = [4]u64{}
}

// set_uniforms sets uniform block `slot` to `data`; equal bytes to the
// applied block are skipped. `data` must live until the next draw.
pub fn (mut p TrackedRenderPass) set_uniforms(slot int, data []u8) {
	mut u := &p.uniforms[slot]
	if u.valid && !u.retained && u.applied.len == data.len
		&& unsafe { vmemcmp(u.applied.data, data.data, data.len) } == 0 {
		u.dirty = false
		p.stats.uniforms_skipped++
		return
	}
	u.pending = data.data
	u.pending_len = data.len
	u.retained = false
	u.dirty = true
}

// set_uniforms_owned copies a temporary block immediately and keeps its bytes
// alive through the next draw. Use this for callback-produced per-draw data;
// stable view/material/instance buffers should keep the borrowed fast paths.
pub fn (mut p TrackedRenderPass) set_uniforms_owned(slot int, data []u8) {
	p.set_uniforms(slot, data)
	mut u := &p.uniforms[slot]
	if !u.dirty {
		return
	}
	u.pending_owned = data.clone()
	u.pending = u.pending_owned.data
}

// set_uniforms_retained sets uniform block `slot` to `size` bytes at
// `ptr`, data that does not change during the pass (an instance batch):
// the same pointer is skipped without comparing bytes.
pub fn (mut p TrackedRenderPass) set_uniforms_retained(slot int, ptr voidptr, size int) {
	mut u := &p.uniforms[slot]
	if u.valid && u.retained && u.applied_ptr == ptr {
		u.dirty = false
		p.stats.uniforms_skipped++
		return
	}
	u.pending = ptr
	u.pending_len = size
	u.retained = true
	u.dirty = true
}

fn bindings_equal(a &sg.Bindings, b &sg.Bindings) bool {
	return unsafe { vmemcmp(a, b, int(sizeof(sg.Bindings))) } == 0
}

fn (mut p TrackedRenderPass) flush() {
	if !p.bindings_valid && bindings_equal(&p.pending, &sg.Bindings{}) {
		// Nothing bound (sokol rejects empty bindings).
	} else if p.bindings_valid && bindings_equal(&p.pending, &p.applied) {
		p.stats.bindings_skipped++
	} else {
		sg.apply_bindings(&p.pending)
		p.applied = p.pending
		p.bindings_valid = true
		p.stats.bindings++
	}
	for i in 0 .. p.uniforms.len {
		mut u := &p.uniforms[i]
		if !u.dirty {
			continue
		}
		if p.uniform_mask & (u8(1) << i) == 0 {
			// Not declared by the pipeline's shader.
			u.dirty = false
			continue
		}
		r := sg.Range{
			ptr:  u.pending
			size: uint(u.pending_len)
		}
		sg.apply_uniforms(i, &r)
		if u.retained {
			u.applied_ptr = u.pending
		} else {
			if u.applied.len != u.pending_len {
				u.applied = []u8{len: u.pending_len}
			}
			unsafe { vmemcpy(u.applied.data, u.pending, u.pending_len) }
		}
		u.valid = true
		u.dirty = false
		p.stats.uniforms++
	}
}

// draw applies pending state and draws `num_elements` elements (indices
// when the pipeline is indexed) of `num_instances` instances.
pub fn (mut p TrackedRenderPass) draw(base_element int, num_elements int, num_instances int) {
	p.flush()
	sg.draw(base_element, num_elements, num_instances)
	p.stats.draws++
}

// draw_ex draws with a base vertex and base instance (check
// `sg.query_features()` first; `draw` when both are 0).
pub fn (mut p TrackedRenderPass) draw_ex(base_element int, num_elements int, num_instances int, base_vertex int, base_instance int) {
	p.flush()
	if base_vertex == 0 && base_instance == 0 {
		sg.draw(base_element, num_elements, num_instances)
	} else {
		sg.draw_ex(base_element, num_elements, num_instances, base_vertex, base_instance)
	}
	p.stats.draws++
}
