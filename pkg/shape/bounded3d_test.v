// Bevy 0.20 crates/bevy_shape/src/bounding/bounded3d/mod.rs tests
// (`aabb3d_tests` and `bounding_sphere_tests`), with Bevy's names (prefixed
// by the module, as both modules reuse names), values and tolerances.
module shape

import volery.pkg.math
import volery.pkg.math.ops

fn a3(x f32, y f32, z f32) math.Vec3A {
	return math.vec3a(x, y, z)
}

// rel_eq3 is `approx::assert_relative_eq!` on f32 with its defaults (epsilon
// and max_relative f32::EPSILON).
fn rel_eq3(a f32, b f32) bool {
	if a == b {
		return true
	}
	diff := ops.abs(a - b)
	if diff <= f32_epsilon {
		return true
	}
	return diff <= fmax(ops.abs(a), ops.abs(b)) * f32_epsilon
}

fn relative_eq_a3(a math.Vec3A, b math.Vec3A) bool {
	return rel_eq3(a.x, b.x) && rel_eq3(a.y, b.y) && rel_eq3(a.z, b.z)
}

fn translation_iso(x f32, y f32, z f32) math.Isometry3d {
	return math.isometry3d_from_translation(a3(x, y, z))
}

// --- aabb3d_tests ----------------------------------------------------------------

// mod.rs:300
fn test_aabb3d_center() {
	aabb := Aabb3d{
		min: a3(-0.5, -1.0, -0.5)
		max: a3(1.0, 1.0, 2.0)
	}
	assert (aabb.center() - a3(0.25, 0.0, 0.75)).length() < f32_epsilon
	aabb2 := Aabb3d{
		min: a3(5.0, 5.0, -10.0)
		max: a3(10.0, 10.0, -5.0)
	}
	assert (aabb2.center() - a3(7.5, 7.5, -7.5)).length() < f32_epsilon
}

// mod.rs:314
fn test_aabb3d_half_size() {
	aabb := Aabb3d{
		min: a3(-0.5, -1.0, -0.5)
		max: a3(1.0, 1.0, 2.0)
	}
	assert (aabb.half_size() - a3(0.75, 1.0, 1.25)).length() < f32_epsilon
}

// mod.rs:323
fn test_aabb3d_area() {
	aabb := Aabb3d{
		min: a3(-1.0, -1.0, -1.0)
		max: a3(1.0, 1.0, 1.0)
	}
	assert ops.abs(aabb.visible_area() - 12.0) < f32_epsilon
	aabb2 := Aabb3d{
		min: a3(0.0, 0.0, 0.0)
		max: a3(1.0, 0.5, 0.25)
	}
	assert ops.abs(aabb2.visible_area() - 0.875) < f32_epsilon
}

// mod.rs:337
fn test_aabb3d_contains() {
	a := Aabb3d{
		min: a3(-1.0, -1.0, -1.0)
		max: a3(1.0, 1.0, 1.0)
	}
	b := Aabb3d{
		min: a3(-2.0, -1.0, -1.0)
		max: a3(1.0, 1.0, 1.0)
	}
	assert !a.contains(b)
	b2 := Aabb3d{
		min: a3(-0.25, -0.8, -0.9)
		max: a3(1.0, 1.0, 0.9)
	}
	assert a.contains(b2)
}

// mod.rs:355
fn test_aabb3d_merge() {
	a := Aabb3d{
		min: a3(-1.0, -1.0, -1.0)
		max: a3(1.0, 0.5, 1.0)
	}
	b := Aabb3d{
		min: a3(-2.0, -0.5, -0.0)
		max: a3(0.75, 1.0, 2.0)
	}
	merged := a.merge(b)
	assert (merged.min - a3(-2.0, -1.0, -1.0)).length() < f32_epsilon
	assert (merged.max - a3(1.0, 1.0, 2.0)).length() < f32_epsilon
	assert merged.contains(a)
	assert merged.contains(b)
	assert !a.contains(merged)
	assert !b.contains(merged)
}

// mod.rs:374
fn test_aabb3d_grow() {
	a := Aabb3d{
		min: a3(-1.0, -1.0, -1.0)
		max: a3(1.0, 1.0, 1.0)
	}
	padded := a.grow(math.vec3a_one)
	assert (padded.min - a3(-2.0, -2.0, -2.0)).length() < f32_epsilon
	assert (padded.max - a3(2.0, 2.0, 2.0)).length() < f32_epsilon
	assert padded.contains(a)
	assert !a.contains(padded)
}

// mod.rs:387
fn test_aabb3d_shrink() {
	a := Aabb3d{
		min: a3(-2.0, -2.0, -2.0)
		max: a3(2.0, 2.0, 2.0)
	}
	shrunk := a.shrink(math.vec3a_one)
	assert (shrunk.min - a3(-1.0, -1.0, -1.0)).length() < f32_epsilon
	assert (shrunk.max - a3(1.0, 1.0, 1.0)).length() < f32_epsilon
	assert a.contains(shrunk)
	assert !shrunk.contains(a)
}

