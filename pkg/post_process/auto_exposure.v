module post_process

import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.curve
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.image
import volery.pkg.math
import volery.pkg.render
import volery.pkg.shader

// Auto exposure (Bevy 0.20's bevy_post_process/src/auto_exposure): a
// 64-bin luminance histogram of the HDR image and its filtered average,
// computed on the GPU (`shaders/post_process/auto_exposure/auto_exposure.glsl`),
// move a per-view exposure towards middle grey over time; the tonemapping
// pass adds it to the camera's colour-grading exposure. It runs in the
// `auto_exposure` stage, before tonemapping, as Bevy's
// `auto_exposure.before(tonemapping)`. It needs compute shaders and storage
// buffers, so it is off on macOS GL 4.1 (Bevy: not compatible with WebGL2).

// histogram_bin_count is the number of histogram bins (Bevy's
// `HISTOGRAM_BIN_COUNT`).
pub const histogram_bin_count = 64

// compensation_lut_size is the number of texels of a compensation curve.
const compensation_lut_size = 256

// AutoExposure enables auto exposure on an HDR camera (Bevy's
// `AutoExposure`); it requires `render.Hdr`.
//
// Auto exposure adjusts the exposure of the camera automatically to
// simulate the human eye's ability to adapt to different lighting
// conditions. A 64 bin histogram of the scene's luminance sets the exposure
// so that the average brightness of the final render is middle grey.
// Because it is a histogram, outliers like shadows and specular highlights
// can be ignored, and areas of the screen can be given more (or less)
// weight with a mask.
pub struct AutoExposure {
pub mut:
	// range_min and range_max are the range of exposure values for the
	// histogram (Bevy's `range`, `-8.0..=8.0`). Pixel values below it are
	// ignored; values above it count towards the highest bin.
	range_min f32 = -8.0
	range_max f32 = 8.0
	// filter_low and filter_high are the portion of the histogram used for
	// metering (Bevy's `filter`, `0.10..=0.90`): by default the darkest and
	// the brightest 10% of samples are ignored.
	filter_low  f32 = 0.10
	filter_high f32 = 0.90
	// speed_brighten is how fast the exposure adapts from dark to bright
	// scenes, in F-stops per second.
	speed_brighten f32 = 3.0
	// speed_darken is how fast the exposure adapts from bright to dark
	// scenes, in F-stops per second.
	speed_darken f32 = 1.0
	// exponential_transition_distance is the distance in F-stops from the
	// target exposure where the animation turns from linear to exponential,
	// against jitter when the target keeps changing slightly.
	exponential_transition_distance f32 = 1.5
	// metering_mask weights each pixel's contribution by the red channel at
	// its screen position, (0, 0) top left: 0 ignores the pixel, 1 counts
	// it fully. It is quantized to 16 levels. None is a white image (every
	// pixel counts).
	metering_mask ?asset.Handle[image.Image]
	// compensation_curve is the exposure compensation applied after
	// metering; none is a flat line at 0.
	compensation_curve ?asset.Handle[AutoExposureCompensationCurve]
}

// required returns Bevy's `#[require(Hdr)]`.
pub fn (a AutoExposure) required() []ecs.Required {
	return [ecs.require(render.Hdr{})]
}

// AutoExposureCompensationCurve maps the average log luminance of a scene
// to an exposure compensation value, for fine control over the final
// exposure (Bevy's `AutoExposureCompensationCurve`). The default is a flat
// line at 0.
pub struct AutoExposureCompensationCurve {
pub:
	// min_log_lum and max_log_lum are the x-axis extents (EV-100).
	min_log_lum f32
	max_log_lum f32
	// min_compensation and max_compensation are the y-axis extents (F-stops).
	min_compensation f32
	max_compensation f32
	// lut is the curve, uploaded as a 256x1 texture: 0 is min_compensation
	// and 255 max_compensation; the position is the normalized log luminance.
	lut []u8 = []u8{len: compensation_lut_size}
}

