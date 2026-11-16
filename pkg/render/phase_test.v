module render

import rand
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.shader
import volery.internal.sokol_gfx as sg

// T12 tests: phases, batching, pipelines and the tracked pass. Bevy's
// `rangefinder`, `gpu_component_array_buffer` and `render_phase` tests are
// ported here; the GPU parts run on sokol's dummy backend.

fn ent(i u32) ecs.Entity {
	return ecs.Entity.from_raw_u32(i) or { panic('bad entity') }
}

// --- rangefinder.rs ----------------------------------------------------

fn test_rangefinder_distance() {
	view := math.affine3a_from_translation(math.vec3(0, 0, -1))
	r := ViewRangefinder3d.from_world_from_view(view)
	assert r.distance(math.vec3(0, 0, 0)) == 1.0
	assert r.distance(math.vec3(0, 0, 1)) == 2.0
}

// --- gpu_component_array_buffer.rs -------------------------------------

struct MockComponentData {
	a u32
	b u32
}

struct ComponentTestData {
mut:
	arr GpuComponentArray[MockComponentData]
	ea  ecs.Entity
	eb  ecs.Entity
	ec  ecs.Entity
	da  MockComponentData
	db  MockComponentData
	dc  MockComponentData
}

fn component_test_data() ComponentTestData {
	return ComponentTestData{
		ea: ent(1)
		eb: ent(2)
		ec: ent(3)
		da: MockComponentData{11, 111}
		db: MockComponentData{22, 222}
		dc: MockComponentData{33, 333}
	}
}

fn (t &ComponentTestData) check(expected []EntityData) {
	assert t.arr.len() == expected.len
	assert t.arr.entity_to_tag.len == expected.len
	assert t.arr.data.len >= expected.len
	for tag, x in expected {
		assert (t.arr.tag(x.e) or { 99 }) == u32(tag)
		assert (t.arr.entity(u32(tag)) or { ecs.Entity{} }) == x.e
		assert t.arr.get(u32(tag)) == x.d
	}
}

struct EntityData {
	e ecs.Entity
	d MockComponentData
}

fn test_empty_gpu_component_array() {
	t := component_test_data()
	t.check([])
}

fn test_push_onto_gpu_component_array() {
	mut t := component_test_data()
	t.arr.push(t.ea, t.da)
	t.check([EntityData{t.ea, t.da}])
	t.arr.push(t.eb, t.db)
	t.check([EntityData{t.ea, t.da}, EntityData{t.eb, t.db}])
	t.arr.push(t.ec, t.dc)
	t.check([EntityData{t.ea, t.da}, EntityData{t.eb, t.db}, EntityData{t.ec, t.dc}])
}

fn test_set_element_in_gpu_component_array() {
	mut t := component_test_data()
	t.arr.push(t.ea, t.da)
	t.arr.push(t.eb, t.db)
	t.arr.push(t.ec, t.dc)
	alt := MockComponentData{2222, 22222}
	t.arr.set(1, alt)
	t.check([EntityData{t.ea, t.da}, EntityData{t.eb, alt}, EntityData{t.ec, t.dc}])
}

fn test_remove_element_from_end_of_gpu_component_array() {
	mut t := component_test_data()
	t.arr.push(t.ea, t.da)
	t.arr.push(t.eb, t.db)
	t.arr.push(t.ec, t.dc)
	if _, _ := t.arr.remove(t.ec) {
		assert false, 'removing the last element displaces nothing'
	}
	t.check([EntityData{t.ea, t.da}, EntityData{t.eb, t.db}])
}

fn test_remove_element_from_start_of_gpu_component_array() {
	mut t := component_test_data()
	t.arr.push(t.ea, t.da)
	t.arr.push(t.eb, t.db)
	t.arr.push(t.ec, t.dc)
	e, tag := t.arr.remove(t.ea) or { panic('expected a displaced element') }
	assert e == t.ec && tag == 0
	t.check([EntityData{t.ec, t.dc}, EntityData{t.eb, t.db}])
}

fn test_round_buffer_size_up() {
	assert round_buffer_size_up(0) == 1
	assert round_buffer_size_up(1) == 1
	assert round_buffer_size_up(2) == 2 // 1.5^2 = 2.25
	assert round_buffer_size_up(3) == 3 // 1.5^3 = 3.375
	assert round_buffer_size_up(4) == 5 // 1.5^4 = 5.06
}

