// Easing: Bevy 0.20's crates/bevy_curve/src/easing.rs. `EaseFunction` picks
// one of Bevy's easing functions at run time; `EasingCurve[T]` eases between
// two values of any type Bevy eases (f32, the f32 vectors, `Rot2`, `Quat`, the
// directions and the isometries); the single-function curves
// (`SmoothStepCurve`, …) are in easing_curves.v. The formulas keep Bevy's f32
// operation order, so samples match Bevy's bit for bit.
module curve

import volery.pkg.math
import volery.pkg.math.ops

// --- JumpAt and steps ------------------------------------------------------------

// JumpAt says where the jumps of a `.steps` easing happen, as in CSS's
// `steps()` (Bevy's `JumpAt`). `.end` is declared first so that the V zero
// value is Bevy's `Default`.
pub enum JumpAt {
	end   // the last step happens when the animation ends
	start // the first step happens when the animation begins
	@none // neither early nor late jumps
	both  // both early and late jumps
}

// eval returns the value of `num_steps` steps at `t` (Bevy's crate-private
// `JumpAt::eval`).
fn (j JumpAt) eval(num_steps int, t f32) f32 {
	mut a := f32(0)
	mut b := 0
	match j {
		.start {
			a = 1
		}
		.end {}
		.@none {
			b = -1
		}
		.both {
			a = 1
			b = 1
		}
	}
	current_step := ops.floor(t * f32(num_steps)) + a
	step_size := f32(if num_steps + b > 1 { num_steps + b } else { 1 })
	return clamp_f32(current_step / step_size, 0, 1)
}

// clamp_f32 is Rust's `f32::clamp`: NaN stays NaN.
fn clamp_f32(x f32, lo f32, hi f32) f32 {
	if x < lo {
		return lo
	}
	if x > hi {
		return hi
	}
	return x
}

// --- EaseFunction ------------------------------------------------------------------

// EaseKind names Bevy's 39 easing functions (Bevy's `EaseFunction` variants in
// snake case). `.steps` and `.elastic` take parameters, held by
// `EaseFunction`.
pub enum EaseKind {
	linear
	quadratic_in
	quadratic_out
	quadratic_in_out
	cubic_in
	cubic_out
	cubic_in_out
	quartic_in
	quartic_out
	quartic_in_out
	quintic_in
	quintic_out
	quintic_in_out
	smooth_step_in
	smooth_step_out
	smooth_step
	smoother_step_in
	smoother_step_out
	smoother_step
	sine_in
	sine_out
	sine_in_out
	circular_in
	circular_out
	circular_in_out
	exponential_in
	exponential_out
	exponential_in_out
	elastic_in
	elastic_out
	elastic_in_out
	back_in
	back_out
	back_in_out
	bounce_in
	bounce_out
	bounce_in_out
	steps   // `num_steps` steps; jumps by `jump_at` (Bevy's `Steps(usize, JumpAt)`)
	elastic // spring parametrized by `omega` (Bevy's `Elastic(f32)`)
}

// EaseFunction is one of Bevy's easing functions over the unit interval
// (Bevy's `EaseFunction`): a kind plus the parameters `.steps` and
// `.elastic` take. It is a `Curve[f32]`; `EasingCurve` uses it to ease
// between other values. Build one with `ease(.smooth_step)`,
// `ease_steps(4, .start)` or `ease_elastic(50)`.
pub struct EaseFunction {
pub:
	kind      EaseKind
	num_steps int    // `.steps` only
	jump_at   JumpAt // `.steps` only
	omega     f32    // `.elastic` only
}

// ease returns the easing function `kind`; use `ease_steps` and
// `ease_elastic` for the two kinds that take parameters.
pub fn ease(kind EaseKind) EaseFunction {
	return EaseFunction{
		kind: kind
	}
}

// ease_steps returns `num_steps` steps from 0 to 1, jumping as `jump_at` says
// (Bevy's `EaseFunction::Steps`).
pub fn ease_steps(num_steps int, jump_at JumpAt) EaseFunction {
	return EaseFunction{
		kind:      .steps
		num_steps: num_steps
		jump_at:   jump_at
	}
}

// ease_elastic returns `f(t) = 1 - (1 - t)²(2 sin(omega t) / omega + cos(omega t))`
// (Bevy's `EaseFunction::Elastic`).
pub fn ease_elastic(omega f32) EaseFunction {
	return EaseFunction{
		kind:  .elastic
		omega: omega
	}
}

