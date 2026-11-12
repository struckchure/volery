// Tests for asin, acos, atan, atan2, cbrt and hypot (f32 and f64): the
// `libm` crate's own unit tests, then a comparison with the platform C
// library measured in ulps. These functions are not correctly rounded (except
// `cbrt`), so the platform's results may differ by an ulp; the bound is 1.
// C is called here only as the reference (roadmap Principle 7 applies to
// engine code, not to its tests).
module libm

import math.big

#include <math.h>

fn C.asinf(f32) f32
fn C.acosf(f32) f32
fn C.atanf(f32) f32
fn C.atan2f(f32, f32) f32
fn C.cbrtf(f32) f32
fn C.hypotf(f32, f32) f32
fn C.asin(f64) f64
fn C.acos(f64) f64
fn C.atan(f64) f64
fn C.atan2(f64, f64) f64
fn C.cbrt(f64) f64
fn C.hypot(f64, f64) f64

// --- The crate's tests (atan.rs, atan2.rs, cbrt.rs) ---

const frac_pi_2 = f64_from_bits(0x3ff9_21fb_5444_2d18)
const frac_pi_3 = f64_from_bits(0x3ff0_c152_382d_7366)
const frac_pi_4 = f64_from_bits(0x3fe9_21fb_5444_2d18)
const frac_pi_6 = f64_from_bits(0x3fe0_c152_382d_7366)

// atan.rs: sanity_check
fn test_atan_sanity_check() {
	cases := [
		[sqrt(3.0) / 3.0, frac_pi_6],
		[1.0, frac_pi_4],
		[sqrt(3.0), frac_pi_3],
		[-sqrt(3.0) / 3.0, -frac_pi_6],
		[-1.0, -frac_pi_4],
		[-sqrt(3.0), -frac_pi_3],
	]
	for c in cases {
		input, answer := c[0], c[1]
		assert (atan(input) - answer) / answer < 1e-5, 'atan(${input * 16.0}/16) = ${answer}, actual: ${atan(input)}'
	}
}

// atan.rs: zero
fn test_atan_zero() {
	assert atan(0.0) == 0.0
}

// atan.rs: infinity
fn test_atan_infinity() {
	assert atan(f64_from_bits(f64_exp_mask)) == frac_pi_2
}

// atan.rs: minus_infinity
fn test_atan_minus_infinity() {
	assert atan(f64_from_bits(f64_exp_mask | f64_sign_mask)) == -frac_pi_2
}

// atan.rs: nan
fn test_atan_nan() {
	r := atan(nan_f64)
	assert r != r
}

// atan2.rs: sanity_check
fn test_atan2_sanity_check() {
	assert atan2(0.0, 1.0) == 0.0
	assert atan2(0.0, -1.0) == atan2_pi
	assert atan2(-0.0, -1.0) == -atan2_pi
	assert atan2(3.0, 2.0) == atan(3.0 / 2.0)
	assert atan2(2.0, -1.0) == atan(2.0 / -1.0) + atan2_pi
	assert atan2(-2.0, -1.0) == atan(-2.0 / -1.0) - atan2_pi
}

