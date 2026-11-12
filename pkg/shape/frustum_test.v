// Bevy 0.20 crates/bevy_shape/src/view_frustum.rs and half_space.rs tests,
// with Bevy's names, values and tolerances (`assert_relative_eq!` with
// epsilon 2e-7).
module shape

import volery.pkg.math
import volery.pkg.math.ops

fn hs(x f32, y f32, z f32, w f32) HalfSpace {
	return half_space(math.vec4(x, y, z, w))
}

// relative_eq_v3 is `approx::assert_relative_eq!(a, b, epsilon = eps)` on
// Vec3, with the default max_relative (f32::EPSILON).
fn relative_eq_v3(a math.Vec3, b math.Vec3, eps f32) bool {
	return rel_eq_eps(a.x, b.x, eps) && rel_eq_eps(a.y, b.y, eps) && rel_eq_eps(a.z, b.z, eps)
}

fn rel_eq_eps(a f32, b f32, eps f32) bool {
	if a == b {
		return true
	}
	diff := ops.abs(a - b)
	if diff <= eps {
		return true
	}
	return diff <= fmax(ops.abs(a), ops.abs(b)) * f32_epsilon
}

// --- view_frustum.rs ---------------------------------------------------------------

// view_frustum.rs:122
fn test_cuboid_frustum_corners() {
	cuboid_frustum := ViewFrustum{
		// left: x = -5; right: x = 4; near: y = 0; far: y = 6; top: z = 3;
		// bottom: z = -2
		half_spaces: [
			hs(1.0, 0.0, 0.0, 5.0), // left: yz plane at x = -5
			hs(-1.0, 0.0, 0.0, 4.0), // right: yz plane at x = 4
			hs(0.0, 0.0, -1.0, 3.0), // top: xy plane at z = 3
			hs(0.0, 0.0, 1.0, 2.0), // bottom: xy plane at z = -2
			hs(0.0, 1.0, 0.0, 0.0), // near: xz plane at origin (y = 0)
			hs(0.0, -1.0, 0.0, 6.0), // far: xz plane at y = 6
		]!
	}
	corners := cuboid_frustum.corners() or { panic('no corners') }
	assert relative_eq_v3(corners[0], math.vec3(-5.0, 0.0, 3.0), 2e-7) // near top left
	assert relative_eq_v3(corners[1], math.vec3(4.0, 0.0, 3.0), 2e-7) // near top right
	assert relative_eq_v3(corners[2], math.vec3(4.0, 0.0, -2.0), 2e-7) // near bottom right
	assert relative_eq_v3(corners[3], math.vec3(-5.0, 0.0, -2.0), 2e-7) // near bottom left
	assert relative_eq_v3(corners[4], math.vec3(-5.0, 6.0, 3.0), 2e-7) // far top left
	assert relative_eq_v3(corners[5], math.vec3(4.0, 6.0, 3.0), 2e-7) // far top right
	assert relative_eq_v3(corners[6], math.vec3(4.0, 6.0, -2.0), 2e-7) // far bottom right
	assert relative_eq_v3(corners[7], math.vec3(-5.0, 6.0, -2.0), 2e-7) // far bottom left
}

// view_frustum.rs:162
fn test_pyramid_frustum_corners() {
	// A frustum where the near plane meets the left, right, top and bottom
	// planes at a single point.
	pyramid_frustum := ViewFrustum{
		half_spaces: [
			hs(frac_1_sqrt_2, frac_1_sqrt_2, 0.0, frac_1_sqrt_2), // left
			hs(-frac_1_sqrt_2, frac_1_sqrt_2, 0.0, frac_1_sqrt_2), // right
			hs(0.0, frac_1_sqrt_2, -frac_1_sqrt_2, frac_1_sqrt_2), // top
			hs(0.0, frac_1_sqrt_2, frac_1_sqrt_2, frac_1_sqrt_2), // bottom
			hs(0.0, 1.0, 0.0, 1.0), // near: xz plane at y = -1
			hs(0.0, -1.0, 0.0, 3.0), // far: xz plane at y = 3
		]!
	}
	corners := pyramid_frustum.corners() or { panic('no corners') }
	assert relative_eq_v3(corners[0], math.vec3(0.0, -1.0, 0.0), 2e-7)
	assert relative_eq_v3(corners[1], math.vec3(0.0, -1.0, 0.0), 2e-7)
	assert relative_eq_v3(corners[2], math.vec3(0.0, -1.0, 0.0), 2e-7)
	assert relative_eq_v3(corners[3], math.vec3(0.0, -1.0, 0.0), 2e-7)
	assert relative_eq_v3(corners[4], math.vec3(-4.0, 3.0, 4.0), 2e-7)
	assert relative_eq_v3(corners[5], math.vec3(4.0, 3.0, 4.0), 2e-7)
	assert relative_eq_v3(corners[6], math.vec3(4.0, 3.0, -4.0), 2e-7)
	assert relative_eq_v3(corners[7], math.vec3(-4.0, 3.0, -4.0), 2e-7)
}

