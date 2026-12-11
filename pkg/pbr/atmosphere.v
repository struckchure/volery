@[has_globals]
module pbr

// The atmosphere: Bevy's `bevy_pbr::atmosphere` (T11x), Hillaire's
// "A Scalable and Production Ready Sky and Atmosphere Rendering Technique".
// A camera with `AtmosphereSettings` renders the nearest `light.Atmosphere`:
// four compute LUTs before its main pass (transmittance, multiscattering,
// sky view, aerial view), the sky and aerial perspective blended over the
// main pass after the opaque phase, and directional lights attenuated by
// the transmittance LUT in the forward and deferred shaders (ATMOSPHERE).
//
// Volery differences: the sky pass interrupts the main pass
// (`render.draw_over_view_main_pass`), since sokol cannot sample the open
// pass's depth; without dual-source blending its transmittance is grey
// (Bevy's fallback, D14); the aerial-view LUT is a 2D atlas of its slices
// (sokol's storage views hold one 3D slice on D3D11 and GL); the planet's
// record is in the light table's last row and directional lights' sun disks
// in their records (no free uniform block). Without compute or storage
// images (GLES3, WebGL2, macOS GL 4.1), where Bevy has the atmosphere off,
// Volery renders the LUTs with fragment shaders instead (D15,
// `run_luts_raster`), and `AtmosphereEnvironmentMapLight` renders its cube
// and runs the generated environment filters as fragment passes too.
import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.extract
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.transform
import log
import os

// AtmosphereMode is how the sky is rendered (Bevy's `AtmosphereMode`).
pub enum AtmosphereMode {
	// lookup_texture samples the sky-view and aerial-view LUTs: fast,
	// for cameras near the ground.
	lookup_texture
	// raymarched raymarches every pixel: slower, accurate from any height.
	raymarched
}

// AtmosphereSettings turns on the atmosphere for a `Camera3d` and sets its
// LUT sizes and sample counts (Bevy's `AtmosphereSettings`, Bevy's
// defaults). It requires HDR.
pub struct AtmosphereSettings {
pub mut:
	transmittance_lut_size       math.UVec2 = math.UVec2{256, 128}
	multiscattering_lut_size     math.UVec2 = math.UVec2{32, 32}
	sky_view_lut_size            math.UVec2 = math.UVec2{400, 200}
	aerial_view_lut_size         math.UVec3 = math.UVec3{32, 32, 32}
	transmittance_lut_samples    u32        = 40
	multiscattering_lut_dirs     u32        = 64
	multiscattering_lut_samples  u32        = 20
	sky_view_lut_samples         u32        = 16
	aerial_view_lut_samples      u32        = 10
	aerial_view_lut_max_distance f32        = 3.2e4
	sky_max_samples              u32        = 16
	rendering_method             AtmosphereMode
}

// required returns what the settings require: HDR (Bevy's `#[require(Hdr)]`).
pub fn (s AtmosphereSettings) required() []ecs.Required {
	return [ecs.require(render.Hdr{})]
}

// AtmosphereRecord is the atmosphere a view renders (Bevy's
// `ExtractedAtmosphere` and the camera's settings).
pub struct AtmosphereRecord {
pub:
	inner_radius        f32
	outer_radius        f32
	ground_albedo       math.Vec3
	world_to_atmosphere math.Mat4
	medium              asset.AssetId[light.ScatteringMedium]
	settings            AtmosphereSettings
}

// atmosphere_record_texel is where the record starts in the light table's
// last row (after the probes' and volumes' records).
const atmosphere_record_texel = 1016
// atmosphere_transmittance_view_slot is the forward shader's view 13 (spec
// §3.3), read with the environment's linear-clamp sampler 2.
pub const atmosphere_transmittance_view_slot = 13

const atmosphere_params_block = 3
const atmosphere_sky_depth_view = 8
const atmosphere_output_view = 9

// atmosphere_world_to_atmosphere is Bevy's `world_to_atmosphere`: the
// inverse of the atmosphere's translation and scale (no rotation). An
// untransformed atmosphere sits at -Y × inner radius (Bevy's `on_add` hook),
// so the ground is at y = 0.
pub fn atmosphere_world_to_atmosphere(gt transform.GlobalTransform, inner_radius f32) math.Mat4 {
	scale, _, mut translation := gt.affine.to_scale_rotation_translation()
	if gt == transform.GlobalTransform{} {
		translation = math.Vec3{0, -inner_radius, 0}
	}
	return math.mat4_from_scale_rotation_translation(scale, math.quat_identity, translation).inverse()
}