// domain returns the unit interval.
pub fn (e EaseFunction) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (e EaseFunction) sample_unchecked(t f32) f32 {
	return e.eval(t)
}

// eval returns the easing function at `t` (Bevy's private `EaseFunction::eval`).
fn (e EaseFunction) eval(t f32) f32 {
	return match e.kind {
		.linear { ef_linear(t) }
		.quadratic_in { ef_quadratic_in(t) }
		.quadratic_out { ef_quadratic_out(t) }
		.quadratic_in_out { ef_quadratic_in_out(t) }
		.cubic_in { ef_cubic_in(t) }
		.cubic_out { ef_cubic_out(t) }
		.cubic_in_out { ef_cubic_in_out(t) }
		.quartic_in { ef_quartic_in(t) }
		.quartic_out { ef_quartic_out(t) }
		.quartic_in_out { ef_quartic_in_out(t) }
		.quintic_in { ef_quintic_in(t) }
		.quintic_out { ef_quintic_out(t) }
		.quintic_in_out { ef_quintic_in_out(t) }
		.smooth_step_in { ef_smooth_step_in(t) }
		.smooth_step_out { ef_smooth_step_out(t) }
		.smooth_step { ef_smooth_step(t) }
		.smoother_step_in { ef_smoother_step_in(t) }
		.smoother_step_out { ef_smoother_step_out(t) }
		.smoother_step { ef_smoother_step(t) }
		.sine_in { ef_sine_in(t) }
		.sine_out { ef_sine_out(t) }
		.sine_in_out { ef_sine_in_out(t) }
		.circular_in { ef_circular_in(t) }
		.circular_out { ef_circular_out(t) }
		.circular_in_out { ef_circular_in_out(t) }
		.exponential_in { ef_exponential_in(t) }
		.exponential_out { ef_exponential_out(t) }
		.exponential_in_out { ef_exponential_in_out(t) }
		.elastic_in { ef_elastic_in(t) }
		.elastic_out { ef_elastic_out(t) }
		.elastic_in_out { ef_elastic_in_out(t) }
		.back_in { ef_back_in(t) }
		.back_out { ef_back_out(t) }
		.back_in_out { ef_back_in_out(t) }
		.bounce_in { ef_bounce_in(t) }
		.bounce_out { ef_bounce_out(t) }
		.bounce_in_out { ef_bounce_in_out(t) }
		.steps { e.jump_at.eval(e.num_steps, t) }
		.elastic { ef_elastic(e.omega, t) }
	}
}

// StepsCurve is `num_steps` steps from 0 to 1 (Bevy's `StepsCurve`).
pub struct StepsCurve {
pub:
	num_steps int
	jump_at   JumpAt
}

// domain returns the unit interval.
pub fn (c StepsCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the step value at `t`.
pub fn (c StepsCurve) sample_unchecked(t f32) f32 {
	return c.jump_at.eval(c.num_steps, t)
}

// ElasticCurve is the spring parametrized by `omega` (Bevy's `ElasticCurve`).
pub struct ElasticCurve {
pub:
	omega f32
}

// domain returns the unit interval.
pub fn (c ElasticCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the spring's value at `t`.
pub fn (c ElasticCurve) sample_unchecked(t f32) f32 {
	return ef_elastic(c.omega, t)
}

// --- the easing functions (Bevy's `easing_functions` module) ------------------------

const frac_pi_2 = f32(1.57079632679489661923132169163975144)
const frac_pi_3 = f32(1.04719755119659774615421446109316763)
const pi_f32 = f32(3.14159265358979323846264338327950288)
// Bevy writes these with more digits than f32 holds; both round to the same
// f32 from the decimal and through f64 (checked).
const log2_1023 = f32(9.998590429745328646459226)
const frac_1_1023 = f32(0.00097751710654936461388074291)

// fdiv divides in f32, as Rust's `4.0 / 11.0` between f32 literals does.
fn fdiv(a f32, b f32) f32 {
	return a / b
}

fn ef_linear(t f32) f32 {
	return t
}

fn ef_quadratic_in(t f32) f32 {
	return ops.squared(t)
}

fn ef_quadratic_out(t f32) f32 {
	return 1.0 - ops.squared(1.0 - t)
}

fn ef_quadratic_in_out(t f32) f32 {
	if t < 0.5 {
		return 2.0 * ops.squared(t)
	}
	return 1.0 - ops.squared(-2.0 * t + 2.0) / 2.0
}

fn ef_cubic_in(t f32) f32 {
	return ops.cubed(t)
}

fn ef_cubic_out(t f32) f32 {
	return 1.0 - ops.cubed(1.0 - t)
}

fn ef_cubic_in_out(t f32) f32 {
	if t < 0.5 {
		return 4.0 * ops.cubed(t)
	}
	return 1.0 - ops.cubed(-2.0 * t + 2.0) / 2.0
}

fn ef_quartic_in(t f32) f32 {
	return t * t * t * t
}

fn ef_quartic_out(t f32) f32 {
	return 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t) * (1.0 - t)
}

fn ef_quartic_in_out(t f32) f32 {
	if t < 0.5 {
		return 8.0 * t * t * t * t
	}
	u := -2.0 * t + 2.0
	return 1.0 - u * u * u * u / 2.0
}

fn ef_quintic_in(t f32) f32 {
	return t * t * t * t * t
}

fn ef_quintic_out(t f32) f32 {
	return 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t) * (1.0 - t) * (1.0 - t)
}

