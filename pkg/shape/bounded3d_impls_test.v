// Bevy 0.20 crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs and
// bounded3d/extrusion.rs tests, with Bevy's names (prefixed `bounded3d_` and
// `extrusion_`, as the two modules reuse names), values and tolerances.
// Bevy passes a bare translation or rotation where an isometry is expected
// (`impl Into<Isometry3d>`); here that is `isometry3d_from_translation` /
// `isometry3d`.
module shape

import volery.pkg.math
import volery.pkg.math.ops

const frac_pi_4 = f32(0.785398163397448309615660845819875721)

fn i3(x f32, y f32, z f32) math.Vec3A {
	return math.vec3a(x, y, z)
}

fn at(x f32, y f32, z f32) math.Isometry3d {
	return math.isometry3d_from_translation(i3(x, y, z))
}

// --- primitive_impls.rs ------------------------------------------------------------

// primitive_impls.rs:374
fn test_bounded3d_sphere() {
	sphere := Sphere{1.0}
	translation := i3(2.0, 1.0, 0.0)
	aabb := sphere.aabb_3d(at(2.0, 1.0, 0.0))
	assert aabb.min == i3(1.0, 0.0, -1.0)
	assert aabb.max == i3(3.0, 2.0, 1.0)
	bs := sphere.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == translation
	assert bs.radius() == 1.0
}

// primitive_impls.rs:388
fn test_bounded3d_plane() {
	translation := at(2.0, 1.0, 0.0)
	aabb1 := infinite_plane3d(math.vec3_x).aabb_3d(translation)
	assert aabb1.min == i3(2.0, -half_f32_max, -half_f32_max)
	assert aabb1.max == i3(2.0, half_f32_max, half_f32_max)
	aabb2 := infinite_plane3d(math.vec3_y).aabb_3d(translation)
	assert aabb2.min == i3(-half_f32_max, 1.0, -half_f32_max)
	assert aabb2.max == i3(half_f32_max, 1.0, half_f32_max)
	aabb3 := infinite_plane3d(math.vec3_z).aabb_3d(translation)
	assert aabb3.min == i3(-half_f32_max, -half_f32_max, 0.0)
	assert aabb3.max == i3(half_f32_max, half_f32_max, 0.0)
	aabb4 := infinite_plane3d(math.vec3_one).aabb_3d(translation)
	assert aabb4.min == math.vec3a_splat(-half_f32_max)
	assert aabb4.max == math.vec3a_splat(half_f32_max)
	bs := infinite_plane3d(math.vec3_y).bounding_sphere(translation)
	assert bs.center == i3(2.0, 1.0, 0.0)
	assert bs.radius() == half_f32_max
}

// primitive_impls.rs:413
fn test_bounded3d_line() {
	translation := at(2.0, 1.0, 0.0)
	aabb1 := Line3d{
		direction: math.dir3_y
	}.aabb_3d(translation)
	assert aabb1.min == i3(2.0, -half_f32_max, 0.0)
	assert aabb1.max == i3(2.0, half_f32_max, 0.0)
	aabb2 := Line3d{
		direction: math.dir3_x
	}.aabb_3d(translation)
	assert aabb2.min == i3(-half_f32_max, 1.0, 0.0)
	assert aabb2.max == i3(half_f32_max, 1.0, 0.0)
	aabb3 := Line3d{
		direction: math.dir3_z
	}.aabb_3d(translation)
	assert aabb3.min == i3(2.0, 1.0, -half_f32_max)
	assert aabb3.max == i3(2.0, 1.0, half_f32_max)
	aabb4 := Line3d{
		direction: math.dir3_from_xyz(1.0, 1.0, 1.0) or { panic(err) }
	}.aabb_3d(translation)
	assert aabb4.min == math.vec3a_splat(-half_f32_max)
	assert aabb4.max == math.vec3a_splat(half_f32_max)
	bs := Line3d{
		direction: math.dir3_y
	}.bounding_sphere(translation)
	assert bs.center == i3(2.0, 1.0, 0.0)
	assert bs.radius() == half_f32_max
}

