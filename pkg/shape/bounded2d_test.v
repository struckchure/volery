// Bevy 0.20 crates/bevy_shape/src/bounding/bounded2d/mod.rs tests
// (`aabb2d_tests` and `bounding_circle_tests`), with Bevy's names (prefixed
// by the module, as both modules reuse names), values and tolerances.
module shape

import volery.pkg.math
import volery.pkg.math.ops

fn bv2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

// relative_eq_v2 is `approx::assert_relative_eq!` on Vec2 with its defaults
// (epsilon and max_relative f32::EPSILON).
fn relative_eq_v2(a math.Vec2, b math.Vec2) bool {
	return rel_eq(a.x, b.x) && rel_eq(a.y, b.y)
}

fn rel_eq(a f32, b f32) bool {
	if a == b {
		return true
	}
	diff := ops.abs(a - b)
	if diff <= f32_epsilon {
		return true
	}
	return diff <= fmax(ops.abs(a), ops.abs(b)) * f32_epsilon
}

// --- aabb2d_tests ----------------------------------------------------------------

// mod.rs:276
fn test_aabb2d_center() {
	aabb := Aabb2d{
		min: bv2(-0.5, -1.0)
		max: bv2(1.0, 1.0)
	}
	assert (aabb.center() - bv2(0.25, 0.0)).length() < f32_epsilon
	aabb2 := Aabb2d{
		min: bv2(5.0, -10.0)
		max: bv2(10.0, -5.0)
	}
	assert (aabb2.center() - bv2(7.5, -7.5)).length() < f32_epsilon
}

// mod.rs:290
fn test_aabb2d_half_size() {
	aabb := Aabb2d{
		min: bv2(-0.5, -1.0)
		max: bv2(1.0, 1.0)
	}
	half_size := aabb.half_size()
	assert (half_size - bv2(0.75, 1.0)).length() < f32_epsilon
}

// mod.rs:300
fn test_aabb2d_area() {
	aabb := Aabb2d{
		min: bv2(-1.0, -1.0)
		max: bv2(1.0, 1.0)
	}
	assert ops.abs(aabb.visible_area() - 4.0) < f32_epsilon
	aabb2 := Aabb2d{
		min: bv2(0.0, 0.0)
		max: bv2(1.0, 0.5)
	}
	assert ops.abs(aabb2.visible_area() - 0.5) < f32_epsilon
}

// mod.rs:314
fn test_aabb2d_contains() {
	a := Aabb2d{
		min: bv2(-1.0, -1.0)
		max: bv2(1.0, 1.0)
	}
	b := Aabb2d{
		min: bv2(-2.0, -1.0)
		max: bv2(1.0, 1.0)
	}
	assert !a.contains(b)
	b2 := Aabb2d{
		min: bv2(-0.25, -0.8)
		max: bv2(1.0, 1.0)
	}
	assert a.contains(b2)
}

// mod.rs:332
fn test_aabb2d_merge() {
	a := Aabb2d{
		min: bv2(-1.0, -1.0)
		max: bv2(1.0, 0.5)
	}
	b := Aabb2d{
		min: bv2(-2.0, -0.5)
		max: bv2(0.75, 1.0)
	}
	merged := a.merge(b)
	assert (merged.min - bv2(-2.0, -1.0)).length() < f32_epsilon
	assert (merged.max - bv2(1.0, 1.0)).length() < f32_epsilon
	assert merged.contains(a)
	assert merged.contains(b)
	assert !a.contains(merged)
	assert !b.contains(merged)
}

// mod.rs:351
fn test_aabb2d_grow() {
	a := Aabb2d{
		min: bv2(-1.0, -1.0)
		max: bv2(1.0, 1.0)
	}
	padded := a.grow(math.vec2_one)
	assert (padded.min - bv2(-2.0, -2.0)).length() < f32_epsilon
	assert (padded.max - bv2(2.0, 2.0)).length() < f32_epsilon
	assert padded.contains(a)
	assert !a.contains(padded)
}

// mod.rs:364
fn test_aabb2d_shrink() {
	a := Aabb2d{
		min: bv2(-2.0, -2.0)
		max: bv2(2.0, 2.0)
	}
	shrunk := a.shrink(math.vec2_one)
	assert (shrunk.min - bv2(-1.0, -1.0)).length() < f32_epsilon
	assert (shrunk.max - bv2(1.0, 1.0)).length() < f32_epsilon
	assert a.contains(shrunk)
	assert !shrunk.contains(a)
}

// mod.rs:377
fn test_aabb2d_scale_around_center() {
	a := Aabb2d{
		min: math.vec2_neg_one
		max: math.vec2_one
	}
	scaled := a.scale_around_center(math.vec2_splat(2.0))
	assert (scaled.min - math.vec2_splat(-2.0)).length() < f32_epsilon
	assert (scaled.max - math.vec2_splat(2.0)).length() < f32_epsilon
	assert !a.contains(scaled)
	assert scaled.contains(a)
}