fn ef_quintic_in_out(t f32) f32 {
	if t < 0.5 {
		return 16.0 * t * t * t * t * t
	}
	u := -2.0 * t + 2.0
	return 1.0 - u * u * u * u * u / 2.0
}

fn ef_smooth_step_in(t f32) f32 {
	return ((1.5 - 0.5 * t) * t) * t
}

fn ef_smooth_step_out(t f32) f32 {
	return (1.5 + (-0.5 * t) * t) * t
}

fn ef_smooth_step(t f32) f32 {
	return ((3.0 - 2.0 * t) * t) * t
}

fn ef_smoother_step_in(t f32) f32 {
	return (((2.5 + (-1.875 + 0.375 * t) * t) * t) * t) * t
}

fn ef_smoother_step_out(t f32) f32 {
	return (1.875 + ((-1.25 + (0.375 * t) * t) * t) * t) * t
}

fn ef_smoother_step(t f32) f32 {
	return (((10.0 + (-15.0 + 6.0 * t) * t) * t) * t) * t
}

fn ef_sine_in(t f32) f32 {
	return 1.0 - ops.cos(t * frac_pi_2)
}

fn ef_sine_out(t f32) f32 {
	return ops.sin(t * frac_pi_2)
}

fn ef_sine_in_out(t f32) f32 {
	return -(ops.cos(pi_f32 * t) - 1.0) / 2.0
}

fn ef_circular_in(t f32) f32 {
	return 1.0 - ops.sqrt(1.0 - ops.squared(t))
}

fn ef_circular_out(t f32) f32 {
	return ops.sqrt(1.0 - ops.squared(t - 1.0))
}

fn ef_circular_in_out(t f32) f32 {
	if t < 0.5 {
		return (1.0 - ops.sqrt(1.0 - ops.squared(2.0 * t))) / 2.0
	}
	return (ops.sqrt(1.0 - ops.squared(-2.0 * t + 2.0)) + 1.0) / 2.0
}

// ef_exponential_in is the rescaled `(2^(10t) - 1) / (2^10 - 1)`, which hits
// exactly 0 and 1 (spec §3.5).
fn ef_exponential_in(t f32) f32 {
	return ops.exp2(10.0 * t - log2_1023) - frac_1_1023
}

fn ef_exponential_out(t f32) f32 {
	return (frac_1_1023 + 1.0) - ops.exp2(-10.0 * t - (log2_1023 - 10.0))
}

fn ef_exponential_in_out(t f32) f32 {
	if t < 0.5 {
		return ops.exp2(20.0 * t - (log2_1023 + 1.0)) - (frac_1_1023 / 2.0)
	}
	return (frac_1_1023 / 2.0 + 1.0) - ops.exp2(-20.0 * t - (log2_1023 - 19.0))
}

fn ef_back_in(t f32) f32 {
	c := f32(1.70158)
	return (c + 1.0) * ops.cubed(t) - c * ops.squared(t)
}

fn ef_back_out(t f32) f32 {
	c := f32(1.70158)
	return 1.0 + (c + 1.0) * ops.cubed(t - 1.0) + c * ops.squared(t - 1.0)
}

fn ef_back_in_out(t f32) f32 {
	c1 := f32(1.70158)
	c2 := c1 + 1.525
	if t < 0.5 {
		return ops.squared(2.0 * t) * ((c2 + 1.0) * 2.0 * t - c2) / 2.0
	}
	return (ops.squared(2.0 * t - 2.0) * ((c2 + 1.0) * (2.0 * t - 2.0) + c2) + 2.0) / 2.0
}

