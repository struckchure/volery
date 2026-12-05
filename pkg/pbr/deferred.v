@[has_globals]
module pbr

import volery.pkg.app
import volery.pkg.material
import volery.pkg.render
import volery.pkg.shader
import log

// OpaqueRendererMethod is how a material's opaque and alpha-masked items are
// rendered (Bevy's `OpaqueRendererMethod`): forward, deferred (into the
// G-buffer, lit by a fullscreen pass) or the `DefaultOpaqueRendererMethod`.
// Deferred applies only on cameras with `DeferredPrepass` and MSAA off;
// elsewhere the item is drawn forward.
pub enum OpaqueRendererMethod {
	forward
	deferred
	auto
}

// is_deferred resolves `auto` with the default method.
pub fn (m OpaqueRendererMethod) is_deferred(default_deferred bool) bool {
	return match m {
		.forward { false }
		.deferred { true }
		.auto { default_deferred }
	}
}

// renders_deferred is whether an item goes to the G-buffer: opaque and
// alpha-masked items on a deferred camera whose material resolves to deferred
// (Bevy's queue_material_meshes split); transparent items stay forward.
fn renders_deferred(camera_deferred bool, phase material.RenderPhaseType, method OpaqueRendererMethod, default_deferred bool) bool {
	return camera_deferred && phase in [.opaque, .alpha_mask] && method.is_deferred(default_deferred)
}

// DefaultOpaqueRendererMethod is the method of materials set to `auto`
// (Bevy's resource; forward by default).
pub struct DefaultOpaqueRendererMethod {
pub:
	method OpaqueRendererMethod = .forward
}

struct DeferredTargets {
	depth   render.Texture
	gbuffer render.Texture
	pass_id render.Texture
}

fn (t &DeferredTargets) destroy() {
	t.depth.destroy()
	t.gbuffer.destroy()
	t.pass_id.destroy()
}

// DeferredState owns each deferred camera's G-buffer and lighting-pass-id
// textures (Bevy's `ViewPrepassTextures` deferred entries) and the lighting
// pipelines, by view.
@[heap]
pub struct DeferredState {
	context voidptr
mut:
	targets   map[u64]DeferredTargets
	ready     map[u64]bool
	warned    map[u64]bool
	pipelines map[string]render.CachedRenderPipelineId
	// lighting_keys holds each view's lighting variant bits this frame
	// (deferred_lighting_view_key); lighting_views the optional views each
	// lighting pipeline samples, by pipeline id.
	lighting_keys  map[u64]MeshPipelineKey
	lighting_views map[u32]DeferredLightingViews
	// dropped records the view inputs the GL 4.1 lighting variant had no
	// image unit for (warned once each).
	dropped map[string]bool
}

// DeferredLightingViews are the optional views a lighting pipeline samples
// besides the G-buffer's.
struct DeferredLightingViews {
	globals        bool
	ssao           bool
	area_luts      bool
	light_textures bool
	atmosphere     bool
}

__global deferred_state_ptr = unsafe { nil }

fn deferred_state() ?&DeferredState {
	if deferred_state_ptr == unsafe { nil } { return none }
	st := unsafe { &DeferredState(deferred_state_ptr) }
	if st.context != voidptr(render.context()) { return none }
	return st
}

// deferred_gbuffer returns the view's G-buffer once this frame's deferred
// prepass drew it.
fn deferred_gbuffer(key render.ViewKey) ?render.Texture {
	st := deferred_state() or { return none }
	if !(st.ready[u64(key)] or { false }) {
		return none
	}
	targets := st.targets[u64(key)] or { return none }
	return targets.gbuffer
}

// DeferredPlugin adds Bevy's deferred path: the G-buffer pass after the
// prepass (`DeferredPrepass` cameras) and the lighting pass at the start of
// the main pass. Added by PbrPlugin, after PrepassPlugin.
pub struct DeferredPlugin {}

// build registers the deferred state and its two view hooks.
pub fn (p DeferredPlugin) build(mut a app.App) {
	if !a.is_plugin_added[PrepassPlugin]() {
		a.add_plugins(PrepassPlugin{})
	}
	st := &DeferredState{
		context: voidptr(render.context())
	}
	ptr := voidptr(st)
	deferred_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &DeferredState(ptr) }
		state.destroy()
	})
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, info &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut state := unsafe { &DeferredState(ptr) }
		state.render_gbuffer(view, info, mut ctx)!
	})
	ctx.add_background_view_hook(fn [ptr] (view &render.ExtractedView, mut ctx render.RenderContext) {
		mut state := unsafe { &DeferredState(ptr) }
		state.draw_lighting(view)
	})
}