// mod.rs:390
fn test_aabb2d_rotate() {
	a := Aabb2d{
		min: bv2(-2.0, -2.0)
		max: bv2(2.0, 2.0)
	}
	rotated := a.rotated_by(math.rot2_radians(pi))
	assert relative_eq_v2(rotated.min, a.min)
	assert relative_eq_v2(rotated.max, a.max)
}

// mod.rs:401
fn test_aabb2d_transform() {
	a := Aabb2d{
		min: bv2(-2.0, -2.0)
		max: bv2(2.0, 2.0)
	}
	transformed := a.transformed_by(bv2(2.0, -2.0), math.rot2_radians(pi / 4.0))
	half_length := ops.hypot(2.0, 2.0)
	assert transformed.min == bv2(2.0 - half_length, -half_length - 2.0)
	assert transformed.max == bv2(2.0 + half_length, half_length - 2.0)
}

// mod.rs:419
fn test_aabb2d_closest_point() {
	aabb := Aabb2d{
		min: math.vec2_neg_one
		max: math.vec2_one
	}
	assert aabb.closest_point(math.vec2_x.mul_scalar(10.0)) == math.vec2_x
	assert aabb.closest_point(math.vec2_neg_one.mul_scalar(10.0)) == math.vec2_neg_one
	assert aabb.closest_point(bv2(0.25, 0.1)) == bv2(0.25, 0.1)
}

// mod.rs:433
fn test_aabb2d_intersect_aabb() {
	aabb := Aabb2d{
		min: math.vec2_neg_one
		max: math.vec2_one
	}
	assert aabb.intersects_aabb(aabb)
	assert aabb.intersects_aabb(Aabb2d{
		min: bv2(0.5, 0.5)
		max: bv2(2.0, 2.0)
	})
	assert aabb.intersects_aabb(Aabb2d{
		min: bv2(-2.0, -2.0)
		max: bv2(-0.5, -0.5)
	})
	assert !aabb.intersects_aabb(Aabb2d{
		min: bv2(1.1, 0.0)
		max: bv2(2.0, 0.5)
	})
}

// mod.rs:454
fn test_aabb2d_intersect_bounding_circle() {
	aabb := Aabb2d{
		min: math.vec2_neg_one
		max: math.vec2_one
	}
	assert aabb.intersects_circle(bounding_circle(math.vec2_zero, 1.0))
	assert aabb.intersects_circle(bounding_circle(math.vec2_one.mul_scalar(1.5), 1.0))
	assert aabb.intersects_circle(bounding_circle(math.vec2_neg_one.mul_scalar(1.5), 1.0))
	assert !aabb.intersects_circle(bounding_circle(math.vec2_one.mul_scalar(1.75), 1.0))
}

// --- bounding_circle_tests -------------------------------------------------------

// mod.rs:642
fn test_bounding_circle_area() {
	circle := bounding_circle(math.vec2_one, 5.0)
	// Since this number is messy we check it with a higher threshold.
	assert ops.abs(circle.visible_area() - 78.5398) < 0.001
}

// mod.rs:649
fn test_bounding_circle_contains() {
	a := bounding_circle(math.vec2_one, 5.0)
	b := bounding_circle(bv2(5.5, 1.0), 1.0)
	assert !a.contains(b)
	b2 := bounding_circle(bv2(1.0, -3.5), 0.5)
	assert a.contains(b2)
}

// mod.rs:658
fn test_bounding_circle_contains_identical() {
	a := bounding_circle(math.vec2_one, 5.0)
	assert a.contains(a)
}

// mod.rs:664
fn test_bounding_circle_merge() {
	// Circles that don't contain each other: a center that contains both.
	a := bounding_circle(math.vec2_one, 5.0)
	b := bounding_circle(bv2(1.0, -4.0), 1.0)
	merged := a.merge(b)
	assert (merged.center - bv2(1.0, 0.5)).length() < f32_epsilon
	assert ops.abs(merged.radius() - 5.5) < f32_epsilon
	assert merged.contains(a)
	assert merged.contains(b)
	assert !a.contains(merged)
	assert !b.contains(merged)

	// One circle contains the other: the bigger one.
	b2 := bounding_circle(math.vec2_zero, 3.0)
	assert a.contains(b2)
	merged2 := a.merge(b2)
	assert merged2.center == a.center
	assert merged2.radius() == a.radius()

	// Same center: the bigger radius.
	b3 := bounding_circle(math.vec2_one, 6.0)
	merged3 := a.merge(b3)
	assert merged3.center == a.center
	assert merged3.radius() == b3.radius()
}

// mod.rs:692
fn test_bounding_circle_merge_identical() {
	a := bounding_circle(math.vec2_one, 5.0)
	merged := a.merge(a)
	assert merged.center == a.center
	assert merged.radius() == a.radius()
}

