// Shape sampling tests. Bevy's two (bevy_shape
// src/sampling/shape_sampling.rs) pin counts from Rust's ChaCha8 generator;
// with vlib's generators the sequences differ, so they check each count
// against its expected value within 5 standard deviations (Bevy's own counts
// pass the same check). The rest are distribution checks of our own: every
// sample lies in or on its shape, and the shares that should be uniform are.
module shape

import rand.wyrand
import volery.pkg.math
import volery.pkg.math.ops

// seeded_rng is a seeded vlib generator; any `rand.PRNG` works.
fn seeded_rng(seed u32) wyrand.WyRandRNG {
	mut rng := wyrand.WyRandRNG{}
	rng.seed([seed, u32(0x9e37_79b9)])
	return rng
}

// within_5_sigma reports whether `count` of `n` draws is within 5 standard
// deviations of the expected count for probability `p`.
fn within_5_sigma(count int, n int, p f64) bool {
	expected := f64(n) * p
	sigma := ops_sqrt64(f64(n) * p * (1 - p))
	d := f64(count) - expected
	return (if d < 0 { -d } else { d }) <= 5 * sigma + 1
}

fn ops_sqrt64(x f64) f64 {
	// Newton's method is plenty for a test tolerance.
	if x <= 0 {
		return 0
	}
	mut r := x
	for _ in 0 .. 60 {
		r = 0.5 * (r + x / r)
	}
	return r
}

fn close(a f32, b f32, eps f32) bool {
	d := a - b
	return (if d < 0 { -d } else { d }) <= eps
}

const n_samples = 20_000

// --- Bevy's tests ------------------------------------------------------------------

// shape_sampling.rs:640 `circle_interior_sampling`. Eight 4x4 boxes inside a
// circle of radius 8 each catch a point with probability 16 / (64 pi).
fn test_circle_interior_sampling() {
	mut rng := seeded_rng(1)
	circle := Circle{8}
	boxes := [[f32(-3), 3], [f32(1), 2], [f32(-1), -2], [f32(3), -2], [f32(1), -6], [f32(-3), -7],
		[f32(-7), -3], [f32(-6), 1]]
	mut box_hits := []int{len: 8}
	// Checks which boxes (if any) the sampled points are in.
	for _ in 0 .. 5000 {
		point := circle.sample_interior(mut rng)
		for i, b in boxes {
			if (point.x > b[0] && point.x < b[0] + 4) && (point.y > b[1] && point.y < b[1] + 4) {
				box_hits[i]++
			}
		}
	}
	p := 16.0 / (64.0 * 3.141592653589793)
	for hits in box_hits {
		assert within_5_sigma(hits, 5000, p), 'samples will occur across all array items at statistically equal chance: ${box_hits}'
	}
	// Bevy's ChaCha8 counts pass the same check.
	for hits in [396, 377, 415, 404, 366, 408, 408, 430] {
		assert within_5_sigma(hits, 5000, p)
	}
}

// shape_sampling.rs:677 `circle_boundary_sampling`. atan folds opposite
// eighths of the circle together, so each of the 8 wedges has p = 1/8.
fn test_circle_boundary_sampling() {
	mut rng := seeded_rng(2)
	circle := Circle{1}
	mut wedge_hits := []int{len: 8}
	// Checks in which eighth of the circle each sampled point is in.
	for _ in 0 .. 5000 {
		point := circle.sample_boundary(mut rng)
		angle := ops.atan(point.y / point.x) + pi / 2
		mut wedge := int(ops.floor(angle * 8 / pi))
		if wedge > 7 {
			wedge = 7 // x == 0 exactly gives angle pi (Rust would index out of bounds)
		}
		wedge_hits[wedge]++
	}
	for hits in wedge_hits {
		assert within_5_sigma(hits, 5000, 0.125), 'samples will occur across all array items at statistically equal chance: ${wedge_hits}'
	}
	for hits in [636, 608, 639, 603, 614, 650, 640, 610] {
		assert within_5_sigma(hits, 5000, 0.125)
	}
}

// --- the random helpers (rand 0.10's algorithms) ---------------------------------

