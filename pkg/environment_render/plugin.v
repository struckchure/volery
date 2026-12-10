@[has_globals]
module environment_render

import log
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.extract
import volery.pkg.render

pub const environment_view_slot = 2
pub const environment_sampler_slot = 2
// environment_uniform_offset is where the environment's 64 bytes sit in the
// forward shader's per-view fragment block 6 (pbr binds the block).
pub const environment_uniform_offset = 64

struct PreparedEnvironmentView {
	light          GpuEnvironmentMap
	enabled        bool
	skybox         ?GpuEnvironmentMap
	uniform        []u8
	skybox_uniform []u8
	pipeline       render.CachedRenderPipelineId
}

// This context owner holds only fallback/sampler and per-frame borrowed assets.
// RenderAssetPlugin owns uploaded maps, PipelineCache owns pipelines/shaders.
@[heap]
pub struct EnvironmentState {
	context voidptr
	ids     EnvironmentIds
mut:
	snapshots map[u64]EnvironmentView
	views     map[u64]PreparedEnvironmentView
	fallback  ?GpuEnvironmentMap
	sampler   ?render.Sampler
	// Generated maps (generate.v), by key.
	generated         map[string]GeneratedMap
	generated_pending map[string]GeneratedSource
	generated_used    map[string]bool
	// external are environment maps other plugins render, by key (the
	// atmosphere's, `atmosphere_key_prefix`).
	external map[string]GpuEnvironmentMap
}

__global environment_state_ptr = unsafe { nil }

// environment_state returns the owner only when it belongs to the current render context.
pub fn environment_state() ?&EnvironmentState {
	if environment_state_ptr == unsafe { nil } { return none }
	st := unsafe { &EnvironmentState(environment_state_ptr) }
	if st.context != voidptr(render.context()) { return none }
	return st
}

pub struct EnvironmentPlugin {}

// build installs asset preparation, camera extraction, skybox drawing and device cleanup.
// Add after RenderPlugin, before geometry hooks; skybox then precedes transparent
// geometry. Depth writes are disabled, so opaque-first registration also works.
pub fn (p EnvironmentPlugin) build(mut a app.App) {
	if !a.is_plugin_added[asset.AssetPlugin]() {
		a.add_plugins(asset.AssetPlugin{})
	}
	if !a.is_plugin_added[render.PhasePlugin]() {
		a.add_plugins(render.PhasePlugin{})
	}
	asset.init_asset[environment.EnvironmentMap](mut a)
	a.add_plugins(render.RenderAssetPlugin[environment.EnvironmentMap, GpuEnvironmentMap]{
		prepare: prepare_environment
		destroy: destroy_environment
	})
	mut world := a.world_mut()
	st := &EnvironmentState{
		context: voidptr(render.context())
		ids:     register_environment_ids(mut world)
	}
	environment_state_ptr = voidptr(st)
	mut ctx := render.context()
	// Scene-linear skybox and receivers share the canonical camera tone pass.
	ctx.linear_3d = true
	ctx.add_background_view_hook(draw_skybox)
	ptr := voidptr(st)
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &EnvironmentState(ptr) }
		state.destroy()
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractEnvironments{ state: ptr }))
	sub.add_systems(render.render_schedule, ecs.system(PrepareEnvironments{ state: ptr })
		.in_set(ecs.set(render.RenderSystems.prepare_views)))
}

struct ExtractEnvironments {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractEnvironments) run() ! {
	mut st := unsafe { &EnvironmentState(s.state) }
	st.snapshots.clear()
	st.views.clear()
	main := s.extract.get().main_world()
	for view in render.context().views {
		if view.core != .core_3d { continue }
		snapshot := extract_view(main, st.ids, &view) or {
			log.error(err.msg())
			continue
		}
		st.snapshots[view.entity.to_bits()] = snapshot
	}
}

