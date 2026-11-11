// Accuracy of the exp/log/pow/hyperbolic family against the platform C
// library, in ulps. C is called here only as the reference (roadmap
// Principle 7 applies to engine code, not to its tests). Neither side is
// correctly rounded in general, so this measures musl's error plus the
// platform's; each bound is 1 ulp unless one side was shown to be more than
// 1 ulp from the true value (see `bound`). acosh and acoshf are compared for x > -2
// only: musl tests |x|, so for x <= -2 it may return a finite value where C
// returns NaN, and the port keeps musl's behaviour (see hyperbolic.v).
module libm

#include <math.h>

fn C.expf(f32) f32
fn C.exp2f(f32) f32
fn C.expm1f(f32) f32
fn C.logf(f32) f32
fn C.log2f(f32) f32
fn C.log10f(f32) f32
fn C.log1pf(f32) f32
fn C.powf(f32, f32) f32
fn C.sinhf(f32) f32
fn C.coshf(f32) f32
fn C.tanhf(f32) f32
fn C.asinhf(f32) f32
fn C.acoshf(f32) f32
fn C.atanhf(f32) f32
fn C.exp(f64) f64
fn C.exp2(f64) f64
fn C.expm1(f64) f64
fn C.log(f64) f64
fn C.log2(f64) f64
fn C.log10(f64) f64
fn C.log1p(f64) f64
fn C.pow(f64, f64) f64
fn C.sinh(f64) f64
fn C.cosh(f64) f64
fn C.tanh(f64) f64
fn C.asinh(f64) f64
fn C.acosh(f64) f64
fn C.atanh(f64) f64

// Harness copied from reference_test.v: each _test.v compiles separately.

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

// spread_f64 returns n values of random sign with binary exponents uniform
// in [-40, 12): the range where these functions do their work (random bit
// patterns mostly hit the overflow, underflow and NaN paths).
fn spread_f64(n int, seed u64) []f64 {
	mut out := []f64{cap: n}
	mut r := Rng{
		s: seed
	}
	for _ in 0 .. n {
		b := r.next()
		e := u64(1023 - 40) + (b >> 58) % 52
		out << f64_from_bits((b & f64_sign_mask) | (e << 52) | (r.next() & f64_sig_mask))
	}
	return out
}

fn spread_f32(n int, seed u64) []f32 {
	return spread_f64(n, seed).map(f32(it))
}

// ulps_f32 is the distance between a and b in units in the last place:
// how many f32 values lie between them (both NaN counts as equal; -0 and
// +0 are 1 apart).
fn ulps_f32(a f32, b f32) u64 {
	if a != a || b != b {
		return if a != a && b != b { u64(0) } else { u64(1) << 40 }
	}
	return ord_dist(ord_f32(a), ord_f32(b))
}

fn ulps_f64(a f64, b f64) u64 {
	if a != a || b != b {
		return if a != a && b != b { u64(0) } else { u64(1) << 62 }
	}
	return ord_dist(ord_f64(a), ord_f64(b))
}

// ord_f32 maps floats to integers in the same order, adjacent floats to
// adjacent integers.
fn ord_f32(x f32) i64 {
	b := f32_to_bits(x)
	return if b >> 31 != 0 { -i64(b & 0x7fff_ffff) - 1 } else { i64(b) }
}

fn ord_f64(x f64) i64 {
	b := f64_to_bits(x)
	return if b >> 63 != 0 { -i64(b & 0x7fff_ffff_ffff_ffff) - 1 } else { i64(b) }
}

fn ord_dist(a i64, b i64) u64 {
	return if a > b { u64(a - b) } else { u64(b - a) }
}

struct Stats {
	name  string
	max   u64
	exact int
	total int
	worst string
}

fn (s Stats) row() string {
	pct := 100.0 * f64(s.exact) / f64(s.total)
	return '${s.name:-7s} max ${s.max} ulp, ${pct:7.3f}% exact of ${s.total}  (worst: ${s.worst})'
}

fn measure1_f32(name string, ours fn (f32) f32, theirs fn (f32) f32, xs []f32) Stats {
	mut max := u64(0)
	mut exact := 0
	mut worst := ''
	for x in xs {
		a := ours(x)
		b := theirs(x)
		d := ulps_f32(a, b)
		if d == 0 {
			exact++
		}
		if d > max {
			max = d
			worst = 'x=0x${f32_to_bits(x):08x} ours 0x${f32_to_bits(a):08x} C 0x${f32_to_bits(b):08x}'
		}
	}
	return Stats{name, max, exact, xs.len, worst}
}