// render_gbuffer draws the camera's deferred items into its G-buffer (Bevy's
// deferred prepass). Bevy writes it in the same pass as the depth prepass;
// here it is a second pass, as sokol pipelines must match a pass's
// attachments exactly, with its own depth: the forward vertex stage computes
// clip positions differently from the prepass's, so a depth-equal test
// against the prepass depth drops fragments.
fn (mut st DeferredState) render_gbuffer(view &render.ExtractedView, info &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
	key := view.entity.to_bits()
	st.ready[key] = false
	ms := mesh_material_state()
	vd := ms.views[key] or { return }
	if !vd.deferred || !vd.ready {
		return
	}
	if view.format.sample_count != 1 {
		if !(st.warned[key] or { false }) {
			st.warned[key] = true
			log.error('deferred: camera ${view.entity} has MSAA on; deferred rendering needs Msaa.off (as in Bevy)')
		}
		return
	}
	mut stale := true
	if old := st.targets[key] {
		stale = old.gbuffer.descriptor.width != info.width
			|| old.gbuffer.descriptor.height != info.height
		if stale {
			old.destroy()
		}
	}
	if stale {
		st.targets[key] = DeferredTargets{
			depth:   render.create_texture(render.TextureDescriptor{
				label:  'deferred_depth'
				width:  info.width
				height: info.height
				format: .depth32_float
				usage:  render.TextureUsages{ render_attachment: true, texture_binding: true }
			}, [])!
			gbuffer: render.create_texture(render.TextureDescriptor{
				label:  'deferred_prepass'
				width:  info.width
				height: info.height
				format: .rgba32_uint
				usage:  render.TextureUsages{ render_attachment: true, texture_binding: true }
			}, [])!
			pass_id: render.create_texture(render.TextureDescriptor{
				label:  'deferred_lighting_pass_id'
				width:  info.width
				height: info.height
				format: .r8_uint
				usage:  render.TextureUsages{ render_attachment: true, texture_binding: true }
			}, [])!
		}
	}
	lighting_key := deferred_lighting_view_key(key)
	st.lighting_keys[key] = lighting_key
	if lighting_key.has(mesh_key_area_light_luts) {
		// The LTC tables, created here outside any pass when no forward
		// pipeline has made them yet.
		mut ms_mut := mesh_material_state()
		if ms_mut.area_light_luts == none {
			ms_mut.area_light_luts = create_area_light_luts_texture()!
		}
	}
	targets := st.targets[key] or { return }
	mut pass := render.begin_gbuffer_pass(targets.depth, targets.gbuffer, targets.pass_id)!
	vp := view.viewport
	pass.set_viewport(vp[0], vp[1], vp[2], vp[3])
	pass.set_scissor_rect(vp[0], vp[1], vp[2], vp[3])
	drawn := render_deferred_phases(view, mut ctx)
	pass.end()
	st.ready[key] = drawn
}

// draw_lighting lights the G-buffer at the start of the main pass (Bevy's
// deferred lighting node), writing the G-buffer pass's depth so forward
// items drawn after it are hidden behind deferred ones.
fn (mut st DeferredState) draw_lighting(view &render.ExtractedView) {
	key := view.entity.to_bits()
	if !(st.ready[key] or { false }) || ssr_draws_lighting(key) {
		return
	}
	pipeline := st.lighting_pipeline(key, view.format, false)
	mut pass := render.TrackedRenderPass{}
	st.light(key, pipeline, mut pass)
}

