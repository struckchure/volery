@[has_globals]
module pbr

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.extract
import volery.pkg.math
import volery.pkg.render

struct PrepassRequest {
	depth  bool
	normal bool
	layers camera.RenderLayers
	// motion asks for motion vectors (MotionVectorPrepass).
	motion bool
}

// variant indexes the draw lists by the outputs a request writes.
fn (r PrepassRequest) variant() int {
	return (if r.normal { 1 } else { 0 }) | (if r.motion { 2 } else { 0 })
}

// PrepassData borrows the ready camera's textures. depth is a real raster copy,
// never the geometry attachment. Normals are signed unit world XYZ, alpha=1
// on geometry and zero in the background, in rgba16_float.
pub struct PrepassData {
pub:
	depth  ?render.Texture
	normal ?render.Texture
	width  int
	height int
	// motion_vectors are rg16_float, current minus previous clip position in
	// UV units (Bevy's), zero in the background.
	motion_vectors ?render.Texture
}

struct PrepassTarget {
	depth  render.Texture
	copy   ?render.Texture
	normal ?render.Texture
	motion ?render.Texture
}

fn (t &PrepassTarget) destroy() {
	t.depth.destroy()
	if depth_copy := t.copy { depth_copy.destroy() }
	if normal := t.normal { normal.destroy() }
	if motion := t.motion { motion.destroy() }
}

fn create_prepass_target(width int, height int, request PrepassRequest) !PrepassTarget {
	depth := render.create_texture(render.TextureDescriptor{
		label:  'prepass_depth_attachment'
		width:  width
		height: height
		format: .depth32_float
		usage:  render.TextureUsages{ texture_binding: request.depth, render_attachment: true }
	}, [])!
	mut depth_copy := ?render.Texture(none)
	if request.depth {
		depth_copy = render.create_texture(render.TextureDescriptor{
			label:  'prepass_depth_copy'
			width:  width
			height: height
			format: .depth32_float
			usage:  render.TextureUsages{ render_attachment: true }
		}, []) or {
			depth.destroy()
			return err
		}
	}
	mut normal := ?render.Texture(none)
	if request.normal {
		normal = render.create_texture(render.TextureDescriptor{
			label:  'prepass_world_normals'
			width:  width
			height: height
			format: .rgba16_float
			usage:  render.TextureUsages{ render_attachment: true }
		}, []) or {
			depth.destroy()
			if c := depth_copy { c.destroy() }
			return err
		}
	}
	mut motion := ?render.Texture(none)
	if request.motion {
		motion = render.create_texture(render.TextureDescriptor{
			label:  'prepass_motion_vectors'
			width:  width
			height: height
			format: .rg16_float
			usage:  render.TextureUsages{ render_attachment: true }
		}, []) or {
			depth.destroy()
			if c := depth_copy { c.destroy() }
			if n := normal { n.destroy() }
			return err
		}
	}
	return PrepassTarget{depth, depth_copy, normal, motion}
}

struct PrepassView {
mut:
	target  ?PrepassTarget
	request PrepassRequest
	ready   bool
	debug   ?render.Texture
}

struct PrepassDraw {
	mesh     AuxiliaryMesh
	pipeline render.CachedRenderPipelineId
	uniform  PrepassMaterialUniform
}

// PrepassState owns attachments only. Meshes/images/pipelines are borrowed from
// canonical stores and auxiliary geometry is the ShadowState frame snapshot.
@[heap]
pub struct PrepassState {
	context     voidptr
	depth_id    ecs.ComponentId
	normal_id   ecs.ComponentId
	motion_id   ecs.ComponentId
	deferred_id ecs.ComponentId
	layers_id   ecs.ComponentId
mut:
	requests map[u64]PrepassRequest
	views    map[u64]&PrepassView
	// draws by request variant (normal, motion): PrepassRequest.variant.
	// Cleared each frame, keeping their capacity.
	draws [4][]PrepassDraw
	// pipelines caches each draw's pipeline by `aux_pipeline_key`.
	pipelines map[u64]render.CachedRenderPipelineId
	// previous_world and previous_clip are last frame's mesh transforms (by
	// entity) and views' clip_from_world (by view), for motion vectors
	// (Bevy's PreviousGlobalTransform and PreviousViewData).
	previous_world map[u64]math.Affine3A
	current_world  map[u64]math.Affine3A
	previous_clip  map[u64]math.Mat4
	sampler        ?render.Sampler
	copy_pipeline  render.CachedRenderPipelineId
	debug_pipeline render.CachedRenderPipelineId
	debug_requests map[u64]bool
	// prepared is set once PreparePrepasses queued this frame's pipelines and
	// draws; without it (no device yet) render_view skips the frame.
	prepared bool
}

