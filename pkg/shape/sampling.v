// Shape sampling: Bevy 0.20's `ShapeSample` (bevy_shape
// src/sampling/shape_sampling.rs). Every primitive Bevy samples has
// `sample_interior(mut rng)` and `sample_boundary(mut rng)`, drawing points
// uniformly from vlib's `rand.PRNG` interface, so any vlib generator works.
// The arithmetic and the order of the random draws follow Bevy's; the random
// helpers below follow the algorithms of the `rand` crate Bevy uses
// (`UniformFloat`, `Bernoulli`, `WeightedIndex`). Exact sequences differ
// from Rust's generators, so tests check distributions.
module shape

import rand
import volery.pkg.math
import volery.pkg.math.libm
import volery.pkg.math.ops

// ShapeSample2d is a 2D shape that can be sampled (Bevy's `ShapeSample`
// with `Output = Vec2`).
pub interface ShapeSample2d {
	sample_interior(mut rng rand.PRNG) math.Vec2
	sample_boundary(mut rng rand.PRNG) math.Vec2
}

// ShapeSample3d is a 3D shape that can be sampled (Bevy's `ShapeSample`
// with `Output = Vec3`).
pub interface ShapeSample3d {
	sample_interior(mut rng rand.PRNG) math.Vec3
	sample_boundary(mut rng rand.PRNG) math.Vec3
}

// --- distributions (Bevy's `interior_dist` / `boundary_dist`) ----------------

// InteriorOf2d draws points from a 2D shape's interior (Bevy's `InteriorOf`).
pub struct InteriorOf2d[T] {
pub:
	shape T
}

// BoundaryOf2d draws points from a 2D shape's boundary (Bevy's `BoundaryOf`).
pub struct BoundaryOf2d[T] {
pub:
	shape T
}

// InteriorOf3d draws points from a 3D shape's interior (Bevy's `InteriorOf`).
pub struct InteriorOf3d[T] {
pub:
	shape T
}

// BoundaryOf3d draws points from a 3D shape's boundary (Bevy's `BoundaryOf`).
pub struct BoundaryOf3d[T] {
pub:
	shape T
}

// interior_dist_2d is Bevy's `shape.interior_dist()` for a 2D shape.
pub fn interior_dist_2d[T](shape T) InteriorOf2d[T] {
	return InteriorOf2d[T]{shape}
}

// boundary_dist_2d is Bevy's `shape.boundary_dist()` for a 2D shape.
pub fn boundary_dist_2d[T](shape T) BoundaryOf2d[T] {
	return BoundaryOf2d[T]{shape}
}

// interior_dist_3d is Bevy's `shape.interior_dist()` for a 3D shape.
pub fn interior_dist_3d[T](shape T) InteriorOf3d[T] {
	return InteriorOf3d[T]{shape}
}

// boundary_dist_3d is Bevy's `shape.boundary_dist()` for a 3D shape.
pub fn boundary_dist_3d[T](shape T) BoundaryOf3d[T] {
	return BoundaryOf3d[T]{shape}
}

// sample draws one interior point.
pub fn (d InteriorOf2d[T]) sample(mut rng rand.PRNG) math.Vec2 {
	return d.shape.sample_interior(mut rng)
}

// sample_iter draws `n` interior points (Bevy's `sample_iter(rng).take(n)`).
pub fn (d InteriorOf2d[T]) sample_iter(mut rng rand.PRNG, n int) []math.Vec2 {
	mut out := []math.Vec2{cap: n}
	for _ in 0 .. n {
		out << d.shape.sample_interior(mut rng)
	}
	return out
}

// sample draws one boundary point.
pub fn (d BoundaryOf2d[T]) sample(mut rng rand.PRNG) math.Vec2 {
	return d.shape.sample_boundary(mut rng)
}

// sample_iter draws `n` boundary points.
pub fn (d BoundaryOf2d[T]) sample_iter(mut rng rand.PRNG, n int) []math.Vec2 {
	mut out := []math.Vec2{cap: n}
	for _ in 0 .. n {
		out << d.shape.sample_boundary(mut rng)
	}
	return out
}

