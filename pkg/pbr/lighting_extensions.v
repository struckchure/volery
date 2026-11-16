// Numeric references for material extensions. No renderer/GPU imports.
module pbr

import math as stdmath
import volery.pkg.math

// lighting_anisotropic_distribution matches Bevy's D_GGX_anisotropic.
pub fn lighting_anisotropic_distribution(at f32, ab f32, nh f32, th f32, bh f32) f32 {
	a := at * ab
	f := math.Vec3{ab * th, at * bh, a * nh}
	w2 := a / f32(stdmath.max(f.length_squared(), 0.00000001))
	return a * w2 * w2 / f32(stdmath.pi)
}

// lighting_mikk_normal preserves raw interpolated TBN until final normalization.
pub fn lighting_mikk_normal(world_normal math.Vec3, world_tangent math.Vec4, mapped math.Vec3, backface bool) math.Vec3 {
	t := world_tangent.truncate()
	b := world_normal.cross(t).mul_scalar(world_tangent.w)
	sign := if backface { f32(-1) } else { f32(1) }
	return (t.mul_scalar(mapped.x) + b.mul_scalar(mapped.y) +
		world_normal.mul_scalar(mapped.z)).mul_scalar(sign).normalize()
}

// lighting_parallax_constant_depth is the closed-form uniform-depth oracle.
pub fn lighting_parallax_constant_depth(original math.Vec2, to_surface_tangent math.Vec3, depth_scale f32, depth f32) math.Vec2 {
	steepness := f32(stdmath.max(stdmath.abs(to_surface_tangent.z), 0.0001))
	return original + math.Vec2{to_surface_tangent.x, -to_surface_tangent.y}.mul_scalar(depth_scale * depth / steepness)
}

// lighting_coat_normal_incidence returns Fc and Fr for N=V=L (Kelemen).
pub fn lighting_coat_normal_incidence(strength f32, perceptual_roughness f32) math.Vec2 {
	pr := f32(stdmath.max(0.089, stdmath.min(1, perceptual_roughness)))
	rough := pr * pr
	fc := 0.04 * strength
	return math.Vec2{fc, fc / (4 * f32(stdmath.pi) * rough * rough)}
}

// lighting_specular_f0 keeps Bevy reflectance modulation and Khronos F0
// modulation distinct. texture_color is already linear RGB; presence matters
// because an absent Bevy alpha texture must NOT halve scalar reflectance.
pub fn lighting_specular_f0(reflectance f32, tint math.Vec3, texture_alpha f32, texture_color math.Vec3, khronos bool, has_alpha_texture bool) math.Vec3 {
	mut r := tint.mul_scalar(reflectance)
	if !khronos {
		if has_alpha_texture { r = r.mul_scalar(texture_alpha * 0.5) }
		r = r * texture_color
	}
	mut f0 := r * r.mul_scalar(0.16)
	if khronos {
		alpha := if has_alpha_texture { texture_alpha } else { f32(1) }
		f0 = f0.mul_scalar(alpha) * texture_color
	}
	return f0
}