// --- radix sort and keys -----------------------------------------------

fn test_radix_sort_is_a_stable_sort() {
	rand.seed([u32(7), 11])
	mut keys := []u64{len: 500, init: rand.u64() >> u64(rand.intn(64) or { 0 })}
	for i in 0 .. 50 {
		keys[i * 3] = keys[0] // duplicates check stability
	}
	mut vals := []u32{len: keys.len, init: u32(index)}
	mut expected := []u32{len: keys.len, init: u32(index)}
	orig := keys.clone()
	expected.sort_with_compare(fn [orig] (a &u32, b &u32) int {
		ka, kb := orig[int(*a)], orig[int(*b)]
		if ka != kb {
			return if ka < kb { -1 } else { 1 }
		}
		return if *a < *b { -1 } else { 1 }
	})
	radix_sort_by_key(mut keys, mut vals)
	assert vals == expected
	for i in 1 .. keys.len {
		assert keys[i - 1] <= keys[i]
	}
}

fn test_batch_set_key_packing_and_float_keys() {
	k := pack_batch_set_key(513, 7, 300, 2, 3)
	assert batch_set_key_pipeline(k) == 513
	assert batch_set_key_draw_fn(k) == 7
	assert batch_set_key_material_slot(k) == 300
	assert pack_batch_set_key(1, 0, 0, 0, 0) > pack_batch_set_key(0, 255, 0xffff, 255, 255)
	vals := [f32(-10), -1.5, -0.0, 0.0, 0.25, 3, 1e9]
	for i in 1 .. vals.len {
		assert f32_sort_key(vals[i - 1]) <= f32_sort_key(vals[i])
	}
}

// --- render_phase/mod.rs: randomized binned phase ----------------------

// Port of `render_multidrawable_batch_set`: random adds and removes on a
// binned phase, checked against a simple model after each run.
fn test_binned_phase_random_operations() {
	rand.seed([u32(1), 2])
	for _ in 0 .. 64 {
		mut phase := BinnedRenderPhase{}
		mut model := map[u64]u64{} // entity → bin key
		ops := rand.intn(1024) or { 0 }
		for _ in 0 .. ops {
			id := u32(rand.intn(32) or { 0 })
			e := ent(id)
			if rand.intn(2) or { 0 } == 0 {
				bin := u64(rand.intn(8) or { 0 })
				phase.add(0, bin, e, e, id, .batchable_mesh)
				model[e.to_bits()] = bin
			} else {
				phase.remove(e)
				model.delete(e.to_bits())
			}
		}
		verify_binned_phase(phase, model)
	}
}

fn verify_binned_phase(phase BinnedRenderPhase, model map[u64]u64) {
	assert phase.entity_count() == model.len
	mut per_bin := map[u64]int{}
	for bits, bin in model {
		e := ecs.Entity.from_bits(bits)
		_, bk := phase.bin_of(e) or { panic('entity ${e} not binned') }
		assert bk == bin
		assert e in phase.bin_entities(0, bin, .batchable_mesh)
		per_bin[bin]++
	}
	// Empty bins are removed; the others hold exactly their entities.
	assert phase.bin_count() == per_bin.len
	for bin in 0 .. 8 {
		assert phase.bin_entities(0, u64(bin), .batchable_mesh).len == per_bin[u64(bin)]
	}
	// Every slot in the entity cache points back at its entity.
	for bits, c in phase.cached {
		assert phase.bins[int(c.bin)].main_entities[int(c.slot)].to_bits() == bits
	}
}

