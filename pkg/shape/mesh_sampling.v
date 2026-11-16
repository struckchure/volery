// Random sampling from triangle meshes: Bevy 0.20's `UniformMeshSampler`
// (bevy_shape src/sampling/mesh_sampling.rs), with the Walker/Vose alias
// table of `rand_distr`'s `WeightedAliasIndex`.
module shape

import rand
import volery.pkg.math

// WeightedErrorKind is why a weighted distribution cannot be built (the
// kinds of `rand_distr`'s `weighted::Error`).
pub enum WeightedErrorKind {
	invalid_input         // no weights, or more than u32 can index
	invalid_weight        // a weight is negative, NaN, or above f32::MAX / n
	insufficient_non_zero // every weight is zero
	overflow              // integer weights only in rand; never returned for f32
}

// WeightedError is returned by `weighted_alias_index` and
// `uniform_mesh_sampler` (`rand_distr`'s `weighted::Error`).
pub struct WeightedError {
	Error
pub:
	kind WeightedErrorKind
}

// msg returns `rand_distr`'s message for the error.
pub fn (e WeightedError) msg() string {
	return match e.kind {
		.invalid_input { 'Weights sequence is empty/too long/unordered' }
		.invalid_weight { 'A weight is negative, too large or not a valid number' }
		.insufficient_non_zero { 'Not enough weights > zero' }
		.overflow { 'Overflow when summing weights' }
	}
}

// WeightedAliasIndex draws index i with probability weights[i] / sum in
// constant time (`rand_distr`'s `WeightedAliasIndex<f32>`, Vose's alias
// method).
pub struct WeightedAliasIndex {
	aliases                   []int
	no_alias_odds             []f32
	uniform_within_weight_sum UniformF32
}

// weighted_alias_index builds the alias table for `weights`.
pub fn weighted_alias_index(weights []f32) !WeightedAliasIndex {
	n := weights.len
	if n == 0 || u64(n) > u64(max_u32) {
		return WeightedError{
			kind: .invalid_input
		}
	}
	// Each weight must be at most f32::MAX / n, so the sum stays finite.
	max_weight_size := math.f32_max / f32(n)
	for w in weights {
		if !(w >= 0 && w <= max_weight_size) {
			return WeightedError{
				kind: .invalid_weight
			}
		}
	}
	// The sum is 100% of the no-alias odds; clamped against rounding.
	mut weight_sum := pairwise_sum(weights)
	if weight_sum > math.f32_max {
		weight_sum = math.f32_max
	}
	if weight_sum == 0 {
		return WeightedError{
			kind: .insufficient_non_zero
		}
	}
	n_converted := f32(n)
	mut no_alias_odds := []f32{len: n}
	for i, w in weights {
		// Scaled so the average is `weight_sum`; clamped against rounding.
		odds := w * n_converted
		no_alias_odds[i] = if odds > math.f32_max { math.f32_max } else { odds }
	}
	mut aliases := []int{len: n}
	mut smalls := []int{cap: n}
	mut bigs := []int{cap: n}
	for i, odds in no_alias_odds {
		if odds < weight_sum {
			smalls << i
		} else {
			bigs << i
		}
	}
	for smalls.len > 0 && bigs.len > 0 {
		s := smalls.pop()
		b := bigs.pop()
		aliases[s] = b
		no_alias_odds[b] = no_alias_odds[b] - weight_sum + no_alias_odds[s]
		if no_alias_odds[b] < weight_sum {
			smalls << b
		} else {
			bigs << b
		}
	}
	// Whatever is left is (up to rounding) exactly `weight_sum`: never alias.
	for i in smalls {
		no_alias_odds[i] = weight_sum
	}
	for i in bigs {
		no_alias_odds[i] = weight_sum
	}
	return WeightedAliasIndex{
		aliases:                   aliases
		no_alias_odds:             no_alias_odds
		uniform_within_weight_sum: uniform_half_open(0, weight_sum)
	}
}

// pairwise_sum is `rand_distr`'s sum of float weights: plain left-to-right
// up to 32 values, otherwise the two halves summed separately.
fn pairwise_sum(values []f32) f32 {
	if values.len <= 32 {
		mut s := f32(0)
		for v in values {
			s += v
		}
		return s
	}
	mid := values.len / 2
	return pairwise_sum(values[..mid]) + pairwise_sum(values[mid..])
}

// sample draws an index.
pub fn (w WeightedAliasIndex) sample(mut rng rand.PRNG) int {
	candidate := int(rng.u32n(u32(w.aliases.len)) or { 0 })
	if w.no_alias_odds[candidate] > w.uniform_within_weight_sum.sample(mut rng) {
		return candidate
	}
	return w.aliases[candidate]
}

// UniformMeshSampler draws points uniformly from the surface of a set of
// triangles: a triangle chosen by area, then a point inside it (Bevy's
// `UniformMeshSampler`).
pub struct UniformMeshSampler {
	triangles         []Triangle3d
	face_distribution WeightedAliasIndex
}

// uniform_mesh_sampler builds a sampler over `triangles`, or a
// `WeightedError` when their areas cannot form a distribution (most notably
// when the total area is zero). Bevy's `UniformMeshSampler::try_new`.
pub fn uniform_mesh_sampler(triangles []Triangle3d) !UniformMeshSampler {
	mut areas := []f32{cap: triangles.len}
	for t in triangles {
		areas << t.area()
	}
	face_distribution := weighted_alias_index(areas)!
	return UniformMeshSampler{
		triangles:         triangles.clone()
		face_distribution: face_distribution
	}
}

// sample draws one point.
pub fn (s UniformMeshSampler) sample(mut rng rand.PRNG) math.Vec3 {
	face_index := s.face_distribution.sample(mut rng)
	return s.triangles[face_index].sample_interior(mut rng)
}

// sample_iter draws `n` points (Bevy's `sample_iter(rng).take(n)`).
pub fn (s UniformMeshSampler) sample_iter(mut rng rand.PRNG, n int) []math.Vec3 {
	mut out := []math.Vec3{cap: n}
	for _ in 0 .. n {
		out << s.sample(mut rng)
	}
	return out
}
