// vtest vflags: -cc cc

// T5a: the hardware square root and fused multiply-add (asm.v) give the same
// bits as the pure-V functions they replace for every non-NaN result, and a
// NaN wherever those give a NaN. NaN sign and payload may differ: the
// instructions propagate an input NaN, the pure-V code returns the default
// NaN, exactly as the `libm` crate's own arch (aarch64, x86) and generic
// paths differ. Those cases are counted, not failed.
//
// Runs when the build uses the assembly (arm64 or amd64 with cc, without
// `-d volery_scalar_math`); otherwise the two are the same function. Built
// with cc (the directive above), because tcc cannot assemble the instructions.
module libm

// xorshift64* (Vigna): a fixed, seedable sequence, so a failure reproduces.
struct Rng {
mut:
	s u64
}

fn (mut r Rng) next() u64 {
	r.s ^= r.s >> 12
	r.s ^= r.s << 25
	r.s ^= r.s >> 27
	return r.s * 0x2545f4914f6cdd1d
}

// Tally collects mismatches (at most 20 messages) and NaN payload differences.
struct Tally {
mut:
	bad    []string
	nans   int
	checks int
}

fn (mut t Tally) add32(what string, hw u32, sw u32) {
	t.checks++
	if hw == sw {
		return
	}
	if is_nan32(hw) && is_nan32(sw) {
		t.nans++
		return
	}
	if t.bad.len < 20 {
		t.bad << '${what}: hardware 0x${hw:08x}, pure V 0x${sw:08x}'
	}
}

fn (mut t Tally) add64(what string, hw u64, sw u64) {
	t.checks++
	if hw == sw {
		return
	}
	if is_nan64(hw) && is_nan64(sw) {
		t.nans++
		return
	}
	if t.bad.len < 20 {
		t.bad << '${what}: hardware 0x${hw:016x}, pure V 0x${sw:016x}'
	}
}

fn is_nan32(b u32) bool {
	return b & 0x7fff_ffff > 0x7f80_0000
}

fn is_nan64(b u64) bool {
	return b & 0x7fff_ffff_ffff_ffff > 0x7ff0_0000_0000_0000
}

const f32_specials = [u32(0), 0x8000_0000, 0x0000_0001, 0x8000_0001, 0x007f_ffff, 0x0080_0000,
	0x3f80_0000, 0xbf80_0000, 0x4000_0000, 0x7f7f_ffff, 0xff7f_ffff, 0x7f80_0000, 0xff80_0000,
	0x7fc0_0000, 0xffc0_0000, 0x7fa0_0001, 0xffa0_0001, 0x7fc1_2345, 0xffd5_4321, 0x7f80_0001,
	0x3400_0000, 0x0040_0000]

const f64_specials = [u64(0), 0x8000_0000_0000_0000, 1, 0x8000_0000_0000_0001, 0x000f_ffff_ffff_ffff,
	0x0010_0000_0000_0000, 0x3ff0_0000_0000_0000, 0xbff0_0000_0000_0000, 0x4000_0000_0000_0000,
	0x7fef_ffff_ffff_ffff, 0xffef_ffff_ffff_ffff, 0x7ff0_0000_0000_0000, 0xfff0_0000_0000_0000,
	0x7ff8_0000_0000_0000, 0xfff8_0000_0000_0000, 0x7ff4_0000_0000_0001, 0xfff4_0000_0000_0001,
	0x7ff8_1234_5678_9abc, 0xfffc_ba98_7654_3210, 0x3ca0_0000_0000_0000, 0x0008_0000_0000_0000]

fn check_sqrtf(b u32, mut t Tally) {
	x := f32_from_bits(b)
	t.add32('sqrtf(0x${b:08x})', f32_to_bits(sqrtf(x)), f32_to_bits(soft_sqrtf(x)))
}

fn check_sqrt(b u64, mut t Tally) {
	x := f64_from_bits(b)
	t.add64('sqrt(0x${b:016x})', f64_to_bits(sqrt(x)), f64_to_bits(soft_sqrt(x)))
}

fn check_fmaf(a u32, b u32, c u32, mut t Tally) {
	x, y, z := f32_from_bits(a), f32_from_bits(b), f32_from_bits(c)
	t.add32('fmaf(0x${a:08x}, 0x${b:08x}, 0x${c:08x})', f32_to_bits(fmaf(x, y, z)),
		f32_to_bits(soft_fmaf(x, y, z)))
}

