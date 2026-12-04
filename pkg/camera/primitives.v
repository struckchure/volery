module camera

import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.mesh
import volery.pkg.shape

// Culling primitives (Bevy's `bevy_camera/src/primitives.rs`).

// Aabb is an entity's local bounding box: a centre and half extents
// (Bevy's `Aabb` component).
pub struct Aabb {
pub mut:
	center       math.Vec3A
	half_extents math.Vec3A
}

// Aabb.from_min_max returns the box between two corners.
pub fn Aabb.from_min_max(minimum math.Vec3, maximum math.Vec3) Aabb {
	mn := math.vec3a(minimum.x, minimum.y, minimum.z)
	mx := math.vec3a(maximum.x, maximum.y, maximum.z)
	return Aabb{
		center:       (mx + mn).mul_scalar(0.5)
		half_extents: (mx - mn).mul_scalar(0.5)
	}
}

// Aabb.enclosing returns the smallest box holding `points`, or none when
// there are none.
pub fn Aabb.enclosing(points []math.Vec3) ?Aabb {
	if points.len == 0 {
		return none
	}
	mut mn := points[0]
	mut mx := points[0]
	for p in points[1..] {
		mn = mn.min(p)
		mx = mx.max(p)
	}
	return Aabb.from_min_max(mn, mx)
}

// Aabb.from_aabb3d converts a `shape.Aabb3d`.
pub fn Aabb.from_aabb3d(a shape.Aabb3d) Aabb {
	return Aabb{
		center:       (a.max + a.min).mul_scalar(0.5)
		half_extents: (a.max - a.min).mul_scalar(0.5)
	}
}

// Aabb.from_sphere returns the box around a sphere.
pub fn Aabb.from_sphere(s Sphere) Aabb {
	return Aabb{s.center, math.vec3a_splat(s.radius)}
}

// min returns the minimum corner.
pub fn (a &Aabb) min() math.Vec3A {
	return a.center - a.half_extents
}

// max returns the maximum corner.
pub fn (a &Aabb) max() math.Vec3A {
	return a.center + a.half_extents
}

// relative_radius projects the box's extents onto a plane normal after
// `world_from_local`.
pub fn (a &Aabb) relative_radius(p_normal math.Vec3A, world_from_local math.Mat3A) f32 {
	return math.vec3a(p_normal.dot(world_from_local.x_axis), p_normal.dot(world_from_local.y_axis),
		p_normal.dot(world_from_local.z_axis)).abs().dot(a.half_extents)
}

// is_in_half_space reports whether the transformed box lies entirely on
// the inside of `hs`.
pub fn (a &Aabb) is_in_half_space(hs shape.HalfSpace, world_from_local math.Affine3A) bool {
	half_extents_world := world_from_local.matrix3.abs().mul_vec3a(a.half_extents.abs())
	p_normal := hs.normal()
	r := half_extents_world.dot(p_normal.abs())
	center_world := world_from_local.transform_point3a(a.center)
	return p_normal.dot(center_world) + hs.d() > r
}

// is_in_half_space_identity is `is_in_half_space` for a world-space box.
pub fn (a &Aabb) is_in_half_space_identity(hs shape.HalfSpace) bool {
	p_normal := hs.normal()
	r := a.half_extents.abs().dot(p_normal.abs())
	return p_normal.dot(a.center) + hs.d() > r
}

// mesh_aabb returns a mesh's box: its `final_aabb`, or the box of its
// positions (Bevy's `MeshAabb::compute_aabb`).
pub fn mesh_aabb(m &mesh.Mesh) ?Aabb {
	if b := m.final_aabb {
		return Aabb.from_aabb3d(b)
	}
	return Aabb.from_aabb3d(m.compute_aabb()?)
}

// Sphere is a bounding sphere used for culling (Bevy's
// `primitives::Sphere` component).
pub struct Sphere {
pub mut:
	center math.Vec3A
	radius f32
}

// intersects_obb reports whether the sphere touches the box transformed by
// `world_from_local`.
pub fn (s &Sphere) intersects_obb(a &Aabb, world_from_local math.Affine3A) bool {
	center_world := world_from_local.transform_point3a(a.center)
	v := center_world - s.center
	d_sq := v.length_squared()
	d := ops.sqrt(d_sq)
	rr := a.relative_radius(v, world_from_local.matrix3)
	return d_sq <= s.radius * d + rr
}

// Frustum is a camera's view volume (Bevy's `Frustum` component, a
// `ViewFrustum`).
pub struct Frustum {
	shape.ViewFrustum
}

// frustum returns a frustum from six half-spaces: left, right, top,
// bottom, near, far.
pub fn frustum(half_spaces [6]shape.HalfSpace) Frustum {
	return Frustum{shape.ViewFrustum{
		half_spaces: half_spaces
	}}
}

// intersects_sphere reports whether the sphere is at least partly inside;
// the far plane is tested only when `intersect_far` is true.
pub fn (f &Frustum) intersects_sphere(s &Sphere, intersect_far bool) bool {
	c := s.center.extend(1)
	last := if intersect_far {
		shape.view_frustum_far_plane_idx
	} else {
		shape.view_frustum_near_plane_idx
	}
	for i in 0 .. last + 1 {
		if f.half_spaces[i].normal_d().dot(c) + s.radius <= 0 {
			return false
		}
	}
	return true
}

// intersects_obb reports whether the box transformed by `world_from_local`
// is at least partly inside.
pub fn (f &Frustum) intersects_obb(a &Aabb, world_from_local math.Affine3A, intersect_near bool, intersect_far bool) bool {
	c := world_from_local.transform_point3a(a.center).extend(1)
	for i, hs in f.half_spaces {
		if (i == shape.view_frustum_near_plane_idx && !intersect_near)
			|| (i == shape.view_frustum_far_plane_idx && !intersect_far) {
			continue
		}
		rr := a.relative_radius(hs.normal(), world_from_local.matrix3)
		if hs.normal_d().dot(c) + rr <= 0 {
			return false
		}
	}
	return true
}

// intersects_obb_identity is `intersects_obb` for a world-space box,
// testing every plane.
pub fn (f &Frustum) intersects_obb_identity(a &Aabb) bool {
	c := a.center.extend(1)
	for hs in f.half_spaces {
		rr := a.half_extents.abs().dot(hs.normal().abs())
		if hs.normal_d().dot(c) + rr <= 0 {
			return false
		}
	}
	return true
}

// contains_aabb reports whether the transformed box is entirely inside.
pub fn (f &Frustum) contains_aabb(a &Aabb, world_from_local math.Affine3A) bool {
	for hs in f.half_spaces {
		if !a.is_in_half_space(hs, world_from_local) {
			return false
		}
	}
	return true
}

// contains_aabb_identity is `contains_aabb` for a world-space box.
pub fn (f &Frustum) contains_aabb_identity(a &Aabb) bool {
	for hs in f.half_spaces {
		if !a.is_in_half_space_identity(hs) {
			return false
		}
	}
	return true
}

// CubemapLayout is the order of the faces in a packed cubemap image (Bevy's
// `CubemapLayout`, `bevy_camera::primitives`).
pub enum CubemapLayout {
	// cross_vertical:   +y / -x -z +x / -y / +z
	cross_vertical
	// cross_horizontal: +y / -x -z +x +z / -y
	cross_horizontal
	// sequence_vertical: +x, -x, +y, -y, -z, +z top to bottom
	sequence_vertical
	// sequence_horizontal: +x -x +y -y -z +z left to right
	sequence_horizontal
}
