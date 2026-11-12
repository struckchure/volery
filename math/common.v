// glam's `FloatExt` and Bevy 0.20's `StableInterpolate` /
// `TryStableInterpolate` (bevy_math/src/common_traits.rs).
//
// V cannot add methods to f32 or f64, so `FloatExt` is a set of generic
// functions over the two (`math.lerp(a, b, t)` for Rust's `a.lerp(b, t)`).
// `StableInterpolate` is not a trait: the types Bevy implements it for have
// `interpolate_stable` / `interpolate_stable_assign` methods, and the generic
// functions `interpolate_stable`, `try_interpolate_stable` and
// `try_interpolate_stable_assign` also cover f32 and arrays by comptime
// dispatch (spec §3.3). `smooth_nudge` comes with T6b.
module math

// --- FloatExt (glam src/f32/float.rs, src/f64/float.rs) -------------------------

// lerp returns `a * (1 - t) + b * t` (glam's `FloatExt::lerp`).
pub fn lerp[T](a T, b T, t T) T {
	$if T !is f32 && T !is f64 {
		$compile_error('lerp is defined for f32 and f64')
	}
	return a * (T(1) - t) + b * t
}

// inverse_lerp returns where `v` lies between `a` and `b`: `(v - a) / (b - a)`.
pub fn inverse_lerp[T](a T, b T, v T) T {
	$if T !is f32 && T !is f64 {
		$compile_error('inverse_lerp is defined for f32 and f64')
	}
	return (v - a) / (b - a)
}

// smoothstep is the Hermite interpolation of `x` between `edge0` and `edge1`.
pub fn smoothstep[T](x T, edge0 T, edge1 T) T {
	t := saturate((x - edge0) / (edge1 - edge0))
	return t * t * (T(3) - T(2) * t)
}

// remap maps `x` from [in_start, in_end] to [out_start, out_end].
pub fn remap[T](x T, in_start T, in_end T, out_start T, out_end T) T {
	t := inverse_lerp(in_start, in_end, x)
	return lerp(out_start, out_end, t)
}

// fract_gl returns `x - floor(x)` (GLSL's `fract`, always in [0, 1)).
pub fn fract_gl[T](x T) T {
	return x - s_floor(x)
}

// step returns 0 where `value` is less than `edge` and 1 elsewhere
// (glam's `edge.step(value)`).
pub fn step[T](edge T, value T) T {
	$if T !is f32 && T !is f64 {
		$compile_error('step is defined for f32 and f64')
	}
	return if value < edge { T(0) } else { T(1) }
}

// saturate clamps `x` to [0, 1]; NaN stays NaN (Rust's `clamp`).
pub fn saturate[T](x T) T {
	$if T !is f32 && T !is f64 {
		$compile_error('saturate is defined for f32 and f64')
	}
	mut r := x
	if r < T(0) {
		r = T(0)
	}
	if r > T(1) {
		r = T(1)
	}
	return r
}

// move_towards moves `x` toward `target` by at most `d`.
pub fn move_towards[T](x T, target T, d T) T {
	a := target - x
	if s_abs(a) <= d {
		return target
	}
	return x + s_signum(a) * d
}

// --- StableInterpolate ---------------------------------------------------------

// MismatchedUnitsError is returned when two values in different units
// cannot be interpolated (Bevy's `MismatchedUnitsError`, used by UI values
// and colours).
pub struct MismatchedUnitsError {
	Error
}

// msg returns Bevy's message.
pub fn (e MismatchedUnitsError) msg() string {
	return 'cannot interpolate between two values of different units'
}

// VecInterpolateErrorKind says why two dynamic arrays could not be interpolated.
pub enum VecInterpolateErrorKind {
	mismatched_length // the arrays have different lengths
	inner             // interpolating an element failed; see `cause`
}

// VecInterpolateError is returned when interpolating dynamic arrays fails
// (Bevy's `VecInterpolateError`); `cause` holds the element's error for
// `.inner`.
pub struct VecInterpolateError {
	Error
pub:
	kind  VecInterpolateErrorKind
	cause ?IError
}

// msg returns Bevy's message.
pub fn (e VecInterpolateError) msg() string {
	return match e.kind {
		.mismatched_length {
			'cannot interpolate between two arrays of different lengths'
		}
		.inner {
			if c := e.cause {
				c.msg()
			} else {
				'interpolating an array element failed'
			}
		}
	}
}

