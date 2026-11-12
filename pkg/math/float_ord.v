// Bevy 0.20's `FloatOrd` (bevy_math/src/float_ord.rs): an f32 with a total
// order and a hash, for sorting floats and using them as keys.
module math

import volery.pkg.math.libm

// FloatOrd orders f32 values totally: every NaN equals every other NaN and
// sorts below all numbers; otherwise it agrees with ordinary comparison
// (Bevy's `FloatOrd`). V's `<`, `>`, `<=`, `>=`, `==` and `!=` all follow
// Bevy's rules, since V derives the others from `<` and `==`.
pub struct FloatOrd {
pub mut:
	value f32
}

// float_ord wraps `v`.
pub fn float_ord(v f32) FloatOrd {
	return FloatOrd{v}
}

// le is Bevy's `<=`: true when `a` is NaN, else ordinary `<=`.
fn (a FloatOrd) le(b FloatOrd) bool {
	return s_is_nan(a.value) || a.value <= b.value
}

// < is Bevy's `lt`: `!(b <= a)`.
pub fn (a FloatOrd) < (b FloatOrd) bool {
	return !b.le(a)
}

// == treats all NaNs as equal; otherwise ordinary equality (so -0 == 0).
pub fn (a FloatOrd) == (b FloatOrd) bool {
	if s_is_nan(a.value) {
		return s_is_nan(b.value)
	}
	return a.value == b.value
}

// cmp returns -1, 0 or 1 as `a` is less than, equal to or greater than `b`
// (Bevy's `Ord::cmp`; V has no `Ordering`, and sort callbacks use ints).
pub fn (a FloatOrd) cmp(b FloatOrd) int {
	if a > b {
		return 1
	} else if a < b {
		return -1
	}
	return 0
}

// neg negates the value (Bevy's `-f`).
pub fn (a FloatOrd) neg() FloatOrd {
	return FloatOrd{-a.value}
}

// hash_bits returns the bits Bevy hashes: one canonical NaN for every NaN,
// +0 for both zeros, and the value's own bits otherwise. Equal values have
// equal bits, so it works as a map key.
pub fn (a FloatOrd) hash_bits() u32 {
	if s_is_nan(a.value) {
		return libm.f32_to_bits(f32_nan)
	} else if a.value == 0 {
		return 0
	}
	return libm.f32_to_bits(a.value)
}

// hash returns a 64-bit hash of `hash_bits` (the splitmix64 finaliser);
// equal values hash equally (Bevy's `Hash`).
pub fn (a FloatOrd) hash() u64 {
	mut z := u64(a.hash_bits()) + u64(0x9e3779b97f4a7c15)
	z = (z ^ (z >> 30)) * u64(0xbf58476d1ce4e5b9)
	z = (z ^ (z >> 27)) * u64(0x94d049bb133111eb)
	return z ^ (z >> 31)
}

// str formats the value.
pub fn (a FloatOrd) str() string {
	return s_str(a.value)
}
