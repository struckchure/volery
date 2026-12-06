@[has_globals]
module render

import encoding.binary
import volery.pkg.shader
import volery.internal.sokol_gfx as sg

// Tonemapping (Bevy's `bevy_core_pipeline::tonemapping` with the
// `Tonemapping`, `DebandDither` and `ColorGrading` components of
// `bevy_render::view`, T13c). The three LUTs Bevy embeds as zstd KTX2 are
// decoded once by tools/luts.vsh into raw 3D textures (assets/luts/*.lut)
// and embedded here with `$embed_file`, zlib-compressed (3 MB of LUTs are
// 0.9 MB so; a LUT is inflated on first use); KTX2 itself waits for Phase 13
// (spec §3.7).
//
// The camera driver calls `ctx.tonemap(...)` to draw an HDR main texture
// into an LDR target (Bevy's tonemapping node); LDR cameras tonemap in
// their mesh shaders instead, with `tonemap_in_shader_defs` and the LUT
// from `ctx.tonemapping_luts()` bound at `tonemapping_lut_view_slot` /
// `tonemapping_lut_sampler_slot`.

// Tonemapping is a camera's tonemapping method (Bevy's `Tonemapping`
// component; `tony_mc_mapface` is the default).
pub enum Tonemapping {
	// none bypasses tonemapping: no colour grading, exposure or dither.
	none
	// linear is the identity curve; colour grading, exposure and dither
	// still apply.
	linear
	reinhard
	reinhard_luminance
	aces_fitted
	agx
	somewhat_boring_display_transform
	tony_mc_mapface
	blender_filmic
	khronos_pbr_neutral
}

// is_enabled reports whether the method is not `none`.
pub fn (t Tonemapping) is_enabled() bool {
	return t != .none
}

// Tonemapping.default returns Bevy's default method.
pub fn Tonemapping.default() Tonemapping {
	return .tony_mc_mapface
}

// method_def returns the method's `TONEMAP_METHOD_*` shader def name
// (`none` and `linear` share the linear curve, as in Bevy).
pub fn (t Tonemapping) method_def() string {
	return match t {
		.none, .linear { 'TONEMAP_METHOD_LINEAR' }
		.reinhard { 'TONEMAP_METHOD_REINHARD' }
		.reinhard_luminance { 'TONEMAP_METHOD_REINHARD_LUMINANCE' }
		.aces_fitted { 'TONEMAP_METHOD_ACES_FITTED' }
		.agx { 'TONEMAP_METHOD_AGX' }
		.somewhat_boring_display_transform { 'TONEMAP_METHOD_SOMEWHAT_BORING_DISPLAY_TRANSFORM' }
		.tony_mc_mapface { 'TONEMAP_METHOD_TONY_MC_MAPFACE' }
		.blender_filmic { 'TONEMAP_METHOD_BLENDER_FILMIC' }
		.khronos_pbr_neutral { 'TONEMAP_METHOD_PBR_NEUTRAL' }
	}
}

// uses_lut reports whether the method samples a 3D LUT.
pub fn (t Tonemapping) uses_lut() bool {
	return t in [.agx, .tony_mc_mapface, .blender_filmic]
}

// DebandDither enables the debanding dither of a camera (Bevy's
// `DebandDither` component; disabled by default).
pub enum DebandDither {
	disabled
	enabled
}

// ColorGrading configures filmic colour grading of a camera (Bevy's
// `ColorGrading` component). It applies just before tonemapping, except
// `global.post_saturation`, which applies after.
pub struct ColorGrading {
pub mut:
	global     ColorGradingGlobal
	shadows    ColorGradingSection
	midtones   ColorGradingSection
	highlights ColorGradingSection
}

