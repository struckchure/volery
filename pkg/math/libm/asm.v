// Square root and fused multiply-add: the hardware instruction where it is
// available and measured faster (T5a, roadmap Principle 7), the pure-V
// function otherwise. Both give the same bits: IEEE 754 requires sqrt and
// fma to be correctly rounded, and asm_test.v compares them over a sweep.
//
// | Function | arm64 | amd64 | Elsewhere, under tcc or msvc, and with `-d volery_scalar_math` |
// |---|---|---|---|
// | `sqrtf`, `sqrt` | `fsqrt` | `sqrtss`, `sqrtsd` (SSE2, always present on x86-64) | `soft_sqrtf`, `soft_sqrt` |
// | `fmaf`, `fma` | `fmadd` | pure V: FMA3 is not part of the x86-64 baseline | `soft_fmaf`, `soft_fma` |
//
// tcc cannot assemble these instructions and msvc has no inline assembly,
// so both use the pure-V functions.
module libm

// asm_active reports whether this build uses the hardware instructions
// (for tests and benchmarks).
pub fn asm_active() bool {
	$if arm64 && !tinyc && !msvc && !volery_scalar_math ? {
		return true
	} $else $if amd64 && !tinyc && !msvc && !volery_scalar_math ? {
		return true
	} $else {
		return false
	}
}

// sqrtf returns the correctly rounded square root of x.
pub fn sqrtf(x f32) f32 {
	$if arm64 && !tinyc && !msvc && !volery_scalar_math ? {
		return arm64_sqrtf(x)
	} $else $if amd64 && !tinyc && !msvc && !volery_scalar_math ? {
		return amd64_sqrtf(x)
	} $else {
		return soft_sqrtf(x)
	}
}

// sqrt returns the correctly rounded square root of x.
pub fn sqrt(x f64) f64 {
	$if arm64 && !tinyc && !msvc && !volery_scalar_math ? {
		return arm64_sqrt(x)
	} $else $if amd64 && !tinyc && !msvc && !volery_scalar_math ? {
		return amd64_sqrt(x)
	} $else {
		return soft_sqrt(x)
	}
}

// fmaf returns x * y + z rounded once.
pub fn fmaf(x f32, y f32, z f32) f32 {
	$if arm64 && !tinyc && !msvc && !volery_scalar_math ? {
		return arm64_fmaf(x, y, z)
	} $else {
		return soft_fmaf(x, y, z)
	}
}

// fma returns x * y + z computed with infinite precision and rounded once.
pub fn fma(x f64, y f64, z f64) f64 {
	$if arm64 && !tinyc && !msvc && !volery_scalar_math ? {
		return arm64_fma(x, y, z)
	} $else {
		return soft_fma(x, y, z)
	}
}
