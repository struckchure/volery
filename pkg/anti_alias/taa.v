module anti_alias

import log
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.extract
import volery.pkg.math
import volery.pkg.render
import volery.pkg.shader

// Temporal anti-aliasing (Bevy 0.20's bevy_anti_alias/src/taa): each frame
// the view is rendered with a subpixel jitter (the Halton (2, 3) sequence)
// and blended with its history, reprojected through the motion-vector
// prepass (`shaders/anti_alias/taa.glsl`). It runs in the
// `early_post_process` stage, before motion blur and bloom (Bevy's
// `Core3dSystems::EarlyPostProcess`).
//
// Divergences: Bevy's extraction sets the main world's `reset` back to
// false; Volery's extraction reads the main world only, so a `reset: true`
// is honoured once per change of the component (inserting it, or writing
// it) and the main-world flag stays as written. History textures belong to
// the view (Bevy takes them from the texture cache, whose keys there carry
// the label); a new or resized history starts with a reset frame.

// TemporalAntiAliasing applies temporal anti-aliasing to a 3D camera
// (Bevy's `TemporalAntiAliasing`, alias `Taa`).
//
// TAA is a form of image smoothing/filtering, like multisample
// anti-aliasing (MSAA) or fast approximate anti-aliasing (FXAA). It works
// by blending (averaging) each frame with the past few frames.
//
// Pros: it filters more types of aliasing than MSAA, such as textures and
// singular bright pixels (specular aliasing); its cost scales with the
// view's resolution, unlike MSAA which scales with the number of
// triangles; it greatly increases the quality of stochastic rendering
// techniques such as SSAO and certain shadow map sampling methods.
//
// Cons: a chance of "ghosting", ghostly trails left behind moving objects;
// thin geometry, lighting detail or texture lines may flicker noisily or
// disappear. When the frames differ too much (fast moving objects or camera
// cuts), ghosting artifacts may occur; they are reduced at higher frame
// rates and resolutions.
//
// A camera with this component must also turn MSAA off (`render.Msaa.off`).
// TAA does not work well with alpha-blended meshes, as it requires depth
// writing to determine motion. Everything on screen must write correct
// motion vectors, or it ghosts.
pub struct TemporalAntiAliasing {
pub mut:
	// reset deletes the saved temporal history (past frames), to prevent
	// ghosting when the history no longer represents the current frame,
	// such as in sudden camera cuts. It is honoured once per change of the
	// component (see the module comment).
	reset bool = true
}

// required returns Bevy's `#[require(TemporalJitter, MipBias, DepthPrepass,
// MotionVectorPrepass)]`.
pub fn (t TemporalAntiAliasing) required() []ecs.Required {
	return [ecs.require(camera.TemporalJitter{}), ecs.require(camera.MipBias{}),
		ecs.require(environment.DepthPrepass{}), ecs.require(environment.MotionVectorPrepass{})]
}

// taa_halton_sequence is the Halton (2, 3) sequence minus 0.5, the jitter
// offsets of eight frames (Bevy's `prepare_taa_jitter`).
pub const taa_halton_sequence = [
	math.Vec2{0.0, 0.0},
	math.Vec2{0.0, -0.16666666},
	math.Vec2{-0.25, 0.16666669},
	math.Vec2{0.25, -0.3888889},
	math.Vec2{-0.375, -0.055555552},
	math.Vec2{0.125, 0.2777778},
	math.Vec2{-0.125, -0.2777778},
	math.Vec2{0.375, 0.055555582},
]!

// taa_jitter returns the jitter offset of frame `frame_count`.
pub fn taa_jitter(frame_count u32) math.Vec2 {
	return taa_halton_sequence[frame_count % u32(taa_halton_sequence.len)]
}

// taa_pass_defs returns the TAA program's defs (Bevy's `TaaPipelineKey`):
// TONEMAP for HDR cameras, RESET without history.
pub fn taa_pass_defs(tonemap bool, reset bool) []shader.ShaderDefVal {
	mut defs := []shader.ShaderDefVal{}
	if tonemap {
		defs << shader.def_bool('TONEMAP', true)
	}
	if reset {
		defs << shader.def_bool('RESET', true)
	}
	return defs
}

