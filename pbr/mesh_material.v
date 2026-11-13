@[has_globals]
module pbr

import hash.fnv1a
import volery.app
import volery.camera
import volery.ecs
import volery.extract
import volery.math
import volery.mesh
import volery.render
import volery.shader
import volery.transform
import log

// The mesh material pipeline (Bevy's `MeshRenderPlugin`, `MeshPipeline`,
// `MaterialPipeline` and the systems `extract_meshes`,
// `specialize_material_meshes`, `queue_material_meshes`,
// `batch_and_prepare_*_render_phase` and the `DrawMaterial` render
// commands), non-generic: every material type is reached through its
// `MaterialProperties`. Render state lives in one heap object, as in
// `volery.render` (type-keyed resources are unreliable across render
// closures on the pinned V).

// Phase names, as registered with `render.RenderPhases`.
pub const opaque_3d = 'Opaque3d'
pub const alpha_mask_3d = 'AlphaMask3d'
pub const transparent_3d = 'Transparent3d'

// RenderMeshInstance is a visible mesh entity as the render world sees it
// (Bevy's `RenderMeshInstance` and its material binding).
pub struct RenderMeshInstance {
pub:
	main_entity   ecs.Entity
	mesh_key      string
	transform     math.Affine3A
	material_type u16
	material_key  string
pub mut:
	material_slot u16
}

struct ViewData {
mut:
	visible     []ecs.Entity
	uniform     &ViewUniformData = unsafe { nil }
	key         MeshPipelineKey
	format      render.ViewTargetFormat
	rangefinder render.ViewRangefinder3d
	// phase of each queued entity: 0 opaque, 1 mask, 2 transparent.
	queued map[u64]u8
	// ready is set once the view was queued this frame.
	ready bool
}

// MeshMaterialState is the render world's mesh and material state.
@[heap]
pub struct MeshMaterialState {
pub mut:
	instances map[u64]RenderMeshInstance
	// slots are the prepared materials drawn this frame, by material slot
	// (the bind group index in batch set keys).
	slots       []PreparedMaterial
	slot_lookup map[string]u16
	views       map[u64]&ViewData
	pipelines   map[u64]render.CachedRenderPipelineId
	// uniform_blocks has a bit per uniform block slot the pipeline's
	// shader declares, by pipeline id: sokol rejects uniforms for
	// undeclared blocks.
	uniform_blocks map[u32]u8
	// luts has the tonemapping method of pipelines whose shader samples the
	// tonemapping LUT, by pipeline id.
	luts            map[u32]render.Tonemapping
	tonemapping_lut ?render.TonemappingLuts
	failed          map[u64]bool
	layouts         mesh.MeshVertexBufferLayouts
	layout_refs     map[string]mesh.MeshVertexBufferLayoutRef
	instance_buffer &render.GpuArrayBuffer = unsafe { nil }
	opaque_id       render.PhaseId
	mask_id         render.PhaseId
	transparent_id  render.PhaseId
	draw_fn         render.DrawFunctionId
	// view_uniform and globals_uniform hold the drawn view's uniform bytes
	// and the globals' until the draw.
	view_uniform    []u8
	globals_uniform []u8
mut:
	mesh3d  ecs.ComponentId
	gt      ecs.ComponentId
	visible ecs.ComponentId
	class   int
}

// mesh_material_state returns the app's mesh material state.
pub fn mesh_material_state() &MeshMaterialState {
	return unsafe { &MeshMaterialState(mesh_material_state_ptr) }
}

__global mesh_material_state_ptr = unsafe { nil }

// MeshMaterialPlugin adds the mesh material pipeline (Bevy's
// `MeshRenderPlugin` and `MaterialsPlugin`); `MaterialPlugin[M]` adds it.
pub struct MeshMaterialPlugin {}