__global prepass_state_ptr = unsafe { nil }

// prepass_state returns the current context's prepass owner, never state from
// a previously installed render context or application.
pub fn prepass_state() ?&PrepassState {
	if prepass_state_ptr == unsafe { nil } { return none }
	st := unsafe { &PrepassState(prepass_state_ptr) }
	if st.context != voidptr(render.context()) { return none }
	return st
}

// prepass_data borrows a camera's ready copied-depth/normal textures. The owner
// retains them until the camera's next resize, request change, removal or cleanup.
pub fn prepass_data(key render.ViewKey) ?PrepassData {
	st := prepass_state() or { return none }
	view := st.views[u64(key)] or { return none }
	if !view.ready { return none }
	target := view.target or { return none }
	return PrepassData{
		depth:          target.copy
		normal:         target.normal
		width:          target.depth.descriptor.width
		height:         target.depth.descriptor.height
		motion_vectors: target.motion
	}
}

pub struct PrepassPlugin {}

// build installs request extraction and outside-pass depth/normal preparation,
// reusing ShadowPlugin's auxiliary snapshot rather than extracting meshes again.
pub fn (p PrepassPlugin) build(mut a app.App) {
	if !a.is_plugin_added[ShadowPlugin]() {
		a.add_plugins(ShadowPlugin{})
	}
	mut world := a.world_mut()
	state := &PrepassState{
		context:     voidptr(render.context())
		depth_id:    world.register_component[environment.DepthPrepass]()
		normal_id:   world.register_component[environment.NormalPrepass]()
		motion_id:   world.register_component[environment.MotionVectorPrepass]()
		deferred_id: world.register_component[environment.DeferredPrepass]()
		layers_id:   world.register_component[camera.RenderLayers]()
	}
	ptr := voidptr(state)
	prepass_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut st := unsafe { &PrepassState(ptr) }
		st.destroy()
	})
	// Post-processing (motion blur, the render debug overlay) reads the
	// prepass and the G-buffer through render.
	ctx.set_view_prepass_textures(fn (key render.ViewKey) ?render.ViewPrepassTextures {
		data := prepass_data(key) or { return none }
		return render.ViewPrepassTextures{
			depth:          data.depth
			normal:         data.normal
			motion_vectors: data.motion_vectors
			deferred:       deferred_gbuffer(key)
		}
	})
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, target &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut st := unsafe { &PrepassState(ptr) }
		st.render_view(view, target, mut ctx)!
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractPrepassRequests{ state: ptr }))
	sub.add_systems(render.render_schedule, ecs.system(PreparePrepasses{ state: ptr }).in_set(ecs.set(render.RenderSystems.prepare_views)))
}

struct ExtractPrepassRequests {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractPrepassRequests) run() ! {
	mut st := unsafe { &PrepassState(s.state) }
	main := s.extract.get().main_world()
	st.requests.clear()
	st.prepared = false
	for _, mut view in st.views { view.ready = false }
	for view in render.context().views {
		if view.core != .core_3d { continue }
		// A deferred camera needs the prepass depth (Bevy requires DepthPrepass).
		depth := main.get_by_id(view.entity, st.depth_id) != none
			|| main.get_by_id(view.entity, st.deferred_id) != none
		normal := main.get_by_id(view.entity, st.normal_id) != none
		motion := main.get_by_id(view.entity, st.motion_id) != none
		if !depth && !normal && !motion { continue }
		mut layers := camera.RenderLayers{}
		if p := main.get_by_id(view.entity, st.layers_id) {
			layers = unsafe { *&camera.RenderLayers(p) }
		}
		st.requests[view.entity.to_bits()] = PrepassRequest{
			depth:  depth
			normal: normal
			layers: layers
			motion: motion
		}
	}
}

