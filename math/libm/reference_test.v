// Bit-exact comparison with the platform C library for the operations that
// have exactly one correct result. C is called here only as the reference
// (roadmap Principle 7 applies to engine code, not to its tests).
module libm

#include <math.h>

fn C.fabsf(f32) f32
fn C.copysignf(f32, f32) f32
fn C.floorf(f32) f32
fn C.ceilf(f32) f32
fn C.truncf(f32) f32
fn C.roundf(f32) f32
fn C.rintf(f32) f32
fn C.fmodf(f32, f32) f32
fn C.scalbnf(f32, i32) f32
fn C.sqrtf(f32) f32
fn C.fmaf(f32, f32, f32) f32
fn C.fabs(f64) f64
fn C.copysign(f64, f64) f64
fn C.floor(f64) f64
fn C.ceil(f64) f64
fn C.trunc(f64) f64
fn C.round(f64) f64
fn C.rint(f64) f64
fn C.fmod(f64, f64) f64
fn C.scalbn(f64, i32) f64
fn C.sqrt(f64) f64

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

fn check1_f32(name string, ours fn (f32) f32, theirs fn (f32) f32) {
	for x in inputs_f32(100_000) {
		a := ours(x)
		b := theirs(x)
		assert same_f32(a, b), '${name}(${x} = 0x${f32_to_bits(x):08x}): ours 0x${f32_to_bits(a):08x}, C 0x${f32_to_bits(b):08x}'
	}
}

fn check1_f64(name string, ours fn (f64) f64, theirs fn (f64) f64) {
	for x in inputs_f64(100_000) {
		a := ours(x)
		b := theirs(x)
		assert same_f64(a, b), '${name}(${x} = 0x${f64_to_bits(x):016x}): ours 0x${f64_to_bits(a):016x}, C 0x${f64_to_bits(b):016x}'
	}
}

fn test_f32_unary_exact() {
	check1_f32('fabsf', fabsf, fn (x f32) f32 {
		return C.fabsf(x)
	})
	check1_f32('floorf', floorf, fn (x f32) f32 {
		return C.floorf(x)
	})
	check1_f32('ceilf', ceilf, fn (x f32) f32 {
		return C.ceilf(x)
	})
	check1_f32('truncf', truncf, fn (x f32) f32 {
		return C.truncf(x)
	})
	check1_f32('roundf', roundf, fn (x f32) f32 {
		return C.roundf(x)
	})
	check1_f32('rintf', rintf, fn (x f32) f32 {
		return C.rintf(x)
	})
	check1_f32('sqrtf', sqrtf, fn (x f32) f32 {
		return C.sqrtf(x)
	})
}

fn test_f64_unary_exact() {
	check1_f64('fabs', fabs, fn (x f64) f64 {
		return C.fabs(x)
	})
	check1_f64('floor', floor, fn (x f64) f64 {
		return C.floor(x)
	})
	check1_f64('ceil', ceil, fn (x f64) f64 {
		return C.ceil(x)
	})
	check1_f64('trunc', trunc, fn (x f64) f64 {
		return C.trunc(x)
	})
	check1_f64('round', round, fn (x f64) f64 {
		return C.round(x)
	})
	check1_f64('rint', rint, fn (x f64) f64 {
		return C.rint(x)
	})
	check1_f64('sqrt', sqrt, fn (x f64) f64 {
		return C.sqrt(x)
	})
}

fn test_binary_and_ternary_exact() {
	xs32 := inputs_f32(20_000)
	ys32 := inputs_f32(20_000).reverse()
	zs32 := inputs_f32(20_000)[7..]
	for i, x in xs32 {
		y := ys32[i]
		assert same_f32(copysignf(x, y), C.copysignf(x, y))
		assert same_f32(fmodf(x, y), C.fmodf(x, y)), 'fmodf(${x}, ${y})'
		n := int(f32_to_bits(y) % 600) - 300
		assert same_f32(scalbnf(x, n), C.scalbnf(x, i32(n))), 'scalbnf(${x}, ${n})'
		if i < zs32.len {
			z := zs32[i]
			assert same_f32(fmaf(x, y, z), C.fmaf(x, y, z)), 'fmaf(${x}, ${y}, ${z})'
		}
	}
	xs64 := inputs_f64(20_000)
	ys64 := inputs_f64(20_000).reverse()
	for i, x in xs64 {
		y := ys64[i]
		assert same_f64(copysign(x, y), C.copysign(x, y))
		assert same_f64(fmod(x, y), C.fmod(x, y)), 'fmod(${x}, ${y})'
		n := int(f64_to_bits(y) % 4400) - 2200
		assert same_f64(scalbn(x, n), C.scalbn(x, i32(n))), 'scalbn(${x}, ${n})'
	}
}

fn test_fmaf_halfway_cases() {
	// Products whose f64 sum lands exactly halfway between two f32 values.
	assert same_f32(fmaf(1 + f32_from_bits(0x3400_0000), 1 + f32_from_bits(0x3400_0000),
		-1), C.fmaf(1 + f32_from_bits(0x3400_0000), 1 + f32_from_bits(0x3400_0000),
		-1))
	assert fmaf(2, 3, 4) == 10
}

fn test_mul_wide() {
	p := mul_wide(0xffff_ffff_ffff_ffff, 0xffff_ffff_ffff_ffff)
	assert p.hi == 0xffff_ffff_ffff_fffe && p.lo == 1
	q := mul_wide(0x1_0000_0000, 0x1_0000_0000)
	assert q.hi == 1 && q.lo == 0
}
