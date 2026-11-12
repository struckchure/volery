// `HalfSpace` and `ViewFrustum` (Bevy 0.20 crates/bevy_shape/src/half_space.rs
// and view_frustum.rs).
module shape

import volery.pkg.math
import volery.pkg.math.ops

// --- HalfSpace -------------------------------------------------------------------

// HalfSpace is the open region on one side of a plane (Bevy's `HalfSpace`):
// a unit normal pointing inside and the signed distance `d` from the plane
// to the origin along it, so a point `p` is inside when
// `normal.dot(p) + d > 0`. Build it with `half_space`, which normalizes.
// The zero value is Bevy's `Default` (all zeros).
pub struct HalfSpace {
	normal_d math.Vec4
}

// half_space creates a HalfSpace from a normal (x, y, z) and a distance (w),
// scaling both so the normal has unit length (Bevy's `HalfSpace::new`).
pub fn half_space(normal_d math.Vec4) HalfSpace {
	return HalfSpace{
		normal_d: normal_d.mul_scalar(normal_d.xyz().length_recip())
	}
}

// normal returns the unit normal of the bisecting plane.
pub fn (h HalfSpace) normal() math.Vec3A {
	return math.vec3a_from_vec4(h.normal_d)
}

// d returns the signed distance from the plane to the origin along the
// normal.
pub fn (h HalfSpace) d() f32 {
	return h.normal_d.w
}

// normal_d returns the normal and the distance as one 4D vector.
pub fn (h HalfSpace) normal_d() math.Vec4 {
	return h.normal_d
}

// half_space_intersection_point returns the point where the three planes
// meet, or none when they do not meet in exactly one point (Bevy's
// `HalfSpace::intersection_point`).
pub fn half_space_intersection_point(a HalfSpace, b HalfSpace, c HalfSpace) ?math.Vec3 {
	an := a.normal()
	bn := b.normal()
	cn := c.normal()
	x := math.vec3a(an.x, bn.x, cn.x)
	y := math.vec3a(an.y, bn.y, cn.y)
	z := math.vec3a(an.z, bn.z, cn.z)
	d := math.vec3a(a.d(), b.d(), c.d()).neg()
	u := y.cross(z)
	v := x.cross(d)
	denom := x.dot(u)
	if ops.abs(denom) < f32_epsilon {
		return none
	}
	return math.vec3(d.dot(u), z.dot(v), -y.dot(v)).div_scalar(denom)
}

// --- ViewFrustum -----------------------------------------------------------------

// view_frustum_near_plane_idx is the index of the near plane in
// `ViewFrustum.half_spaces` (Bevy's `ViewFrustum::NEAR_PLANE_IDX`).
pub const view_frustum_near_plane_idx = 4

// view_frustum_far_plane_idx is the index of the far plane in
// `ViewFrustum.half_spaces` (Bevy's `ViewFrustum::FAR_PLANE_IDX`).
pub const view_frustum_far_plane_idx = 5

// inactive_half_space is the plane of an absent far plane: a zero normal at
// infinite distance (Bevy's `ViewFrustum::INACTIVE_HALF_SPACE`).
const inactive_half_space = math.vec4(0.0, 0.0, 0.0, math.f32_infinity)

// ViewFrustum is the intersection of six half-spaces, ordered left, right,
// top, bottom, near, far, with normals pointing inside (Bevy's
// `ViewFrustum`). The zero value is Bevy's `Default`.
pub struct ViewFrustum {
pub mut:
	half_spaces [6]HalfSpace
}

// view_frustum_from_clip_from_world returns the frustum of the
// `clip_from_world` matrix (Bevy's `ViewFrustum::from_clip_from_world`).
pub fn view_frustum_from_clip_from_world(clip_from_world math.Mat4) ViewFrustum {
	mut frustum := view_frustum_from_clip_from_world_no_far(clip_from_world)
	frustum.half_spaces[view_frustum_far_plane_idx] = half_space(clip_from_world.row(2))
	return frustum
}

// view_frustum_from_clip_from_world_custom_far returns the frustum of the
// `clip_from_world` matrix with the far plane `far` units in front of the
// view (Bevy's `ViewFrustum::from_clip_from_world_custom_far`).
pub fn view_frustum_from_clip_from_world_custom_far(clip_from_world math.Mat4, view_translation math.Vec3, view_backward math.Vec3, far f32) ViewFrustum {
	mut frustum := view_frustum_from_clip_from_world_no_far(clip_from_world)
	far_center := view_translation - view_backward.mul_scalar(far)
	frustum.half_spaces[view_frustum_far_plane_idx] = half_space(view_backward.extend(-view_backward.dot(far_center)).as_vec4())
	return frustum
}

// view_frustum_from_clip_from_world_no_far is the frustum of
// `clip_from_world` with an inactive far plane (Lengyel, Foundations of Game
// Engine Development 2).
fn view_frustum_from_clip_from_world_no_far(clip_from_world math.Mat4) ViewFrustum {
	row0 := clip_from_world.row(0)
	row1 := clip_from_world.row(1)
	row2 := clip_from_world.row(2)
	row3 := clip_from_world.row(3)
	return ViewFrustum{
		half_spaces: [half_space(row3 + row0), half_space(row3 - row0), half_space(row3 + row1),
			half_space(row3 - row1), half_space(row3 + row2), half_space(inactive_half_space)]!
	}
}

// corners returns the eight corners, near then far, each top left, top
// right, bottom right, bottom left; none when three planes do not meet in a
// point. With an inactive far plane the far corners are NaN. Bevy returns
// `Option<[Vec3; 8]>`; this returns eight corners in a dynamic array,
// because V miscompiles `or { … }` on an option of a fixed array of
// `math.Vec3` (pinned in spikes/v_capabilities/compile_test.v).
pub fn (f ViewFrustum) corners() ?[]math.Vec3 {
	left := f.half_spaces[0]
	right := f.half_spaces[1]
	top := f.half_spaces[2]
	bottom := f.half_spaces[3]
	near := f.half_spaces[4]
	far := f.half_spaces[5]
	return [half_space_intersection_point(top, left, near)?,
		half_space_intersection_point(top, right, near)?,
		half_space_intersection_point(bottom, right, near)?,
		half_space_intersection_point(bottom, left, near)?,
		half_space_intersection_point(top, left, far)?,
		half_space_intersection_point(top, right, far)?,
		half_space_intersection_point(bottom, right, far)?,
		half_space_intersection_point(bottom, left, far)?]
}