// snapshot_atmosphere selects the view's atmosphere (Bevy's
// `extract_atmosphere`): the nearest to the camera, for a camera with
// `AtmosphereSettings`, on a device that can render it (`atmosphere_supported`).
fn snapshot_atmosphere(world &ecs.World, ids PhysicalLightingIds, view_entity ecs.Entity, camera_position math.Vec3) ?AtmosphereRecord {
	sp := world.get_by_id(view_entity, ids.atmosphere_settings) or { return none }
	mut ctx := render.context()
	// Not before the device exists (its capabilities are unknown).
	if _ := ctx.shader_dialect() {
	} else {
		return none
	}
	if !atmosphere_supported(mut ctx) {
		return none
	}
	settings := unsafe { *&AtmosphereSettings(sp) }
	mut best := ?AtmosphereRecord(none)
	mut best_distance := f32(0)
	for entity in world.entities_with_id(ids.atmosphere) {
		ap := world.get_by_id(entity, ids.atmosphere) or { continue }
		a := unsafe { &light.Atmosphere(ap) }
		mut gt := transform.GlobalTransform{}
		if value := world.get_by_id(entity, ids.global_transform) {
			gt = unsafe { *&transform.GlobalTransform(value) }
		}
		w2a := atmosphere_world_to_atmosphere(gt, a.inner_radius)
		distance := w2a.inverse().w_axis.truncate().distance(camera_position)
		if _ := best {
			if distance >= best_distance {
				continue
			}
		}
		best_distance = distance
		best = AtmosphereRecord{
			inner_radius:        a.inner_radius
			outer_radius:        a.outer_radius
			ground_albedo:       a.ground_albedo
			world_to_atmosphere: w2a
			medium:              a.medium.id
			settings:            settings
		}
	}
	return best
}

// atmosphere_uses_compute reports whether the LUTs are compute passes
// (Bevy's path); otherwise they are fragment passes (D15).
fn atmosphere_uses_compute(ctx &render.RenderContext) bool {
	return ctx.capabilities.has(.compute | .storage_images)
}

// atmosphere_supported reports whether the device can render the
// atmosphere: with compute and storage images, or with fragment passes
// into filterable RGBA16F targets reading filterable RGBA32F medium LUTs
// (GLES3 needs EXT_color_buffer_half_float and OES_texture_float_linear).
fn atmosphere_supported(mut ctx render.RenderContext) bool {
	if atmosphere_uses_compute(ctx) {
		return true
	}
	if render.renderable_filterable(.rgba16_float) && render.filterable(.rgba32_float) {
		return true
	}
	// Logs once that the atmosphere is off.
	return ctx.supports('atmosphere', .compute | .storage_images)
}

// pack_atmosphere_record writes the planet's record into the light table's
// last row: radii, then world_to_atmosphere's three rows.
fn pack_atmosphere_record(a AtmosphereRecord, mut row []f32) {
	o := atmosphere_record_texel * 4
	row[o], row[o + 1] = a.inner_radius, a.outer_radius
	m := a.world_to_atmosphere
	cols := [m.x_axis.to_array(), m.y_axis.to_array(), m.z_axis.to_array(), m.w_axis.to_array()]
	for r in 0 .. 3 {
		for c in 0 .. 4 {
			row[o + 4 + r * 4 + c] = cols[c][r]
		}
	}
}

// bake_scattering_medium is Bevy's `GpuScatteringMedium::prepare_asset`:
// the density LUT (falloff_resolution × 2: absorption, then scattering) and
// the scattering LUT (falloff_resolution × phase_resolution, phase-weighted
// scattering with Bevy's non-linear phase mapping), as RGBA floats.
pub fn bake_scattering_medium(m light.ScatteringMedium) ([]f32, []f32) {
	fr, pr := int(m.falloff_resolution), int(m.phase_resolution)
	mut density := []f32{len: fr * 2 * 4}
	for i in 0 .. fr {
		falloff := (f32(i) + 0.5) / f32(fr)
		for t in m.terms {
			f := t.falloff.sample(falloff)
			for c in 0 .. 3 {
				density[i * 4 + c] += t.absorption.to_array()[c] * f
				density[(fr + i) * 4 + c] += t.scattering.to_array()[c] * f
			}
		}
	}
	mut scattering := []f32{len: fr * pr * 4}
	inv_n := f32(1) / 0.5
	for raw_i in 0 .. fr * pr {
		i := raw_i % pr
		j := raw_i / pr
		// Bevy divides the falloff index by falloff_resolution.
		falloff := (f32(i) + 0.5) / f32(fr)
		phase := (f32(j) + 0.5) / f32(pr)
		s := 2 * phase - 1
		sign := if s < 0 {
			f32(-1)
		} else if s > 0 {
			f32(1)
		} else {
			f32(0)
		}
		neg_l_dot_v := sign * (1 - f32(stdmath.pow(1 - stdmath.abs(f64(s)), f64(inv_n))))
		for t in m.terms {
			f := t.falloff.sample(falloff)
			p := t.phase.sample(neg_l_dot_v)
			scattering[raw_i * 4] += t.scattering.x * p.red * f
			scattering[raw_i * 4 + 1] += t.scattering.y * p.green * f
			scattering[raw_i * 4 + 2] += t.scattering.z * p.blue * f
		}
	}
	return density, scattering
}

