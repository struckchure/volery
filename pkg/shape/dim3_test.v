// Bevy 0.20 crates/bevy_shape/src/dim3.rs tests, with Bevy's names, values
// and tolerances. `approx`'s defaults are f32::EPSILON for both the absolute
// and the relative bound of `assert_relative_eq!`.
module shape

import volery.pkg.math
import volery.pkg.math.ops

// relative_eq is `approx::relative_eq!` for f32.
fn relative_eq(a f32, b f32, eps f32, max_relative f32) bool {
	if a == b {
		return true
	}
	diff := ops.abs(a - b)
	if diff <= eps {
		return true
	}
	largest := fmax(ops.abs(a), ops.abs(b))
	return diff <= largest * max_relative
}

fn relative_eq1(a f32, b f32) bool {
	return relative_eq(a, b, f32_epsilon, f32_epsilon)
}

fn relative_eq3(a math.Vec3, b math.Vec3) bool {
	return relative_eq1(a.x, b.x) && relative_eq1(a.y, b.y) && relative_eq1(a.z, b.z)
}

fn v3(x f32, y f32, z f32) math.Vec3 {
	return math.vec3(x, y, z)
}

// err_kind returns the direction error's kind as a string, or 'ok'.
fn err_kind(e IError) string {
	if e is math.InvalidDirectionError {
		return e.kind.str()
	}
	return 'other: ${e}'
}

fn dir3_kind(v math.Vec3) string {
	math.dir3(v) or { return err_kind(err) }
	return 'ok'
}

fn normal_kind(t Triangle3d) string {
	t.normal() or { return err_kind(err) }
	return 'ok'
}

// iso places a primitive at `translation` (Bevy's `impl Into<Isometry3d>`
// for `Vec3`).
fn iso(translation math.Vec3) math.Isometry3d {
	return math.isometry3d_from_translation(translation.to_vec3a())
}

// dim3.rs:1586
fn test_direction_creation() {
	assert (math.dir3(math.vec3_x.mul_scalar(12.5)) or { panic(err) }) == math.dir3_x
	assert dir3_kind(v3(0.0, 0.0, 0.0)) == 'zero'
	assert dir3_kind(v3(math.f32_infinity, 0.0, 0.0)) == 'infinite'
	assert dir3_kind(v3(math.f32_neg_infinity, 0.0, 0.0)) == 'infinite'
	assert dir3_kind(v3(math.f32_nan, 0.0, 0.0)) == 'nan'
	d, l := math.dir3_new_and_length(math.vec3_x.mul_scalar(6.5)) or { panic(err) }
	assert d == math.dir3_x && l == 6.5

	// Test rotation
	assert math.quat_from_rotation_z(frac_pi_2).mul_dir3(math.dir3_x).Vec3.abs_diff_eq(math.vec3_y,
		10e-6)
}

// dim3.rs:1614
fn test_cuboid_closest_point() {
	c := cuboid(2.0, 2.0, 2.0)
	assert c.closest_point(math.vec3_x.mul_scalar(10.0)) == math.vec3_x
	assert c.closest_point(math.vec3_neg_one.mul_scalar(10.0)) == math.vec3_neg_one
	assert c.closest_point(v3(0.25, 0.1, 0.3)) == v3(0.25, 0.1, 0.3)
}

// dim3.rs:1625
fn test_sphere_closest_point() {
	s := Sphere{
		radius: 1.0
	}
	assert s.closest_point(math.vec3_x.mul_scalar(10.0)) == math.vec3_x
	assert s.closest_point(math.vec3_neg_one.mul_scalar(10.0)) == math.vec3_neg_one.normalize()
	assert s.closest_point(v3(0.25, 0.1, 0.3)) == v3(0.25, 0.1, 0.3)
}