fn test_binned_phase_is_retained_and_sorted_by_keys() {
	mut p := BinnedRenderPhase{}
	p.add(pack_batch_set_key(2, 0, 0, 0, 0), 5, ent(1), ent(1), 0, .batchable_mesh)
	p.add(pack_batch_set_key(1, 0, 0, 0, 0), 9, ent(2), ent(2), 0, .batchable_mesh)
	p.add(pack_batch_set_key(1, 0, 0, 0, 0), 3, ent(3), ent(3), 0, .multidrawable_mesh)
	p.add(pack_batch_set_key(1, 0, 0, 0, 0), 3, ent(4), ent(4), 0, .unbatchable_mesh)
	p.sort()
	assert p.sorted_bins(.batchable_mesh).len == 3
	_, b0 := p.bin_keys(p.sorted_bins(.batchable_mesh)[0])
	_, b1 := p.bin_keys(p.sorted_bins(.batchable_mesh)[1])
	_, b2 := p.bin_keys(p.sorted_bins(.batchable_mesh)[2])
	assert [b0, b1, b2] == [u64(3), 9, 5]
	assert p.sorted_bins(.unbatchable_mesh).len == 1
	// Re-adding with the same keys keeps the bin; new keys move the entity.
	p.add(pack_batch_set_key(2, 0, 0, 0, 0), 5, ent(1), ent(1), 4, .batchable_mesh)
	assert p.order_ok
	p.add(pack_batch_set_key(2, 0, 0, 0, 0), 6, ent(1), ent(1), 4, .batchable_mesh)
	assert !p.order_ok
	assert p.bin_entities(pack_batch_set_key(2, 0, 0, 0, 0), 5, .batchable_mesh).len == 0
	assert p.bin_count() == 4
}

fn test_sorted_phase_retained_transient_and_sort() {
	mut p := SortedRenderPhase{}
	p.add_retained(PhaseItem{
		main_entity: ent(1)
		sort_key:    30
	})
	p.add_retained(PhaseItem{
		main_entity: ent(2)
		sort_key:    10
	})
	p.add_transient(PhaseItem{
		main_entity: ent(3)
		sort_key:    20
	})
	p.sort()
	assert p.order.map(p.items[int(it)].main_entity) == [ent(2), ent(3), ent(1)]
	p.prepare_for_new_frame()
	assert p.len() == 2 && !p.contains(ent(3))
	p.remove(ent(1))
	assert p.len() == 1 && p.contains(ent(2))
	mut it := p.get(ent(2)) or { panic('missing') }
	it.sort_key = 99
	assert p.items[0].sort_key == 99
}

// --- batching -----------------------------------------------------------

struct InstanceSource {
	skip u32 = 0xffff_ffff
}

fn (s &InstanceSource) write_binned_batch_data(e ecs.Entity, _ u32, mut out []u8) bool {
	if e.index_u32() == s.skip {
		return false
	}
	unsafe {
		mut p := &u32(out.data)
		p[0] = e.index_u32()
	}
	return true
}

fn (s &InstanceSource) write_sorted_batch_data(item &PhaseItem, mut out []u8) ?u64 {
	e := item.main_entity
	unsafe {
		mut p := &u32(out.data)
		p[0] = e.index_u32()
	}
	return u64(e.index_u32() / 10) // entities 10–19 merge, 20–29 merge, …
}

fn test_binned_batching_uniform_path_splits_at_batch_ends() {
	mut buf := GpuArrayBuffer.with_path(1024, .uniform_batch, 'test') // 4 per batch
	assert buf.batch_size == 4
	mut p := BinnedRenderPhase{}
	k := pack_batch_set_key(0, 0, 0, 0, 0)
	for i in 1 .. 7 {
		p.add(k, 1, ent(u32(i)), ent(u32(i)), 0, .batchable_mesh)
	}
	p.add(k, 2, ent(20), ent(20), 0, .unbatchable_mesh)
	p.add(k, 2, ent(21), ent(21), 0, .unbatchable_mesh)
	p.add(k, 3, ent(30), ent(30), 0, .non_mesh)
	p.sort()
	batch_and_prepare_binned_render_phase(mut p, mut buf, &InstanceSource{})
	assert buf.len() == 8
	assert buf.batch_count() == 2
	b := p.batches
	assert b.len == 5
	assert [b[0].instance_start, b[0].instance_end, b[0].extra_index] == [u32(0), 4, 0]
	assert [b[1].instance_start, b[1].instance_end, b[1].extra_index] == [u32(0), 2, 1]
	assert [b[2].instance_start, b[2].instance_end, b[2].extra_index] == [u32(2), 3, 1]
	assert [b[3].instance_start, b[3].instance_end, b[3].extra_index] == [u32(3), 4, 1]
	assert b[4].extra_index == no_extra_index
	// The element data went where the indices say.
	e := buf.element(GpuArrayBufferIndex{ index: 2, dynamic_offset: 1 })
	assert unsafe { *(&u32(e.data)) } == 20
	// A shader-fixed batch size; blocks start with the first-instance
	// header.
	mut fixed := GpuArrayBuffer.with_batch_size(16, .uniform_batch, 64, 'fixed')
	assert fixed.batch_size == 64 && fixed.block_size() == 16 + 64 * 16
	for i in 0 .. 65 {
		v := [u32(i), 0, 0, 0]!
		fixed.push(&v[0])
	}
	assert fixed.batch_count() == 2
	last := fixed.element(GpuArrayBufferIndex{ index: 0, dynamic_offset: 1 })
	assert unsafe { *(&u32(last.data)) } == 64
	assert fixed.data.len == 2 * fixed.block_size()
}