// ColorGradingGlobal are grading values for the whole image (Bevy's
// `ColorGradingGlobal`).
pub struct ColorGradingGlobal {
pub mut:
	// exposure is an EV offset in stops.
	exposure f32
	// temperature shifts the CIE 1931 chromaticity x (positive: redder).
	temperature f32
	// tint shifts the CIE 1931 chromaticity y (positive: more magenta).
	tint f32
	// hue rotates the hue, in radians.
	hue f32
	// post_saturation is a saturation applied after tonemapping.
	post_saturation f32 = 1.0
	// midtones_start and midtones_end are the luminance range of the
	// midtones (Bevy's `midtones_range`, 0.2..0.7). Two fields: a fixed-array
	// field default is lost when the struct is nested (pinned-V bug, see
	// spikes/v_capabilities/README.md).
	midtones_start f32 = 0.2
	midtones_end   f32 = 0.7
}

// ColorGradingSection are grading values for shadows, midtones or
// highlights (Bevy's `ColorGradingSection`).
pub struct ColorGradingSection {
pub mut:
	saturation f32 = 1.0
	contrast   f32 = 1.0
	gamma      f32 = 1.0
	gain       f32 = 1.0
	lift       f32
}

// ColorGrading.with_identical_sections uses `section` for shadows,
// midtones and highlights.
pub fn ColorGrading.with_identical_sections(global ColorGradingGlobal, section ColorGradingSection) ColorGrading {
	return ColorGrading{
		global:     global
		shadows:    section
		midtones:   section
		highlights: section
	}
}

fn (g &ColorGrading) sections_are_default() bool {
	d := ColorGradingSection{}
	return g.shadows == d && g.midtones == d && g.highlights == d
}

// Bevy's white balance constants (bevy_render/src/view/mod.rs), as
// column-major 3×3 matrices.
const rgb_to_lms = [f32(0.311692), 0.0905138, 0.00764433, 0.652085, 0.901341, 0.0486554, 0.0362225,
	0.00814478, 0.943700]!
const lms_to_rgb = [f32(4.06305), -0.40791, -0.0118812, -2.93241, 1.40437, -0.0486532, -0.130646,
	0.00353630, 1.0605344]!
const d65_xy = [f32(0.31272), 0.32903]!
const d65_lms = [f32(0.975538), 1.01648, 1.08475]!

fn f32_bits(v f32) u32 {
	return unsafe { *(&u32(&v)) }
}

fn mat3_mul(a [9]f32, b [9]f32) [9]f32 {
	mut out := [9]f32{}
	for c in 0 .. 3 {
		for r in 0 .. 3 {
			mut s := f32(0)
			for k in 0 .. 3 {
				s += a[k * 3 + r] * b[c * 3 + k]
			}
			out[c * 3 + r] = s
		}
	}
	return out
}

// balance returns the white balance matrix (column-major), Bevy's
// `ColorGradingUniform::balance`: RGB → LMS, scaled by the white point,
// back to RGB.
pub fn (g &ColorGrading) balance() [9]f32 {
	x := d65_xy[0] - g.global.temperature
	y := d65_xy[1] + g.global.tint
	lms := [f32(0.701634) + (-0.051461 + 0.452749 * x) / y, 1.15856 + (0.045854 - 0.296122 * x) / y,
		-0.904175 + (0.953127 - 0.955206 * x) / y]
	mut adj := [9]f32{}
	for i in 0 .. 3 {
		adj[i * 4] = d65_lms[i] / lms[i]
	}
	return mat3_mul(mat3_mul(lms_to_rgb, adj), rgb_to_lms)
}

// color_grading_offset is the byte offset of the colour grading fields in
// the View block (shaders/render/view.glsl); color_grading_size their size
// including the trailing padding (Bevy's `ColorGradingUniform`, std140).
pub const color_grading_offset = 608
pub const color_grading_size = 160