struct PrepareEnvironments {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareEnvironments) run() ! {
	mut ctx := render.context()
	if !ctx.device.ready { return }
	mut st := unsafe { &EnvironmentState(s.state) }
	st.views.clear()
	if st.snapshots.len == 0 { return }
	if st.fallback == none {
		black := environment.EnvironmentMap.solid([f32(0), 0, 0, 1]!)
		st.fallback = prepare_environment(&black, mut ctx)!
	}
	if st.sampler == none {
		st.sampler = render.create_sampler(render.SamplerDescriptor{})!
	}
	st.build_generated_maps(mut ctx)
	store := render.render_assets[GpuEnvironmentMap]()
	for view in ctx.views {
		key := view.entity.to_bits()
		snapshot := st.snapshots[key] or { continue }
		mut light := st.fallback or { continue }
		mut enabled := false
		if snapshot.light_key.starts_with(atmosphere_key_prefix) {
			// Off (fallback) until the atmosphere renders the map.
			if m := st.external[snapshot.light_key] {
				light = m
				enabled = true
			}
		} else if snapshot.light_key.starts_with(generated_key_prefix) {
			// Off (fallback) while generating or without compute.
			if generated := st.generated[snapshot.light_key] {
				light = generated.map
				enabled = true
			}
		} else if snapshot.light_key != '' {
			light = store.get_by_key(snapshot.light_key) or { continue }
			enabled = true
		}
		params := snapshot.params(light.mips, enabled) or {
			log.error(err.msg())
			continue
		}
		mut skybox := ?GpuEnvironmentMap(none)
		mut skybox_uniform := []u8{}
		mut pipeline := render.CachedRenderPipelineId(0)
		if snapshot.skybox_key != '' {
			// Pending skybox never suppresses valid IBL/fog on the geometry.
			if image := store.get_by_key(snapshot.skybox_key) {
				skybox = image
				skybox_uniform = skybox_params(&view, snapshot)!
				mut cache := render.pipeline_cache()
				pipeline = cache.queue_render_pipeline(skybox_pipeline(view.format))
			}
		}
		st.views[key] = PreparedEnvironmentView{
			light:          light
			enabled:        enabled
			skybox:         skybox
			uniform:        params.bytes()
			skybox_uniform: skybox_uniform
			pipeline:       pipeline
		}
	}
}

// destroy releases owned fallback/sampler resources and forgets borrowed per-view handles.
// Call while the canonical device is alive, normally through its cleanup hook.
pub fn (mut st EnvironmentState) destroy() {
	// Forget all borrowed handles before RenderAssetPlugin releases maps.
	st.views.clear()
	st.snapshots.clear()
	st.destroy_generated_maps()
	if fallback := st.fallback { destroy_environment(&fallback) }
	if sampler := st.sampler { sampler.destroy() }
	st.fallback = none
	st.sampler = none
}

// bind_environment is allocation-free and performs only lookup/tracked binding.
// The view's uniform bytes go into pbr's per-view block (`environment_uniform`).
pub fn bind_environment(key render.ViewKey, mut pass render.TrackedRenderPass) render.DrawResult {
	st := environment_state() or { return .skip }
	view := st.views[u64(key)] or { return .skip }
	sampler := st.sampler or { return .skip }
	pass.set_view(environment_view_slot, view.light.texture.view)
	pass.set_sampler(environment_sampler_slot, sampler.handle)
	return .success
}

// view_environment_light returns the environment map a view's receivers
// sample this frame (the black fallback when it has none) and whether it
// has one; none while the view is not prepared. Reflection probes copy it
// into their array.
pub fn view_environment_light(key render.ViewKey) ?(GpuEnvironmentMap, bool) {
	st := environment_state() or { return none }
	view := st.views[u64(key)] or { return none }
	return view.light, view.enabled
}

// environment_uniform returns a view's environment bytes (EnvironmentParams,
// `environment_uniform_size` of them).
pub fn environment_uniform(key render.ViewKey) ?[]u8 {
	st := environment_state() or { return none }
	view := st.views[u64(key)] or { return none }
	return view.uniform
}
