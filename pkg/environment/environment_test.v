module environment

import math as stdmath
import volery.pkg.color
import volery.pkg.math

fn test_fog_visibility_numerics() {
	linear := DistanceFog{ start: 10, end: 30 }
	assert linear.visibility(0) == 1
	assert linear.visibility(10) == 1
	assert linear.visibility(20) == 0.5
	assert linear.visibility(30) == 0
	assert linear.visibility(100) == 0
	for mode in [FogFalloff.exponential, .exponential_squared] {
		fog := DistanceFog{ falloff: mode, density: 0.1 }
		assert fog.visibility(0) == 1
		assert stdmath.abs(fog.visibility(10) - f32(stdmath.exp(-1))) < 0.00001
		assert fog.visibility(20) < fog.visibility(10)
	}
	if _ := (DistanceFog{ start: 2, end: 1 }).validate() {
		assert false
	}
}

fn near(a f32, b f32) bool {
	return stdmath.abs(a - b) < 1e-5
}

fn test_fog_defaults_are_bevys() {
	fog := DistanceFog{}
	assert fog.falloff == .linear && fog.start == 0 && fog.end == 100
	assert fog.directional_light_color.to_linear().alpha == 0
	assert fog.directional_light_exponent == 8
	fog.validate() or { panic(err) }
}

fn test_fog_from_visibility_matches_koschmieders_law() {
	// Contrast falls to the threshold at the visibility distance.
	k := koschmieder(50, revised_koschmieder_contrast_threshold)
	assert near(k, f32(-stdmath.log(0.05) / 50))
	exp := DistanceFog.from_visibility(50)
	assert exp.falloff == .exponential && near(exp.density, k)
	assert near(exp.visibility(50), 0.05)
	assert near(DistanceFog.from_visibility_contrast(50, 0.2).visibility(50), 0.2)
	sq := DistanceFog.from_visibility_squared(50)
	assert sq.falloff == .exponential_squared && near(sq.density, f32(stdmath.sqrt(k / 50)))
	assert near(sq.visibility(50), 0.05)
	assert near(DistanceFog.from_visibility_contrast_squared(20, 0.1).visibility(20), 0.1)
}

fn test_atmospheric_fog_from_visibility_colors() {
	e := stdmath.e
	k := f64(koschmieder(15, 0.05))
	fog := DistanceFog.from_visibility_colors(15, color.linear_rgb(0.35, 0.5, 0.66), color.linear_rgba(0.8,
		0.844, 1.0, 0.5))
	assert fog.falloff == .atmospheric
	// Extinction uses 1 - colour, so a blue extinction colour keeps blue.
	assert near(fog.extinction.x, f32(stdmath.pow(0.65, e) * k))
	assert near(fog.extinction.y, f32(stdmath.pow(0.5, e) * k))
	assert near(fog.extinction.z, f32(stdmath.pow(1 - 0.66, e) * k))
	assert fog.extinction.z < fog.extinction.x
	// Inscattering uses the colour, scaled by its alpha.
	a := stdmath.pow(0.5, e)
	assert near(fog.inscattering.x, f32(stdmath.pow(0.8, e) * k * a))
	assert near(fog.inscattering.z, f32(k * a))
	fog.validate() or { panic(err) }
	// One colour for both, and the contrast variants.
	one := DistanceFog.from_visibility_color(15, color.linear_rgb(0.5, 0.5, 0.5))
	assert near(one.extinction.x, one.inscattering.x)
	wide := DistanceFog.from_visibility_contrast_color(15, 0.5, color.linear_rgb(0.5, 0.5, 0.5))
	assert wide.extinction.x < one.extinction.x
	assert DistanceFog.from_visibility_contrast_colors(15, 0.05, color.linear_rgb(0.35, 0.5, 0.66),
		color.linear_rgba(0.8, 0.844, 1.0, 0.5)) == fog
	// Each channel survives by its own extinction; visibility is the mean.
	t := fog.transmittance(10)
	assert near(t.x, f32(stdmath.exp(-fog.extinction.x * 10)))
	assert t.z > t.x
	assert near(fog.visibility(10), (t.x + t.y + t.z) / 3)
	assert fog.transmittance(0) == math.Vec3{1, 1, 1}
	linear := DistanceFog{ start: 10, end: 30 }
	assert linear.transmittance(20) == math.Vec3{0.5, 0.5, 0.5}
	// A spread keeps the falloff and sets the rest.
	full := DistanceFog{
		...fog
		color:                      color.srgba(0.35, 0.48, 0.66, 1)
		directional_light_exponent: 30
	}
	assert full.falloff == .atmospheric && full.extinction == fog.extinction
	assert full.directional_light_exponent == 30
}

fn test_fog_rejects_bad_atmospheric_and_directional_values() {
	for fog in [DistanceFog{ falloff: .atmospheric, extinction: math.Vec3{-1, 0, 0} },
		DistanceFog{ falloff: .atmospheric, inscattering: math.Vec3{0, f32(stdmath.nan()), 0} },
		DistanceFog{ directional_light_exponent: f32(stdmath.inf(1)) },
		DistanceFog{ directional_light_color: color.linear_rgba(f32(stdmath.nan()), 0, 0, 1) }] {
		if _ := fog.validate() {
			assert false, 'invalid fog accepted'
		}
	}
}

fn test_cube_axis_face_centers_and_uv_orientation() {
	directions := [math.Vec3{1, 0, 0}, math.Vec3{-1, 0, 0}, math.Vec3{0, 1, 0}, math.Vec3{0, -1, 0},
		math.Vec3{0, 0, 1}, math.Vec3{0, 0, -1}]
	for i, direction in directions {
		address := cube_address(direction) or { panic(err) }
		assert address == math.Vec3{0.5, 0.5, f32(i)}
		assert cube_address(direction.mul_scalar(10)) or { panic(err) } == address
	}
	assert cube_address(math.Vec3{1, 1, 1}) or { panic(err) } == math.Vec3{0, 0, 0}
	assert cube_address(math.Vec3{0, 1, 1}) or { panic(err) } == math.Vec3{0.5, 1, 2}
	if _ := cube_address(math.Vec3{}) {
		assert false
	}
}

fn test_cube_mip_validation() {
	EnvironmentMap.solid([f32(20), 40, 60, 1]!).validate() or { panic(err) }
	if _ := (EnvironmentMap{}).validate() {
		assert false
	}
	if _ := (EnvironmentMap{ diffuse: [CubeLevel{ size: 1 }], specular: [CubeLevel{ size: 1 }] }).validate() {
		assert false
	}
	for invalid in [f32(-1), f32(65505)] {
		if _ := EnvironmentMap.solid([invalid, f32(0), 0, 1]!).validate() {
			assert false
		}
	}
	level := CubeLevel{ size: 1, data: []f32{len: 24, init: 1} }
	if _ := (EnvironmentMap{ diffuse: [level, level], specular: [level, level] }).validate() {
		assert false, 'redundant terminal mips must not be accepted'
	}
}