// TemporalAntiAliasPlugin installs temporal anti-aliasing (Bevy's
// `TemporalAntiAliasPlugin`). RenderPlugin must already be installed.
pub struct TemporalAntiAliasPlugin {}

// TaaHistory is a view's two history textures (Bevy's
// `TemporalAntiAliasHistoryTextures`), read and written in turn.
struct TaaHistory {
mut:
	textures [2]render.Texture
	// write is the texture written this frame; the other one is read.
	write int
	// fresh is set on a new history: its first frame resets.
	fresh bool = true
}

fn (h TaaHistory) destroy() {
	h.textures[0].destroy()
	h.textures[1].destroy()
}

// ExtractedTaa is a camera's settings for this frame.
struct ExtractedTaa {
	reset bool
}

@[heap]
struct TaaState {
	component ecs.ComponentId
mut:
	settings map[u64]ExtractedTaa
	// reset_ticks are the change ticks of the components whose reset was
	// honoured.
	reset_ticks map[u64]u32
	histories   map[u64]TaaHistory
	nearest     ?render.Sampler
	linear      ?render.Sampler
	warned_msaa map[u64]bool
	// frame is the main world's frame count at extraction.
	frame u32
}

// build registers the extraction (with the jitter, Bevy's
// `prepare_taa_jitter`) and the `early_post_process` hook.
pub fn (p TemporalAntiAliasPlugin) build(mut a app.App) {
	mut main := a.world_mut()
	ptr := voidptr(&TaaState{
		component: main.register_component[TemporalAntiAliasing]()
	})
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		mut state := unsafe { &TaaState(ptr) }
		if stage != .early_post_process {
			return source
		}
		state.drop_stale_histories()
		settings := state.settings[view.entity.to_bits()] or { return source }
		return apply_taa(settings, view, source, mut state, mut ctx)
	})
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &TaaState(ptr) }
		state.release()
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractTaa{ state: ptr }))
	sub.add_systems(render.render_schedule, ecs.system(PrepareTaaJitter{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.create_views)))
}

fn (mut state TaaState) release() {
	for _, h in state.histories {
		h.destroy()
	}
	state.histories.clear()
	if s := state.nearest {
		s.destroy()
		state.nearest = none
	}
	if s := state.linear {
		s.destroy()
		state.linear = none
	}
}

struct ExtractTaa {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractTaa) run() ! {
	mut state := unsafe { &TaaState(system.state) }
	main := system.extract.get().main_world()
	extract_taa(main, mut state)
	state.frame = if f := main.get_resource[app.FrameCount]() { f.count } else { u32(0) }
}

// PrepareTaaJitter sets the frame's jitter on every TAA camera with a
// `TemporalJitter` (required by `TemporalAntiAliasing`): Bevy's
// `prepare_taa_jitter`, before the view uniforms are prepared.
struct PrepareTaaJitter {
	state voidptr
}

fn (mut system PrepareTaaJitter) run() ! {
	state := unsafe { &TaaState(system.state) }
	mut ctx := render.context()
	for mut v in ctx.views {
		if v.entity.to_bits() in state.settings && v.temporal_jitter != none {
			v.temporal_jitter = taa_jitter(state.frame)
		}
	}
}

fn extract_taa(main &ecs.World, mut state TaaState) {
	state.settings.clear()
	for entity in main.entities_with_id(state.component) {
		p := main.get_by_id(entity, state.component) or { continue }
		taa := unsafe { &TemporalAntiAliasing(p) }
		key := entity.to_bits()
		mut reset := false
		if taa.reset {
			tick := if t := main.ticks_by_id(entity, state.component) { t.changed } else { u32(0) }
			if last := state.reset_ticks[key] {
				reset = last != tick
			} else {
				reset = true
			}
			state.reset_ticks[key] = tick
		}
		state.settings[key] = ExtractedTaa{
			reset: reset
		}
	}
	// Forget the cameras that lost the component (Bevy removes their
	// history textures).
	// (Extraction runs on a worker thread; the histories are destroyed by
	// the render hook, `drop_stale_histories`.)
	for key in state.reset_ticks.keys() {
		if key !in state.settings {
			state.reset_ticks.delete(key)
		}
	}
}