// build adds mesh and image render assets, the phases, the extract,
// queue and prepare systems and the draw hook.
pub fn (p MeshMaterialPlugin) build(mut a app.App) {
	if !a.is_plugin_added[render.MeshRenderAssetPlugin]() {
		a.add_plugins(render.MeshRenderAssetPlugin{})
	}
	if !a.is_plugin_added[render.ImageRenderAssetPlugin]() {
		a.add_plugins(render.ImageRenderAssetPlugin{})
	}
	mut st := &MeshMaterialState{}
	mut w := a.world_mut()
	st.mesh3d = w.register_component[mesh.Mesh3d]()
	st.gt = w.register_component[transform.GlobalTransform]()
	st.visible = w.register_component[camera.VisibleEntities]()
	st.class = camera.visibility_class_id[mesh.Mesh3d]()
	mut phases := render.render_phases()
	st.opaque_id = phases.register_binned_phase(opaque_3d)
	st.mask_id = phases.register_binned_phase(alpha_mask_3d)
	st.transparent_id = phases.register_sorted_phase(transparent_3d)
	ptr := voidptr(st)
	st.draw_fn = phases.binned_phase(st.opaque_id).draw_functions.add('draw_material', draw_material,
		ptr)
	mut mask := phases.binned_phase(st.mask_id)
	mask.draw_functions.add('draw_material', draw_material, ptr)
	mut tr := phases.sorted_phase(st.transparent_id)
	tr.draw_functions.add('draw_material', draw_material, ptr)
	mesh_material_state_ptr = ptr
	mut ctx := render.context()
	ctx.add_view_hook(fn [ptr] (view &render.ExtractedView, mut ctx render.RenderContext) {
		draw_view(unsafe { &MeshMaterialState(ptr) }, view, mut ctx)
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractMeshMaterials{
		state: ptr
	}))
	sub.add_systems(render.render_schedule, ecs.system(QueueMeshMaterials{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.queue)))
	sub.add_systems(render.render_schedule, ecs.system(PrepareMeshUniforms{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.prepare)))
}

// ExtractMeshMaterials copies the visible mesh entities of every 3D view
// with their transform and material (Bevy's `extract_meshes_for_cpu_building`
// and `extract_mesh_materials`), through component ids.
struct ExtractMeshMaterials {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractMeshMaterials) run() ! {
	mut st := unsafe { &MeshMaterialState(s.state) }
	main := s.extract.get().main_world()
	ctx := render.context()
	st.instances.clear()
	mut live := map[u64]bool{}
	for v in ctx.views {
		if v.core != .core_3d {
			continue
		}
		vk := v.entity.to_bits()
		live[vk] = true
		mut vd := st.views[vk] or {
			d := &ViewData{
				uniform: &ViewUniformData{}
			}
			st.views[vk] = d
			d
		}
		vd.visible.clear()
		vd.ready = false
		vp := main.get_by_id(v.entity, st.visible) or { continue }
		ve := unsafe { &camera.VisibleEntities(vp) }
		for e in ve.get(st.class) {
			vd.visible << e
			k := e.to_bits()
			if k in st.instances {
				continue
			}
			mp := main.get_by_id(e, st.mesh3d) or { continue }
			m3 := unsafe { &mesh.Mesh3d(mp) }
			mut gt := transform.GlobalTransform{}
			if gp := main.get_by_id(e, st.gt) {
				gt = *unsafe { &transform.GlobalTransform(gp) }
			}
			for props in material_types {
				cp := main.get_by_id(e, props.component) or { continue }
				st.instances[k] = RenderMeshInstance{
					main_entity:   e
					mesh_key:      render.asset_key(m3.handle.id)
					transform:     gt.affine
					material_type: props.material_type
					material_key:  props.asset_key(cp)
				}
				break
			}
		}
	}
	// Views that are gone lose their phases.
	mut dead := []u64{}
	for k, _ in st.views {
		if k !in live {
			dead << k
		}
	}
	for k in dead {
		st.views.delete(k)
	}
}

// view_format is the pass a view's hooks draw into (the camera driver's
// rule in render/view_target.v: an rgba8 sRGB or, with `Hdr`, rgba16
// float main texture with the camera's MSAA and depth24/stencil8).
fn view_format(v &render.ExtractedView) render.ViewTargetFormat {
	// Set by render at extraction.
	return v.format
}