fn test_unit_and_ranges() {
	mut rng := seeded_rng(3)
	mut below_half := 0
	for _ in 0 .. n_samples {
		u := unit_f32(mut rng)
		assert u >= 0 && u < 1
		if u < 0.5 {
			below_half++
		}
		r := random_range(mut rng, -2, 3)
		assert r >= -2 && r <= 3
		ri := random_range_inclusive(mut rng, 1, 1.5)
		assert ri >= 1 && ri <= 1.5
	}
	assert within_5_sigma(below_half, n_samples, 0.5)
	// A one-point inclusive range is allowed and gives that point.
	assert random_range_inclusive(mut rng, 2, 2) == 2
}

fn test_uniform_half_open_never_passes_high() {
	// rand's `new_bounded` shrinks the scale so the largest sample stays <= high.
	for lo, hi in {
		f32(0): f32(1)
		1:      f32(1.0000001)
		-3:     f32(7.25)
	} {
		u := uniform_half_open(lo, hi)
		assert u.scale * f32_one_minus_epsilon + u.low <= hi
	}
}

fn test_random_bool() {
	mut rng := seeded_rng(4)
	mut hits := 0
	for _ in 0 .. n_samples {
		if random_bool(mut rng, 0.3) {
			hits++
		}
		assert !random_bool(mut rng, 0)
		assert random_bool(mut rng, 1)
	}
	assert within_5_sigma(hits, n_samples, 0.3)
	mut signs := 0
	for _ in 0 .. n_samples {
		if random_sign_bit(mut rng) {
			signs++
		}
	}
	assert within_5_sigma(signs, n_samples, 0.5)
}

fn test_weighted_index() {
	mut rng := seeded_rng(5)
	weights := [f32(1), 0, 2, 3, 4]
	mut counts := []int{len: weights.len}
	for _ in 0 .. n_samples {
		counts[weighted_index(mut rng, weights) or { panic('weighted_index failed') }]++
	}
	assert counts[1] == 0
	for i, w in weights {
		assert within_5_sigma(counts[i], n_samples, f64(w) / 10)
	}
	// rand's constructor errors become none.
	assert weighted_index(mut rng, []f32{}) == none
	assert weighted_index(mut rng, [f32(1), -1]) == none
	assert weighted_index(mut rng, [f32(1), math.f32_nan]) == none
	assert weighted_index(mut rng, [f32(0), 0]) == none
}

fn test_weighted_alias_index() {
	mut rng := seeded_rng(6)
	weights := [f32(1), 0, 2, 3, 4, 0.5, 9.5]
	table := weighted_alias_index(weights)!
	mut counts := []int{len: weights.len}
	for _ in 0 .. n_samples {
		counts[table.sample(mut rng)]++
	}
	assert counts[1] == 0
	for i, w in weights {
		assert within_5_sigma(counts[i], n_samples, f64(w) / 20)
	}
	one := weighted_alias_index([f32(3)])!
	assert one.sample(mut rng) == 0
	// More than 32 weights: the pairwise sum path.
	mut many := []f32{len: 100, init: f32(1)}
	many[7] = 101
	big := weighted_alias_index(many)!
	mut sevens := 0
	for _ in 0 .. n_samples {
		if big.sample(mut rng) == 7 {
			sevens++
		}
	}
	assert within_5_sigma(sevens, n_samples, 0.5)
}

fn test_weighted_alias_index_errors() {
	for weights, kind in {
		'empty':    WeightedErrorKind.invalid_input
		'negative': .invalid_weight
		'nan':      .invalid_weight
		'too_big':  .invalid_weight
		'zero':     .insufficient_non_zero
	} {
		ws := match weights {
			'empty' { []f32{} }
			'negative' { [f32(1), -1] }
			'nan' { [f32(1), math.f32_nan] }
			'too_big' { [math.f32_max, 1] } // above f32::MAX / 2
			else { [f32(0), 0, 0] }
		}
		if _ := weighted_alias_index(ws) {
			assert false, '${weights} should fail'
		} else {
			e := err as WeightedError
			assert e.kind == kind
		}
	}
	assert WeightedError{
		kind: .insufficient_non_zero
	}.msg() == 'Not enough weights > zero'
	assert WeightedError{
		kind: .invalid_input
	}.msg() == 'Weights sequence is empty/too long/unordered'
}

// --- 2D shapes -------------------------------------------------------------------