fn ef_elastic_in(t f32) f32 {
	return -ops.powf(2.0, 10.0 * t - 10.0) * ops.sin((t * 10.0 - 10.75) * 2.0 * frac_pi_3)
}

fn ef_elastic_out(t f32) f32 {
	return ops.powf(2.0, -10.0 * t) * ops.sin((t * 10.0 - 0.75) * 2.0 * frac_pi_3) + 1.0
}

fn ef_elastic_in_out(t f32) f32 {
	c := (2.0 * pi_f32) / 4.5
	if t < 0.5 {
		return -ops.powf(2.0, 20.0 * t - 10.0) * ops.sin((t * 20.0 - 11.125) * c) / 2.0
	}
	return ops.powf(2.0, -20.0 * t + 10.0) * ops.sin((t * 20.0 - 11.125) * c) / 2.0 + 1.0
}

fn ef_bounce_in(t f32) f32 {
	return 1.0 - ef_bounce_out(1.0 - t)
}

fn ef_bounce_out(t f32) f32 {
	if t < fdiv(4, 11) {
		return (121.0 * ops.squared(t)) / 16.0
	} else if t < fdiv(8, 11) {
		return (fdiv(363, 40) * ops.squared(t)) - (fdiv(99, 10) * t) + fdiv(17, 5)
	} else if t < fdiv(9, 10) {
		return (fdiv(4356, 361) * ops.squared(t)) - (fdiv(35442, 1805) * t) + fdiv(16061, 1805)
	}
	return (fdiv(54, 5) * ops.squared(t)) - (fdiv(513, 25) * t) + fdiv(268, 25)
}

fn ef_bounce_in_out(t f32) f32 {
	if t < 0.5 {
		return (1.0 - ef_bounce_out(1.0 - 2.0 * t)) / 2.0
	}
	return (1.0 + ef_bounce_out(2.0 * t - 1.0)) / 2.0
}

fn ef_elastic(omega f32, t f32) f32 {
	return 1.0 - ops.squared(1.0 - t) * (2.0 * ops.sin(omega * t) / omega + ops.cos(omega * t))
}

// --- easing between values (Bevy's `Ease`, `EasingCurve`) ------------------------

// EasingCurve eases from `start` at t = 0 to `end` at t = 1 with an
// `EaseFunction`; its domain is the unit interval (Bevy's `EasingCurve`). T is
// any type `interpolating_curve_unbounded` accepts.
pub struct EasingCurve[T] {
pub:
	start   T
	end     T
	ease_fn EaseFunction
}

// easing_curve creates a curve from `start` to `end` shaped by `ease_fn`
// (Bevy's `EasingCurve::new`).
pub fn easing_curve[T](start T, end T, ease_fn EaseFunction) EasingCurve[T] {
	return EasingCurve[T]{
		start:   start
		end:     end
		ease_fn: ease_fn
	}
}

// domain returns the unit interval.
pub fn (c EasingCurve[T]) domain() Interval {
	return interval_unit
}

// sample_unchecked eases `t` and interpolates between the ends at the result.
pub fn (c EasingCurve[T]) sample_unchecked(t f32) T {
	return interpolate_unbounded(c.start, c.end, c.ease_fn.eval(t))
}

// InterpolatingCurve has constant speed from `start` at t = 0 to `end` at
// t = 1 and beyond, over every real t (the curve Bevy's
// `Ease::interpolating_curve_unbounded` returns).
pub struct InterpolatingCurve[T] {
pub:
	start T
	end   T
}

// interpolating_curve_unbounded returns the constant-speed curve through
// `start` at t = 0 and `end` at t = 1, defined everywhere (Bevy's
// `Ease::interpolating_curve_unbounded`). T is f32, `Vec2`, `Vec3`, `Vec3A`,
// `Vec4`, `Rot2`, `Quat`, `Dir2`, `Dir3`, `Dir3A`, `Isometry2d` or
// `Isometry3d`; other types do not compile.
pub fn interpolating_curve_unbounded[T](start T, end T) InterpolatingCurve[T] {
	return InterpolatingCurve[T]{
		start: start
		end:   end
	}
}

// domain returns every real number.
pub fn (c InterpolatingCurve[T]) domain() Interval {
	return interval_everywhere
}

// sample_unchecked returns the value at `t`.
pub fn (c InterpolatingCurve[T]) sample_unchecked(t f32) T {
	return interpolate_unbounded(c.start, c.end, t)
}

