// 3D primitives (Bevy 0.20 `bevy_shape/src/dim3.rs`). Field defaults are
// Bevy's `Default` values, so `Sphere{}` is Bevy's `Sphere::default()`.
// Constructors are module functions named after the type (`sphere(r)` is
// `Sphere::new(r)`, `cuboid_from_corners(…)` is `Cuboid::from_corners(…)`).
module shape

import volery.pkg.math
import volery.pkg.math.ops

// --- Sphere ----------------------------------------------------------------------

// Sphere is a sphere centred on the origin (Bevy's `Sphere`).
pub struct Sphere {
pub mut:
	radius f32 = 0.5
}

// sphere creates a Sphere (Bevy's `Sphere::new`).
pub fn sphere(radius f32) Sphere {
	return Sphere{radius}
}

// diameter returns 2 * radius.
pub fn (s Sphere) diameter() f32 {
	return f32(2) * s.radius
}

// closest_point returns the point inside the sphere closest to `point`.
pub fn (s Sphere) closest_point(point math.Vec3) math.Vec3 {
	distance_squared := point.length_squared()
	if distance_squared <= ops.squared(s.radius) {
		return point
	}
	dir_to_point := point.div_scalar(ops.sqrt(distance_squared))
	return dir_to_point.mul_scalar(s.radius)
}

// area returns the surface area, 4 π r².
pub fn (s Sphere) area() f32 {
	return f32(4) * pi * ops.squared(s.radius)
}

// volume returns 4/3 π r³.
pub fn (s Sphere) volume() f32 {
	return f32(4) * frac_pi_3 * ops.cubed(s.radius)
}

// --- Plane3d ---------------------------------------------------------------------

// Plane3d is a bounded plane through the origin, perpendicular to `normal`
// (Bevy's `Plane3d`).
pub struct Plane3d {
pub mut:
	normal    math.Dir3 = math.dir3_y
	half_size math.Vec2 = math.Vec2{0.5, 0.5}
}

// plane3d creates a plane from a non-zero, finite normal and a half size;
// panics otherwise, as Bevy's `Plane3d::new` does.
pub fn plane3d(normal math.Vec3, half_size math.Vec2) Plane3d {
	n := math.dir3(normal) or { panic('normal must be nonzero and finite') }
	return Plane3d{n, half_size}
}

// plane3d_from_points creates a plane through three points, with the
// normal given by their winding order, and returns it with the points'
// centre; panics if the points are collinear or not finite.
pub fn plane3d_from_points(a math.Vec3, b math.Vec3, c math.Vec3) (Plane3d, math.Vec3) {
	normal := math.dir3((b - a).cross(c - a)) or {
		panic("finite plane must be defined by three finite points that don't lie on the same line")
	}
	translation := (a + b + c).div_scalar(3)
	return Plane3d{
		normal: normal
	}, translation
}

// area returns the plane's area.
pub fn (p Plane3d) area() f32 {
	return p.half_size.element_product() * f32(4)
}

// perimeter returns the plane's perimeter.
pub fn (p Plane3d) perimeter() f32 {
	return p.half_size.element_sum() * f32(4)
}

// --- InfinitePlane3d -------------------------------------------------------------

// InfinitePlane3d is an unbounded plane through the origin, perpendicular to
// `normal` (Bevy's `InfinitePlane3d`).
pub struct InfinitePlane3d {
pub mut:
	normal math.Dir3 = math.dir3_y
}

// infinite_plane3d creates a plane from a non-zero, finite normal; panics
// otherwise, as Bevy's `InfinitePlane3d::new` does. A `Dir3` normal needs no
// check: `InfinitePlane3d{normal: d}`.
pub fn infinite_plane3d(normal math.Vec3) InfinitePlane3d {
	n := math.dir3(normal) or { panic('normal must be nonzero and finite') }
	return InfinitePlane3d{n}
}

// infinite_plane3d_from_points creates a plane through three points, with
// the normal given by their winding order, and returns it with the points'
// centre; panics if the points are collinear or not finite.
pub fn infinite_plane3d_from_points(a math.Vec3, b math.Vec3, c math.Vec3) (InfinitePlane3d, math.Vec3) {
	normal := math.dir3((b - a).cross(c - a)) or {
		panic("infinite plane must be defined by three finite points that don't lie on the same line")
	}
	translation := (a + b + c).div_scalar(3)
	return InfinitePlane3d{normal}, translation
}