// atmosphere_transforms is Bevy's `prepare_atmosphere_transforms`: the
// atmosphere space at the camera, with the local up as y and a world-fixed
// azimuth reference, and its transpose (the inverse of its 3x3 part).
pub fn atmosphere_transforms(world_to_atmosphere math.Mat4, world_from_view math.Mat4) (math.Mat4, math.Mat4) {
	cam_world := world_from_view.w_axis.truncate()
	cam_pos := world_to_atmosphere.transform_point3(cam_world)
	atmo_y := if cam_pos.length() > 0 { cam_pos.normalize() } else { math.vec3_y }
	world_ref := math.Vec3{0, 0, -1}
	ref_horizontal := world_ref - atmo_y.mul_scalar(atmo_y.dot(world_ref))
	atmo_z := if ref_horizontal.length() > 1e-6 {
		ref_horizontal.normalize()
	} else {
		fallback := math.Vec3{0, -1, 0}
		(fallback - atmo_y.mul_scalar(atmo_y.dot(fallback))).normalize()
	}
	atmo_x := atmo_y.cross(atmo_z).normalize()
	world_from_atmosphere := math.mat4_from_cols(math.Vec4{atmo_x.x, atmo_x.y, atmo_x.z, 0},
		math.Vec4{atmo_y.x, atmo_y.y, atmo_y.z, 0}, math.Vec4{atmo_z.x, atmo_z.y, atmo_z.z, 0},
		math.Vec4{cam_world.x, cam_world.y, cam_world.z, 1})
	return world_from_atmosphere, world_from_atmosphere.transpose()
}

// atmosphere_params packs the passes' uniform block (pbr::atmosphere::params).
pub fn atmosphere_params(a AtmosphereRecord, view &render.ExtractedView, light_count int) []u8 {
	s := a.settings
	world_from_atmosphere, atmosphere_from_world := atmosphere_transforms(a.world_to_atmosphere,
		view.world_from_view)
	mut v := []f32{cap: 108}
	for m in [a.world_to_atmosphere, world_from_atmosphere, atmosphere_from_world,
		view.clip_from_view.inverse(), view.world_from_view] {
		v << m.to_cols_array()[..]
	}
	p := view.world_from_view.w_axis
	v << [p.x, p.y, p.z, view.exposure]
	v << [a.ground_albedo.x, a.ground_albedo.y, a.ground_albedo.z, a.inner_radius]
	v << [a.outer_radius, f32(light_count), f32(int(s.rendering_method)), f32(s.sky_max_samples)]
	v << [f32(s.transmittance_lut_size.x), f32(s.transmittance_lut_size.y),
		f32(s.multiscattering_lut_size.x), f32(s.multiscattering_lut_size.y)]
	v << [f32(s.sky_view_lut_size.x), f32(s.sky_view_lut_size.y), f32(s.aerial_view_lut_size.x),
		f32(s.aerial_view_lut_size.y)]
	v << [f32(s.aerial_view_lut_size.z), f32(s.transmittance_lut_samples),
		f32(s.multiscattering_lut_dirs), f32(s.multiscattering_lut_samples)]
	v << [f32(s.sky_view_lut_samples), f32(s.aerial_view_lut_samples), s.aerial_view_lut_max_distance,
		0]
	return mesh.float32(v).data
}

struct MediumLuts {
	key        string
	density    render.Texture
	scattering render.Texture
}

fn (m &MediumLuts) destroy() {
	m.density.destroy()
	m.scattering.destroy()
}

struct AtmosphereLuts {
	sizes           string
	transmittance   render.StorageTexture
	multiscattering render.StorageTexture
	sky_view        render.StorageTexture
	aerial_view     render.StorageTexture
}

fn (l &AtmosphereLuts) destroy() {
	l.transmittance.destroy()
	l.multiscattering.destroy()
	l.sky_view.destroy()
	l.aerial_view.destroy()
}

// AtmosphereEnvironment is a camera's `light.AtmosphereEnvironmentMapLight`
// cube (the sky rendered into every mip) and its filtered map. Without
// compute (`raster`, D15) the cube is a colour array (`source_color`) the
// sky renders a face and mip at a time; with compute, a layered storage
// texture (`source`).
struct AtmosphereEnvironment {
	size         int
	mips         int
	raster       bool
	source       ?render.StorageTexture
	source_color ?render.ColorArray
	output       environment_render.GeneratedEnvironmentOutput
}

fn (e &AtmosphereEnvironment) source_texture() !render.Texture {
	if c := e.source_color {
		return c.texture
	}
	if s := e.source {
		return s.texture
	}
	return error('atmosphere: no environment cube')
}

fn (e &AtmosphereEnvironment) destroy() {
	if c := e.source_color {
		c.destroy()
	}
	if s := e.source {
		s.destroy()
	}
	e.output.destroy()
}

