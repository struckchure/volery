module environment

import math as stdmath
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