// signed_distance returns the distance from the plane, placed by
// `isometry`, to `point`: positive on the side the normal points to.
pub fn (p InfinitePlane3d) signed_distance(isometry math.Isometry3d, point math.Vec3) f32 {
	return p.normal.Vec3.dot(isometry.inverse().mul_vec3(point))
}

// project_point projects `point` orthogonally onto the plane placed by
// `isometry`.
pub fn (p InfinitePlane3d) project_point(isometry math.Isometry3d, point math.Vec3) math.Vec3 {
	return point - p.normal.Vec3.mul_scalar(p.signed_distance(isometry, point))
}

// isometry_into_xy returns an isometry that maps the plane through `origin`
// onto the XY plane, with the least rotation.
pub fn (p InfinitePlane3d) isometry_into_xy(origin math.Vec3) math.Isometry3d {
	rotation := math.quat_from_rotation_arc(p.normal.as_vec3(), math.vec3_z)
	transformed_origin := rotation.mul_vec3(origin)
	return math.isometry3d(math.vec3_z.neg().mul_scalar(transformed_origin.z).to_vec3a(),
		rotation)
}

// isometry_from_xy returns the inverse of `isometry_into_xy`.
pub fn (p InfinitePlane3d) isometry_from_xy(origin math.Vec3) math.Isometry3d {
	return p.isometry_into_xy(origin).inverse()
}

// isometries_xy returns `isometry_into_xy` and its inverse.
pub fn (p InfinitePlane3d) isometries_xy(origin math.Vec3) (math.Isometry3d, math.Isometry3d) {
	projection := p.isometry_into_xy(origin)
	return projection, projection.inverse()
}

// --- Line3d ----------------------------------------------------------------------

// Line3d is an infinite line through the origin (Bevy's `Line3d`).
pub struct Line3d {
pub mut:
	direction math.Dir3
}

// --- Segment3d -------------------------------------------------------------------

// Segment3d is a line segment between two points (Bevy's `Segment3d`).
pub struct Segment3d {
pub mut:
	vertices [2]math.Vec3 = [math.Vec3{-0.5, 0, 0}, math.Vec3{0.5, 0, 0}]!
}

// segment3d creates a segment between two points.
pub fn segment3d(point1 math.Vec3, point2 math.Vec3) Segment3d {
	return Segment3d{[point1, point2]!}
}

// segment3d_from_direction_and_length creates a segment centred on the
// origin along `direction`.
pub fn segment3d_from_direction_and_length(direction math.Dir3, length f32) Segment3d {
	endpoint := direction.Vec3.mul_scalar(f32(0.5) * length)
	return Segment3d{[endpoint.neg(), endpoint]!}
}

// segment3d_from_scaled_direction creates a segment centred on the origin
// whose length and direction are those of `scaled_direction`.
pub fn segment3d_from_scaled_direction(scaled_direction math.Vec3) Segment3d {
	endpoint := scaled_direction.mul_scalar(f32(0.5))
	return Segment3d{[endpoint.neg(), endpoint]!}
}

// segment3d_from_ray_and_length creates a segment from the ray's origin to
// the point `length` along it.
pub fn segment3d_from_ray_and_length(ray Ray3d, length f32) Segment3d {
	return Segment3d{[ray.origin, ray.get_point(length)]!}
}

// point1 returns the first endpoint.
pub fn (s Segment3d) point1() math.Vec3 {
	return s.vertices[0]
}

// point2 returns the second endpoint.
pub fn (s Segment3d) point2() math.Vec3 {
	return s.vertices[1]
}

// center returns the midpoint.
pub fn (s Segment3d) center() math.Vec3 {
	return s.point1().midpoint(s.point2())
}

// length returns the distance between the endpoints.
pub fn (s Segment3d) length() f32 {
	return s.point1().distance(s.point2())
}

// length_squared returns the squared length.
pub fn (s Segment3d) length_squared() f32 {
	return s.point1().distance_squared(s.point2())
}

