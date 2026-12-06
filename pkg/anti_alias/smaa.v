module anti_alias

import encoding.binary
import math as stdmath
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.render
import volery.pkg.shader

// Subpixel morphological antialiasing (Bevy 0.20's
// bevy_anti_alias/src/smaa), Jorge Jimenez et al.'s SMAA 1x with luma edge
// detection (`shaders/anti_alias/smaa.glsl`). Three passes after
// tonemapping (Bevy's `smaa.after(tonemapping)`): edge detection into an
// Rg8 edges texture, blending-weight calculation into an Rgba8 weights
// texture (with the area and search LUTs) and neighbourhood blending into
// the view's format.
//
// Divergence: Bevy masks the weight pass with a Stencil8 buffer written by
// the edge pass. Volery's colour passes carry no stencil attachment, so the
// weight pass runs on every pixel; pixels without edges read zero edges and
// write zero weights, as the stencil would have left them, so the output is
// the same.

// Smaa enables subpixel morphological antialiasing on a camera (Bevy's
// `Smaa`, alias `SubpixelMorphologicalAntiAliasing`).
pub struct Smaa {
pub mut:
	// preset is the quality preset; higher presets cost more.
	preset SmaaPreset = .high
}

// SmaaPreset is a quality preset for SMAA (Bevy's `SmaaPreset`).
pub enum SmaaPreset {
	// low is 60% of the quality: four search steps, no diagonal or corner
	// detection.
	low
	// medium is 80% of the quality: eight search steps, no diagonal or
	// corner detection.
	medium
	// high is 95% of the quality, the default.
	high
	// ultra is 99% of the quality.
	ultra
}

// shader_defs returns the preset's shader defs (Bevy's
// `SmaaPreset::shader_defs`).
pub fn (p SmaaPreset) shader_defs() []shader.ShaderDefVal {
	return match p {
		.low {
			[shader.def_bool('SMAA_PRESET_LOW', true),
				shader.def_bool('SMAA_DISABLE_DIAG_DETECTION', true),
				shader.def_bool('SMAA_DISABLE_CORNER_DETECTION', true)]
		}
		.medium {
			[shader.def_bool('SMAA_PRESET_MEDIUM', true),
				shader.def_bool('SMAA_DISABLE_DIAG_DETECTION', true),
				shader.def_bool('SMAA_DISABLE_CORNER_DETECTION', true)]
		}
		.high {
			[shader.def_bool('SMAA_PRESET_HIGH', true)]
		}
		.ultra {
			[shader.def_bool('SMAA_PRESET_ULTRA', true)]
		}
	}
}

// SmaaPass names SMAA's three passes, each a def of the one program.
pub enum SmaaPass {
	edge_detection
	blending_weight_calculation
	neighborhood_blending
}

// smaa_pass_defs returns the defs of `pass` at `preset`.
pub fn smaa_pass_defs(pass SmaaPass, preset SmaaPreset) []shader.ShaderDefVal {
	name := match pass {
		.edge_detection { 'SMAA_EDGE_DETECTION' }
		.blending_weight_calculation { 'SMAA_BLENDING_WEIGHT_CALCULATION' }
		.neighborhood_blending { 'SMAA_NEIGHBORHOOD_BLENDING' }
	}
	mut defs := [shader.def_bool(name, true)]
	defs << preset.shader_defs()
	return defs
}

// smaa_info_uniform packs Bevy's `SmaaInfoUniform`: the render-target
// metrics (1 / width, 1 / height, width, height).
pub fn smaa_info_uniform(width int, height int) []u8 {
	mut buf := []u8{len: 16}
	for i, v in [f32(1) / f32(width), f32(1) / f32(height), f32(width), f32(height)] {
		binary.little_endian_put_u32_at(mut buf, stdmath.f32_bits(v), i * 4)
	}
	return buf
}

// smaa_area_lut_file returns SMAA's area texture (Bevy's
// `SMAAAreaLUT.ktx2`, 160x560 Rg8Unorm, MIT), decoded by tools/luts.vsh.
pub fn smaa_area_lut_file() []u8 {
	return $embed_file('../../assets/luts/smaa_area.lut', .zlib).to_bytes()
}

// smaa_search_lut_file returns SMAA's search texture (Bevy's
// `SMAASearchLUT.ktx2`, 64x16 R8Unorm, MIT), decoded by tools/luts.vsh.
pub fn smaa_search_lut_file() []u8 {
	return $embed_file('../../assets/luts/smaa_search.lut', .zlib).to_bytes()
}

// SmaaPlugin installs SMAA (Bevy's `SmaaPlugin`). RenderPlugin must
// already be installed.
pub struct SmaaPlugin {}

@[heap]
struct SmaaState {
	component ecs.ComponentId
mut:
	settings map[u64]Smaa
	luts     ?SmaaLuts
}

// SmaaLuts are the area and search textures (Bevy's `SmaaLuts`), created
// on first use.
struct SmaaLuts {
	area   render.Texture
	search render.Texture
}

fn (l SmaaLuts) destroy() {
	l.area.destroy()
	l.search.destroy()
}