// primitive_impls.rs:441
fn test_bounded3d_segment() {
	segment := segment3d(math.vec3(-1.0, -0.5, 0.0), math.vec3(1.0, 0.5, 0.0))
	translation := at(2.0, 1.0, 0.0)
	aabb := segment.aabb_3d(translation)
	assert aabb.min == i3(1.0, 0.5, 0.0)
	assert aabb.max == i3(3.0, 1.5, 0.0)
	bs := segment.bounding_sphere(translation)
	assert bs.center == i3(2.0, 1.0, 0.0)
	assert bs.radius() == ops.hypot(1.0, 0.5)
}

// primitive_impls.rs:455
fn test_bounded3d_polyline() {
	polyline := polyline3d([math.vec3_one, math.vec3(-1.0, 1.0, 1.0), math.vec3_neg_one,
		math.vec3(1.0, -1.0, -1.0)])
	translation := at(2.0, 1.0, 0.0)
	aabb := polyline.aabb_3d(translation)
	assert aabb.min == i3(1.0, 0.0, -1.0)
	assert aabb.max == i3(3.0, 2.0, 1.0)
	bs := polyline.bounding_sphere(translation)
	assert bs.center == i3(2.0, 1.0, 0.0)
	assert bs.radius() == ops.hypot(ops.hypot(1.0, 1.0), 1.0)
}

// primitive_impls.rs:477
fn test_bounded3d_cuboid() {
	c := cuboid(2.0, 1.0, 1.0)
	translation := i3(2.0, 1.0, 0.0)
	aabb := c.aabb_3d(math.isometry3d(translation, math.quat_from_rotation_z(frac_pi_4)))
	expected_half_size := i3(1.0606601, 1.0606601, 0.5)
	assert aabb.min == translation - expected_half_size
	assert aabb.max == translation + expected_half_size
	bs := c.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == translation
	assert bs.radius() == ops.hypot(ops.hypot(1.0, 0.5), 0.5)
}

// primitive_impls.rs:498
fn test_bounded3d_cylinder() {
	c := cylinder(0.5, 2.0)
	translation := i3(2.0, 1.0, 0.0)
	aabb := c.aabb_3d(at(2.0, 1.0, 0.0))
	assert aabb.min == translation - i3(0.5, 1.0, 0.5)
	assert aabb.max == translation + i3(0.5, 1.0, 0.5)
	bs := c.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == translation
	assert bs.radius() == ops.hypot(1.0, 0.5)
}

// primitive_impls.rs:518
fn test_bounded3d_capsule() {
	c := capsule3d(0.5, 2.0)
	translation := i3(2.0, 1.0, 0.0)
	aabb := c.aabb_3d(at(2.0, 1.0, 0.0))
	assert aabb.min == translation - i3(0.5, 1.5, 0.5)
	assert aabb.max == translation + i3(0.5, 1.5, 0.5)
	bs := c.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == translation
	assert bs.radius() == 1.5
}

// primitive_impls.rs:538
fn test_bounded3d_cone() {
	c := Cone{
		radius: 1.0
		height: 2.0
	}
	translation := i3(2.0, 1.0, 0.0)
	aabb := c.aabb_3d(at(2.0, 1.0, 0.0))
	assert aabb.min == i3(1.0, 0.0, -1.0)
	assert aabb.max == i3(3.0, 2.0, 1.0)
	bs := c.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == translation + math.vec3a_neg_y.mul_scalar(0.25)
	assert bs.radius() == 1.25
}

// primitive_impls.rs:558
fn test_bounded3d_conical_frustum() {
	f := ConicalFrustum{
		radius_top:    0.5
		radius_bottom: 1.0
		height:        2.0
	}
	translation := i3(2.0, 1.0, 0.0)
	aabb := f.aabb_3d(at(2.0, 1.0, 0.0))
	assert aabb.min == i3(1.0, 0.0, -1.0)
	assert aabb.max == i3(3.0, 2.0, 1.0)
	bs := f.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == translation + math.vec3a_neg_y.mul_scalar(0.1875)
	assert bs.radius() == 1.2884705
}