// sample draws one interior point.
pub fn (d InteriorOf3d[T]) sample(mut rng rand.PRNG) math.Vec3 {
	return d.shape.sample_interior(mut rng)
}

// sample_iter draws `n` interior points.
pub fn (d InteriorOf3d[T]) sample_iter(mut rng rand.PRNG, n int) []math.Vec3 {
	mut out := []math.Vec3{cap: n}
	for _ in 0 .. n {
		out << d.shape.sample_interior(mut rng)
	}
	return out
}

// sample draws one boundary point.
pub fn (d BoundaryOf3d[T]) sample(mut rng rand.PRNG) math.Vec3 {
	return d.shape.sample_boundary(mut rng)
}

// sample_iter draws `n` boundary points.
pub fn (d BoundaryOf3d[T]) sample_iter(mut rng rand.PRNG, n int) []math.Vec3 {
	mut out := []math.Vec3{cap: n}
	for _ in 0 .. n {
		out << d.shape.sample_boundary(mut rng)
	}
	return out
}

// --- random helpers (the `rand` crate's algorithms) --------------------------

const f32_one_minus_epsilon = f32(1) - f32_epsilon

// unit_f32 is a uniform f32 in [0, 1) from 23 random bits: rand's
// `UniformFloat` puts `u32 >> 9` in the mantissa of a value in [1, 2) and
// subtracts 1.
fn unit_f32(mut rng rand.PRNG) f32 {
	return libm.f32_from_bits((rng.u32() >> 9) | 0x3f80_0000) - f32(1)
}

// prev_f32 is the next f32 toward zero from a positive finite `x` (rand's
// `decrease_masked`).
fn prev_f32(x f32) f32 {
	return libm.f32_from_bits(libm.f32_to_bits(x) - 1)
}

fn is_finite_f32(x f32) bool {
	return x == x && x - x == 0
}

// random_range is rand 0.10's `rng.random_range(low..high)` for f32:
// `u * (high - low) + low` with u in [0, 1). Panics on an empty or infinite
// range ("cannot sample empty range"), as rand does. Rounding can return
// `high` itself for some ranges; rand accepts that too.
fn random_range(mut rng rand.PRNG, low f32, high f32) f32 {
	if !(low < high) {
		panic('cannot sample empty range ${low}..${high}')
	}
	return sample_single_inclusive(mut rng, low, high)
}

// random_range_inclusive is rand 0.10's `rng.random_range(low..=high)` for
// f32, the same formula. Panics unless low <= high.
fn random_range_inclusive(mut rng rand.PRNG, low f32, high f32) f32 {
	if !(low <= high) {
		panic('cannot sample empty range ${low}..=${high}')
	}
	return sample_single_inclusive(mut rng, low, high)
}

// sample_single_inclusive is rand 0.10's `UniformFloat::sample_single_inclusive`,
// which both range forms use.
fn sample_single_inclusive(mut rng rand.PRNG, low f32, high f32) f32 {
	scale := high - low
	if !is_finite_f32(scale) {
		panic('random_range: non-finite range ${low}..${high}')
	}
	return unit_f32(mut rng) * scale + low
}

// UniformF32 is rand's `UniformFloat<f32>`: `u * scale + low` with u in
// [0, 1), the scale shrunk so the largest value does not pass `high`.
struct UniformF32 {
	low   f32
	scale f32
}

// uniform_half_open is rand 0.10's `UniformFloat::new(low, high)`, which
// `WeightedIndex` and `WeightedAliasIndex` use.
fn uniform_half_open(low f32, high f32) UniformF32 {
	if !is_finite_f32(low) || !is_finite_f32(high) || !(low < high) {
		panic('uniform: invalid range ${low}..${high}')
	}
	mut scale := high - low
	if !is_finite_f32(scale) {
		panic('uniform: non-finite range ${low}..${high}')
	}
	// rand's `new_bounded`: the largest sample, scale * (1 - eps) + low, must
	// not pass `high`.
	for !(scale * f32_one_minus_epsilon + low <= high) {
		scale = prev_f32(scale)
	}
	return UniformF32{low, scale}
}

fn (u UniformF32) sample(mut rng rand.PRNG) f32 {
	return unit_f32(mut rng) * u.scale + u.low
}