fn measure1_f64(name string, ours fn (f64) f64, theirs fn (f64) f64, xs []f64) Stats {
	mut max := u64(0)
	mut exact := 0
	mut worst := ''
	for x in xs {
		a := ours(x)
		b := theirs(x)
		d := ulps_f64(a, b)
		if d == 0 {
			exact++
		}
		if d > max {
			max = d
			worst = 'x=0x${f64_to_bits(x):016x} ours 0x${f64_to_bits(a):016x} C 0x${f64_to_bits(b):016x}'
		}
	}
	return Stats{name, max, exact, xs.len, worst}
}

fn all_f32() []f32 {
	mut xs := inputs_f32(100_000)
	xs << spread_f32(100_000, 0x1234_5678_9abc_def1)
	return xs
}

fn all_f64() []f64 {
	mut xs := inputs_f64(100_000)
	xs << spread_f64(100_000, 0x1234_5678_9abc_def1)
	return xs
}

// pairs_f32 is the harness inputs against the same list reversed, plus
// bases of moderate size against exponents in [-40, 40] and negative bases
// against integer exponents, where pow does its work.
fn pairs_f32() ([]f32, []f32) {
	mut xs := inputs_f32(100_000)
	mut ys := inputs_f32(100_000).reverse()
	mut r := Rng{
		s: 0x0bad_cafe_f00d_1234
	}
	for _ in 0 .. 100_000 {
		b := r.next()
		xs << f32(f64_from_bits((u64(1023 - 10) + (b >> 59) % 20) << 52 | (r.next() & f64_sig_mask)))
		ys << f32(f64(i64(r.next() % 80_001) - 40_000) / 1000.0)
	}
	for _ in 0 .. 20_000 {
		xs << -f32(1 + r.next() % 1000) / f32(1 + r.next() % 16)
		ys << f32(i64(r.next() % 41) - 20)
	}
	return xs, ys
}

fn pairs_f64() ([]f64, []f64) {
	mut xs := inputs_f64(100_000)
	mut ys := inputs_f64(100_000).reverse()
	mut r := Rng{
		s: 0x0bad_cafe_f00d_1234
	}
	for _ in 0 .. 100_000 {
		b := r.next()
		xs << f64_from_bits((u64(1023 - 10) + (b >> 59) % 20) << 52 | (r.next() & f64_sig_mask))
		ys << f64(i64(r.next() % 80_001) - 40_000) / 1000.0
	}
	for _ in 0 .. 20_000 {
		xs << -f64(1 + r.next() % 1000) / f64(1 + r.next() % 16)
		ys << f64(i64(r.next() % 41) - 20)
	}
	return xs, ys
}

// musl_2ulp lists the functions where musl itself is more than 1 ulp from
// the true value, so the platform may be 2 ulps away. musl's comments give
// acosh(f) up to 2 ulp in [1, 1.125], asinh(f) up to 1.6 ulp in
// [0.125, 0.5], atanh(f) up to 1.7 ulp below 0.5 and tanh up to 2 ulp in
// [0.1, 0.2554]; sinh(f) and tanhf state no bound. Measured on macOS 26
// (arm64): for every input 2 ulps from Apple's libm (sinhf 5, tanhf 32,
// atanhf 2, sinh 4, tanh 20, asinh 28, atanh 96 inputs) an 80-digit
// reference puts musl 1.4 to 2.1 ulp off and Apple within 0.55 ulp (asinh,
// atanh: both sides 1.4 to 1.7 ulp off, in opposite directions).
const musl_2ulp = ['sinhf', 'tanhf', 'asinhf', 'acoshf', 'atanhf', 'sinh', 'tanh', 'asinh', 'acosh',
	'atanh']

// glibc_2ulp lists the functions where glibc is the side more than 1 ulp
// off. Measured in the Linux container (arm64, glibc): for every input
// 2 ulps from glibc, an 80-digit reference puts glibc 1.6 ulp off and musl
// within 0.53 ulp (log10f, 15 inputs) or 1.19 ulp (coshf, 27 inputs).
const glibc_2ulp = ['log10f', 'coshf']

// bound returns the largest ulp distance from the platform library allowed
// for the function called name.
fn bound(name string) u64 {
	if name in musl_2ulp {
		return 2
	}
	$if linux {
		if name in glibc_2ulp {
			return 2
		}
	}
	return 1
}

fn check(s Stats) {
	println(s.row())
	limit := bound(s.name)
	assert s.max <= limit, '${s.name}: ${s.max} ulp from the platform library (bound ${limit}); ${s.worst}'
}