// direction returns the direction from point1 to point2; panics if the
// segment has zero length.
pub fn (s Segment3d) direction() math.Dir3 {
	return s.try_direction() or {
		panic('Failed to compute the direction of a line segment: ${err}')
	}
}

// try_direction returns the direction from point1 to point2, or an
// `InvalidDirectionError`.
pub fn (s Segment3d) try_direction() !math.Dir3 {
	return math.dir3(s.scaled_direction())
}

// scaled_direction returns point2 - point1.
pub fn (s Segment3d) scaled_direction() math.Vec3 {
	return s.point2() - s.point1()
}

// transformed applies an isometry to both endpoints.
pub fn (s Segment3d) transformed(isometry math.Isometry3d) Segment3d {
	return segment3d(isometry.transform_point(s.point1().to_vec3a()).to_vec3(), isometry.transform_point(s.point2().to_vec3a()).to_vec3())
}

// translated moves both endpoints by `translation`.
pub fn (s Segment3d) translated(translation math.Vec3) Segment3d {
	return segment3d(s.point1() + translation, s.point2() + translation)
}

// rotated rotates both endpoints around the origin.
pub fn (s Segment3d) rotated(rotation math.Quat) Segment3d {
	return segment3d(rotation.mul_vec3(s.point1()), rotation.mul_vec3(s.point2()))
}

// rotated_around rotates both endpoints around `point`.
pub fn (s Segment3d) rotated_around(rotation math.Quat, point math.Vec3) Segment3d {
	offset := s.translated(point.neg())
	rotated := offset.rotated(rotation)
	return rotated.translated(point)
}

// rotated_around_center rotates the segment around its midpoint.
pub fn (s Segment3d) rotated_around_center(rotation math.Quat) Segment3d {
	return s.rotated_around(rotation, s.center())
}

// centered moves the segment so its midpoint is the origin.
pub fn (s Segment3d) centered() Segment3d {
	center := s.center()
	return s.translated(center.neg())
}

// resized scales the segment about its midpoint to `length`.
pub fn (s Segment3d) resized(length f32) Segment3d {
	offset_from_origin := s.center()
	centered := s.translated(offset_from_origin.neg())
	ratio := length / s.length()
	segment := segment3d(centered.point1().mul_scalar(ratio), centered.point2().mul_scalar(ratio))
	return segment.translated(offset_from_origin)
}

// reverse swaps the endpoints in place.
pub fn (mut s Segment3d) reverse() {
	p := s.vertices[0]
	s.vertices[0] = s.vertices[1]
	s.vertices[1] = p
}

// reversed returns the segment with its endpoints swapped.
pub fn (s Segment3d) reversed() Segment3d {
	mut r := s
	r.reverse()
	return r
}

// closest_point returns the point on the segment closest to `point`.
pub fn (s Segment3d) closest_point(point math.Vec3) math.Vec3 {
	segment_vector := s.vertices[1] - s.vertices[0]
	offset := point - s.vertices[0]
	projection_scaled := segment_vector.dot(offset)
	if projection_scaled <= 0 {
		return s.vertices[0]
	}
	length_squared := segment_vector.length_squared()
	if projection_scaled >= length_squared {
		return s.vertices[1]
	}
	t := projection_scaled / length_squared
	return s.vertices[0] + segment_vector.mul_scalar(t)
}

// --- Polyline3d ------------------------------------------------------------------

// Polyline3d is a series of connected line segments (Bevy's `Polyline3d`).
pub struct Polyline3d {
pub mut:
	vertices []math.Vec3 = [math.Vec3{-0.5, 0, 0}, math.Vec3{0.5, 0, 0}]
}

// polyline3d creates a polyline from its vertices.
pub fn polyline3d(vertices []math.Vec3) Polyline3d {
	return Polyline3d{vertices.clone()}
}

// polyline3d_with_subdivisions creates a straight polyline from `start` to
// `end` with `subdivisions` evenly spaced vertices between them.
pub fn polyline3d_with_subdivisions(start math.Vec3, end math.Vec3, subdivisions int) Polyline3d {
	total_vertices := subdivisions + 2
	mut vertices := []math.Vec3{cap: total_vertices}
	step := (end - start).div_scalar(f32(subdivisions + 1))
	for i in 0 .. total_vertices {
		vertices << start + step.mul_scalar(f32(i))
	}
	return Polyline3d{vertices}
}