fn test_circle_samples() {
	mut rng := seeded_rng(7)
	c := Circle{2}
	mut inner := 0
	for _ in 0 .. n_samples {
		p := c.sample_interior(mut rng)
		assert p.length() <= 2 + 1e-5
		if p.length() < 1 {
			inner++
		}
		b := c.sample_boundary(mut rng)
		assert close(b.length(), 2, 1e-5)
	}
	// Uniform over area: the inner disk of half the radius holds a quarter.
	assert within_5_sigma(inner, n_samples, 0.25)
}

fn test_circular_sector_samples() {
	mut rng := seeded_rng(8)
	s := circular_sector(2, 1) // radius 2, half-angle 1 radian, centred on +y
	mut on_arc := 0
	for _ in 0 .. n_samples {
		p := s.sample_interior(mut rng)
		assert p.length() <= 2 + 1e-5
		// Angle from +y within the half-angle.
		assert ops.abs(ops.atan2(p.x, p.y)) <= 1 + 1e-5
		b := s.sample_boundary(mut rng)
		if close(b.length(), 2, 1e-4) && ops.abs(ops.atan2(b.x, b.y)) <= 1 + 1e-5 {
			on_arc++
		} else {
			// On one of the two radii, at angle +-1 from +y.
			assert b.length() <= 2 + 1e-5
			assert close(ops.abs(ops.atan2(b.x, b.y)), 1, 1e-4) || b.length() < 1e-6
		}
	}
	assert within_5_sigma(on_arc, n_samples, f64(s.arc_length() / s.perimeter()))
}

fn test_annulus_samples() {
	mut rng := seeded_rng(9)
	a := annulus(1, 3)
	mut on_inner := 0
	mut inside_2 := 0
	for _ in 0 .. n_samples {
		p := a.sample_interior(mut rng)
		assert p.length() >= 1 - 1e-5 && p.length() <= 3 + 1e-5
		if p.length() < 2 {
			inside_2++
		}
		b := a.sample_boundary(mut rng)
		if close(b.length(), 1, 1e-5) {
			on_inner++
		} else {
			assert close(b.length(), 3, 1e-5)
		}
	}
	// Area between radii 1 and 2 over area between 1 and 3: 3/8.
	assert within_5_sigma(inside_2, n_samples, 3.0 / 8.0)
	// Chosen by perimeter: 1 / (1 + 3).
	assert within_5_sigma(on_inner, n_samples, 0.25)
}

fn test_rhombus_samples() {
	mut rng := seeded_rng(10)
	r := rhombus(4, 2) // half-diagonals 2 and 1
	mut sum := math.vec2_zero
	for _ in 0 .. n_samples {
		p := r.sample_interior(mut rng)
		assert ops.abs(p.x) / 2 + ops.abs(p.y) <= 1 + 1e-5
		sum = sum + p
		b := r.sample_boundary(mut rng)
		assert close(ops.abs(b.x) / 2 + ops.abs(b.y), 1, 1e-5)
	}
	mean := sum.div_scalar(n_samples)
	assert ops.abs(mean.x) < 0.05 && ops.abs(mean.y) < 0.05
}

fn test_rectangle_samples() {
	mut rng := seeded_rng(11)
	r := rectangle(6, 2) // half-size (3, 1)
	mut sum_x2 := f64(0)
	mut on_long_sides := 0
	for _ in 0 .. n_samples {
		p := r.sample_interior(mut rng)
		assert ops.abs(p.x) <= 3 && ops.abs(p.y) <= 1
		sum_x2 += f64(p.x) * f64(p.x)
		b := r.sample_boundary(mut rng)
		if ops.abs(b.y) == 1 {
			on_long_sides++
			assert ops.abs(b.x) <= 3
		} else {
			assert ops.abs(b.x) == 3 && ops.abs(b.y) <= 1
		}
	}
	// x uniform on [-3, 3]: variance 3^2 / 3 = 3.
	var_x := sum_x2 / n_samples
	assert var_x > 2.9 && var_x < 3.1
	// The long (horizontal) sides hold 3 / (3 + 1) of the perimeter.
	assert within_5_sigma(on_long_sides, n_samples, 0.75)
	// An empty rectangle samples its centre.
	assert Rectangle{math.vec2_zero}.sample_boundary(mut rng) == math.vec2_zero
}