@[heap]
struct AtmosphereState {
	context voidptr
	ids     PhysicalLightingIds
	env_id  ecs.ComponentId
mut:
	requests map[u64]AtmosphereRecord
	// media are the requested media's sources, by asset cache key.
	media     map[string]light.ScatteringMedium
	media_key map[u64]string
	medium    map[string]MediumLuts
	luts      map[u64]AtmosphereLuts
	// env_sizes are the cube sizes of cameras with an
	// AtmosphereEnvironmentMapLight; environments their cubes.
	env_sizes    map[u64]int
	environments map[u64]AtmosphereEnvironment
	params       map[u64][]u8
	ready        map[u64]bool
	pipelines    map[string]render.CachedRenderPipelineId
	compute      map[string]render.CachedComputePipelineId
	linear       ?render.Sampler
	warned       map[string]bool
	dbg_frames   int
}

__global atmosphere_state_ptr = unsafe { nil }

fn atmosphere_state() ?&AtmosphereState {
	if atmosphere_state_ptr == unsafe { nil } {
		return none
	}
	st := unsafe { &AtmosphereState(atmosphere_state_ptr) }
	if st.context != voidptr(render.context()) {
		return none
	}
	return st
}

// atmosphere_view_key returns `mesh_key_atmosphere` for a view whose LUTs
// were computed this frame.
fn atmosphere_view_key(view u64) MeshPipelineKey {
	st := atmosphere_state() or { return mesh_key_none }
	if view in st.luts && view in st.requests {
		return mesh_key_atmosphere
	}
	return mesh_key_none
}

// bind_atmosphere_transmittance binds the view's transmittance LUT at
// view 13 (sampler 2 is the environment's, set by the standard view
// binding).
fn bind_atmosphere_transmittance(view render.ViewKey, mut pass render.TrackedRenderPass) bool {
	st := atmosphere_state() or { return false }
	luts := st.luts[u64(view)] or { return false }
	pass.set_view(atmosphere_transmittance_view_slot, luts.transmittance.texture.view)
	return true
}

// AtmospherePlugin renders atmospheres (Bevy's `AtmospherePlugin` and
// `ScatteringMediumPlugin`; added by `PbrPlugin`).
pub struct AtmospherePlugin {}

// build registers the medium asset, the extraction, the LUT hook and the
// main-pass queries the sky pass needs.
pub fn (p AtmospherePlugin) build(mut a app.App) {
	asset.init_asset[light.ScatteringMedium](mut a)
	mut world := a.world_mut()
	st := &AtmosphereState{
		context: voidptr(render.context())
		ids:     register_physical_lighting_ids(mut world)
		env_id:  world.register_component[light.AtmosphereEnvironmentMapLight]()
	}
	ptr := voidptr(st)
	atmosphere_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &AtmosphereState(ptr) }
		state.destroy()
	})
	// Bevy's `configure_camera_depth_usages`, and the split the sky pass
	// makes.
	ctx.add_view_depth_texture_query(fn [ptr] (view &render.ExtractedView) bool {
		state := unsafe { &AtmosphereState(ptr) }
		return view.entity.to_bits() in state.requests
	})
	ctx.add_view_main_pass_split_query(fn [ptr] (view &render.ExtractedView) bool {
		state := unsafe { &AtmosphereState(ptr) }
		return view.entity.to_bits() in state.requests
	})
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, info &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut state := unsafe { &AtmosphereState(ptr) }
		state.compute_luts(view, mut ctx)
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractAtmosphere{ state: ptr }))
}

fn (mut st AtmosphereState) destroy() {
	for _, l in st.luts {
		l.destroy()
	}
	for _, m in st.medium {
		m.destroy()
	}
	for key, e in st.environments {
		environment_render.remove_atmosphere_environment_map(key)
		e.destroy()
	}
	st.environments.clear()
	if s := st.linear {
		s.destroy()
	}
	st.luts.clear()
	st.medium.clear()
	st.linear = none
	st.pipelines.clear()
	st.compute.clear()
	st.ready.clear()
}

