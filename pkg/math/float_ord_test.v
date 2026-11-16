// Bevy 0.20's `FloatOrd` tests (bevy_math/src/float_ord.rs:103-186).
module math

import volery.pkg.math.libm

const fo_nan = FloatOrd{f32_nan}
const fo_zero = FloatOrd{0.0}
const fo_one = FloatOrd{1.0}

// float_ord.rs:112
fn test_float_ord_eq() {
	assert fo_nan == fo_nan
	assert fo_nan != fo_zero
	assert fo_zero != fo_nan
	assert fo_zero == fo_zero
}

// float_ord.rs:122 (Bevy's `Ordering::Less/Equal/Greater` are -1, 0, 1)
fn test_float_ord_cmp() {
	assert fo_nan.cmp(fo_nan) == 0
	assert fo_nan.cmp(fo_zero) == -1
	assert fo_zero.cmp(fo_nan) == 1
	assert fo_zero.cmp(fo_zero) == 0
	assert fo_one.cmp(fo_zero) == 1
	assert fo_zero.cmp(fo_one) == -1
}

// float_ord.rs:138
fn test_float_ord_cmp_operators() {
	assert !(fo_nan < fo_nan)
	assert fo_nan < fo_zero
	assert !(fo_zero < fo_nan)
	assert !(fo_zero < fo_zero)
	assert fo_zero < fo_one
	assert !(fo_one < fo_zero)

	assert !(fo_nan > fo_nan)
	assert !(fo_nan > fo_zero)
	assert fo_zero > fo_nan
	assert !(fo_zero > fo_zero)
	assert !(fo_zero > fo_one)
	assert fo_one > fo_zero

	assert fo_nan <= fo_nan
	assert fo_nan <= fo_zero
	assert !(fo_zero <= fo_nan)
	assert fo_zero <= fo_zero
	assert fo_zero <= fo_one
	assert !(fo_one <= fo_zero)

	assert fo_nan >= fo_nan
	assert !(fo_nan >= fo_zero)
	assert fo_zero >= fo_nan
	assert fo_zero >= fo_zero
	assert !(fo_zero >= fo_one)
	assert fo_one >= fo_zero
}

// float_ord.rs:170
fn test_float_ord_hash() {
	assert libm.f32_to_bits(-0.0) != libm.f32_to_bits(0.0)
	assert float_ord(-0.0).hash() == float_ord(0.0).hash()

	nan_1 := libm.f32_from_bits(0b0111_1111_1000_0000_0000_0000_0000_0001)
	assert s_is_nan(nan_1)
	nan_2 := libm.f32_from_bits(0b0111_1111_1000_0000_0000_0000_0000_0010)
	assert s_is_nan(nan_2)
	assert libm.f32_to_bits(nan_1) != libm.f32_to_bits(nan_2)
	assert float_ord(nan_1).hash() == float_ord(nan_2).hash()
}

// Not in Bevy: sorting with `cmp` puts NaNs first, distinct values hash
// differently, and `neg`.
fn test_float_ord_sort_and_neg() {
	mut xs := [float_ord(2), float_ord(f32_nan), float_ord(-1), float_ord(0.5)]
	xs.sort_with_compare(fn (a &FloatOrd, b &FloatOrd) int {
		return a.cmp(*b)
	})
	assert s_is_nan(xs[0].value)
	assert xs[1..].map(it.value) == [f32(-1), 0.5, 2]
	assert float_ord(1).hash() != float_ord(2).hash()
	assert float_ord(1).hash_bits() == libm.f32_to_bits(1)
	assert float_ord(3).neg() == float_ord(-3)
	assert float_ord(-0.0) == float_ord(0.0)
}