// view_frustum.rs:201
fn test_frustum_with_some_nan_corners() {
	// A frustum with no far plane has NaN far corners.
	no_far := ViewFrustum{
		half_spaces: [
			hs(frac_1_sqrt_2, frac_1_sqrt_2, 0.0, frac_1_sqrt_2), // left: a yz plane rotated outwards
			hs(-frac_1_sqrt_2, frac_1_sqrt_2, 0.0, frac_1_sqrt_2), // right: a yz plane rotated outwards
			hs(0.0, frac_1_sqrt_2, -frac_1_sqrt_2, frac_1_sqrt_2), // top: an xz plane rotated outwards
			hs(0.0, frac_1_sqrt_2, frac_1_sqrt_2, frac_1_sqrt_2), // bottom: xz plane rotated outwards
			hs(0.0, 1.0, 0.0, 0.0), // near: xz plane at origin (y = 0)
			half_space(inactive_half_space), // far
		]!
	}
	corners := no_far.corners() or { panic('no corners') }
	assert relative_eq_v3(corners[0], math.vec3(-1.0, 0.0, 1.0), 2e-7)
	assert relative_eq_v3(corners[1], math.vec3(1.0, 0.0, 1.0), 2e-7)
	assert relative_eq_v3(corners[2], math.vec3(1.0, 0.0, -1.0), 2e-7)
	assert relative_eq_v3(corners[3], math.vec3(-1.0, 0.0, -1.0), 2e-7)
	assert corners[4].is_nan()
	assert corners[5].is_nan()
	assert corners[6].is_nan()
	assert corners[7].is_nan()
}

// view_frustum.rs:239
fn test_invalid_frustum_corners() {
	invalid := ViewFrustum{
		half_spaces: [
			// The left and the top half spaces are the same: no intersection
			// point.
			hs(frac_1_sqrt_2, frac_1_sqrt_2, 0.0, frac_1_sqrt_2),
			hs(-frac_1_sqrt_2, frac_1_sqrt_2, 0.0, -frac_1_sqrt_2),
			hs(frac_1_sqrt_2, frac_1_sqrt_2, 0.0, frac_1_sqrt_2),
			hs(0.0, frac_1_sqrt_2, frac_1_sqrt_2, frac_1_sqrt_2),
			hs(0.0, 1.0, 0.0, 0.0),
			hs(0.0, -1.0, 0.0, 3.0),
		]!
	}
	assert invalid.corners() == none
}

// --- half_space.rs ---------------------------------------------------------------

// half_space.rs:115
fn test_intersection_point() {
	// Intersection of shifted xy, xz, and yz planes.
	xy_at_z_3 := HalfSpace{
		normal_d: math.vec4(0.0, 0.0, -1.0, 3.0)
	}
	xz_at_y_2 := HalfSpace{
		normal_d: math.vec4(0.0, 1.0, 0.0, -2.0)
	}
	yz_at_x_1 := HalfSpace{
		normal_d: math.vec4(1.0, 0.0, 0.0, -1.0)
	}
	p := half_space_intersection_point(xy_at_z_3, xz_at_y_2, yz_at_x_1) or { panic('none') }
	assert relative_eq_v3(p, math.vec3(1.0, 2.0, 3.0), 2e-7)

	// Three planes that do not simultaneously intersect.
	xz_at_y_3 := HalfSpace{
		normal_d: math.vec4(0.0, 1.0, 0.0, -3.0)
	}
	assert half_space_intersection_point(xy_at_z_3, xz_at_y_2, xz_at_y_3) == none

	// Three planes that intersect at a line.
	other_xz_at_y_2 := HalfSpace{
		normal_d: math.vec4(0.0, -1.0, 0.0, 3.0)
	}
	assert half_space_intersection_point(xy_at_z_3, xz_at_y_2, other_xz_at_y_2) == none

	// Three identical planes.
	assert half_space_intersection_point(xz_at_y_2, xz_at_y_2, other_xz_at_y_2) == none

	// An ill-defined half-space.
	ill_defined := HalfSpace{
		normal_d: math.vec4(0.0, 0.0, 0.0, math.f32_infinity)
	}
	assert half_space_intersection_point(xy_at_z_3, xz_at_y_2, ill_defined) == none
}

// --- beyond Bevy -----------------------------------------------------------------

// half_space normalizes; the accessors return the parts.
fn test_half_space_new_normalizes() {
	h := hs(0.0, 0.0, 2.0, 6.0)
	assert h.normal() == math.vec3a_z
	assert h.d() == 3.0
	assert h.normal_d() == math.vec4(0.0, 0.0, 1.0, 3.0)
	// Bevy's Default: all zeros.
	assert HalfSpace{}.normal_d() == math.vec4(0.0, 0.0, 0.0, 0.0)
}

// The frustum of a reverse-Z perspective projection (Bevy's camera
// convention: depth 1 at the near plane, 0 at the far plane, so row 2 is the
// far plane) keeps points in front of the camera and before the far plane
// inside, and puts points behind the camera, past the far plane or off to
// the side outside; the custom far plane sits `far` in front of the view.
fn test_view_frustum_from_clip_from_world() {
	// Reverse Z: near and far swapped in a [0, 1]-depth projection.
	proj := math.mat4_perspective_rh(frac_pi_2, 1.0, 10.0, 1.0)
	f := view_frustum_from_clip_from_world(proj)
	inside := fn (f ViewFrustum, p math.Vec3A) bool {
		for h in f.half_spaces {
			if h.normal().dot(p) + h.d() <= 0 {
				return false
			}
		}
		return true
	}
	assert inside(f, math.vec3a(0.0, 0.0, -5.0))
	assert !inside(f, math.vec3a(0.0, 0.0, 5.0))
	assert !inside(f, math.vec3a(0.0, 0.0, -20.0))
	assert !inside(f, math.vec3a(8.0, 0.0, -5.0))
	corners := f.corners() or { panic('no corners') }
	assert corners.len == 8
	custom := view_frustum_from_clip_from_world_custom_far(proj, math.vec3_zero, math.vec3_z,
		4.0)
	assert inside(custom, math.vec3a(0.0, 0.0, -3.0))
	assert !inside(custom, math.vec3a(0.0, 0.0, -5.0))
	assert custom.half_spaces[view_frustum_near_plane_idx] == f.half_spaces[view_frustum_near_plane_idx]
}
