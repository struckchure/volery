module pbr

import math as stdmath
import volery.shaders.gen
import volery.pkg.light
import volery.pkg.math
import volery.pkg.math.proj
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.transform

// The atmosphere (T11x): Bevy's settings and planet defaults.
fn test_atmosphere_defaults() {
	s := AtmosphereSettings{}
	assert s.transmittance_lut_size == math.UVec2{256, 128}
	assert s.multiscattering_lut_size == math.UVec2{32, 32}
	assert s.sky_view_lut_size == math.UVec2{400, 200}
	assert s.aerial_view_lut_size == math.UVec3{32, 32, 32}
	assert s.transmittance_lut_samples == 40 && s.multiscattering_lut_dirs == 64
	assert s.multiscattering_lut_samples == 20 && s.sky_view_lut_samples == 16
	assert s.aerial_view_lut_samples == 10 && s.aerial_view_lut_max_distance == 3.2e4
	assert s.sky_max_samples == 16 && s.rendering_method == .lookup_texture
	assert s.required().len == 1
	earth := light.Atmosphere.earth(light.Atmosphere{}.medium)
	assert earth.inner_radius == 6_360_000 && earth.outer_radius == 6_460_000
	assert light.sun_disk_earth.angular_size == f32(0.00930842)
	m := light.ScatteringMedium.default_earth()
	assert m.terms.len == 3 && m.falloff_resolution == 256 && m.phase_resolution == 256
}

// Bevy's `Falloff::sample` and `PhaseFunction::sample`.
fn test_falloff_and_phase_functions() {
	assert light.Falloff(light.FalloffLinear{}).sample(0.25) == 0.25
	e := light.Falloff(light.FalloffExponential{ scale: 0.5 })
	assert stdmath.abs(e.sample(1) - 1) < 1e-6 && stdmath.abs(e.sample(0)) < 1e-6
	t := light.Falloff(light.FalloffTent{ center: 0.75, width: 0.3 })
	assert t.sample(0.75) == 1 && t.sample(0.5) == 0
	assert stdmath.abs(t.sample(0.825) - 0.5) < 1e-5
	c := light.Falloff(light.FalloffCurve{
		curve: fn (p f32) f32 {
			return p * p
		}
	})
	assert c.sample(0.5) == 0.25
	iso := light.PhaseFunction(light.PhaseIsotropic{}).sample(0.3)
	assert stdmath.abs(iso.red - 0.25 / stdmath.pi) < 1e-6
	ray := light.PhaseFunction(light.PhaseRayleigh{}).sample(1)
	assert stdmath.abs(ray.green - 2 * 0.1875 / stdmath.pi) < 1e-6
	// Mie with g = 0.8 peaks forward.
	mie := light.PhaseFunction(light.PhaseMie{})
	assert mie.sample(1).red > 10 * mie.sample(-1).red
}

// The medium bakes into Bevy's two LUTs: absorption then scattering rows,
// and phase-weighted scattering.
fn test_bake_scattering_medium() {
	m := light.ScatteringMedium.new(4, 2, [
		light.ScatteringTerm{
			absorption: math.Vec3{1, 2, 3}
			scattering: math.Vec3{4, 5, 6}
			falloff:    light.FalloffLinear{}
			phase:      light.PhaseIsotropic{}
		},
	])
	density, scattering := bake_scattering_medium(m)
	assert density.len == 4 * 2 * 4 && scattering.len == 4 * 2 * 4
	// Texel 1: falloff 0.375.
	assert stdmath.abs(density[4] - 0.375) < 1e-6 && stdmath.abs(density[6] - 1.125) < 1e-6
	assert stdmath.abs(density[(4 + 1) * 4 + 1] - 5 * 0.375) < 1e-5
	iso := f32(0.25 / stdmath.pi)
	assert stdmath.abs(scattering[0] - 4 * iso * 0.125) < 1e-6
	scaled := light.ScatteringMedium.default_earth().with_density_multiplier(2)
	assert scaled.terms[0].scattering.x == f32(5.802e-6 * 2)
}