// uniform_floats returns the View block's colour grading fields as 40
// floats (160 bytes) to copy at `color_grading_offset`: balance (3 vec4
// columns), saturation, contrast, gamma, gain, lift (vec3s padded to 16
// bytes), then midtone_range, exposure, hue, post_saturation and padding.
pub fn (g &ColorGrading) uniform_floats() [40]f32 {
	mut f := [40]f32{}
	b := g.balance()
	for c in 0 .. 3 {
		for r in 0 .. 3 {
			f[c * 4 + r] = b[c * 3 + r]
		}
	}
	sections := [g.shadows, g.midtones, g.highlights]
	for i, s in sections {
		f[12 + i] = s.saturation
		f[16 + i] = s.contrast
		f[20 + i] = s.gamma
		f[24 + i] = s.gain
		f[28 + i] = s.lift
	}
	f[32] = g.global.midtones_start
	f[33] = g.global.midtones_end
	f[34] = g.global.exposure
	f[35] = g.global.hue
	f[36] = g.global.post_saturation
	return f
}

// write_view_uniform writes the colour grading fields into `buf`, the
// bytes of a View block (at least `color_grading_offset +
// color_grading_size` long).
pub fn (g &ColorGrading) write_view_uniform(mut buf []u8) ! {
	if buf.len < color_grading_offset + color_grading_size {
		return error('render: a View block of ${buf.len} bytes has no colour grading fields')
	}
	f := g.uniform_floats()
	for i, v in f {
		binary.little_endian_put_u32_at(mut buf, f32_bits(v), color_grading_offset + i * 4)
	}
}

// tonemapping_grading_defs returns the colour-grading defs of the
// tonemapping pass (Bevy's `TonemappingPipelineKeyFlags`). The variant
// manifest builds nested sets only, so this returns the smallest one that
// covers the grading: HUE_ROTATE comes with WHITE_BALANCE and
// SECTIONAL_COLOR_GRADING, WHITE_BALANCE with SECTIONAL_COLOR_GRADING (a
// neutral balance matrix and neutral sections leave colours unchanged).
pub fn tonemapping_grading_defs(g &ColorGrading) []shader.ShaderDefVal {
	hue := g.global.hue != 0
	balance := hue || g.global.temperature != 0 || g.global.tint != 0
	sectional := balance || !g.sections_are_default()
	mut defs := []shader.ShaderDefVal{}
	if hue {
		defs << shader.def_bool('HUE_ROTATE', true)
	}
	if balance {
		defs << shader.def_bool('WHITE_BALANCE', true)
	}
	if sectional {
		defs << shader.def_bool('SECTIONAL_COLOR_GRADING', true)
	}
	return defs
}

// tonemapping_defs returns the method and dither defs of a tonemapping
// method (`TONEMAP_METHOD_*`, and DEBAND_DITHER when `deband`).
pub fn tonemapping_defs(method Tonemapping, deband bool) []shader.ShaderDefVal {
	mut defs := [shader.def_bool(method.method_def(), true)]
	if deband {
		defs << shader.def_bool('DEBAND_DITHER', true)
	}
	return defs
}

// tonemap_in_shader_defs returns the defs a mesh pipeline adds for a view
// (Bevy's mesh view key): for LDR views with tonemapping enabled,
// TONEMAP_IN_SHADER, the method and DEBAND_DITHER; nothing for HDR views
// (the tonemapping pass handles them) or `none`. Shaders with these defs
// import core_pipeline::tonemapping and, for LUT methods, need the LUT
// bound (`TonemappingLuts.texture`, `tonemapping_lut_view_slot`,
// `tonemapping_lut_sampler_slot`).
pub fn tonemap_in_shader_defs(hdr bool, method Tonemapping, deband bool) []shader.ShaderDefVal {
	if hdr || !method.is_enabled() {
		return []
	}
	mut defs := [shader.def_bool('TONEMAP_IN_SHADER', true)]
	defs << tonemapping_defs(method, deband)
	return defs
}

// The LUT's slots (shaders/core_pipeline/lut_bindings.glsl): the last view
// and sampler slots of group 0.
pub const tonemapping_lut_view_slot = 15

// tonemapping_auto_exposure_view_slot is the view slot of the auto exposure
// buffer in the tonemapping pass (AUTO_EXPOSURE).
pub const tonemapping_auto_exposure_view_slot = 1

