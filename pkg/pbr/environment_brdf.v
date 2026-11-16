// CPU oracle for the archived isotropic environment energy partition.
// This is not the ambient approximation and does not own a renderer/resource.
module pbr

import math as stdmath
import volery.pkg.math

pub struct EnvironmentEnergy {
pub:
	diffuse  math.Vec3
	specular math.Vec3
}

// environment_energy returns the weights of diffuse irradiance / PI and
// prefiltered specular radiance, before AO/intensity/exposure. Matches the
// receiver's constant scalar-reflectance path and archived pbr.glsl 515..550.
pub fn environment_energy(base math.Vec3, metallic f32, perceptual_roughness f32, n_dot_v f32, reflectance f32) EnvironmentEnergy {
	m := f32(stdmath.max(0, stdmath.min(metallic, 1)))
	pr := f32(stdmath.max(0.089, stdmath.min(perceptual_roughness, 1)))
	nv := f32(stdmath.max(n_dot_v, 0.0001))
	one := math.Vec3{1, 1, 1}
	dielectric_f0 := one.mul_scalar(0.16 * reflectance * reflectance)
	f0 := dielectric_f0.lerp(base, m)
	sa := lighting_f_ab(pr, nv)
	spec_occ := f32(stdmath.max(0, stdmath.min(f0.dot(math.Vec3{16.5, 16.5, 16.5}), 1)))
	ems := 1 - (sa.x + sa.y)
	die_ss := (dielectric_f0.mul_scalar(sa.x) + one.mul_scalar(sa.y)).mul_scalar(spec_occ)
	met_ss := (base.mul_scalar(sa.x) + one.mul_scalar(sa.y)).mul_scalar(spec_occ)
	die_avg := dielectric_f0 + (one - dielectric_f0).div_scalar(21)
	met_avg := base + (one - base).div_scalar(21)
	die_ms := (die_ss * die_avg / (one - die_avg.mul_scalar(ems))).mul_scalar(ems)
	met_ms := (met_ss * met_avg / (one - met_avg.mul_scalar(ems))).mul_scalar(ems)
	diffuse := base.mul_scalar(1 - m)
	return EnvironmentEnergy{
		diffuse:  die_ms.lerp(met_ms, m) + diffuse * (one - die_ss - die_ms)
		specular: die_ss.lerp(met_ss, m)
	}
}