// An untransformed atmosphere's ground is at y = 0 (Bevy's on_add hook).
fn test_world_to_atmosphere() {
	w := atmosphere_world_to_atmosphere(transform.GlobalTransform{}, 1000)
	p := w.transform_point3(math.Vec3{0, 0, 0})
	assert stdmath.abs(p.y - 1000) < 1e-3 && stdmath.abs(p.x) < 1e-6
	moved := atmosphere_world_to_atmosphere(transform.GlobalTransform{
		affine: math.affine3a_from_translation(math.Vec3{0, -50, 0})
	}, 1000)
	assert stdmath.abs(moved.transform_point3(math.Vec3{}).y - 50) < 1e-3
}

// Bevy's atmosphere space: local up as y, orthonormal, the transpose its
// inverse.
fn test_atmosphere_transforms() {
	w2a := atmosphere_world_to_atmosphere(transform.GlobalTransform{}, 6_360_000)
	world_from_view := math.mat4_from_translation(math.Vec3{3, 10, -4})
	wfa, afw := atmosphere_transforms(w2a, world_from_view)
	up := wfa.transform_vector3(math.Vec3{0, 1, 0})
	assert stdmath.abs(up.y - 1) < 1e-4
	back := afw.transform_vector3(wfa.transform_vector3(math.Vec3{0.3, 0.5, 0.8}))
	assert stdmath.abs(back.x - 0.3) < 1e-5 && stdmath.abs(back.z - 0.8) < 1e-5
	view := render.ExtractedView{
		world_from_view: world_from_view
		clip_from_view:  proj.perspective_infinite_reverse(f32(stdmath.pi / 4), 1, 0.1)
	}
	params := atmosphere_params(AtmosphereRecord{
		inner_radius:        6_360_000
		outer_radius:        6_460_000
		world_to_atmosphere: w2a
		settings:            AtmosphereSettings{}
	}, &view, 3)
	assert params.len == 432
	unsafe {
		f := &f32(&params[0])
		assert f[80] == 3 && f[81] == 10 && f[87] == 6_360_000 && f[88] == 6_460_000
		assert f[89] == 3 && f[92] == 256 && f[93] == 128 && f[100] == 32
	}
}

// Directional lights carry their sun disk; the planet's record is in the
// light table's last row from texel 1016.
fn test_atmosphere_light_table() ! {
	w2a := atmosphere_world_to_atmosphere(transform.GlobalTransform{}, 1000)
	packed := pack_physical_lighting(PhysicalLighting{
		lights:     [
			PhysicalLight{
				radiance:  math.Vec3{1, 1, 1}
				direction: math.Vec3{0, 1, 0}
				sun_disk:  light.sun_disk_mars
			},
		]
		atmosphere: AtmosphereRecord{
			inner_radius:        1000
			outer_radius:        1100
			world_to_atmosphere: w2a
		}
	})!
	assert packed.texture.height == 2
	unsafe {
		f := &f32(&packed.texture.data[0])
		assert f[11] == 1 && f[12] == f32(0.00615)
		row := 4096
		o := row + 1016 * 4
		assert f[o] == 1000 && f[o + 1] == 1100
		// world_to_atmosphere's second row: y + 1000.
		assert f[o + 4 + 4 + 1] == 1 && f[o + 4 + 4 + 3] == 1000
	}
}