// dim3.rs:1639
fn test_segment_closest_point() {
	assert segment3d(v3(0.0, 0.0, 0.0), v3(3.0, 0.0, 0.0)).closest_point(v3(1.0, 6.0, -2.0)) == v3(1.0,
		0.0, 0.0)

	mut segments := []Segment3d{}
	segments << segment3d(v3(0.0, 0.0, 0.0), v3(0.0, 0.0, 0.0))
	segments << segment3d(v3(0.0, 0.0, 0.0), v3(1.0, 0.0, 0.0))
	segments << segment3d(v3(1.0, 0.0, 2.0), v3(0.0, 1.0, -2.0))
	segments << segment3d(v3(1.0, 0.0, 0.0), v3(1.0, f32(5) * f32_epsilon, 0.0))
	mut points := []math.Vec3{}
	points << v3(0.0, 0.0, 0.0)
	points << v3(1.0, 0.0, 0.0)
	points << v3(-1.0, 1.0, 2.0)
	points << v3(1.0, 1.0, 1.0)
	points << v3(-1.0, 0.0, 0.0)
	points << v3(5.0, -1.0, 0.5)
	points << v3(1.0, f32_epsilon, 0.0)

	for point in points {
		for segment in segments {
			closest := segment.closest_point(point)
			assert point.distance_squared(closest) <= point.distance_squared(segment.point1()), 'Closest point must always be at least as close as either vertex.'
			assert point.distance_squared(closest) <= point.distance_squared(segment.point2()), 'Closest point must always be at least as close as either vertex.'
			assert point.distance_squared(closest) <= point.distance_squared(segment.center()), 'Closest point must always be at least as close as the center.'
			closest_to_closest := segment.closest_point(closest)
			// Closest point must already be on the segment
			assert relative_eq3(closest_to_closest, closest)
		}
	}
}

// dim3.rs:1688
fn test_sphere_math() {
	s := Sphere{
		radius: 4.0
	}
	assert s.diameter() == 8.0, 'incorrect diameter'
	assert s.area() == 201.06193, 'incorrect area'
	assert s.volume() == 268.08257, 'incorrect volume'
}

// dim3.rs:1696
fn test_plane_from_points() {
	plane, translation := plane3d_from_points(math.vec3_x, math.vec3_z, math.vec3_neg_x)
	assert plane.normal.Vec3 == math.vec3_neg_y, 'incorrect normal'
	assert plane.half_size == math.vec2(0.5, 0.5), 'incorrect half size'
	assert translation == math.vec3_z.mul_scalar(0.33333334), 'incorrect translation'
}

// dim3.rs:1704
fn test_infinite_plane_math() {
	plane, origin := infinite_plane3d_from_points(math.vec3_x, math.vec3_z, math.vec3_neg_x)
	assert plane.normal.Vec3 == math.vec3_neg_y, 'incorrect normal'
	assert origin == math.vec3_z.mul_scalar(0.33333334), 'incorrect translation'

	point_in_plane := math.vec3_x + math.vec3_z
	assert plane.signed_distance(iso(origin), point_in_plane) == 0.0, 'incorrect distance'
	assert plane.project_point(iso(origin), point_in_plane) == point_in_plane, 'incorrect point'

	mut point_outside := math.vec3_y
	assert plane.signed_distance(iso(origin), point_outside) == -1.0, 'incorrect distance'
	assert plane.project_point(iso(origin), point_outside) == math.vec3_zero, 'incorrect point'

	point_outside = math.vec3_neg_y
	assert plane.signed_distance(iso(origin), point_outside) == 1.0, 'incorrect distance'
	assert plane.project_point(iso(origin), point_outside) == math.vec3_zero, 'incorrect point'

	area_f := fn (t [3]math.Vec3) f32 {
		return (t[0] - t[1]).cross(t[0] - t[2]).length() * 0.5
	}
	proj, inj := plane.isometries_xy(origin)

	triangle := [math.vec3_x, math.vec3_y, math.vec3_zero]!
	assert area_f(triangle) == 0.5, 'incorrect area'

	triangle_proj := [proj.mul_vec3(triangle[0]), proj.mul_vec3(triangle[1]),
		proj.mul_vec3(triangle[2])]!
	assert relative_eq1(area_f(triangle_proj), 0.5)

	triangle_proj_inj := [inj.mul_vec3(triangle_proj[0]), inj.mul_vec3(triangle_proj[1]),
		inj.mul_vec3(triangle_proj[2])]!
	assert relative_eq1(area_f(triangle_proj_inj), 0.5)
}

