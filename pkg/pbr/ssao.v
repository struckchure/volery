@[has_globals]
module pbr

import log
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.extract
import volery.pkg.render
import volery.pkg.shader

// Screen space ambient occlusion (Bevy's `ScreenSpaceAmbientOcclusion` and
// `ScreenSpaceAmbientOcclusionPlugin`, bevy_pbr/src/ssao, Bevy 0.20.1):
// Visibility Bitmask Ambient Occlusion in three compute passes after the
// prepass and before the main pass (preprocess depth into a MIP chain, SSAO,
// spatial denoise). The forward shader reads the result in view 6
// (`SCREEN_SPACE_AMBIENT_OCCLUSION`, spec §3.3).
//
// Needs compute (Metal, D3D11, GL 4.3+); off with one warning elsewhere, as
// Bevy's is on WebGL2. Requires `Msaa.off`, as Bevy's does.
//
// Volery differences: Bevy's 64x64 Hilbert LUT texture is computed in the
// shader; Bevy's texture gathers are texel fetches. Without TAA there is
// no temporal jitter (Bevy's `TEMPORAL_JITTER` key).

// ScreenSpaceAmbientOcclusionQualityLevel is Bevy's quality level: slices
// and samples per slice side (`custom` takes the component's own counts).
pub enum ScreenSpaceAmbientOcclusionQualityLevel {
	low
	medium
	high
	ultra
	custom
}

// ScreenSpaceAmbientOcclusion applies SSAO to a 3D camera (Bevy's): it
// approximates small-scale occlusion of indirect diffuse light between
// objects from what is visible on screen. It does not apply to direct
// lighting. Bevy recommends TAA with it to reduce noise.
pub struct ScreenSpaceAmbientOcclusion {
pub:
	quality_level ScreenSpaceAmbientOcclusionQualityLevel = .high
	// slice_count and samples_per_slice_side are used by `.custom` (Bevy's
	// `Custom { slice_count, samples_per_slice_side }`).
	slice_count            u32 = 3
	samples_per_slice_side u32 = 3
	// radius is the maximum sample distance in view-space units; larger
	// values give broader occlusion, more haloing and noise. Must be > 0.
	radius f32 = 0.5 * 1.457
	// constant_object_thickness is the estimated thickness of objects: how
	// far behind an object a ray needs to be to pass behind it.
	constant_object_thickness f32 = 0.25
}

// required returns the components SSAO requires: the depth and normal
// prepasses (Bevy's `#[require(DepthPrepass, NormalPrepass)]`).
pub fn (s ScreenSpaceAmbientOcclusion) required() []ecs.Required {
	return [ecs.require(environment.DepthPrepass{}), ecs.require(environment.NormalPrepass{})]
}

// sample_counts returns (slices, samples per slice side), Bevy's.
pub fn (s ScreenSpaceAmbientOcclusion) sample_counts() (u32, u32) {
	return match s.quality_level {
		.low { // 4 spp
			u32(1), u32(2)
		}
		.medium { // 8 spp
			u32(2), u32(2)
		}
		.high { // 18 spp
			u32(3), u32(3)
		}
		.ultra { // 54 spp
			u32(9), u32(3)
		}
		.custom { s.slice_count, s.samples_per_slice_side }
	}
}

// ssao_view_slot is the forward shader's SSAO texture view (spec §3.3).
pub const ssao_view_slot = 6

const ssao_mips = 5

struct SsaoTextures {
	width              int
	height             int
	format             render.TextureFormat
	preprocessed_depth render.StorageTexture
	noisy              render.StorageTexture
	ssao               render.StorageTexture
	depth_differences  render.StorageTexture
}

fn (t &SsaoTextures) destroy() {
	t.preprocessed_depth.destroy()
	t.noisy.destroy()
	t.ssao.destroy()
	t.depth_differences.destroy()
}

@[heap]
struct SsaoState {
	context voidptr
	ssao_id ecs.ComponentId
mut:
	requests map[u64]ScreenSpaceAmbientOcclusion
	views    map[u64]&SsaoTextures
	ready    map[u64]bool
	warned   map[u64]bool
	point    ?render.Sampler
	linear   ?render.Sampler
	format   ?render.TextureFormat
}

__global ssao_state_ptr = unsafe { nil }

fn ssao_state() ?&SsaoState {
	if ssao_state_ptr == unsafe { nil } { return none }
	st := unsafe { &SsaoState(ssao_state_ptr) }
	if st.context != voidptr(render.context()) { return none }
	return st
}

// ssao_active reports whether a view draws with SSAO this frame (it asks
// for it and the device has compute): the `SCREEN_SPACE_AMBIENT_OCCLUSION`
// key bit.
fn ssao_active(view_key u64) bool {
	st := ssao_state() or { return false }
	if view_key !in st.requests { return false }
	return render.context().capabilities.has(.compute)
}

