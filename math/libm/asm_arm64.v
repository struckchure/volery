// arm64 instructions behind `sqrtf`, `sqrt`, `fmaf` and `fma` (asm.v). The
// `$if` keeps this file compiling on every target; asm.v only calls these
// functions on arm64 with a compiler that accepts the assembly.
module libm

fn arm64_sqrtf(x f32) f32 {
	mut r := f32(0)
	$if arm64 && !tinyc && !msvc {
		asm arm64 raw {
			"fsqrt %s[r], %s[x]"
			; =w (r)
			; w (x)
		}
	} $else {
		r = soft_sqrtf(x)
	}
	return r
}

fn arm64_sqrt(x f64) f64 {
	mut r := f64(0)
	$if arm64 && !tinyc && !msvc {
		asm arm64 raw {
			"fsqrt %d[r], %d[x]"
			; =w (r)
			; w (x)
		}
	} $else {
		r = soft_sqrt(x)
	}
	return r
}

fn arm64_fmaf(x f32, y f32, z f32) f32 {
	mut r := f32(0)
	$if arm64 && !tinyc && !msvc {
		asm arm64 raw {
			"fmadd %s[r], %s[x], %s[y], %s[z]"
			; =w (r)
			; w (x)
			  w (y)
			  w (z)
		}
	} $else {
		r = soft_fmaf(x, y, z)
	}
	return r
}

fn arm64_fma(x f64, y f64, z f64) f64 {
	mut r := f64(0)
	$if arm64 && !tinyc && !msvc {
		asm arm64 raw {
			"fmadd %d[r], %d[x], %d[y], %d[z]"
			; =w (r)
			; w (x)
			  w (y)
			  w (z)
		}
	} $else {
		r = soft_fma(x, y, z)
	}
	return r
}
