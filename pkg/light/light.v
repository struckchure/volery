// Physical light descriptions only. Shading, shadow allocation and ECS/render
// scheduling are intentionally not implemented by this module.
module light

import math as stdmath
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.math

// PointLight is an isotropic emitter. intensity is luminous flux in lumens;
// range and radius are meters. A nonzero radius describes a spherical area
// emitter, not a larger culling range. soft_shadows_enabled turns on
// percentage-closer soft shadows (PCSS) sized by the radius, as in Bevy.
pub struct PointLight {
pub mut:
	color                   color.Color = color.color_white
	intensity               f32         = 1000000
	range                   f32         = 20
	radius                  f32
	shadow_maps_enabled     bool
	contact_shadows_enabled bool
	soft_shadows_enabled    bool
	shadow_depth_bias       f32 = 0.08
	shadow_normal_bias      f32 = 0.6
	shadow_map_near_z       f32 = 0.1
}

// SpotLight faces local -Z. intensity uses Bevy's isotropic-equivalent lumens,
// NOT cone-integrated flux; cone angles are half angles in radians.
pub struct SpotLight {
pub mut:
	color                   color.Color = color.color_white
	intensity               f32         = 1000000
	range                   f32         = 20
	radius                  f32
	inner_angle             f32
	outer_angle             f32 = f32(stdmath.pi / 4)
	shadow_maps_enabled     bool
	contact_shadows_enabled bool
	soft_shadows_enabled    bool
	shadow_depth_bias       f32 = 0.02
	shadow_normal_bias      f32 = 1.8
	shadow_map_near_z       f32 = 0.1
}

// DirectionalLight faces local -Z; illuminance is in lux. soft_shadow_size
// (Bevy's `Option<f32>`) turns on percentage-closer soft shadows: the light's
// size, which sets the penumbra width.
pub struct DirectionalLight {
pub mut:
	color                   color.Color = color.color_white
	illuminance             f32         = 10000
	shadow_maps_enabled     bool
	contact_shadows_enabled bool
	soft_shadow_size        ?f32
	shadow_depth_bias       f32 = 0.02
	shadow_normal_bias      f32 = 1.8
}

// GlobalAmbientLight is scene-wide ambient luminance in cd/m².
pub struct GlobalAmbientLight {
pub mut:
	color                      color.Color = color.color_white
	brightness                 f32         = 80
	affects_lightmapped_meshes bool        = true
}

// AmbientLight is a per-view override; absence means use GlobalAmbientLight.
pub struct AmbientLight {
pub mut:
	color                      color.Color = color.color_white
	brightness                 f32         = 80
	affects_lightmapped_meshes bool        = true
}

// These markers express shadow participation, not a shadow implementation.
pub struct NotShadowCaster {}

pub struct NotShadowReceiver {}

// TransmittedShadowReceiver makes a mesh with diffuse transmission receive
// shadows on its transmitted (back-side) lobe too (Bevy's
// `TransmittedShadowReceiver`). Costs an extra shadow lookup per light.
pub struct TransmittedShadowReceiver {}

// lumens_to_candela converts isotropic (or Bevy spot-equivalent) flux to cd.
pub fn lumens_to_candela(lumens f32) !f32 {
	if !finite(lumens) || lumens < 0 {
		return error('light: luminous flux must be finite and nonnegative')
	}
	return f32(f64(lumens) / (4 * stdmath.pi))
}

// luminous_intensity returns the emitter's intensity in cd, before exposure.
pub fn (p PointLight) luminous_intensity() !f32 {
	return lumens_to_candela(p.intensity)
}

// luminous_intensity deliberately does not divide by cone solid angle.
pub fn (s SpotLight) luminous_intensity() !f32 {
	return lumens_to_candela(s.intensity)
}

// SpotCone contains the scale and offset for
// clamp(cos_angle * scale + offset, 0, 1)^2. Equal angles use Bevy's
// 1e-4 denominator floor rather than an infinite scale.
pub struct SpotCone {
pub:
	scale  f32
	offset f32
}

// cone validates 0 <= inner <= outer < pi/2 and computes angular attenuation.
pub fn (s SpotLight) cone() !SpotCone {
	if !finite(s.inner_angle) || !finite(s.outer_angle) || s.inner_angle < 0
		|| s.outer_angle < s.inner_angle || f64(s.outer_angle) >= stdmath.pi / 2 {
		return error('light: spot angles must satisfy 0 <= inner <= outer < pi/2')
	}
	outer_cos := stdmath.cos(f64(s.outer_angle))
	scale := 1 / stdmath.max(0.0001, stdmath.cos(f64(s.inner_angle)) - outer_cos)
	return SpotCone{
		scale:  f32(scale)
		offset: f32(-outer_cos * scale)
	}
}

// cluster_bounds returns a view-space influence sphere. Transform positions
// into view space before calling; range is not scaled by the entity transform.
pub fn (p PointLight) cluster_bounds(view_position math.Vec3A) !camera.Sphere {
	return influence_sphere(view_position, p.range)
}

// cluster_bounds conservatively encloses a spot cone using its range sphere.
// Cone refinement and spot direction are not needed for this CPU baseline.
pub fn (s SpotLight) cluster_bounds(view_position math.Vec3A) !camera.Sphere {
	s.cone()!
	return influence_sphere(view_position, s.range)
}

fn influence_sphere(center math.Vec3A, radius f32) !camera.Sphere {
	sphere := camera.Sphere{center, radius}
	validate_sphere(sphere)!
	return sphere
}

fn finite(x f32) bool {
	return !stdmath.is_nan(x) && !stdmath.is_inf(x, 0)
}

fn validate_sphere(s camera.Sphere) ! {
	if !s.center.is_finite() || !finite(s.radius) || s.radius < 0 {
		return error('light: influence sphere must have a finite center and nonnegative finite radius')
	}
}