fn test_f32_against_platform() {
	xs := all_f32()
	check(measure1_f32('expf', expf, fn (x f32) f32 {
		return C.expf(x)
	}, xs))
	check(measure1_f32('exp2f', exp2f, fn (x f32) f32 {
		return C.exp2f(x)
	}, xs))
	check(measure1_f32('expm1f', expm1f, fn (x f32) f32 {
		return C.expm1f(x)
	}, xs))
	check(measure1_f32('logf', logf, fn (x f32) f32 {
		return C.logf(x)
	}, xs))
	check(measure1_f32('log2f', log2f, fn (x f32) f32 {
		return C.log2f(x)
	}, xs))
	check(measure1_f32('log10f', log10f, fn (x f32) f32 {
		return C.log10f(x)
	}, xs))
	check(measure1_f32('log1pf', log1pf, fn (x f32) f32 {
		return C.log1pf(x)
	}, xs))
	check(measure1_f32('sinhf', sinhf, fn (x f32) f32 {
		return C.sinhf(x)
	}, xs))
	check(measure1_f32('coshf', coshf, fn (x f32) f32 {
		return C.coshf(x)
	}, xs))
	check(measure1_f32('tanhf', tanhf, fn (x f32) f32 {
		return C.tanhf(x)
	}, xs))
	check(measure1_f32('asinhf', asinhf, fn (x f32) f32 {
		return C.asinhf(x)
	}, xs))
	check(measure1_f32('acoshf', acoshf, fn (x f32) f32 {
		return C.acoshf(x)
	}, xs.filter(!(it <= -2))))
	check(measure1_f32('atanhf', atanhf, fn (x f32) f32 {
		return C.atanhf(x)
	}, xs))
}

fn test_f64_against_platform() {
	xs := all_f64()
	check(measure1_f64('exp', exp, fn (x f64) f64 {
		return C.exp(x)
	}, xs))
	check(measure1_f64('exp2', exp2, fn (x f64) f64 {
		return C.exp2(x)
	}, xs))
	check(measure1_f64('expm1', expm1, fn (x f64) f64 {
		return C.expm1(x)
	}, xs))
	check(measure1_f64('log', log, fn (x f64) f64 {
		return C.log(x)
	}, xs))
	check(measure1_f64('log2', log2, fn (x f64) f64 {
		return C.log2(x)
	}, xs))
	check(measure1_f64('log10', log10, fn (x f64) f64 {
		return C.log10(x)
	}, xs))
	check(measure1_f64('log1p', log1p, fn (x f64) f64 {
		return C.log1p(x)
	}, xs))
	check(measure1_f64('sinh', sinh, fn (x f64) f64 {
		return C.sinh(x)
	}, xs))
	check(measure1_f64('cosh', cosh, fn (x f64) f64 {
		return C.cosh(x)
	}, xs))
	check(measure1_f64('tanh', tanh, fn (x f64) f64 {
		return C.tanh(x)
	}, xs))
	check(measure1_f64('asinh', asinh, fn (x f64) f64 {
		return C.asinh(x)
	}, xs))
	check(measure1_f64('acosh', acosh, fn (x f64) f64 {
		return C.acosh(x)
	}, xs.filter(!(it <= -2))))
	check(measure1_f64('atanh', atanh, fn (x f64) f64 {
		return C.atanh(x)
	}, xs))
}

fn test_pow_against_platform() {
	xs32, ys32 := pairs_f32()
	mut max32 := u64(0)
	mut exact32 := 0
	mut worst32 := ''
	for i, x in xs32 {
		y := ys32[i]
		a := powf(x, y)
		b := C.powf(x, y)
		d := ulps_f32(a, b)
		if d == 0 {
			exact32++
		}
		if d > max32 {
			max32 = d
			worst32 = 'x=0x${f32_to_bits(x):08x} y=0x${f32_to_bits(y):08x} ours 0x${f32_to_bits(a):08x} C 0x${f32_to_bits(b):08x}'
		}
	}
	check(Stats{'powf', max32, exact32, xs32.len, worst32})
	xs64, ys64 := pairs_f64()
	mut max64 := u64(0)
	mut exact64 := 0
	mut worst64 := ''
	for i, x in xs64 {
		y := ys64[i]
		a := pow(x, y)
		b := C.pow(x, y)
		d := ulps_f64(a, b)
		if d == 0 {
			exact64++
		}
		if d > max64 {
			max64 = d
			worst64 = 'x=0x${f64_to_bits(x):016x} y=0x${f64_to_bits(y):016x} ours 0x${f64_to_bits(a):016x} C 0x${f64_to_bits(b):016x}'
		}
	}
	check(Stats{'pow', max64, exact64, xs64.len, worst64})
}