struct ExtractAtmosphere {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

// run extracts each 3D camera's atmosphere and its medium's source.
fn (mut s ExtractAtmosphere) run() ! {
	mut st := unsafe { &AtmosphereState(s.state) }
	main := s.extract.get().main_world()
	st.requests.clear()
	st.media_key.clear()
	st.env_sizes.clear()
	media_ptr := main.get_resource[asset.Assets[light.ScatteringMedium]]() or { return }
	media := unsafe { &asset.Assets[light.ScatteringMedium](media_ptr) }
	ctx := render.context()
	for view in ctx.views {
		if view.core != .core_3d {
			continue
		}
		record := snapshot_atmosphere(main, st.ids, view.entity, view.world_from_view.w_axis.truncate()) or {
			continue
		}
		medium := media.get(record.medium) or { continue }
		key := media.cache_key(record.medium)
		if key !in st.media {
			st.media[key] = *medium
		}
		st.requests[view.entity.to_bits()] = record
		st.media_key[view.entity.to_bits()] = key
		if ep := main.get_by_id(view.entity, st.env_id) {
			e := unsafe { &light.AtmosphereEnvironmentMapLight(ep) }
			st.env_sizes[view.entity.to_bits()] = int(e.validated_size().x)
		}
	}
}

fn (mut st AtmosphereState) warn_once(key string, msg string) {
	if st.warned[key] or { false } {
		return
	}
	st.warned[key] = true
	log.error(msg)
}

fn (mut st AtmosphereState) linear_sampler() !render.Sampler {
	if s := st.linear {
		return s
	}
	s := render.create_sampler(render.SamplerDescriptor{
		mag_filter: .linear
		min_filter: .linear
	})!
	st.linear = s
	return s
}

fn (mut st AtmosphereState) medium_luts(key string) !MediumLuts {
	if m := st.medium[key] {
		return m
	}
	source := st.media[key] or { return error('atmosphere: medium ${key} not extracted') }
	density, scattering := bake_scattering_medium(source)
	fr, pr := int(source.falloff_resolution), int(source.phase_resolution)
	m := MediumLuts{
		key:        key
		density:    render.create_texture(render.TextureDescriptor{
			label:  'scattering_medium_density_lut'
			width:  fr
			height: 2
			format: .rgba32_float
		}, mesh.float32(density).data)!
		scattering: render.create_texture(render.TextureDescriptor{
			label:  'scattering_medium_scattering_lut'
			width:  fr
			height: pr
			format: .rgba32_float
		}, mesh.float32(scattering).data)!
	}
	st.medium[key] = m
	return m
}

fn atmosphere_storage(label string, width int, height int) !render.StorageTexture {
	return render.create_storage_texture(render.TextureDescriptor{
		label:  label
		width:  width
		height: height
		format: .rgba16_float
	})
}

// atmosphere_render_target is a LUT the fragment path renders (D15): an
// RGBA16F colour attachment in a StorageTexture without storage views.
fn atmosphere_render_target(label string, width int, height int) !render.StorageTexture {
	t := render.create_texture(render.TextureDescriptor{
		label:  label
		width:  width
		height: height
		format: .rgba16_float
		usage:  render.TextureUsages{
			render_attachment: true
		}
	}, [])!
	return render.StorageTexture{
		texture: t
	}
}

fn atmosphere_lut(label string, width int, height int, raster bool) !render.StorageTexture {
	if raster {
		return atmosphere_render_target(label, width, height)
	}
	return atmosphere_storage(label, width, height)
}

fn (mut st AtmosphereState) view_luts(key u64, s AtmosphereSettings, raster bool) !AtmosphereLuts {
	sizes := '${s.transmittance_lut_size}|${s.multiscattering_lut_size}|${s.sky_view_lut_size}|${s.aerial_view_lut_size}'
	if l := st.luts[key] {
		if l.sizes == sizes {
			return l
		}
		l.destroy()
		st.luts.delete(key)
	}
	l := AtmosphereLuts{
		sizes:           sizes
		transmittance:   atmosphere_lut('atmosphere_transmittance_lut', int(s.transmittance_lut_size.x),
			int(s.transmittance_lut_size.y), raster)!
		multiscattering: atmosphere_lut('atmosphere_multiscattering_lut', int(s.multiscattering_lut_size.x),
			int(s.multiscattering_lut_size.y), raster)!
		sky_view:        atmosphere_lut('atmosphere_sky_view_lut', int(s.sky_view_lut_size.x),
			int(s.sky_view_lut_size.y), raster)!
		// The aerial-view slices stacked vertically.
		aerial_view:     atmosphere_lut('atmosphere_aerial_view_lut', int(s.aerial_view_lut_size.x),
			int(s.aerial_view_lut_size.y * s.aerial_view_lut_size.z), raster)!
	}
	st.luts[key] = l
	return l
}

fn (mut st AtmosphereState) compute_pipeline(module string) !render.CachedComputePipelineId {
	if id := st.compute[module] {
		return id
	}
	mut cache := render.pipeline_cache()
	id := cache.queue_compute_pipeline(render.ComputePipelineDescriptor{
		label:         module
		shader_module: module
	})
	cache.block_on_compute_pipeline(id)
	if cache.get_compute_pipeline(id) == none {
		return error('atmosphere: ${module}: ${cache.get_compute_pipeline_error(id)}')
	}
	st.compute[module] = id
	return id
}

// compute_luts is Bevy's `atmosphere_luts` node, before the main pass.
fn (mut st AtmosphereState) compute_luts(view &render.ExtractedView, mut ctx render.RenderContext) {
	key := view.entity.to_bits()
	st.ready[key] = false
	record := st.requests[key] or { return }
	st.run_luts(key, record, view, mut ctx) or {
		st.warn_once(err.msg(), 'atmosphere: ${err.msg()}')
		return
	}
	st.ready[key] = true
}

fn groups(n u32) int {
	return int((n + 15) / 16)
}

fn (mut st AtmosphereState) run_luts(key u64, record AtmosphereRecord, view &render.ExtractedView, mut ctx render.RenderContext) ! {
	lighting := physical_lighting_state() or { return error('no lighting state') }
	lv := lighting.views[key] or { return error('no light table for the view') }
	light_texture := lv.texture or { return error('no light table for the view') }
	nearest := lighting.sampler or { return error('no light table sampler') }
	snapshot := lighting.cpu_snapshots[key] or { return error('no light snapshot') }
	medium := st.medium_luts(st.media_key[key] or { '' })!
	s := record.settings
	raster := !atmosphere_uses_compute(ctx)
	luts := st.view_luts(key, s, raster)!
	linear := st.linear_sampler()!
	params := atmosphere_params(record, view, snapshot.lights.len)
	st.params[key] = params
	if raster {
		st.run_luts_raster(params, light_texture, nearest, medium, luts, linear)!
		if size := st.env_sizes[key] {
			st.render_environment(key, size, params, light_texture, nearest, medium,
				luts, linear, mut ctx)!
		}
		return
	}
	cache := render.pipeline_cache()
	passes := [
		'pbr::atmosphere::transmittance_lut',
		'pbr::atmosphere::multiscattering_lut',
		'pbr::atmosphere::sky_view_lut',
		'pbr::atmosphere::aerial_view_lut',
	]
	mut ids := []render.CachedComputePipelineId{}
	for module in passes {
		ids << st.compute_pipeline(module)!
	}
	outputs := [luts.transmittance, luts.multiscattering, luts.sky_view, luts.aerial_view]
	dispatches := [
		[groups(s.transmittance_lut_size.x), groups(s.transmittance_lut_size.y), 1],
		[int(s.multiscattering_lut_size.x), int(s.multiscattering_lut_size.y), 1],
		[groups(s.sky_view_lut_size.x), groups(s.sky_view_lut_size.y), 1],
		[groups(s.aerial_view_lut_size.x), groups(s.aerial_view_lut_size.y), 1],
	]
	skip := os.getenv('ATMO_SKIP')
	st.dbg_frames++
	mut pass := render.ComputePass.begin('atmosphere_luts')
	for i, id in ids {
		if st.dbg_frames > 8 && skip.contains('tmsa'[i..i + 1]) {
			continue
		}
		pass.clear_bindings()
		pass.set_cached_pipeline(cache, id)
		pass.set_uniforms(atmosphere_params_block, params)
		pass.set_view(0, light_texture.view)
		pass.set_sampler(0, nearest.handle)
		pass.set_view(1, medium.density.view)
		pass.set_view(2, medium.scattering.view)
		pass.set_sampler(1, linear.handle)
		pass.set_sampler(2, linear.handle)
		// Each LUT reads the ones before it.
		if i > 0 {
			pass.set_view(4, luts.transmittance.texture.view)
		}
		if i > 1 {
			pass.set_view(5, luts.multiscattering.texture.view)
		}
		pass.set_view(atmosphere_output_view, outputs[i].storage(0))
		d := dispatches[i]
		pass.dispatch(d[0], d[1], d[2])
	}
	pass.end()
	if st.dbg_frames > 8 && skip.contains('e') {
		return
	}
	if size := st.env_sizes[key] {
		st.render_environment(key, size, params, light_texture, nearest, medium, luts,
			linear, mut ctx)!
	}
}

const atmosphere_raster_passes = [
	'pbr::atmosphere::transmittance_lut_raster',
	'pbr::atmosphere::multiscattering_lut_raster',
	'pbr::atmosphere::sky_view_lut_raster',
	'pbr::atmosphere::aerial_view_lut_raster',
]

fn (mut st AtmosphereState) raster_pipeline(module string) !render.CachedRenderPipelineId {
	if id := st.pipelines[module] {
		return id
	}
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
		return error('atmosphere: ${module}: ${cache.get_render_pipeline_error(id)}')
	}
	st.pipelines[module] = id
	return id
}