fn lut_texture_2d(file []u8, label string) !render.Texture {
	l := render.parse_lut(file)!
	if l.depth != 1 {
		return error('anti_alias: ${label} is not a 2D LUT')
	}
	return render.create_texture(render.TextureDescriptor{
		label:  label
		width:  l.width
		height: l.height
		format: l.format
		usage:  render.TextureUsages{
			texture_binding: true
		}
	}, l.texels)
}

fn (mut state SmaaState) get_luts() !SmaaLuts {
	if l := state.luts {
		return l
	}
	area := lut_texture_2d(smaa_area_lut_file(), 'smaa_area_lut')!
	search := lut_texture_2d(smaa_search_lut_file(), 'smaa_search_lut') or {
		area.destroy()
		return err
	}
	l := SmaaLuts{
		area:   area
		search: search
	}
	state.luts = l
	return l
}

// build registers the camera component's extraction and the
// after-tonemapping hook.
pub fn (p SmaaPlugin) build(mut a app.App) {
	mut main := a.world_mut()
	ptr := voidptr(&SmaaState{
		component: main.register_component[Smaa]()
	})
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		mut state := unsafe { &SmaaState(ptr) }
		if stage != .after_tonemapping {
			return source
		}
		settings := state.settings[view.entity.to_bits()] or { return source }
		return apply_smaa(settings, source, mut state, mut ctx)
	})
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &SmaaState(ptr) }
		if l := state.luts {
			l.destroy()
			state.luts = none
		}
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractSmaa{ state: ptr }))
}

struct ExtractSmaa {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractSmaa) run() ! {
	mut state := unsafe { &SmaaState(system.state) }
	main := system.extract.get().main_world()
	extract_smaa(main, mut state)
}

fn extract_smaa(main &ecs.World, mut state SmaaState) {
	state.settings.clear()
	for entity in main.entities_with_id(state.component) {
		if p := main.get_by_id(entity, state.component) {
			state.settings[entity.to_bits()] = unsafe { *&Smaa(p) }
		}
	}
}

fn smaa_pipeline(pass SmaaPass, preset SmaaPreset, format render.TextureFormat) !(&render.PipelineCache, render.CachedRenderPipelineId) {
	mut cache := render.pipeline_cache()
	label := match pass {
		.edge_detection { 'SMAA edge detection' }
		.blending_weight_calculation { 'SMAA blending weight calculation' }
		.neighborhood_blending { 'SMAA neighborhood blending' }
	}
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         label
		shader_module: 'anti_alias::smaa'
		shader_defs:   smaa_pass_defs(pass, preset)
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{ format: format }]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('anti_alias: ${label} pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	return cache, id
}

fn apply_smaa(settings Smaa, source render.Texture, mut state SmaaState, mut ctx render.RenderContext) !render.Texture {
	d := source.descriptor
	luts := state.get_luts()!
	sampler := ctx.default_sampler()!
	info := smaa_info_uniform(d.width, d.height)
	edges := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'SMAA edge detection color texture'
		width:  d.width
		height: d.height
		format: .rg8_unorm
		usage:  render.TextureUsages{
			texture_binding:   true
			render_attachment: true
		}
	})!
	blend := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'SMAA blend texture'
		width:  d.width
		height: d.height
		format: .rgba8_unorm
		usage:  render.TextureUsages{
			texture_binding:   true
			render_attachment: true
		}
	})!
	output := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'smaa'
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{
			render_attachment: true
		}
	})!
	samplers := [render.BindGroupSampler{
		slot:    0
		sampler: sampler.handle
	}]
	// Edge detection: both targets are cleared each frame, as SMAA asks.
	{
		cache, id := smaa_pipeline(.edge_detection, settings.preset, .rg8_unorm)!
		group := render.BindGroup.new([render.BindGroupView{ slot: 0, view: source.view }],
			samplers)
		mut pass := render.begin_color_pass_cleared(edges, [f32(0), 0, 0, 0]!)!
		pass.set_cached_pipeline(cache, id)
		pass.set_bind_group(0, &group)
		pass.set_uniforms(0, info)
		pass.draw(0, 3, 1)
		pass.end()
	}
	// Blending weight calculation.
	{
		cache, id := smaa_pipeline(.blending_weight_calculation, settings.preset, .rgba8_unorm)!
		group := render.BindGroup.new([
			render.BindGroupView{ slot: 1, view: edges.view },
			render.BindGroupView{ slot: 2, view: luts.search.view },
			render.BindGroupView{ slot: 3, view: luts.area.view },
		], samplers)
		mut pass := render.begin_color_pass_cleared(blend, [f32(0), 0, 0, 0]!)!
		pass.set_cached_pipeline(cache, id)
		pass.set_bind_group(0, &group)
		pass.set_uniforms(0, info)
		pass.draw(0, 3, 1)
		pass.end()
	}
	// Neighborhood blending into the view's format.
	{
		cache, id := smaa_pipeline(.neighborhood_blending, settings.preset, d.format)!
		group := render.BindGroup.new([
			render.BindGroupView{ slot: 0, view: source.view },
			render.BindGroupView{ slot: 4, view: blend.view },
		], samplers)
		mut pass := render.begin_color_pass(output)!
		pass.set_cached_pipeline(cache, id)
		pass.set_bind_group(0, &group)
		pass.set_uniforms(0, info)
		pass.draw(0, 3, 1)
		pass.end()
	}
	return output
}
