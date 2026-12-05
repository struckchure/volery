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
	ctx.pending_window_screenshots.clear()
	ctx.pending_texture_screenshots.clear()
	if ctx.diagnostics != unsafe { nil } {
		// Queries belong to the device; a new device makes a new timer.
		mut r := unsafe { ctx.diagnostics }
		r.destroy_gpu()
		r.gpu_off = false
	}
	sg.shutdown()
	ctx.device.destroy_surfaces()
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
// It releases the window's surface state; the device shuts down with the
// last window's surface (another window takes over as owner before that).
pub fn release_window(entity ecs.Entity) {
	if p := contexts[render_app.name] {
		mut ctx := unsafe { &RenderContext(p) }
		ctx.release_surface(entity)
	}
}

fn (mut ctx RenderContext) release_surface(entity ecs.Entity) {
	if !ctx.device.ready {
		return
	}
	if entity.to_bits() !in ctx.device.surfaces && entity != ctx.device.window_entity {
		return
	}
	if !ctx.device.remove_surface(entity) {
		ctx.shutdown()
	}
}

// reconcile_device_window releases the surfaces of windows that are no
// longer extracted; losing the last one shuts the device down. A headless
// device (no surface) is left alone.
fn (mut ctx RenderContext) reconcile_device_window() {
	if !ctx.device.ready || ctx.device.surface == none {
		return
	}
	mut live := map[u64]bool{}
	for w in ctx.windows {
		live[w.entity.to_bits()] = true
	}
	mut gone := []ecs.Entity{}
	for bits, _ in ctx.device.surfaces {
		if bits !in live {
			gone << ecs.Entity.from_bits(bits)
		}
	}
	owner := ctx.device.window_entity
	if owner.to_bits() !in live && owner !in gone {
		gone << owner
	}
	for e in gone {
		if !ctx.device.ready {
			return
		}
		ctx.release_surface(e)
	}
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
