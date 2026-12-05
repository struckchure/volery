@[has_globals]
module pbr

import log
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader

struct ShadowViewSnapshot {
	requests []ShadowRequest
	layers   camera.RenderLayers
}

struct ShadowView {
mut:
	target  ?render.DepthArray
	uniform ShadowUniform
	bytes   []u8
	ready   bool
}

struct ShadowDraw {
	mesh        AuxiliaryMesh
	pipeline    render.CachedRenderPipelineId
	alpha       ShadowAlphaUniform
	texture_key string
}

// std140, as the shader's ShadowClip: clip_from_local, options,
// clip_from_world (skinned), deform (skin offset, morph descriptor bits).
struct ShadowClipUniform {
	clip            [16]f32
	options         [4]f32
	clip_from_world [16]f32
	deform          [4]f32
}

// deform_row packs a mesh's skin offset and morph descriptor as float bits.
fn deform_row(m &AuxiliaryMesh) [4]f32 {
	return [f32_bits(m.skin_index), f32_bits(m.morph_index), f32(0), f32(0)]!
}

struct ShadowAlphaUniform {
	options [4]f32
	row0    [4]f32
	row1    [4]f32
}

// ShadowState owns auxiliary snapshots and shadow attachments, never a device,
// mesh/image upload store, shader store, pipeline cache or frame submission.
@[heap]
pub struct ShadowState {
	context voidptr
	ids     ShadowExtractIds
mut:
	meshes    []AuxiliaryMesh
	snapshots map[u64]ShadowViewSnapshot
	views     map[u64]&ShadowView
	draws     []ShadowDraw
	// pipelines caches each draw's pipeline by `aux_pipeline_key`.
	pipelines map[u64]render.CachedRenderPipelineId
	sampler   ?render.Sampler
	// skin_morph holds the joint matrices and morph weights of every
	// auxiliary mesh this frame, for shadows and prepasses alike (they may
	// be off-screen, so the forward pass's buffers do not cover them).
	skin_morph &SkinMorphData = &SkinMorphData{
		track_previous: true
	}
}

__global shadow_state_ptr = unsafe { nil }

// shadow_state returns the auxiliary/shadow owner for the current context only,
// rejecting a stale global pointer left by a previous application's context.
pub fn shadow_state() ?&ShadowState {
	if shadow_state_ptr == unsafe { nil } { return none }
	st := unsafe { &ShadowState(shadow_state_ptr) }
	if st.context != voidptr(render.context()) { return none }
	return st
}

// auxiliary_meshes borrows this frame's extracted ALL-mesh CPU snapshot.
pub fn (st &ShadowState) auxiliary_meshes() []AuxiliaryMesh {
	return st.meshes
}

pub struct ShadowPlugin {}

// build registers shared auxiliary extraction, canonical pipeline preparation,
// an outside-pass shadow hook and cleanup before the device is destroyed.
pub fn (p ShadowPlugin) build(mut a app.App) {
	mut world := a.world_mut()
	st := &ShadowState{
		context: voidptr(render.context())
		ids:     register_shadow_ids(mut world)
	}
	ptr := voidptr(st)
	shadow_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &ShadowState(ptr) }
		state.destroy()
	})
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut state := unsafe { &ShadowState(ptr) }
		state.render_view(view, mut ctx)!
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractShadows{ state: ptr }).after(ecs.system_set[ExtractPhysicalLighting]()))
	sub.add_systems(render.render_schedule, ecs.system(PrepareShadows{ state: ptr }).in_set(ecs.set(render.RenderSystems.prepare_views)))
}

struct ExtractShadows {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractShadows) run() ! {
	mut st := unsafe { &ShadowState(s.state) }
	main := s.extract.get().main_world()
	snapshot_auxiliary_meshes_into(main, st.ids.auxiliary, mut st.meshes)
	mut sm := st.skin_morph
	sm.clear()
	sm.init(main)
	for i, m in st.meshes {
		st.meshes[i] = AuxiliaryMesh{
			...m
			skin_index:  sm.extract_skin(main, m.entity)
			morph_index: sm.extract_morph(main, m.entity, m.mesh_key)
		}
	}
	st.snapshots.clear()
	for _, mut view in st.views { view.ready = false }
	lighting := physical_lighting_state() or { return }
	for view in render.context().views {
		if view.core != .core_3d { continue }
		physical := lighting.snapshot(render.ViewKey(view.entity.to_bits())) or { continue }
		requests := snapshot_shadow_requests(main, st.ids, view.entity, physical.lights) or {
			log.error(err.msg())
			continue
		}
		mut layers := camera.RenderLayers{}
		if p := main.get_by_id(view.entity, st.ids.physical.layers) {
			layers = unsafe { *&camera.RenderLayers(p) }
		}
		st.snapshots[view.entity.to_bits()] = ShadowViewSnapshot{requests, layers}
	}
}

