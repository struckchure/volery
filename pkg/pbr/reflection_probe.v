module pbr

import math as stdmath
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.environment_render
import volery.pkg.light
import volery.pkg.math
import volery.pkg.render
import volery.pkg.transform
import log

// Reflection probes (Bevy's `bevy_pbr::light_probe` reflection probes,
// Bevy 0.20.1): a `light.LightProbe` with an `environment.EnvironmentMapLight`
// lights the fragments inside its box with its environment map, blended
// with overlapping probes by their falloff weights; the view's environment
// map fills in where the weights sum to less than 1 (`compute_radiances`).
// Reflections are parallax-corrected to the probe's box unless its
// `light.ParallaxCorrection` says otherwise.
//
// Volery differences (D16): Bevy binds every probe's cubemaps in binding
// arrays; Volery copies the view's environment map and its probes' maps
// into one 2D-array texture per view (twelve layers each: the view's
// first, then the probes'), resampled to the largest face size and mip
// count, rebuilt only when the maps change, and bound in place of the
// view's environment map (view 2, sampler 2): no extra image unit, so
// probes work on GL 4.1 too. The probes are not clustered: as Bevy's
// path for platforms without storage buffers, the shader tests the view's
// probes (at most 8, Bevy's `MAX_VIEW_LIGHT_PROBES`, the nearest to the
// camera) against each fragment. Their records are the last row of the
// view's light texture; their count is block 6's `environment_map_info.w`.

// max_view_reflection_probes is Bevy's `MAX_VIEW_LIGHT_PROBES`.
pub const max_view_reflection_probes = 8

// reflection_probe_texels is a probe record's size in the light texture.
pub const reflection_probe_texels = 8

// ReflectionProbeRecord is one reflection probe of a view.
pub struct ReflectionProbeRecord {
pub:
	light_from_world math.Mat4
	falloff          math.Vec3
	intensity        f32
	// parallax holds the correction box's half extents in light-probe
	// space; none for reflections at infinity.
	parallax ?math.Vec3
	map_key  string
	distance f32
}

// snapshot_reflection_probes returns the view's reflection probes: visible
// probes with an environment map, nearest to the camera first, at most
// `max_view_reflection_probes` (Bevy's `gather_light_probes`).
fn snapshot_reflection_probes(world &ecs.World, ids PhysicalLightingIds, view_layers camera.RenderLayers, camera_position math.Vec3) []ReflectionProbeRecord {
	mut out := []ReflectionProbeRecord{}
	for entity in world.entities_with_id(ids.light_probe) {
		// A probe's map: an EnvironmentMapLight, or one generated from a
		// GeneratedEnvironmentMapLight (T11u).
		mut map_key := ''
		mut intensity := f32(0)
		if env_ptr := world.get_by_id(entity, ids.environment_light) {
			env := unsafe { &environment.EnvironmentMapLight(env_ptr) }
			map_key = render.asset_key(env.environment_map.id)
			intensity = env.intensity
		} else if gen_ptr := world.get_by_id(entity, ids.generated_light) {
			generated := unsafe { &environment.GeneratedEnvironmentMapLight(gen_ptr) }
			map_key = environment_render.request_generated_environment_map(world, generated.environment_map) or {
				continue
			}
			intensity = generated.intensity
		} else {
			continue
		}
		if value := world.get_by_id(entity, ids.inherited) {
			if !unsafe { &camera.InheritedVisibility(value) }.get() {
				continue
			}
		}
		if value := world.get_by_id(entity, ids.visibility) {
			if unsafe { *&camera.Visibility(value) } == .hidden {
				continue
			}
		}
		mut layers := camera.RenderLayers{}
		if value := world.get_by_id(entity, ids.layers) {
			layers = unsafe { *&camera.RenderLayers(value) }
		}
		if !view_layers.intersects(&layers) {
			continue
		}
		probe := unsafe { *&light.LightProbe(world.get_by_id(entity, ids.light_probe) or { continue }) }
		mut gt := transform.GlobalTransform{}
		if value := world.get_by_id(entity, ids.global_transform) {
			gt = unsafe { *&transform.GlobalTransform(value) }
		}
		if stdmath.abs(gt.affine.matrix3.determinant()) < 1e-12 {
			continue
		}
		mut parallax := light.ParallaxCorrection{}
		if value := world.get_by_id(entity, ids.parallax) {
			parallax = unsafe { *&light.ParallaxCorrection(value) }
		}
		out << ReflectionProbeRecord{
			light_from_world: math.mat4_from_affine3a(gt.affine.inverse())
			falloff:          probe.falloff
			intensity:        intensity
			parallax:         parallax.half_extents()
			map_key:          map_key
			distance:         gt.affine.translation.to_vec3().distance(camera_position)
		}
	}
	out.sort(a.distance < b.distance)
	if out.len > max_view_reflection_probes {
		out = out[..max_view_reflection_probes].clone()
	}
	return out
}

