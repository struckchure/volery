// Tests for the trigonometric functions: the `libm` crate's own unit tests,
// then an ulp comparison with the platform C library. C is called here only
// as the reference (roadmap Principle 7 applies to engine code, not to its
// tests). The platform library is not musl, so results may differ in the
// last bit; the bound is 1 ulp.
module libm

#include <math.h>

fn C.sinf(f32) f32
fn C.cosf(f32) f32
fn C.tanf(f32) f32
fn C.sin(f64) f64
fn C.cos(f64) f64
fn C.tan(f64) f64

// The crate's tests, named test_<function>_<rust test name>:
// sincosf.rs rotational_symmetry, sincos.rs with_pi and rotational_symmetry,
// rem_pio2.rs test_near_pi, test_overflow_b9b847 and test_overflow_4747b9,
// sin.rs test_near_pi.

const pi_f32 = f32_from_bits(0x4049_0fdb) // core::f32::consts::PI

const pi_f64 = f64_from_bits(0x4009_21fb_5444_2d18) // core::f64::consts::PI

fn test_sincosf_rotational_symmetry() {
	n_steps := 24
	tolerance := f32(1e-6)
	for n in 0 .. n_steps {
		theta := f32(2.0) * pi_f32 * f32(n) / f32(n_steps)
		s, c := sincosf(theta)
		s_plus, c_plus := sincosf(theta + f32(2.0) * pi_f32)
		s_minus, c_minus := sincosf(theta - f32(2.0) * pi_f32)
		assert fabsf(s - s_plus) < tolerance, '|${s} - ${s_plus}| >= ${tolerance}'
		assert fabsf(s - s_minus) < tolerance, '|${s} - ${s_minus}| >= ${tolerance}'
		assert fabsf(c - c_plus) < tolerance, '|${c} - ${c_plus}| >= ${tolerance}'
		assert fabsf(c - c_minus) < tolerance, '|${c} - ${c_minus}| >= ${tolerance}'
	}
}

const sincos_tolerance = 1e-6

fn test_sincos_with_pi() {
	s, c := sincos(pi_f64)
	assert fabs(s - 0.0) < sincos_tolerance, '|${s} - 0| >= ${sincos_tolerance}'
	assert fabs(c + 1.0) < sincos_tolerance, '|${c} + 1| >= ${sincos_tolerance}'
}

fn test_sincos_rotational_symmetry() {
	n_steps := 24
	for n in 0 .. n_steps {
		theta := 2.0 * pi_f64 * f64(n) / f64(n_steps)
		s, c := sincos(theta)
		s_plus, c_plus := sincos(theta + 2.0 * pi_f64)
		s_minus, c_minus := sincos(theta - 2.0 * pi_f64)
		assert fabs(s - s_plus) < sincos_tolerance, '|${s} - ${s_plus}|'
		assert fabs(s - s_minus) < sincos_tolerance, '|${s} - ${s_minus}|'
		assert fabs(c - c_plus) < sincos_tolerance, '|${c} - ${c_plus}|'
		assert fabs(c - c_minus) < sincos_tolerance, '|${c} - ${c_minus}|'
	}
}

fn check_rem_pio2(arg f64, n i32, y0 f64, y1 f64) {
	gn, gy0, gy1 := rem_pio2(arg)
	assert gn == n && gy0 == y0 && gy1 == y1, 'rem_pio2(${arg}) = (${gn}, ${gy0}, ${gy1}), want (${n}, ${y0}, ${y1})'
}

fn test_rem_pio2_near_pi() {
	check_rem_pio2(3.141592025756836, 2, -6.278329573009626e-7, -2.1125998133974653e-23)
	check_rem_pio2(3.141592033207416, 2, -6.20382377148128e-7, -2.1125998133974653e-23)
	check_rem_pio2(3.141592144966125, 2, -5.086236681942706e-7, -2.1125998133974653e-23)
	check_rem_pio2(3.141592979431152, 2, 3.2584135866119817e-7, -2.1125998133974653e-23)
}

fn test_rem_pio2_overflow_b9b847() {
	_, _, _ := rem_pio2(-3054214.5490637687)
}

fn test_rem_pio2_overflow_4747b9() {
	_, _, _ := rem_pio2(917340800458.2274)
}

fn test_sin_near_pi() {
	x := f64_from_bits(0x400921fb000fd5dd) // 3.141592026217707
	sx := f64_from_bits(0x3ea50d15ced1a4a2) // 6.273720864039205e-7
	assert sin(x) == sx
}

// Harness, as in reference_test.v (each _test.v file compiles separately).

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

