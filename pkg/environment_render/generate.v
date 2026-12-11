module environment_render

import math as stdmath
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.render
import log

// Generated environment maps (Bevy's `bevy_pbr::light_probe::generate`,
// Bevy 0.20.1): a `GeneratedEnvironmentMapLight`'s source radiance becomes
// a twelve-layer environment map on the GPU, the diffuse layers by Bevy's
// `generate_irradiance_map` (1024 cosine-weighted samples) and each specular
// mip by its `generate_radiance_map` (bounded-VNDF GGX importance sampling,
// 32 × 2^⌊4 roughness⌋ samples, roughness = mip / (mips - 1)), reading the
// source's mip chain with filtered importance sampling.
//
// Volery differences: Bevy builds the source mip chain with AMD's
// single-pass downsampler on the GPU; Volery averages it on the CPU from the
// asset's first specular level (sokol cannot bind one image as a texture
// and a storage image at once). Bevy's STBN blue noise is not shipped (plan
// decision 6), so the radiance filter takes its PCG-noise path. A map is
// generated once per source revision and dropped when no view or probe uses
// it. Without compute or storage images (GLES3, WebGL2, macOS GL 4.1), where
// Bevy has no generated maps, Volery runs the same filters as fullscreen
// fragment passes into a colour array, a face layer and mip at a time (D15,
// `filter_generated_environment_map_raster`).

// generated_key_prefix marks generated maps' keys among asset keys.
pub const generated_key_prefix = 'generated:'

// atmosphere_key_prefix marks the keys of environment maps the atmosphere
// renders for a camera (`light.AtmosphereEnvironmentMapLight`, T11y),
// followed by the camera entity's bits.
pub const atmosphere_key_prefix = 'atmosphere:'

// set_atmosphere_environment_map publishes the environment map the
// atmosphere rendered for camera `view` (pbr's `AtmospherePlugin`); views
// read it from then on. The texture stays owned by the caller.
pub fn set_atmosphere_environment_map(view u64, env_map GpuEnvironmentMap) {
	mut st := environment_state() or { return }
	st.external['${atmosphere_key_prefix}${view}'] = env_map
}

// remove_atmosphere_environment_map forgets camera `view`'s map (its owner
// released it).
pub fn remove_atmosphere_environment_map(view u64) {
	mut st := environment_state() or { return }
	st.external.delete('${atmosphere_key_prefix}${view}')
}

struct GeneratedSource {
	size int
	// mips holds the radiance mip chain, mip-major, six faces each, RGBA.
	mips [][]f32
}

struct GeneratedMap {
	output GeneratedEnvironmentOutput
	source render.Texture
	map    GpuEnvironmentMap
}

// generated_mip_chain averages the source's first specular level down to
// 1x1, 2x2 texels per step, per face.
fn generated_mip_chain(level environment.CubeLevel) ![][]f32 {
	if level.size < 1 || level.data.len != level.size * level.size * 24 {
		return error('environment: generated map source has an invalid first level')
	}
	mut chain := [level.data.clone()]
	mut size := level.size
	for size > 1 {
		half := size / 2
		prev := chain[chain.len - 1]
		mut next := []f32{len: half * half * 24}
		for face in 0 .. 6 {
			for y in 0 .. half {
				for x in 0 .. half {
					for c in 0 .. 4 {
						mut sum := f32(0)
						for dy in 0 .. 2 {
							for dx in 0 .. 2 {
								sum += prev[((face * size + 2 * y + dy) * size + 2 * x + dx) * 4 + c]
							}
						}
						next[((face * half + y) * half + x) * 4 + c] = sum / 4
					}
				}
			}
		}
		chain << next
		size = half
	}
	return chain
}

// generated_radiance_samples is Bevy's sample count for a specular mip.
pub fn generated_radiance_samples(roughness f32) int {
	return 32 * (1 << int(roughness * 4))
}

// request_generated_environment_map returns the key of the map generated from
// `handle` (its asset key and revision), asking for it to be generated when
// it is new; none while the source is not loaded. Call during extraction.
pub fn request_generated_environment_map(main &ecs.World, handle asset.Handle[environment.EnvironmentMap]) ?string {
	mut st := environment_state() or { return none }
	maps_ptr := main.get_resource[asset.Assets[environment.EnvironmentMap]]() or { return none }
	maps := unsafe { &asset.Assets[environment.EnvironmentMap](maps_ptr) }
	source := maps.get(handle.id) or { return none }
	revision := maps.revision(handle.id) or { u64(0) }
	key := '${generated_key_prefix}${render.asset_key(handle.id)}@${revision}'
	st.generated_used[key] = true
	if key in st.generated || key in st.generated_pending {
		return key
	}
	if source.specular.len == 0 {
		return none
	}
	chain := generated_mip_chain(source.specular[0]) or {
		log.error(err.msg())
		return none
	}
	st.generated_pending[key] = GeneratedSource{
		size: source.specular[0].size
		mips: chain
	}
	return key
}