// --- Cuboid ----------------------------------------------------------------------

// Cuboid is a box centred on the origin (Bevy's `Cuboid`).
pub struct Cuboid {
pub mut:
	half_size math.Vec3 = math.Vec3{0.5, 0.5, 0.5}
}

// cuboid creates a Cuboid from its full x, y and z lengths.
pub fn cuboid(x_length f32, y_length f32, z_length f32) Cuboid {
	return cuboid_from_size(math.vec3(x_length, y_length, z_length))
}

// cuboid_from_size creates a Cuboid from its full size.
pub fn cuboid_from_size(size math.Vec3) Cuboid {
	return Cuboid{math.vec3(size.x / 2, size.y / 2, size.z / 2)}
}

// cuboid_from_corners creates the Cuboid spanned by two corners.
pub fn cuboid_from_corners(point1 math.Vec3, point2 math.Vec3) Cuboid {
	return Cuboid{(point2 - point1).abs().div_scalar(2)}
}

// cuboid_from_length creates a cube with edge `length`.
pub fn cuboid_from_length(length f32) Cuboid {
	return Cuboid{math.vec3_splat(length / 2)}
}

// size returns the full size.
pub fn (c Cuboid) size() math.Vec3 {
	return c.half_size.mul_scalar(2)
}

// closest_point returns the point inside the cuboid closest to `point`.
pub fn (c Cuboid) closest_point(point math.Vec3) math.Vec3 {
	return point.clamp(c.half_size.neg(), c.half_size)
}

// area returns the surface area.
pub fn (c Cuboid) area() f32 {
	h := c.half_size
	return f32(8) * (h.x * h.y + h.y * h.z + h.x * h.z)
}

// volume returns the volume.
pub fn (c Cuboid) volume() f32 {
	return f32(8) * c.half_size.x * c.half_size.y * c.half_size.z
}

// --- Cylinder --------------------------------------------------------------------

// Cylinder is a cylinder centred on the origin along Y (Bevy's `Cylinder`).
pub struct Cylinder {
pub mut:
	radius      f32 = 0.5
	half_height f32 = 0.5
}

// cylinder creates a Cylinder from a radius and full height.
pub fn cylinder(radius f32, height f32) Cylinder {
	return Cylinder{radius, height / 2}
}

// base returns the base as a Circle.
pub fn (c Cylinder) base() Circle {
	return Circle{c.radius}
}

// lateral_area returns the area of the side.
pub fn (c Cylinder) lateral_area() f32 {
	return f32(4) * pi * c.radius * c.half_height
}

// base_area returns the area of one base.
pub fn (c Cylinder) base_area() f32 {
	return pi * ops.squared(c.radius)
}

// area returns the total surface area.
pub fn (c Cylinder) area() f32 {
	return f32(2) * pi * c.radius * (c.radius + f32(2) * c.half_height)
}

// volume returns the volume.
pub fn (c Cylinder) volume() f32 {
	return c.base_area() * f32(2) * c.half_height
}

// --- Capsule3d -------------------------------------------------------------------

// Capsule3d is a cylinder with hemispherical ends, centred on the origin
// along Y (Bevy's `Capsule3d`).
pub struct Capsule3d {
pub mut:
	radius      f32 = 0.5
	half_length f32 = 0.5 // half the length of the cylinder part
}

// capsule3d creates a Capsule3d from a radius and the cylinder part's
// length.
pub fn capsule3d(radius f32, length f32) Capsule3d {
	return Capsule3d{radius, length / 2}
}

// to_cylinder returns the cylinder between the hemispheres.
pub fn (c Capsule3d) to_cylinder() Cylinder {
	return Cylinder{c.radius, c.half_length}
}

// area returns the surface area.
pub fn (c Capsule3d) area() f32 {
	return f32(4) * pi * c.radius * (c.radius + c.half_length)
}

// volume returns the volume.
pub fn (c Capsule3d) volume() f32 {
	diameter := c.radius * f32(2)
	return pi * c.radius * diameter * (diameter / f32(3) + c.half_length)
}

// --- Cone ------------------------------------------------------------------------