// AutoExposureCompensationCurveError is why a curve could not be built
// (Bevy's `AutoExposureCompensationCurveError`).
pub enum AutoExposureCompensationCurveError {
	// invalid_curve: the curve could not be constructed from the given data.
	invalid_curve
	// discontinuity_found: a discontinuity between curve segments.
	discontinuity_found
	// not_monotonic: the curve is not monotonically increasing on the x-axis.
	not_monotonic
}

// msg describes the error.
pub fn (e AutoExposureCompensationCurveError) msg() string {
	return match e {
		.invalid_curve { 'curve could not be constructed from the given data' }
		.discontinuity_found { 'discontinuity found between curve segments' }
		.not_monotonic { 'curve is not monotonically increasing on the x-axis' }
	}
}

const compensation_samples_per_segment = 64

// AutoExposureCompensationCurve.from_curve builds a compensation curve from
// a cubic curve (Bevy's `from_curve`, which takes the generator: build it
// with `to_curve()`), where x is the average log luminance of the scene in
// EV-100 and y the exposure compensation in F-stops. It fails on a curve
// that is not monotonically increasing on x, or has a discontinuity
// between segments.
pub fn AutoExposureCompensationCurve.from_curve(c curve.CubicCurve[math.Vec2]) !AutoExposureCompensationCurve {
	n := c.segment_count()
	if n == 0 {
		return error(AutoExposureCompensationCurveError.invalid_curve.msg())
	}
	min_log_lum := c.position(0).x
	max_log_lum := c.position(f32(n)).x
	log_lum_range := max_log_lum - min_log_lum
	mut lut := []f32{len: compensation_lut_size}
	mut previous := c.position(0)
	mut min_compensation := previous.y
	mut max_compensation := previous.y
	for s in 0 .. n {
		segment := c.segment(s)
		first := segment.position(0)
		if first.x != previous.x || first.y != previous.y {
			return error(AutoExposureCompensationCurveError.discontinuity_found.msg())
		}
		for i in 1 .. compensation_samples_per_segment {
			current := segment.position(f32(i) / f32(compensation_samples_per_segment - 1))
			if current.x < previous.x {
				return error(AutoExposureCompensationCurveError.not_monotonic.msg())
			}
			// Find the range of LUT entries that this line segment covers.
			lut_begin := ((previous.x - min_log_lum) / log_lum_range) * f32(compensation_lut_size - 1)
			lut_end := ((current.x - min_log_lum) / log_lum_range) * f32(compensation_lut_size - 1)
			lut_inv_range := 1 / (lut_end - lut_begin)
			// Iterate over all LUT entries whose pixel centres fall within
			// the current segment.
			for j in int(stdmath.ceil(lut_begin)) .. int(stdmath.floor(lut_end)) + 1 {
				if j < 0 || j >= compensation_lut_size {
					continue
				}
				t := (f32(j) - lut_begin) * lut_inv_range
				lut[j] = previous.y + (current.y - previous.y) * t
				if lut[j] < min_compensation {
					min_compensation = lut[j]
				}
				if lut[j] > max_compensation {
					max_compensation = lut[j]
				}
			}
			previous = current
		}
	}
	compensation_range := max_compensation - min_compensation
	mut bytes := []u8{len: compensation_lut_size}
	if compensation_range > 0 {
		scale := 255 / compensation_range
		for i, f in lut {
			bytes[i] = u8((f - min_compensation) * scale)
		}
	}
	return AutoExposureCompensationCurve{
		min_log_lum:      min_log_lum
		max_log_lum:      max_log_lum
		min_compensation: min_compensation
		max_compensation: max_compensation
		lut:              bytes
	}
}

// auto_exposure_uniform packs `AutoExposureUniform` (32 bytes) as Bevy's
// `prepare_buffers` computes it.
pub fn auto_exposure_uniform(a AutoExposure) []u8 {
	mut buf := []u8{len: 32}
	put_f32s(mut buf, 0, [a.range_min, 1 / (a.range_max - a.range_min), a.range_max - a.range_min,
		a.filter_low, a.filter_high, a.speed_brighten, a.speed_darken,
		a.exponential_transition_distance])
	return buf
}

