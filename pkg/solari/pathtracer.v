module solari

import volery.pkg.app
import volery.pkg.math
import volery.pkg.render

const pathtracer_src = $embed_file('shaders/pathtracer.glsl')

// ViewAccumulation is one pathtraced view's state (Bevy's
// `PathtracerAccumulationTexture`).
struct ViewAccumulation {
mut:
	accumulation    ?render.Texture // rgba32f: running mean, sample count in alpha
	output          ?render.Texture // rgba16f: what the view shows
	width           int
	height          int
	clip_from_world math.Mat4
}

struct PathtracerState {
mut:
	failed   bool
	library  ?render.NativeLibrary
	pipeline ?render.NativeComputePipeline
	views    map[u64]ViewAccumulation
}

fn (p PathtracingPlugin) build(mut _ app.App) {
	state := &PathtracerState{}
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [state] (view &render.ExtractedView, target &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		// Bevy runs the pathtracer after the main pass, before tonemapping:
		// the first pre-tonemapping stage here.
		if stage != render.pre_tonemapping_stages[0] {
			return source
		}
		mut st := unsafe { state }
		return st.pathtrace(view, target, source, ctx)
	})
}

fn (mut st PathtracerState) pipeline() !render.NativeComputePipeline {
	if p := st.pipeline {
		return p
	}
	lib := render.NativeLibrary.compile(pathtracer_src.to_string(), .compute, 'pathtracer.glsl')!
	p := render.NativeComputePipeline.new(&lib)!
	st.library = lib
	st.pipeline = p
	return p
}

fn (mut st PathtracerState) pathtrace(view &render.ExtractedView, target &render.ViewTargetInfo, source render.Texture, _ &render.RenderContext) render.Texture {
	reg := registry
	if st.failed || isnil(reg.scene) {
		return source
	}
	mut scene := reg.scene
	key := view.entity.to_bits()
	reset_requested := scene.snap.cameras[key] or { return source } // not a pathtracer camera
	if !scene.ready {
		return source
	}
	pipeline := st.pipeline() or {
		logger.error('pathtracer pipeline: ${err.msg()}')
		st.failed = true
		return source
	}
	w := target.width
	h := target.height
	clip_from_world := view.clip_from_view.mul_mat4(view.world_from_view.inverse())
	mut acc := st.views[key] or { ViewAccumulation{} }
	mut reset := reset_requested
	if acc.width != w || acc.height != h {
		if t := acc.accumulation {
			t.destroy()
		}
		if t := acc.output {
			t.destroy()
		}
		acc.accumulation = render.create_texture(render.TextureDescriptor{
			label:  'pathtracer accumulation'
			width:  w
			height: h
			format: .rgba32_float
			usage:  render.TextureUsages{
				texture_binding: false
				storage_binding: true
			}
		}, []) or {
			logger.error('pathtracer accumulation texture: ${err.msg()}')
			st.failed = true
			return source
		}
		acc.output = render.create_texture(render.TextureDescriptor{
			label:  'pathtracer output'
			width:  w
			height: h
			format: .rgba16_float
			usage:  render.TextureUsages{
				texture_binding: true
				storage_binding: true
			}
		}, []) or {
			logger.error('pathtracer output texture: ${err.msg()}')
			st.failed = true
			return source
		}
		acc.width = w
		acc.height = h
		reset = true
	}
	// Restart when the camera moves (Bevy's pathtracer leaves that to
	// `reset`; a moving camera would otherwise smear).
	if acc.clip_from_world != clip_from_world {
		reset = true
		acc.clip_from_world = clip_from_world
	}
	st.views[key] = acc
	// The View block (std140): world_from_clip, world_position, viewport,
	// params (exposure, light count, reset).
	world_from_clip := clip_from_world.inverse()
	mut u := []u8{}
	put_f32s(mut u, world_from_clip.to_cols_array()[..])
	put_f32s(mut u, [view.world_position.x, view.world_position.y, view.world_position.z, 1, 0,
		0, f32(w), f32(h), view.exposure, f32(scene.light_count), if reset { f32(1) } else { 0 },
		0])
	tex := scene.texture or { return source }
	accumulation := acc.accumulation or { return source }
	output := acc.output or { return source }
	buffers := [unsafe { nil }, scene.vertices or { return source }.handle,
		scene.indices or { return source }.handle, scene.materials or { return source }.handle,
		scene.transforms or { return source }.handle, scene.instances or { return source }.handle,
		scene.lights or { return source }.handle, scene.directional or { return source }.handle]
	tlas := scene.tlas or { return source }
	mut pass := render.ComputePass.begin('solari pathtracer')
	ok := render.native_dispatch_in_compute_pass(&pipeline, render.NativeComputeBindings{
		buffers:        buffers
		textures:       [accumulation.native_handle(), output.native_handle(), tex.native_handle()]
		sampler_index:  2
		uniforms:       u
		uniforms_index: 8
		tlas:           &tlas
		tlas_index:     0
	}, [(w + 7) / 8, (h + 7) / 8, 1]!, [8, 8, 1]!)
	pass.end()
	if !ok {
		return source
	}
	return output
}