fn test_binned_batching_storage_path_one_draw_per_bin() {
	mut buf := GpuArrayBuffer.with_path(16, .storage, 'test')
	mut p := BinnedRenderPhase{}
	for i in 1 .. 7 {
		p.add(0, 1, ent(u32(i)), ent(u32(i)), 0, .batchable_mesh)
	}
	p.sort()
	batch_and_prepare_binned_render_phase(mut p, mut buf, &InstanceSource{
		skip: 3
	})
	assert buf.len() == 5
	assert p.batches.len == 1
	assert p.batches[0].instance_start == 0 && p.batches[0].instance_end == 5
	assert p.batches[0].extra_index == no_extra_index
	// A new frame refills the buffer from scratch.
	buf.clear()
	batch_and_prepare_binned_render_phase(mut p, mut buf, &InstanceSource{})
	assert buf.len() == 6 && p.batches.len == 1
}

fn test_sorted_batching_merges_neighbours() {
	mut buf := GpuArrayBuffer.with_path(16, .storage, 'test')
	mut p := SortedRenderPhase{}
	for i, id in [u32(10), 11, 12, 20, 13, 21, 22] {
		p.add_retained(PhaseItem{
			main_entity: ent(id)
			sort_key:    u64(i)
		})
	}
	p.sort()
	batch_and_prepare_sorted_render_phase(mut p, mut buf, &InstanceSource{})
	ranges := p.order.map(p.items[int(it)].batch_len())
	// 10,11,12 merge; 20 alone; 13 alone; 21,22 merge.
	assert ranges == [u32(3), 1, 1, 1, 1, 2, 1]
	mut drawn := []ecs.Entity{}
	mut i := 0
	for i < p.order.len {
		it := p.items[int(p.order[i])]
		drawn << it.main_entity
		i += int(it.batch_len())
	}
	assert drawn == [ent(10), ent(20), ent(13), ent(21)]
}

fn test_dirty_specializations() {
	mut d := DirtySpecializations{}
	d.mark_changed(ent(1))
	d.mark_changed(ent(5))
	d.mark_removed(ent(2))
	visible := [ent(1), ent(3), ent(4)]
	assert d.to_despecialize().len == 3
	assert d.to_dequeue(7, [ent(9)], visible).len == 4
	q := d.to_queue(7, [ent(3)], visible, [ent(3), ent(8)])
	assert q == [ent(3), ent(1), ent(8)] // ent(5) is not visible
	d.mark_view(7)
	assert d.must_wipe_specializations_for_view(7)
	assert d.to_queue(7, [], visible, []) == visible
	assert d.to_dequeue(7, [], visible) == visible
	d.expire_views([ViewKey(8)])
	assert !d.must_wipe_specializations_for_view(7)
	d.clear()
	assert d.to_despecialize().len == 0
}

// --- pipelines ----------------------------------------------------------