// mod.rs:400
fn test_aabb3d_scale_around_center() {
	a := Aabb3d{
		min: math.vec3a_neg_one
		max: math.vec3a_one
	}
	scaled := a.scale_around_center(math.vec3a_splat(2.0))
	assert (scaled.min - math.vec3a_splat(-2.0)).length() < f32_epsilon
	assert (scaled.max - math.vec3a_splat(2.0)).length() < f32_epsilon
	assert !a.contains(scaled)
	assert scaled.contains(a)
}

// mod.rs:413
fn test_aabb3d_rotate() {
	a := Aabb3d{
		min: a3(-2.0, -2.0, -2.0)
		max: a3(2.0, 2.0, 2.0)
	}
	rotation := math.quat_from_euler(.xyz, pi, pi, 0.0)
	rotated := a.rotated_by(rotation)
	assert relative_eq_a3(rotated.min, a.min)
	assert relative_eq_a3(rotated.max, a.max)
}

// mod.rs:426
fn test_aabb3d_transform() {
	a := Aabb3d{
		min: a3(-2.0, -2.0, -2.0)
		max: a3(2.0, 2.0, 2.0)
	}
	transformed := a.transformed_by(a3(2.0, -2.0, 4.0), math.quat_from_rotation_z(f32(0.785398163397448309615660845819875721)))
	half_length := ops.hypot(2.0, 2.0)
	assert transformed.min == a3(2.0 - half_length, -half_length - 2.0, 2.0)
	assert transformed.max == a3(2.0 + half_length, half_length - 2.0, 6.0)
}

// mod.rs:447
fn test_aabb3d_closest_point() {
	aabb := Aabb3d{
		min: math.vec3a_neg_one
		max: math.vec3a_one
	}
	assert aabb.closest_point(math.vec3a_x.mul_scalar(10.0)) == math.vec3a_x
	assert aabb.closest_point(math.vec3a_neg_one.mul_scalar(10.0)) == math.vec3a_neg_one
	assert aabb.closest_point(a3(0.25, 0.1, 0.3)) == a3(0.25, 0.1, 0.3)
}

// mod.rs:461
fn test_aabb3d_intersect_aabb() {
	aabb := Aabb3d{
		min: math.vec3a_neg_one
		max: math.vec3a_one
	}
	assert aabb.intersects_aabb(aabb)
	assert aabb.intersects_aabb(Aabb3d{
		min: math.vec3a_splat(0.5)
		max: math.vec3a_splat(2.0)
	})
	assert aabb.intersects_aabb(Aabb3d{
		min: math.vec3a_splat(-2.0)
		max: math.vec3a_splat(-0.5)
	})
	assert !aabb.intersects_aabb(Aabb3d{
		min: a3(1.1, 0.0, 0.0)
		max: a3(2.0, 0.5, 0.25)
	})
}

// mod.rs:482
fn test_aabb3d_intersect_bounding_sphere() {
	aabb := Aabb3d{
		min: math.vec3a_neg_one
		max: math.vec3a_one
	}
	assert aabb.intersects_sphere(bounding_sphere(math.vec3a_zero, 1.0))
	assert aabb.intersects_sphere(bounding_sphere(math.vec3a_one.mul_scalar(1.5), 1.0))
	assert aabb.intersects_sphere(bounding_sphere(math.vec3a_neg_one.mul_scalar(1.5), 1.0))
	assert !aabb.intersects_sphere(bounding_sphere(math.vec3a_one.mul_scalar(1.75), 1.0))
}

// --- bounding_sphere_tests -------------------------------------------------------

// mod.rs:696
fn test_bounding_sphere_area() {
	sphere := bounding_sphere(math.vec3a_one, 5.0)
	// Since this number is messy we check it with a higher threshold.
	assert ops.abs(sphere.visible_area() - 157.0796) < 0.001
}

// mod.rs:703
fn test_bounding_sphere_contains() {
	a := bounding_sphere(math.vec3a_one, 5.0)
	b := bounding_sphere(a3(5.5, 1.0, 1.0), 1.0)
	assert !a.contains(b)
	b2 := bounding_sphere(a3(1.0, -3.5, 1.0), 0.5)
	assert a.contains(b2)
}

// mod.rs:712
fn test_bounding_sphere_contains_identical() {
	a := bounding_sphere(math.vec3a_one, 5.0)
	assert a.contains(a)
}

// mod.rs:718
fn test_bounding_sphere_merge() {
	// When merging two spheres that don't contain each other, we find a
	// center position that contains both.
	a := bounding_sphere(math.vec3a_one, 5.0)
	b := bounding_sphere(a3(1.0, 1.0, -4.0), 1.0)
	merged := a.merge(b)
	assert (merged.center - a3(1.0, 1.0, 0.5)).length() < f32_epsilon
	assert ops.abs(merged.radius() - 5.5) < f32_epsilon
	assert merged.contains(a)
	assert merged.contains(b)
	assert !a.contains(merged)
	assert !b.contains(merged)

	// When one sphere contains the other, we use the bigger one.
	b2 := bounding_sphere(math.vec3a_zero, 3.0)
	assert a.contains(b2)
	merged2 := a.merge(b2)
	assert merged2.center == a.center
	assert merged2.radius() == a.radius()

	// When two spheres are at the same point, we use the bigger radius.
	b3 := bounding_sphere(math.vec3a_one, 6.0)
	merged3 := a.merge(b3)
	assert merged3.center == a.center
	assert merged3.radius() == b3.radius()
}

