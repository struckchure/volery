// Camera environment components and portable cube-array assets. No GPU imports.
module environment

import math as stdmath
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.math

// CubeLevel is linear f32 RGBA, six square faces in +X,-X,+Y,-Y,+Z,-Z order.
// Diffuse is irradiance / PI; specular is offline GGX-prefiltered radiance.
pub struct CubeLevel {
pub:
	size int
	data []f32
}

// EnvironmentMap packs diffuse faces 0..5, specular faces 6..11 at each mip.
// Both authored mip chains share dimensions. No runtime mip generation.
pub struct EnvironmentMap {
pub:
	diffuse  []CubeLevel
	specular []CubeLevel
}

// validate checks matching authored mip chains and finite RGBA16F-range radiance.
pub fn (env EnvironmentMap) validate() ! {
	if env.diffuse.len == 0 || env.diffuse.len != env.specular.len || env.diffuse.len > 16 {
		return error('environment: matching nonempty mip chains required')
	}
	mut size := env.diffuse[0].size
	if size < 1 || size > 4096 {
		return error('environment: face size must be 1..4096')
	}
	for i in 0 .. env.diffuse.len {
		for level in [env.diffuse[i], env.specular[i]] {
			if level.size != size || level.data.len != size * size * 6 * 4 {
				return error('environment: invalid cube mip dimensions or byte count')
			}
			for value in level.data {
				if !math.Vec2{value, 0}.is_finite() || value < 0 || value > 65504 {
					return error('environment: radiance must be finite and in 0..65504 (RGBA16F)')
				}
			}
		}
		if size == 1 && i + 1 < env.diffuse.len {
			return error('environment: redundant mip')
		}
		size = if size > 1 { size / 2 } else { 1 }
	}
}

// EnvironmentMap.solid creates matching single-mip diffuse and specular cubes filled with pixel.
pub fn EnvironmentMap.solid(pixel [4]f32) EnvironmentMap {
	mut pixels := []f32{}
	for _ in 0 .. 6 {
		pixels << pixel[..]
	}
	level := CubeLevel{ size: 1, data: pixels }
	return EnvironmentMap{ diffuse: [level], specular: [level] }
}

pub struct EnvironmentMapLight {
pub:
	environment_map asset.Handle[EnvironmentMap]
	intensity       f32 = 1
	// Keep the default literal: pinned V misqualifies cross-module constants here.
	rotation math.Quat = math.Quat{0, 0, 0, 1}
}

// GeneratedEnvironmentMapLight lights a camera or a reflection probe with an
// environment map filtered at run time from `environment_map`'s radiance
// (Bevy's `GeneratedEnvironmentMapLight`): the specular mip chain by GGX
// importance sampling and the diffuse map by cosine-weighted sampling, on
// the GPU. Only the source's first specular level is read. It needs compute
// and storage images (off on GL 4.1, as Bevy's on WebGL2).
pub struct GeneratedEnvironmentMapLight {
pub:
	environment_map asset.Handle[EnvironmentMap]
	intensity       f32 = 1
	// Keep the default literal: pinned V misqualifies cross-module constants here.
	rotation math.Quat = math.Quat{0, 0, 0, 1}
}

pub struct Skybox {
pub:
	image      asset.Handle[EnvironmentMap]
	brightness f32 = 1
	// Keep the default literal: pinned V misqualifies cross-module constants here.
	rotation math.Quat = math.Quat{0, 0, 0, 1}
}

pub enum FogFalloff {
	linear
	exponential
	exponential_squared
}

pub struct DistanceFog {
pub:
	color   color.Color = color.srgb(1, 1, 1)
	falloff FogFalloff
	start   f32
	end     f32 = 100
	density f32 = 0.01
}

// validate rejects nonfinite fog colors, negative density/start and invalid linear ranges.
pub fn (fog DistanceFog) validate() ! {
	if !math.Vec3{fog.start, fog.end, fog.density}.is_finite()
		|| fog.start < 0 || fog.density < 0 || (fog.falloff == .linear && fog.end <= fog.start) {
		return error('environment: invalid distance fog range/density')
	}
	c := fog.color.to_linear()
	if !math.Vec4{c.red, c.green, c.blue, c.alpha}.is_finite() {
		return error('environment: nonfinite fog color')
	}
}

// visibility is the surviving surface fraction; matches the receiver GLSL.
pub fn (fog DistanceFog) visibility(distance f32) f32 {
	d := if distance > 0 { distance } else { f32(0) }
	return match fog.falloff {
		.linear { f32(stdmath.max(0, stdmath.min(1, (fog.end - d) / (fog.end - fog.start)))) }
		.exponential { f32(stdmath.exp(-fog.density * d)) }
		.exponential_squared { f32(stdmath.exp(-fog.density * fog.density * d * d)) }
	}
}

pub struct DepthPrepass {}

pub struct NormalPrepass {}

// MotionVectorPrepass makes a camera's prepass write screen-space motion
// vectors (Bevy's `MotionVectorPrepass`): the change of each fragment's
// clip position since the previous frame, in UV units, Rg16Float.
pub struct MotionVectorPrepass {}

// DeferredPrepass makes a camera render deferred materials into a G-buffer
// and light them in a fullscreen pass (Bevy's `DeferredPrepass`). It
// implies a depth prepass and needs MSAA off, as in Bevy.
pub struct DeferredPrepass {}

// cube_address uses deterministic major-axis ties. XY is top-left UV, Z face.
pub fn cube_address(direction math.Vec3) !math.Vec3 {
	if !direction.is_finite() || direction.length_squared() == 0 {
		return error('environment: finite nonzero direction required')
	}
	x := f32(stdmath.abs(direction.x))
	y := f32(stdmath.abs(direction.y))
	z := f32(stdmath.abs(direction.z))
	mut uv := math.Vec2{}
	mut face := f32(0)
	mut major := x
	if x >= y && x >= z {
		if direction.x >= 0 {
			uv = math.Vec2{-direction.z, -direction.y}
		} else {
			uv = math.Vec2{direction.z, -direction.y}
			face = 1
		}
	} else if y >= z {
		major = y
		if direction.y >= 0 {
			uv = math.Vec2{direction.x, direction.z}
			face = 2
		} else {
			uv = math.Vec2{direction.x, -direction.z}
			face = 3
		}
	} else {
		major = z
		if direction.z >= 0 {
			uv = math.Vec2{direction.x, -direction.y}
			face = 4
		} else {
			uv = math.Vec2{-direction.x, -direction.y}
			face = 5
		}
	}
	return math.Vec3{uv.x / major * 0.5 + 0.5, uv.y / major * 0.5 + 0.5, face}
}