fn check_fma(a u64, b u64, c u64, mut t Tally) {
	x, y, z := f64_from_bits(a), f64_from_bits(b), f64_from_bits(c)
	t.add64('fma(0x${a:016x}, 0x${b:016x}, 0x${c:016x})', f64_to_bits(fma(x, y, z)),
		f64_to_bits(soft_fma(x, y, z)))
}

fn finish(name string, t Tally) {
	println('asm_test ${name}: ${t.checks} inputs, ${t.bad.len} mismatches, ${t.nans} NaN payload differences')
	assert t.bad.len == 0, t.bad.join('\n')
}

fn test_sqrtf_hardware_matches_pure_v() {
	if !asm_active() {
		println('asm_test: assembly not used in this build; nothing to compare')
		return
	}
	mut t := Tally{}
	for b in f32_specials {
		check_sqrtf(b, mut t)
	}
	// Every 1009th bit pattern: all exponents, both signs, NaN payloads.
	for i := u64(0); i < u64(0x1_0000_0000); i += 1009 {
		check_sqrtf(u32(i), mut t)
	}
	// Exact squares and their neighbours.
	for i in 1 .. 4097 {
		sq := f32_to_bits(f32(i) * f32(i))
		check_sqrtf(sq, mut t)
		check_sqrtf(sq + 1, mut t)
		check_sqrtf(sq - 1, mut t)
	}
	mut r := Rng{0x9e37_79b9_7f4a_7c15}
	for _ in 0 .. 500_000 {
		check_sqrtf(u32(r.next() >> 32), mut t)
	}
	finish('sqrtf', t)
}

fn test_sqrt_hardware_matches_pure_v() {
	if !asm_active() {
		return
	}
	mut t := Tally{}
	for b in f64_specials {
		check_sqrt(b, mut t)
	}
	for i in 1 .. 100_001 {
		sq := f64_to_bits(f64(i) * f64(i) * 1.0e-3 * 1.0e-3)
		check_sqrt(sq, mut t)
		check_sqrt(sq + 1, mut t)
		check_sqrt(sq - 1, mut t)
	}
	mut r := Rng{0xd1b5_4a32_d192_ed03}
	for _ in 0 .. 1_000_000 {
		check_sqrt(r.next(), mut t)
	}
	finish('sqrt', t)
}

fn test_fmaf_hardware_matches_pure_v() {
	if !asm_active() {
		return
	}
	mut t := Tally{}
	for a in f32_specials {
		for b in f32_specials {
			for c in f32_specials {
				check_fmaf(a, b, c, mut t)
			}
		}
	}
	mut r := Rng{0x2545_f491_4f6c_dd1d}
	for _ in 0 .. 400_000 {
		a := u32(r.next() >> 32)
		b := u32(r.next() >> 32)
		check_fmaf(a, b, u32(r.next() >> 32), mut t)
		// Near-cancellation: z close to -(x * y), where single and double
		// rounding differ most.
		p := f32_from_bits(a) * f32_from_bits(b)
		check_fmaf(a, b, f32_to_bits(-p) ^ u32(r.next() & 3), mut t)
		// Ordinary magnitudes, so the random cases are not dominated by
		// overflow and underflow.
		m := u32(0x3f00_0000) | u32(r.next() & 0x00ff_ffff)
		n := u32(0x3f00_0000) | u32(r.next() & 0x00ff_ffff)
		check_fmaf(m, n, u32(0xbf00_0000) | u32(r.next() & 0x00ff_ffff), mut t)
	}
	finish('fmaf', t)
}

fn test_fma_hardware_matches_pure_v() {
	if !asm_active() {
		return
	}
	mut t := Tally{}
	for a in f64_specials {
		for b in f64_specials {
			for c in f64_specials {
				check_fma(a, b, c, mut t)
			}
		}
	}
	mut r := Rng{0x632b_e59b_d9b4_e019}
	for _ in 0 .. 400_000 {
		a := r.next()
		b := r.next()
		check_fma(a, b, r.next(), mut t)
		p := f64_from_bits(a) * f64_from_bits(b)
		check_fma(a, b, f64_to_bits(-p) ^ (r.next() & 3), mut t)
		m := u64(0x3fe0_0000_0000_0000) | (r.next() & 0x001f_ffff_ffff_ffff)
		n := u64(0x3fe0_0000_0000_0000) | (r.next() & 0x001f_ffff_ffff_ffff)
		check_fma(m, n, u64(0xbfe0_0000_0000_0000) | (r.next() & 0x001f_ffff_ffff_ffff), mut t)
	}
	finish('fma', t)
}