// mod.rs:746
fn test_bounding_sphere_merge_identical() {
	a := bounding_sphere(math.vec3a_one, 5.0)
	merged := a.merge(a)
	assert merged.center == a.center
	assert merged.radius() == a.radius()
}

// mod.rs:754
fn test_bounding_sphere_grow() {
	a := bounding_sphere(math.vec3a_one, 5.0)
	padded := a.grow(1.25)
	assert ops.abs(padded.radius() - 6.25) < f32_epsilon
	assert padded.contains(a)
	assert !a.contains(padded)
}

// mod.rs:763
fn test_bounding_sphere_shrink() {
	a := bounding_sphere(math.vec3a_one, 5.0)
	shrunk := a.shrink(0.5)
	assert ops.abs(shrunk.radius() - 4.5) < f32_epsilon
	assert a.contains(shrunk)
	assert !shrunk.contains(a)
}

// mod.rs:772
fn test_bounding_sphere_scale_around_center() {
	a := bounding_sphere(math.vec3a_one, 5.0)
	scaled := a.scale_around_center(2.0)
	assert ops.abs(scaled.radius() - 10.0) < f32_epsilon
	assert !a.contains(scaled)
	assert scaled.contains(a)
}

// mod.rs:781
fn test_bounding_sphere_transform() {
	a := bounding_sphere(math.vec3a_one, 5.0)
	transformed := a.transformed_by(a3(2.0, -2.0, 4.0), math.quat_from_rotation_z(f32(0.785398163397448309615660845819875721)))
	assert relative_eq_a3(transformed.center, a3(2.0, sqrt_2 - 2.0, 5.0))
	assert transformed.radius() == 5.0
}

// mod.rs:795
fn test_bounding_sphere_closest_point() {
	sphere := bounding_sphere(math.vec3a_zero, 1.0)
	assert sphere.closest_point(math.vec3a_x.mul_scalar(10.0)) == math.vec3a_x
	assert sphere.closest_point(math.vec3a_neg_one.mul_scalar(10.0)) == math.vec3a_neg_one.normalize()
	assert sphere.closest_point(a3(0.25, 0.1, 0.3)) == a3(0.25, 0.1, 0.3)
}

// mod.rs:809
fn test_bounding_sphere_intersect_bounding_sphere() {
	sphere := bounding_sphere(math.vec3a_zero, 1.0)
	assert sphere.intersects_sphere(bounding_sphere(math.vec3a_zero, 1.0))
	assert sphere.intersects_sphere(bounding_sphere(math.vec3a_one.mul_scalar(1.1), 1.0))
	assert sphere.intersects_sphere(bounding_sphere(math.vec3a_neg_one.mul_scalar(1.1), 1.0))
	assert !sphere.intersects_sphere(bounding_sphere(math.vec3a_one.mul_scalar(1.2), 1.0))
}

// --- beyond Bevy -----------------------------------------------------------------

// Constructors and conversions Bevy's tests do not cover: from_min_max, the
// cuboid conversion, point clouds, and the box/sphere conversions.
fn test_aabb3d_constructors_and_conversions() {
	b := aabb3d_from_min_max(a3(-1.0, -2.0, -3.0), a3(1.0, 2.0, 3.0))
	assert b.center() == math.vec3a_zero
	assert b.half_size() == a3(1.0, 2.0, 3.0)
	c := aabb3d_from_cuboid(cuboid(2.0, 4.0, 6.0))
	assert c == b
	cloud := aabb3d_from_point_cloud(translation_iso(1.0, 0.0, 0.0), [
		a3(1.0, 0.0, 0.0),
		a3(-1.0, 2.0, 0.5),
	])
	assert cloud.min == a3(0.0, 0.0, 0.0)
	assert cloud.max == a3(2.0, 2.0, 0.5)
	s := b.bounding_sphere()
	assert s.center == math.vec3a_zero
	assert rel_eq3(s.radius(), ops.sqrt(14.0))
	sb := bounding_sphere(a3(1.0, 1.0, 1.0), 2.0).aabb_3d()
	assert sb.min == math.vec3a_splat(-1.0)
	assert sb.max == math.vec3a_splat(3.0)
	sp := bounding_sphere_from_point_cloud(translation_iso(0.0, 0.0, 1.0), [
		a3(1.0, 0.0, 0.0),
		a3(-1.0, 0.0, 0.0),
	])
	assert sp.center == a3(0.0, 0.0, 1.0)
	assert sp.radius() == 1.0
	assert sp.center() == sp.center
	assert sp.half_size() == 1.0
}