// QueueMeshMaterials specialises and queues every visible mesh into its
// material's phase (Bevy's `specialize_material_meshes` and
// `queue_material_meshes`). Bins persist between frames; entities no
// longer queued in a phase are removed from it.
struct QueueMeshMaterials {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s QueueMeshMaterials) run() ! {
	mut st := unsafe { &MeshMaterialState(s.state) }
	mut ctx := render.context()
	if !ctx.device.ready {
		return
	}
	mut phases := render.render_phases()
	meshes := render.render_assets[render.GpuMesh]()
	st.slots.clear()
	st.slot_lookup.clear()
	for v in ctx.views {
		vk := v.entity.to_bits()
		mut vd := st.views[vk] or { continue }
		vd.format = view_format(&v)
		// An orthographic projection has w_axis.w == 1 (Bevy's check).
		perspective := v.clip_from_view.w_axis.w != 1
		vd.key = MeshPipelineKey(u64(key_from_view(vd.format, perspective)) | u64(key_from_tonemapping(v.hdr,
			v.tonemapping, v.deband)))
		vd.rangefinder = render.ViewRangefinder3d.from_world_from_view(math.affine3a_from_mat4(v.world_from_view))
		unsafe {
			*vd.uniform = view_uniform(&v, ctx.globals.frame_count)
			vd.uniform.set_color_grading(&v.grading)
		}
		mut opaque := phases.binned_phase(st.opaque_id)
		mut mask := phases.binned_phase(st.mask_id)
		mut transparent := phases.sorted_phase(st.transparent_id)
		view_key := render.ViewKey(vk)
		opaque.prepare_for_new_frame(view_key)
		mask.prepare_for_new_frame(view_key)
		transparent.prepare_for_new_frame(view_key)
		mut op := opaque.get(view_key) or { continue }
		mut mp := mask.get(view_key) or { continue }
		mut tp := transparent.get(view_key) or { continue }
		mut queued := map[u64]u8{}
		for e in vd.visible {
			k := e.to_bits()
			mut inst := st.instances[k] or { continue }
			props := material_properties(inst.material_type)
			pm := props.get_prepared(inst.material_key) or { continue }
			gm := meshes.get_by_key(inst.mesh_key) or { continue }
			pip := st.specialize(mut ctx, vd.key, &inst, &gm, &pm) or { continue }
			slot := st.material_slot(inst.material_type, inst.material_key, pm)
			inst.material_slot = slot
			st.instances[k] = inst
			match pm.phase() {
				.opaque, .alpha_mask {
					bsk := render.pack_batch_set_key(pip, st.draw_fn, slot, 0, 0)
					bin := fnv1a.sum64_string(inst.mesh_key)
					if pm.phase() == .opaque {
						op.add(bsk, bin, e, e, 0, .batchable_mesh)
						queued[k] = 0
					} else {
						mp.add(bsk, bin, e, e, 0, .batchable_mesh)
						queued[k] = 1
					}
				}
				else {
					tp.add_transient(render.PhaseItem{
						entity:      e
						main_entity: e
						pipeline:    pip
						draw_fn:     st.draw_fn
						sort_key:    u64(render.f32_sort_key(vd.rangefinder.distance(inst.transform.translation.to_vec3())))
					})
					queued[k] = 2
				}
			}
		}
		// Sweep: entities binned last frame that are not in the same phase now.
		for k, ph in vd.queued {
			now := queued[k] or { 255 }
			if now == ph {
				continue
			}
			e := ecs.Entity.from_bits(k)
			if ph == 0 {
				op.remove(e)
			} else if ph == 1 {
				mp.remove(e)
			}
		}
		vd.queued = queued.move()
		vd.ready = true
	}
}

// material_slot returns the frame's slot of a prepared material.
fn (mut st MeshMaterialState) material_slot(material_type u16, key string, pm PreparedMaterial) u16 {
	k := '${material_type}:${key}'
	if s := st.slot_lookup[k] {
		return s
	}
	s := u16(st.slots.len)
	st.slots << pm
	st.slot_lookup[k] = s
	return s
}

// vertex attributes the mesh pipeline reads, at Bevy's shader locations.
const mesh_attributes = [
	mesh.attribute_position,
	mesh.attribute_normal,
	mesh.attribute_uv_0,
	mesh.attribute_uv_1,
	mesh.attribute_tangent,
	mesh.attribute_color,
]

const mesh_attribute_defs = ['VERTEX_POSITIONS', 'VERTEX_NORMALS', 'VERTEX_UVS_A', 'VERTEX_UVS_B',
	'VERTEX_TANGENTS', 'VERTEX_COLORS']