struct PrepareShadows {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareShadows) run() ! {
	mut st := unsafe { &ShadowState(s.state) }
	if !render.context().device.ready { return }
	mut dead := []u64{}
	for key, _ in st.views {
		if key !in st.snapshots { dead << key }
	}
	for key in dead {
		view := st.views[key] or { continue }
		if target := view.target { target.destroy() }
		st.views.delete(key)
	}
	st.draws.clear()
	st.skin_morph.upload()!
	meshes := render.render_assets[render.GpuMesh]()
	mut cache := render.pipeline_cache()
	for mesh in st.meshes {
		if !mesh.casts_shadows { continue }
		mut requested := false
		for _, snapshot in st.snapshots {
			if !mesh.layers.intersects(&snapshot.layers) { continue }
			for request in snapshot.requests {
				if mesh.layers.intersects(&request.layers) {
					requested = true
					break
				}
			}
			if requested { break }
		}
		if !requested { continue }
		gpu := meshes.get_by_key(mesh.mesh_key) or { continue }
		pkey := aux_pipeline_key(&gpu, &mesh, 0)
		pipeline := st.pipelines[pkey] or {
			id := cache.queue_render_pipeline(shadow_pipeline_descriptor(&gpu, &mesh)!)
			st.pipelines[pkey] = id
			id
		}
		st.draws << ShadowDraw{
			mesh:        mesh
			pipeline:    pipeline
			alpha:       shadow_alpha_uniform(&mesh.material)
			texture_key: if t := mesh.material.base_color_texture {
				render.asset_key(t.handle.id)
			} else {
				''
			}
		}
	}
}

// Layout is selected from canonical GpuMesh attribute IDs, never a hard-coded
// repacked shadow vertex buffer. Missing UVs/color use shader constants.
fn shadow_pipeline_descriptor(gpu &render.GpuMesh, draw &AuxiliaryMesh) !render.RenderPipelineDescriptor {
	mut attributes := [mesh.attribute_position.at_shader_location(0)]
	mut defs := []shader.ShaderDefVal{}
	for pair in [
		mesh.attribute_uv_0,
		mesh.attribute_uv_1,
		mesh.attribute_color,
	] {
		if gpu.layout.contains(pair.id) {
			attributes << pair.at_shader_location(u32(attributes.len))
			name := if pair.id == mesh.attribute_uv_0.id {
				'VERTEX_UVS_A'
			} else if pair.id == mesh.attribute_uv_1.id {
				'VERTEX_UVS_B'
			} else {
				'VERTEX_COLORS'
			}
			defs << shader.def_bool(name, true)
		}
	}
	append_deform_attributes(gpu, mut attributes, mut defs)
	// A textured mask must have its requested UV set, not an accidental UV0.
	if t := draw.material.base_color_texture {
		if draw.material.alpha_mode.may_discard(1) {
			required := if t.channel == .uv1 {
				mesh.attribute_uv_1.id
			} else {
				mesh.attribute_uv_0.id
			}
			if !gpu.layout.contains(required) {
				return error('shadow: alpha mask texture requires its selected mesh UV attribute')
			}
		}
	}
	cull := match draw.material.cull_mode {
		.back { ?render.Face(.back) }
		.front { ?render.Face(.front) }
		.none { none }
	}
	return render.RenderPipelineDescriptor{
		label:         'shadow_depth'
		shader_module: 'pbr::render::shadow'
		shader_defs:   defs
		vertex:        render.VertexState{ buffers: [gpu.layout.get_layout(attributes)!] }
		primitive:     render.PrimitiveState{
			topology:     gpu.topology
			index_format: if _ := gpu.index_buffer {
				?mesh.IndexFormat(gpu.index_format)
			} else {
				none
			}
			front_face:   if draw.world_from_local.matrix3.determinant() < 0 { .cw } else { .ccw }
			cull_mode:    cull
		}
		depth_stencil: render.DepthStencilState{
			format:              .depth32_float
			depth_write_enabled: true
			depth_compare:       .greater_equal
		}
	}
}