// interpolate_unbounded is Bevy's `Ease` for each type it implements it for.
// The types go through non-generic helpers: inside a generic function V
// resolves `slerp` on `Dir3` to the embedded `Vec3`'s (math/README.md, T6a).
fn interpolate_unbounded[T](start T, end T, t f32) T {
	$if T is f32 {
		return ease_f32(start, end, t)
	} $else $if T is math.Vec2 {
		return ease_vec2(start, end, t)
	} $else $if T is math.Vec3 {
		return ease_vec3(start, end, t)
	} $else $if T is math.Vec3A {
		return ease_vec3a(start, end, t)
	} $else $if T is math.Vec4 {
		return ease_vec4(start, end, t)
	} $else $if T is math.Rot2 {
		return ease_rot2(start, end, t)
	} $else $if T is math.Quat {
		return ease_quat(start, end, t)
	} $else $if T is math.Dir2 {
		return ease_dir2(start, end, t)
	} $else $if T is math.Dir3 {
		return ease_dir3(start, end, t)
	} $else $if T is math.Dir3A {
		return ease_dir3a(start, end, t)
	} $else $if T is math.Isometry2d {
		return ease_isometry2d(start, end, t)
	} $else $if T is math.Isometry3d {
		return ease_isometry3d(start, end, t)
	} $else {
		$compile_error('easing is defined for f32, Vec2, Vec3, Vec3A, Vec4, Rot2, Quat, Dir2, Dir3, Dir3A, Isometry2d and Isometry3d')
	}
}

// ease_f32 is `VectorSpace::lerp` for f32: `start * (1 - t) + end * t`.
fn ease_f32(start f32, end f32, t f32) f32 {
	return start * (1.0 - t) + end * t
}

// The vectors' `VectorSpace::lerp` is glam's `lerp`, `a * (1 - t) + b * t`.

fn ease_vec2(start math.Vec2, end math.Vec2, t f32) math.Vec2 {
	return start.lerp(end, t)
}

fn ease_vec3(start math.Vec3, end math.Vec3, t f32) math.Vec3 {
	return start.lerp(end, t)
}

fn ease_vec3a(start math.Vec3A, end math.Vec3A, t f32) math.Vec3A {
	return start.lerp(end, t)
}

fn ease_vec4(start math.Vec4, end math.Vec4, t f32) math.Vec4 {
	return start.lerp(end, t)
}

fn ease_rot2(start math.Rot2, end math.Rot2, t f32) math.Rot2 {
	return start.slerp(end, t)
}

// ease_quat rotates along the shortest path: Bevy flips `end` when the two
// are more than half a turn apart, then turns `start` about the difference's
// axis.
fn ease_quat(start math.Quat, end math.Quat, s f32) math.Quat {
	dot := start.dot(end)
	end_adjusted := if dot < 0.0 { end.neg() } else { end }
	difference := end_adjusted * start.inverse()
	axis, angle := difference.to_axis_angle()
	return math.quat_from_axis_angle(axis, angle * s) * start
}

fn ease_dir2(start math.Dir2, end math.Dir2, t f32) math.Dir2 {
	return start.slerp(end, t)
}

// ease_dir3 eases the rotation arc from `start` to `end`, then applies it to
// `start` (Bevy's `Ease for Dir3`).
fn ease_dir3(start math.Dir3, end math.Dir3, t f32) math.Dir3 {
	difference := math.quat_from_rotation_arc(start.as_vec3(), end.as_vec3())
	return ease_quat(math.quat_identity, difference, t).mul_dir3(start)
}

fn ease_dir3a(start math.Dir3A, end math.Dir3A, t f32) math.Dir3A {
	difference := math.quat_from_rotation_arc(start.as_vec3a().to_vec3(), end.as_vec3a().to_vec3())
	return ease_quat(math.quat_identity, difference, t).mul_dir3a(start)
}

fn ease_isometry2d(start math.Isometry2d, end math.Isometry2d, t f32) math.Isometry2d {
	return math.Isometry2d{
		rotation:    ease_rot2(start.rotation, end.rotation, t)
		translation: ease_vec2(start.translation, end.translation, t)
	}
}

fn ease_isometry3d(start math.Isometry3d, end math.Isometry3d, t f32) math.Isometry3d {
	return math.Isometry3d{
		rotation:    ease_quat(start.rotation, end.rotation, t)
		translation: ease_vec3a(start.translation, end.translation, t)
	}
}
