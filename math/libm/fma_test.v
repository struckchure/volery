// Tests for the f64 fused multiply-add: the `libm` crate's own unit tests
// (fma.rs), then bit-exact comparison with the platform C library's `fma`,
// which is correctly rounded, so there is exactly one right answer. C is
// called here only as the reference (roadmap Principle 7 applies to engine
// code, not to its tests).
module libm

#include <math.h>

fn C.fma(f64, f64, f64) f64

// --- The crate's tests (fma.rs) ---

// spec_test: 754-2020 says "When the exact result of (a × b) + c is non-zero
// yet the result of fusedMultiplyAdd is zero because of rounding, the zero
// result takes the sign of the exact result".
fn spec_test_f64() {
	x := f64_from_bits(1)
	y := f64_from_bits(1)
	z := 0.0
	assert f64_to_bits(fma(x, y, z)) == 0
	assert f64_to_bits(fma(x, -y, z)) == f64_sign_mask
	assert f64_to_bits(fma(-x, y, z)) == f64_sign_mask
	assert f64_to_bits(fma(-x, -y, z)) == 0
}

fn spec_test_f32() {
	x := f32_from_bits(1)
	y := f32_from_bits(1)
	z := f32(0.0)
	assert f32_to_bits(fmaf(x, y, z)) == 0
	assert f32_to_bits(fmaf(x, -y, z)) == f32_sign_mask
	assert f32_to_bits(fmaf(-x, y, z)) == f32_sign_mask
	assert f32_to_bits(fmaf(-x, -y, z)) == 0
}

// fma.rs: spec_test_f32. (The crate also runs the generic, non-widening
// algorithm at f32; Volery has only the f64 instance of it.)
fn test_spec_test_f32() {
	spec_test_f32()
}

// fma.rs: spec_test_f64. The crate also asserts the UNDERFLOW status, which
// Volery does not compute; the values are checked.
fn test_spec_test_f64() {
	spec_test_f64()
	expect_underflow := [
		// 0x1.0p-1070, 0x1.0p-1070, 0x1.ffffffffffffp-1023 -> 0x0.ffffffffffff8p-1022
		[u64(0x0000_0000_0000_0010), 0x0000_0000_0000_0010, 0x000f_ffff_ffff_fff8,
			0x000f_ffff_ffff_fff8],
		// 0x1.0p-1070, 0x1.0p-1070, -0x1.0p-1022 -> -0x1.0p-1022
		[u64(0x0000_0000_0000_0010), 0x0000_0000_0000_0010, 0x8010_0000_0000_0000,
			0x8010_0000_0000_0000],
	]
	for c in expect_underflow {
		val := fma(f64_from_bits(c[0]), f64_from_bits(c[1]), f64_from_bits(c[2]))
		assert f64_to_bits(val) == c[3]
	}
}

// fma.rs: issue_263
fn test_issue_263() {
	a := f32_from_bits(1266679807)
	b := f32_from_bits(1300234242)
	c := f32_from_bits(1115553792)
	expected := f32_from_bits(1501560833)
	assert fmaf(a, b, c) == expected
}

// fma.rs: fma_segfault. These two inputs caused fma to segfault on release
// due to overflow.
fn test_fma_segfault() {
	t := f64_from_bits(0xbcb0_0000_0000_0000) // -0.0000000000000002220446049250313
	assert fma(t, t, t) == f64_from_bits(0xbcaf_ffff_ffff_fffe) // -0.00000000000000022204460492503126
	m := f64_from_bits(0xbfef_be76_c8b4_3958) // -0.992
	assert fma(m, m, m) == f64_from_bits(0xbf80_40bf_e3b0_3e25) // -0.007936000000000007
}

// fma.rs: fma_sbb
fn test_fma_sbb() {
	min := f64_from_bits(0xffef_ffff_ffff_ffff) // f64::MIN
	one_minus_eps := 1.0 - f64_from_bits(0x3cb0_0000_0000_0000) // 1.0 - f64::EPSILON
	assert fma(-one_minus_eps, min, min) == f64_from_bits(0xfcaf_ffff_ffff_ffff) // -3991680619069439e277
}

