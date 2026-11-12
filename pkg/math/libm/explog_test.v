// The `libm` crate's own unit tests for the exp/log/pow/hyperbolic family:
// expm1.rs `sanity_check`, exp2.rs `i0_wrap_test` and pow.rs `mod tests`,
// with their names and values.
module libm

const pow_e = 2.71828182845904523536028747135266250 // core::f64::consts::E
const pow_pi = 3.14159265358979323846264338327950288 // core::f64::consts::PI
const f64_min_positive = f64_from_bits(0x0010_0000_0000_0000)
const f64_epsilon = f64_from_bits(0x3cb0_0000_0000_0000)
const f64_max = f64_from_bits(0x7fef_ffff_ffff_ffff)
const f64_nan = f64_from_bits(0x7ff8_0000_0000_0000)
const f64_inf = f64_from_bits(0x7ff0_0000_0000_0000)

fn test_sanity_check() {
	assert expm1(1.1) == 2.0041660239464334
}

fn test_i0_wrap_test() {
	x := -3.0 / 256.0
	assert exp2(x) == f64_from_bits(0x3fef_bdba_3692_d514)
}

// The value sets of pow.rs's tests. Its helpers test_sets*, renamed check_sets*
// because V reserves the test_ prefix for test functions.
fn pos_zero() []f64 {
	return [0.0]
}

fn neg_zero() []f64 {
	return [-0.0]
}

fn pos_one() []f64 {
	return [1.0]
}

fn neg_one() []f64 {
	return [-1.0]
}

fn pos_floats() []f64 {
	return [99.0 / 70.0, pow_e, pow_pi]
}

fn neg_floats() []f64 {
	return [-99.0 / 70.0, -pow_e, -pow_pi]
}

fn pos_small_floats() []f64 {
	return [(1.0 / 2.0), f64_min_positive, f64_epsilon]
}

fn neg_small_floats() []f64 {
	return [-(1.0 / 2.0), -f64_min_positive, -f64_epsilon]
}

fn pos_evens() []f64 {
	return [2.0, 6.0, 8.0, 10.0, 22.0, 100.0, f64_max]
}

fn neg_evens() []f64 {
	return [-f64_max, -100.0, -22.0, -10.0, -8.0, -6.0, -2.0]
}

fn pos_odds() []f64 {
	return [3.0, 7.0]
}

fn neg_odds() []f64 {
	return [-7.0, -3.0]
}

fn nans() []f64 {
	return [f64_nan]
}

fn pos_inf() []f64 {
	return [f64_inf]
}

fn neg_inf() []f64 {
	return [-f64_inf]
}

fn all_sets() [][]f64 {
	return [pos_zero(), neg_zero(), nans(), neg_small_floats(), pos_small_floats(), neg_floats(),
		pos_floats(), neg_evens(), pos_evens(), neg_odds(), pos_odds(), neg_inf(), pos_inf(),
		neg_one(), pos_one()]
}

fn pos_sets() [][]f64 {
	return [pos_zero(), pos_odds(), pos_one(), pos_floats(), pos_evens(), pos_inf()]
}

fn neg_sets() [][]f64 {
	return [neg_zero(), neg_odds(), neg_one(), neg_floats(), neg_evens(), neg_inf()]
}

fn pow_test(base f64, exponent f64, expected f64) {
	res := pow(base, exponent)
	ok := if expected != expected { res != res } else { pow(base, exponent) == expected }
	assert ok, '${base} ** ${exponent} was ${res} instead of ${expected}'
}

fn check_sets_as_base(sets [][]f64, exponent f64, expected f64) {
	for s in sets {
		for val in s {
			pow_test(val, exponent, expected)
		}
	}
}

fn check_sets_as_exponent(base f64, sets [][]f64, expected f64) {
	for s in sets {
		for val in s {
			pow_test(base, val, expected)
		}
	}
}

fn check_sets(sets [][]f64, computed fn (f64) f64, expected fn (f64) f64) {
	for s in sets {
		for val in s {
			exp := expected(val)
			res := computed(val)
			ok := if exp != exp { res != res } else { exp == res }
			assert ok, 'test for ${val} was ${res} instead of ${exp}'
		}
	}
}

fn test_zero_as_exponent() {
	check_sets_as_base(all_sets(), 0.0, 1.0)
	check_sets_as_base(all_sets(), -0.0, 1.0)
}