// generated_environment_map returns a generated map once it is built.
pub fn generated_environment_map(key string) ?GpuEnvironmentMap {
	st := environment_state() or { return none }
	g := st.generated[key] or { return none }
	return g.map
}

// build_generated_maps generates the pending maps (outside any pass) and
// drops the maps nothing used this frame.
fn (mut st EnvironmentState) build_generated_maps(mut ctx render.RenderContext) {
	mut unused := []string{}
	for key, _ in st.generated {
		if key !in st.generated_used {
			unused << key
		}
	}
	for key in unused {
		g := st.generated[key] or { continue }
		g.output.destroy()
		g.source.destroy()
		st.generated.delete(key)
	}
	st.generated_used.clear()
	if st.generated_pending.len == 0 {
		return
	}
	if !generated_environment_supported(mut ctx) {
		st.generated_pending.clear()
		return
	}
	raster := !generated_environment_uses_compute(ctx)
	for key, source in st.generated_pending.clone() {
		g := build_generated_map(source, raster, mut ctx) or {
			if err is render.RetryNextUpdate {
				continue // the filter pipelines compile
			}
			log.error('environment: generating ${key}: ${err.msg()}')
			st.generated_pending.delete(key)
			continue
		}
		st.generated[key] = g
		st.generated_pending.delete(key)
	}
}

// build_generated_map uploads the source chain and runs the two filters
// (fragment passes when `raster`); RetryNextUpdate while their pipelines
// compile.
fn build_generated_map(source GeneratedSource, raster bool, mut ctx render.RenderContext) !GeneratedMap {
	mips := source.mips.len
	mut halves := []u16{}
	for level in source.mips {
		for v in level {
			halves << environment_half(v)
		}
	}
	bytes := unsafe { (&u8(halves.data)).vbytes(halves.len * 2).clone() }
	source_texture := render.create_texture(render.TextureDescriptor{
		label:      'generated_environment_source'
		width:      source.size
		height:     source.size
		layers:     6
		mip_levels: mips
		format:     .rgba16_float
		dimension:  .d2_array
	}, bytes)!
	output := create_generated_environment_output(source.size, mips, raster) or {
		source_texture.destroy()
		return err
	}
	m := filter_generated_environment_map(source_texture, source.size, mips, output, mut
		ctx) or {
		source_texture.destroy()
		output.destroy()
		return err
	}
	return GeneratedMap{
		output: output
		source: source_texture
		map:    m
	}
}

// generated_environment_uses_compute reports whether the filters are compute
// passes (Bevy's path); otherwise they are fragment passes (D15).
pub fn generated_environment_uses_compute(ctx &render.RenderContext) bool {
	return ctx.capabilities.has(.compute | .storage_images)
}

// generated_environment_supported reports whether the device can generate
// environment maps: with compute and storage images, or with fragment
// passes into filterable RGBA16F colour attachments (GLES3 needs
// EXT_color_buffer_half_float). Logs once when it cannot.
pub fn generated_environment_supported(mut ctx render.RenderContext) bool {
	if generated_environment_uses_compute(ctx) || render.renderable_filterable(.rgba16_float) {
		return true
	}
	return ctx.supports('GeneratedEnvironmentMapLight', .compute | .storage_images)
}

// GeneratedEnvironmentOutput is a generated map's twelve-layer RGBA16F
// output (diffuse layers 0-5, specular layers 6-11): a layered storage
// texture the compute filters write, or, without compute (`raster`, D15), a
// colour array whose layers and mips the fragment filters render.
pub struct GeneratedEnvironmentOutput {
pub:
	storage ?render.StorageTexture
	color   ?render.ColorArray
	// irradiance is the compute path's six-layer `irradiance_size` diffuse
	// map when the output is larger: filtered at Bevy's size, then spread
	// over the output's diffuse layers.
	irradiance ?render.StorageTexture
}

// irradiance_size is the face size the diffuse map is filtered at (Bevy's
// 32 × 32 irradiance map). Larger outputs get it spread over their diffuse
// layers instead of 1024 samples per output texel.
pub const irradiance_size = 32

// destroy releases the output; call while the device is alive.
pub fn (o &GeneratedEnvironmentOutput) destroy() {
	if c := o.color {
		c.destroy()
	}
	if t := o.storage {
		t.destroy()
	}
	if t := o.irradiance {
		t.destroy()
	}
}