fn test_pipeline_descriptors_name_shader_variants() {
	a := RenderPipelineDescriptor{
		shader_module: '/shaders/x'
		shader_defs:   [shader.def_bool('A', true), shader.def_uint('N', 4)]
	}
	b := RenderPipelineDescriptor{
		shader_module: '/shaders/x'
		shader_defs:   [shader.def_uint('N', 4), shader.def_bool('A', true)]
	}
	c := RenderPipelineDescriptor{
		shader_module: '/shaders/x'
	}
	// Def order does not matter; defs and modules do.
	assert a.key() == b.key()
	assert a.key() != c.key()
	assert c.key() != RenderPipelineDescriptor{
		shader_module: '/shaders/y'
	}.key()
	// Without a render context the cache cannot make the shader.
	mut cache := PipelineCache{}
	id := cache.queue_render_pipeline(c)
	_, _ := cache.shader_for(cache.get_render_pipeline_descriptor(id)) or {
		assert err.msg() != ''
		return
	}
	assert false, 'no render context: no shader'
}

fn test_pipeline_descriptor_maps_onto_sokol() ! {
	layout := mesh.VertexBufferLayout{
		array_stride: 32
		attributes:   [
			mesh.VertexAttribute{
				format:          .float32x3
				offset:          0
				shader_location: 0
			},
			mesh.VertexAttribute{
				format:          .float32x3
				offset:          12
				shader_location: 1
			},
			mesh.VertexAttribute{
				format:          .float32x2
				offset:          24
				shader_location: 2
			},
		]
	}
	d := RenderPipelineDescriptor{
		label:         'mesh'
		shader:        sg.Shader{
			id: 5
		}
		vertex:        VertexState{
			buffers: [layout]
		}
		primitive:     PrimitiveState{
			index_format: .uint32
			cull_mode:    .back
		}
		depth_stencil: DepthStencilState{
			format:              .depth32_float
			depth_write_enabled: true
			depth_compare:       .greater_equal
		}
		multisample:   MultisampleState{
			count: 4
		}
		fragment:      FragmentState{
			targets: [
				ColorTargetState{
					format: .rgba16_float
					blend:  BlendState.alpha_blending()
				},
			]
		}
	}
	s := d.to_sg(d.shader)!
	assert s.shader.id == 5
	assert s.layout.buffers[0].stride == 32
	assert s.layout.attrs[1].offset == 12 && s.layout.attrs[2].format == .float2
	assert s.index_type == .uint32
	assert s.cull_mode == .back && s.face_winding == .ccw
	assert s.primitive_type == .triangles
	assert s.depth.pixel_format == .depth && s.depth.compare == .greater_equal
	assert s.depth.write_enabled
	assert !s.stencil.enabled
	assert s.sample_count == 4
	assert s.color_count == 1 && s.colors[0].pixel_format == .rgba16f
	assert s.colors[0].blend.enabled && s.colors[0].blend.src_factor_rgb == .src_alpha
	assert s.colors[0].write_mask == .rgba
	// Equal descriptors share a key; a different one does not.
	assert d.key() == RenderPipelineDescriptor{
		...d
	}.key()
	assert d.key() != RenderPipelineDescriptor{
		...d
		primitive: PrimitiveState{}
	}.key()
	// Gaps in attribute locations are padded with unused float reads of
	// buffer 0 (sokol needs contiguous slots); unsupported formats are errors.
	gap := RenderPipelineDescriptor{
		vertex: VertexState{
			buffers: [
				mesh.VertexBufferLayout{
					array_stride: 4
					attributes:   [
						mesh.VertexAttribute{
							format:          .float32
							shader_location: 1
						},
					]
				},
			]
		}
	}
	padded := gap.to_sg(sg.Shader{})!
	assert padded.layout.attrs[0].format == .float && padded.layout.attrs[0].buffer_index == 0
	assert padded.layout.attrs[0].offset == 0
	assert padded.layout.attrs[1].format == .float
	assert padded.layout.attrs[2].format == .invalid
	if _ := vertex_format(.unorm8x2) {
		assert false
	}
	depth_only := RenderPipelineDescriptor{}.to_sg(sg.Shader{})!
	assert depth_only.color_count == 0 && depth_only.depth.pixel_format == .none
}

// --- on sokol's dummy backend -------------------------------------------

const test_element_size = 64 // 64 elements per 4 KiB batch

fn dummy_shader_desc(_ sg.Backend) &sg.ShaderDesc {
	mut d := &sg.ShaderDesc{
		label: c'phase_test'
	}
	d.uniform_blocks[2] = C.sg_shader_uniform_block{
		stage: .vertex
		size:  u32(first_instance_header + uniform_batch_bytes)
	}
	return d
}