struct PreparePrepasses {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PreparePrepasses) run() ! {
	mut st := unsafe { &PrepassState(s.state) }
	if !render.context().device.ready { return }
	mut dead := []u64{}
	for key, _ in st.views {
		if key !in st.requests { dead << key }
	}
	for key in dead {
		view := st.views[key] or { continue }
		if target := view.target { target.destroy() }
		if debug := view.debug { debug.destroy() }
		st.views.delete(key)
		st.debug_requests.delete(key)
	}
	for i in 0 .. st.draws.len {
		st.draws[i].clear()
	}
	for key, normal in st.debug_requests {
		request := st.requests[key] or { return error('prepass debug: camera has no requested prepass') }
		if (normal && !request.normal) || (!normal && !request.depth) {
			return error('prepass debug: selected output was not requested')
		}
	}
	// No targets, sampler, shaders or pipelines without an explicit request.
	if st.requests.len == 0 {
		if sampler := st.sampler {
			sampler.destroy()
			st.sampler = none
		}
		return
	}
	if st.sampler == none {
		st.sampler = render.create_sampler(render.SamplerDescriptor{
			min_filter:    .nearest
			mag_filter:    .nearest
			mipmap_filter: .nearest
		})!
	}
	mut cache := render.pipeline_cache()
	st.copy_pipeline = cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'prepass_depth_copy'
		shader_module: 'pbr::render::prepass_copy'
		depth_stencil: render.DepthStencilState{
			format:              .depth32_float
			depth_write_enabled: true
			depth_compare:       .always
		}
	})
	if st.debug_requests.len > 0 {
		st.debug_pipeline = cache.queue_render_pipeline(prepass_debug_pipeline())
	}
	shared := shadow_state() or { return error('prepass: shared auxiliary mesh snapshot unavailable') }
	meshes := render.render_assets[render.GpuMesh]()
	// Last frame's transforms become the previous ones (motion vectors).
	// Copied, not moved, so both maps keep their storage between frames.
	st.previous_world.clear()
	for k, v in st.current_world {
		st.previous_world[k] = v
	}
	st.current_world.clear()
	for mesh in shared.auxiliary_meshes() {
		st.current_world[mesh.entity.to_bits()] = mesh.world_from_local
	}
	for mesh in shared.auxiliary_meshes() {
		// Bevy's prepass skips the transmissive and transparent phases.
		if !mesh.prepass || mesh.material.alpha_mode.is_transparent()
			|| mesh.material.uses_screen_space_specular_transmission() {
			continue
		}
		gpu := meshes.get_by_key(mesh.mesh_key) or { continue }
		for variant in 0 .. 4 {
			normal := variant & 1 != 0
			motion := variant & 2 != 0
			if !prepass_mesh_requested(mesh.layers, normal, motion, st.requests) { continue }
			pkey := aux_pipeline_key(&gpu, &mesh, u32(1 + variant))
			pipeline := st.pipelines[pkey] or {
				id := cache.queue_render_pipeline(prepass_pipeline_descriptor(&gpu, &mesh,
					normal, motion)!)
				st.pipelines[pkey] = id
				id
			}
			st.draws[variant] << PrepassDraw{
				mesh:     mesh
				pipeline: pipeline
				uniform:  prepass_material_uniform(&mesh.material, normal)
			}
		}
	}
	st.prepared = true
}

fn prepass_mesh_requested(layers camera.RenderLayers, normal bool, motion bool, requests map[u64]PrepassRequest) bool {
	for _, request in requests {
		if normal == request.normal && motion == request.motion
			&& layers.intersects(&request.layers) {
			return true
		}
	}
	return false
}

fn (mut st PrepassState) render_view(view &render.ExtractedView, info &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
	key := view.entity.to_bits()
	request := st.requests[key] or { return }
	// Bevy's nodes return Ok(()) when their pipeline is not ready: skip the
	// frame and leave the view not ready, so readers see no prepass data.
	if !st.prepared { return }
	mut state := st.views[key] or {
		entry := &PrepassView{}
		st.views[key] = entry
		entry
	}
	state.ready = false
	if old := state.target {
		if old.depth.descriptor.width != info.width || old.depth.descriptor.height != info.height
			|| state.request.depth != request.depth || state.request.normal != request.normal
			|| state.request.motion != request.motion {
			next := create_prepass_target(info.width, info.height, request)!
			old.destroy()
			state.target = next
			if debug := state.debug {
				debug.destroy()
				state.debug = none
			}
		}
	} else {
		state.target = create_prepass_target(info.width, info.height, request)!
	}
	state.request = request
	target := state.target or { return error('prepass: missing target') }
	st.draw_geometry(view, request, target, mut ctx)!
	// This frame's view becomes the previous one for the next motion vectors.
	st.previous_clip[key] = view.clip_from_view * view.world_from_view.inverse()
	if depth_copy := target.copy {
		mut pass := render.begin_prepass_pass(depth_copy, none)!
		if !pass.set_cached_pipeline(render.pipeline_cache(), st.copy_pipeline) {
			pass.end()
			return
		}
		sampler := st.sampler or {
			pass.end()
			return error('prepass: missing sampler')
		}
		pass.set_view(0, target.depth.view)
		pass.set_sampler(0, sampler.handle)
		pass.draw(0, 3, 1)
		pass.end()
	}
	state.ready = true
	if normal := st.debug_requests[key] {
		// Keep the request until its pipeline is ready and it is drawn.
		if st.draw_debug(key, normal)! { st.debug_requests.delete(key) }
	}
}