// pack_reflection_probes writes the probes' records, eight texels each:
// light_from_world's three rows; falloff and intensity; parallax half
// extents and 1 when corrected; the first layer of the probe's maps in the
// view's array.
fn pack_reflection_probes(probes []ReflectionProbeRecord) ![]f32 {
	if probes.len > max_view_reflection_probes {
		return error('pbr: more than ${max_view_reflection_probes} reflection probes in a view')
	}
	mut row := []f32{len: 4096}
	for i, p in probes {
		if !p.falloff.is_finite() || !math.Vec2{p.intensity, 0}.is_finite() || p.intensity < 0 {
			return error('pbr: invalid reflection probe')
		}
		o := i * reflection_probe_texels * 4
		m := p.light_from_world
		cols := [m.x_axis.to_array(), m.y_axis.to_array(), m.z_axis.to_array(), m.w_axis.to_array()]
		for r in 0 .. 3 {
			for c in 0 .. 4 {
				row[o + r * 4 + c] = cols[c][r]
			}
		}
		row[o + 12], row[o + 13], row[o + 14], row[o + 15] = p.falloff.x, p.falloff.y, p.falloff.z, p.intensity
		if b := p.parallax {
			row[o + 16], row[o + 17], row[o + 18], row[o + 19] = b.x, b.y, b.z, 1
		}
		row[o + 20] = f32(12 * (i + 1))
	}
	return row
}

// ReflectionProbeArray is a view's environment and probe maps in one array.
struct ReflectionProbeArray {
	array     render.ColorArray
	signature string
	mips      int
}

// reflection_probe_pipeline is the copy pipeline into an rgba16 float array.
fn reflection_probe_copy_pipeline() render.RenderPipelineDescriptor {
	return render.RenderPipelineDescriptor{
		label:         'light_probe_copy'
		shader_module: 'pbr::light_probe::copy'
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{
				format: .rgba16_float
			}]
		}
	}
}

