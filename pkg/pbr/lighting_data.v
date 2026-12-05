// Physical lighting snapshots and evaluation, with no renderer/GPU ownership.
module pbr

import math as stdmath
import volery.pkg.ecs
import volery.pkg.light
import volery.pkg.math

pub enum PhysicalLightKind {
	directional
	point
	spot
	rect // Bevy's RectLight (T11n): LTC-shaded, never shadowed
}

// PhysicalLight stores unexposed linear illuminance (directional) or luminous
// intensity (local). Directional direction points TO the source; spot direction
// points FROM the emitter. The packed table preserves this distinction.
// A rect light's radiance is its luminance (Bevy's `ExtractedRectLight`
// intensity, lumens / (width * height * pi)); direction is the rectangle's
// right axis and up its up axis, both unit vectors.
pub struct PhysicalLight {
pub:
	entity                ecs.Entity
	kind                  PhysicalLightKind
	position              math.Vec3
	direction             math.Vec3
	radiance              math.Vec3
	inverse_range_squared f32
	spot_scale            f32
	spot_offset           f32
	radius                f32
	// contact_shadows is the light's `contact_shadows_enabled` (Bevy's
	// `*_LIGHT_FLAGS_CONTACT_SHADOWS_ENABLED_BIT`).
	contact_shadows bool
	// volumetric is whether the light has a `light.VolumetricLight`: it
	// scatters into volumetric fog (Bevy's `*_LIGHT_FLAGS_VOLUMETRIC_BIT`).
	volumetric bool
	// sun_disk is a directional light's `light.SunDisk` (T11x; Earth's
	// without one).
	sun_disk light.SunDisk
	up       math.Vec3
	width    f32
	height   f32
	// texture indexes PhysicalLighting.textures (T11p); -1 is none.
	texture int = -1
}

// PhysicalClusters maps local indices back to indices in the full light table.
// The projection is already updated by the canonical view extraction.
pub struct PhysicalClusters {
pub:
	dimensions  light.ClusterDimensions
	near        f32
	far         f32
	perspective bool
	assignment  light.ClusterAssignment
	local_ids   []int
}

// PhysicalLighting is a CPU snapshot. Absence of clusters means evaluate all
// local lights, not zero lights. Empty snapshots are valid and black.
pub struct PhysicalLighting {
pub:
	ambient                     math.Vec3
	ambient_affects_lightmapped bool = true
	lights                      []PhysicalLight
	clusters                    ?PhysicalClusters
	// contact_shadows is the view's `ContactShadows`, none without one.
	contact_shadows ?ContactShadows
pub mut:
	// textures are the lights' masks (Bevy's light textures), by
	// PhysicalLight.texture; their layers are assigned across views.
	textures []LightTextureRecord
	// probes are the view's reflection probes (T11s), nearest first.
	probes []ReflectionProbeRecord
	// volumes are the view's irradiance volumes (T11t), nearest first,
	// placed in the shared atlas during extraction.
	volumes []IrradianceVolumeRecord
	// decals are the view's clustered decals (T11v), nearest first; their
	// image layers are assigned across views.
	decals []ClusteredDecalRecord
	// atmosphere is the planet the view renders the sky of (T11x), none
	// without `AtmosphereSettings`, an `Atmosphere` or compute.
	atmosphere ?AtmosphereRecord
}

fn validate_physical_light(l PhysicalLight) ! {
	if l.kind == .rect {
		if !l.position.is_finite() || !l.direction.is_finite() || !l.up.is_finite()
			|| !l.radiance.is_finite() || l.radiance.min_element() < 0
			|| !math.Vec3{l.inverse_range_squared, l.width, l.height}.is_finite()
			|| l.inverse_range_squared <= 0 || l.width <= 0 || l.height <= 0
			|| stdmath.abs(l.direction.length_squared() - 1) > 0.001
			|| stdmath.abs(l.up.length_squared() - 1) > 0.001 {
			return error('pbr: invalid rect light')
		}
		return
	}
	if l.kind !in [.directional, .point, .spot]
		|| !l.position.is_finite() || !l.direction.is_finite() || !l.radiance.is_finite()
		|| !math.Vec4{l.inverse_range_squared, l.spot_scale, l.spot_offset, l.radius}.is_finite()
		|| l.radiance.min_element() < 0 || l.radius < 0
		|| (l.kind != .directional && l.inverse_range_squared <= 0)
		|| (l.kind != .point && stdmath.abs(l.direction.length_squared() - 1) > 0.001) {
		return error('pbr: invalid physical light')
	}
}

// physical_light_at returns the incident direction and attenuation before BRDF.
// Finite input validation happens at extraction/packing, not per sample.
pub fn physical_light_at(l PhysicalLight, position math.Vec3) (math.Vec3, f32) {
	if l.kind == .directional {
		return l.direction, 1
	}
	delta := l.position - position
	dist2 := f32(stdmath.max(delta.length_squared(), 0.0001))
	direction := delta.div_scalar(f32(stdmath.sqrt(dist2)))
	x := dist2 * l.inverse_range_squared
	falloff := f32(stdmath.max(1 - x * x, 0))
	mut attenuation := falloff * falloff / dist2
	if l.kind == .spot {
		cone := f32(stdmath.max(0, stdmath.min(1,
			direction.neg().dot(l.direction) * l.spot_scale + l.spot_offset)))
		attenuation *= cone * cone
	}
	return direction, attenuation
}

// physical_lighting_reference is the unexposed CPU oracle. It deliberately
// evaluates all lights (not the conservative cluster culling optimization).
// The caller applies canonical view exposure only for physical materials.
pub fn physical_lighting_reference(data PhysicalLighting, position math.Vec3, n math.Vec3, v math.Vec3, base math.Vec3, metallic f32, pr f32, reflectance f32) math.Vec3 {
	mut result := lighting_ambient_brdf(n.dot(v), base, metallic, pr, reflectance) * data.ambient
	for l in data.lights {
		if l.kind == .rect {
			result += rect_light_reference(l, position, n, v, base, metallic, pr, reflectance)
			continue
		}
		direction, attenuation := physical_light_at(l, position)
		radius := if l.kind == .directional { f32(0) } else { l.radius }
		result += lighting_direct_brdf(n, v, direction, base, metallic, pr, reflectance,
			l.position - position, radius) * l.radiance.mul_scalar(attenuation)
	}
	return result
}

// expose_physical_lighting preserves LinearRgba.emissive.alpha as exposure
// weight. Unlit does not call this: its base color ignores both inputs.
pub fn expose_physical_lighting(radiance math.Vec3, emissive math.Vec4, exposure f32) math.Vec3 {
	weight := f32(stdmath.max(0, stdmath.min(emissive.w, 1)))
	return radiance.mul_scalar(exposure) +
		emissive.truncate().mul_scalar(1 + (exposure - 1) * weight)
}