// compensation_curve_uniform packs `AutoExposureCompensationCurveUniform`
// (16 bytes).
pub fn compensation_curve_uniform(c &AutoExposureCompensationCurve) []u8 {
	mut buf := []u8{len: 16}
	put_f32s(mut buf, 0, [c.min_log_lum, 1 / (c.max_log_lum - c.min_log_lum), c.min_compensation,
		c.max_compensation - c.min_compensation])
	return buf
}

// auto_exposure_initial_state is the exposure a view starts from (Bevy's
// `0.0f32.clamp(min_log_lum, max_log_lum)`).
pub fn auto_exposure_initial_state(a AutoExposure) f32 {
	if a.range_min > 0 {
		return a.range_min
	}
	if a.range_max < 0 {
		return a.range_max
	}
	return 0
}

// AutoExposurePlugin installs auto exposure (Bevy's `AutoExposurePlugin`,
// which, like Bevy's, is not part of the default plugins). RenderPlugin
// must already be installed; with AssetPlugin it registers the
// compensation curve asset.
pub struct AutoExposurePlugin {}

// ExtractedAutoExposure is one view's settings and its compensation curve
// this frame (none while a custom curve is not loaded: Bevy skips the view).
struct ExtractedAutoExposure {
	settings  AutoExposure
	curve     ?AutoExposureCompensationCurve
	curve_key string
}

// CompensationTexture is a prepared compensation curve (Bevy's
// `GpuAutoExposureCompensationCurve` texture).
struct CompensationTexture {
	lut     []u8
	texture render.Texture
}

@[heap]
struct AutoExposureState {
	component ecs.ComponentId
mut:
	views map[u64]ExtractedAutoExposure
	// buffers are the per-view exposure states (Bevy's
	// `AutoExposureBuffers`), kept while the view has `AutoExposure` so the
	// adaptation stays continuous.
	buffers   map[u64]render.StorageBuffer
	histogram ?render.StorageBuffer
	curves    map[string]CompensationTexture
	sampler   ?render.Sampler
	// ran names the views whose exposure was computed this frame.
	ran map[u64]bool
	// The fragment path (D15: no compute): per view two 1x1 R32F exposure
	// textures used in turn (`current` is this frame's), and one 64x1 R32F
	// histogram target.
	exposures         map[u64]ExposureTextures
	histogram_texture ?render.Texture
}

// ExposureTextures are a view's two 1x1 exposure textures, written in turn.
struct ExposureTextures {
	textures []render.Texture
mut:
	current int
}

// build registers the curve asset, the camera component's extraction, the
// `auto_exposure` stage hook and the tonemapping pass's lookup.
pub fn (p AutoExposurePlugin) build(mut a app.App) {
	mut main := a.world_mut()
	if main.contains_resource[asset.AssetServer]() {
		asset.init_asset[AutoExposureCompensationCurve](mut a)
	}
	ptr := voidptr(&AutoExposureState{
		component: main.register_component[AutoExposure]()
	})
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		mut state := unsafe { &AutoExposureState(ptr) }
		if stage != .auto_exposure {
			return source
		}
		extracted := state.views[view.entity.to_bits()] or { return source }
		run_auto_exposure(extracted, view, source, mut state, mut ctx)!
		return source
	})
	ctx.set_view_auto_exposure(fn [ptr] (view &render.ExtractedView) ?render.AutoExposureSource {
		state := unsafe { &AutoExposureState(ptr) }
		key := view.entity.to_bits()
		if !state.ran[key] {
			return none
		}
		if ex := state.exposures[key] {
			return render.AutoExposureSource(ex.textures[ex.current])
		}
		buffer := state.buffers[key] or { return none }
		return render.AutoExposureSource(buffer)
	})
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &AutoExposureState(ptr) }
		state.destroy_gpu()
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractAutoExposure{ state: ptr }))
}