// tonemapping_auto_exposure_sampler_slot samples the exposure texture
// (AUTO_EXPOSURE_TEXTURE): R32F is not filterable on GLES3.
pub const tonemapping_auto_exposure_sampler_slot = 1
pub const tonemapping_lut_sampler_slot = 5

// LutData is a decoded LUT file (tools/luts.vsh): level 0 of a 3D texture,
// a 2D array (`depth` layers) or a 2D texture (`depth` 1).
pub struct LutData {
pub:
	width  int
	height int
	depth  int
	format TextureFormat
	texels []u8
}

// parse_lut reads a `.lut` file: 'VLUT', width, height, depth and a Vulkan
// format (u32 little-endian each), then the texels.
pub fn parse_lut(data []u8) !LutData {
	if data.len < 20 || data[..4].bytestr() != 'VLUT' {
		return error('render: not a LUT file')
	}
	w := int(binary.little_endian_u32_at(data, 4))
	h := int(binary.little_endian_u32_at(data, 8))
	d := int(binary.little_endian_u32_at(data, 12))
	format := match binary.little_endian_u32_at(data, 16) {
		9 { TextureFormat.r8_unorm }
		16 { TextureFormat.rg8_unorm }
		97 { TextureFormat.rgba16_float }
		123 { TextureFormat.rgb9e5_ufloat }
		else {
			return error('render: LUT format ${binary.little_endian_u32_at(data, 16)} unsupported')
		}
	}
	size := w * h * d * format.bytes_per_pixel()
	if data.len != 20 + size {
		return error('render: LUT of ${w}x${h}x${d} has ${data.len - 20} bytes of texels, expected ${size}')
	}
	return LutData{
		width:  w
		height: h
		depth:  d
		format: format
		texels: data[20..]
	}
}

// tony_mc_mapface_lut_file returns the embedded Tony McMapface LUT file
// (decoded from Bevy's KTX2 files by tools/luts.vsh, like the others).
pub fn tony_mc_mapface_lut_file() []u8 {
	return $embed_file('../../assets/luts/tony_mc_mapface.lut', .zlib).to_bytes()
}

// agx_lut_file returns the embedded AgX LUT file.
pub fn agx_lut_file() []u8 {
	return $embed_file('../../assets/luts/agx.lut', .zlib).to_bytes()
}

// blender_filmic_lut_file returns the embedded Blender Filmic LUT file.
pub fn blender_filmic_lut_file() []u8 {
	return $embed_file('../../assets/luts/blender_filmic.lut', .zlib).to_bytes()
}

fn lut_texture(file []u8, label string) !Texture {
	l := parse_lut(file)!
	return create_texture(TextureDescriptor{
		label:     label
		width:     l.width
		height:    l.height
		layers:    l.depth
		format:    l.format
		dimension: .d3
	}, l.texels)
}

// TonemappingLuts are the 3D LUT textures (Bevy's `TonemappingLuts`) and
// their sampler (clamped, linear).
pub struct TonemappingLuts {
pub:
	tony_mc_mapface Texture
	agx             Texture
	blender_filmic  Texture
	sampler         Sampler
}

// texture returns the LUT a method binds (Bevy's `get_lut_bindings`):
// methods without a LUT get AgX's, the smallest.
pub fn (l &TonemappingLuts) texture(method Tonemapping) Texture {
	return match method {
		.tony_mc_mapface { l.tony_mc_mapface }
		.blender_filmic { l.blender_filmic }
		else { l.agx }
	}
}

// bind sets the LUT of `method` in `b`, at the LUT slots.
pub fn (l &TonemappingLuts) bind(mut b sg.Bindings, method Tonemapping) {
	b.views[tonemapping_lut_view_slot] = l.texture(method).view
	b.samplers[tonemapping_lut_sampler_slot] = l.sampler.handle
}

