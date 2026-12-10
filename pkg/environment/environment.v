// Camera environment components and portable cube-array assets. No GPU imports.
module environment

import math as stdmath
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.math
import volery.pkg.math.ops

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

// FogFalloff is how distance fog thickens with distance (Bevy's
// `FogFalloff`). Bevy's enum carries each mode's parameters; here they are
// `DistanceFog` fields: `start` and `end` for `linear`, `density` for the
// exponential modes, `extinction` and `inscattering` for `atmospheric`.
pub enum FogFalloff {
	// linear grows from nothing at `start` to full at `end`.
	linear
	// exponential is `1 - 1 / e^(distance * density)`.
	exponential
	// exponential_squared is `1 - 1 / e^((distance * density)^2)`.
	exponential_squared
	// atmospheric is an exponential falloff with separate densities, per
	// colour channel, for the light lost on the way to the camera
	// (`extinction`) and the light the air adds (`inscattering`). It gives
	// the most control and can approximate Rayleigh scattering; a fog alpha
	// under 1 is unlikely to look right with it.
	atmospheric
}

// revised_koschmieder_contrast_threshold is the contrast below which an
// object is taken as no longer visible: 5%, the value recommended for
// daylight visibility (Bevy's `REVISED_KOSCHMIEDER_CONTRAST_THRESHOLD`).
pub const revised_koschmieder_contrast_threshold = f32(0.05)

// koschmieder is the extinction coefficient at which contrast falls to
// `contrast_threshold` at distance `visibility` (Koschmieder's law, Bevy's
// `FogFalloff::koschmieder`).
pub fn koschmieder(visibility f32, contrast_threshold f32) f32 {
	return -ops.ln(contrast_threshold) / visibility
}

// DistanceFog is distance fog on a camera (Bevy's `DistanceFog`).
pub struct DistanceFog {
pub:
	// color is the fog's colour; its alpha is the fog's strength.
	color color.Color = color.srgb(1, 1, 1)
	// directional_light_color is the colour of the fog where the view
	// direction lines up with a directional light, as if the light
	// scattered in the fog. Its alpha is the strength; the default (alpha
	// 0) turns the effect off.
	// (A literal: pinned V misqualifies a cross-module call or constant in a
	// field default when the using program does not call it too.)
	directional_light_color color.Color = color.Color(color.LinearRgba{0.0, 0.0, 0.0, 0.0})
	// directional_light_exponent says how tight the glow around the light's
	// direction is: larger is tighter.
	directional_light_exponent f32 = 8
	falloff                    FogFalloff
	start                      f32
	end                        f32 = 100
	density                    f32 = 0.01
	// extinction and inscattering are the `atmospheric` falloff's densities
	// per colour channel.
	extinction   math.Vec3
	inscattering math.Vec3
}

// DistanceFog.from_visibility is an exponential fog that leaves objects
// visible up to `visibility` world units (Bevy's
// `FogFalloff::from_visibility`). The `from_...` functions return a fog with
// only the falloff set: spread one into a literal to set the other fields,
// `DistanceFog{ ...DistanceFog.from_visibility(50), color: c }`.
pub fn DistanceFog.from_visibility(visibility f32) DistanceFog {
	return DistanceFog.from_visibility_contrast(visibility, revised_koschmieder_contrast_threshold)
}

// DistanceFog.from_visibility_contrast is `from_visibility` with a chosen
// contrast threshold.
pub fn DistanceFog.from_visibility_contrast(visibility f32, contrast_threshold f32) DistanceFog {
	return DistanceFog{
		falloff: .exponential
		density: koschmieder(visibility, contrast_threshold)
	}
}

// DistanceFog.from_visibility_squared is an exponential-squared fog that
// leaves objects visible up to `visibility` world units.
pub fn DistanceFog.from_visibility_squared(visibility f32) DistanceFog {
	return DistanceFog.from_visibility_contrast_squared(visibility, revised_koschmieder_contrast_threshold)
}

// DistanceFog.from_visibility_contrast_squared is `from_visibility_squared`
// with a chosen contrast threshold.
pub fn DistanceFog.from_visibility_contrast_squared(visibility f32, contrast_threshold f32) DistanceFog {
	return DistanceFog{
		falloff: .exponential_squared
		density: ops.sqrt(koschmieder(visibility, contrast_threshold) / visibility)
	}
}

// DistanceFog.from_visibility_color is an atmospheric fog for a visibility
// distance with one colour for both extinction and inscattering.
pub fn DistanceFog.from_visibility_color(visibility f32, extinction_inscattering_color color.Color) DistanceFog {
	return DistanceFog.from_visibility_contrast_colors(visibility, revised_koschmieder_contrast_threshold,
		extinction_inscattering_color, extinction_inscattering_color)
}