// dim3.rs:1759
fn test_cuboid_math() {
	c := cuboid(3.0, 7.0, 2.0)
	assert c == cuboid_from_corners(v3(-1.5, -3.5, -1.0), v3(1.5, 3.5, 1.0)), 'incorrect dimensions when created from corners'
	assert c.area() == 82.0, 'incorrect area'
	assert c.volume() == 42.0, 'incorrect volume'
}

// dim3.rs:1771
fn test_cylinder_math() {
	c := cylinder(2.0, 9.0)
	assert c.base() == Circle{
		radius: 2.0
	}, 'base produces incorrect circle'
	assert c.lateral_area() == 113.097336, 'incorrect lateral area'
	assert c.base_area() == 12.566371, 'incorrect base area'
	assert relative_eq1(c.area(), 138.23007)
	assert c.volume() == 113.097336, 'incorrect volume'
}

// dim3.rs:1789
fn test_capsule_math() {
	c := capsule3d(2.0, 9.0)
	assert c.to_cylinder() == cylinder(2.0, 9.0), "cylinder wasn't created correctly from a capsule"
	assert c.area() == 163.36282, 'incorrect area'
	assert relative_eq1(c.volume(), 146.60765)
}

// dim3.rs:1801
fn test_cone_math() {
	c := Cone{
		radius: 2.0
		height: 9.0
	}
	assert c.base() == Circle{
		radius: 2.0
	}, 'base produces incorrect circle'
	assert c.slant_height() == 9.219544, 'incorrect slant height'
	assert c.lateral_area() == 57.92811, 'incorrect lateral area'
	assert c.base_area() == 12.566371, 'incorrect base area'
	assert relative_eq1(c.area(), 70.49447)
	assert c.volume() == 37.699111, 'incorrect volume'
}

// dim3.rs:1819
fn test_conical_frustum_math() {
	frustum := ConicalFrustum{
		height:        9.0
		radius_top:    1.0
		radius_bottom: 2.0
	}
	assert frustum.bottom_base() == Circle{
		radius: 2.0
	}, 'bottom base produces incorrect circle'
	assert frustum.top_base() == Circle{
		radius: 1.0
	}, 'top base produces incorrect circle'
	assert frustum.slant_height() == 9.055386, 'incorrect slant height'
	assert frustum.lateral_area() == 85.345, 'incorrect lateral area'
	assert frustum.bottom_base_area() == 12.566371, 'incorrect bottom base area'
	assert frustum.top_base_area() == pi, 'incorrect top base area'
	assert frustum.area() == 101.05296, 'incorrect surface area'
	assert frustum.volume() == 65.97345, 'incorrect volume'
}

// dim3.rs:1848
fn test_torus_math() {
	t := Torus{
		minor_radius: 0.3
		major_radius: 2.8
	}
	assert t.inner_radius() == 2.5, 'incorrect inner radius'
	assert t.outer_radius() == 3.1, 'incorrect outer radius'
	assert t.kind() == .ring, 'incorrect torus kind'
	assert torus(0.0, 1.0).kind() == .horn, 'incorrect torus kind'
	assert torus(-0.5, 1.0).kind() == .spindle, 'incorrect torus kind'
	assert torus(1.5, 1.0).kind() == .invalid, 'torus should be invalid'
	assert relative_eq1(t.area(), 33.16187)
	assert relative_eq(t.volume(), 4.97428, 0.00001, f32_epsilon)
}

