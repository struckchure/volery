// Bevy 0.20 crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs
// tests, with Bevy's names (prefixed `bounded2d_`, as dim2_test.v uses the
// primitive names), values and tolerances. `assert_abs_diff_eq!`'s default
// epsilon is f32::EPSILON.
module shape

import volery.pkg.math
import volery.pkg.math.ops

const frac_pi_4 = pi / f32(4.0)
const frac_pi_6 = pi / f32(6.0)

fn iv2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

fn abs_eq(a f32, b f32) bool {
	return a == b || ops.abs(a - b) <= f32_epsilon
}

fn abs_eq2(a math.Vec2, b math.Vec2) bool {
	return abs_eq(a.x, b.x) && abs_eq(a.y, b.y)
}

fn iso_at(x f32, y f32) math.Isometry2d {
	return math.isometry2d_from_translation(iv2(x, y))
}

// primitive_impls.rs:456
fn test_bounded2d_circle() {
	c := Circle{
		radius: 1.0
	}
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := c.aabb_2d(isometry)
	assert aabb.min == iv2(1.0, 0.0)
	assert aabb.max == iv2(3.0, 2.0)

	bc := c.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == 1.0
}

struct ArcBoundsCase {
	name                   string
	arc                    Arc2d
	translation            math.Vec2
	rotation               f32
	aabb_min               math.Vec2
	aabb_max               math.Vec2
	bounding_circle_center math.Vec2
	bounding_circle_radius f32
}

fn (c ArcBoundsCase) isometry() math.Isometry2d {
	return math.isometry2d(c.translation, math.rot2_radians(c.rotation))
}

// primitive_impls.rs:472 (arcs and circular segments share test cases)
fn test_bounded2d_arc_and_segment() {
	// The apothem of an arc covering 1/6th of a circle.
	apothem := ops.sqrt(3.0) / 2.0
	mut tests := []ArcBoundsCase{}
	tests << ArcBoundsCase{'1/6th circle untransformed', arc2d_from_radians(1.0, frac_pi_3), math.vec2_zero, 0.0, iv2(-0.5, apothem), iv2(0.5, 1.0), iv2(0.0, apothem), 0.5}
	tests << ArcBoundsCase{'1/6th circle with radius 0.5', arc2d_from_radians(0.5, frac_pi_3), math.vec2_zero, 0.0, iv2(-0.25, apothem / 2.0), iv2(0.25, 0.5), iv2(0.0,
		apothem / 2.0), 0.25}
	tests << ArcBoundsCase{'1/6th circle with radius 2.0', arc2d_from_radians(2.0, frac_pi_3), math.vec2_zero, 0.0, iv2(-1.0, 2.0 * apothem), iv2(1.0, 2.0), iv2(0.0,
		2.0 * apothem), 1.0}
	tests << ArcBoundsCase{'1/6th circle translated', arc2d_from_radians(1.0, frac_pi_3), iv2(2.0, 3.0), 0.0, iv2(1.5, 3.0 + apothem), iv2(2.5, 4.0), iv2(2.0,
		3.0 + apothem), 0.5}
	// Rotate left by 1/12 of a circle, so the right endpoint is on the y-axis.
	tests << ArcBoundsCase{'1/6th circle rotated', arc2d_from_radians(1.0, frac_pi_3), math.vec2_zero, frac_pi_6, iv2(-apothem, 0.5), iv2(0.0, 1.0), iv2(-apothem / 2.0,
		ops.squared(apothem)), 0.5}
	// Rotate right by 1/8 of a circle: endpoints on the axes.
	tests << ArcBoundsCase{'1/4er circle rotated to be axis-aligned', arc2d_from_radians(1.0, frac_pi_2), math.vec2_zero, -frac_pi_4, math.vec2_zero, math.vec2_splat(1.0), math.vec2_splat(0.5), ops.sqrt(2.0) / 2.0}
	tests << ArcBoundsCase{'5/6th circle untransformed', arc2d_from_radians(1.0, 5.0 * frac_pi_3), math.vec2_zero, 0.0, iv2(-1.0, -apothem), iv2(1.0, 1.0), math.vec2_zero, 1.0}
	tests << ArcBoundsCase{'5/6th circle translated', arc2d_from_radians(1.0, 5.0 * frac_pi_3), iv2(2.0, 3.0), 0.0, iv2(1.0, 3.0 - apothem), iv2(3.0, 4.0), iv2(2.0,
		3.0), 1.0}
	// Rotate left by 1/12 of a circle, so the left endpoint is on the y-axis.
	tests << ArcBoundsCase{'5/6th circle rotated', arc2d_from_radians(1.0, 5.0 * frac_pi_3), math.vec2_zero, frac_pi_6, iv2(-1.0, -1.0), iv2(1.0, 1.0), math.vec2_zero, 1.0}

	for t in tests {
		segment := circular_segment_from_arc(t.arc)

		arc_aabb := t.arc.aabb_2d(t.isometry())
		assert abs_eq2(t.aabb_min, arc_aabb.min), t.name
		assert abs_eq2(t.aabb_max, arc_aabb.max), t.name
		segment_aabb := segment.aabb_2d(t.isometry())
		assert abs_eq2(t.aabb_min, segment_aabb.min), t.name
		assert abs_eq2(t.aabb_max, segment_aabb.max), t.name

		arc_bc := t.arc.bounding_circle(t.isometry())
		assert abs_eq2(t.bounding_circle_center, arc_bc.center), t.name
		assert abs_eq(t.bounding_circle_radius, arc_bc.radius()), t.name
		segment_bc := segment.bounding_circle(t.isometry())
		assert abs_eq2(t.bounding_circle_center, segment_bc.center), t.name
		assert abs_eq(t.bounding_circle_radius, segment_bc.radius()), t.name
	}
}