// prepare_reflection_probe_array builds or keeps the view's probe array
// before its main pass: the view's environment map (or black) at layers
// 0-11, then each probe's maps, copied at the largest size and mip count.
// A probe whose map is not uploaded yet keeps the view without probes this
// frame.
fn (mut st PhysicalLightingState) prepare_reflection_probe_array(view &render.ExtractedView, mut ctx render.RenderContext) ! {
	key := view.entity.to_bits()
	data := st.cpu_snapshots[key] or {
		st.drop_probe_array(key)
		return
	}
	if data.probes.len == 0 {
		st.drop_probe_array(key)
		return
	}
	view_map, _ := environment_render.view_environment_light(render.ViewKey(key)) or {
		st.probe_ready.delete(key)
		return
	}
	store := render.render_assets[environment_render.GpuEnvironmentMap]()
	mut sources := [view_map]
	mut signature := '${view_map.texture.image.id}'
	for p in data.probes {
		gpu := if p.map_key.starts_with(environment_render.generated_key_prefix) {
			environment_render.generated_environment_map(p.map_key) or {
				st.probe_ready.delete(key)
				return
			}
		} else {
			store.get_by_key(p.map_key) or {
				st.probe_ready.delete(key)
				return
			}
		}
		sources << gpu
		signature += ',${gpu.texture.image.id}'
	}
	if existing := st.probe_arrays[key] {
		if existing.signature == signature {
			st.probe_ready[key] = true
			return
		}
	}
	mut size, mut mips := 1, 1
	for s in sources {
		size = int(stdmath.max(size, s.texture.descriptor.width))
		mips = int(stdmath.max(mips, s.mips))
	}
	mips = int(stdmath.min(mips, int(stdmath.log2(f64(size))) + 1))
	array := render.create_color_array('reflection_probe_array', size, size, 12 * sources.len,
		mips, .rgba16_float)!
	mut cache := render.pipeline_cache()
	pipeline := cache.queue_render_pipeline(reflection_probe_copy_pipeline())
	// Outside the camera passes: create it now (Bevy's `block_on_render_pipeline`).
	cache.block_on_render_pipeline(pipeline)
	if st.probe_sampler == none {
		st.probe_sampler = render.create_sampler(render.SamplerDescriptor{})!
	}
	sampler := st.probe_sampler or { return }
	for si, s in sources {
		for mip in 0 .. mips {
			// Specular mips are roughness levels: map by relative level.
			src_mip := if s.mips <= 1 || mips <= 1 {
				0
			} else {
				int(stdmath.round(f64(mip) * f64(s.mips - 1) / f64(mips - 1)))
			}
			extent := render.mip_extent(size, mip)
			for layer in 0 .. 12 {
				mut pass := array.begin_layer(si * 12 + layer, mip)!
				if !pass.set_cached_pipeline(render.pipeline_cache(), pipeline) {
					pass.end()
					array.destroy()
					st.probe_ready.delete(key)
					return // the copy pipeline compiles; try next frame
				}
				pass.set_view(0, s.texture.view)
				pass.set_sampler(0, sampler.handle)
				params := [f32(layer), f32(src_mip), f32(extent), f32(extent)]!
				pass.set_uniforms(3, unsafe { (&u8(&params[0])).vbytes(16) })
				pass.draw(0, 3, 1)
				pass.end()
			}
		}
	}
	st.drop_probe_array(key)
	st.probe_arrays[key] = ReflectionProbeArray{
		array:     array
		signature: signature
		mips:      mips
	}
	st.probe_ready[key] = true
}

fn (mut st PhysicalLightingState) drop_probe_array(key u64) {
	st.probe_ready.delete(key)
	if old := st.probe_arrays[key] {
		old.array.destroy()
		st.probe_arrays.delete(key)
	}
}

// bind_reflection_probes binds the view's probe array at view 2 in place
// of its environment map and patches block 6's environment fields: the
// probe count (`environment_map_info.w`) and the array's last mip
// (`environment_map_info.y`).
fn bind_reflection_probes(key render.ViewKey, mut block []u8, mut pass render.TrackedRenderPass) {
	st := physical_lighting_state() or { return }
	data := st.cpu_snapshots[u64(key)] or { return }
	// Irradiance volumes (T11t) count in sixteens.
	mut count := f32(16 * packed_irradiance_volumes(&data))
	if st.probe_ready[u64(key)] {
		if probes := st.probe_arrays[u64(key)] {
			pass.set_view(environment_render.environment_view_slot, probes.array.texture.view)
			count += f32(data.probes.len)
			last_mip := f32(probes.mips - 1)
			unsafe { vmemcpy(&block[environment_render.environment_uniform_offset + 20], &last_mip, 4) }
		}
	}
	if count > 0 {
		unsafe { vmemcpy(&block[environment_render.environment_uniform_offset + 28], &count, 4) }
	}
}

// reflection_probe_weight_check is light.light_probe_weight at a world
// point, for tests: the point in the probe's space, then Bevy's ramp.
fn reflection_probe_weight_at(p ReflectionProbeRecord, world_point math.Vec3) f32 {
	return light.light_probe_weight(p.light_from_world.transform_point3(world_point), p.falloff)
}

// log_probe_error reports a failed probe array build once per view.
fn (mut st PhysicalLightingState) log_probe_error(key u64, err IError) {
	if !st.probe_warned[key] {
		st.probe_warned[key] = true
		log.error('pbr: reflection probes of view ${key}: ${err.msg()}')
	}
}
