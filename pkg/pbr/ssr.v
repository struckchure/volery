@[has_globals]
module pbr

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.extract
import volery.pkg.render
import volery.pkg.shader

// Screen-space reflections (Bevy's `ScreenSpaceReflections` and
// `ScreenSpaceReflectionsPlugin`, bevy_pbr/src/ssr, Bevy 0.20.1): a
// fullscreen raymarch over the deferred G-buffer between the deferred
// lighting pass and the forward draws. Deferred only, as in Bevy: forward
// materials neither show nor receive reflections.
//
// Volery differences (spec §3.7): Bevy's lighting pass writes the main
// texture and SSR copies it into the other post-process texture; Volery's
// deferred lighting runs inside the main pass, so with SSR it renders off
// screen before the main pass and the SSR pass draws into the main pass in
// its place. No STBN texture: Bevy's procedural PCG noise. On macOS GL 4.1
// SSR stays on (Bevy turns it off on WebGL2 for a naga depth-sampling bug
// that sokol's GLSL does not have).

// SsrRange is a range of values, `start` to `end` (Bevy's `Range<f32>`).
pub struct SsrRange {
pub:
	start f32
	end   f32
}

// ScreenSpaceReflections enables screen-space reflections for a camera
// (Bevy's). They need deferred rendering in order to appear, so they also
// require `DepthPrepass` and `DeferredPrepass`; deferred rendering itself is
// not enabled automatically (`DefaultOpaqueRendererMethod` or a material's
// `opaque_render_method`).
//
// As with all screen-space techniques, SSR can only reflect objects on
// screen. Defaults are Bevy's, from
// https://gist.github.com/h3r2tic/9c8356bdaefbe80b1a22ae0aaee192db?permalink_comment_id=4552149#gistcomment-4552149
pub struct ScreenSpaceReflections {
pub:
	// min_perceptual_roughness is the perceptual roughness range over which
	// SSR fades in: it begins to appear at `start` and is fully active at
	// `end`.
	min_perceptual_roughness SsrRange = SsrRange{0.08, 0.12}
	// max_perceptual_roughness is the range over which SSR fades out: it
	// begins to fade at `start` and is gone at `end`.
	max_perceptual_roughness SsrRange = SsrRange{0.55, 0.6}
	// thickness is the assumed thickness of depth-buffer fragments: the
	// raymarch only has 2.5D information.
	thickness f32 = 0.25
	// linear_steps is the number of regular steps to find an initial
	// intersection. Must not be zero.
	linear_steps u32 = 10
	// linear_march_exponent is applied in the linear part of the march (1:
	// equidistant steps). Bevy's shader does not read it yet; neither does
	// Volery's.
	linear_march_exponent f32 = 1
	// edge_fadeout is the range over which SSR fades out at the screen's
	// edges, as a fraction of the screen: none at `start`, fully active at
	// `end`.
	edge_fadeout SsrRange
	// bisection_steps is the number of binary-search steps once the linear
	// search found an intersection.
	bisection_steps u32 = 5
	// use_secant approximates the hit with the secant method.
	use_secant bool = true
}

// required returns the components SSR requires (Bevy's
// `#[require(DepthPrepass, DeferredPrepass)]`).
pub fn (s ScreenSpaceReflections) required() []ecs.Required {
	return [ecs.require(environment.DepthPrepass{}), ecs.require(environment.DeferredPrepass{})]
}

// uniform_bytes packs the settings as the shader's block 3 (Bevy's
// `ScreenSpaceReflectionsUniform`, the u32s as ints), 48 bytes.
pub fn (s ScreenSpaceReflections) uniform_bytes() []u8 {
	mut b := []u8{len: 48}
	unsafe {
		mut f := &f32(&b[0])
		mut i := &i32(&b[0])
		f[0] = s.min_perceptual_roughness.start
		f[1] = s.min_perceptual_roughness.end
		f[2] = s.max_perceptual_roughness.start
		f[3] = s.max_perceptual_roughness.end
		f[4] = s.edge_fadeout.end
		f[5] = s.edge_fadeout.start
		f[6] = s.thickness
		i[7] = i32(s.linear_steps)
		f[8] = s.linear_march_exponent
		i[9] = i32(s.bisection_steps)
		i[10] = if s.use_secant { i32(1) } else { i32(0) }
	}
	return b
}

const ssr_settings_block = 3
const ssr_color_view = 20
const ssr_color_sampler = 6

@[heap]
struct SsrState {
	context voidptr
	ssr_id  ecs.ComponentId
mut:
	requests  map[u64]ScreenSpaceReflections
	colors    map[u64]render.Texture
	ready     map[u64]bool
	pipelines map[string]render.CachedRenderPipelineId
	linear    ?render.Sampler
}

__global ssr_state_ptr = unsafe { nil }

fn ssr_state() ?&SsrState {
	if ssr_state_ptr == unsafe { nil } { return none }
	st := unsafe { &SsrState(ssr_state_ptr) }
	if st.context != voidptr(render.context()) { return none }
	return st
}

// ssr_draws_lighting reports whether the SSR pass lights a view's deferred
// pixels this frame in place of the deferred lighting pass.
fn ssr_draws_lighting(view_key u64) bool {
	st := ssr_state() or { return false }
	return st.ready[view_key] or { false }
}

// ScreenSpaceReflectionsPlugin runs SSR for cameras with
// `ScreenSpaceReflections` (Bevy's plugin; `PbrPlugin` adds it after
// `DeferredPlugin`).
pub struct ScreenSpaceReflectionsPlugin {}