struct TestSpecializer {
	format TextureFormat
}

fn (s &TestSpecializer) specialize(key u64) !RenderPipelineDescriptor {
	mut cull := ?Face(none)
	if key & 1 == 1 {
		cull = .back
	}
	return RenderPipelineDescriptor{
		label:       'test_${key}'
		shader_desc: dummy_shader_desc
		vertex:      VertexState{
			buffers: [
				mesh.VertexBufferLayout{
					array_stride: 12
					attributes:   [
						mesh.VertexAttribute{
							format: .float32x3
						},
					]
				},
			]
		}
		primitive:   PrimitiveState{
			cull_mode: cull
		}
		fragment:    FragmentState{
			targets: [ColorTargetState{
				format: s.format
			}]
		}
	}
}

struct MeshSpecializer {
	inner TestSpecializer
}

fn (s &MeshSpecializer) specialize(key u64, _ &mesh.MeshVertexBufferLayout) !RenderPipelineDescriptor {
	return s.inner.specialize(key)!
}

struct DrawContext {
mut:
	cache  &PipelineCache  = unsafe { nil }
	buf    &GpuArrayBuffer = unsafe { nil }
	vb     sg.Buffer
	view   []u8 = []u8{len: 64}
	drawn  []ecs.Entity
	counts []u32
}

fn draw_test_item(mut pass TrackedRenderPass, _ ViewKey, item &PhaseItem, user voidptr) DrawResult {
	mut ctx := unsafe { &DrawContext(user) }
	if !set_item_pipeline(mut pass, ctx.cache, item) {
		return .skip
	}
	pass.set_vertex_buffer(0, ctx.vb, 0)
	// Block 0 is not declared by the shader: the pass drops it.
	pass.set_uniforms(0, ctx.view)
	ctx.buf.draw(mut pass, item, 0, 3)
	ctx.drawn << item.main_entity
	ctx.counts << item.batch_len()
	return .success
}

fn setup_dummy_device() {
	if !sg.is_valid() {
		desc := sg.default_desc()
		sg.setup(&desc)
	}
}