// dim3.rs:1876
fn test_tetrahedron_math() {
	t := Tetrahedron{
		vertices: [v3(0.3, 1.0, 1.7), v3(-2.0, -1.0, 0.0), v3(1.8, 0.5, 1.0), v3(-1.0, -2.0, 3.5)]!
	}
	assert t.area() == 19.251068, 'incorrect area'
	assert t.volume() == 3.2058334, 'incorrect volume'
	assert t.signed_volume() == 3.2058334, 'incorrect signed volume'
	assert relative_eq3(t.centroid(), v3(-0.225, -0.375, 1.55))

	assert Tetrahedron{}.area() == 3.4641016, 'incorrect area'
	assert Tetrahedron{}.volume() == 0.33333334, 'incorrect volume'
	assert Tetrahedron{}.signed_volume() == -0.33333334, 'incorrect signed volume'
	assert relative_eq3(Tetrahedron{}.centroid(), math.vec3_zero)
}

// dim3.rs:1909
fn test_extrusion_math() {
	c := circle(0.75)
	cyl := extrusion(c, 2.5)
	assert cyl.area() == 15.315264, 'incorrect surface area'
	assert cyl.volume() == 4.417865, 'incorrect volume'

	a := annulus(0.25, 1.375)
	tube := extrusion(a, 0.333)
	assert tube.area() == 14.886437, 'incorrect surface area'
	assert tube.volume() == 1.9124937, 'incorrect volume'

	p := regular_polygon(3.8, 7)
	regular_prism := extrusion(p, 1.25)
	assert regular_prism.area() == 107.8808, 'incorrect surface area'
	assert regular_prism.volume() == 49.392204, 'incorrect volume'
}

// dim3.rs:1927
fn test_triangle_math() {
	// Default triangle tests
	mut default_triangle := Triangle3d{}
	reverse_default_triangle := triangle3d(v3(0.5, -0.5, 0.0), v3(-0.5, -0.5, 0.0), v3(0.0,
		0.5, 0.0))
	assert default_triangle.area() == 0.5, 'incorrect area'
	assert relative_eq(default_triangle.perimeter(), f32(1.0) + f32(2.0) * ops.sqrt(1.25),
		10e-9, f32_epsilon)
	assert (default_triangle.normal() or { panic(err) }) == math.dir3_z, 'incorrect normal'
	assert !default_triangle.is_degenerate(), 'incorrect degenerate check'
	assert default_triangle.centroid() == v3(0.0, -0.16666667, 0.0), 'incorrect centroid'
	s1, s2 := default_triangle.largest_side()
	assert s1 == v3(0.0, 0.5, 0.0) && s2 == v3(-0.5, -0.5, 0.0)
	default_triangle.reverse()
	assert default_triangle == reverse_default_triangle, 'incorrect reverse'
	assert default_triangle.circumcenter() == v3(0.0, -0.125, 0.0), 'incorrect circumcenter'

	// Custom triangle tests
	right_triangle := triangle3d(math.vec3_zero, math.vec3_x, math.vec3_y)
	obtuse_triangle := triangle3d(math.vec3_neg_x, math.vec3_x, v3(0.0, 0.1, 0.0))
	acute_triangle := triangle3d(math.vec3_zero, math.vec3_x, v3(0.5, 5.0, 0.0))

	assert right_triangle.circumcenter() == v3(0.5, 0.5, 0.0), 'incorrect circumcenter'
	assert obtuse_triangle.circumcenter() == v3(0.0, -4.95, 0.0), 'incorrect circumcenter'
	assert acute_triangle.circumcenter() == v3(0.5, 2.475, 0.0), 'incorrect circumcenter'

	assert acute_triangle.is_acute()
	assert !acute_triangle.is_obtuse()
	assert !obtuse_triangle.is_acute()
	assert obtuse_triangle.is_obtuse()

	// Arbitrary triangle tests
	a, b, c := math.vec3_zero, v3(1.0, 1.0, 0.5), v3(-3.0, 2.5, 1.0)
	triangle := triangle3d(a, b, c)

	assert !triangle.is_degenerate(), 'incorrectly found degenerate'
	assert triangle.area() == 3.0233467, 'incorrect area'
	assert triangle.perimeter() == 9.832292, 'incorrect perimeter'
	assert triangle.circumcenter() == v3(-1.0, 1.75, 0.75), 'incorrect circumcenter'
	assert (triangle.normal() or { panic(err) }) == math.Dir3{v3(-0.04134491, -0.4134491,
		0.90958804)}, 'incorrect normal'

	// Degenerate triangle tests
	zero_degenerate_triangle := triangle3d(math.vec3_zero, math.vec3_zero, math.vec3_zero)
	assert zero_degenerate_triangle.is_degenerate(), 'incorrect degenerate check'
	assert normal_kind(zero_degenerate_triangle) == 'zero', 'incorrect normal'
	z1, z2 := zero_degenerate_triangle.largest_side()
	assert z1 == math.vec3_zero && z2 == math.vec3_zero, 'incorrect largest side'

	dup_degenerate_triangle := triangle3d(math.vec3_zero, math.vec3_x, math.vec3_x)
	assert dup_degenerate_triangle.is_degenerate(), 'incorrect degenerate check'
	assert normal_kind(dup_degenerate_triangle) == 'zero', 'incorrect normal'
	d1, d2 := dup_degenerate_triangle.largest_side()
	assert d1 == math.vec3_zero && d2 == math.vec3_x, 'incorrect largest side'

	collinear_degenerate_triangle := triangle3d(math.vec3_neg_x, math.vec3_zero, math.vec3_x)
	assert collinear_degenerate_triangle.is_degenerate(), 'incorrect degenerate check'
	assert normal_kind(collinear_degenerate_triangle) == 'zero', 'incorrect normal'
	c1, c2 := collinear_degenerate_triangle.largest_side()
	assert c1 == math.vec3_neg_x && c2 == math.vec3_x, 'incorrect largest side'
}