fn shadow_alpha_uniform(m &StandardMaterial) ShadowAlphaUniform {
	mut transform := m.uv_transform
	mut channel := UvChannel.uv0
	if t := m.base_color_texture {
		transform = transform * t.transform
		channel = t.channel
	}
	tr := transform.to_cols_array()
	return ShadowAlphaUniform{
		options: [m.alpha_cutoff, m.base_color.to_linear().alpha,
			if m.alpha_mode.may_discard(1) { f32(1) } else { f32(0) }, f32(channel)]!
		row0:    [tr[0], tr[2], tr[4], 0]!
		row1:    [tr[1], tr[3], tr[5], 0]!
	}
}

fn (mut st ShadowState) render_view(view &render.ExtractedView, mut ctx render.RenderContext) ! {
	if view.core != .core_3d { return }
	key := view.entity.to_bits()
	snapshot := st.snapshots[key] or { return }
	mut state := st.views[key] or {
		entry := &ShadowView{}
		st.views[key] = entry
		entry
	}
	state.ready = false
	mut plan := plan_shadows(view, snapshot.requests)!
	// A valid cleared fallback is still required for fixed-superset receivers.
	count := if plan.count == 0 { 1 } else { plan.count }
	if old := state.target {
		if old.layers.len != count || old.texture.descriptor.width != plan.size {
			next := render.create_depth_array(plan.size, count)!
			old.destroy()
			state.target = next
		}
	} else {
		state.target = render.create_depth_array(plan.size, count)!
	}
	if st.sampler == none {
		st.sampler = render.create_sampler(render.SamplerDescriptor{ compare: .greater_equal })!
	}
	target := state.target or { return error('shadow: missing depth target') }
	for layer in 0 .. count {
		mut pass := target.begin_layer(layer)!
		if layer < plan.count {
			st.draw_layer(mut pass, &plan, layer, snapshot.layers, view.world_position, mut ctx) or {
				pass.end()
				return err
			}
		}
		pass.end()
	}
	state.uniform = plan.uniform
	state.bytes = state.uniform.bytes().clone()
	state.ready = true
}

fn (st &ShadowState) draw_layer(mut pass render.TrackedRenderPass, plan &ShadowPlan, layer int, view_layers camera.RenderLayers, view_position math.Vec3, mut ctx render.RenderContext) ! {
	fallback := ctx.fallback or { return error('shadow: canonical fallback image unavailable') }
	meshes := render.render_assets[render.GpuMesh]()
	images := render.render_assets[render.GpuImage]()
	for draw in st.draws {
		if !draw.mesh.layers.intersects(&view_layers) || !draw.mesh.layers.intersects(&plan.caster_layers[layer]) {
			continue
		}
		// Visibility ranges are measured from the view's camera (Bevy's
		// `VisibleEntityRanges` for the camera the shadow views belong to).
		if !draw.mesh.in_visibility_range(view_position) {
			continue
		}
		gpu := meshes.get_by_key(draw.mesh.mesh_key) or { continue }
		// Bevy's SetItemPipeline: an item whose pipeline is not ready is skipped.
		if !pass.set_cached_pipeline(render.pipeline_cache(), draw.pipeline) {
			continue
		}
		mut texture := fallback.d2.view
		mut sampler := fallback.sampler.handle
		if draw.texture_key != '' && draw.mesh.material.alpha_mode.may_discard(1) {
			image := images.get_by_key(draw.texture_key) or {
				return error('shadow: alpha mask image not prepared')
			}
			texture = image.texture.view
			sampler = image.sampler.handle
		}
		pass.set_view(20, texture)
		pass.set_sampler(6, sampler)
		clip := ShadowClipUniform{
			clip:            (plan.uniform.matrices[layer] * math.mat4_from_affine3a(draw.mesh.world_from_local)).to_cols_array()
			options:         [if plan.directional[layer] { f32(1) } else { f32(0) }, 0, 0, 0]!
			clip_from_world: plan.uniform.matrices[layer].to_cols_array()
			deform:          deform_row(&draw.mesh)
		}
		st.skin_morph.bind(mut pass, &gpu)
		pass.set_uniforms(0, unsafe { (&u8(&clip)).vbytes(int(sizeof(ShadowClipUniform))) })
		pass.set_uniforms(3, unsafe { (&u8(&draw.alpha)).vbytes(int(sizeof(ShadowAlphaUniform))) })
		pass.set_vertex_buffer(0, gpu.vertex_buffer.handle, 0)
		if index := gpu.index_buffer { pass.set_index_buffer(index.handle, 0) }
		pass.draw(0, gpu.element_count(), 1)
	}
}