// create_generated_environment_output creates a generated map's twelve-layer
// output with `mips` mips, for the fragment filters when `raster`
// (`generated_environment_uses_compute` is false).
pub fn create_generated_environment_output(size int, mips int, raster bool) !GeneratedEnvironmentOutput {
	if raster {
		return GeneratedEnvironmentOutput{
			color: render.create_color_array('generated_environment_map', size, size,
				12, mips, .rgba16_float)!
		}
	}
	storage := render.create_layered_storage_texture(render.TextureDescriptor{
		label:      'generated_environment_map'
		width:      size
		height:     size
		layers:     12
		mip_levels: mips
		format:     .rgba16_float
		dimension:  .d2_array
	})!
	if size <= irradiance_size {
		return GeneratedEnvironmentOutput{
			storage: storage
		}
	}
	irradiance := render.create_layered_storage_texture(render.TextureDescriptor{
		label:      'generated_environment_irradiance'
		width:      irradiance_size
		height:     irradiance_size
		layers:     6
		mip_levels: 1
		format:     .rgba16_float
		dimension:  .d2_array
	}) or {
		storage.destroy()
		return err
	}
	return GeneratedEnvironmentOutput{
		storage:    storage
		irradiance: irradiance
	}
}

// filter_generated_environment_map filters a six-layer radiance source with
// `mips` mips into `output` (Bevy's `generate_irradiance_map` and
// `generate_radiance_map`) and returns the resulting map;
// `render.RetryNextUpdate` while the filters compile. The atmosphere's
// environment light (pbr, T11y) filters its sky with it every frame.
pub fn filter_generated_environment_map(source_texture render.Texture, size int, mips int, output GeneratedEnvironmentOutput, mut ctx render.RenderContext) !GpuEnvironmentMap {
	if color := output.color {
		return filter_generated_environment_map_raster(source_texture, size, mips,
			color, mut ctx)
	}
	storage := output.storage or { return error('environment: no generated map output') }
	mut cache := render.pipeline_cache()
	irradiance_id := cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
		label:         'light_probe_irradiance'
		shader_module: 'pbr::light_probe::environment_irradiance'
	})
	radiance_id := cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
		label:         'light_probe_radiance'
		shader_module: 'pbr::light_probe::environment_radiance'
	})
	upsample_id := cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
		label:         'light_probe_irradiance_upsample'
		shader_module: 'pbr::light_probe::environment_irradiance_upsample'
	})
	cache.block_on_compute_pipeline(irradiance_id)
	cache.block_on_compute_pipeline(radiance_id)
	cache.block_on_compute_pipeline(upsample_id)
	irradiance := cache.get_compute_pipeline(irradiance_id) or {
		e := cache.get_compute_pipeline_error(irradiance_id)
		if e != '' {
			return error(e)
		}
		return render.RetryNextUpdate{}
	}
	radiance := cache.get_compute_pipeline(radiance_id) or {
		e := cache.get_compute_pipeline_error(radiance_id)
		if e != '' {
			return error(e)
		}
		return render.RetryNextUpdate{}
	}
	upsample := cache.get_compute_pipeline(upsample_id) or {
		e := cache.get_compute_pipeline_error(upsample_id)
		if e != '' {
			return error(e)
		}
		return render.RetryNextUpdate{}
	}
	sampler := ctx.default_sampler()!
	mut pass := render.ComputePass.begin('generated_environment_map')
	groups := fn (n int) int {
		return (n + 7) / 8
	}
	// sokol storage views hold one array slice: one dispatch per face.
	// Diffuse: 1024 samples per texel of a 32 × 32 map (Bevy's size), into
	// layers 0-5 of mip 0 directly when the output is that small, else into
	// `output.irradiance` and then spread over layers 0-5 (16 times fewer
	// samples at 128; the atmosphere filters every frame).
	small := output.irradiance
	irr_size := if small != none { irradiance_size } else { size }
	pass.set_pipeline(irradiance)
	for face in 0 .. 6 {
		pass.clear_bindings()
		pass.set_view(0, source_texture.view)
		pass.set_sampler(0, sampler.handle)
		if t := small {
			pass.set_view(1, t.storage_slice(0, face))
		} else {
			pass.set_view(1, storage.storage_slice(0, face))
		}
		irr_params := [f32(irr_size), f32(face), 1024, 0]!
		pass.set_uniforms(0, unsafe { (&u8(&irr_params[0])).vbytes(16) })
		pass.dispatch(groups(irr_size), groups(irr_size), 1)
	}
	if t := small {
		// A new pass, so the small map is written before it is read.
		pass.end()
		pass = render.ComputePass.begin('generated_environment_irradiance_upsample')
		pass.set_pipeline(upsample)
		for face in 0 .. 6 {
			pass.clear_bindings()
			pass.set_view(0, t.texture.view)
			pass.set_sampler(0, sampler.handle)
			pass.set_view(1, storage.storage_slice(0, face))
			up_params := [f32(size), f32(face), 0, 0]!
			pass.set_uniforms(0, unsafe { (&u8(&up_params[0])).vbytes(16) })
			pass.dispatch(groups(size), groups(size), 1)
		}
	}
	// Specular: layers 6-11 of every mip.
	pass.set_pipeline(radiance)
	for mip in 0 .. mips {
		mip_size := render.mip_extent(size, mip)
		roughness := if mips > 1 { f32(mip) / f32(mips - 1) } else { f32(0) }
		for face in 0 .. 6 {
			pass.clear_bindings()
			pass.set_view(0, source_texture.view)
			pass.set_sampler(0, sampler.handle)
			pass.set_view(1, storage.storage_slice(mip, 6 + face))
			params := [f32(mip_size), roughness, f32(generated_radiance_samples(roughness)),
				f32(size + face * 65536)]!
			pass.set_uniforms(0, unsafe { (&u8(&params[0])).vbytes(16) })
			pass.dispatch(groups(mip_size), groups(mip_size), 1)
		}
	}
	pass.end()
	return GpuEnvironmentMap{
		texture: storage.texture
		mips:    mips
	}
}