// random_bool is rand's `rng.random_bool(p)` (`Bernoulli`): true with
// probability `p`. Panics unless 0 <= p <= 1, with rand's message.
fn random_bool(mut rng rand.PRNG, p f64) bool {
	if !(p >= 0 && p < 1) {
		if p == 1 {
			return true
		}
		panic('p=${p} is outside range [0.0, 1.0]')
	}
	// p * 2^64, truncated (rand's `p_int`).
	p_int := u64(p * 18446744073709551616.0)
	return rng.u64() < p_int
}

// random_sign_bit is rand's `rng.random::<bool>()`: the top bit of a u32.
fn random_sign_bit(mut rng rand.PRNG) bool {
	return i32(rng.u32()) < 0
}

// sign_from_bit is Bevy's `if rng.random() { -1.0 } else { 1.0 }`.
fn sign_from_bit(mut rng rand.PRNG) f32 {
	return if random_sign_bit(mut rng) { f32(-1) } else { f32(1) }
}

// weighted_index is rand's `WeightedIndex::new(weights)?.sample(rng)` for
// f32 weights: index i with probability weights[i] / sum. Returns none
// where rand's constructor fails: no weights, a negative or NaN weight, or
// a zero sum.
fn weighted_index(mut rng rand.PRNG, weights []f32) ?int {
	if weights.len == 0 {
		return none
	}
	mut cumulative := []f32{cap: weights.len - 1}
	mut total := f32(0)
	for i, w in weights {
		if !(w >= 0) {
			return none
		}
		if i > 0 {
			cumulative << total
		}
		total += w
	}
	if total == 0 || !is_finite_f32(total) {
		return none
	}
	chosen := uniform_half_open(0, total).sample(mut rng)
	// partition_point(|w| w <= chosen)
	mut lo := 0
	mut hi := cumulative.len
	for lo < hi {
		mid := (lo + hi) / 2
		if cumulative[mid] <= chosen {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return lo
}

// --- 2D shapes -------------------------------------------------------------------

// sample_interior returns a uniformly random point inside the circle
// (MathWorld's disk point picking).
pub fn (c Circle) sample_interior(mut rng rand.PRNG) math.Vec2 {
	theta := random_range(mut rng, 0, tau)
	r_squared := random_range_inclusive(mut rng, 0, c.radius * c.radius)
	r := ops.sqrt(r_squared)
	sin, cos := ops.sin_cos(theta)
	return math.Vec2{r * cos, r * sin}
}

// sample_boundary returns a uniformly random point on the circle.
pub fn (c Circle) sample_boundary(mut rng rand.PRNG) math.Vec2 {
	theta := random_range(mut rng, 0, tau)
	sin, cos := ops.sin_cos(theta)
	return math.Vec2{c.radius * cos, c.radius * sin}
}

// sample_interior returns a uniformly random point inside the sector.
pub fn (s CircularSector) sample_interior(mut rng rand.PRNG) math.Vec2 {
	theta := random_range_inclusive(mut rng, -s.half_angle(), s.half_angle())
	r_squared := random_range_inclusive(mut rng, 0, s.radius() * s.radius())
	r := ops.sqrt(r_squared)
	sin, cos := ops.sin_cos(theta)
	return math.Vec2{r * sin, r * cos}
}

// sample_boundary returns a uniformly random point on the arc or the two
// radii, chosen by length.
pub fn (s CircularSector) sample_boundary(mut rng rand.PRNG) math.Vec2 {
	if random_range_inclusive(mut rng, 0, 1) <= s.arc_length() / s.perimeter() {
		// On the arc.
		theta := frac_pi_2 + random_range(mut rng, -s.half_angle(), s.half_angle())
		return math.vec2_from_angle(theta).mul_scalar(s.radius())
	}
	// On the two straight edges.
	dir := math.vec2_from_angle(frac_pi_2 + s.half_angle()).mul_scalar(s.radius())
	r := random_range(mut rng, -1, 1)
	return dir.mul_scalar(clamp01(-r)) + dir.mul_scalar(clamp01(r)) * math.Vec2{-1, 1}
}

// clamp01 is Rust's `x.clamp(0.0, 1.0)`.
fn clamp01(x f32) f32 {
	mut y := x
	if y < 0 {
		y = 0
	}
	if y > 1 {
		y = 1
	}
	return y
}

// sample_interior returns a uniformly random point between the two circles.
pub fn (a Annulus) sample_interior(mut rng rand.PRNG) math.Vec2 {
	inner_radius := a.inner_circle.radius
	outer_radius := a.outer_circle.radius
	// As for a circle, the radius is weighted by its square.
	r_squared := random_range(mut rng, inner_radius * inner_radius, outer_radius * outer_radius)
	r := ops.sqrt(r_squared)
	theta := random_range(mut rng, 0, tau)
	sin, cos := ops.sin_cos(theta)
	return math.Vec2{r * cos, r * sin}
}

// sample_boundary returns a uniformly random point on either circle, chosen
// by perimeter.
pub fn (a Annulus) sample_boundary(mut rng rand.PRNG) math.Vec2 {
	total_perimeter := a.inner_circle.perimeter() + a.outer_circle.perimeter()
	inner_prob := f64(a.inner_circle.perimeter() / total_perimeter)
	if random_bool(mut rng, inner_prob) {
		return a.inner_circle.sample_boundary(mut rng)
	}
	return a.outer_circle.sample_boundary(mut rng)
}

// sample_interior returns a uniformly random point inside the rhombus.
pub fn (r Rhombus) sample_interior(mut rng rand.PRNG) math.Vec2 {
	x := random_range_inclusive(mut rng, 0, 1)
	y := random_range_inclusive(mut rng, 0, 1)
	unit_p := math.vec2_neg_x + math.vec2_one.mul_scalar(x) + math.Vec2{y, -y}
	return unit_p * r.half_diagonals
}

// sample_boundary returns a uniformly random point on the rhombus's edges.
pub fn (r Rhombus) sample_boundary(mut rng rand.PRNG) math.Vec2 {
	x := random_range_inclusive(mut rng, -1, 1)
	y_sign := sign_from_bit(mut rng)
	y := (f32(1) - ops.abs(x)) * y_sign
	return math.Vec2{x, y} * r.half_diagonals
}

// sample_interior returns a uniformly random point inside the rectangle.
pub fn (r Rectangle) sample_interior(mut rng rand.PRNG) math.Vec2 {
	x := random_range_inclusive(mut rng, -r.half_size.x, r.half_size.x)
	y := random_range_inclusive(mut rng, -r.half_size.y, r.half_size.y)
	return math.Vec2{x, y}
}

// sample_boundary returns a uniformly random point on the rectangle's
// edges, choosing a pair of sides by length; zero for an empty rectangle.
pub fn (r Rectangle) sample_boundary(mut rng rand.PRNG) math.Vec2 {
	primary_side := random_range(mut rng, -1, 1)
	other_side := sign_from_bit(mut rng)
	if r.half_size.x + r.half_size.y > 0 {
		if random_bool(mut rng, f64(r.half_size.x / (r.half_size.x + r.half_size.y))) {
			return math.Vec2{primary_side, other_side} * r.half_size
		}
		return math.Vec2{other_side, primary_side} * r.half_size
	}
	return math.vec2_zero
}

// sample_interior returns a uniformly random point inside the triangle.
pub fn (t Triangle2d) sample_interior(mut rng rand.PRNG) math.Vec2 {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	ab := b - a
	ac := c - a
	// Points on the parallelogram, folded back into the triangle.
	u := random_range_inclusive(mut rng, 0, 1)
	v := random_range_inclusive(mut rng, 0, 1)
	if u + v > 1 {
		u1 := f32(1) - v
		v1 := f32(1) - u
		return a + (ab.mul_scalar(u1) + ac.mul_scalar(v1))
	}
	return a + (ab.mul_scalar(u) + ac.mul_scalar(v))
}

// sample_boundary returns a uniformly random point on the triangle's edges,
// choosing an edge by length; vertex a for a degenerate point triangle.
pub fn (t Triangle2d) sample_boundary(mut rng rand.PRNG) math.Vec2 {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	ab := b - a
	ac := c - a
	bc := c - b
	s := random_range_inclusive(mut rng, 0, 1)
	idx := weighted_index(mut rng, [ab.length(), ac.length(), bc.length()]) or { return a }
	return match idx {
		0 { a.lerp(b, s) }
		1 { a.lerp(c, s) }
		else { b.lerp(c, s) }
	}
}

// sample_interior returns a uniformly random point inside the capsule
// (oriented along y).
pub fn (c Capsule2d) sample_interior(mut rng rand.PRNG) math.Vec2 {
	rectangle_area := c.half_length * c.radius * f32(4)
	capsule_area := rectangle_area + pi * c.radius * c.radius
	if capsule_area > 0 {
		// Inside the rectangle?
		if random_bool(mut rng, f64(rectangle_area / capsule_area)) {
			return c.to_inner_rectangle().sample_interior(mut rng)
		}
		point := Circle{c.radius}.sample_interior(mut rng)
		// Up to the top half-circle, or down to the bottom one.
		if point.y > 0 {
			return point + math.vec2_y.mul_scalar(c.half_length)
		}
		return point - math.vec2_y.mul_scalar(c.half_length)
	}
	return math.vec2_zero
}

// sample_boundary returns a uniformly random point on the capsule's
// outline (oriented along y).
pub fn (c Capsule2d) sample_boundary(mut rng rand.PRNG) math.Vec2 {
	rectangle_surface := f32(4) * c.half_length
	capsule_surface := rectangle_surface + tau * c.radius
	if capsule_surface > 0 {
		if random_bool(mut rng, f64(rectangle_surface / capsule_surface)) {
			side_distance := random_range_inclusive(mut rng, f32(-2) * c.half_length, f32(2) * c.half_length)
			if side_distance < 0 {
				return math.Vec2{c.radius, side_distance + c.half_length}
			}
			return math.Vec2{-c.radius, side_distance - c.half_length}
		}
		point := Circle{c.radius}.sample_boundary(mut rng)
		if point.y > 0 {
			return point + math.vec2_y.mul_scalar(c.half_length)
		}
		return point - math.vec2_y.mul_scalar(c.half_length)
	}
	return math.vec2_zero
}

// --- 3D shapes -------------------------------------------------------------------

// sample_unit_sphere_boundary is a uniformly random point on the unit
// sphere (Archimedes: z uniform, angle uniform).
fn sample_unit_sphere_boundary(mut rng rand.PRNG) math.Vec3 {
	z := random_range_inclusive(mut rng, -1, 1)
	a_sin, a_cos := ops.sin_cos(random_range_inclusive(mut rng, -pi, pi))
	c := ops.sqrt(f32(1) - z * z)
	return math.vec3(a_sin * c, a_cos * c, z)
}

// sample_interior returns a uniformly random point inside the sphere.
pub fn (s Sphere) sample_interior(mut rng rand.PRNG) math.Vec3 {
	r_cubed := random_range_inclusive(mut rng, 0, s.radius * s.radius * s.radius)
	r := ops.cbrt(r_cubed)
	return sample_unit_sphere_boundary(mut rng).mul_scalar(r)
}

// sample_boundary returns a uniformly random point on the sphere.
pub fn (s Sphere) sample_boundary(mut rng rand.PRNG) math.Vec3 {
	return sample_unit_sphere_boundary(mut rng).mul_scalar(s.radius)
}

// sample_interior returns a uniformly random point inside the cuboid.
pub fn (c Cuboid) sample_interior(mut rng rand.PRNG) math.Vec3 {
	x := random_range_inclusive(mut rng, -c.half_size.x, c.half_size.x)
	y := random_range_inclusive(mut rng, -c.half_size.y, c.half_size.y)
	z := random_range_inclusive(mut rng, -c.half_size.z, c.half_size.z)
	return math.vec3(x, y, z)
}

// sample_boundary returns a uniformly random point on the cuboid's faces,
// choosing a pair of faces by area; zero for a cuboid without area.
pub fn (c Cuboid) sample_boundary(mut rng rand.PRNG) math.Vec3 {
	primary_side1 := random_range(mut rng, -1, 1)
	primary_side2 := random_range(mut rng, -1, 1)
	other_side := sign_from_bit(mut rng)
	h := c.half_size
	idx := weighted_index(mut rng, [h.y * h.z, h.x * h.z, h.x * h.y]) or { return math.vec3_zero }
	return match idx {
		0 { math.vec3(other_side, primary_side1, primary_side2) * h }
		1 { math.vec3(primary_side1, other_side, primary_side2) * h }
		else { math.vec3(primary_side1, primary_side2, other_side) * h }
	}
}

// sample_interior returns a uniformly random point inside the triangle.
pub fn (t Triangle3d) sample_interior(mut rng rand.PRNG) math.Vec3 {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	ab := b - a
	ac := c - a
	u := random_range_inclusive(mut rng, 0, 1)
	v := random_range_inclusive(mut rng, 0, 1)
	if u + v > 1 {
		u1 := f32(1) - v
		v1 := f32(1) - u
		return a + (ab.mul_scalar(u1) + ac.mul_scalar(v1))
	}
	return a + (ab.mul_scalar(u) + ac.mul_scalar(v))
}

// sample_boundary returns a uniformly random point on the triangle's edges,
// choosing an edge by length; vertex a for a degenerate point triangle.
pub fn (t Triangle3d) sample_boundary(mut rng rand.PRNG) math.Vec3 {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	ab := b - a
	ac := c - a
	bc := c - b
	s := random_range_inclusive(mut rng, 0, 1)
	idx := weighted_index(mut rng, [ab.length(), ac.length(), bc.length()]) or { return a }
	return match idx {
		0 { a.lerp(b, s) }
		1 { a.lerp(c, s) }
		else { b.lerp(c, s) }
	}
}

// sample_interior returns a uniformly random point inside the tetrahedron:
// a point in the unit cube, folded by sorting its coordinates into the
// tetrahedron 0 <= x <= y <= z <= 1, read as barycentric coordinates.
pub fn (t Tetrahedron) sample_interior(mut rng rand.PRNG) math.Vec3 {
	mut coords := [random_range(mut rng, 0, 1), random_range(mut rng, 0, 1),
		random_range(mut rng, 0, 1)]!
	// Sort the three coordinates (Rust's stable sort, ascending).
	if coords[1] < coords[0] {
		coords[0], coords[1] = coords[1], coords[0]
	}
	if coords[2] < coords[1] {
		coords[1], coords[2] = coords[2], coords[1]
		if coords[1] < coords[0] {
			coords[0], coords[1] = coords[1], coords[0]
		}
	}
	a := coords[0]
	b := coords[1] - coords[0]
	c := coords[2] - coords[1]
	d := f32(1) - coords[2]
	v := t.vertices
	return v[0].mul_scalar(a) + v[1].mul_scalar(b) + v[2].mul_scalar(c) + v[3].mul_scalar(d)
}

// sample_boundary returns a uniformly random point on the tetrahedron's
// faces, choosing a face by area; vertex 0 for one without surface area.
pub fn (t Tetrahedron) sample_boundary(mut rng rand.PRNG) math.Vec3 {
	triangles := t.faces()
	areas := [triangles[0].area(), triangles[1].area(), triangles[2].area(), triangles[3].area()]
	mut sum := f32(0)
	for area in areas {
		sum += area
	}
	if sum > 0 {
		idx := weighted_index(mut rng, areas) or { return t.vertices[0] }
		return triangles[idx].sample_interior(mut rng)
	}
	return t.vertices[0]
}

// sample_interior returns a uniformly random point inside the cylinder
// (oriented along y).
pub fn (c Cylinder) sample_interior(mut rng rand.PRNG) math.Vec3 {
	base := c.base().sample_interior(mut rng)
	y := random_range_inclusive(mut rng, -c.half_height, c.half_height)
	return math.vec3(base.x, y, base.y)
}

// sample_boundary returns a uniformly random point on the cylinder's caps
// or side, chosen by area (caps / total = r / (r + h)); zero for a cylinder
// without area.
pub fn (c Cylinder) sample_boundary(mut rng rand.PRNG) math.Vec3 {
	if c.radius + f32(2) * c.half_height > 0 {
		if random_bool(mut rng, f64(c.radius / (c.radius + f32(2) * c.half_height))) {
			base := c.base().sample_interior(mut rng)
			if random_sign_bit(mut rng) {
				return math.vec3(base.x, c.half_height, base.y)
			}
			return math.vec3(base.x, -c.half_height, base.y)
		}
		base := c.base().sample_boundary(mut rng)
		y := random_range_inclusive(mut rng, -c.half_height, c.half_height)
		return math.vec3(base.x, y, base.y)
	}
	return math.vec3_zero
}

// sample_interior returns a uniformly random point inside the capsule
// (oriented along y).
pub fn (c Capsule3d) sample_interior(mut rng rand.PRNG) math.Vec3 {
	cylinder_vol := pi * c.radius * c.radius * f32(2) * c.half_length
	// Plus 4/3 pi r^3.
	capsule_vol := cylinder_vol + f32(4) / f32(3) * pi * c.radius * c.radius * c.radius
	if capsule_vol > 0 {
		// Inside the cylinder?
		if random_bool(mut rng, f64(cylinder_vol / capsule_vol)) {
			return c.to_cylinder().sample_interior(mut rng)
		}
		point := Sphere{c.radius}.sample_interior(mut rng)
		// Up to the top hemisphere, or down to the bottom one.
		if point.y > 0 {
			return point + math.vec3_y.mul_scalar(c.half_length)
		}
		return point - math.vec3_y.mul_scalar(c.half_length)
	}
	return math.vec3_zero
}

// sample_boundary returns a uniformly random point on the capsule's
// surface (oriented along y).
pub fn (c Capsule3d) sample_boundary(mut rng rand.PRNG) math.Vec3 {
	cylinder_surface := tau * c.radius * f32(2) * c.half_length
	capsule_surface := cylinder_surface + f32(4) * pi * c.radius * c.radius
	if capsule_surface > 0 {
		if random_bool(mut rng, f64(cylinder_surface / capsule_surface)) {
			base := Circle{c.radius}.sample_boundary(mut rng)
			y := random_range_inclusive(mut rng, -c.half_length, c.half_length)
			return math.vec3(base.x, y, base.y)
		}
		point := Sphere{c.radius}.sample_boundary(mut rng)
		if point.y > 0 {
			return point + math.vec3_y.mul_scalar(c.half_length)
		}
		return point - math.vec3_y.mul_scalar(c.half_length)
	}
	return math.vec3_zero
}

// sample_interior returns a uniformly random point inside the extrusion:
// a point of the base shape at a random depth. The base shape must be a
// `ShapeSample2d`; for others this compiles and panics when called (Bevy
// rejects it at compile time).
pub fn (e Extrusion[T]) sample_interior(mut rng rand.PRNG) math.Vec3 {
	$if T is ShapeSample2d {
		base_point := e.base_shape.sample_interior(mut rng)
		depth := random_range(mut rng, -e.half_depth, e.half_depth)
		return math.vec3(base_point.x, base_point.y, depth)
	} $else {
		panic('Extrusion.sample_interior: the base shape cannot be sampled (ShapeSample2d)')
	}
}

// sample_boundary returns a uniformly random point on the extrusion's
// surface: a cap, chosen by area against the whole surface, or the side.
// The base shape must be a `ShapeSample2d` and `Measured2d`.
pub fn (e Extrusion[T]) sample_boundary(mut rng rand.PRNG) math.Vec3 {
	$if T is ShapeSample2d {
		$if T is Measured2d {
			base_area := e.base_shape.area()
			total_area := e.area()
			random := random_range(mut rng, 0, total_area)
			if random < base_area {
				p := e.base_shape.sample_interior(mut rng)
				return math.vec3(p.x, p.y, e.half_depth)
			} else if random < f32(2) * base_area {
				p := e.base_shape.sample_interior(mut rng)
				return math.vec3(p.x, p.y, -e.half_depth)
			}
			p := e.base_shape.sample_boundary(mut rng)
			return math.vec3(p.x, p.y, random_range(mut rng, -e.half_depth, e.half_depth))
		} $else {
			panic('Extrusion.sample_boundary: the base shape has no measurements (Measured2d)')
		}
	} $else {
		panic('Extrusion.sample_boundary: the base shape cannot be sampled (ShapeSample2d)')
	}
}
