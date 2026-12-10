module environment_render

import math as stdmath
import volery.pkg.color
import volery.pkg.environment
import volery.pkg.math
import volery.pkg.render

fn test_environment_hdr_half_upload_rounding() {
	assert environment_half(0) == 0
	assert environment_half(1) == 0x3c00
	assert environment_half(20) == 0x4d00
	assert environment_half(65504) == 0x7bff
	assert environment_half(f32(stdmath.pow(2, -14))) == 0x0400
	assert environment_half(f32(stdmath.pow(2, -24))) == 0x0001
	assert environment_half(f32(stdmath.pow(2, -25))) == 0x0000
	assert environment_half(1 + f32(stdmath.pow(2, -11))) == 0x3c00
	assert environment_half(1 + 3 * f32(stdmath.pow(2, -11))) == 0x3c02
}

fn test_environment_cube_mip_layer_packing() ! {
	source := environment.EnvironmentMap{
		diffuse:  [
			environment.CubeLevel{ size: 2, data: []f32{len: 96, init: 2} },
			environment.CubeLevel{ size: 1, data: []f32{len: 24, init: 3} },
		]
		specular: [
			environment.CubeLevel{ size: 2, data: []f32{len: 96, init: 5} },
			environment.CubeLevel{ size: 1, data: []f32{len: 24, init: 7} },
		]
	}
	source.validate()!
	pixels := environment_pixels(source)
	assert pixels.len == 240
	assert pixels[0] == 2 && pixels[95] == 2
	assert pixels[96] == 5 && pixels[191] == 5
	assert pixels[192] == 3 && pixels[215] == 3
	assert pixels[216] == 7 && pixels[239] == 7
	bytes := environment_bytes(source)!
	assert bytes.len == 480
	mut half := [240]u16{}
	// Copy the checked byte count into aligned typed storage; no raw-pointer slice.
	unsafe { vmemcpy(&half[0], bytes.data, 480) }
	assert half[0] == environment_half(2)
	assert half[96] == environment_half(5)
	assert half[192] == environment_half(3)
	assert half[216] == environment_half(7)
}

fn test_environment_inverse_quaternion_direction() ! {
	half := f32(stdmath.sqrt(0.5))
	rotation := math.Quat{0, half, 0, half}
	q := inverse_rotation(rotation)!
	assert stdmath.abs(q[1] + half) < 0.00001
	assert stdmath.abs(q[3] - half) < 0.00001
	d := math.Vec3{1, 0, 0}
	xyz := math.Vec3{q[0], q[1], q[2]}
	mapped := d + xyz.cross(xyz.cross(d) + d.mul_scalar(q[3])).mul_scalar(2)
	assert mapped.distance(math.Vec3{0, 0, 1}) < 0.00001
	address := environment.cube_address(mapped)!
	assert address.z == 4
	if _ := inverse_rotation(math.Quat{}) {
		assert false
	}
}

fn test_per_view_metadata_abi_and_fallback() ! {
	no_environment := EnvironmentView{}.params(1, false)!
	// Inverting identity can produce negative zero; compare the quaternion's
	// numerical values rather than fixed-array byte equality on pinned V.
	for i, expected in [f32(0), 0, 0, 1]! {
		assert no_environment.rotation[i] == expected
	}
	assert no_environment.map_info[2] == 0
	assert no_environment.fog_info[0] == 0
	assert no_environment.bytes().len == environment_uniform_size
	assert no_environment.fog_directional_light_color == [4]f32{}
	view := EnvironmentView{
		intensity: 20
		fog:       environment.DistanceFog{
			color:   color.linear_rgba(0.25, 0.5, 0.75, 0.4)
			falloff: .exponential_squared
			density: 0.2
		}
	}
	params := view.params(4, true)!
	assert params.map_info == [f32(20), 3, 1, 0]!
	assert params.fog_color == [f32(0.25), 0.5, 0.75, 0.4]!
	assert params.fog_info == [f32(3), 0, 100, 0.2]!
	// The directional light colour and exponent are packed for every falloff.
	assert params.fog_directional_light_color == [f32(0), 0, 0, 0]!
	assert params.fog_extinction == [f32(0), 0, 0, 8]!
	assert no_environment.fog_info[0] == 0, 'one camera must not mutate another'
	atmospheric := EnvironmentView{
		fog: environment.DistanceFog{
			falloff:                    .atmospheric
			extinction:                 math.Vec3{0.1, 0.2, 0.3}
			inscattering:               math.Vec3{0.4, 0.5, 0.6}
			directional_light_color:    color.linear_rgba(1, 0.5, 0.25, 0.5)
			directional_light_exponent: 30
		}
	}.params(1, false)!
	assert atmospheric.fog_info[0] == 4
	assert atmospheric.fog_directional_light_color == [f32(1), 0.5, 0.25, 0.5]!
	assert atmospheric.fog_extinction == [f32(0.1), 0.2, 0.3, 30]!
	assert atmospheric.fog_inscattering == [f32(0.4), 0.5, 0.6, 0]!
	// The block's layout: seven vec4s, the fog's last three at bytes 64..112.
	bytes := atmospheric.bytes()
	assert bytes.len == 112
	assert unsafe { *(&f32(&bytes[64 + 12])) } == 0.5
	assert unsafe { *(&f32(&bytes[80 + 12])) } == 30
	assert unsafe { *(&f32(&bytes[96])) } == f32(0.4)
}

fn test_skybox_uses_canonical_target_and_reverse_z() {
	desc := skybox_pipeline(render.ViewTargetFormat{
		color:        .rgba16_float
		depth:        .depth24_plus_stencil8
		sample_count: 4
		hdr:          true
	})
	assert desc.shader_module == 'environment::skybox'
	assert desc.multisample.count == 4
	depth := desc.depth_stencil or { panic('missing depth state') }
	assert depth.depth_compare == .greater_equal
	assert !depth.depth_write_enabled
	fragment := desc.fragment or { panic('missing fragment state') }
	assert fragment.targets[0].format == .rgba16_float
	assert environment_view_slot == 2 && environment_sampler_slot == 2
	assert environment_uniform_offset == 64
}

fn test_skybox_uniform_is_dedicated_and_exposes_brightness_once() ! {
	view := render.ExtractedView{
		clip_from_view:  math.mat4_identity
		world_from_view: math.mat4_identity
		exposure:        0.25
	}
	bytes := skybox_params(&view, EnvironmentView{ skybox_brightness: 8 })!
	assert bytes.len == 96
	mut floats := [24]f32{}
	unsafe { vmemcpy(&floats[0], bytes.data, 96) }
	assert floats[19] == 1 // identity inverse rotation
	assert floats[20] == 2 // brightness * exposure, no tone/encoding multiplier
}