// specialize returns the pipeline of a mesh with a material in a view
// (Bevy's `MeshPipeline::specialize` followed by
// `MaterialPipeline::specialize`), queueing it the first time.
fn (mut st MeshMaterialState) specialize(mut ctx render.RenderContext, view_key MeshPipelineKey, inst &RenderMeshInstance, gm &render.GpuMesh, pm &PreparedMaterial) ?render.CachedRenderPipelineId {
	index := if _ := gm.index_buffer { ?mesh.IndexFormat(gm.index_format) } else { none }
	key := MeshPipelineKey(u64(view_key) | u64(key_from_primitive_topology_and_index(gm.topology,
		index)) | u64(key_from_alpha_mode(pm.alpha_mode)))
	mut layout_ref := st.layout_refs[inst.mesh_key] or {
		r := st.layouts.insert(gm.layout)
		st.layout_refs[inst.mesh_key] = r
		r
	}
	mut defs_text := ''
	for d in pm.shader_defs {
		defs_text += d.str() + ','
	}
	for a in pm.vertex_attributes {
		defs_text += '@${a.id}:${a.shader_location},'
	}
	h := fnv1a.sum64_string('${u64(key)}|${layout_ref}|${inst.material_type}|${pm.key}|${defs_text}')
	if id := st.pipelines[h] {
		return id
	}
	if st.failed[h] {
		return none
	}
	desc := st.pipeline_descriptor(mut ctx, key, st.layouts.get(layout_ref), pm) or {
		log.error('pipeline for material ${material_properties(inst.material_type).name}: ${err}')
		st.failed[h] = true
		return none
	}
	mut phases := render.render_phases()
	id := phases.pipeline_cache.queue_render_pipeline(desc.desc)
	st.pipelines[h] = id
	st.uniform_blocks[u32(id)] = desc.uniform_blocks
	if m := key.tonemapping() {
		if desc.samples_lut {
			st.luts[u32(id)] = m
			if _ := st.tonemapping_lut {
			} else {
				// Created here, outside any pass.
				st.tonemapping_lut = ctx.tonemapping_luts() or {
					log.error(err.msg())
					return id
				}
			}
		}
	}
	return id
}

struct MaterialPipeline {
	desc           render.RenderPipelineDescriptor
	uniform_blocks u8
	samples_lut    bool
}

fn (st &MeshMaterialState) pipeline_descriptor(mut ctx render.RenderContext, key MeshPipelineKey, layout &mesh.MeshVertexBufferLayout, pm &PreparedMaterial) !MaterialPipeline {
	props := material_properties(pm.material_type)
	mut defs := []shader.ShaderDefVal{}
	mut descriptors := []mesh.VertexAttributeDescriptor{}
	for i, attr in mesh_attributes {
		if layout.contains(attr.id) {
			defs << shader.def_bool(mesh_attribute_defs[i], true)
			descriptors << attr.at_shader_location(u32(i))
		}
	}
	if key.has(mesh_key_may_discard) {
		defs << shader.def_bool('MAY_DISCARD', true)
	}
	// In-shader tonemapping (Bevy's `MeshPipeline::specialize`): LDR views
	// tonemap in their mesh shaders.
	if m := key.tonemapping() {
		defs << render.tonemap_in_shader_defs(false, m, key.has(mesh_key_deband_dither))
	}
	if pm.vertex_attributes.len > 0 {
		// The material's `specialize` chose the vertex attributes (Bevy's
		// `descriptor.vertex.buffers` override); the mesh defs stay.
		descriptors = pm.vertex_attributes.clone()
	}
	defs << pm.shader_defs
	dialect := ctx.shader_dialect() or { return error('no shader dialect') }
	if dialect == .glsl410 {
		// Bevy adds the uniform-batch size from the device limits; it
		// matches shaders/variants.manifest.
		defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
	}
	shd := ctx.cached_shader(props.shader_module, defs)!
	variant := ctx.shader_variant(props.shader_module, defs)!
	mut ubs := u8(0)
	for ub in variant.uniform_blocks {
		ubs |= u8(1) << ub.slot
	}
	samples_lut := variant.views.any(it.slot == render.tonemapping_lut_view_slot)
	vb := layout.get_layout(descriptors)!
	blend := key.blend()
	transparent := blend == mesh_key_blend_alpha || blend == mesh_key_blend_premultiplied_alpha
		|| blend == mesh_key_blend_multiply
	blend_state := match blend {
		mesh_key_blend_alpha { ?render.BlendState(render.BlendState.alpha_blending()) }
		mesh_key_blend_premultiplied_alpha {
			?render.BlendState(render.BlendState.premultiplied_alpha_blending())
		}
		mesh_key_blend_multiply {
			?render.BlendState(render.BlendState{
				color: render.BlendComponent{
					src_factor: .dst
					dst_factor: .one_minus_src_alpha
				}
				alpha: render.BlendComponent{
					src_factor: .one
					dst_factor: .one_minus_src_alpha
				}
			})
		}
		else { none }
	}
	mut depth := ?render.DepthStencilState(none)
	if f := key.depth_format() {
		depth = render.DepthStencilState{
			format:              f
			depth_write_enabled: !transparent
			// Reverse-Z (Bevy's `CompareFunction::GreaterEqual`).
			depth_compare:       .greater_equal
		}
	}
	return MaterialPipeline{
		uniform_blocks: ubs
		samples_lut:    samples_lut
		desc:           render.RenderPipelineDescriptor{
			label:         'material_${props.name}'
			shader:        shd
			vertex:        render.VertexState{
				buffers: [vb]
			}
			primitive:     render.PrimitiveState{
				topology:     key.primitive_topology()
				index_format: key.index_format()
				cull_mode:    render.Face.back
			}
			depth_stencil: depth
			multisample:   render.MultisampleState{
				count:                     key.msaa_samples()
				alpha_to_coverage_enabled: key.blend() == mesh_key_blend_alpha_to_coverage
			}
			fragment:      render.FragmentState{
				targets: [
					render.ColorTargetState{
						format: key.target_format()
						blend:  blend_state
					},
				]
			}
		}
	}
}