// light_offscreen lights the camera's G-buffer into `target` (cleared to
// `clear` first) instead of the main pass, for screen-space reflections,
// which read the lit image (Bevy's SSR reads the main texture after the
// deferred lighting pass). Returns false when nothing was drawn.
fn (mut st DeferredState) light_offscreen(view &render.ExtractedView, target render.Texture, clear [4]f32) !bool {
	key := view.entity.to_bits()
	if !(st.ready[key] or { false }) {
		return false
	}
	format := render.ViewTargetFormat{
		...view.format
		color: target.descriptor.format
	}
	pipeline := st.lighting_pipeline(key, format, true)
	if render.pipeline_cache().get_render_pipeline(pipeline) == none {
		return false
	}
	mut pass := render.begin_color_pass_cleared(target, clear)!
	vp := view.viewport
	pass.set_viewport(vp[0], vp[1], vp[2], vp[3])
	pass.set_scissor_rect(vp[0], vp[1], vp[2], vp[3])
	drawn := st.light(key, pipeline, mut pass)
	pass.end()
	return drawn
}

// light draws the fullscreen lighting triangle with the view's bindings.
fn (mut st DeferredState) light(key u64, pipeline render.CachedRenderPipelineId, mut pass render.TrackedRenderPass) bool {
	targets := st.targets[key] or { return false }
	ms := mesh_material_state()
	vd := ms.views[key] or { return false }
	if !pass.set_cached_pipeline(render.pipeline_cache(), pipeline) {
		return false
	}
	if bind_standard_view(render.ViewKey(key), &PreparedMaterial{}, mut pass) != .success {
		return false
	}
	pass.set_uniforms(7, vd.uniform.bytes())
	pass.set_view(3, targets.depth.view)
	pass.set_view(4, targets.gbuffer.view)
	pass.set_view(5, targets.pass_id.view)
	views := st.lighting_views[u32(pipeline)] or { DeferredLightingViews{} }
	if views.globals {
		pass.set_uniforms(shader.ub_globals, render.context().globals.bytes())
	}
	if views.ssao && !bind_ssao_texture(render.ViewKey(key), mut pass) {
		return false
	}
	if views.area_luts {
		// Sampler 2, as in the forward pass.
		luts := ms.area_light_luts or { return false }
		pass.set_view(area_light_luts_view_slot, luts.view)
	}
	if views.light_textures {
		lighting := physical_lighting_state() or { return false }
		textures := lighting.light_textures or { return false }
		pass.set_view(light_textures_view_slot, textures.view)
	}
	if views.atmosphere && !bind_atmosphere_transmittance(render.ViewKey(key), mut pass) {
		return false
	}
	pass.draw(0, 3, 1)
	return true
}

// lighting_pipeline returns the view's lighting pipeline for `format`,
// queued with its lighting variant on first use.
fn (mut st DeferredState) lighting_pipeline(key u64, format render.ViewTargetFormat, offscreen bool) render.CachedRenderPipelineId {
	lighting_key := st.lighting_keys[key] or { mesh_key_none }
	cache_key := '${offscreen}|${format.color}|${format.depth}|${format.sample_count}|${u64(lighting_key)}'
	if id := st.pipelines[cache_key] {
		return id
	}
	defs := st.within_budget(deferred_lighting_defs(lighting_key))
	id := render.pipeline_cache().queue_render_pipeline(deferred_lighting_pipeline(format,
		offscreen, defs))
	st.pipelines[cache_key] = id
	mut variant_defs := defs.clone()
	if offscreen {
		variant_defs << shader.def_bool('DEFERRED_LIGHTING_OFFSCREEN', true)
	}
	// Contact shadows read the globals (their noise frame).
	globals := if v := render.context().shader_variant(deferred_lighting_module, variant_defs) {
		v.uniform_blocks.any(it.slot == shader.ub_globals)
	} else {
		false
	}
	st.lighting_views[u32(id)] = DeferredLightingViews{
		globals:        globals
		ssao:           defs.any(it.name == 'SCREEN_SPACE_AMBIENT_OCCLUSION')
		area_luts:      defs.any(it.name == 'AREA_LIGHT_LUTS')
		light_textures: defs.any(it.name == 'LIGHT_TEXTURES')
		atmosphere:     defs.any(it.name == 'ATMOSPHERE')
	}
	return id
}

// deferred_lighting_view_key is the part of the forward pass's view key
// that the lighting pass shares: SSAO, contact shadows, rect lights, PCSS
// and light textures (Bevy's deferred lighting pipeline key carries the
// same view bits).
fn deferred_lighting_view_key(view u64) MeshPipelineKey {
	k := u64(view_effects_key(view)) | u64(area_light_luts_view_key(view)) | u64(pcss_view_key(view)) | u64(light_textures_view_key(view)) | u64(atmosphere_view_key(view))
	return MeshPipelineKey(k & u64(deferred_lighting_view_bits))
}