// interpolate_stable interpolates subdivision-stably between `a` and `b`
// (Bevy's `StableInterpolate::interpolate_stable`): linearly for f32, per
// element for fixed-size arrays, and through the type's own
// `interpolate_stable` method otherwise (vectors, `Rot2`, `Quat`, `Dir*`).
pub fn interpolate_stable[T](a T, b T, t f32) T {
	$if T is f32 {
		return a * (f32(1) - t) + b * t
	} $else $if T is f64 {
		$compile_error('interpolate_stable: f64 is not StableInterpolate in Bevy (its scalar is not f32)')
	} $else $if T is $array_fixed {
		mut r := a
		for i in 0 .. a.len {
			r[i] = interpolate_stable(a[i], b[i], t)
		}
		return r
	} $else $if T is Dir2 {
		return dir2_interpolate_stable(a, b, t)
	} $else $if T is Dir3 {
		return dir3_interpolate_stable(a, b, t)
	} $else $if T is Dir3A {
		return dir3a_interpolate_stable(a, b, t)
	} $else {
		return a.interpolate_stable(b, t)
	}
}

// Inside a generic function V resolves `a.interpolate_stable(b, t)` on a
// `Dir2` or `Dir3` to the embedded vector's generic method (pinned in
// spikes/v_capabilities), so the directions dispatch through these.

fn dir2_interpolate_stable(a Dir2, b Dir2, t f32) Dir2 {
	return a.interpolate_stable(b, t)
}

fn dir3_interpolate_stable(a Dir3, b Dir3, t f32) Dir3 {
	return a.interpolate_stable(b, t)
}

fn dir3a_interpolate_stable(a Dir3A, b Dir3A, t f32) Dir3A {
	return a.interpolate_stable(b, t)
}

// try_interpolate_stable is `interpolate_stable` that can fail (Bevy's
// `TryStableInterpolate`): dynamic arrays interpolate per element and fail
// with `VecInterpolateError` when their lengths differ; everything
// `interpolate_stable` accepts always succeeds.
pub fn try_interpolate_stable[T](a T, b T, t f32) !T {
	$if T is $array_dynamic {
		if a.len != b.len {
			return VecInterpolateError{
				kind: .mismatched_length
			}
		}
		mut r := a.clone()
		for i in 0 .. a.len {
			r[i] = try_interpolate_stable(a[i], b[i], t) or {
				return VecInterpolateError{
					kind:  .inner
					cause: err
				}
			}
		}
		return r
	} $else {
		return interpolate_stable(a, b, t)
	}
}

// try_interpolate_stable_assign interpolates `a` toward `b` in place; on
// failure `a` is unchanged (Bevy's `try_interpolate_stable_assign`).
pub fn try_interpolate_stable_assign[T](mut a T, b T, t f32) ! {
	$if T is $array_dynamic {
		if a.len != b.len {
			return VecInterpolateError{
				kind: .mismatched_length
			}
		}
		// Check every element first so that a failure leaves `a` unchanged.
		r := try_interpolate_stable(a, b, t)!
		for i in 0 .. a.len {
			a[i] = r[i]
		}
	} $else {
		a = interpolate_stable(a, b, t)
	}
}

// interpolate_stable lerps (Bevy's blanket impl for normed f32 vector
// spaces: Vec2, Vec3); f32 vectors only.
pub fn (a Vec2T[T]) interpolate_stable(b Vec2T[T], t f32) Vec2T[T] {
	$if T !is f32 {
		$compile_error('interpolate_stable is defined for Vec2 (f32) only')
	}
	return a.lerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Vec2T[T]) interpolate_stable_assign(b Vec2T[T], t f32) {
	a = a.interpolate_stable(b, t)
}

// interpolate_stable lerps (Bevy's blanket impl for normed f32 vector
// spaces); f32 vectors only.
pub fn (a Vec3T[T]) interpolate_stable(b Vec3T[T], t f32) Vec3T[T] {
	$if T !is f32 {
		$compile_error('interpolate_stable is defined for Vec3 (f32) only')
	}
	return a.lerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Vec3T[T]) interpolate_stable_assign(b Vec3T[T], t f32) {
	a = a.interpolate_stable(b, t)
}

// interpolate_stable lerps (Bevy's blanket impl for normed f32 vector spaces).
pub fn (a Vec3A) interpolate_stable(b Vec3A, t f32) Vec3A {
	return a.lerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Vec3A) interpolate_stable_assign(b Vec3A, t f32) {
	a = a.interpolate_stable(b, t)
}

// interpolate_stable lerps (Bevy's blanket impl for normed f32 vector spaces).
pub fn (a Vec4) interpolate_stable(b Vec4, t f32) Vec4 {
	return a.lerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Vec4) interpolate_stable_assign(b Vec4, t f32) {
	a = a.interpolate_stable(b, t)
}