// Cone is a cone centred halfway between its apex (+Y) and its base (Bevy's
// `Cone`).
pub struct Cone {
pub mut:
	radius f32 = 0.5
	height f32 = 1.0
}

// cone creates a Cone.
pub fn cone(radius f32, height f32) Cone {
	return Cone{radius, height}
}

// base returns the base as a Circle.
pub fn (c Cone) base() Circle {
	return Circle{c.radius}
}

// slant_height returns the distance from the base's rim to the apex.
pub fn (c Cone) slant_height() f32 {
	return ops.hypot(c.radius, c.height)
}

// lateral_area returns the area of the side.
pub fn (c Cone) lateral_area() f32 {
	return pi * c.radius * c.slant_height()
}

// base_area returns the area of the base.
pub fn (c Cone) base_area() f32 {
	return pi * ops.squared(c.radius)
}

// area returns the total surface area.
pub fn (c Cone) area() f32 {
	return c.base_area() + c.lateral_area()
}

// volume returns the volume.
pub fn (c Cone) volume() f32 {
	return (c.base_area() * c.height) / f32(3)
}

// --- ConicalFrustum --------------------------------------------------------------

// ConicalFrustum is a cone with its top sliced off (Bevy's
// `ConicalFrustum`). Bevy has no constructor; use a struct literal.
pub struct ConicalFrustum {
pub mut:
	radius_top    f32 = 0.25
	radius_bottom f32 = 0.5
	height        f32 = 0.5
}

// bottom_base returns the bottom base as a Circle.
pub fn (f ConicalFrustum) bottom_base() Circle {
	return Circle{f.radius_bottom}
}

// top_base returns the top base as a Circle.
pub fn (f ConicalFrustum) top_base() Circle {
	return Circle{f.radius_top}
}

// slant_height returns the distance between the bases' rims.
pub fn (f ConicalFrustum) slant_height() f32 {
	return ops.hypot(f.radius_bottom - f.radius_top, f.height)
}

// lateral_area returns the area of the side.
pub fn (f ConicalFrustum) lateral_area() f32 {
	return pi * (f.radius_bottom + f.radius_top) * f.slant_height()
}

// bottom_base_area returns the area of the bottom base.
pub fn (f ConicalFrustum) bottom_base_area() f32 {
	return pi * ops.squared(f.radius_bottom)
}

// top_base_area returns the area of the top base.
pub fn (f ConicalFrustum) top_base_area() f32 {
	return pi * ops.squared(f.radius_top)
}

// volume returns the volume.
pub fn (f ConicalFrustum) volume() f32 {
	return frac_pi_3 * f.height * (f.radius_bottom * f.radius_bottom + f.radius_top * f.radius_top +
		f.radius_top * f.radius_bottom)
}

// area returns the total surface area.
pub fn (f ConicalFrustum) area() f32 {
	return f.bottom_base_area() + f.top_base_area() + f.lateral_area()
}

// --- Torus -----------------------------------------------------------------------

// TorusKind classifies a torus by its radii (Bevy's `TorusKind`).
pub enum TorusKind {
	ring    // the major radius is greater than the minor radius
	horn    // the radii are equal
	spindle // self-intersecting: the major radius is less than the minor
	invalid // a radius is non-positive, infinite or NaN
}

// Torus is a ring around the Y axis (Bevy's `Torus`).
pub struct Torus {
pub mut:
	minor_radius f32 = 0.25 // the radius of the tube
	major_radius f32 = 0.75 // from the centre to the centre of the tube
}

// torus creates a Torus from the radius of its hole and its overall radius.
pub fn torus(inner_radius f32, outer_radius f32) Torus {
	minor_radius := (outer_radius - inner_radius) / 2
	major_radius := outer_radius - minor_radius
	return Torus{minor_radius, major_radius}
}

// inner_radius returns major - minor (the hole's radius for a ring torus).
pub fn (t Torus) inner_radius() f32 {
	return t.major_radius - t.minor_radius
}

// outer_radius returns major + minor.
pub fn (t Torus) outer_radius() f32 {
	return t.major_radius + t.minor_radius
}