// cbrt.rs: spot_checks
fn test_cbrt_spot_checks() {
	// Exposes a rounding mode problem.
	assert f64_to_bits(cbrt(f64_from_bits(0xf7f7_92b2_8f60_0000))) == 0xd29c_e686_55d9_62f3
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

const special_f32 = [u32(0), 0x8000_0000, 0x3f80_0000, 0xbf80_0000, 0x3f00_0000, 0xbf00_0000,
	0x3fc0_0000, 0x4020_0000, 0xc020_0000, 0x3eff_ffff, 0x4b00_0000, 0x4b00_0001, 0x4b7f_ffff,
	0x7f7f_ffff, 0xff7f_ffff, 0x0000_0001, 0x8000_0001, 0x007f_ffff, 0x0080_0000, 0x7f80_0000,
	0xff80_0000, 0x7fc0_0000, 0x3f7f_ffff, 0x3f80_0001]

const special_f64 = [u64(0), 0x8000_0000_0000_0000, 0x3ff0_0000_0000_0000, 0xbff0_0000_0000_0000,
	0x3fe0_0000_0000_0000, 0xbfe0_0000_0000_0000, 0x4004_0000_0000_0000, 0x4330_0000_0000_0000,
	0x4330_0000_0000_0001, 0x7fef_ffff_ffff_ffff, 0x0000_0000_0000_0001, 0x000f_ffff_ffff_ffff,
	0x0010_0000_0000_0000, 0x7ff0_0000_0000_0000, 0xfff0_0000_0000_0000, 0x7ff8_0000_0000_0000,
	0x3fef_ffff_ffff_ffff, 0x3fdf_ffff_ffff_ffff]

fn inputs_f32(n int) []f32 {
	mut out := special_f32.map(f32_from_bits(it))
	mut r := Rng{}
	for _ in 0 .. n {
		out << f32_from_bits(u32(r.next() >> 32))
		// Also values near integers and small magnitudes, where rounding matters.
		out << f32(i64(r.next() % 2001) - 1000) / f32(1 + r.next() % 8)
	}
	return out
}

fn inputs_f64(n int) []f64 {
	mut out := special_f64.map(f64_from_bits(it))
	mut r := Rng{}
	for _ in 0 .. n {
		out << f64_from_bits(r.next())
		out << f64(i64(r.next() % 2001) - 1000) / f64(1 + r.next() % 8)
	}
	return out
}

fn same_f32(a f32, b f32) bool {
	return f32_to_bits(a) == f32_to_bits(b) || (a != a && b != b)
}

fn same_f64(a f64, b f64) bool {
	return f64_to_bits(a) == f64_to_bits(b) || (a != a && b != b)
}

// Extra inputs for this family: every |x| < 1 by bit pattern and uniformly
// by value (the domain of asin and acos), and magnitudes within 2^±20 of 1
// (where atan's reduction intervals and atan2's quadrants are exercised).
fn unit_f32(n int) []f32 {
	mut out := []f32{}
	mut r := Rng{
		s: 0x0123_4567_89ab_cdef
	}
	for _ in 0 .. n {
		sign := u32(r.next() >> 63) << 31
		out << f32_from_bits(u32(r.next() >> 32) % 0x3f80_0000 | sign)
		v := f32(r.next() >> 40) / f32(1 << 24)
		out << if sign != 0 { -v } else { v }
	}
	return out
}

fn unit_f64(n int) []f64 {
	mut out := []f64{}
	mut r := Rng{
		s: 0x0123_4567_89ab_cdef
	}
	for _ in 0 .. n {
		sign := (r.next() >> 63) << 63
		out << f64_from_bits(r.next() % 0x3ff0_0000_0000_0000 | sign)
		v := f64(r.next() >> 11) / f64(u64(1) << 53)
		out << if sign != 0 { -v } else { v }
	}
	return out
}

fn moderate_f32(n int) []f32 {
	mut out := []f32{}
	mut r := Rng{
		s: 0xfeed_face_cafe_beef
	}
	for _ in 0 .. n {
		bits := u32(r.next() >> 32)
		e := u32(127 - 20 + r.next() % 41)
		out << f32_from_bits((bits & 0x807f_ffff) | (e << 23))
	}
	return out
}

fn moderate_f64(n int) []f64 {
	mut out := []f64{}
	mut r := Rng{
		s: 0xfeed_face_cafe_beef
	}
	for _ in 0 .. n {
		bits := r.next()
		e := 1023 - 20 + r.next() % 41
		out << f64_from_bits((bits & 0x800f_ffff_ffff_ffff) | (e << 52))
	}
	return out
}

// --- Error in ulps ---

// ord_f32 maps a float to an integer that counts representable values, so
// the difference of two is their distance in ulps. -0 sits one below +0, so
// a wrong sign of zero counts as one ulp.
fn ord_f32(a f32) i64 {
	u := f32_to_bits(a)
	return if u >> 31 != 0 { -i64(u & 0x7fff_ffff) - 1 } else { i64(u) }
}

fn ord_f64(a f64) i64 {
	u := f64_to_bits(a)
	return if u >> 63 != 0 { -i64(u & 0x7fff_ffff_ffff_ffff) - 1 } else { i64(u) }
}

const ulp_nan_mismatch = i64(1) << 62

fn ulps_f32(a f32, b f32) i64 {
	if a != a || b != b {
		return if a != a && b != b { 0 } else { ulp_nan_mismatch }
	}
	d := ord_f32(a) - ord_f32(b)
	return if d < 0 { -d } else { d }
}

fn ulps_f64(a f64, b f64) i64 {
	if a != a || b != b {
		return if a != a && b != b { 0 } else { ulp_nan_mismatch }
	}
	d := ord_f64(a) - ord_f64(b)
	return if d < 0 { -d } else { d }
}

struct UlpStats {
	name string
mut:
	n     int
	exact int
	max   i64
	worst string
}

// add records one result and reports whether it is a new worst case, for
// which the caller then sets `worst` (formatting every input is slow).
fn (mut s UlpStats) add(u i64, exact bool) bool {
	s.n++
	if exact {
		s.exact++
	}
	if u > s.max {
		s.max = u
		return true
	}
	return false
}

fn (s UlpStats) check() {
	pct := 100.0 * f64(s.exact) / f64(s.n)
	println('| ${s.name:-7} | ${s.max} | ${pct:.3f}% | (${s.n} inputs)')
	assert s.max <= 1, '${s.name}: ${s.max} ulps at ${s.worst}'
}

fn ulp1_f32(name string, xs []f32, ours fn (f32) f32, theirs fn (f32) f32) {
	mut s := UlpStats{
		name: name
	}
	for x in xs {
		a := ours(x)
		b := theirs(x)
		if s.add(ulps_f32(a, b), same_f32(a, b)) {
			s.worst = '0x${f32_to_bits(x):08x}: ours 0x${f32_to_bits(a):08x}, C 0x${f32_to_bits(b):08x}'
		}
	}
	s.check()
}

fn ulp1_f64(name string, xs []f64, ours fn (f64) f64, theirs fn (f64) f64) {
	mut s := UlpStats{
		name: name
	}
	for x in xs {
		a := ours(x)
		b := theirs(x)
		if s.add(ulps_f64(a, b), same_f64(a, b)) {
			s.worst = '0x${f64_to_bits(x):016x}: ours 0x${f64_to_bits(a):016x}, C 0x${f64_to_bits(b):016x}'
		}
	}
	s.check()
}

fn ulp2_f32(name string, xs []f32, ys []f32, ours fn (f32, f32) f32, theirs fn (f32, f32) f32) {
	mut s := UlpStats{
		name: name
	}
	for i, x in xs {
		y := ys[i]
		a := ours(x, y)
		b := theirs(x, y)
		if s.add(ulps_f32(a, b), same_f32(a, b)) {
			s.worst = '(0x${f32_to_bits(x):08x}, 0x${f32_to_bits(y):08x}): ours 0x${f32_to_bits(a):08x}, C 0x${f32_to_bits(b):08x}'
		}
	}
	s.check()
}

fn ulp2_f64(name string, xs []f64, ys []f64, ours fn (f64, f64) f64, theirs fn (f64, f64) f64) {
	mut s := UlpStats{
		name: name
	}
	for i, x in xs {
		y := ys[i]
		a := ours(x, y)
		b := theirs(x, y)
		if s.add(ulps_f64(a, b), same_f64(a, b)) {
			s.worst = '(0x${f64_to_bits(x):016x}, 0x${f64_to_bits(y):016x}): ours 0x${f64_to_bits(a):016x}, C 0x${f64_to_bits(b):016x}'
		}
	}
	s.check()
}

// pairs returns xs paired with ys = xs reversed, plus the moderate pairs.
fn pairs_f32() ([]f32, []f32) {
	mut xs := inputs_f32(100_000)
	mut ys := inputs_f32(100_000).reverse()
	m := moderate_f32(200_000)
	xs << m[..100_000]
	ys << m[100_000..]
	return xs, ys
}

fn pairs_f64() ([]f64, []f64) {
	mut xs := inputs_f64(100_000)
	mut ys := inputs_f64(100_000).reverse()
	m := moderate_f64(200_000)
	xs << m[..100_000]
	ys << m[100_000..]
	return xs, ys
}

fn test_f32_against_c() {
	mut xs := inputs_f32(100_000)
	xs << unit_f32(100_000)
	xs << moderate_f32(100_000)
	ulp1_f32('asinf', xs, asinf, fn (x f32) f32 {
		return C.asinf(x)
	})
	ulp1_f32('acosf', xs, acosf, fn (x f32) f32 {
		return C.acosf(x)
	})
	ulp1_f32('atanf', xs, atanf, fn (x f32) f32 {
		return C.atanf(x)
	})
	ulp1_f32('cbrtf', xs, cbrtf, fn (x f32) f32 {
		return C.cbrtf(x)
	})
	ys, xs2 := pairs_f32()
	ulp2_f32('atan2f', ys, xs2, atan2f, fn (y f32, x f32) f32 {
		return C.atan2f(y, x)
	})
	ulp2_f32('hypotf', ys, xs2, hypotf, fn (x f32, y f32) f32 {
		return C.hypotf(x, y)
	})
}

fn test_f64_against_c() {
	mut xs := inputs_f64(100_000)
	xs << unit_f64(100_000)
	xs << moderate_f64(100_000)
	ulp1_f64('asin', xs, asin, fn (x f64) f64 {
		return C.asin(x)
	})
	ulp1_f64('acos', xs, acos, fn (x f64) f64 {
		return C.acos(x)
	})
	ulp1_f64('atan', xs, atan, fn (x f64) f64 {
		return C.atan(x)
	})
	// cbrt is not compared within 1 ulp of the platform: ours is correctly
	// rounded (proved in test_cbrt_correctly_rounded), while glibc's cbrt is
	// off by up to 2.55 ulp (x = 0xb58813aaa59a2362, checked against an
	// 80-digit reference; found in the Linux container, 2026-11-11).
	ys, xs2 := pairs_f64()
	ulp2_f64('atan2', ys, xs2, atan2, fn (y f64, x f64) f64 {
		return C.atan2(y, x)
	})
	ulp2_f64('hypot', ys, xs2, hypot, fn (x f64, y f64) f64 {
		return C.hypot(x, y)
	})
}

fn test_special_values() {
	// Exact results the crate's code is written to give.
	assert asinf(1) == f32(f64(1) * asinf_pio2)
	assert acosf(1) == 0 && acos(1) == 0
	assert asin(-1) == -asin_pio2_hi
	assert same_f32(atan2f(f32_from_bits(f32_sign_mask), 1), f32_from_bits(f32_sign_mask))
	assert same_f64(atan2(-0.0, 2), f64_from_bits(f64_sign_mask))
	assert hypot(f64_from_bits(f64_exp_mask), nan_f64) == f64_from_bits(f64_exp_mask)
	assert hypotf(nan_f32, f32_from_bits(f32_exp_mask | f32_sign_mask)) == f32_from_bits(f32_exp_mask)
	assert cbrt(27) == 3 && cbrt(-8) == -2 && cbrtf(27) == 3
	assert same_f64(cbrt(-0.0), f64_from_bits(f64_sign_mask))
	r := asinf(2)
	assert r != r
}

// --- cbrt is correctly rounded: an exact check, independent of the platform ---

// dyadic returns |x| (finite) as m * 2^e with an integer m.
fn dyadic(x f64) (u64, int) {
	u := f64_to_bits(x) & ~f64_sign_mask
	e := int(u >> 52)
	m := u & f64_sig_mask
	if e == 0 {
		return m, -1074
	}
	return m | f64_implicit_bit, e - 1075
}

// cube_mid_cmp compares ((a + b) / 2)^3 with c, exactly (a, b, c positive
// and finite): -1, 0 or 1.
fn cube_mid_cmp(a f64, b f64, c f64) int {
	ma, ea := dyadic(a)
	mb, eb := dyadic(b)
	mc, ec := dyadic(c)
	e := if ea < eb { ea } else { eb }
	s := big.integer_from_u64(ma).left_shift(u32(ea - e)) +
		big.integer_from_u64(mb).left_shift(u32(eb - e))
	// ((s * 2^e) / 2)^3 = s^3 * 2^(3e - 3), against mc * 2^ec.
	mut lhs := s.pow(3)
	mut rhs := big.integer_from_u64(mc)
	le := 3 * e - 3
	if le > ec {
		lhs = lhs.left_shift(u32(le - ec))
	} else {
		rhs = rhs.left_shift(u32(ec - le))
	}
	return if lhs < rhs {
		-1
	} else if lhs == rhs {
		0
	} else {
		1
	}
}

// is_nearest_cbrt reports whether y is cbrt(x) correctly rounded: |x| lies
// between the cubes of the midpoints around |y|.
fn is_nearest_cbrt(x f64, y f64) bool {
	ax := fabs(x)
	ay := fabs(y)
	if (f64_to_bits(x) ^ f64_to_bits(y)) >> 63 != 0 {
		return false
	}
	below := f64_from_bits(f64_to_bits(ay) - 1)
	above := f64_from_bits(f64_to_bits(ay) + 1)
	return cube_mid_cmp(below, ay, ax) <= 0 && cube_mid_cmp(ay, above, ax) >= 0
}

fn test_cbrt_correctly_rounded() {
	mut xs := inputs_f64(20_000)
	xs << moderate_f64(20_000)
	// The two round-to-nearest hard cases cbrt special-cases, scaled by
	// cubes of powers of two and negated.
	for hard in [u64(0x4009_b782_23aa_307c), 0x401a_202b_fc89_ddff] {
		for k in [-300, -1, 0, 1, 300] {
			h := scalbn(f64_from_bits(hard), 3 * k)
			xs << h
			xs << -h
		}
	}
	// glibc's cbrt is 2.55 ulp off here; ours must still be correctly rounded.
	xs << f64_from_bits(0xb588_13aa_a59a_2362)
	mut checked := 0
	mut platform_wrong := 0
	for x in xs {
		if x != x || x == 0 || fabs(x) == f64_from_bits(f64_exp_mask) {
			continue
		}
		y := cbrt(x)
		assert is_nearest_cbrt(x, y), 'cbrt(0x${f64_to_bits(x):016x}) = 0x${f64_to_bits(y):016x} is not correctly rounded'
		if !same_f64(y, C.cbrt(x)) {
			assert !is_nearest_cbrt(x, C.cbrt(x))
			platform_wrong++
		}
		checked++
	}
	println('cbrt: ${checked} results proved correctly rounded; the platform cbrt was off by an ulp on ${platform_wrong} of them')
}