// Trigonometric inputs near multiples of pi/4, where argument reduction
// matters most, on top of the shared harness inputs.
fn trig_inputs_f32(n int) []f32 {
	mut out := inputs_f32(n)
	for k in -64 .. 65 {
		c := f32(f64(k) * (pi_f64 / 4))
		b := f32_to_bits(c)
		for d in u32(0) .. 3 {
			out << f32_from_bits(b + d)
			out << f32_from_bits(b - d)
		}
	}
	return out
}

fn trig_inputs_f64(n int) []f64 {
	mut out := inputs_f64(n)
	for k in -64 .. 65 {
		c := f64(k) * (pi_f64 / 4)
		b := f64_to_bits(c)
		for d in u64(0) .. 3 {
			out << f64_from_bits(b + d)
			out << f64_from_bits(b - d)
		}
	}
	return out
}

// ulp_key maps float bits to integers ordered like the floats (+0 and -0
// both map to 0), so the difference of two keys is a distance in ulps.
fn ulp_key_f32(x f32) i64 {
	b := f32_to_bits(x)
	if b & 0x8000_0000 != 0 {
		return -i64(b & 0x7fff_ffff)
	}
	return i64(b)
}

fn ulp_key_f64(x f64) i64 {
	b := f64_to_bits(x)
	if b & 0x8000_0000_0000_0000 != 0 {
		return -i64(b & 0x7fff_ffff_ffff_ffff)
	}
	return i64(b)
}

const nan_ulps = i64(1) << 62

// ulps_f32 is the distance in ulps between a and b; two NaNs are equal, one
// NaN is infinitely far.
fn ulps_f32(a f32, b f32) i64 {
	if a != a || b != b {
		return if a != a && b != b { 0 } else { nan_ulps }
	}
	d := ulp_key_f32(a) - ulp_key_f32(b)
	return if d < 0 { -d } else { d }
}

fn ulps_f64(a f64, b f64) i64 {
	if a != a || b != b {
		return if a != a && b != b { 0 } else { nan_ulps }
	}
	d := ulp_key_f64(a) - ulp_key_f64(b)
	return if d < 0 { -d } else { d }
}

struct UlpStats {
	name string
mut:
	max   i64
	exact int
	total int
	worst string
}

fn (mut st UlpStats) add(d i64, bit_exact bool, input string) {
	st.total++
	if bit_exact {
		st.exact++
	}
	if d > st.max {
		st.max = d
		st.worst = input
	}
}

// report prints the statistics and checks the maximum against bound.
fn (st UlpStats) report(bound i64) {
	pct := 100.0 * f64(st.exact) / f64(st.total)
	println('${st.name:-11} max ${st.max} ulp, ${pct:.4f}% bit-exact (${st.exact}/${st.total})${if st.worst != '' {
		', worst at ' + st.worst
	} else {
		''
	}}')
	assert st.max <= bound, '${st.name}: max error ${st.max} ulp at ${st.worst}'
}

// The platform's tan can be further from the true value than ours: against
// a 900-digit reference, macOS's tan is off by up to 2.6 ulp on these
// inputs, where ours stays within 0.71 ulp (musl's tan is < 1 ulp). So tan
// is held to 3 ulp against the platform, and to 1 ulp against correctly
// rounded values for the inputs where macOS is furthest off (computed
// offline in 900-digit decimal arithmetic).
const tan_platform_bound = i64(3)