fn test_triangle2d_samples() {
	mut rng := seeded_rng(12)
	t := triangle2d(math.Vec2{0, 0}, math.Vec2{4, 0}, math.Vec2{0, 3})
	mut sum := math.vec2_zero
	mut on_hypotenuse := 0
	for _ in 0 .. n_samples {
		p := t.sample_interior(mut rng)
		assert p.x >= -1e-5 && p.y >= -1e-5 && p.x / 4 + p.y / 3 <= 1 + 1e-5
		sum = sum + p
		b := t.sample_boundary(mut rng)
		if close(b.x / 4 + b.y / 3, 1, 1e-5) && b.x > 1e-6 && b.y > 1e-6 {
			on_hypotenuse++
		} else {
			assert b.x == 0 || b.y == 0
		}
	}
	// The mean is the centroid.
	mean := sum.div_scalar(n_samples)
	assert close(mean.x, 4.0 / 3.0, 0.03) && close(mean.y, 1, 0.03)
	// Edges chosen by length: 5 of 3 + 4 + 5.
	assert within_5_sigma(on_hypotenuse, n_samples, 5.0 / 12.0)
	// A point triangle samples its vertex.
	pt := triangle2d(math.Vec2{1, 1}, math.Vec2{1, 1}, math.Vec2{1, 1})
	assert pt.sample_boundary(mut rng) == math.Vec2{1, 1}
}

fn test_capsule2d_samples() {
	mut rng := seeded_rng(13)
	c := capsule2d(1, 4) // radius 1, half-length 2
	mut in_rect := 0
	for _ in 0 .. n_samples {
		p := c.sample_interior(mut rng)
		dy := if ops.abs(p.y) > 2 { ops.abs(p.y) - 2 } else { f32(0) }
		assert p.x * p.x + dy * dy <= 1 + 1e-4
		if ops.abs(p.y) <= 2 {
			in_rect++
		}
		b := c.sample_boundary(mut rng)
		bdy := if ops.abs(b.y) > 2 { ops.abs(b.y) - 2 } else { f32(0) }
		assert close(ops.sqrt(b.x * b.x + bdy * bdy), 1, 1e-4)
	}
	// The rectangle's share of the area: 8 / (8 + pi).
	assert within_5_sigma(in_rect, n_samples, 8.0 / (8.0 + 3.141592653589793))
}

// --- 3D shapes -------------------------------------------------------------------

fn test_sphere_samples() {
	mut rng := seeded_rng(14)
	s := Sphere{2}
	mut inner := 0
	mut high_z := 0
	for _ in 0 .. n_samples {
		p := s.sample_interior(mut rng)
		assert p.length() <= 2 + 1e-5
		if p.length() < 1 {
			inner++
		}
		b := s.sample_boundary(mut rng)
		assert close(b.length(), 2, 1e-5)
		if b.z > 1 {
			high_z++
		}
	}
	// Uniform over volume: the inner ball of half the radius holds 1/8.
	assert within_5_sigma(inner, n_samples, 0.125)
	// Archimedes: z is uniform on the sphere, so z > r/2 holds a quarter.
	assert within_5_sigma(high_z, n_samples, 0.25)
}

fn test_cuboid_samples() {
	mut rng := seeded_rng(15)
	c := cuboid(2, 4, 6) // half-size (1, 2, 3)
	mut faces := []int{len: 3}
	for _ in 0 .. n_samples {
		p := c.sample_interior(mut rng)
		assert ops.abs(p.x) <= 1 && ops.abs(p.y) <= 2 && ops.abs(p.z) <= 3
		b := c.sample_boundary(mut rng)
		if ops.abs(b.x) == 1 {
			faces[0]++
		} else if ops.abs(b.y) == 2 {
			faces[1]++
		} else {
			assert ops.abs(b.z) == 3
			faces[2]++
		}
	}
	// Face pairs chosen by area: yz 6, xz 3, xy 2 of 11.
	assert within_5_sigma(faces[0], n_samples, 6.0 / 11.0)
	assert within_5_sigma(faces[1], n_samples, 3.0 / 11.0)
	assert within_5_sigma(faces[2], n_samples, 2.0 / 11.0)
	assert Cuboid{math.vec3_zero}.sample_boundary(mut rng) == math.vec3_zero
}

fn test_triangle3d_samples() {
	mut rng := seeded_rng(16)
	t := triangle3d(math.vec3(0, 0, 1), math.vec3(4, 0, 1), math.vec3(0, 3, 1))
	for _ in 0 .. n_samples {
		p := t.sample_interior(mut rng)
		assert p.z == 1
		assert p.x >= -1e-5 && p.y >= -1e-5 && p.x / 4 + p.y / 3 <= 1 + 1e-5
		b := t.sample_boundary(mut rng)
		assert b.z == 1
		assert b.x == 0 || b.y == 0 || close(b.x / 4 + b.y / 3, 1, 1e-5)
	}
}