// fma.rs: fma_underflow
fn test_fma_underflow() {
	x := f64_from_bits(0x3ca0_0000_0000_0000) // 1.1102230246251565e-16
	y := f64_from_bits(0x80d1_39fa_5c78_b200) // -9.812526705433188e-305
	z := f64_from_bits(0x0000_0000_0000_089d) // 1.0894e-320
	assert fma(x, y, z) == 0.0
}

// --- Harness (as reference_test.v; each _test.v compiles separately) ---

// Rng is xorshift64*, so the inputs are the same on every run.
struct Rng {
mut:
	s u64 = 0x9e37_79b9_7f4a_7c15
}

fn (mut r Rng) next() u64 {
	r.s ^= r.s >> 12
	r.s ^= r.s << 25
	r.s ^= r.s >> 27
	return r.s * 0x2545_f491_4f6c_dd1d
}

const special_f64 = [u64(0), 0x8000_0000_0000_0000, 0x3ff0_0000_0000_0000, 0xbff0_0000_0000_0000,
	0x3fe0_0000_0000_0000, 0xbfe0_0000_0000_0000, 0x4004_0000_0000_0000, 0x4330_0000_0000_0000,
	0x4330_0000_0000_0001, 0x7fef_ffff_ffff_ffff, 0x0000_0000_0000_0001, 0x000f_ffff_ffff_ffff,
	0x0010_0000_0000_0000, 0x7ff0_0000_0000_0000, 0xfff0_0000_0000_0000, 0x7ff8_0000_0000_0000,
	0x3fef_ffff_ffff_ffff, 0x3fdf_ffff_ffff_ffff]

fn inputs_f64(n int) []f64 {
	mut out := special_f64.map(f64_from_bits(it))
	mut r := Rng{}
	for _ in 0 .. n {
		out << f64_from_bits(r.next())
		out << f64(i64(r.next() % 2001) - 1000) / f64(1 + r.next() % 8)
	}
	return out
}

fn same_f64(a f64, b f64) bool {
	return f64_to_bits(a) == f64_to_bits(b) || (a != a && b != b)
}

fn check_fma(x f64, y f64, z f64) {
	a := fma(x, y, z)
	b := C.fma(x, y, z)
	assert same_f64(a, b), 'fma(0x${f64_to_bits(x):016x}, 0x${f64_to_bits(y):016x}, 0x${f64_to_bits(z):016x}): ours 0x${f64_to_bits(a):016x}, C 0x${f64_to_bits(b):016x}'
}

// --- Against the platform's fma ---

fn test_fma_against_c() {
	// Every special value against every special value, as x, y and z.
	sp := special_f64.map(f64_from_bits(it))
	for x in sp {
		for y in sp {
			for z in sp {
				check_fma(x, y, z)
				check_fma(-x, y, z)
			}
		}
	}
	// The harness inputs, as reference_test.v does for fmaf.
	xs := inputs_f64(20_000)
	ys := inputs_f64(20_000).reverse()
	zs := inputs_f64(20_000)[7..]
	for i, x in xs {
		if i < zs.len {
			check_fma(x, ys[i], zs[i])
		}
	}
}

// random_scaled returns a random significand with exponent in [lo, hi].
fn random_scaled(mut r Rng, lo int, hi int) f64 {
	e := u64(lo + int(r.next() % u64(hi - lo + 1)) + 1023)
	return f64_from_bits((r.next() & 0x800f_ffff_ffff_ffff) | (e << 52))
}