// primitive_impls.rs:625
fn test_bounded2d_circular_sector() {
	apothem := ops.sqrt(3.0) / 2.0
	inv_sqrt_3 := f32(1.0) / ops.sqrt(3.0)
	mut tests := []ArcBoundsCase{}
	// A minor sector whose bounding circle is not the circumcircle of the
	// endpoints and center.
	tests << ArcBoundsCase{'1/3rd circle', arc2d_from_radians(1.0, tau / 3.0), math.vec2_zero, 0.0, iv2(-apothem, 0.0), iv2(apothem, 1.0), iv2(0.0, 0.5), apothem}
	// The rest as for arc_and_segment. The bounding circle is the
	// circumcircle of an equilateral triangle of side 1: radius 1/sqrt(3).
	tests << ArcBoundsCase{'1/6th circle untransformed', arc2d_from_radians(1.0, frac_pi_3), math.vec2_zero, 0.0, iv2(-0.5, 0.0), iv2(0.5, 1.0), iv2(0.0, inv_sqrt_3), inv_sqrt_3}
	tests << ArcBoundsCase{'1/6th circle with radius 0.5', arc2d_from_radians(0.5, frac_pi_3), math.vec2_zero, 0.0, iv2(-0.25, 0.0), iv2(0.25, 0.5), iv2(0.0,
		inv_sqrt_3 / 2.0), inv_sqrt_3 / 2.0}
	tests << ArcBoundsCase{'1/6th circle with radius 2.0', arc2d_from_radians(2.0, frac_pi_3), math.vec2_zero, 0.0, iv2(-1.0, 0.0), iv2(1.0, 2.0), iv2(0.0,
		2.0 * inv_sqrt_3), 2.0 * inv_sqrt_3}
	tests << ArcBoundsCase{'1/6th circle translated', arc2d_from_radians(1.0, frac_pi_3), iv2(2.0, 3.0), 0.0, iv2(1.5, 3.0), iv2(2.5, 4.0), iv2(2.0, 3.0 + inv_sqrt_3), inv_sqrt_3}
	tests << ArcBoundsCase{'1/6th circle rotated', arc2d_from_radians(1.0, frac_pi_3), math.vec2_zero, frac_pi_6, iv2(-apothem, 0.0), iv2(0.0, 1.0), iv2(-inv_sqrt_3 / 2.0,
		0.5), inv_sqrt_3}
	tests << ArcBoundsCase{'1/4er circle rotated to be axis-aligned', arc2d_from_radians(1.0, frac_pi_2), math.vec2_zero, -frac_pi_4, math.vec2_zero, math.vec2_splat(1.0), math.vec2_splat(0.5), ops.sqrt(2.0) / 2.0}
	tests << ArcBoundsCase{'5/6th circle untransformed', arc2d_from_radians(1.0, 5.0 * frac_pi_3), math.vec2_zero, 0.0, iv2(-1.0, -apothem), iv2(1.0, 1.0), math.vec2_zero, 1.0}
	tests << ArcBoundsCase{'5/6th circle translated', arc2d_from_radians(1.0, 5.0 * frac_pi_3), iv2(2.0, 3.0), 0.0, iv2(1.0, 3.0 - apothem), iv2(3.0, 4.0), iv2(2.0,
		3.0), 1.0}
	tests << ArcBoundsCase{'5/6th circle rotated', arc2d_from_radians(1.0, 5.0 * frac_pi_3), math.vec2_zero, frac_pi_6, iv2(-1.0, -1.0), iv2(1.0, 1.0), math.vec2_zero, 1.0}

	for t in tests {
		sector := circular_sector_from_arc(t.arc)

		aabb := sector.aabb_2d(t.isometry())
		assert abs_eq2(t.aabb_min, aabb.min), t.name
		assert abs_eq2(t.aabb_max, aabb.max), t.name

		bc := sector.bounding_circle(t.isometry())
		assert abs_eq2(t.bounding_circle_center, bc.center), t.name
		assert abs_eq(t.bounding_circle_radius, bc.radius()), t.name
	}
}