// One test owns the dummy device: pipeline cache, specialisers, phases,
// batching and the tracked pass together.
fn test_pipelines_phases_and_tracked_pass_on_dummy_device() ! {
	setup_dummy_device()
	mut cache := &PipelineCache{
		budget: 1
	}
	spec := TestSpecializer{
		format: .rgba8_unorm
	}
	mut pipelines := SpecializedRenderPipelines{}
	id0 := pipelines.specialize(mut cache, &spec, 0)!
	id1 := pipelines.specialize(mut cache, &spec, 1)!
	assert pipelines.specialize(mut cache, &spec, 0)! == id0
	assert id0 != id1 && pipelines.len() == 2
	// The same descriptor from a mesh specialiser shares the pipeline.
	mut mesh_pipelines := SpecializedMeshPipelines{}
	ml := mesh.MeshVertexBufferLayout{}
	assert mesh_pipelines.specialize(mut cache, &MeshSpecializer{spec}, 0, 0, &ml)! == id0
	assert cache.len() == 2
	// Not ready until processed; the budget makes one per call.
	if _ := cache.get_render_pipeline(id0) {
		assert false, 'not created before process_queue'
	}
	cache.process_queue()
	assert cache.get_render_pipeline_state(id0) == .ok
	assert cache.get_render_pipeline_state(id1) == .queued
	cache.block_on_render_pipeline(id1)
	assert cache.get_render_pipeline_state(id1) == .ok && cache.waiting_len() == 0
	assert cache.shaders.len == 1 // one shader for both pipelines
	// The shader declares uniform block 2 only.
	assert cache.uniform_blocks(id0) == 0b100 && cache.uniform_blocks(id1) == 0b100
	// A pipeline that cannot be made reports an error, not a panic.
	bad := cache.queue_render_pipeline(RenderPipelineDescriptor{
		label: 'no shader'
	})
	cache.process_queue()
	assert cache.get_render_pipeline_state(bad) == .err
	assert cache.get_render_pipeline_error(bad).contains('no shader')

	// A binned phase drawn through a registered draw function.
	mut phases := RenderPhases{}
	pid := phases.register_binned_phase('Opaque3d')
	assert phases.register_binned_phase('Opaque3d') == pid
	mut vp := phases.binned_phase(pid)
	mut buf := GpuArrayBuffer.with_path(test_element_size, .uniform_batch, 'instances')
	vb := create_buffer_with_data(.vertex, []u8{len: 36}, 'triangle')!
	mut dctx := &DrawContext{
		cache: cache
		buf:   buf
		vb:    vb.handle
	}
	draw_id := vp.draw_functions.add('draw_test', draw_test_item, dctx)
	view := ViewKey(42)
	vp.prepare_for_new_frame(view)
	mut phase := vp.get(view) or { panic('no phase') }
	k0 := pack_batch_set_key(id0, draw_id, 0, 0, 0)
	k1 := pack_batch_set_key(id1, draw_id, 0, 0, 0)
	kq := pack_batch_set_key(bad, draw_id, 0, 0, 0)
	for i in 0 .. 70 {
		phase.add(k0, 1, ent(u32(i + 1)), ent(u32(i + 1)), 0, .batchable_mesh)
	}
	phase.add(k0, 2, ent(100), ent(100), 0, .batchable_mesh)
	phase.add(k1, 1, ent(200), ent(200), 0, .batchable_mesh)
	phase.add(kq, 1, ent(300), ent(300), 0, .batchable_mesh) // skipped: pipeline failed
	phases.sort_phases()
	batch_and_prepare_binned_render_phase(mut phase, mut buf, &InstanceSource{})
	assert phase.batches.len == 5 // 64 + 6 split at the batch end, then 3 bins

	target := create_texture(TextureDescriptor{
		width:  4
		height: 4
		format: .rgba8_unorm
		usage:  TextureUsages{
			render_attachment: true
		}
	}, [])!
	mut pass_desc := sg.Pass{}
	pass_desc.attachments.colors[0] = target.attachment_view
	mut pass := TrackedRenderPass.begin(&pass_desc)
	phase.render(mut pass, view, &vp.draw_functions)!
	pass.end()
	sg.commit()

	assert dctx.drawn.len == 4
	assert dctx.counts == [u32(64), 6, 1, 1]
	st := pass.stats
	assert st.draws == 4
	// id0 is applied once for its three draws, then id1.
	assert st.pipelines == 2 && st.pipelines_skipped == 2
	// Batch 0, batch 1 (twice: the second time skipped), then batch 1
	// again after the pipeline change.
	assert st.bindings == 2 && st.bindings_skipped == 2
	// Uniform blocks: one per draw (batch 0 from 0, batch 1 from 0, 6 and
	// 7), each with a different first instance; block 0 never reaches sokol
	// (it would fail validation).
	assert st.uniforms == 4 && st.uniforms_skipped == 0

	// Bind groups: the same contents are not copied twice.
	g := BindGroup.new([BindGroupView{0, target.view}], [])
	assert g.id == BindGroup.new([BindGroupView{0, target.view}], []).id
	assert g.id != BindGroup.new([BindGroupView{1, target.view}], []).id

	target.destroy()
	vb.destroy()
	cache.destroy()
	assert cache.len() == 0
}

// --- plugin ---------------------------------------------------------------

fn test_phase_plugin_registers_and_sorts() {
	mut a := app.App.new()
	a.add_plugins(RenderPlugin{}) // adds PhasePlugin
	mut r := render_phases()
	id := r.register_sorted_phase('Transparent3d')
	mut vp := r.sorted_phase(id)
	vp.prepare_for_new_frame(1)
	mut p := vp.get(1) or { panic('no phase') }
	p.add_retained(PhaseItem{
		main_entity: ent(1)
		sort_key:    2
	})
	p.add_retained(PhaseItem{
		main_entity: ent(2)
		sort_key:    1
	})
	r.dirty.mark_changed(ent(1))
	a.update()
	assert p.order.map(p.items[int(it)].main_entity) == [ent(2), ent(1)]
	assert !r.dirty.is_changed(ent(1)) // cleared after the frame
	assert pipeline_cache().len() == 0
}