// primitive_impls.rs:579
fn test_bounded3d_wide_conical_frustum() {
	f := ConicalFrustum{
		radius_top:    0.5
		radius_bottom: 5.0
		height:        1.0
	}
	translation := i3(2.0, 1.0, 0.0)
	aabb := f.aabb_3d(at(2.0, 1.0, 0.0))
	assert aabb.min == i3(-3.0, 0.5, -5.0)
	assert aabb.max == i3(7.0, 1.5, 5.0)
	// For wide conical frusta the circumcenter can be outside the frustum,
	// so the center and radius are clamped to the longest side.
	bs := f.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == translation + math.vec3a_neg_y.mul_scalar(0.5)
	assert bs.radius() == 5.0
}

// primitive_impls.rs:602
fn test_bounded3d_torus() {
	t := Torus{
		minor_radius: 0.5
		major_radius: 1.0
	}
	aabb := t.aabb_3d(at(2.0, 1.0, 0.0))
	assert aabb.min == i3(0.5, 0.5, -1.5)
	assert aabb.max == i3(3.5, 1.5, 1.5)
	bs := t.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == i3(2.0, 1.0, 0.0)
	assert bs.radius() == 1.5
}

// primitive_impls.rs:619
fn test_bounded3d_triangle3d() {
	zero_degenerate_triangle := triangle3d(math.vec3_zero, math.vec3_zero, math.vec3_zero)
	br := zero_degenerate_triangle.aabb_3d(math.isometry3d_identity)
	assert br.center() == math.vec3a_zero, 'incorrect bounding box center'
	assert br.half_size() == math.vec3a_zero, 'incorrect bounding box half extents'
	bs := zero_degenerate_triangle.bounding_sphere(math.isometry3d_identity)
	assert bs.center == math.vec3a_zero, 'incorrect bounding sphere center'
	assert bs.sphere.radius == 0.0, 'incorrect bounding sphere radius'

	dup_degenerate_triangle := triangle3d(math.vec3_zero, math.vec3_x, math.vec3_x)
	bs2 := dup_degenerate_triangle.bounding_sphere(math.isometry3d_identity)
	assert bs2.center == i3(0.5, 0.0, 0.0), 'incorrect bounding sphere center'
	assert bs2.sphere.radius == 0.5, 'incorrect bounding sphere radius'
	br2 := dup_degenerate_triangle.aabb_3d(math.isometry3d_identity)
	assert br2.center() == i3(0.5, 0.0, 0.0), 'incorrect bounding box center'
	assert br2.half_size() == i3(0.5, 0.0, 0.0), 'incorrect bounding box half extents'

	collinear_degenerate_triangle := triangle3d(math.vec3_neg_x, math.vec3_zero, math.vec3_x)
	bs3 := collinear_degenerate_triangle.bounding_sphere(math.isometry3d_identity)
	assert bs3.center == math.vec3a_zero, 'incorrect bounding sphere center'
	assert bs3.sphere.radius == 1.0, 'incorrect bounding sphere radius'
	br3 := collinear_degenerate_triangle.aabb_3d(math.isometry3d_identity)
	assert br3.center() == math.vec3a_zero, 'incorrect bounding box center'
	assert br3.half_size() == i3(1.0, 0.0, 0.0), 'incorrect bounding box half extents'
}

// --- extrusion.rs ----------------------------------------------------------------

// extrusion.rs:264
fn test_extrusion_circle() {
	c := extrusion(circle(0.5), 2.0)
	translation := i3(2.0, 1.0, 0.0)
	aabb := c.aabb_3d(at(2.0, 1.0, 0.0))
	assert aabb.center() == translation
	assert aabb.half_size() == i3(0.5, 0.5, 1.0)
	bs := c.bounding_sphere(at(2.0, 1.0, 0.0))
	assert bs.center == translation
	assert bs.radius() == ops.hypot(1.0, 0.5)
}

// extrusion.rs:278
fn test_extrusion_ellipse() {
	e := extrusion(ellipse(2.0, 0.5), 4.0)
	translation := i3(3.0, 4.0, 5.0)
	rotation := math.quat_from_euler(.zyx, frac_pi_4, frac_pi_4, frac_pi_4)
	isometry := math.isometry3d(translation, rotation)
	aabb := e.aabb_3d(isometry)
	assert aabb.center() == translation
	assert aabb.half_size() == i3(2.709784, 1.3801551, 2.436141)
	bs := e.bounding_sphere(isometry)
	assert bs.center == translation
	assert bs.radius() == ops.sqrt(8.0)
}