// primitive_impls.rs:773
fn test_bounded2d_ellipse() {
	e := ellipse(1.0, 0.5)
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := e.aabb_2d(isometry)
	assert aabb.min == iv2(1.0, 0.5)
	assert aabb.max == iv2(3.0, 1.5)

	bc := e.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == 1.0
}

// primitive_impls.rs:788
fn test_bounded2d_annulus() {
	a := annulus(1.0, 2.0)
	translation := iv2(2.0, 1.0)
	rotation := math.rot2_radians(1.0)
	isometry := math.isometry2d(translation, rotation)

	aabb := a.aabb_2d(isometry)
	assert aabb.min == iv2(0.0, -1.0)
	assert aabb.max == iv2(4.0, 3.0)

	bc := a.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == 2.0
}

// primitive_impls.rs:804
fn test_bounded2d_rhombus() {
	r := rhombus(2.0, 1.0)
	translation := iv2(2.0, 1.0)
	rotation := math.rot2_radians(frac_pi_4)
	isometry := math.isometry2d(translation, rotation)

	aabb := r.aabb_2d(isometry)
	assert aabb.min == iv2(1.2928932, 0.29289323)
	assert aabb.max == iv2(2.7071068, 1.7071068)

	bc := r.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == 1.0

	r0 := rhombus(0.0, 0.0)
	translation0 := iv2(0.0, 0.0)
	isometry0 := math.isometry2d(translation0, rotation)

	aabb0 := r0.aabb_2d(isometry0)
	assert aabb0.min == iv2(0.0, 0.0)
	assert aabb0.max == iv2(0.0, 0.0)

	bc0 := r0.bounding_circle(isometry0)
	assert bc0.center == translation0
	assert bc0.radius() == 0.0
}

// primitive_impls.rs:832
fn test_bounded2d_plane() {
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb1 := plane2d(math.vec2_x).aabb_2d(isometry)
	assert aabb1.min == iv2(2.0, -math.f32_max / 2.0)
	assert aabb1.max == iv2(2.0, math.f32_max / 2.0)

	aabb2 := plane2d(math.vec2_y).aabb_2d(isometry)
	assert aabb2.min == iv2(-math.f32_max / 2.0, 1.0)
	assert aabb2.max == iv2(math.f32_max / 2.0, 1.0)

	aabb3 := plane2d(math.vec2_one).aabb_2d(isometry)
	assert aabb3.min == iv2(-math.f32_max / 2.0, -math.f32_max / 2.0)
	assert aabb3.max == iv2(math.f32_max / 2.0, math.f32_max / 2.0)

	bc := plane2d(math.vec2_y).bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == math.f32_max / 2.0
}