fn (mut state AutoExposureState) destroy_gpu() {
	for _, b in state.buffers {
		b.destroy()
	}
	state.buffers.clear()
	if h := state.histogram {
		h.destroy()
		state.histogram = none
	}
	for _, c in state.curves {
		c.texture.destroy()
	}
	state.curves.clear()
	for _, ex in state.exposures {
		for t in ex.textures {
			t.destroy()
		}
	}
	state.exposures.clear()
	if h := state.histogram_texture {
		h.destroy()
		state.histogram_texture = none
	}
	if s := state.sampler {
		s.destroy()
		state.sampler = none
	}
	state.ran.clear()
}

struct ExtractAutoExposure {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractAutoExposure) run() ! {
	mut state := unsafe { &AutoExposureState(system.state) }
	main := system.extract.get().main_world()
	extract_auto_exposure(main, mut state)
}

fn extract_auto_exposure(main &ecs.World, mut state AutoExposureState) {
	state.views.clear()
	state.ran.clear()
	for entity in main.entities_with_id(state.component) {
		p := main.get_by_id(entity, state.component) or { continue }
		settings := unsafe { *&AutoExposure(p) }
		mut c := ?AutoExposureCompensationCurve(AutoExposureCompensationCurve{})
		mut curve_key := 'default'
		if handle := settings.compensation_curve {
			curve_key = render.asset_key(handle.id)
			c = none
			if r := main.get_resource[asset.Assets[AutoExposureCompensationCurve]]() {
				curves := unsafe { &asset.Assets[AutoExposureCompensationCurve](r) }
				if found := curves.get(handle.id) {
					c = *found
				}
			}
		}
		state.views[entity.to_bits()] = ExtractedAutoExposure{
			settings:  settings
			curve:     c
			curve_key: curve_key
		}
	}
	// Bevy drops the state of views whose `AutoExposure` was removed.
	for key in state.buffers.keys() {
		if key !in state.views {
			b := state.buffers[key] or { continue }
			b.destroy()
			state.buffers.delete(key)
		}
	}
}

fn f32_bytes(v f32) []u8 {
	mut buf := []u8{len: 4}
	put_f32s(mut buf, 0, [v])
	return buf
}

fn (mut state AutoExposureState) compensation_texture(key string, c &AutoExposureCompensationCurve) !render.Texture {
	if t := state.curves[key] {
		if t.lut == c.lut {
			return t.texture
		}
		t.texture.destroy()
	}
	texture := render.create_texture(render.TextureDescriptor{
		label:  'auto_exposure_compensation_curve'
		width:  compensation_lut_size
		height: 1
		format: .r8_unorm
	}, c.lut)!
	state.curves[key] = CompensationTexture{
		lut:     c.lut.clone()
		texture: texture
	}
	return texture
}

fn (mut state AutoExposureState) point_sampler() !render.Sampler {
	if s := state.sampler {
		return s
	}
	s := render.create_sampler(render.SamplerDescriptor{
		mag_filter:    .nearest
		min_filter:    .nearest
		mipmap_filter: .nearest
	})!
	state.sampler = s
	return s
}

const auto_exposure_module = 'post_process::auto_exposure::auto_exposure'

// auto_exposure_pass_defs returns the defs of one pass, Bevy's entry point
// (`compute_histogram` or `compute_average`) as a def.
fn auto_exposure_pass_defs(pass string) []shader.ShaderDefVal {
	return [shader.def_bool(pass, true)]
}