// run_luts_raster is `run_luts` without compute (D15: GLES3, WebGL2, macOS
// GL 4.1): the same four LUTs, with the compute programs' math
// (shaders/pbr/atmosphere/*_lut_functions.glsl), as fullscreen passes into
// RGBA16F targets, one fragment a texel; the aerial-view atlas is one 2D
// target, so its slices need no 3D attachments.
fn (mut st AtmosphereState) run_luts_raster(params []u8, light_texture render.Texture, nearest render.Sampler, medium MediumLuts, luts AtmosphereLuts, linear render.Sampler) ! {
	mut ids := []render.CachedRenderPipelineId{}
	for module in atmosphere_raster_passes {
		ids << st.raster_pipeline(module)!
	}
	cache := render.pipeline_cache()
	outputs := [luts.transmittance, luts.multiscattering, luts.sky_view, luts.aerial_view]
	for i, id in ids {
		mut pass := render.begin_color_pass(outputs[i].texture)!
		if !pass.set_cached_pipeline(cache, id) {
			pass.end()
			return error('atmosphere: ${atmosphere_raster_passes[i]} is not ready')
		}
		pass.set_uniforms(atmosphere_params_block, params)
		pass.set_view(0, light_texture.view)
		pass.set_sampler(0, nearest.handle)
		pass.set_view(1, medium.density.view)
		pass.set_view(2, medium.scattering.view)
		pass.set_sampler(1, linear.handle)
		pass.set_sampler(2, linear.handle)
		// Each LUT reads the ones before it.
		if i > 0 {
			pass.set_view(4, luts.transmittance.texture.view)
		}
		if i > 1 {
			pass.set_view(5, luts.multiscattering.texture.view)
		}
		pass.draw(0, 3, 1)
		pass.end()
	}
}