// TonemappingState is the render context's tonemapping data: the LUTs,
// created on first use, and the pass's shaders and pipelines.
@[heap]
struct TonemappingState {
mut:
	luts      ?TonemappingLuts
	sampler   ?Sampler // the source texture's (nearest, Bevy's default)
	shaders   map[string]sg.Shader
	pipelines map[string]sg.Pipeline
}

// tonemapping_states maps render contexts to their tonemapping state
// (render.v's `RenderContext` is not extended from this file).
__global tonemapping_states = map[voidptr]voidptr{}

fn (mut ctx RenderContext) tonemapping_state() &TonemappingState {
	key := voidptr(ctx)
	if p := tonemapping_states[key] {
		return unsafe { &TonemappingState(p) }
	}
	s := &TonemappingState{}
	tonemapping_states[key] = voidptr(s)
	return s
}

// tonemapping_luts returns the LUT textures, creating them on first use
// (the device must be ready).
pub fn (mut ctx RenderContext) tonemapping_luts() !TonemappingLuts {
	mut st := ctx.tonemapping_state()
	if l := st.luts {
		return l
	}
	if !ctx.device.ready {
		return error('render: tonemapping LUTs need a device')
	}
	l := TonemappingLuts{
		tony_mc_mapface: lut_texture(tony_mc_mapface_lut_file(), 'tony_mc_mapface_lut')!
		agx:             lut_texture(agx_lut_file(), 'agx_lut')!
		blender_filmic:  lut_texture(blender_filmic_lut_file(), 'blender_filmic_lut')!
		sampler:         create_sampler(SamplerDescriptor{})!
	}
	st.luts = l
	return l
}

// tonemapping_pass_defs returns the defs of the tonemapping pass variant.
pub fn tonemapping_pass_defs(method Tonemapping, deband bool, grading &ColorGrading) []shader.ShaderDefVal {
	if method == .none {
		return tonemapping_defs(.linear, false)
	}
	mut defs := tonemapping_defs(method, deband)
	defs << tonemapping_grading_defs(grading)
	return defs
}

// tonemapping_view_uniform packs the View block (shaders/render/view.glsl,
// `size` bytes from the shader's reflection): matrices, position, viewport
// and the colour grading. The view exposure is 1 and frustum planes are
// zero (the tonemapping pass reads only the grading).
pub fn tonemapping_view_uniform(view &ExtractedView, grading &ColorGrading, size int) ![]u8 {
	mut f := []f32{len: size / 4}
	view_from_world := view.world_from_view.inverse()
	clip_from_view := view.jittered_clip_from_view()
	clip_from_world := clip_from_view.mul_mat4(view_from_world)
	mats := [clip_from_world, view.clip_from_view.mul_mat4(view_from_world), clip_from_world.inverse(),
		view.world_from_view, view_from_world, clip_from_view, clip_from_view.inverse()]
	for i, m in mats {
		a := m.to_cols_array()
		for j in 0 .. 16 {
			f[i * 16 + j] = a[j]
		}
	}
	p := view.world_position
	vp := view.viewport
	for i, v in [p.x, p.y, p.z, f32(1), f32(vp[0]), f32(vp[1]), f32(vp[2]), f32(vp[3]), f32(vp[0]),
		f32(vp[1]), f32(vp[2]), f32(vp[3])] {
		f[112 + i] = v
	}
	f[148], f[149], f[150] = p.x, p.y, p.z
	mut buf := []u8{len: size}
	for i, v in f {
		binary.little_endian_put_u32_at(mut buf, f32_bits(v), i * 4)
	}
	grading.write_view_uniform(mut buf)!
	return buf
}

// tonemap draws `src` (an HDR main texture) tonemapped into the colour
// attachment of `dst` (an LDR texture with `render_attachment` usage), in
// its own pass that clears `dst` first (Bevy's `tonemapping` node). For
// `none` it copies without grading. Colour grading is neutral; see
// `tonemap_graded`.
pub fn (mut ctx RenderContext) tonemap(src Texture, dst Texture, view &ExtractedView, method Tonemapping, deband bool) ! {
	ctx.tonemap_graded(src, dst, view, method, deband, ColorGrading{})!
}