// kind classifies the torus by its radii.
pub fn (t Torus) kind() TorusKind {
	if t.minor_radius <= 0 || !is_finite(t.minor_radius) || t.major_radius <= 0
		|| !is_finite(t.major_radius) {
		return .invalid
	}
	if t.major_radius > t.minor_radius {
		return .ring
	}
	if t.major_radius == t.minor_radius {
		return .horn
	}
	return .spindle
}

// area returns the surface area of a ring torus.
pub fn (t Torus) area() f32 {
	return f32(4) * ops.squared(pi) * t.major_radius * t.minor_radius
}

// volume returns the volume of a ring torus.
pub fn (t Torus) volume() f32 {
	return f32(2) * ops.squared(pi) * t.major_radius * ops.squared(t.minor_radius)
}

fn is_finite(x f32) bool {
	return x == x && x - x == 0
}

// --- Triangle3d ------------------------------------------------------------------

// Triangle3d is a triangle in 3D space (Bevy's `Triangle3d`).
pub struct Triangle3d {
pub mut:
	vertices [3]math.Vec3 = [math.Vec3{0, 0.5, 0}, math.Vec3{-0.5, -0.5, 0}, math.Vec3{0.5, -0.5, 0}]!
}

// triangle3d creates a triangle from its vertices.
pub fn triangle3d(a math.Vec3, b math.Vec3, c math.Vec3) Triangle3d {
	return Triangle3d{[a, b, c]!}
}

// normal returns the right-hand-rule normal (ab × ac), or an
// `InvalidDirectionError` for a degenerate triangle.
pub fn (t Triangle3d) normal() !math.Dir3 {
	ab := t.vertices[1] - t.vertices[0]
	ac := t.vertices[2] - t.vertices[0]
	return math.dir3(ab.cross(ac))
}

// is_degenerate reports whether the triangle has (nearly) zero area.
pub fn (t Triangle3d) is_degenerate() bool {
	ab := t.vertices[1] - t.vertices[0]
	ac := t.vertices[2] - t.vertices[0]
	return ab.cross(ac).length() < f32(10e-7)
}

// sides_sum_and_max returns the sum of the squared side lengths and the
// largest, in Bevy's order.
fn (t Triangle3d) sides_sum_and_max() (f32, f32) {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	s0 := (b - a).length_squared()
	s1 := (c - b).length_squared()
	s2 := (a - c).length_squared()
	return s0 + s1 + s2, fmax(fmax(s0, s1), s2)
}

// is_acute reports whether every angle is less than 90°.
pub fn (t Triangle3d) is_acute() bool {
	sum, max := t.sides_sum_and_max()
	return sum - max > max
}

// is_obtuse reports whether one angle is greater than 90°.
pub fn (t Triangle3d) is_obtuse() bool {
	sum, max := t.sides_sum_and_max()
	return sum - max < max
}

// reverse swaps the first and last vertices in place.
pub fn (mut t Triangle3d) reverse() {
	v := t.vertices[0]
	t.vertices[0] = t.vertices[2]
	t.vertices[2] = v
}

// reversed returns the triangle with its first and last vertices swapped.
pub fn (t Triangle3d) reversed() Triangle3d {
	mut r := t
	r.reverse()
	return r
}

// centroid returns (a + b + c) / 3.
pub fn (t Triangle3d) centroid() math.Vec3 {
	return (t.vertices[0] + t.vertices[1] + t.vertices[2]).div_scalar(3)
}

// largest_side returns the endpoints of the longest side.
pub fn (t Triangle3d) largest_side() (math.Vec3, math.Vec3) {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	mut p1, mut p2 := a, b
	mut largest_side_length := (b - a).length_squared()
	bc_length := (c - b).length_squared()
	if bc_length > largest_side_length {
		p1, p2 = b, c
		largest_side_length = bc_length
	}
	ca_length := (a - c).length_squared()
	if ca_length > largest_side_length {
		p1, p2 = a, c
	}
	return p1, p2
}

// circumcenter returns the centre of the circumscribed circle; for a
// degenerate triangle, the midpoint of its longest side.
pub fn (t Triangle3d) circumcenter() math.Vec3 {
	if t.is_degenerate() {
		p1, p2 := t.largest_side()
		return (p1 + p2).div_scalar(2)
	}
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	ab := b - a
	ac := c - a
	n := ab.cross(ac)
	return a + (n.cross(ab).mul_scalar(ac.length_squared()) +
		ac.cross(ab).cross(ac).mul_scalar(ab.length_squared())).div_scalar(f32(2) * n.length_squared())
}