fn (st &PrepassState) draw_geometry(view &render.ExtractedView, request PrepassRequest, target PrepassTarget, mut ctx render.RenderContext) ! {
	mut pass := render.begin_prepass_pass_with(target.depth, target.normal, target.motion)!
	defer { pass.end() }
	vp := view.viewport
	pass.set_viewport(vp[0], vp[1], vp[2], vp[3])
	pass.set_scissor_rect(vp[0], vp[1], vp[2], vp[3])
	draws := st.draws[request.variant()]
	key := view.entity.to_bits()
	clip := view.clip_from_view * view.world_from_view.inverse()
	previous_clip := st.previous_clip[key] or { clip }
	meshes := render.render_assets[render.GpuMesh]()
	images := render.render_assets[render.GpuImage]()
	fallback := ctx.fallback or { return error('prepass: canonical fallback image unavailable') }
	for draw in draws {
		if !draw.mesh.layers.intersects(&request.layers) { continue }
		if !draw.mesh.in_visibility_range(view.world_position) { continue }
		gpu := meshes.get_by_key(draw.mesh.mesh_key) or { continue }
		// Bevy's SetItemPipeline: an item whose pipeline is not ready is skipped.
		if !pass.set_cached_pipeline(render.pipeline_cache(), draw.pipeline) { continue }
		for i, slot in [draw.mesh.material.base_color_texture, draw.mesh.material.normal_map_texture] {
			mut texture := fallback.d2
			mut sampler := fallback.sampler.handle
			if t := slot {
				needed := if i == 0 {
					draw.mesh.material.alpha_mode.may_discard(1)
				} else {
					request.normal
				}
				if needed {
					image := images.get_by_key(render.asset_key(t.handle.id)) or {
						return error('prepass: material image not prepared')
					}
					if i == 1 && image.texture.descriptor.is_srgb() {
						return error('prepass: normal map requires a linear image format')
					}
					texture = image.texture
					sampler = image.sampler.handle
				}
			}
			pass.set_view(20 + i, texture.view)
			pass.set_sampler(6 + i, sampler)
		}
		if shared := shadow_state() {
			shared.skin_morph.bind(mut pass, &gpu)
			shared.skin_morph.bind_previous(mut pass, &gpu)
		}
		previous_world := st.previous_world[draw.mesh.entity.to_bits()] or {
			draw.mesh.world_from_local
		}
		vertex := prepass_vertex_uniform(&draw.mesh, view, previous_clip, previous_world)!
		pass.set_uniforms(0, unsafe { (&u8(&vertex)).vbytes(int(sizeof(PrepassVertexUniform))) })
		pass.set_uniforms(3, unsafe { (&u8(&draw.uniform)).vbytes(int(sizeof(PrepassMaterialUniform))) })
		pass.set_vertex_buffer(0, gpu.vertex_buffer.handle, 0)
		if index := gpu.index_buffer { pass.set_index_buffer(index.handle, 0) }
		pass.draw(0, gpu.element_count(), 1)
	}
}

// destroy releases prepass/diagnostic attachments and sampler before teardown.
// Shared mesh/image assets and cached pipelines are not owned by this state.
pub fn (mut st PrepassState) destroy() {
	for _, view in st.views {
		if target := view.target { target.destroy() }
		if debug := view.debug { debug.destroy() }
	}
	if sampler := st.sampler { sampler.destroy() }
	st.views.clear()
	st.requests.clear()
	for i in 0 .. st.draws.len {
		st.draws[i].clear()
	}
	st.pipelines.clear()
	st.previous_world.clear()
	st.current_world.clear()
	st.previous_clip.clear()
	st.debug_requests.clear()
	st.sampler = none
}