// PrepareMeshUniforms batches every view's phases into the mesh uniform
// buffer and uploads it once (Bevy's CPU `batch_and_prepare_*_render_phase`
// and `write_batched_instance_buffer`).
struct PrepareMeshUniforms {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareMeshUniforms) run() ! {
	mut st := unsafe { &MeshMaterialState(s.state) }
	ctx := render.context()
	if !ctx.device.ready {
		return
	}
	if isnil(st.instance_buffer) {
		st.instance_buffer = new_mesh_uniform_buffer()
	}
	mut buf := st.instance_buffer
	buf.clear()
	phases := render.render_phases()
	for vk, _ in st.views {
		view_key := render.ViewKey(vk)
		if mut op := phases.binned_phase(st.opaque_id).get(view_key) {
			render.batch_and_prepare_binned_render_phase(mut op, mut buf, st)
		}
		if mut mp := phases.binned_phase(st.mask_id).get(view_key) {
			render.batch_and_prepare_binned_render_phase(mut mp, mut buf, st)
		}
		if mut tp := phases.sorted_phase(st.transparent_id).get(view_key) {
			render.batch_and_prepare_sorted_render_phase(mut tp, mut buf, st)
		}
	}
	render.write_batched_instance_buffer(mut buf)!
}

// new_mesh_uniform_buffer makes the mesh uniform buffer on the backend's
// instance path; uniform batches hold the shaders' 64 meshes.
fn new_mesh_uniform_buffer() &render.GpuArrayBuffer {
	path := render.instance_path()
	if path == .storage {
		return render.GpuArrayBuffer.with_path(mesh_uniform_size, .storage, 'mesh_uniforms')
	}
	return render.GpuArrayBuffer.with_batch_size(mesh_uniform_size, path, 64, 'mesh_uniforms')
}

fn (st &MeshMaterialState) write_uniform(main_entity ecs.Entity, mut out []u8) bool {
	inst := st.instances[main_entity.to_bits()] or { return false }
	u := MeshUniform.new(inst.transform, inst.transform, inst.material_slot)
	unsafe { vmemcpy(out.data, &u, mesh_uniform_size) }
	return true
}

// write_binned_batch_data fills one mesh uniform (binned phases).
pub fn (st &MeshMaterialState) write_binned_batch_data(main_entity ecs.Entity, _ u32, mut out []u8) bool {
	return st.write_uniform(main_entity, mut out)
}

// write_sorted_batch_data fills one mesh uniform (sorted phases); items
// with the same mesh and material merge into one draw.
pub fn (st &MeshMaterialState) write_sorted_batch_data(item &render.PhaseItem, mut out []u8) ?u64 {
	if !st.write_uniform(item.main_entity, mut out) {
		return none
	}
	inst := st.instances[item.main_entity.to_bits()] or { return none }
	return fnv1a.sum64_string('${inst.mesh_key}|${inst.material_type}|${inst.material_key}')
}