// primitive_impls.rs:854
fn test_bounded2d_line() {
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb1 := Line2d{
		direction: math.dir2_y
	}.aabb_2d(isometry)
	assert aabb1.min == iv2(2.0, -math.f32_max / 2.0)
	assert aabb1.max == iv2(2.0, math.f32_max / 2.0)

	aabb2 := Line2d{
		direction: math.dir2_x
	}.aabb_2d(isometry)
	assert aabb2.min == iv2(-math.f32_max / 2.0, 1.0)
	assert aabb2.max == iv2(math.f32_max / 2.0, 1.0)

	aabb3 := Line2d{
		direction: math.dir2_from_xy(1.0, 1.0) or { panic(err) }
	}.aabb_2d(isometry)
	assert aabb3.min == iv2(-math.f32_max / 2.0, -math.f32_max / 2.0)
	assert aabb3.max == iv2(math.f32_max / 2.0, math.f32_max / 2.0)

	bc := Line2d{
		direction: math.dir2_y
	}.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == math.f32_max / 2.0
}

// primitive_impls.rs:879
fn test_bounded2d_segment() {
	s := segment2d(iv2(-1.0, -0.5), iv2(1.0, 0.5))
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := s.aabb_2d(isometry)
	assert aabb.min == iv2(1.0, 0.5)
	assert aabb.max == iv2(3.0, 1.5)

	bc := s.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == ops.hypot(1.0, 0.5)
}

// primitive_impls.rs:894
fn test_bounded2d_polyline() {
	p := polyline2d([math.vec2_one, iv2(-1.0, 1.0), math.vec2_neg_one, iv2(1.0, -1.0)])
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := p.aabb_2d(isometry)
	assert aabb.min == iv2(1.0, 0.0)
	assert aabb.max == iv2(3.0, 2.0)

	bc := p.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == sqrt_2
}

// primitive_impls.rs:914
fn test_bounded2d_acute_triangle() {
	acute_triangle := triangle2d(iv2(0.0, 1.0), math.vec2_neg_one, iv2(1.0, -1.0))
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := acute_triangle.aabb_2d(isometry)
	assert aabb.min == iv2(1.0, 0.0)
	assert aabb.max == iv2(3.0, 2.0)

	// For acute triangles, the center is the circumcenter.
	circ, circumcenter := acute_triangle.circumcircle()
	bc := acute_triangle.bounding_circle(isometry)
	assert bc.center == circumcenter + translation
	assert bc.radius() == circ.radius
}

// primitive_impls.rs:932
fn test_bounded2d_obtuse_triangle() {
	obtuse_triangle := triangle2d(iv2(0.0, 1.0), iv2(-10.0, -1.0), iv2(10.0, -1.0))
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := obtuse_triangle.aabb_2d(isometry)
	assert aabb.min == iv2(-8.0, 0.0)
	assert aabb.max == iv2(12.0, 2.0)

	// For obtuse and right triangles, the center is the midpoint of the
	// longest side (the bounding circle's diameter).
	bc := obtuse_triangle.bounding_circle(isometry)
	assert bc.center == translation - math.vec2_y
	assert bc.radius() == 10.0
}

// primitive_impls.rs:952
fn test_bounded2d_rectangle() {
	r := rectangle(2.0, 1.0)
	translation := iv2(2.0, 1.0)

	aabb := r.aabb_2d(math.isometry2d(translation, math.rot2_radians(frac_pi_4)))
	expected_half_size := math.vec2_splat(1.0606601)
	assert aabb.min == translation - expected_half_size
	assert aabb.max == translation + expected_half_size

	bc := r.bounding_circle(math.isometry2d_from_translation(translation))
	assert bc.center == translation
	assert bc.radius() == ops.hypot(1.0, 0.5)
}