const tan_correctly_rounded = [
	[u64(0x79687ad1fa57c99a), 0x3feef8b22a55b6a9], // platform off by 2.60 ulp
	[u64(0xc218113373d64c4c), 0x3ffb1801e1d2e9fe], // platform off by 2.50 ulp
	[u64(0xc37a542cff99d9e0), 0x3fecd82822f78d04], // platform off by 2.50 ulp
	[u64(0xec5e08dc8755719f), 0xbffa039fd883b07f], // platform off by 2.45 ulp
	[u64(0xe80565a397781707), 0xbfef078e98299c64], // platform off by 2.45 ulp
	[u64(0xc056666666666666), 0x402ee98460b9a762], // platform off by 2.43 ulp
	[u64(0x4056666666666666), 0xc02ee98460b9a762], // platform off by 2.43 ulp
	[u64(0xdf42980ff2b30c89), 0x3fea60581d818488], // platform off by 2.40 ulp
	[u64(0x70f6307ffae2a65c), 0x3feb632b2a73211a], // platform off by 2.39 ulp
	[u64(0x673ff659135fa3f1), 0x3fed036dd6501536], // platform off by 2.38 ulp
	[u64(0x40e0781bbcb78ff4), 0x3fec868fb3902973], // platform off by 2.38 ulp
	[u64(0x57d8327ea758f5a3), 0xc03e5b2b1463c627], // platform off by 2.34 ulp
	[u64(0x736bad4828af74a9), 0x403ee9b4cea81bdc], // platform off by 2.33 ulp
	[u64(0xff889e8016da42ef), 0x3fec1e1199bfd536], // platform off by 2.33 ulp
	[u64(0x64f233558eaada91), 0xbfebb074e7e1f5cd], // platform off by 2.33 ulp
	[u64(0x5bf73159f43c56be), 0x3ffa4e1d8c00dccd], // platform off by 2.26 ulp
	[u64(0xef50eafff40a3274), 0xbfef3aa59742fe0f], // platform off by 2.25 ulp
	[u64(0x5e62459a09495524), 0x401e56a157a5b6a2], // platform off by 2.25 ulp
	[u64(0xeec1f260c665fa83), 0xbff90515bba9e063], // platform off by 2.24 ulp
	[u64(0xdec7d08b6a6d980b), 0xc01ed21267619674], // platform off by 2.23 ulp
	[u64(0x432225df1fc8fe3b), 0x400def53e2976c2f], // platform off by 2.22 ulp
	[u64(0xf9ddc52afc2042d6), 0xbfee18cf64a795d1], // platform off by 2.22 ulp
	[u64(0xc071b80000000000), 0xbfee3633f1133d7b], // platform off by 2.21 ulp
	[u64(0x4071b80000000000), 0x3fee3633f1133d7b], // platform off by 2.21 ulp
]

fn test_tan_against_correctly_rounded() {
	for row in tan_correctly_rounded {
		x := f64_from_bits(row[0])
		want := f64_from_bits(row[1])
		got := tan(x)
		assert ulps_f64(got, want) <= 1, 'tan(0x${row[0]:016x}) = 0x${f64_to_bits(got):016x}, correctly rounded 0x${row[1]:016x}'
	}
}

fn test_f32_against_platform() {
	xs := trig_inputs_f32(100_000)
	mut st_sin := UlpStats{
		name: 'sinf'
	}
	mut st_cos := UlpStats{
		name: 'cosf'
	}
	mut st_tan := UlpStats{
		name: 'tanf'
	}
	mut st_sc_s := UlpStats{
		name: 'sincosf.sin'
	}
	mut st_sc_c := UlpStats{
		name: 'sincosf.cos'
	}
	for x in xs {
		input := '0x${f32_to_bits(x):08x}'
		a := sinf(x)
		b := C.sinf(x)
		st_sin.add(ulps_f32(a, b), same_f32(a, b), input)
		a2 := cosf(x)
		b2 := C.cosf(x)
		st_cos.add(ulps_f32(a2, b2), same_f32(a2, b2), input)
		a3 := tanf(x)
		b3 := C.tanf(x)
		st_tan.add(ulps_f32(a3, b3), same_f32(a3, b3), input)
		s, c := sincosf(x)
		st_sc_s.add(ulps_f32(s, b), same_f32(s, b), input)
		st_sc_c.add(ulps_f32(c, b2), same_f32(c, b2), input)
		// sincosf is sinf and cosf in one pass: the same bits.
		assert same_f32(s, a) && same_f32(c, a2), 'sincosf(${input}) differs from sinf/cosf'
	}
	st_sin.report(1)
	st_cos.report(1)
	st_tan.report(1)
	st_sc_s.report(1)
	st_sc_c.report(1)
}

fn test_f64_against_platform() {
	xs := trig_inputs_f64(100_000)
	mut st_sin := UlpStats{
		name: 'sin'
	}
	mut st_cos := UlpStats{
		name: 'cos'
	}
	mut st_tan := UlpStats{
		name: 'tan'
	}
	mut st_sc_s := UlpStats{
		name: 'sincos.sin'
	}
	mut st_sc_c := UlpStats{
		name: 'sincos.cos'
	}
	for x in xs {
		input := '0x${f64_to_bits(x):016x}'
		a := sin(x)
		b := C.sin(x)
		st_sin.add(ulps_f64(a, b), same_f64(a, b), input)
		a2 := cos(x)
		b2 := C.cos(x)
		st_cos.add(ulps_f64(a2, b2), same_f64(a2, b2), input)
		a3 := tan(x)
		b3 := C.tan(x)
		st_tan.add(ulps_f64(a3, b3), same_f64(a3, b3), input)
		s, c := sincos(x)
		st_sc_s.add(ulps_f64(s, b), same_f64(s, b), input)
		st_sc_c.add(ulps_f64(c, b2), same_f64(c, b2), input)
	}
	st_sin.report(1)
	st_cos.report(1)
	st_tan.report(tan_platform_bound)
	st_sc_s.report(1)
	st_sc_c.report(1)
}
