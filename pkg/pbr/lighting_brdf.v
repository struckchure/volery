module pbr

import math as stdmath
import volery.pkg.math

// lighting_f_ab is Bevy's polynomial DFG approximation with DFG_LUT disabled.
// Kept as a CPU oracle for the canonical physical shader, not a renderer.
pub fn lighting_f_ab(pr f32, nv f32) math.Vec2 {
	rx := 1 - pr
	ry := 0.0425 - 0.0275 * pr
	rz := 1.04 - 0.572 * pr
	rw := -0.04 + 0.022 * pr
	a := stdmath.min(rx * rx, f32(stdmath.exp2(-9.28 * nv))) * rx + ry
	return math.Vec2{f32(stdmath.max(-1.04 * a + rz, 0.00005)), f32(stdmath.max(1.04 * a + rw, 0.00005))}
}

fn lighting_pow5(x f32) f32 {
	return x * x * x * x * x
}

fn lighting_half(n math.Vec3, v math.Vec3, l math.Vec3) math.Vec3 {
	sum := v + l
	return if sum.length_squared() > 0.00000001 { sum.normalize() } else { n }
}

// lighting_representative_sphere returns specular direction and broadened
// roughness. Diffuse still uses the center direction. Matches the old tested
// shader's Karis representative point, including its near-sphere ray fix.
pub fn lighting_representative_sphere(n math.Vec3, v math.Vec3, delta math.Vec3, radius f32, rough f32) math.Vec4 {
	r := v.neg().reflect(n)
	center_to_ray := r.mul_scalar(f32(stdmath.max(delta.dot(r), 0.0001))) - delta
	scale := f32(stdmath.max(0, stdmath.min(1,
		radius / stdmath.sqrt(stdmath.max(center_to_ray.length_squared(), 0.00000001)))))
	point := delta + center_to_ray.mul_scalar(scale)
	l := point.normalize()
	a := f32(stdmath.min(1, rough + radius / (2 * stdmath.max(delta.length(), 0.0001))))
	return math.Vec4{l.x, l.y, l.z, a}
}

// lighting_direct_brdf includes NdotL, but excludes incident illuminance and
// attenuation. n/v/l are unit vectors; roughness and metallic follow Bevy's
// clamps. radius=0 is the directional/punctual path. reflectance is scalar;
// tint, clearcoat, anisotropy and texture encodings remain separate later work.
pub fn lighting_direct_brdf(n math.Vec3, v math.Vec3, l math.Vec3, base math.Vec3, metallic f32, perceptual_roughness f32, reflectance f32, delta math.Vec3, radius f32) math.Vec3 {
	m := f32(stdmath.max(0, stdmath.min(metallic, 1)))
	pr := f32(stdmath.max(0.089, stdmath.min(perceptual_roughness, 1)))
	rough := pr * pr
	nl := f32(stdmath.max(n.dot(l), 0))
	nv := f32(stdmath.max(n.dot(v), 0.0001))
	diffuse_lh := f32(stdmath.max(l.dot(lighting_half(n, v, l)), 0))
	mut spec_l := l
	mut brdf_rough := rough
	mut intensity := f32(1)
	if radius > 0 {
		point := lighting_representative_sphere(n, v, delta, radius, rough)
		spec_l = point.truncate()
		ratio := rough / f32(stdmath.max(point.w, 0.0001))
		intensity = ratio * ratio
		weight := 1 - f32(stdmath.pow(1 - rough, 4))
		brdf_rough = rough * (1 - weight) + point.w * weight
	}
	spec_nl := f32(stdmath.max(n.dot(spec_l), 0))
	if spec_nl <= 0 && nl <= 0 {
		return math.Vec3{}
	}
	h := lighting_half(n, v, spec_l)
	nh := f32(stdmath.max(n.dot(h), 0))
	lh := f32(stdmath.max(spec_l.dot(h), 0))
	a2 := brdf_rough * brdf_rough
	k := brdf_rough / f32(stdmath.max(1 - nh * nh + nh * nh * a2, 0.000001))
	d := k * k / f32(stdmath.pi)
	vis := f32(0.5 / stdmath.max(spec_nl * stdmath.sqrt((nv - a2 * nv) * nv + a2) +
		nv * stdmath.sqrt((spec_nl - a2 * spec_nl) * spec_nl + a2), 0.000001))
	one := math.Vec3{1, 1, 1}
	f0 := one.mul_scalar(0.16 * reflectance * reflectance * (1 - m)) + base.mul_scalar(m)
	f90 := f32(stdmath.min(f0.dot(math.Vec3{16.5, 16.5, 16.5}), 1))
	f := f0 + (one.mul_scalar(f90) - f0).mul_scalar(lighting_pow5(1 - lh))
	fd90 := 0.5 + 2 * rough * diffuse_lh * diffuse_lh
	fd := (1 + (fd90 - 1) * lighting_pow5(1 - nl)) *
		(1 + (fd90 - 1) * lighting_pow5(1 - nv)) / f32(stdmath.pi)
	fab := lighting_f_ab(pr, nv)
	compensation := one + f0.mul_scalar(1 / (fab.x + fab.y) - 1)
	mut solid_visibility := f32(1)
	if radius > 0 {
		solid_angle := radius * radius / f32(stdmath.max(delta.length_squared(), 0.0001))
		solid_visibility = f32(stdmath.max(0, stdmath.min(1,
			spec_nl / stdmath.max(spec_nl + solid_angle, 0.0001))))
	}
	return base.mul_scalar((1 - m) * fd * nl) +
		(f * compensation).mul_scalar(d * vis * spec_nl * intensity * solid_visibility)
}

// lighting_ambient_brdf matches the preserved Bevy ambient approximation,
// including the additive DFG terms. Ambient luminance and exposure are external.
pub fn lighting_ambient_brdf(nv f32, base math.Vec3, metallic f32, pr f32, reflectance f32) math.Vec3 {
	m := f32(stdmath.max(0, stdmath.min(metallic, 1)))
	one := math.Vec3{1, 1, 1}
	f0 := one.mul_scalar(0.16 * reflectance * reflectance * (1 - m)) + base.mul_scalar(m)
	da := lighting_f_ab(1, f32(stdmath.max(nv, 0.0001)))
	sa := lighting_f_ab(f32(stdmath.max(0.089, stdmath.min(pr, 1))),
		f32(stdmath.max(nv, 0.0001)))
	f90 := f32(stdmath.min(f0.dot(math.Vec3{16.5, 16.5, 16.5}), 1))
	return base.mul_scalar((1 - m) * da.x) + one.mul_scalar(da.y) +
		(f0.mul_scalar(sa.x) + one.mul_scalar(sa.y)).mul_scalar(f90)
}