// ScreenSpaceAmbientOcclusionPlugin runs SSAO for cameras with
// `ScreenSpaceAmbientOcclusion` (Bevy's plugin; `PbrPlugin` adds it).
pub struct ScreenSpaceAmbientOcclusionPlugin {}

// build installs extraction and the compute passes after the prepass.
pub fn (p ScreenSpaceAmbientOcclusionPlugin) build(mut a app.App) {
	if !a.is_plugin_added[PrepassPlugin]() {
		a.add_plugins(PrepassPlugin{})
	}
	mut world := a.world_mut()
	st := &SsaoState{
		context: voidptr(render.context())
		ssao_id: world.register_component[ScreenSpaceAmbientOcclusion]()
	}
	ptr := voidptr(st)
	ssao_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &SsaoState(ptr) }
		state.destroy()
	})
	// Registered after the prepass's hook, so it runs after the prepass
	// (Bevy's `ssao.after(Prepass).before(MainPass)`).
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, target &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut state := unsafe { &SsaoState(ptr) }
		state.render_view(view, target, mut ctx)!
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractSsao{ state: ptr }))
}

struct ExtractSsao {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

// run is Bevy's `extract_ssao_settings`: 3D cameras with the component and
// MSAA off.
fn (mut s ExtractSsao) run() ! {
	mut st := unsafe { &SsaoState(s.state) }
	main := s.extract.get().main_world()
	st.requests.clear()
	st.ready.clear()
	mut ctx := render.context()
	if !ctx.device.ready {
		return // capabilities are known once the device exists
	}
	for view in ctx.views {
		if view.core != .core_3d { continue }
		ptr := main.get_by_id(view.entity, st.ssao_id) or { continue }
		settings := unsafe { *&ScreenSpaceAmbientOcclusion(ptr) }
		key := view.entity.to_bits()
		if view.format.sample_count > 1 || view.msaa > 1 {
			if !st.warned[key] {
				st.warned[key] = true
				log.error('SSAO is being used which requires Msaa.off, but Msaa is ${view.msaa} samples')
			}
			continue
		}
		if !ctx.supports('ScreenSpaceAmbientOcclusion', .compute | .storage_images) {
			continue
		}
		st.requests[key] = settings
	}
}

// storage_format is Bevy's choice: R16Float where the device can write it
// from compute shaders, else R32Float.
fn (mut st SsaoState) storage_format() render.TextureFormat {
	if f := st.format { return f }
	f := if render.storage_filterable(.r16_float) {
		render.TextureFormat.r16_float
	} else {
		render.TextureFormat.r32_float
	}
	st.format = f
	return f
}

fn ssao_storage_texture(label string, width int, height int, mips int, format render.TextureFormat) !render.StorageTexture {
	return render.create_storage_texture(render.TextureDescriptor{
		label:      label
		width:      width
		height:     height
		mip_levels: mips
		format:     format
	})!
}

fn create_ssao_textures(width int, height int, format render.TextureFormat) !&SsaoTextures {
	return &SsaoTextures{
		width:              width
		height:             height
		format:             format
		preprocessed_depth: ssao_storage_texture('ssao_preprocessed_depth_texture', width,
			height, ssao_mips, format)!
		noisy:              ssao_storage_texture('ssao_noisy_texture', width, height, 1,
			format)!
		ssao:               ssao_storage_texture('ssao_texture', width, height, 1, format)!
		depth_differences:  ssao_storage_texture('ssao_depth_differences_texture', width,
			height, 1, .r32_uint)!
	}
}

fn (mut st SsaoState) samplers() !(render.Sampler, render.Sampler) {
	if st.point == none {
		st.point = render.create_sampler(render.SamplerDescriptor{
			min_filter:    .nearest
			mag_filter:    .nearest
			mipmap_filter: .nearest
		})!
	}
	if st.linear == none {
		st.linear = render.create_sampler(render.SamplerDescriptor{
			min_filter:    .linear
			mag_filter:    .linear
			mipmap_filter: .nearest
		})!
	}
	return st.point or { return error('ssao: sampler') }, st.linear or {
		return error('ssao: sampler')
	}
}

// render_view is Bevy's `ssao` node: the three compute passes for one view.
// A pipeline that is not ready yet skips the frame; the forward shader then
// reads the white fallback (no occlusion).
fn (mut st SsaoState) render_view(view &render.ExtractedView, info &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
	key := view.entity.to_bits()
	settings := st.requests[key] or { return }
	data := prepass_data(render.ViewKey(key)) or { return }
	depth := data.depth or { return }
	normal := data.normal or { return }
	width := if view.viewport[2] > 0 { view.viewport[2] } else { info.width }
	height := if view.viewport[3] > 0 { view.viewport[3] } else { info.height }
	format := st.storage_format()
	mut textures := st.views[key] or {
		t := create_ssao_textures(width, height, format)!
		st.views[key] = t
		t
	}
	if textures.width != width || textures.height != height {
		next := create_ssao_textures(width, height, format)!
		textures.destroy()
		st.views[key] = next
		textures = next
	}
	mut defs := []shader.ShaderDefVal{}
	if format == .r16_float {
		defs << shader.def_bool('USE_R16FLOAT', true)
	}
	slices, samples := settings.sample_counts()
	mut ssao_defs := defs.clone()
	ssao_defs << shader.def_int('SLICE_COUNT', i32(slices))
	ssao_defs << shader.def_int('SAMPLES_PER_SLICE_SIDE', i32(samples))
	mut cache := render.pipeline_cache()
	preprocess_id := cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
		label:         'ssao_preprocess_depth_pipeline'
		shader_module: 'pbr::ssao::preprocess_depth'
		shader_defs:   defs
	})
	ssao_id := cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
		label:         'ssao_ssao_pipeline'
		shader_module: 'pbr::ssao::ssao'
		shader_defs:   ssao_defs
	})
	denoise_id := cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
		label:         'ssao_spatial_denoise_pipeline'
		shader_module: 'pbr::ssao::spatial_denoise'
		shader_defs:   defs
	})
	preprocess := cache.get_compute_pipeline(preprocess_id) or { return }
	ssao_pipeline := cache.get_compute_pipeline(ssao_id) or { return }
	denoise := cache.get_compute_pipeline(denoise_id) or { return }
	point, linear := st.samplers()!
	uniform := view_uniform(view, ctx.globals.frame_count)
	view_bytes := uniform.bytes()
	mut settings_bytes := []u8{len: 16}
	unsafe {
		*(&f32(&settings_bytes[0])) = settings.radius
		*(&f32(&settings_bytes[4])) = settings.constant_object_thickness
	}
	// Preprocess depth: 16x16 pixels per 8x8 workgroup.
	mut pass := render.ComputePass.begin('ssao_preprocess_depth')
	pass.set_pipeline(preprocess)
	pass.set_view(0, depth.view)
	for i in 0 .. ssao_mips {
		pass.set_view(1 + i, textures.preprocessed_depth.storage(i))
	}
	pass.set_sampler(0, point.handle)
	pass.set_uniforms(shader.ub_view, view_bytes)
	pass.dispatch(ceil_div(width, 16), ceil_div(height, 16), 1)
	pass.end()
	// SSAO: 8x8 pixels per workgroup.
	pass = render.ComputePass.begin('ssao')
	pass.set_pipeline(ssao_pipeline)
	pass.set_view(0, textures.preprocessed_depth.texture.view)
	pass.set_view(1, normal.view)
	pass.set_view(3, textures.noisy.storage(0))
	pass.set_view(4, textures.depth_differences.storage(0))
	pass.set_sampler(0, point.handle)
	pass.set_sampler(1, linear.handle)
	pass.set_uniforms(shader.ub_view, view_bytes)
	pass.set_uniforms(2, settings_bytes)
	pass.dispatch(ceil_div(width, 8), ceil_div(height, 8), 1)
	pass.end()
	// Spatial denoise.
	pass = render.ComputePass.begin('ssao_spatial_denoise')
	pass.set_pipeline(denoise)
	pass.set_view(0, textures.noisy.texture.view)
	pass.set_view(1, textures.depth_differences.texture.view)
	pass.set_view(2, textures.ssao.storage(0))
	pass.set_sampler(0, point.handle)
	pass.dispatch(ceil_div(width, 8), ceil_div(height, 8), 1)
	pass.end()
	st.ready[key] = true
}

fn ceil_div(a int, b int) int {
	return (a + b - 1) / b
}

// bind_ssao_texture binds a view's SSAO result in view 6 for a forward
// pipeline that reads it, or the white fallback (visibility 1) when SSAO
// did not run this frame.
fn bind_ssao_texture(view render.ViewKey, mut pass render.TrackedRenderPass) bool {
	ctx := render.context()
	fallback := ctx.fallback or { return false }
	mut texture := fallback.texture(.d2).view
	if st := ssao_state() {
		if st.ready[u64(view)] {
			if t := st.views[u64(view)] {
				texture = t.ssao.texture.view
			}
		}
	}
	pass.set_view(ssao_view_slot, texture)
	return true
}

// destroy releases the textures and samplers while the device is alive.
fn (mut st SsaoState) destroy() {
	for _, t in st.views {
		t.destroy()
	}
	st.views.clear()
	st.ready.clear()
	if s := st.point {
		s.destroy()
	}
	if s := st.linear {
		s.destroy()
	}
	st.point = none
	st.linear = none
	st.format = none
}