// draw_view draws a view's opaque, alpha-mask and transparent phases (the
// main opaque and transparent passes of Bevy's `Core3d`), as a view hook
// inside the view's pass.
fn draw_view(st &MeshMaterialState, view &render.ExtractedView, mut ctx render.RenderContext) {
	vk := view.entity.to_bits()
	vd := st.views[vk] or { return }
	if vd.ready && view.format != vd.format {
		// The camera driver changed its target rule; pipelines would not
		// match the pass.
		log.error('view ${view.entity}: pass format ${view.format} differs from the queued ${vd.format}')
		return
	}
	if !vd.ready {
		return // not queued this frame (the device came up this frame)
	}
	mut pass := render.TrackedRenderPass{}
	mut stm := unsafe { st }
	stm.view_uniform = vd.uniform.bytes()
	stm.globals_uniform = ctx.globals.bytes()
	phases := render.render_phases()
	view_key := render.ViewKey(vk)
	ob := phases.binned_phase(st.opaque_id)
	if p := ob.get(view_key) {
		p.render(mut pass, view_key, &ob.draw_functions) or { log.error(err.msg()) }
	}
	mb := phases.binned_phase(st.mask_id)
	if p := mb.get(view_key) {
		p.render(mut pass, view_key, &mb.draw_functions) or { log.error(err.msg()) }
	}
	ts := phases.sorted_phase(st.transparent_id)
	if p := ts.get(view_key) {
		p.render(mut pass, view_key, &ts.draw_functions) or { log.error(err.msg()) }
	}
}

// draw_material draws one phase item: pipeline, material bind group and
// uniforms, mesh buffers and mesh uniforms (Bevy's `DrawMaterial`:
// `SetItemPipeline`, `SetMeshViewBindGroup`, `SetMeshBindGroup`,
// `SetMaterialBindGroup`, `DrawMesh`).
fn draw_material(mut pass render.TrackedRenderPass, _ render.ViewKey, item &render.PhaseItem, user voidptr) render.DrawResult {
	mut st := unsafe { &MeshMaterialState(user) }
	inst := st.instances[item.main_entity.to_bits()] or { return .skip }
	if !render.set_item_pipeline(mut pass, render.pipeline_cache(), item) {
		return .skip
	}
	if int(inst.material_slot) >= st.slots.len {
		return .skip
	}
	pm := &st.slots[int(inst.material_slot)]
	gm := render.render_assets[render.GpuMesh]().get_by_key(inst.mesh_key) or { return .skip }
	ubs := st.uniform_blocks[u32(item.pipeline)] or { u8(0) }
	if ubs & (u8(1) << shader.ub_view) != 0 {
		pass.set_uniforms(shader.ub_view, st.view_uniform)
	}
	if ubs & (u8(1) << shader.ub_globals) != 0 {
		pass.set_uniforms(shader.ub_globals, st.globals_uniform)
	}
	pass.set_bind_group(3, &pm.bind_group)
	if method := st.luts[u32(item.pipeline)] {
		// The tonemapping LUT of the view's method (Bevy binds it in the
		// mesh view bind group).
		if luts := st.tonemapping_lut {
			pass.set_view(render.tonemapping_lut_view_slot, luts.texture(method).view)
			pass.set_sampler(render.tonemapping_lut_sampler_slot, luts.sampler.handle)
		}
	}
	for u in pm.uniforms {
		if ubs & (u8(1) << u.binding) != 0 {
			pass.set_uniforms(u.binding, u.bytes)
		}
	}
	pass.set_vertex_buffer(0, gm.vertex_buffer.handle, 0)
	if ib := gm.index_buffer {
		pass.set_index_buffer(ib.handle, 0)
	}
	n := int(item.batch_len())
	if n == 0 {
		return .skip
	}
	// The first instance goes through the uniform block on every backend
	// (with the batch on the uniform path) and the draw starts at instance
	// 0: sokol rejects a base instance for pipelines without per-instance
	// vertex buffers.
	mut buf := st.instance_buffer
	buf.bind(mut pass, item.batch_start, item.extra_index)
	pass.draw(0, gm.element_count(), n)
	return .success
}