// generated_raster_pipeline queues and waits for a fragment filter, one
// RGBA16F target; RetryNextUpdate while it compiles.
fn generated_raster_pipeline(module string) !render.CachedRenderPipelineId {
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         module
		shader_module: module
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{
				format: .rgba16_float
			}]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		e := cache.get_render_pipeline_error(id)
		if e != '' {
			return error(e)
		}
		return render.RetryNextUpdate{}
	}
	return id
}

// filter_generated_environment_map_raster is `filter_generated_environment_map`
// without compute (D15: GLES3, WebGL2, macOS GL 4.1): the same filters,
// with the compute programs' math
// (shaders/pbr/light_probe/environment_filter_texels.glsl) and constants,
// as fullscreen passes into one layer of one mip of `output` each, one
// fragment a texel.
fn filter_generated_environment_map_raster(source_texture render.Texture, size int, mips int, output render.ColorArray, mut ctx render.RenderContext) !GpuEnvironmentMap {
	irradiance := generated_raster_pipeline('pbr::light_probe::environment_irradiance_raster')!
	radiance := generated_raster_pipeline('pbr::light_probe::environment_radiance_raster')!
	sampler := ctx.default_sampler()!
	cache := render.pipeline_cache()
	// Diffuse: layers 0-5 of mip 0.
	for face in 0 .. 6 {
		mut pass := output.begin_layer(face, 0)!
		if !pass.set_cached_pipeline(cache, irradiance) {
			pass.end()
			return error('environment: the irradiance filter is not ready')
		}
		irr_params := [f32(size), f32(face), 1024, 0]!
		pass.set_uniforms(0, unsafe { (&u8(&irr_params[0])).vbytes(16) })
		pass.set_view(0, source_texture.view)
		pass.set_sampler(0, sampler.handle)
		pass.draw(0, 3, 1)
		pass.end()
	}
	// Specular: layers 6-11 of every mip.
	for mip in 0 .. mips {
		mip_size := render.mip_extent(size, mip)
		roughness := if mips > 1 { f32(mip) / f32(mips - 1) } else { f32(0) }
		for face in 0 .. 6 {
			mut pass := output.begin_layer(6 + face, mip)!
			if !pass.set_cached_pipeline(cache, radiance) {
				pass.end()
				return error('environment: the radiance filter is not ready')
			}
			params := [f32(mip_size), roughness, f32(generated_radiance_samples(roughness)),
				f32(size + face * 65536)]!
			pass.set_uniforms(0, unsafe { (&u8(&params[0])).vbytes(16) })
			pass.set_view(0, source_texture.view)
			pass.set_sampler(0, sampler.handle)
			pass.draw(0, 3, 1)
			pass.end()
		}
	}
	return GpuEnvironmentMap{
		texture: output.texture
		mips:    mips
	}
}

// destroy_generated_maps releases every generated map (device cleanup).
fn (mut st EnvironmentState) destroy_generated_maps() {
	for _, g in st.generated {
		g.output.destroy()
		g.source.destroy()
	}
	st.generated.clear()
	st.generated_pending.clear()
	st.generated_used.clear()
}

// generated_mips_for returns the mip count of a size (Bevy's
// `compute_mip_count` for powers of two).
fn generated_mips_for(size int) int {
	return int(stdmath.log2(f64(size))) + 1
}