// render_environment is Bevy's `atmosphere_environment` node and the
// generated environment filter that follows it: the sky into every mip of
// the camera's cube, filtered and published as its environment map.
fn (mut st AtmosphereState) render_environment(key u64, size int, params []u8, light_texture render.Texture, nearest render.Sampler, medium MediumLuts, luts AtmosphereLuts, linear render.Sampler, mut ctx render.RenderContext) ! {
	mut mips := 1
	for (size >> mips) > 0 {
		mips++
	}
	raster := !atmosphere_uses_compute(ctx)
	if old := st.environments[key] {
		if old.size != size || old.raster != raster {
			environment_render.remove_atmosphere_environment_map(key)
			old.destroy()
			st.environments.delete(key)
		}
	}
	env := st.environments[key] or {
		e := create_atmosphere_environment(size, mips, raster)!
		st.environments[key] = e
		e
	}
	if raster {
		st.render_environment_raster(env, params, light_texture, nearest, medium, luts,
			linear)!
	} else {
		st.render_environment_compute(env, params, light_texture, nearest, medium, luts,
			linear)!
	}
	m := environment_render.filter_generated_environment_map(env.source_texture()!, size,
		mips, env.output, mut ctx)!
	environment_render.set_atmosphere_environment_map(key, m)
}

fn create_atmosphere_environment(size int, mips int, raster bool) !AtmosphereEnvironment {
	if raster {
		source := render.create_color_array('atmosphere_environment_source', size, size,
			6, mips, .rgba16_float)!
		output := environment_render.create_generated_environment_output(size, mips,
			true) or {
			source.destroy()
			return err
		}
		return AtmosphereEnvironment{
			size:         size
			mips:         mips
			raster:       true
			source_color: source
			output:       output
		}
	}
	source := render.create_layered_storage_texture(render.TextureDescriptor{
		label:      'atmosphere_environment_source'
		width:      size
		height:     size
		layers:     6
		mip_levels: mips
		format:     .rgba16_float
		dimension:  .d2_array
	})!
	output := environment_render.create_generated_environment_output(size, mips, false) or {
		source.destroy()
		return err
	}
	return AtmosphereEnvironment{
		size:   size
		mips:   mips
		source: source
		output: output
	}
}

// render_environment_compute is Bevy's `atmosphere_environment` node: the
// sky into every face and mip of the cube, a dispatch each.
fn (mut st AtmosphereState) render_environment_compute(env AtmosphereEnvironment, params []u8, light_texture render.Texture, nearest render.Sampler, medium MediumLuts, luts AtmosphereLuts, linear render.Sampler) ! {
	size := env.size
	mips := env.mips
	source := env.source or { return error('atmosphere: no environment storage cube') }
	id := st.compute_pipeline('pbr::atmosphere::environment')!
	cache := render.pipeline_cache()
	mut pass := render.ComputePass.begin('atmosphere_environment')
	for mip in 0 .. mips {
		mip_size := render.mip_extent(size, mip)
		for face in 0 .. 6 {
			pass.clear_bindings()
			pass.set_cached_pipeline(cache, id)
			pass.set_uniforms(atmosphere_params_block, params)
			face_params := [f32(face), f32(mip_size), 0, 0]!
			pass.set_uniforms(4, unsafe { (&u8(&face_params[0])).vbytes(16) })
			pass.set_view(0, light_texture.view)
			pass.set_sampler(0, nearest.handle)
			pass.set_view(1, medium.density.view)
			pass.set_view(2, medium.scattering.view)
			pass.set_sampler(1, linear.handle)
			pass.set_sampler(2, linear.handle)
			pass.set_view(4, luts.transmittance.texture.view)
			pass.set_view(5, luts.multiscattering.texture.view)
			pass.set_view(6, luts.sky_view.texture.view)
			pass.set_view(atmosphere_output_view, source.storage_slice(mip, face))
			pass.dispatch((mip_size + 7) / 8, (mip_size + 7) / 8, 1)
		}
	}
	pass.end()
}