// The LUT programs, the sky pass and the forward and deferred variants
// with ATMOSPHERE compile on every dialect with compute (Metal, GLSL 4.3,
// HLSL 5); the forward shader samples the transmittance LUT at view 13.
fn test_atmosphere_programs_compile() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		for module in ['pbr::atmosphere::transmittance_lut', 'pbr::atmosphere::multiscattering_lut',
			'pbr::atmosphere::sky_view_lut', 'pbr::atmosphere::aerial_view_lut'] {
			v := t.get(module, d, []) or { panic('${module} ${d}: ${err}') }
			assert v.views.any(it.slot == atmosphere_output_view), '${module} ${d}'
			assert v.uniform_blocks.any(it.slot == atmosphere_params_block && it.size == 432), '${module} ${d}'
		}
		for ms in [false, true] {
			defs := if ms {
				[shader.def_bool('MULTISAMPLED', true)]
			} else {
				[]shader.ShaderDefVal{}
			}
			v := t.get('pbr::atmosphere::render_sky', d, defs) or { panic('sky ${d}: ${err}') }
			for slot in [0, 1, 2, 4, 5, 6, 7, atmosphere_sky_depth_view] {
				assert v.views.any(it.slot == slot), 'sky view ${slot} on ${d}'
			}
		}
		env := t.get('pbr::atmosphere::environment', d, []) or { panic('environment ${d}: ${err}') }
		assert env.views.any(it.slot == atmosphere_output_view)
		assert env.uniform_blocks.any(it.slot == 4 && it.size == 16)
		forward := t.get('pbr::render::standard_material', d, [
			shader.def_bool('VERTEX_POSITIONS', true),
			shader.def_bool('VERTEX_NORMALS', true),
			shader.def_bool('ATMOSPHERE', true),
		]) or {
			panic('forward ${d}: ${err}')
		}
		assert forward.views.any(it.slot == atmosphere_transmittance_view_slot && it.stage == .fragment)
		deferred := t.get('pbr::deferred::deferred_lighting', d, [
			shader.def_bool('ATMOSPHERE', true),
		]) or { panic('deferred ${d}: ${err}') }
		assert deferred.views.any(it.slot == atmosphere_transmittance_view_slot)
	}
	pipeline := atmosphere_sky_pipeline(render.ViewTargetFormat{
		color:        .rgba16_float
		sample_count: 4
	}, true)
	blend := pipeline.fragment?.targets[0].blend?
	assert blend.color.dst_factor == .src_alpha && pipeline.multisample.count == 4
}

// Without compute (D15) the LUTs are fullscreen fragment programs on every
// dialect, the sky pass and a plain forward variant with ATMOSPHERE compile
// on GL 4.1 within its sixteen image units.
fn test_atmosphere_raster_programs_compile() {
	t := gen.table()
	for d in [shader.Dialect.glsl410, .metal_macos, .glsl430, .hlsl5] {
		for i, module in atmosphere_raster_passes {
			v := t.get(module, d, []) or { panic('${module} ${d}: ${err}') }
			assert v.uniform_blocks.any(it.slot == atmosphere_params_block && it.size == 432), '${module} ${d}'
			assert v.views.any(it.slot == 1), '${module} ${d}'
			// Each LUT reads only the ones before it, never its own target.
			assert v.views.any(it.slot == 4) == (i > 0), '${module} ${d}'
			assert v.views.any(it.slot == 5) == (i > 1), '${module} ${d}'
			assert !v.views.any(it.slot == atmosphere_output_view), '${module} ${d}'
		}
	}
	sky := t.get('pbr::atmosphere::render_sky', .glsl410, []) or { panic('sky: ${err}') }
	assert sky.views.any(it.slot == atmosphere_sky_depth_view)
	forward := t.get('pbr::render::standard_material', .glsl410, [
		shader.def_bool('VERTEX_POSITIONS', true),
		shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('ATMOSPHERE', true),
	]) or { panic('forward glsl410: ${err}') }
	assert forward.views.any(it.slot == atmosphere_transmittance_view_slot && it.stage == .fragment)
}

// Without compute (D15) the environment cube's sky is a fullscreen fragment
// program on every dialect: the params, the face block 4 and the LUTs it
// reads, no storage output.
fn test_atmosphere_environment_raster_program_compiles() {
	t := gen.table()
	for d in [shader.Dialect.glsl410, .metal_macos, .glsl430, .hlsl5] {
		v := t.get('pbr::atmosphere::environment_raster', d, []) or { panic('${d}: ${err}') }
		assert v.uniform_blocks.any(it.slot == atmosphere_params_block && it.size == 432), '${d}'
		assert v.uniform_blocks.any(it.slot == 4 && it.size == 16), '${d}'
		assert v.views.any(it.slot == 6), '${d}'
		assert !v.views.any(it.slot == atmosphere_output_view), '${d}'
	}
}

// Bevy's `validate_environment_map_size`: powers of two.
fn test_atmosphere_environment_map_light() {
	l := light.AtmosphereEnvironmentMapLight{}
	assert l.intensity == 1 && l.affects_lightmapped_mesh_diffuse && l.size == math.UVec2{128, 128}
	odd := light.AtmosphereEnvironmentMapLight{
		size: math.UVec2{100, 0}
	}
	assert odd.validated_size() == math.UVec2{128, 1}
}
