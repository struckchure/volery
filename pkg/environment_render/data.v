module environment_render

import volery.pkg.environment
import volery.pkg.math
import volery.pkg.math.libm
import volery.pkg.render

// EnvironmentView is an immutable per-camera snapshot of asset keys and values.
// Assets remain owned/prepared by RenderAssetPlugin, never by the camera.
pub struct EnvironmentView {
pub:
	light_key  string
	skybox_key string
	intensity  f32 = 1
	// Literal defaults avoid pinned V's cross-module constant qualification bug.
	rotation          math.Quat = math.Quat{0, 0, 0, 1}
	skybox_brightness f32       = 1
	skybox_rotation   math.Quat = math.Quat{0, 0, 0, 1}
	fog               ?environment.DistanceFog
}

// EnvironmentParams is the environment part of the per-view fragment block
// (uniform block 6, after physical lighting): seven std140 vec4s. The fog
// fields are Bevy's `GpuFog`, spread over vec4s.
pub struct EnvironmentParams {
pub:
	rotation  [4]f32
	map_info  [4]f32
	fog_color [4]f32
	// fog_info is the mode (0 off, 1 linear, 2 exponential, 3 exponential
	// squared, 4 atmospheric), start, end and density.
	fog_info [4]f32
	// fog_directional_light_color is linear RGB and the effect's strength.
	fog_directional_light_color [4]f32
	// fog_extinction is the atmospheric extinction and, in w, the
	// directional light exponent.
	fog_extinction [4]f32
	// fog_inscattering is the atmospheric inscattering; w is unused.
	fog_inscattering [4]f32
}

// environment_uniform_size is `EnvironmentParams`' size in bytes.
pub const environment_uniform_size = 112

// bytes copies the seven vec4s into owned binding bytes.
pub fn (p &EnvironmentParams) bytes() []u8 {
	return unsafe { (&u8(p)).vbytes(int(sizeof(EnvironmentParams))).clone() }
}

// inverse_rotation validates and normalizes a quaternion, then maps world into map space.
pub fn inverse_rotation(rotation math.Quat) ![4]f32 {
	if !rotation.is_finite() || rotation.length_squared() < 0.000001 {
		return error('environment: finite nonzero rotation required')
	}
	q := rotation.normalize().conjugate()
	return [q.x, q.y, q.z, q.w]!
}

// params validates camera metadata and packs map/fog values into the fragment ABI.
pub fn (view &EnvironmentView) params(mips int, enabled bool) !EnvironmentParams {
	if !math.Vec2{view.intensity, view.skybox_brightness}.is_finite()
		|| view.intensity < 0 || view.skybox_brightness < 0 {
		return error('environment: brightness and intensity must be finite and nonnegative')
	}
	inverse_rotation(view.skybox_rotation)!
	mut fog_color := [4]f32{}
	mut fog_info := [4]f32{}
	mut fog_directional := [4]f32{}
	mut fog_extinction := [4]f32{}
	mut fog_inscattering := [4]f32{}
	if fog := view.fog {
		fog.validate()!
		c := fog.color.to_linear()
		fog_color = [c.red, c.green, c.blue, c.alpha]!
		fog_info = [f32(int(fog.falloff) + 1), fog.start, fog.end, fog.density]!
		d := fog.directional_light_color.to_linear()
		fog_directional = [d.red, d.green, d.blue, d.alpha]!
		fog_extinction = [fog.extinction.x, fog.extinction.y, fog.extinction.z,
			fog.directional_light_exponent]!
		fog_inscattering = [fog.inscattering.x, fog.inscattering.y, fog.inscattering.z, 0]!
	}
	return EnvironmentParams{
		rotation:                    inverse_rotation(view.rotation)!
		map_info:                    [view.intensity, f32(if mips > 0 { mips - 1 } else { 0 }),
			if enabled { f32(1) } else { f32(0) }, 0]!
		fog_color:                   fog_color
		fog_info:                    fog_info
		fog_directional_light_color: fog_directional
		fog_extinction:              fog_extinction
		fog_inscattering:            fog_inscattering
	}
}

// environment_half converts positive finite f32 to binary16, rounding nearest, ties to even.
// validate rejects overflow; subnormals round instead of flushing.
pub fn environment_half(value f32) u16 {
	bits := libm.f32_to_bits(value)
	exponent := int((bits >> 23) & 255) - 127
	if exponent < -25 { return 0 }
	mut significand := bits & 0x7fffff
	mut shift := 13
	mut result := u32(0)
	if exponent < -14 {
		significand |= 0x800000
		shift = -exponent - 1
		result = significand >> shift
	} else {
		result = (u32(exponent + 15) << 10) | (significand >> shift)
	}
	remainder := significand & ((u32(1) << shift) - 1)
	halfway := u32(1) << (shift - 1)
	if remainder > halfway || (remainder == halfway && result & 1 != 0) {
		result++
	}
	return u16(result)
}

// environment_pixels packs mip-major floats with twelve layers per mip: diffuse then specular.
pub fn environment_pixels(source environment.EnvironmentMap) []f32 {
	mut pixels := []f32{}
	for i, level in source.diffuse {
		pixels << level.data
		pixels << source.specular[i].data
	}
	return pixels
}

// environment_bytes validates authored cubes and encodes their packed RGBA16F upload bytes.
pub fn environment_bytes(source environment.EnvironmentMap) ![]u8 {
	source.validate()!
	pixels := environment_pixels(source).map(environment_half(it))
	return unsafe { (&u8(pixels.data)).vbytes(pixels.len * 2).clone() }
}

pub struct GpuEnvironmentMap {
pub:
	texture render.Texture
	mips    int
}

// prepare_environment uploads one immutable twelve-layer array through render resource wrappers.
// RenderAssetPlugin invokes this outside passes and owns replacement/removal of the result.
pub fn prepare_environment(source &environment.EnvironmentMap, mut _ render.RenderContext) !GpuEnvironmentMap {
	bytes := environment_bytes(*source)!
	return GpuEnvironmentMap{
		texture: render.create_texture(render.TextureDescriptor{
			label:      'environment_cube_array'
			width:      source.diffuse[0].size
			height:     source.diffuse[0].size
			layers:     12
			mip_levels: source.diffuse.len
			format:     .rgba16_float
			dimension:  .d2_array
		}, bytes)!
		mips:    source.diffuse.len
	}
}

// destroy_environment releases the uploaded texture and its sampling view while the device is alive.
pub fn destroy_environment(gpu &GpuEnvironmentMap) {
	gpu.texture.destroy()
}