fn test_tetrahedron_samples() {
	mut rng := seeded_rng(17)
	t := Tetrahedron{}
	mut sum := math.vec3_zero
	for _ in 0 .. n_samples {
		p := t.sample_interior(mut rng)
		// Inside: on the same side of every face plane as the opposite vertex
		// (faces() lists the faces opposite vertices 0, 1, 2, 3 in turn).
		for i, face in t.faces() {
			n := face.normal() or { panic(err) }
			side := (p - face.vertices[0]).dot(n.Vec3)
			opposite := (t.vertices[i] - face.vertices[0]).dot(n.Vec3)
			assert side * opposite >= -1e-5
		}
		sum = sum + p
	}
	mean := sum.div_scalar(n_samples)
	assert mean.distance(t.centroid()) < 0.02
	// Boundary: on some face's plane.
	mut counts := []int{len: 4}
	for _ in 0 .. n_samples {
		b := t.sample_boundary(mut rng)
		mut hit := -1
		for i, face in t.faces() {
			n := face.normal() or { panic(err) }
			if ops.abs((b - face.vertices[0]).dot(n.Vec3)) < 1e-5 {
				hit = i
				break
			}
		}
		assert hit >= 0
		counts[hit]++
	}
	// The default tetrahedron is regular: every face equally likely.
	for count in counts {
		assert within_5_sigma(count, n_samples, 0.25)
	}
	// Without surface area, a vertex.
	flat := tetrahedron(math.vec3_one, math.vec3_one, math.vec3_one, math.vec3_one)
	assert flat.sample_boundary(mut rng) == math.vec3_one
}

fn test_cylinder_samples() {
	mut rng := seeded_rng(18)
	c := cylinder(1, 4) // radius 1, half-height 2
	mut on_caps := 0
	for _ in 0 .. n_samples {
		p := c.sample_interior(mut rng)
		assert p.x * p.x + p.z * p.z <= 1 + 1e-5 && ops.abs(p.y) <= 2
		b := c.sample_boundary(mut rng)
		if ops.abs(b.y) == 2 && b.x * b.x + b.z * b.z < 1 - 1e-4 {
			on_caps++
		} else {
			assert close(ops.sqrt(b.x * b.x + b.z * b.z), 1, 1e-5) || ops.abs(b.y) == 2
		}
	}
	// Caps over total: r / (r + h) = 1 / 5.
	assert within_5_sigma(on_caps, n_samples, 0.2)
}

fn test_capsule3d_samples() {
	mut rng := seeded_rng(19)
	c := capsule3d(1, 2) // radius 1, half-length 1
	mut in_cylinder := 0
	for _ in 0 .. n_samples {
		p := c.sample_interior(mut rng)
		dy := if ops.abs(p.y) > 1 { ops.abs(p.y) - 1 } else { f32(0) }
		assert p.x * p.x + p.z * p.z + dy * dy <= 1 + 1e-4
		if ops.abs(p.y) <= 1 {
			in_cylinder++
		}
		b := c.sample_boundary(mut rng)
		bdy := if ops.abs(b.y) > 1 { ops.abs(b.y) - 1 } else { f32(0) }
		assert close(ops.sqrt(b.x * b.x + b.z * b.z + bdy * bdy), 1, 1e-4)
	}
	// Cylinder volume 2 pi over 2 pi + 4/3 pi.
	assert within_5_sigma(in_cylinder, n_samples, 2.0 / (2.0 + 4.0 / 3.0))
}

fn test_extrusion_samples() {
	mut rng := seeded_rng(20)
	e := extrusion(Circle{1}, 4) // half-depth 2
	mut on_caps := 0
	for _ in 0 .. n_samples {
		p := e.sample_interior(mut rng)
		assert p.x * p.x + p.y * p.y <= 1 + 1e-5 && ops.abs(p.z) <= 2
		b := e.sample_boundary(mut rng)
		if ops.abs(b.z) == 2 && b.x * b.x + b.y * b.y < 1 - 1e-4 {
			on_caps++
		} else {
			assert close(ops.sqrt(b.x * b.x + b.y * b.y), 1, 1e-5) || ops.abs(b.z) == 2
		}
	}
	// Caps 2 pi over 2 pi + 2 pi * 4.
	assert within_5_sigma(on_caps, n_samples, 0.2)
}