// drop_stale_histories destroys the histories of cameras that lost the
// component, on the render thread.
fn (mut state TaaState) drop_stale_histories() {
	for key in state.histories.keys() {
		if key !in state.settings {
			state.histories[key].destroy()
			state.histories.delete(key)
		}
	}
}

fn (mut state TaaState) samplers() !(render.Sampler, render.Sampler) {
	if n := state.nearest {
		if l := state.linear {
			return n, l
		}
	}
	nearest := render.create_sampler(render.SamplerDescriptor{
		mag_filter:    .nearest
		min_filter:    .nearest
		mipmap_filter: .nearest
	})!
	linear := render.create_sampler(render.SamplerDescriptor{
		mipmap_filter: .nearest
	}) or {
		nearest.destroy()
		return err
	}
	state.nearest = nearest
	state.linear = linear
	return nearest, linear
}

// history returns the view's history for a `source`-sized target,
// creating it (fresh) when missing or resized.
fn (mut state TaaState) history(key u64, source render.Texture) !TaaHistory {
	d := source.descriptor
	if h := state.histories[key] {
		t := h.textures[0].descriptor
		if t.width == d.width && t.height == d.height && t.format == d.format {
			return h
		}
		h.destroy()
		state.histories.delete(key)
	}
	mut textures := [2]render.Texture{}
	for i in 0 .. 2 {
		textures[i] = render.create_texture(render.TextureDescriptor{
			label:  'taa_history_${i + 1}_texture'
			width:  d.width
			height: d.height
			format: d.format
			usage:  render.TextureUsages{
				texture_binding:   true
				render_attachment: true
			}
		}, []) or {
			if i == 1 {
				textures[0].destroy()
			}
			return err
		}
	}
	h := TaaHistory{
		textures: textures
	}
	state.histories[key] = h
	return h
}

fn apply_taa(settings ExtractedTaa, view &render.ExtractedView, source render.Texture, mut state TaaState, mut ctx render.RenderContext) !render.Texture {
	key := view.entity.to_bits()
	if view.msaa > 1 {
		if key !in state.warned_msaa {
			state.warned_msaa[key] = true
			log.warn('Temporal anti-aliasing requires MSAA to be disabled')
		}
		return source
	}
	prepass := ctx.view_prepass_textures(render.ViewKey(key)) or { return source }
	motion_vectors := prepass.motion_vectors or { return source }
	depth := prepass.depth or { return source }
	mut history := state.history(key, source)!
	reset := settings.reset || history.fresh
	write := history.textures[history.write]
	read := history.textures[1 - history.write]
	d := source.descriptor
	output := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'taa'
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{
			render_attachment: true
		}
	})!
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'taa_pipeline'
		shader_module: 'anti_alias::taa'
		shader_defs:   taa_pass_defs(view.hdr, reset)
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{
				format: d.format
			}, render.ColorTargetState{
				format: d.format
			}]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('anti_alias: TAA pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	nearest, linear := state.samplers()!
	group := render.BindGroup.new([
		render.BindGroupView{ slot: 0, view: source.view },
		render.BindGroupView{ slot: 1, view: read.view },
		render.BindGroupView{ slot: 2, view: motion_vectors.view },
		render.BindGroupView{ slot: 3, view: depth.view },
	], [
		render.BindGroupSampler{ slot: 0, sampler: nearest.handle },
		render.BindGroupSampler{ slot: 1, sampler: linear.handle },
	])
	mut pass := render.begin_color_pass_targets([output, write])!
	pass.set_cached_pipeline(cache, id)
	pass.set_bind_group(0, &group)
	pass.draw(0, 3, 1)
	pass.end()
	history.write = 1 - history.write
	history.fresh = false
	state.histories[key] = history
	return output
}