// primitive_impls.rs:967
fn test_bounded2d_polygon() {
	p := polygon([math.vec2_one, iv2(-1.0, 1.0), math.vec2_neg_one, iv2(1.0, -1.0)])
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := p.aabb_2d(isometry)
	assert aabb.min == iv2(1.0, 0.0)
	assert aabb.max == iv2(3.0, 2.0)

	bc := p.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == sqrt_2
}

// primitive_impls.rs:987
fn test_bounded2d_regular_polygon() {
	rp := regular_polygon(1.0, 5)
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := rp.aabb_2d(isometry)
	assert (aabb.min - (translation - iv2(0.9510565, 0.8090169))).length() < 1e-6
	assert (aabb.max - (translation + iv2(0.9510565, 1.0))).length() < 1e-6

	bc := rp.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == 1.0
}

// primitive_impls.rs:1002
fn test_bounded2d_capsule() {
	c := capsule2d(0.5, 2.0)
	translation := iv2(2.0, 1.0)
	isometry := math.isometry2d_from_translation(translation)

	aabb := c.aabb_2d(isometry)
	assert aabb.min == translation - iv2(0.5, 1.5)
	assert aabb.max == translation + iv2(0.5, 1.5)

	bc := c.bounding_circle(isometry)
	assert bc.center == translation
	assert bc.radius() == 1.5
}

// --- our own -------------------------------------------------------------------

// Every 2D primitive satisfies the Bounded2d interface (Bevy implements
// `Bounded2d` for all of them), and the shapes Bevy's tests skip agree with
// their definitions.
fn test_bounded2d_interface_covers_every_primitive() {
	cp := convex_polygon([iv2(0.0, 0.0), iv2(2.0, 0.0), iv2(2.0, 2.0), iv2(0.0, 2.0)]) or {
		panic(err)
	}
	mut shapes := []Bounded2d{}
	shapes << Circle{}
	shapes << Arc2d{}
	shapes << CircularSector{}
	shapes << CircularSegment{}
	shapes << Ellipse{}
	shapes << Annulus{}
	shapes << Rhombus{}
	shapes << Plane2d{}
	shapes << Line2d{
		direction: math.dir2_x
	}
	shapes << Segment2d{}
	shapes << Polyline2d{}
	shapes << Triangle2d{}
	shapes << Rectangle{}
	shapes << polygon([iv2(0.0, 0.0), iv2(1.0, 0.0), iv2(0.0, 1.0)])
	shapes << cp
	shapes << RegularPolygon{}
	shapes << Capsule2d{}
	shapes << Circle{}.to_ring(0.1)
	iso := iso_at(1.0, 2.0)
	for s in shapes {
		aabb := s.aabb_2d(iso)
		bc := s.bounding_circle(iso)
		assert aabb.min.x <= aabb.max.x && aabb.min.y <= aabb.max.y
		assert bc.radius() >= 0
	}
	// ConvexPolygon: the box of its vertices.
	cb := cp.aabb_2d(iso)
	assert cb.min == iv2(1.0, 2.0) && cb.max == iv2(3.0, 4.0)
	assert cp.bounding_circle(iso).center == iv2(2.0, 3.0)
	// A ring is bounded by its outer shape.
	ring := Circle{
		radius: 2.0
	}.to_ring(0.5)
	assert ring.aabb_2d(iso) == Circle{
		radius: 2.0
	}.aabb_2d(iso)
	// A sector or arc of at least a whole circle has the circle's box.
	full := arc2d(1.0, pi)
	assert full.aabb_2d(iso) == circle(1.0).aabb_2d(iso)
	assert circular_sector_from_arc(full).aabb_2d(iso) == circle(1.0).aabb_2d(iso)
	// Bevy compares the rotated normal exactly: a quarter turn of +Y is not
	// exactly -X in f32 (cos(π/2) ≠ 0), so the box is unbounded both ways.
	quarter := math.isometry2d(math.vec2_zero, math.rot2_radians(frac_pi_2))
	assert plane2d(math.vec2_y).aabb_2d(quarter).max == math.vec2_splat(half_f32_max)
}
