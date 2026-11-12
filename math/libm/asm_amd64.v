// amd64 instructions behind `sqrtf` and `sqrt` (asm.v): SSE2's `sqrtss` and
// `sqrtsd`, part of the x86-64 baseline. AT&T operand order (source, then
// destination), as gcc and clang assemble inline assembly by default. The
// `$if` keeps this file compiling on every target.
module libm

fn amd64_sqrtf(x f32) f32 {
	mut r := f32(0)
	$if amd64 && !tinyc && !msvc {
		asm amd64 raw {
			"sqrtss %[x], %[r]"
			; =x (r)
			; x (x)
		}
	} $else {
		r = soft_sqrtf(x)
	}
	return r
}

fn amd64_sqrt(x f64) f64 {
	mut r := f64(0)
	$if amd64 && !tinyc && !msvc {
		asm amd64 raw {
			"sqrtsd %[x], %[r]"
			; =x (r)
			; x (x)
		}
	} $else {
		r = soft_sqrt(x)
	}
	return r
}