// extrusion.rs:294
fn test_extrusion_line() {
	e := extrusion(Line2d{
		direction: math.dir2_y
	}, 4.0)
	translation := i3(3.0, 4.0, 5.0)
	isometry := math.isometry3d(translation, math.quat_from_rotation_y(frac_pi_4))
	aabb := e.aabb_3d(isometry)
	assert aabb.min == i3(1.5857864, math.f32_min / 2.0, 3.5857865)
	assert aabb.max == i3(4.4142136, math.f32_max / 2.0, 6.414213)
	bs := e.bounding_sphere(isometry)
	assert bs.center() == translation
	assert bs.radius() == half_f32_max
}

// extrusion.rs:315
fn test_extrusion_rectangle() {
	e := extrusion(rectangle(2.0, 1.0), 4.0)
	translation := i3(3.0, 4.0, 5.0)
	isometry := math.isometry3d(translation, math.quat_from_rotation_z(frac_pi_4))
	aabb := e.aabb_3d(isometry)
	assert aabb.center() == translation
	assert aabb.half_size() == i3(1.0606602, 1.0606602, 2.0)
	bs := e.bounding_sphere(isometry)
	assert bs.center == translation
	assert bs.radius() == 2.291288
}

// extrusion.rs:331
fn test_extrusion_segment() {
	e := extrusion(segment2d(math.vec2(0.0, -1.5), math.vec2(0.0, 1.5)), 4.0)
	translation := i3(3.0, 4.0, 5.0)
	isometry := math.isometry3d(translation, math.quat_from_rotation_x(frac_pi_4))
	aabb := e.aabb_3d(isometry)
	assert aabb.center() == translation
	assert aabb.half_size() == i3(0.0, 2.4748735, 2.4748735)
	bs := e.bounding_sphere(isometry)
	assert bs.center == translation
	assert bs.radius() == 2.5
}

// extrusion.rs:350
fn test_extrusion_polyline() {
	polyline := polyline2d([math.vec2_one, math.vec2(-1.0, 1.0), math.vec2_neg_one,
		math.vec2(1.0, -1.0)])
	e := extrusion(polyline, 3.0)
	translation := i3(3.0, 4.0, 5.0)
	isometry := math.isometry3d(translation, math.quat_from_rotation_x(frac_pi_4))
	aabb := e.aabb_3d(isometry)
	assert aabb.center() == translation
	assert aabb.half_size() == i3(1.0, 1.7677668, 1.7677668)
	bs := e.bounding_sphere(isometry)
	assert bs.center == translation
	assert bs.radius() == 2.0615528
}

// extrusion.rs:372
fn test_extrusion_triangle() {
	triangle := triangle2d(math.vec2(0.0, 1.0), math.vec2(-10.0, -1.0), math.vec2(10.0, -1.0))
	e := extrusion(triangle, 3.0)
	translation := i3(3.0, 4.0, 5.0)
	isometry := math.isometry3d(translation, math.quat_from_rotation_x(frac_pi_4))
	aabb := e.aabb_3d(isometry)
	assert aabb.center() == translation
	assert aabb.half_size() == i3(10.0, 1.7677668, 1.7677668)
	bs := e.bounding_sphere(isometry)
	assert bs.center == i3(3.0, 3.2928934, 4.2928934)
	assert bs.radius() == 10.111875
}

// extrusion.rs:396
fn test_extrusion_polygon() {
	p := polygon([math.vec2_one, math.vec2(-1.0, 1.0), math.vec2_neg_one, math.vec2(1.0, -1.0)])
	e := extrusion(p, 3.0)
	translation := i3(3.0, 4.0, 5.0)
	isometry := math.isometry3d(translation, math.quat_from_rotation_x(frac_pi_4))
	aabb := e.aabb_3d(isometry)
	assert aabb.center() == translation
	assert aabb.half_size() == i3(1.0, 1.7677668, 1.7677668)
	bs := e.bounding_sphere(isometry)
	assert bs.center == translation
	assert bs.radius() == 2.0615528
}