// mod.rs:700
fn test_bounding_circle_grow() {
	a := bounding_circle(math.vec2_one, 5.0)
	padded := a.grow(1.25)
	assert ops.abs(padded.radius() - 6.25) < f32_epsilon
	assert padded.contains(a)
	assert !a.contains(padded)
}

// mod.rs:709
fn test_bounding_circle_shrink() {
	a := bounding_circle(math.vec2_one, 5.0)
	shrunk := a.shrink(0.5)
	assert ops.abs(shrunk.radius() - 4.5) < f32_epsilon
	assert a.contains(shrunk)
	assert !shrunk.contains(a)
}

// mod.rs:718
fn test_bounding_circle_scale_around_center() {
	a := bounding_circle(math.vec2_one, 5.0)
	scaled := a.scale_around_center(2.0)
	assert ops.abs(scaled.radius() - 10.0) < f32_epsilon
	assert !a.contains(scaled)
	assert scaled.contains(a)
}

// mod.rs:727
fn test_bounding_circle_transform() {
	a := bounding_circle(math.vec2_one, 5.0)
	transformed := a.transformed_by(bv2(2.0, -2.0), math.rot2_radians(pi / 4.0))
	assert transformed.center == bv2(2.0, sqrt_2 - 2.0)
	assert transformed.radius() == 5.0
}

// mod.rs:738
fn test_bounding_circle_closest_point() {
	circle := bounding_circle(math.vec2_zero, 1.0)
	assert circle.closest_point(math.vec2_x.mul_scalar(10.0)) == math.vec2_x
	assert circle.closest_point(math.vec2_neg_one.mul_scalar(10.0)) == math.vec2_neg_one.normalize()
	assert circle.closest_point(bv2(0.25, 0.1)) == bv2(0.25, 0.1)
}

// mod.rs:752
fn test_bounding_circle_intersect_bounding_circle() {
	circle := bounding_circle(math.vec2_zero, 1.0)
	assert circle.intersects_circle(bounding_circle(math.vec2_zero, 1.0))
	assert circle.intersects_circle(bounding_circle(math.vec2_one.mul_scalar(1.25), 1.0))
	assert circle.intersects_circle(bounding_circle(math.vec2_neg_one.mul_scalar(1.25),
		1.0))
	assert !circle.intersects_circle(bounding_circle(math.vec2_one.mul_scalar(1.5), 1.0))
}

// --- our own -------------------------------------------------------------------

// The `BoundingVolume` methods Bevy's tests do not reach, and the
// conversions between the two volumes.
fn test_bounded2d_volume_methods_not_in_upstream_tests() {
	mut a := aabb2d(bv2(1.0, 2.0), bv2(3.0, 4.0))
	assert a.min == bv2(-2.0, -2.0) && a.max == bv2(4.0, 6.0)
	assert a.translated_by(bv2(1.0, 1.0)) == Aabb2d{
		min: bv2(-1.0, -1.0)
		max: bv2(5.0, 7.0)
	}
	a.translate_by(bv2(-1.0, -2.0))
	assert a.center() == math.vec2_zero
	// A quarter turn swaps the half-extents.
	r := a.rotated_by(math.rot2_radians(frac_pi_2))
	assert abs_close2(r.half_size(), bv2(4.0, 3.0))
	// The bounding circle of a 6 x 8 box has radius 5.
	bc := a.bounding_circle()
	assert bc.center == math.vec2_zero && bc.radius() == 5.0
	assert bc.aabb_2d() == Aabb2d{
		min: bv2(-5.0, -5.0)
		max: bv2(5.0, 5.0)
	}
	assert bc.half_size() == 5.0
	assert bc.intersects_aabb(a)
	mut c := bounding_circle(bv2(1.0, 0.0), 2.0)
	c.rotate_by(math.rot2_radians(pi))
	assert abs_close2(c.center, bv2(-1.0, 0.0))
	assert c.translated_by(bv2(1.0, 0.0)).center == bv2(0.0, c.center.y)
	// Point clouds: the box is exact, the circle is centered on the mean.
	points := [bv2(0.0, 0.0), bv2(2.0, 0.0), bv2(2.0, 2.0), bv2(0.0, 2.0)]
	box := aabb2d_from_point_cloud(math.isometry2d_from_translation(bv2(1.0, 1.0)), points)
	assert box.min == bv2(1.0, 1.0) && box.max == bv2(3.0, 3.0)
	circ := bounding_circle_from_point_cloud(math.isometry2d_identity, points)
	assert circ.center == bv2(1.0, 1.0) && circ.radius() == sqrt_2
}

fn abs_close2(a math.Vec2, b math.Vec2) bool {
	return ops.abs(a.x - b.x) <= 1e-6 && ops.abs(a.y - b.y) <= 1e-6
}

// BoundingCircle has Bevy's `center()` as well as the field.
fn test_bounding_circle_center_method_matches_field() {
	c := bounding_circle(bv2(3.0, -1.0), 2.0)
	assert c.center() == c.center
	assert c.center() == bv2(3.0, -1.0)
}
