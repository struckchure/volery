module pbr

import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.render

// request_prepass_debug queues an untonemapped, raw-value diagnostic texture.
// It does not implicitly enable a prepass or replace the camera's main target.
// Request before the render frame's prepare stage; consume via the accessor.
pub fn request_prepass_debug(view ecs.Entity, normal bool) ! {
	mut state := prepass_state() or { return error('prepass debug: plugin is not installed') }
	state.debug_requests[view.to_bits()] = normal
}

// prepass_debug_texture borrows RGBA8 unorm diagnostic output through the next
// request/resize/removal. Readback remains the canonical render screenshot API.
pub fn prepass_debug_texture(key render.ViewKey) ?render.Texture {
	st := prepass_state() or { return none }
	view := st.views[u64(key)] or { return none }
	if !view.ready { return none }
	return view.debug
}

fn prepass_debug_pipeline() render.RenderPipelineDescriptor {
	return render.RenderPipelineDescriptor{
		label:         'prepass_debug'
		shader_module: 'pbr::render::prepass_debug'
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{ format: .rgba8_unorm }]
		}
	}
}

// draw_debug returns false, allocating nothing, while the debug pipeline is
// not ready (Bevy's nodes skip); an allocated output is therefore drawn.
fn (mut st PrepassState) draw_debug(key u64, normal bool) !bool {
	mut view := st.views[key] or { return error('prepass debug: camera not prepared') }
	target := view.target or { return error('prepass debug: missing targets') }
	source := if normal { target.normal } else { target.copy } or {
		return error('prepass debug: selected prepass was not requested')
	}
	cache := render.pipeline_cache()
	cache.get_render_pipeline(st.debug_pipeline) or { return false }
	width, height := source.descriptor.width, source.descriptor.height
	if old := view.debug {
		if old.descriptor.width != width || old.descriptor.height != height {
			next := create_prepass_debug_texture(width, height)!
			old.destroy()
			view.debug = next
		}
	} else {
		view.debug = create_prepass_debug_texture(width, height)!
	}
	output := view.debug or { return error('prepass debug: output allocation failed') }
	mut pass := render.begin_color_pass(output)!
	defer { pass.end() }
	if !pass.set_cached_pipeline(cache, st.debug_pipeline) { return false }
	sampler := st.sampler or { return error('prepass debug: missing sampler') }
	options := [if normal { f32(1) } else { f32(0) }, f32(0), 0, 0]!
	pass.set_uniforms(3, unsafe { (&u8(&options)).vbytes(16) })
	pass.set_view(0, source.view)
	pass.set_sampler(0, sampler.handle)
	pass.draw(0, 3, 1)
	return true
}

fn create_prepass_debug_texture(width int, height int) !render.Texture {
	return render.create_texture(render.TextureDescriptor{
		label:  'prepass_raw_diagnostic'
		width:  width
		height: height
		format: .rgba8_unorm
		usage:  render.TextureUsages{ render_attachment: true }
	}, [])
}

// prepass_debug_reference is the numeric CPU contract for screenshot probes.
// It deliberately applies no exposure, gamma transfer, tone mapping or dither.
pub fn prepass_debug_reference(sample [4]f32, normal bool) math.Vec3 {
	if normal {
		return if sample[3] > 0.5 {
			math.Vec3{sample[0], sample[1], sample[2]}.mul_scalar(0.5) + math.Vec3{0.5, 0.5, 0.5}
		} else {
			math.Vec3{}
		}
	}
	return math.Vec3{sample[0], sample[0], sample[0]}
}