// interpolate_stable is `slerp` (Bevy's `StableInterpolate for Rot2`).
pub fn (a Rot2) interpolate_stable(b Rot2, t f32) Rot2 {
	return a.slerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Rot2) interpolate_stable_assign(b Rot2, t f32) {
	a = a.interpolate_stable(b, t)
}

// interpolate_stable is `slerp` (Bevy's `StableInterpolate for Quat`).
pub fn (a Quat) interpolate_stable(b Quat, t f32) Quat {
	return a.slerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Quat) interpolate_stable_assign(b Quat, t f32) {
	a = a.interpolate_stable(b, t)
}

// interpolate_stable is `slerp` (Bevy's `StableInterpolate for Dir2`).
pub fn (a Dir2) interpolate_stable(b Dir2, t f32) Dir2 {
	return a.slerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Dir2) interpolate_stable_assign(b Dir2, t f32) {
	a = a.interpolate_stable(b, t)
}

// interpolate_stable is `slerp` (Bevy's `StableInterpolate for Dir3`).
pub fn (a Dir3) interpolate_stable(b Dir3, t f32) Dir3 {
	return a.slerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Dir3) interpolate_stable_assign(b Dir3, t f32) {
	a = a.interpolate_stable(b, t)
}

// interpolate_stable is `slerp` (Bevy's `StableInterpolate for Dir3A`).
pub fn (a Dir3A) interpolate_stable(b Dir3A, t f32) Dir3A {
	return a.slerp(b, t)
}

// interpolate_stable_assign sets `a` to `a.interpolate_stable(b, t)`.
pub fn (mut a Dir3A) interpolate_stable_assign(b Dir3A, t f32) {
	a = a.interpolate_stable(b, t)
}

// --- smooth_nudge (T6b) ----------------------------------------------------------

// smooth_nudge_t is the interpolation parameter of Bevy's `smooth_nudge`:
// `1 − e^(−decay_rate · delta)`.
fn smooth_nudge_t(decay_rate f32, delta f32) f32 {
	return f32(1) - s_exp(-decay_rate * delta)
}

// smooth_nudge moves `a` toward `target` by exponential decay (Bevy's
// `StableInterpolate::smooth_nudge`): called every frame with the frame's
// `delta` seconds, the remaining distance shrinks by e^(−decay_rate) per
// second, independent of the frame rate. A `decay_rate` of ln(10) leaves a
// tenth of the distance after one second.
pub fn smooth_nudge[T](mut a T, target T, decay_rate f32, delta f32) {
	a = interpolate_stable(a, target, smooth_nudge_t(decay_rate, delta))
}

// try_smooth_nudge is `smooth_nudge` for the types `try_interpolate_stable`
// accepts (Bevy's `TryStableInterpolate::try_smooth_nudge`); on failure `a`
// is unchanged.
pub fn try_smooth_nudge[T](mut a T, target T, decay_rate f32, delta f32) ! {
	try_interpolate_stable_assign(mut a, target, smooth_nudge_t(decay_rate, delta))!
}

// smooth_nudge moves the vector toward `target` by exponential decay (see
// the module-level `smooth_nudge`); f32 vectors only.
pub fn (mut a Vec2T[T]) smooth_nudge(target Vec2T[T], decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}

// smooth_nudge moves the vector toward `target` by exponential decay; f32
// vectors only.
pub fn (mut a Vec3T[T]) smooth_nudge(target Vec3T[T], decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}

// smooth_nudge moves the vector toward `target` by exponential decay.
pub fn (mut a Vec3A) smooth_nudge(target Vec3A, decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}

// smooth_nudge moves the vector toward `target` by exponential decay.
pub fn (mut a Vec4) smooth_nudge(target Vec4, decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}

// smooth_nudge rotates toward `target` by exponential decay.
pub fn (mut a Rot2) smooth_nudge(target Rot2, decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}

// smooth_nudge rotates toward `target` by exponential decay.
pub fn (mut a Quat) smooth_nudge(target Quat, decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}

// smooth_nudge turns toward `target` by exponential decay.
pub fn (mut a Dir2) smooth_nudge(target Dir2, decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}

// smooth_nudge turns toward `target` by exponential decay.
pub fn (mut a Dir3) smooth_nudge(target Dir3, decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}

// smooth_nudge turns toward `target` by exponential decay.
pub fn (mut a Dir3A) smooth_nudge(target Dir3A, decay_rate f32, delta f32) {
	a.interpolate_stable_assign(target, smooth_nudge_t(decay_rate, delta))
}