// Products whose exact value is close to the sum of z: the result is the
// rounding error of the product (cancellation), down to zero and into
// subnormals.
fn test_fma_cancellation() {
	mut r := Rng{
		s: 0x5151_aaaa_0f0f_c3c3
	}
	for _ in 0 .. 50_000 {
		x := random_scaled(mut r, -30, 30)
		y := random_scaled(mut r, -30, 30)
		p := x * y
		check_fma(x, y, -p)
		check_fma(x, -y, p)
		// One ulp either side of the rounded product.
		check_fma(x, y, -f64_from_bits(f64_to_bits(p) + 1))
		check_fma(x, y, -f64_from_bits(f64_to_bits(p) - 1))
		// The same near the bottom of the range, where the error is subnormal.
		xs := scalbn(x, -540)
		ys := scalbn(y, -500)
		ps := xs * ys
		check_fma(xs, ys, -ps)
		check_fma(xs, ys, -f64_from_bits(f64_to_bits(ps) + 1))
	}
	// x * x - 1 for x = 1 + k ulps: the product's low half decides everything.
	for k in u64(1) .. 2000 {
		x := f64_from_bits(0x3ff0_0000_0000_0000 + k)
		check_fma(x, x, -1)
		check_fma(x, -x, 1)
		check_fma(x, f64_from_bits(0x3fef_ffff_ffff_ffff), -1)
	}
}

// Sums that land exactly halfway between two doubles (ties to even), or one
// sticky bit either side of halfway, at normal, subnormal and overflow scales.
fn test_fma_halfway_cases() {
	// (2^27 + 1)^2 = 2^54 + 2^28 + 1; the ulp there is 4.
	a := f64_from_bits(0x41a0_0000_0200_0000) // 2^27 + 1
	for z in [-3.0, -2.0, -1.0, 0.0, 1.0, 2.0, 3.0, 5.0] {
		check_fma(a, a, z)
		check_fma(a, -a, -z)
	}
	assert fma(a, a, 1) == f64_from_bits(0x4350_0000_0400_0000) // tie rounds to even
	assert fma(a, a, 1 + f64_from_bits(0x3cb0_0000_0000_0000)) == f64_from_bits(0x4350_0000_0400_0001)
	// Random 27-bit odd significands: the product has 53 or 54 bits, so a
	// small z puts the sum at or next to a halfway point.
	mut r := Rng{
		s: 0x0dd0_1234_5678_9abc
	}
	for _ in 0 .. 50_000 {
		ma := (r.next() >> 37) | (u64(1) << 26) | 1
		mb := (r.next() >> 37) | (u64(1) << 26) | 1
		x := f64(ma)
		y := f64(mb)
		for z in [-2.0, -1.0, -0.5, 0.5, 1.0, 2.0] {
			check_fma(x, y, z)
			check_fma(x, y, z + f64_from_bits(0x3cb0_0000_0000_0000) * z)
		}
		// Scaled so the result is subnormal (halfway at the subnormal ulp) or
		// near the overflow threshold.
		for k in [-1074 - 27, -1074 - 40, -1022 - 53, -1022 - 54, 1023 - 53, 1024 - 54] {
			xs := scalbn(x, k)
			for z in [-1.0, 1.0, 0.5] {
				check_fma(xs, y, scalbn(z, k))
			}
			check_fma(xs, y, 0)
			check_fma(xs, -y, 0)
		}
	}
	// Tiny products with z = smallest normal and subnormals.
	for k in 0 .. 64 {
		t := f64_from_bits(u64(1) << k)
		check_fma(t, t, f64_from_bits(0x0010_0000_0000_0000))
		check_fma(t, f64_from_bits(0x3ff8_0000_0000_0000), f64_from_bits(1))
		check_fma(t, f64_from_bits(0x3fe8_0000_0000_0000), -f64_from_bits(1))
	}
}

// Wide gaps between the exponents of x * y and z (z dominates, or the
// product does), which exercise every branch of the alignment shift.
fn test_fma_alignment() {
	mut r := Rng{
		s: 0xa11c_e5ed_beef_0001
	}
	for _ in 0 .. 50_000 {
		x := random_scaled(mut r, -20, 20)
		y := random_scaled(mut r, -20, 20)
		d := int(r.next() % 260) - 130
		z := random_scaled(mut r, d, d)
		check_fma(x, y, z)
		check_fma(x, y, -z)
	}
}