fn run_auto_exposure(e ExtractedAutoExposure, view &render.ExtractedView, source render.Texture, mut state AutoExposureState, mut ctx render.RenderContext) ! {
	if !ctx.capabilities.has(.compute | .storage_buffers) {
		// D15: the fragment path where there is no compute (GLES3,
		// WebGL2, macOS GL 4.1), needing only additive R32F blending.
		if ctx.supports('AutoExposure', .float32_blend) {
			run_auto_exposure_raster(e, view, source, mut state, mut ctx)!
		}
		return
	}
	c := e.curve or { return }
	key := view.entity.to_bits()
	exposure := state.buffers[key] or {
		b := render.create_storage_buffer(f32_bytes(auto_exposure_initial_state(e.settings)),
			'auto exposure state buffer')!
		state.buffers[key] = b
		b
	}
	histogram := state.histogram or {
		h := render.create_storage_buffer([]u8{len: histogram_bin_count * 4}, 'histogram buffer')!
		state.histogram = h
		h
	}
	compensation := state.compensation_texture(e.curve_key, &c)!
	fallback := ctx.fallback or { return error('post_process: auto exposure needs the fallback image') }
	mut mask := fallback.d2
	if handle := e.settings.metering_mask {
		if gpu := render.render_assets[render.GpuImage]().get_by_key(render.asset_key(handle.id)) {
			mask = gpu.texture
		}
	}
	sampler := state.point_sampler()!
	mut cache := render.pipeline_cache()
	mut ids := []render.CachedComputePipelineId{}
	for pass in ['COMPUTE_HISTOGRAM', 'COMPUTE_AVERAGE'] {
		id := cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
			label:         'luminance compute pipeline'
			shader_module: auto_exposure_module
			shader_defs:   auto_exposure_pass_defs(pass)
		})
		cache.block_on_compute_pipeline(id)
		if cache.get_compute_pipeline(id) == none {
			return error('post_process: auto exposure pipeline: ${cache.get_compute_pipeline_error(id)}')
		}
		ids << id
	}
	views := {
		0: source.view
		1: mask.view
		2: compensation.view
		3: histogram.view
		4: exposure.view
	}
	blocks := {
		0:                 auto_exposure_uniform(e.settings)
		shader.ub_globals: ctx.globals.bytes()
		2:                 compensation_curve_uniform(&c)
	}
	d := source.descriptor
	mut pass := render.ComputePass.begin('auto_exposure')
	defer { pass.end() }
	for i, id in ids {
		// Bind what each entry point declares (sokol rejects the rest).
		variant := ctx.shader_variant(auto_exposure_module, auto_exposure_pass_defs([
			'COMPUTE_HISTOGRAM',
			'COMPUTE_AVERAGE',
		][i]))!
		pass.clear_bindings()
		pass.set_cached_pipeline(cache, id)
		for v in variant.views {
			pass.set_view(v.slot, views[v.slot] or { continue })
		}
		for s in variant.samplers {
			pass.set_sampler(s.slot, sampler.handle)
		}
		for ub in variant.uniform_blocks {
			pass.set_uniforms(ub.slot, blocks[ub.slot] or { continue })
		}
		if i == 0 {
			pass.dispatch(ceil_div(d.width, 16), ceil_div(d.height, 16), 1)
		} else {
			pass.dispatch(1, 1, 1)
		}
	}
	state.ran[key] = true
}

const histogram_module = 'post_process::auto_exposure::auto_exposure_histogram'
const average_module = 'post_process::auto_exposure::auto_exposure_average'

// histogram_stride is how many pixels apart the fragment path samples: one
// point per stride x stride block, each weighing for its block.
fn histogram_stride(width int, height int) int {
	mut stride := 1
	for (width / stride) * (height / stride) > 262144 {
		stride *= 2
	}
	return stride
}

fn histogram_sampling_uniform(stride int, width int, height int) []u8 {
	mut out := []u8{}
	for v in [f32(stride), f32(width), f32(height), 0] {
		out << f32_bytes(v)
	}
	return out
}

fn r32_target(label string, width int, height int) !render.Texture {
	return render.create_texture(render.TextureDescriptor{
		label:  label
		width:  width
		height: height
		format: .r32_float
		usage:  render.TextureUsages{
			render_attachment: true
		}
	}, [])
}