// --- our own ----------------------------------------------------------------------

// Field defaults are Bevy's `Default` values.
fn test_defaults() {
	assert Sphere{}.radius == 0.5
	assert Plane3d{}.normal == math.dir3_y && Plane3d{}.half_size == math.vec2_splat(0.5)
	assert InfinitePlane3d{}.normal == math.dir3_y
	assert Segment3d{}.vertices == [v3(-0.5, 0, 0), v3(0.5, 0, 0)]!
	assert Polyline3d{}.vertices == [v3(-0.5, 0, 0), v3(0.5, 0, 0)]
	assert Cuboid{}.half_size == math.vec3_splat(0.5)
	assert Cylinder{}.radius == 0.5 && Cylinder{}.half_height == 0.5
	assert Capsule3d{}.radius == 0.5 && Capsule3d{}.half_length == 0.5
	assert Cone{}.radius == 0.5 && Cone{}.height == 1.0
	f := ConicalFrustum{}
	assert f.radius_top == 0.25 && f.radius_bottom == 0.5 && f.height == 0.5
	assert Torus{}.minor_radius == 0.25 && Torus{}.major_radius == 0.75
	assert Triangle3d{}.vertices == [v3(0, 0.5, 0), v3(-0.5, -0.5, 0), v3(0.5, -0.5, 0)]!
	assert Tetrahedron{}.vertices[3] == v3(0.5, -0.5, -0.5)
}