// extrusion.rs:418
fn test_extrusion_regular_polygon() {
	e := extrusion(regular_polygon(2.0, 7), 4.0)
	translation := i3(3.0, 4.0, 5.0)
	isometry := math.isometry3d(translation, math.quat_from_rotation_x(frac_pi_4))
	aabb := e.aabb_3d(isometry)
	assert aabb.center() == translation + i3(0.0, 0.0700254, 0.0700254)
	assert aabb.half_size() == i3(1.9498558, 2.7584014, 2.7584019)
	bs := e.bounding_sphere(isometry)
	assert bs.center == translation
	assert bs.radius() == ops.sqrt(8.0)
}

// extrusion.rs:440
fn test_extrusion_capsule() {
	e := extrusion(capsule2d(0.5, 2.0), 4.0)
	translation := i3(3.0, 4.0, 5.0)
	isometry := math.isometry3d(translation, math.quat_from_rotation_x(frac_pi_4))
	aabb := e.aabb_3d(isometry)
	assert aabb.center() == translation
	assert aabb.half_size() == i3(0.5, 2.4748735, 2.4748735)
	bs := e.bounding_sphere(isometry)
	assert bs.center == translation
	assert bs.radius() == 2.5
}

// --- beyond Bevy -----------------------------------------------------------------

// Every 3D primitive Bevy bounds, and extrusions, satisfy the Bounded3d
// interface.
fn test_bounded3d_interface() {
	shapes := [Bounded3d(Sphere{1.0}), infinite_plane3d(math.vec3_y), Line3d{
		direction: math.dir3_y
	}, segment3d(math.vec3_zero, math.vec3_x), polyline3d([math.vec3_zero, math.vec3_x]),
		cuboid(1.0, 1.0, 1.0), cylinder(1.0, 1.0), capsule3d(1.0, 1.0), Cone{}, ConicalFrustum{},
		Torus{}, triangle3d(math.vec3_zero, math.vec3_x, math.vec3_y), extrusion(circle(1.0), 1.0),
		extrusion(ring(circle(1.0), circle(0.5)), 1.0)]
	for s in shapes {
		b := s.aabb_3d(math.isometry3d_identity)
		sp := s.bounding_sphere(math.isometry3d_identity)
		assert b.min.cmple(b.max).all()
		assert sp.radius() >= 0
	}
}

// A ring's extrusion bounds are its outer shape's (Bevy's
// `impl BoundedExtrusion for Ring<T>`).
fn test_extrusion_ring_uses_outer_shape() {
	isometry := math.isometry3d(i3(1.0, 2.0, 3.0), math.quat_from_rotation_x(frac_pi_4))
	r := extrusion(ring(rectangle(2.0, 1.0), rectangle(1.0, 0.5)), 2.0)
	o := extrusion(rectangle(2.0, 1.0), 2.0)
	assert r.aabb_3d(isometry) == o.aabb_3d(isometry)
	assert r.bounding_sphere(isometry) == o.bounding_sphere(isometry)
}

// Bevy's default `extrusion_aabb_3d` (used by none of Bevy's own shapes,
// which all override it) agrees with the overrides it generalises.
fn test_extrusion_default_aabb_matches_overrides() {
	isometry := math.isometry3d(i3(3.0, 4.0, 5.0), math.quat_from_euler(.zyx, frac_pi_4,
		frac_pi_4, frac_pi_4))
	for shape in [Bounded2d(circle(0.5)), rectangle(2.0, 1.0),
		triangle2d(math.vec2(0.0, 1.0), math.vec2(-10.0, -1.0), math.vec2(10.0, -1.0))] {
		half_depth := f32(1.5)
		d := bounded_extrusion_aabb_3d(shape, half_depth, isometry)
		o := match shape {
			Circle { shape.extrusion_aabb_3d(half_depth, isometry) }
			Rectangle { shape.extrusion_aabb_3d(half_depth, isometry) }
			Triangle2d { shape.extrusion_aabb_3d(half_depth, isometry) }
			else { panic('unexpected shape') }
		}
		assert d.min.abs_diff_eq(o.min, 1e-5), '${d} vs ${o}'
		assert d.max.abs_diff_eq(o.max, 1e-5), '${d} vs ${o}'
	}
}

// An extrusion of a shape without extrusion bounds still compiles (Rust's
// trait bound is a run-time panic here); its measurements work.
fn test_extrusion_without_bounds_compiles() {
	e := extrusion(Annulus{}, 1.0)
	assert e.volume() > 0
}