// run_auto_exposure_raster is Bevy's auto exposure as two raster passes
// (shaders/post_process/auto_exposure/auto_exposure_histogram.glsl): the
// histogram by additive point blending into 64x1 R32F, then the average
// and adaptation into this frame's 1x1 exposure texture from last frame's.
fn run_auto_exposure_raster(e ExtractedAutoExposure, view &render.ExtractedView, source render.Texture, mut state AutoExposureState, mut ctx render.RenderContext) ! {
	c := e.curve or { return }
	key := view.entity.to_bits()
	if key !in state.exposures {
		// sokol gives render targets no initial data: clear them to the
		// starting exposure instead.
		initial := auto_exposure_initial_state(e.settings)
		mut textures := []render.Texture{}
		for i in 0 .. 2 {
			t := r32_target('auto exposure state ${i}', 1, 1)!
			mut clear := render.begin_color_pass_cleared(t, [initial, 0, 0, 1]!)!
			clear.end()
			textures << t
		}
		state.exposures[key] = ExposureTextures{
			textures: textures
		}
	}
	mut ex := state.exposures[key] or { return }
	histogram := state.histogram_texture or {
		h := r32_target('auto exposure histogram', 64, 1)!
		state.histogram_texture = h
		h
	}
	compensation := state.compensation_texture(e.curve_key, &c)!
	fallback := ctx.fallback or { return error('post_process: auto exposure needs the fallback image') }
	mut mask := fallback.d2
	if handle := e.settings.metering_mask {
		if gpu := render.render_assets[render.GpuImage]().get_by_key(render.asset_key(handle.id)) {
			mask = gpu.texture
		}
	}
	sampler := state.point_sampler()!
	mut cache := render.pipeline_cache()
	add := render.BlendComponent{
		src_factor: .one
		dst_factor: .one
	}
	hist_id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'auto exposure histogram pipeline'
		shader_module: histogram_module
		primitive:     render.PrimitiveState{
			topology: .point_list
		}
		fragment:      render.FragmentState{
			targets: [
				render.ColorTargetState{
					format: .r32_float
					blend:  render.BlendState{
						color: add
						alpha: add
					}
				},
			]
		}
	})
	avg_id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'auto exposure average pipeline'
		shader_module: average_module
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{
				format: .r32_float
			}]
		}
	})
	for id in [hist_id, avg_id] {
		cache.block_on_render_pipeline(id)
		if cache.get_render_pipeline(id) == none {
			return error('post_process: auto exposure pipeline: ${cache.get_render_pipeline_error(id)}')
		}
	}
	d := source.descriptor
	stride := histogram_stride(d.width, d.height)
	columns := (d.width + stride - 1) / stride
	rows := (d.height + stride - 1) / stride
	{
		group := render.BindGroup.new([
			render.BindGroupView{ slot: 0, view: source.view },
			render.BindGroupView{ slot: 1, view: mask.view },
		], [render.BindGroupSampler{ slot: 0, sampler: sampler.handle }])
		mut pass := render.begin_color_pass_cleared(histogram, [f32(0), 0, 0, 0]!)!
		defer { pass.end() }
		pass.set_cached_pipeline(cache, hist_id)
		pass.set_bind_group(0, &group)
		pass.set_uniforms(0, auto_exposure_uniform(e.settings))
		pass.set_uniforms(3, histogram_sampling_uniform(stride, d.width, d.height))
		pass.draw(0, columns * rows, 1)
	}
	previous := ex.textures[ex.current]
	next := 1 - ex.current
	{
		group := render.BindGroup.new([
			render.BindGroupView{ slot: 2, view: histogram.view },
			render.BindGroupView{ slot: 3, view: compensation.view },
			render.BindGroupView{ slot: 4, view: previous.view },
		], [render.BindGroupSampler{ slot: 0, sampler: sampler.handle }])
		mut pass := render.begin_color_pass(ex.textures[next])!
		defer { pass.end() }
		pass.set_cached_pipeline(cache, avg_id)
		pass.set_bind_group(0, &group)
		pass.set_uniforms(0, auto_exposure_uniform(e.settings))
		pass.set_uniforms(shader.ub_globals, ctx.globals.bytes())
		pass.set_uniforms(2, compensation_curve_uniform(&c))
		pass.draw(0, 3, 1)
	}
	ex.current = next
	state.exposures[key] = ex
	state.ran[key] = true
}

fn ceil_div(a int, b int) int {
	return (a + b - 1) / b
}
