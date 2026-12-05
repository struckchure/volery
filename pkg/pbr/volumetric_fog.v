@[has_globals]
module pbr

// Volumetric fog and volumetric lighting (light shafts, god rays): Bevy's
// `bevy_pbr::volumetric_fog` (T11w). A postprocessing pass after the main
// pass draws each `light.FogVolume`'s hull, its unit cube or, when the
// camera is inside it, a near-plane quad, and raymarches the fog in
// `pbr::volumetric_fog::volumetric_fog`, sampling the shadow maps of the
// `light.VolumetricLight`s for in-scattering and blending the result onto
// the view's colour (Bevy's blend: colour One / OneMinusSrcAlpha, alpha
// kept).
//
// Volery differences: the pass is the `volumetric_fog` stage of the camera
// driver's post-processing (Bevy schedules it `.after(MainPass)
// .before(EarlyPostProcess)`), drawn onto the resolved scene colour; the
// hulls are two small vertex buffers rather than meshes in `Assets<Mesh>`;
// lights are read from the view's light table (see the shader). Raster
// only, so it stays on on GL 4.1 (spec §3.2), except with MSAA there, where
// the multisampled depth cannot be bound (one warning).
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.transform
import log

const volumetric_fog_module = 'pbr::volumetric_fog::volumetric_fog'
const volumetric_fog_vertex_block = 2
const volumetric_fog_block = 3
const volumetric_fog_depth_view = 3
const volumetric_fog_density_view = 20
const volumetric_fog_density_sampler = 6

// Bevy's `UVW_FROM_LOCAL`: the unit cube's local space (±0.5) to its
// texture's UVW space (0..1).
const uvw_from_local = math.mat4_from_translation(math.Vec3{0.5, 0.5, 0.5})

// FogVolumeRecord is a fog volume extracted for this frame.
struct FogVolumeRecord {
	volume           light.FogVolume
	world_from_local math.Mat4
}

// VolumetricFogUniform is one fog volume's draw seen from one view (Bevy's
// `VolumetricFogUniform`): the hull's transform for the vertex stage, the
// settings block for the fragment stage, and whether the camera is inside
// the volume (the hull is then the near-plane quad).
pub struct VolumetricFogUniform {
pub:
	clip_from_local math.Mat4
	interior        bool
	// fragment is the 256-byte block 3 of the shader.
	fragment []u8
}

@[heap]
struct VolumetricFogState {
	context   voidptr
	fog_id    ecs.ComponentId
	volume_id ecs.ComponentId
	light_id  ecs.ComponentId
	gt_id     ecs.ComponentId
mut:
	requests  map[u64]light.VolumetricFog
	volumes   []FogVolumeRecord
	pipelines map[string]render.CachedRenderPipelineId
	cube      ?render.GpuBuffer
	plane     ?render.GpuBuffer
	warned    map[string]bool
}

__global volumetric_fog_state_ptr = unsafe { nil }

// VolumetricFogPlugin draws volumetric fog for cameras with
// `light.VolumetricFog` (Bevy's `VolumetricFogPlugin`; added by `PbrPlugin`).
pub struct VolumetricFogPlugin {}

// build registers the extraction, the view depth request and the
// `volumetric_fog` stage hook.
pub fn (p VolumetricFogPlugin) build(mut a app.App) {
	mut world := a.world_mut()
	st := &VolumetricFogState{
		context:   voidptr(render.context())
		fog_id:    world.register_component[light.VolumetricFog]()
		volume_id: world.register_component[light.FogVolume]()
		light_id:  world.register_component[light.VolumetricLight]()
		gt_id:     world.register_component[transform.GlobalTransform]()
	}
	ptr := voidptr(st)
	volumetric_fog_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &VolumetricFogState(ptr) }
		state.destroy()
	})
	// Bevy's `prepare_view_depth_textures_for_volumetric_fog`.
	ctx.add_view_depth_texture_query(fn [ptr] (view &render.ExtractedView) bool {
		state := unsafe { &VolumetricFogState(ptr) }
		return view.entity.to_bits() in state.requests
	})
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, target &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		if stage != .volumetric_fog {
			return source
		}
		mut state := unsafe { &VolumetricFogState(ptr) }
		return state.draw(view, target, source, mut ctx)
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractVolumetricFog{ state: ptr }))
}