// bind_shadows binds the ready camera's UB4 metadata and comparison depth array.
// It performs no allocation, pass creation or submission inside the main pass.
pub fn bind_shadows(key render.ViewKey, mut pass render.TrackedRenderPass) render.DrawResult {
	st := shadow_state() or { return .skip }
	view := st.views[u64(key)] or { return .skip }
	if !view.ready { return .skip }
	target := view.target or { return .skip }
	sampler := st.sampler or { return .skip }
	pass.set_uniforms(shadow_uniform_slot, view.bytes)
	pass.set_view(shadow_view_slot, target.texture.view)
	pass.set_sampler(shadow_sampler_slot, sampler.handle)
	return .success
}

// destroy releases shadow attachments and sampler while the device is alive.
// Canonical mesh/image render assets and the pipeline cache retain their owners.
pub fn (mut st ShadowState) destroy() {
	for _, view in st.views {
		if target := view.target { target.destroy() }
	}
	if sampler := st.sampler { sampler.destroy() }
	st.views.clear()
	st.snapshots.clear()
	st.meshes.clear()
	st.draws.clear()
	st.pipelines.clear()
	st.sampler = none
	mut sm := st.skin_morph
	sm.release()
}

// append_deform_attributes adds the joint attributes and the SKINNED /
// MORPH_TARGETS defs for an auxiliary (shadow or prepass) pipeline, with
// SKINS_USE_UNIFORM_BUFFERS on GL 4.1.
fn append_deform_attributes(gpu &render.GpuMesh, mut attributes []mesh.VertexAttributeDescriptor, mut defs []shader.ShaderDefVal) {
	skinned := skinned_layout(&gpu.layout)
	morphed := gpu.morph_targets != none
	if !(skinned || morphed) {
		return
	}
	defs << deform_dialect_defs()
	if skinned {
		attributes << mesh.attribute_joint_index.at_shader_location(u32(attributes.len))
		attributes << mesh.attribute_joint_weight.at_shader_location(u32(attributes.len))
		defs << shader.def_bool('SKINNED', true)
	}
	if morphed {
		defs << shader.def_bool('MORPH_TARGETS', true)
	}
}

// Auxiliary pipeline keys, for the shadow and prepass draws: Bevy's
// `SpecializedMeshPipelines` cache, keyed by the mesh's vertex layout and the
// material and primitive bits the descriptor reads. A pass looks its pipeline
// up by this key every frame and builds a descriptor (and the pipeline
// cache's string key) only when the key is new.
const aux_key_offset = u64(0xcbf29ce484222325)
const aux_key_prime = u64(0x100000001b3)

@[inline]
fn aux_key_mix(h u64, v u64) u64 {
	return (h ^ v) * aux_key_prime
}

// aux_layout_hash hashes a mesh's vertex layout: its attribute ids and the
// packed buffer layout.
fn aux_layout_hash(l &mesh.MeshVertexBufferLayout) u64 {
	mut h := aux_key_offset
	for id in l.attribute_ids {
		h = aux_key_mix(h, u64(id))
	}
	h = aux_key_mix(h, l.layout.array_stride)
	h = aux_key_mix(h, u64(l.layout.step_mode))
	for a in l.layout.attributes {
		h = aux_key_mix(h, u64(a.format) | (a.offset << 8) | (u64(a.shader_location) << 40))
	}
	return h
}

// aux_pipeline_key is the specialisation key of `draw` on `gpu` for `pass`
// (0 for shadows, 1 + the prepass variant for prepasses). It covers every
// input of `shadow_pipeline_descriptor` and `prepass_pipeline_descriptor`
// (and their checks), so equal keys mean equal descriptors.
fn aux_pipeline_key(gpu &render.GpuMesh, draw &AuxiliaryMesh, pass u32) u64 {
	m := &draw.material
	mut bits := u64(pass)
	bits |= u64(gpu.topology) << 4
	if _ := gpu.index_buffer {
		bits |= (u64(1) | (u64(gpu.index_format) << 1)) << 8
	}
	bits |= u64(m.cull_mode) << 12
	if draw.world_from_local.matrix3.determinant() < 0 {
		bits |= u64(1) << 15
	}
	if gpu.morph_targets != none {
		bits |= u64(1) << 16
	}
	if m.alpha_mode.may_discard(1) {
		bits |= u64(1) << 17
	}
	if t := m.base_color_texture {
		bits |= (u64(1) | (u64(t.channel) << 1)) << 18
	}
	if t := m.normal_map_texture {
		bits |= (u64(1) | (u64(t.channel) << 1)) << 22
	}
	bias := m.depth_bias
	bits |= u64(unsafe { *&u32(&bias) }) << 32
	return aux_key_mix(aux_layout_hash(&gpu.layout), bits)
}