// Segment3d constructors and transforms, as Segment2d's (dim3.rs:399-602).
fn test_segment3d_constructors_and_transforms() {
	s := segment3d_from_direction_and_length(math.dir3_x, 4.0)
	assert s.point1() == v3(-2, 0, 0) && s.point2() == v3(2, 0, 0)
	assert segment3d_from_scaled_direction(v3(0, 6, 0)) == segment3d(v3(0, -3, 0), v3(0, 3, 0))
	ray := ray3d(v3(1, 1, 1), math.dir3_z)
	assert segment3d_from_ray_and_length(ray, 2.0) == segment3d(v3(1, 1, 1), v3(1, 1, 3))
	assert s.length() == 4.0 && s.length_squared() == 16.0 && s.center() == math.vec3_zero
	assert s.direction() == math.dir3_x
	assert s.scaled_direction() == v3(4, 0, 0)
	assert s.translated(v3(1, 2, 3)) == segment3d(v3(-1, 2, 3), v3(3, 2, 3))
	assert s.rotated(math.quat_from_rotation_z(frac_pi_2)).point2().abs_diff_eq(v3(0, 2, 0),
		1e-6)
	moved := s.translated(v3(10, 0, 0))
	assert moved.rotated_around_center(math.quat_from_rotation_z(frac_pi_2)).point2().abs_diff_eq(v3(10,
		2, 0), 1e-6)
	assert moved.centered() == s
	assert moved.resized(2.0) == segment3d(v3(9, 0, 0), v3(11, 0, 0))
	assert s.reversed() == segment3d(v3(2, 0, 0), v3(-2, 0, 0))
	t := s.transformed(math.isometry3d(math.vec3a(0, 0, 5), math.quat_from_rotation_z(frac_pi_2)))
	assert t.point2().abs_diff_eq(v3(0, 2, 5), 1e-6)
	z := segment3d(v3(1, 1, 1), v3(1, 1, 1))
	z.try_direction() or {
		assert err is math.InvalidDirectionError
		return
	}
	assert false, 'a zero-length segment has no direction'
}

// Polyline3d (dim3.rs:631-676).
fn test_polyline3d() {
	p := polyline3d_with_subdivisions(math.vec3_zero, v3(3, 0, 0), 2)
	assert p.vertices == [v3(0, 0, 0), v3(1, 0, 0), v3(2, 0, 0), v3(3, 0, 0)]
	mut src := [v3(1, 2, 3)]
	q := polyline3d(src)
	src[0] = v3(9, 9, 9)
	assert q.vertices == [v3(1, 2, 3)] // the polyline keeps its own copy
}

// Cuboid's other constructors, Plane3d's measurements and panicking
// constructor (dim3.rs:122-172, 707-754).
fn test_cuboid_and_plane3d() {
	assert cuboid_from_length(3.0).half_size == math.vec3_splat(1.5)
	assert cuboid_from_size(v3(2, 4, 6)).size() == v3(2, 4, 6)
	p := plane3d(v3(0, 0, 5), math.vec2(1, 2))
	assert p.normal == math.dir3_z
	assert p.area() == 8.0 && p.perimeter() == 12.0
	assert infinite_plane3d(v3(0, -2, 0)).normal == math.dir3_neg_y
	pl := InfinitePlane3d{
		normal: math.dir3_z
	}
	back := pl.isometry_from_xy(v3(0, 0, 4))
	assert back.mul_vec3(math.vec3_zero).abs_diff_eq(v3(0, 0, 4), 1e-6)
}

// Tetrahedron faces point outward when the signed volume is positive
// (dim3.rs:1495-1509).
fn test_tetrahedron_faces() {
	t := tetrahedron(math.vec3_zero, math.vec3_x, math.vec3_y, math.vec3_z)
	assert t.signed_volume() > 0
	c := t.centroid()
	for face in t.faces() {
		n := face.normal() or { panic(err) }
		assert n.Vec3.dot(face.centroid() - c) > 0, 'face normal points inward'
	}
}

// Every 3D primitive with measurements satisfies `Measured3d`.
fn test_measured3d_interface() {
	shapes := [Measured3d(Sphere{}), Cuboid{}, Cylinder{}, Capsule3d{}, Cone{}, ConicalFrustum{},
		Torus{}, Tetrahedron{}, extrusion(Rectangle{}, 2.0)]
	mut total := f32(0)
	for s in shapes {
		assert s.volume() > 0 && s.area() > 0
		total += s.volume()
	}
	assert total > 0
	// Plane3d and Triangle3d are Measured2d, as in Bevy.
	flat := [Measured2d(Plane3d{}), Triangle3d{}]
	assert flat[0].area() == 1.0 && flat[1].area() == 0.5
}