// tonemap_graded is `tonemap` with the camera's `ColorGrading`.
pub fn (mut ctx RenderContext) tonemap_graded(src Texture, dst Texture, view &ExtractedView, method Tonemapping, deband bool, grading ColorGrading) ! {
	shaders := ctx.shaders or { return error('render: no shaders for backend ${ctx.device.backend}') }
	g := if method == .none { ColorGrading{} } else { grading }
	mut defs := tonemapping_pass_defs(method, deband, g)
	// Auto exposure (post_process) adds to the grading's exposure.
	auto_exposure := if method == .none {
		?AutoExposureSource(none)
	} else {
		ctx.view_auto_exposure(view)
	}
	if ae := auto_exposure {
		defs << shader.def_bool('AUTO_EXPOSURE', true)
		if ae is Texture {
			defs << shader.def_bool('AUTO_EXPOSURE_TEXTURE', true)
		}
	}
	variant := shaders.table.get('core_pipeline::tonemapping_frag', shaders.dialect, defs)!
	mut ub_size := 0
	for ub in variant.uniform_blocks {
		if ub.slot == shader.ub_view_fragment {
			ub_size = ub.size
		}
	}
	needs_lut := variant.views.any(it.slot == tonemapping_lut_view_slot)
	mut st := ctx.tonemapping_state()
	dkey := shader.defs_string(defs)
	format := dst.descriptor.format
	pkey := '${dkey}:${int(format)}:${dst.descriptor.sample_count}'
	mut pip := sg.Pipeline{}
	if p := st.pipelines[pkey] {
		pip = p
	} else {
		mut shd := sg.Shader{}
		if s := st.shaders[dkey] {
			shd = s
		} else {
			shd = shaders.make_shader('core_pipeline::tonemapping_frag', defs)!
			st.shaders[dkey] = shd
		}
		mut desc := sg.PipelineDesc{
			shader:         shd
			primitive_type: .triangles
			color_count:    1
			sample_count:   dst.descriptor.sample_count
			label:          c'tonemapping'
		}
		desc.colors[0] = C.sg_color_target_state{
			pixel_format: format.pixel_format()
		}
		desc.depth = C.sg_depth_state{
			pixel_format: .none
		}
		pip = sg.make_pipeline(&desc)
		if sg.query_pipeline_state(pip) != .valid {
			return error('render: creating the tonemapping pipeline failed')
		}
		st.pipelines[pkey] = pip
	}
	mut sampler := Sampler{}
	if s := st.sampler {
		sampler = s
	} else {
		sampler = create_sampler(SamplerDescriptor{
			mag_filter:    .nearest
			min_filter:    .nearest
			mipmap_filter: .nearest
		})!
		st.sampler = sampler
	}
	mut b := sg.Bindings{}
	b.views[0] = src.view
	b.samplers[0] = sampler.handle
	if needs_lut {
		luts := ctx.tonemapping_luts()!
		luts.bind(mut b, method)
	}
	if ae := auto_exposure {
		match ae {
			StorageBuffer {
				b.views[tonemapping_auto_exposure_view_slot] = ae.view
			}
			Texture {
				// The pass's own sampler is nearest, as a non-filtering
				// slot needs.
				b.views[tonemapping_auto_exposure_view_slot] = ae.view
				b.samplers[tonemapping_auto_exposure_sampler_slot] = sampler.handle
			}
		}
	}
	mut pass := sg.Pass{}
	pass.attachments.colors[0] = dst.attachment_view
	pass.action.colors[0] = color_action([f32(0), 0, 0, 0]!)
	sg.begin_pass(&pass)
	sg.apply_pipeline(pip)
	sg.apply_bindings(&b)
	if ub_size > 0 {
		data := tonemapping_view_uniform(view, g, ub_size)!
		r := sg.array_range(data)
		sg.apply_uniforms(shader.ub_view_fragment, &r)
	}
	sg.draw(0, 3, 1)
	sg.end_pass()
}
