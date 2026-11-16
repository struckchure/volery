module light

import math as stdmath
import volery.pkg.math

pub enum ShadowFilteringMethod {
	hardware2x2
	gaussian
	// Reserved for a future temporal accumulation path. Requests fail explicitly.
	temporal
}

pub struct DirectionalLightShadowMap {
pub:
	size int = 1024
}

pub struct PointLightShadowMap {
pub:
	size int = 1024
}

pub struct CascadeShadowConfig {
pub:
	num_cascades            int = 4
	minimum_distance        f32 = 0.1
	maximum_distance        f32 = 150
	first_cascade_far_bound f32 = 10
	overlap_proportion      f32 = 0.2
}

// bounds validates the configuration and returns geometrically spaced cascade far bounds.
pub fn (c CascadeShadowConfig) bounds() ![]f32 {
	if c.num_cascades < 1 || c.num_cascades > 4 || !finite(c.minimum_distance)
		|| !finite(c.maximum_distance) || !finite(c.first_cascade_far_bound)
		|| !finite(c.overlap_proportion) || c.minimum_distance <= 0
		|| c.maximum_distance <= c.minimum_distance || c.first_cascade_far_bound <= c.minimum_distance
		|| c.overlap_proportion < 0 || c.overlap_proportion >= 1
		|| (c.num_cascades > 1 && c.first_cascade_far_bound >= c.maximum_distance) {
		return error('shadow: invalid cascade configuration')
	}
	mut result := []f32{}
	for i in 0 .. c.num_cascades {
		result << if c.num_cascades == 1 {
			c.maximum_distance
		} else {
			f32(f64(c.first_cascade_far_bound) * stdmath.pow(f64(c.maximum_distance / c.first_cascade_far_bound),
				f64(i) / f64(c.num_cascades - 1)))
		}
	}
	return result
}

// ShadowAtlas reserves contiguous layers atomically; a point light consumes six.
// The caller supplies the device limit, never an assumed unlimited atlas.
pub struct ShadowAtlas {
pub:
	size     int
	capacity int
pub mut:
	used int
}

// new_shadow_atlas creates an empty layer allocator within the supplied device limits.
pub fn new_shadow_atlas(size int, capacity int, max_size int, max_layers int) !ShadowAtlas {
	if size <= 0 || size > max_size || capacity <= 0 || capacity > max_layers {
		return error('shadow: atlas exceeds device dimensions/layer limit')
	}
	return ShadowAtlas{ size: size, capacity: capacity }
}

// reserve allocates contiguous layers and returns their base index, leaving usage unchanged on failure.
pub fn (mut a ShadowAtlas) reserve(layers int) !int {
	if a.used < 0 || a.used > a.capacity || layers <= 0 || layers > a.capacity - a.used {
		return error('shadow: atlas layer budget exhausted')
	}
	base := a.used
	a.used += layers
	return base
}

// point_shadow_matrices validates the range and returns reverse-Z views in +X,-X,+Y,-Y,+Z,-Z order.
pub fn point_shadow_matrices(position math.Vec3, near f32, range f32) ![]math.Mat4 {
	if !position.is_finite() || !finite(near) || !finite(range) || near <= 0 || range <= near {
		return error('shadow: invalid point shadow range')
	}
	dirs := [math.Vec3{1, 0, 0}, math.Vec3{-1, 0, 0}, math.Vec3{0, 1, 0}, math.Vec3{0, -1, 0},
		math.Vec3{0, 0, 1}, math.Vec3{0, 0, -1}]
	ups := [math.Vec3{0, -1, 0}, math.Vec3{0, -1, 0}, math.Vec3{0, 0, 1}, math.Vec3{0, 0, -1},
		math.Vec3{0, -1, 0}, math.Vec3{0, -1, 0}]
	projection := math.mat4_perspective_infinite_reverse_rh(f32(stdmath.pi / 2), 1, near)
	mut result := []math.Mat4{}
	for i, dir in dirs {
		result << projection * math.mat4_look_to_rh(position, dir, ups[i])
	}
	return result
}

// spot_shadow_matrix validates the cone and range and returns its reverse-Z view-projection.
pub fn spot_shadow_matrix(position math.Vec3, direction math.Vec3, outer f32, near f32, range f32) !math.Mat4 {
	SpotLight{ outer_angle: outer }.cone()!
	if outer <= 0 { return error('shadow: spot projection requires a positive cone angle') }
	point_shadow_matrices(position, near, range)!
	if !direction.is_finite() || direction.length_squared() < 0.000001 {
		return error('shadow: invalid spot direction')
	}
	up := shadow_up(direction.normalize())
	return math.mat4_perspective_infinite_reverse_rh(2 * outer, 1, near) *
		math.mat4_look_to_rh(position, direction.normalize(), up)
}

fn shadow_up(direction math.Vec3) math.Vec3 {
	return if stdmath.abs(direction.y) > 0.99 { math.Vec3{0, 0, 1} } else { math.Vec3{0, 1, 0} }
}

pub struct ShadowCascade {
pub:
	clip_from_world math.Mat4
	far_bound       f32
	near_bound      f32
	texel_size      f32
}

// stabilized_shadow_cascade fits the eight world-space corners of a camera slice.
// Sphere fitting and whole-texel XY snapping stabilize translation and rotation.
pub fn stabilized_shadow_cascade(corners []math.Vec3, direction math.Vec3, size int,
	near_bound f32, far_bound f32) !ShadowCascade {
	if corners.len != 8 || size <= 0 || !direction.is_finite()
		|| direction.length_squared() < 0.000001 || !finite(near_bound) || !finite(far_bound)
		|| near_bound <= 0 || far_bound <= near_bound {
		return error('shadow: invalid cascade fit')
	}
	mut center := math.Vec3{}
	for corner in corners {
		if !corner.is_finite() { return error('shadow: nonfinite cascade corner') }
		center += corner.mul_scalar(0.125)
	}
	mut radius := f32(0)
	for corner in corners {
		radius = f32(stdmath.max(radius, (corner - center).length()))
	}
	diameter := f32(stdmath.ceil(2 * radius))
	if diameter <= 0 { return error('shadow: degenerate cascade') }
	texel := diameter / f32(size)
	rotation := math.mat4_look_to_rh(math.Vec3{}, direction.normalize(), shadow_up(direction.normalize()))
	light_center := rotation.transform_point3(center)
	snapped := math.Vec3{f32(stdmath.floor(light_center.x / texel + 0.5)) * texel, f32(stdmath.floor(light_center.y / texel + 0.5)) * texel, light_center.z}
	eye := rotation.inverse().transform_point3(snapped)
	view := math.mat4_look_to_rh(eye, direction.normalize(), shadow_up(direction.normalize()))
	// Reverse-Z with a generous symmetric caster depth interval. The depth
	// shader clamps fragments instead of clipping directional casters at near.
	projection := math.mat4_orthographic_rh(-diameter / 2, diameter / 2, -diameter / 2, diameter / 2, diameter, -diameter)
	return ShadowCascade{projection * view, far_bound, near_bound, texel}
}