// area returns the triangle's area.
pub fn (t Triangle3d) area() f32 {
	ab := t.vertices[1] - t.vertices[0]
	ac := t.vertices[2] - t.vertices[0]
	return ab.cross(ac).length() / f32(2)
}

// perimeter returns the sum of the side lengths.
pub fn (t Triangle3d) perimeter() f32 {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	return a.distance(b) + b.distance(c) + c.distance(a)
}

// --- Tetrahedron -----------------------------------------------------------------

// Tetrahedron is a polyhedron with four triangular faces (Bevy's
// `Tetrahedron`).
pub struct Tetrahedron {
pub mut:
	vertices [4]math.Vec3 = [math.Vec3{0.5, 0.5, 0.5}, math.Vec3{-0.5, 0.5, -0.5},
		math.Vec3{-0.5, -0.5, 0.5}, math.Vec3{0.5, -0.5, -0.5}]!
}

// tetrahedron creates a tetrahedron from its vertices.
pub fn tetrahedron(a math.Vec3, b math.Vec3, c math.Vec3, d math.Vec3) Tetrahedron {
	return Tetrahedron{[a, b, c, d]!}
}

// signed_volume returns the volume, negative when the right-hand normal of
// the face (a, b, c) points away from d.
pub fn (t Tetrahedron) signed_volume() f32 {
	a, b, c, d := t.vertices[0], t.vertices[1], t.vertices[2], t.vertices[3]
	return math.mat3_from_cols(b - a, c - a, d - a).determinant() / f32(6)
}

// centroid returns (a + b + c + d) / 4.
pub fn (t Tetrahedron) centroid() math.Vec3 {
	return (t.vertices[0] + t.vertices[1] + t.vertices[2] + t.vertices[3]).div_scalar(4)
}

// faces returns the four faces, oriented outward when the signed volume is
// positive.
pub fn (t Tetrahedron) faces() [4]Triangle3d {
	a, b, c, d := t.vertices[0], t.vertices[1], t.vertices[2], t.vertices[3]
	return [triangle3d(b, c, d), triangle3d(a, c, d).reversed(), triangle3d(a, b, d),
		triangle3d(a, b, c).reversed()]!
}

// area returns the surface area.
pub fn (t Tetrahedron) area() f32 {
	a, b, c, d := t.vertices[0], t.vertices[1], t.vertices[2], t.vertices[3]
	ab := b - a
	ac := c - a
	ad := d - a
	bc := c - b
	bd := d - b
	return (ab.cross(ac).length() + ab.cross(ad).length() + ac.cross(ad).length() +
		bc.cross(bd).length()) / f32(2)
}

// volume returns the absolute volume.
pub fn (t Tetrahedron) volume() f32 {
	return ops.abs(t.signed_volume())
}

// --- Extrusion -------------------------------------------------------------------

// Extrusion is a 2D shape extruded along Z into a prism (Bevy's
// `Extrusion<T>`). `area` and `volume` need `T` to be `Measured2d` (Bevy's
// bound). V instantiates every method of a generic struct it uses, so an
// extrusion of a shape without measurements (a `Polyline2d`, say, which has
// bounding volumes) still compiles; its `area` and `volume` panic.
pub struct Extrusion[T] {
pub mut:
	base_shape T
	half_depth f32
}

// extrusion creates an Extrusion of `base_shape` with full depth `depth`.
pub fn extrusion[T](base_shape T, depth f32) Extrusion[T] {
	return Extrusion[T]{base_shape, depth / 2}
}

// area returns the surface area.
pub fn (e Extrusion[T]) area() f32 {
	$if T is Measured2d {
		return f32(2) * (e.base_shape.area() + e.half_depth * e.base_shape.perimeter())
	} $else {
		panic('Extrusion.area: the base shape has no measurements (Measured2d)')
	}
}

// volume returns the volume.
pub fn (e Extrusion[T]) volume() f32 {
	$if T is Measured2d {
		return f32(2) * e.base_shape.area() * e.half_depth
	} $else {
		panic('Extrusion.volume: the base shape has no measurements (Measured2d)')
	}
}