// render_environment_raster is `render_environment_compute` without compute
// (D15): the same texels (shaders/pbr/atmosphere/environment_functions.glsl)
// as a fullscreen pass into each face layer of each mip of the cube.
fn (mut st AtmosphereState) render_environment_raster(env AtmosphereEnvironment, params []u8, light_texture render.Texture, nearest render.Sampler, medium MediumLuts, luts AtmosphereLuts, linear render.Sampler) ! {
	source := env.source_color or { return error('atmosphere: no environment colour cube') }
	id := st.raster_pipeline('pbr::atmosphere::environment_raster')!
	cache := render.pipeline_cache()
	for mip in 0 .. env.mips {
		mip_size := render.mip_extent(env.size, mip)
		for face in 0 .. 6 {
			mut pass := source.begin_layer(face, mip)!
			if !pass.set_cached_pipeline(cache, id) {
				pass.end()
				return error('atmosphere: the environment pass is not ready')
			}
			pass.set_uniforms(atmosphere_params_block, params)
			face_params := [f32(face), f32(mip_size), 0, 0]!
			pass.set_uniforms(4, unsafe { (&u8(&face_params[0])).vbytes(16) })
			pass.set_view(0, light_texture.view)
			pass.set_sampler(0, nearest.handle)
			pass.set_view(1, medium.density.view)
			pass.set_view(2, medium.scattering.view)
			pass.set_sampler(1, linear.handle)
			pass.set_sampler(2, linear.handle)
			pass.set_view(4, luts.transmittance.texture.view)
			pass.set_view(5, luts.multiscattering.texture.view)
			pass.set_view(6, luts.sky_view.texture.view)
			pass.draw(0, 3, 1)
			pass.end()
		}
	}
}

fn atmosphere_sky_pipeline(format render.ViewTargetFormat, multisampled bool) render.RenderPipelineDescriptor {
	mut defs := []shader.ShaderDefVal{}
	if multisampled {
		defs << shader.def_bool('MULTISAMPLED', true)
	}
	return render.RenderPipelineDescriptor{
		label:         'render_sky_pipeline'
		shader_module: 'pbr::atmosphere::render_sky'
		shader_defs:   defs
		multisample:   render.MultisampleState{
			count: format.sample_count
		}
		fragment:      render.FragmentState{
			targets: [
				render.ColorTargetState{
					format: format.color
					// Bevy's blend without dual-source blending: colour =
					// inscattering + mean transmittance × destination.
					blend:  render.BlendState{
						color: render.BlendComponent{
							src_factor: .one
							dst_factor: .src_alpha
						}
						alpha: render.BlendComponent{
							src_factor: .zero
							dst_factor: .one
						}
					}
				},
			]
		}
	}
}

// draw_atmosphere_sky is Bevy's `render_sky` node, after the main opaque
// phase: the main pass is interrupted to sample its depth.
fn draw_atmosphere_sky(view &render.ExtractedView, mut ctx render.RenderContext) {
	mut st := atmosphere_state() or { return }
	key := view.entity.to_bits()
	if !(st.ready[key] or { false }) {
		return
	}
	// Begin and end instead of a draw closure: this runs every frame, and
	// closures are a fixed pool on the web.
	depth, mut pass := ctx.begin_over_view_main_pass() or {
		st.warn_once('sky split', 'atmosphere: ${err.msg()}')
		return
	}
	st.draw_sky(key, view.format, depth, mut pass) or {
		st.warn_once('sky ${err.msg()}', 'atmosphere: sky: ${err.msg()}')
	}
	ctx.end_over_view_main_pass(mut pass)
}

fn (mut st AtmosphereState) draw_sky(key u64, format render.ViewTargetFormat, depth render.Texture, mut pass render.TrackedRenderPass) ! {
	multisampled := depth.descriptor.sample_count > 1
	pkey := '${format.color}|${format.sample_count}|${multisampled}'
	mut cache := render.pipeline_cache()
	id := st.pipelines[pkey] or {
		new_id := cache.queue_render_pipeline(atmosphere_sky_pipeline(format, multisampled))
		cache.block_on_render_pipeline(new_id)
		st.pipelines[pkey] = new_id
		new_id
	}
	if !pass.set_cached_pipeline(cache, id) {
		return error(cache.get_render_pipeline_error(id))
	}
	lighting := physical_lighting_state() or { return }
	lv := lighting.views[key] or { return }
	light_texture := lv.texture or { return }
	nearest := lighting.sampler or { return }
	luts := st.luts[key] or { return }
	medium := st.medium[st.media_key[key] or { '' }] or { return }
	linear := st.linear_sampler()!
	pass.set_uniforms(atmosphere_params_block, st.params[key] or { return })
	pass.set_view(0, light_texture.view)
	pass.set_sampler(0, nearest.handle)
	pass.set_view(1, medium.density.view)
	pass.set_view(2, medium.scattering.view)
	pass.set_sampler(1, linear.handle)
	pass.set_sampler(2, linear.handle)
	pass.set_view(4, luts.transmittance.texture.view)
	pass.set_view(5, luts.multiscattering.texture.view)
	pass.set_view(6, luts.sky_view.texture.view)
	pass.set_view(7, luts.aerial_view.texture.view)
	pass.set_view(atmosphere_sky_depth_view, depth.view)
	pass.draw(0, 3, 1)
}