// build installs extraction, the off-screen lighting before the main pass
// and the SSR pass at its start.
pub fn (p ScreenSpaceReflectionsPlugin) build(mut a app.App) {
	if !a.is_plugin_added[DeferredPlugin]() {
		a.add_plugins(DeferredPlugin{})
	}
	mut world := a.world_mut()
	st := &SsrState{
		context: voidptr(render.context())
		ssr_id:  world.register_component[ScreenSpaceReflections]()
	}
	ptr := voidptr(st)
	ssr_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &SsrState(ptr) }
		state.destroy()
	})
	// Both hooks are registered after the deferred plugin's: the G-buffer
	// exists before the off-screen lighting, and the deferred lighting hook
	// sees `ssr_draws_lighting` before this one draws.
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, info &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut state := unsafe { &SsrState(ptr) }
		state.prepare_view(view, info)!
	})
	ctx.add_background_view_hook(fn [ptr] (view &render.ExtractedView, mut ctx render.RenderContext) {
		mut state := unsafe { &SsrState(ptr) }
		state.draw(view)
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractSsr{ state: ptr }))
}

struct ExtractSsr {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

// run is Bevy's `ExtractComponent` for `ScreenSpaceReflections`: 3D
// cameras with the component.
fn (mut s ExtractSsr) run() ! {
	mut st := unsafe { &SsrState(s.state) }
	main := s.extract.get().main_world()
	st.requests.clear()
	st.ready.clear()
	ctx := render.context()
	for view in ctx.views {
		if view.core != .core_3d { continue }
		ptr := main.get_by_id(view.entity, st.ssr_id) or { continue }
		st.requests[view.entity.to_bits()] = unsafe { *&ScreenSpaceReflections(ptr) }
	}
}

fn ssr_pipeline(format render.ViewTargetFormat) render.RenderPipelineDescriptor {
	return render.RenderPipelineDescriptor{
		label:         'ssr'
		shader_module: 'pbr::ssr::ssr'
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

// prepare_view lights the G-buffer off screen once the SSR pipeline is
// ready; until then the deferred lighting pass draws as without SSR.
fn (mut st SsrState) prepare_view(view &render.ExtractedView, info &render.ViewTargetInfo) ! {
	key := view.entity.to_bits()
	st.ready[key] = false
	if key !in st.requests { return }
	mut deferred := deferred_state() or { return }
	if !(deferred.ready[key] or { false }) { return }
	format_key := '${view.format.color}|${view.format.depth}|${view.format.sample_count}'
	pipeline := st.pipelines[format_key] or {
		id := render.pipeline_cache().queue_render_pipeline(ssr_pipeline(view.format))
		st.pipelines[format_key] = id
		id
	}
	if render.pipeline_cache().get_render_pipeline(pipeline) == none { return }
	if st.linear == none {
		st.linear = render.create_sampler(render.SamplerDescriptor{
			min_filter:    .linear
			mag_filter:    .linear
			mipmap_filter: .nearest
		})!
	}
	mut stale := true
	if old := st.colors[key] {
		d := old.descriptor
		stale = d.width != info.width || d.height != info.height || d.format != view.format.color
		if stale {
			old.destroy()
		}
	}
	if stale {
		st.colors[key] = render.create_texture(render.TextureDescriptor{
			label:  'ssr_deferred_lighting'
			width:  info.width
			height: info.height
			format: view.format.color
			usage:  render.TextureUsages{
				render_attachment: true
				texture_binding:   true
			}
		}, [])!
	}
	color := st.colors[key] or { return }
	clear := view.clear or { [f32(0), 0, 0, 0]! }
	st.ready[key] = deferred.light_offscreen(view, color, clear)!
}

// draw is Bevy's `screen_space_reflections` node, at the start of the main
// pass: the lit G-buffer plus reflections, on deferred pixels only, writing
// the G-buffer pass's depth as the lighting pass does.
fn (mut st SsrState) draw(view &render.ExtractedView) {
	key := view.entity.to_bits()
	if !(st.ready[key] or { false }) { return }
	settings := st.requests[key] or { return }
	color := st.colors[key] or { return }
	linear := st.linear or { return }
	deferred := deferred_state() or { return }
	targets := deferred.targets[key] or { return }
	ms := mesh_material_state()
	vd := ms.views[key] or { return }
	format_key := '${view.format.color}|${view.format.depth}|${view.format.sample_count}'
	pipeline := st.pipelines[format_key] or { return }
	mut pass := render.TrackedRenderPass{}
	if !pass.set_cached_pipeline(render.pipeline_cache(), pipeline) { return }
	if bind_standard_view(render.ViewKey(key), &PreparedMaterial{}, mut pass) != .success {
		return
	}
	pass.set_uniforms(shader.ub_view_fragment, vd.uniform.bytes())
	pass.set_uniforms(ssr_settings_block, settings.uniform_bytes())
	pass.set_view(3, targets.depth.view)
	pass.set_view(4, targets.gbuffer.view)
	pass.set_view(5, targets.pass_id.view)
	pass.set_view(ssr_color_view, color.view)
	pass.set_sampler(ssr_color_sampler, linear.handle)
	pass.draw(0, 3, 1)
}

// destroy releases the textures and sampler while the device is alive.
fn (mut st SsrState) destroy() {
	for _, t in st.colors {
		t.destroy()
	}
	st.colors.clear()
	st.ready.clear()
	st.pipelines.clear()
	if s := st.linear {
		s.destroy()
	}
	st.linear = none
}
