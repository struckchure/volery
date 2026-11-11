// Scalar helpers for the generic families: one function per operation,
// dispatching on T at compile time to the C library's f32 or f64 function.
// f32 goes through `volery.math.ops`, as Bevy routes f32 maths through
// `bevy_math::ops`; f64 calls the C library directly, as glam's f64 types
// call Rust's std.
module math

import volery.math.ops

#include <math.h>

fn C.sqrt(x f64) f64
fn C.fabs(x f64) f64
fn C.floor(x f64) f64
fn C.ceil(x f64) f64
fn C.round(x f64) f64
fn C.trunc(x f64) f64
fn C.sin(x f64) f64
fn C.cos(x f64) f64
fn C.acos(x f64) f64
fn C.atan2(y f64, x f64) f64
fn C.exp(x f64) f64
fn C.pow(x f64, y f64) f64
fn C.copysign(x f64, y f64) f64
fn C.fmod(x f64, y f64) f64

@[inline]
fn s_sqrt[T](x T) T {
	$if T is f32 {
		return ops.sqrt(x)
	} $else $if T is f64 {
		return C.sqrt(x)
	} $else {
		$compile_error('defined for f32 and f64 only')
	}
}

@[inline]
fn s_abs[T](x T) T {
	$if T is f32 {
		return ops.abs(x)
	} $else $if T is f64 {
		return C.fabs(x)
	} $else $if T is i32 {
		return if x < 0 { -x } else { x }
	} $else {
		$compile_error('defined for f32, f64 and i32 only')
	}
}

@[inline]
fn s_floor[T](x T) T {
	$if T is f32 {
		return ops.floor(x)
	} $else $if T is f64 {
		return C.floor(x)
	} $else {
		$compile_error('defined for f32 and f64 only')
	}
}

@[inline]
fn s_ceil[T](x T) T {
	$if T is f32 {
		return ops.ceil(x)
	} $else $if T is f64 {
		return C.ceil(x)
	} $else {
		$compile_error('defined for f32 and f64 only')
	}
}

@[inline]
fn s_round[T](x T) T {
	$if T is f32 {
		return ops.round(x)
	} $else $if T is f64 {
		return C.round(x)
	} $else {
		$compile_error('defined for f32 and f64 only')
	}
}

@[inline]
fn s_trunc[T](x T) T {
	$if T is f32 {
		return C.truncf(x)
	} $else $if T is f64 {
		return C.trunc(x)
	} $else {
		$compile_error('defined for f32 and f64 only')
	}
}

@[inline]
fn s_copysign[T](x T, y T) T {
	$if T is f32 {
		return ops.copysign(x, y)
	} $else $if T is f64 {
		return C.copysign(x, y)
	} $else {
		$compile_error('defined for f32 and f64 only')
	}
}

fn C.truncf(x f32) f32