// DistanceFog.from_visibility_colors is an atmospheric fog for a visibility
// distance, an extinction colour and an inscattering colour. The colours'
// alphas scale how much each contributes.
pub fn DistanceFog.from_visibility_colors(visibility f32, extinction_color color.Color, inscattering_color color.Color) DistanceFog {
	return DistanceFog.from_visibility_contrast_colors(visibility, revised_koschmieder_contrast_threshold,
		extinction_color, inscattering_color)
}

// DistanceFog.from_visibility_contrast_color is `from_visibility_color` with
// a chosen contrast threshold.
pub fn DistanceFog.from_visibility_contrast_color(visibility f32, contrast_threshold f32, extinction_inscattering_color color.Color) DistanceFog {
	return DistanceFog.from_visibility_contrast_colors(visibility, contrast_threshold,
		extinction_inscattering_color, extinction_inscattering_color)
}

// DistanceFog.from_visibility_contrast_colors is `from_visibility_colors`
// with a chosen contrast threshold.
pub fn DistanceFog.from_visibility_contrast_colors(visibility f32, contrast_threshold f32, extinction_color color.Color, inscattering_color color.Color) DistanceFog {
	e := f32(stdmath.e)
	ext := extinction_color.to_linear()
	ins := inscattering_color.to_linear()
	k := koschmieder(visibility, contrast_threshold)
	// The extinction colour is subtracted from 1 so that it keeps its
	// intuitive meaning: it is subtracted again later, so a blue extinction
	// colour gives blue results, not yellow.
	return DistanceFog{
		falloff:      .atmospheric
		extinction:   math.Vec3{ops.powf(1 - ext.red, e), ops.powf(1 - ext.green, e), ops.powf(1 - ext.blue,
			e)}.mul_scalar(k * ops.powf(ext.alpha, e))
		inscattering: math.Vec3{ops.powf(ins.red, e), ops.powf(ins.green, e), ops.powf(ins.blue,
			e)}.mul_scalar(k * ops.powf(ins.alpha, e))
	}
}

// validate rejects nonfinite fog colors, negative density/start, invalid
// linear ranges and nonfinite or negative atmospheric densities.
pub fn (fog DistanceFog) validate() ! {
	if !math.Vec3{fog.start, fog.end, fog.density}.is_finite()
		|| fog.start < 0 || fog.density < 0 || (fog.falloff == .linear && fog.end <= fog.start) {
		return error('environment: invalid distance fog range/density')
	}
	if !fog.extinction.is_finite() || !fog.inscattering.is_finite() || fog.extinction.min_element() < 0
		|| fog.inscattering.min_element() < 0 {
		return error('environment: invalid distance fog extinction/inscattering')
	}
	c := fog.color.to_linear()
	d := fog.directional_light_color.to_linear()
	if !math.Vec4{c.red, c.green, c.blue, c.alpha}.is_finite()
		|| !math.Vec4{d.red, d.green, d.blue, d.alpha}.is_finite()
		|| !math.Vec2{fog.directional_light_exponent, 0}.is_finite() {
		return error('environment: nonfinite fog color')
	}
}

// visibility is the surviving surface fraction; matches the receiver GLSL.
// For the atmospheric falloff it is the mean over the colour channels
// (`transmittance` has each).
pub fn (fog DistanceFog) visibility(distance f32) f32 {
	d := if distance > 0 { distance } else { f32(0) }
	return match fog.falloff {
		.linear {
			f32(stdmath.max(0, stdmath.min(1, (fog.end - d) / (fog.end - fog.start))))
		}
		.exponential {
			f32(stdmath.exp(-fog.density * d))
		}
		.exponential_squared {
			f32(stdmath.exp(-fog.density * fog.density * d * d))
		}
		.atmospheric {
			t := fog.transmittance(d)
			(t.x + t.y + t.z) / 3
		}
	}
}

// transmittance is the fraction of a surface's light, per colour channel,
// that survives `distance` of fog at full fog alpha; the other falloffs have
// one value for all channels.
pub fn (fog DistanceFog) transmittance(distance f32) math.Vec3 {
	if fog.falloff != .atmospheric {
		v := fog.visibility(distance)
		return math.Vec3{v, v, v}
	}
	d := if distance > 0 { distance } else { f32(0) }
	return math.Vec3{f32(stdmath.exp(-fog.extinction.x * d)), f32(stdmath.exp(-fog.extinction.y * d)), f32(stdmath.exp(-fog.extinction.z * d))}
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