fn (mut st VolumetricFogState) destroy() {
	if b := st.cube {
		b.destroy()
	}
	if b := st.plane {
		b.destroy()
	}
	st.cube = none
	st.plane = none
	st.pipelines.clear()
}

struct ExtractVolumetricFog {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

// run is Bevy's `extract_volumetric_fog`: the 3D cameras' `VolumetricFog`
// and every `FogVolume` with its transform, none of them when no light is
// volumetric.
fn (mut s ExtractVolumetricFog) run() ! {
	mut st := unsafe { &VolumetricFogState(s.state) }
	main := s.extract.get().main_world()
	st.requests.clear()
	st.volumes.clear()
	if main.entities_with_id(st.light_id).len == 0 {
		return
	}
	ctx := render.context()
	for view in ctx.views {
		if view.core != .core_3d {
			continue
		}
		ptr := main.get_by_id(view.entity, st.fog_id) or { continue }
		st.requests[view.entity.to_bits()] = unsafe { *&light.VolumetricFog(ptr) }
	}
	if st.requests.len == 0 {
		return
	}
	for entity in main.entities_with_id(st.volume_id) {
		vp := main.get_by_id(entity, st.volume_id) or { continue }
		mut gt := transform.GlobalTransform{}
		if value := main.get_by_id(entity, st.gt_id) {
			gt = unsafe { *&transform.GlobalTransform(value) }
		}
		st.volumes << FogVolumeRecord{
			volume:           unsafe { *&light.FogVolume(vp) }
			world_from_local: math.mat4_from_affine3a(gt.affine)
		}
	}
}

// fog_volume_far_planes are the volume's six face planes in view space,
// normals pointing inwards (Bevy's `get_far_planes`).
fn fog_volume_far_planes(view_from_local math.Mat4) [6]math.Vec4 {
	mut planes := [6]math.Vec4{}
	normals := [math.Vec3{1, 0, 0}, math.Vec3{-1, 0, 0}, math.Vec3{0, 1, 0}, math.Vec3{0, -1, 0},
		math.Vec3{0, 0, 1}, math.Vec3{0, 0, -1}]
	for i, n in normals {
		view_normal := view_from_local.transform_vector3(n).normalize_or_zero()
		view_position := view_from_local.transform_point3(n.mul_scalar(-0.5))
		planes[i] = math.Vec4{view_normal.x, view_normal.y, view_normal.z, -view_normal.dot(view_position)}
	}
	return planes
}

// fog_volume_reaches_near_plane reports whether any corner of the volume is
// on or in front of the near plane (Bevy's function of the same name;
// reverse-Z, so the near plane is z = w).
fn fog_volume_reaches_near_plane(view_from_local math.Mat4, clip_from_view math.Mat4) bool {
	clip_from_local := clip_from_view * view_from_local
	for i in 0 .. 8 {
		corner := math.Vec4{f32(i & 1) - 0.5, f32((i >> 1) & 1) - 0.5, f32((i >> 2) & 1) - 0.5, 1}
		clip := clip_from_local.mul_vec4(corner)
		if clip.z >= clip.w {
			return true
		}
	}
	return false
}

// fog_volume_clip_from_local is the hull's transform (Bevy's
// `calculate_fog_volume_clip_from_local_transforms`): the cube's, or for
// an interior volume the plane mesh (±1 in x and y) stretched over the
// screen at the near plane, where the raymarch then starts.
fn fog_volume_clip_from_local(interior bool, clip_from_view math.Mat4, view_from_local math.Mat4) math.Mat4 {
	if !interior {
		return clip_from_view * view_from_local
	}
	z_near := clip_from_view.w_axis.z
	return math.mat4_from_cols(math.Vec4{z_near, 0, 0, 0}, math.Vec4{0, z_near, 0, 0},
		math.Vec4{0, 0, 0, 0}, math.Vec4{0, 0, z_near, z_near})
}

// volumetric_fog_uniform computes a fog volume's draw seen from a view
// (Bevy's `prepare_volumetric_fog_uniforms`).
pub fn volumetric_fog_uniform(clip_from_view math.Mat4, world_from_view math.Mat4, fog light.VolumetricFog, volume light.FogVolume, world_from_local math.Mat4) VolumetricFogUniform {
	local_from_world := world_from_local.inverse()
	local_from_view := local_from_world * world_from_view
	view_from_local := local_from_view.inverse()
	interior := fog_volume_reaches_near_plane(view_from_local, clip_from_view)
	bounding_radius := view_from_local.transform_vector3(math.Vec3{0.5, 0.5, 0.5}).length()
	uvw_from_world := uvw_from_local * local_from_world
	fog_color := volume.fog_color.to_linear()
	tint := volume.light_tint.to_linear()
	ambient := fog.ambient_color.to_linear()
	mut values := []f32{cap: 64}
	values << uvw_from_world.to_cols_array()[..]
	for plane in fog_volume_far_planes(view_from_local) {
		values << [plane.x, plane.y, plane.z, plane.w]
	}
	offset := volume.density_texture_offset
	values << [fog_color.red, fog_color.green, fog_color.blue, fog.ambient_intensity]
	values << [tint.red, tint.green, tint.blue, f32(fog.step_count)]
	values << [ambient.red, ambient.green, ambient.blue, bounding_radius]
	values << [volume.absorption, volume.scattering, volume.density_factor,
		volume.scattering_asymmetry]
	values << [offset.x, offset.y, offset.z, volume.light_intensity]
	values << [fog.jitter, f32(0), 0, 0]
	return VolumetricFogUniform{
		clip_from_local: fog_volume_clip_from_local(interior, clip_from_view, view_from_local)
		interior:        interior
		fragment:        mesh.float32(values).data
	}
}

// fog_cube_positions is Bevy's `Cuboid::new(1.0, 1.0, 1.0)` hull, as
// counter-clockwise outward triangles.
fn fog_cube_positions() []f32 {
	mut out := []f32{cap: 108}
	// Each face: its normal axis, sign, and two tangent axes ordered so
	// that tangent_a × tangent_b is the outward normal.
	faces := [[0, 1, 1, 2], [0, -1, 2, 1], [1, 1, 2, 0], [1, -1, 0, 2], [2, 1, 0, 1], [2, -1, 1,
		0]]
	for f in faces {
		axis, sign, ta, tb := f[0], f32(f[1]), f[2], f[3]
		corners := [[f32(-0.5), -0.5], [f32(0.5), -0.5], [f32(0.5), 0.5], [f32(-0.5), -0.5],
			[f32(0.5), 0.5], [f32(-0.5), 0.5]]
		for c in corners {
			mut p := [f32(0), 0, 0]
			p[axis] = 0.5 * sign
			p[ta] = c[0]
			p[tb] = c[1]
			out << p
		}
	}
	return out
}

// fog_plane_positions is Bevy's `Plane3d::new(Vec3::Z, Vec2::ONE)` hull:
// ±1 in x and y, facing +z.
fn fog_plane_positions() []f32 {
	return [f32(-1), -1, 0, 1, -1, 0, 1, 1, 0, -1, -1, 0, 1, 1, 0, -1, 1, 0]
}

// volumetric_fog_defs are the pipeline's shader defs.
fn volumetric_fog_defs(multisampled bool, density_texture bool, pcss bool) []shader.ShaderDefVal {
	mut defs := []shader.ShaderDefVal{}
	if multisampled {
		defs << shader.def_bool('MULTISAMPLED', true)
	}
	if density_texture {
		defs << shader.def_bool('DENSITY_TEXTURE', true)
	}
	if pcss {
		defs << shader.def_bool('PCSS_SAMPLERS_AVAILABLE', true)
	}
	return defs
}

// volumetric_fog_pipeline is Bevy's `VolumetricFogPipeline::specialize`:
// back faces culled, no depth, premultiplied colour over the target with
// its alpha kept.
fn volumetric_fog_pipeline(format render.TextureFormat, defs []shader.ShaderDefVal) render.RenderPipelineDescriptor {
	return render.RenderPipelineDescriptor{
		label:         'volumetric lighting pipeline'
		shader_module: volumetric_fog_module
		shader_defs:   defs
		vertex:        render.VertexState{
			buffers: [
				mesh.VertexBufferLayout{
					array_stride: 12
					attributes:   [
						mesh.VertexAttribute{
							format:          .float32x3
							offset:          0
							shader_location: 0
						},
					]
				},
			]
		}
		primitive:     render.PrimitiveState{
			cull_mode: .back
		}
		fragment:      render.FragmentState{
			targets: [
				render.ColorTargetState{
					format: format
					blend:  render.BlendState{
						color: render.BlendComponent{
							src_factor: .one
							dst_factor: .one_minus_src_alpha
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

fn (mut st VolumetricFogState) warn_once(key string, msg string) {
	if st.warned[key] or { false } {
		return
	}
	st.warned[key] = true
	log.warn(msg)
}

fn (mut st VolumetricFogState) hull(interior bool) !render.GpuBuffer {
	if interior {
		if b := st.plane {
			return b
		}
		b := render.create_buffer_with_data(.vertex, mesh.float32(fog_plane_positions()).data,
			'volumetric_fog_plane')!
		st.plane = b
		return b
	}
	if b := st.cube {
		return b
	}
	b := render.create_buffer_with_data(.vertex, mesh.float32(fog_cube_positions()).data,
		'volumetric_fog_cube')!
	st.cube = b
	return b
}

fn (mut st VolumetricFogState) pipeline(format render.TextureFormat, defs []shader.ShaderDefVal) !render.CachedRenderPipelineId {
	key := '${format}|${shader.defs_string(defs)}'
	if id := st.pipelines[key] {
		return id
	}
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(volumetric_fog_pipeline(format, defs))
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('pbr: volumetric fog pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	st.pipelines[key] = id
	return id
}

// draw is Bevy's `volumetric_fog` node: each fog volume drawn onto the
// view's colour. The resolved colour is not a render attachment, so the
// fog blends onto a copy of it, which the stage returns.
fn (mut st VolumetricFogState) draw(view &render.ExtractedView, target &render.ViewTargetInfo, source render.Texture, mut ctx render.RenderContext) !render.Texture {
	key := view.entity.to_bits()
	fog := st.requests[key] or { return source }
	if st.volumes.len == 0 {
		return source
	}
	depth := target.depth or {
		// Multisampled depth without `msaa_texture_bindings` (macOS GL 4.1).
		st.warn_once('msaa', 'volumetric fog: camera ${view.entity} has MSAA on a device that cannot bind multisampled depth; the fog is off (use Msaa.off)')
		return source
	}
	ms := mesh_material_state()
	vd := ms.views[key] or { return source }
	lighting := physical_lighting_state() or { return source }
	nearest := lighting.sampler or { return source }
	multisampled := depth.descriptor.sample_count > 1
	pcss := pcss_view_key(key) != mesh_key_none
	d := source.descriptor
	output := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'volumetric_fog'
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{
			render_attachment: true
			texture_binding:   true
		}
	})!
	ctx.copy_texture(source, output)!
	mut pass := render.begin_color_pass_loaded(output)!
	defer {
		pass.end()
	}
	vp := view.viewport
	pass.set_viewport(vp[0], vp[1], vp[2], vp[3])
	pass.set_scissor_rect(vp[0], vp[1], vp[2], vp[3])
	cache := render.pipeline_cache()
	for record in st.volumes {
		// A density texture not loaded yet draws the textureless pipeline,
		// as Bevy does.
		mut density := ?render.GpuImage(none)
		if handle := record.volume.density_texture {
			density = render.render_assets[render.GpuImage]().get_by_key(render.asset_key(handle.id))
		}
		mut has_density := false
		if _ := density {
			has_density = true
		}
		defs := volumetric_fog_defs(multisampled, has_density, pcss)
		id := st.pipeline(source.descriptor.format, defs)!
		u := volumetric_fog_uniform(view.clip_from_view, view.world_from_view, fog, record.volume,
			record.world_from_local)
		hull := st.hull(u.interior)!
		if !pass.set_cached_pipeline(cache, id) {
			continue
		}
		if bind_physical_lighting(render.ViewKey(key), &PreparedMaterial{}, mut pass) != .success
			|| bind_shadows(render.ViewKey(key), mut pass) != .success
			|| bind_view_fragment_block(render.ViewKey(key), mut pass) != .success {
			return output
		}
		pass.set_uniforms(7, vd.uniform.bytes())
		pass.set_uniforms(shader.ub_globals, render.context().globals.bytes())
		pass.set_uniforms(volumetric_fog_vertex_block, mesh.float32(u.clip_from_local.to_cols_array()[..]).data)
		pass.set_uniforms(volumetric_fog_block, u.fragment)
		pass.set_view(volumetric_fog_depth_view, depth.view)
		pass.set_sampler(0, nearest.handle)
		if image := density {
			pass.set_view(volumetric_fog_density_view, image.texture.view)
			pass.set_sampler(volumetric_fog_density_sampler, image.sampler.handle)
		}
		pass.set_vertex_buffer(0, hull.handle, 0)
		pass.draw(0, if u.interior { 6 } else { 36 }, 1)
	}
	return output
}