fn test_one_as_base() {
	check_sets_as_exponent(1.0, all_sets(), 1.0)
}

fn test_nan_inputs() {
	all := all_sets()
	// NAN as the base:
	// (f64::NAN ^ anything *but 0* should be f64::NAN)
	check_sets_as_exponent(f64_nan, all[2..], f64_nan)

	// f64::NAN as the exponent:
	// (anything *but 1* ^ f64::NAN should be f64::NAN)
	check_sets_as_base(all[..(all.len - 2)], f64_nan, f64_nan)
}

fn test_infinity_as_base() {
	pos := pos_sets()
	neg := neg_sets()
	// Positive Infinity as the base:
	// (+Infinity ^ positive anything but 0 and f64::NAN should be +Infinity)
	check_sets_as_exponent(f64_inf, pos[1..], f64_inf)

	// (+Infinity ^ negative anything except 0 and f64::NAN should be 0.0)
	check_sets_as_exponent(f64_inf, neg[1..], 0.0)

	// Negative Infinity as the base:
	// (-Infinity ^ positive odd ints should be -Infinity)
	check_sets_as_exponent(-f64_inf, [pos_odds()], -f64_inf)

	// (-Infinity ^ anything but odd ints should be == -0 ^ (-anything))
	// We can lump in pos/neg odd ints here because they don't seem to
	// cause panics (div by zero) in release mode (I think).
	check_sets(all_sets(), fn (v f64) f64 {
		return pow(-f64_inf, v)
	}, fn (v f64) f64 {
		return pow(-0.0, -v)
	})
}

fn test_infinity_as_exponent() {
	all := all_sets()
	// Positive/Negative base greater than 1:
	// (pos/neg > 1 ^ Infinity should be Infinity - note this excludes f64::NAN as the base)
	check_sets_as_base(all[5..(all.len - 2)], f64_inf, f64_inf)

	// (pos/neg > 1 ^ -Infinity should be 0.0)
	check_sets_as_base(all[5..all.len - 2], -f64_inf, 0.0)

	// Positive/Negative base less than 1:
	base_below_one := [pos_zero(), neg_zero(), neg_small_floats(), pos_small_floats()]

	// (pos/neg < 1 ^ Infinity should be 0.0 - this also excludes f64::NAN as the base)
	check_sets_as_base(base_below_one, f64_inf, 0.0)

	// (pos/neg < 1 ^ -Infinity should be Infinity)
	check_sets_as_base(base_below_one, -f64_inf, f64_inf)

	// Positive/Negative 1 as the base:
	// (pos/neg 1 ^ Infinity should be 1)
	check_sets_as_base([neg_one(), pos_one()], f64_inf, 1.0)

	// (pos/neg 1 ^ -Infinity should be 1)
	check_sets_as_base([neg_one(), pos_one()], -f64_inf, 1.0)
}

fn test_zero_as_base() {
	pos := pos_sets()
	neg := neg_sets()
	// Positive Zero as the base:
	// (+0 ^ anything positive but 0 and f64::NAN should be +0)
	check_sets_as_exponent(0.0, pos[1..], 0.0)

	// (+0 ^ anything negative but 0 and f64::NAN should be Infinity)
	// (this should panic because we're dividing by zero)
	check_sets_as_exponent(0.0, neg[1..], f64_inf)

	// Negative Zero as the base:
	// (-0 ^ anything positive but 0, f64::NAN, and odd ints should be +0)
	check_sets_as_exponent(-0.0, pos[3..], 0.0)

	// (-0 ^ anything negative but 0, f64::NAN, and odd ints should be Infinity)
	// (should panic because of divide by zero)
	check_sets_as_exponent(-0.0, neg[3..], f64_inf)

	// (-0 ^ positive odd ints should be -0)
	check_sets_as_exponent(-0.0, [pos_odds()], -0.0)

	// (-0 ^ negative odd ints should be -Infinity)
	// (should panic because of divide by zero)
	check_sets_as_exponent(-0.0, [neg_odds()], -f64_inf)
}