// Every primitive Bevy samples satisfies the sampling interfaces.
fn test_sampling_interfaces() {
	mut rng := seeded_rng(21)
	shapes2d := [ShapeSample2d(Circle{}), CircularSector{}, Annulus{}, Rhombus{}, Rectangle{},
		Triangle2d{}, Capsule2d{}]
	assert shapes2d.len == 7
	for s in shapes2d {
		// Every default shape fits in the unit square around the origin.
		assert s.sample_interior(mut rng).length() <= 1
		assert s.sample_boundary(mut rng).length() <= 1
	}
	shapes3d := [ShapeSample3d(Sphere{}), Cuboid{}, Triangle3d{}, Tetrahedron{}, Cylinder{},
		Capsule3d{}, extrusion(Rectangle{}, 1)]
	assert shapes3d.len == 7
	for s in shapes3d {
		assert s.sample_interior(mut rng).length() <= 1.5
		assert s.sample_boundary(mut rng).length() <= 1.5
	}
}

// Bevy's `interior_dist` / `boundary_dist` with `sample_iter(rng).take(n)`
// (the doc example at shape_sampling.rs:19).
fn test_distributions() {
	mut rng := seeded_rng(22)
	rectangle := rectangle(1, 2)
	interior_pts := interior_dist_2d(rectangle).sample_iter(mut rng, 1000)
	assert interior_pts.len == 1000
	for p in interior_pts {
		assert ops.abs(p.x) <= 0.5 && ops.abs(p.y) <= 1
	}
	boundary_pts := boundary_dist_2d(rectangle).sample_iter(mut rng, 1000)
	for p in boundary_pts {
		assert ops.abs(p.x) == 0.5 || ops.abs(p.y) == 1
	}
	s := Sphere{1}
	assert interior_dist_3d(s).sample(mut rng).length() <= 1 + 1e-5
	assert close(boundary_dist_3d(s).sample(mut rng).length(), 1, 1e-5)
	assert boundary_dist_3d(s).sample_iter(mut rng, 10).len == 10
}

// --- mesh sampling -----------------------------------------------------------------

// The doc example at mesh_sampling.rs:19: 50 points on a tetrahedron.
fn test_uniform_mesh_sampler_tetrahedron() {
	mut rng := seeded_rng(23)
	t := Tetrahedron{}
	faces := t.faces()
	sampler := uniform_mesh_sampler(faces[..])!
	samples := sampler.sample_iter(mut rng, 50)
	assert samples.len == 50
	for p in samples {
		mut on_face := false
		for face in faces {
			n := face.normal() or { panic(err) }
			if ops.abs((p - face.vertices[0]).dot(n.Vec3)) < 1e-5 {
				on_face = true
			}
		}
		assert on_face
	}
}

fn test_uniform_mesh_sampler_weights_faces_by_area() {
	mut rng := seeded_rng(24)
	// Areas 1 and 3 in the planes z = 0 and z = 1, and a degenerate one.
	small := triangle3d(math.vec3(0, 0, 0), math.vec3(2, 0, 0), math.vec3(0, 1, 0))
	big := triangle3d(math.vec3(0, 0, 1), math.vec3(3, 0, 1), math.vec3(0, 2, 1))
	degenerate := triangle3d(math.vec3(5, 5, 5), math.vec3(5, 5, 5), math.vec3(5, 5, 5))
	sampler := uniform_mesh_sampler([small, big, degenerate])!
	mut on_big := 0
	for _ in 0 .. n_samples {
		p := sampler.sample(mut rng)
		assert p.z == 0 || p.z == 1
		if p.z == 1 {
			on_big++
		}
	}
	assert within_5_sigma(on_big, n_samples, 0.75)
}

fn test_uniform_mesh_sampler_errors() {
	if _ := uniform_mesh_sampler([]Triangle3d{}) {
		assert false
	} else {
		assert (err as WeightedError).kind == .invalid_input
	}
	point := triangle3d(math.vec3_one, math.vec3_one, math.vec3_one)
	if _ := uniform_mesh_sampler([point, point]) {
		assert false
	} else {
		assert (err as WeightedError).kind == .insufficient_non_zero
		assert err.msg() == 'Not enough weights > zero'
	}
}
