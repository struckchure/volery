module render

import volery.pkg.ecs
import volery.internal.sokol_gfx as sg
import volery.pkg.window

// DeviceCleanupHook runs while the device and native surface are still alive.
// Hooks persist across reopen, run in reverse registration order, and must reset
// borrowed handles as well as destroy resources they own. Do not shut down sokol
// or register hooks from a hook.
pub type DeviceCleanupHook = fn (mut ctx RenderContext)

pub fn (mut ctx RenderContext) register_device_cleanup(hook DeviceCleanupHook) {
	ctx.device_cleanup_hooks << hook
}

// shutdown is the sole device teardown edge, shared by window removal and exit.
// CPU plugin registrations survive so the same app can open another window.
pub fn (mut ctx RenderContext) shutdown() {
	if !ctx.device.ready {
		return
	}
	for i := ctx.device_cleanup_hooks.len - 1; i >= 0; i-- {
		ctx.device_cleanup_hooks[i](mut ctx)
	}
	if p := contexts[phases_key] {
		mut phases := unsafe { &RenderPhases(p) }
		phases.pipeline_cache.reset_device()
		for mut phase in phases.binned {
			phase.views.clear()
		}
		for mut phase in phases.sorted {
			phase.views.clear()
		}
	}
	for _, pipeline in ctx.blit.pipelines {
		sg.destroy_pipeline(pipeline)
	}
	for shader in ctx.blit.shaders {
		if s := shader {
			sg.destroy_shader(s)
		}
	}
	ctx.blit = BlitPipelines{}
	ctx.destroy_tonemapping()
	for _, shader in shader_cache {
		sg.destroy_shader(shader)
	}
	shader_cache.clear()
	ctx.texture_cache.destroy()
	for _, texture in ctx.image_targets {
		texture.destroy()
	}
	ctx.image_targets.clear()
	if f := ctx.fallback {
		f.destroy()
	}
	if f := ctx.fallback_zero {
		f.destroy()
	}
	ctx.fallback = none
	ctx.fallback_zero = none
	if sampler := ctx.sampler {
		sampler.destroy()
	}
	ctx.sampler = none
	ctx.shaders = none
	ctx.pending_screenshots.clear()
	ctx.pending_texture_screenshots.clear()
	sg.shutdown()
	if surface := ctx.device.surface {
		match surface {
			window.MetalSurface { sg.metal_shutdown() }
			window.D3d11Surface { sg.d3d11_shutdown() }
			window.GlSurface {}
		}
	}
	ctx.device = RenderDevice{}
}

// shutdown shuts down the current render owner if a renderer is installed.
// Window backends call this before destroying native windows or GL contexts.
pub fn shutdown() {
	if p := contexts[render_app.name] {
		mut ctx := unsafe { &RenderContext(p) }
		ctx.shutdown()
	}
}

// release_window must run before the backend destroys this window's surface.
// The first extracted window owns the single device; other windows do not.
pub fn release_window(entity ecs.Entity) {
	if p := contexts[render_app.name] {
		mut ctx := unsafe { &RenderContext(p) }
		if ctx.device.ready && ctx.device.window_entity == entity {
			ctx.shutdown()
		}
	}
}

fn (mut ctx RenderContext) reconcile_device_window() {
	if !ctx.device.ready || ctx.device.surface == none {
		return
	}
	for window in ctx.windows {
		if window.entity == ctx.device.window_entity {
			return
		}
	}
	ctx.shutdown()
}

fn (mut ctx RenderContext) destroy_tonemapping() {
	key := voidptr(ctx)
	if p := tonemapping_states[key] {
		mut state := unsafe { &TonemappingState(p) }
		for _, pipeline in state.pipelines {
			sg.destroy_pipeline(pipeline)
		}
		for _, shader in state.shaders {
			sg.destroy_shader(shader)
		}
		if luts := state.luts {
			luts.tony_mc_mapface.destroy()
			luts.agx.destroy()
			luts.blender_filmic.destroy()
			luts.sampler.destroy()
		}
		if sampler := state.sampler {
			sampler.destroy()
		}
		tonemapping_states.delete(key)
	}
}