fn test_special_cases() {
	all := all_sets()
	// One as the exponent:
	// (anything ^ 1 should be anything - i.e. the base)
	check_sets(all, fn (v f64) f64 {
		return pow(v, 1.0)
	}, fn (v f64) f64 {
		return v
	})

	// Negative One as the exponent:
	// (anything ^ -1 should be 1/anything)
	check_sets(all, fn (v f64) f64 {
		return pow(v, -1.0)
	}, fn (v f64) f64 {
		return 1.0 / v
	})

	// Factoring -1 out:
	// (negative anything ^ integer should be (-1 ^ integer) * (positive anything ^ integer))
	for int_set in [pos_zero(), neg_zero(), pos_one(), neg_one(), pos_evens(), neg_evens()] {
		for n in int_set {
			check_sets(all, fn [n] (v f64) f64 {
				return pow(-v, n)
			}, fn [n] (v f64) f64 {
				return pow(-1.0, n) * pow(v, n)
			})
		}
	}

	// Negative base (imaginary results):
	// (-anything except 0 and Infinity ^ non-integer should be NAN)
	neg := neg_sets()
	for set in neg[1..(neg.len - 1)] {
		for val in set {
			check_sets(all[3..7], fn [val] (v f64) f64 {
				return pow(val, v)
			}, fn (_ f64) f64 {
				return f64_nan
			})
		}
	}
}

fn test_normal_cases() {
	assert pow(2.0, 20.0) == f64(1 << 20)
	assert pow(-1.0, 9.0) == -1.0
	assert pow(-1.0, 2.2) != pow(-1.0, 2.2) // NaN
	assert pow(-1.0, -1.14) != pow(-1.0, -1.14) // NaN
}

// fused_probe is a * b + c, which C compilers may contract into one fused
// multiply-add unless contract.v's -ffp-contract=off is in effect.
fn fused_probe(a f64, b f64, c f64) f64 {
	return a * b + c
}

fn test_no_fp_contraction() {
	// a*a = 1 + 2^-26 + 2^-54: rounded first, the 2^-54 is lost.
	a := 1.0 + 1.0 / 134217728.0
	assert fused_probe(a, a, -(1.0 + 1.0 / 67108864.0)) == 0.0
}

// explog_checksum hashes (FNV-1a) the bits of every function in the family
// over 20,000 inputs spread over binary exponents -40 to 11 and both signs.
// Every NaN hashes as one value: the sign and payload of a NaN result are
// the hardware's (x86-64's default NaN is negative, arm64's positive), as in
// Rust's `libm`, while every other result must match bit for bit.
fn canonical_bits32(r f32) u64 {
	return if r != r { u64(0x7fc0_0000) } else { u64(f32_to_bits(r)) }
}

fn canonical_bits64(r f64) u64 {
	return if r != r { u64(0x7ff8_0000_0000_0000) } else { f64_to_bits(r) }
}

fn explog_checksum() u64 {
	mut h := u64(0xcbf2_9ce4_8422_2325)
	mut s := u64(0x2545_f491_4f6c_dd1d)
	f32s := [expf, exp2f, expm1f, logf, log2f, log10f, log1pf, sinhf, coshf, tanhf, asinhf, acoshf,
		atanhf]
	f64s := [exp, exp2, expm1, log, log2, log10, log1p, sinh, cosh, tanh, asinh, acosh, atanh]
	for _ in 0 .. 20_000 {
		s = s * 6364136223846793005 + 1442695040888963407
		e := u64(1023 - 40) + (s >> 58) % 52
		x := f64_from_bits((s & f64_sign_mask) | (e << 52) | ((s * 0x9e37_79b9_7f4a_7c15) & f64_sig_mask))
		y := f64(i64(s >> 40) % 8000) / 100.0
		mut bits := []u64{}
		for f in f32s {
			bits << canonical_bits32(f(f32(x)))
		}
		for f in f64s {
			bits << canonical_bits64(f(x))
		}
		bits << canonical_bits32(powf(f32(fabs(x)), f32(y)))
		bits << canonical_bits64(pow(fabs(x), y))
		for b in bits {
			h = (h ^ b) * 0x0000_0100_0000_01b3
		}
	}
	return h
}

// The pinned value is the same with tcc, clang -prod and gcc -prod on arm64
// (macOS, Linux) and with gcc and gcc -prod on amd64 (Linux), with and
// without assembly (2026-11-11). Before NaNs were canonicalised it differed
// on amd64 only through the sign of NaN results; every other result matched.
// A change means some function no longer returns the same bits on this
// platform or compiler.
fn test_explog_checksum() {
	assert explog_checksum() == 0xaa66_40ec_17ec_a6bb
}