const deferred_lighting_view_bits = u64(mesh_key_screen_space_ambient_occlusion) | u64(mesh_key_contact_shadows) | u64(mesh_key_area_light_luts) | u64(mesh_key_pcss) | u64(mesh_key_light_textures) | u64(mesh_key_atmosphere)

// deferred_lighting_defs are the lighting pass's shader defs for a view key.
// Contact shadows read the G-buffer pass's depth, which is always there.
fn deferred_lighting_defs(k MeshPipelineKey) []shader.ShaderDefVal {
	mut defs := []shader.ShaderDefVal{}
	if k.has(mesh_key_screen_space_ambient_occlusion) {
		defs << shader.def_bool('SCREEN_SPACE_AMBIENT_OCCLUSION', true)
	}
	if k.has(mesh_key_contact_shadows) {
		defs << shader.def_bool('DEPTH_PREPASS', true)
		defs << shader.def_bool('CONTACT_SHADOWS', true)
	}
	if k.has(mesh_key_area_light_luts) {
		defs << shader.def_bool('AREA_LIGHT_LUTS', true)
	}
	if k.has(mesh_key_pcss) {
		defs << shader.def_bool('PCSS_SAMPLERS_AVAILABLE', true)
	}
	if k.has(mesh_key_light_textures) {
		defs << shader.def_bool('LIGHT_TEXTURES', true)
	}
	if k.has(mesh_key_atmosphere) {
		defs << shader.def_bool('ATMOSPHERE', true)
	}
	return defs
}

// within_budget drops optional view inputs, in the forward pass's order,
// while the GL 4.1 lighting variant needs more than its sixteen image units
// (Bevy's WebGL2 rule, spec §3.2), with one warning per input. Other
// dialects, and other errors, keep the defs (the pipeline cache reports
// them).
fn (mut st DeferredState) within_budget(defs_in []shader.ShaderDefVal) []shader.ShaderDefVal {
	ctx := render.context()
	mut defs := defs_in.clone()
	if _ := ctx.shader_variant(deferred_lighting_module, defs) {
		return defs
	} else {
		dialect := ctx.shader_dialect() or { return defs }
		if dialect.has_storage() {
			return defs
		}
		for name in optional_view_defs {
			if !defs.any(it.name == name) {
				continue
			}
			defs = defs.filter(it.name != name)
			if !(st.dropped[name] or { false }) {
				st.dropped[name] = true
				log.warn('deferred lighting: no image unit left for ${name} on GL 4.1 (${err.msg()}); it is off for the lighting pass')
			}
			if _ := ctx.shader_variant(deferred_lighting_module, defs) {
				return defs
			}
		}
		return defs
	}
}

const deferred_lighting_module = 'pbr::deferred::deferred_lighting'

// deferred_lighting_pipeline is the lighting pass's pipeline: into the main
// pass, writing the G-buffer depth, or off screen without depth.
fn deferred_lighting_pipeline(format render.ViewTargetFormat, offscreen bool, defs []shader.ShaderDefVal) render.RenderPipelineDescriptor {
	if offscreen {
		mut offscreen_defs := defs.clone()
		offscreen_defs << shader.def_bool('DEFERRED_LIGHTING_OFFSCREEN', true)
		return render.RenderPipelineDescriptor{
			label:         'deferred_lighting_offscreen'
			shader_module: deferred_lighting_module
			shader_defs:   offscreen_defs
			fragment:      render.FragmentState{
				targets: [render.ColorTargetState{
					format: format.color
				}]
			}
		}
	}
	return render.RenderPipelineDescriptor{
		label:         'deferred_lighting'
		shader_module: deferred_lighting_module
		shader_defs:   defs
		depth_stencil: render.DepthStencilState{
			format:              format.depth
			depth_write_enabled: true
			depth_compare:       .always
		}
		multisample:   render.MultisampleState{
			count: format.sample_count
		}
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{
				format: format.color
			}]
		}
	}
}

fn (mut st DeferredState) destroy() {
	for _, t in st.targets {
		t.destroy()
	}
	st.targets.clear()
	st.ready.clear()
	st.pipelines.clear()
	st.lighting_keys.clear()
	st.lighting_views.clear()
}
