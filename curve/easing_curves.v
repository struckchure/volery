// The single-function easing curves (Bevy's `LinearCurve`, `SmoothStepCurve`,
// …): each is `Curve[f32]` over the unit interval, sampling the same function
// as the matching `EaseFunction` kind. Generated from the list in easing.v's
// `EaseKind`; edit both together.

module curve

// LinearCurve is `f(t) = t` (Bevy's `LinearCurve`).
pub struct LinearCurve {}

// domain returns the unit interval.
pub fn (c LinearCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c LinearCurve) sample_unchecked(t f32) f32 {
	return ef_linear(t)
}

// QuadraticInCurve is `f(t) = t²` (Bevy's `QuadraticInCurve`).
pub struct QuadraticInCurve {}

// domain returns the unit interval.
pub fn (c QuadraticInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuadraticInCurve) sample_unchecked(t f32) f32 {
	return ef_quadratic_in(t)
}

// QuadraticOutCurve is `f(t) = -(t * (t - 2.0))` (Bevy's `QuadraticOutCurve`).
pub struct QuadraticOutCurve {}

// domain returns the unit interval.
pub fn (c QuadraticOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuadraticOutCurve) sample_unchecked(t f32) f32 {
	return ef_quadratic_out(t)
}

// QuadraticInOutCurve is `quadratic_in` for t < 0.5 and `quadratic_out` for t >= 0.5 (Bevy's `QuadraticInOutCurve`).
pub struct QuadraticInOutCurve {}

// domain returns the unit interval.
pub fn (c QuadraticInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuadraticInOutCurve) sample_unchecked(t f32) f32 {
	return ef_quadratic_in_out(t)
}

// CubicInCurve is `f(t) = t³` (Bevy's `CubicInCurve`).
pub struct CubicInCurve {}

// domain returns the unit interval.
pub fn (c CubicInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c CubicInCurve) sample_unchecked(t f32) f32 {
	return ef_cubic_in(t)
}

// CubicOutCurve is `f(t) = (t - 1.0)³ + 1.0` (Bevy's `CubicOutCurve`).
pub struct CubicOutCurve {}

// domain returns the unit interval.
pub fn (c CubicOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c CubicOutCurve) sample_unchecked(t f32) f32 {
	return ef_cubic_out(t)
}

// CubicInOutCurve is `cubic_in` for t < 0.5 and `cubic_out` for t >= 0.5 (Bevy's `CubicInOutCurve`).
pub struct CubicInOutCurve {}

// domain returns the unit interval.
pub fn (c CubicInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c CubicInOutCurve) sample_unchecked(t f32) f32 {
	return ef_cubic_in_out(t)
}

// QuarticInCurve is `f(t) = t⁴` (Bevy's `QuarticInCurve`).
pub struct QuarticInCurve {}

// domain returns the unit interval.
pub fn (c QuarticInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuarticInCurve) sample_unchecked(t f32) f32 {
	return ef_quartic_in(t)
}

// QuarticOutCurve is `f(t) = 1.0 - (1.0 - t)⁴` (Bevy's `QuarticOutCurve`).
pub struct QuarticOutCurve {}

// domain returns the unit interval.
pub fn (c QuarticOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuarticOutCurve) sample_unchecked(t f32) f32 {
	return ef_quartic_out(t)
}

// QuarticInOutCurve is `quartic_in` for t < 0.5 and `quartic_out` for t >= 0.5 (Bevy's `QuarticInOutCurve`).
pub struct QuarticInOutCurve {}

// domain returns the unit interval.
pub fn (c QuarticInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuarticInOutCurve) sample_unchecked(t f32) f32 {
	return ef_quartic_in_out(t)
}

// QuinticInCurve is `f(t) = t⁵` (Bevy's `QuinticInCurve`).
pub struct QuinticInCurve {}

// domain returns the unit interval.
pub fn (c QuinticInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuinticInCurve) sample_unchecked(t f32) f32 {
	return ef_quintic_in(t)
}

// QuinticOutCurve is `f(t) = (t - 1.0)⁵ + 1.0` (Bevy's `QuinticOutCurve`).
pub struct QuinticOutCurve {}

// domain returns the unit interval.
pub fn (c QuinticOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuinticOutCurve) sample_unchecked(t f32) f32 {
	return ef_quintic_out(t)
}

// QuinticInOutCurve is `quintic_in` for t < 0.5 and `quintic_out` for t >= 0.5 (Bevy's `QuinticInOutCurve`).
pub struct QuinticInOutCurve {}

// domain returns the unit interval.
pub fn (c QuinticInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c QuinticInOutCurve) sample_unchecked(t f32) f32 {
	return ef_quintic_in_out(t)
}

// SmoothStepInCurve is the first half of `smooth_step` (Bevy's `SmoothStepInCurve`).
pub struct SmoothStepInCurve {}

// domain returns the unit interval.
pub fn (c SmoothStepInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SmoothStepInCurve) sample_unchecked(t f32) f32 {
	return ef_smooth_step_in(t)
}

// SmoothStepOutCurve is the second half of `smooth_step` (Bevy's `SmoothStepOutCurve`).
pub struct SmoothStepOutCurve {}

// domain returns the unit interval.
pub fn (c SmoothStepOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SmoothStepOutCurve) sample_unchecked(t f32) f32 {
	return ef_smooth_step_out(t)
}

// SmoothStepCurve is `f(t) = 3t² - 2t³` (Bevy's `SmoothStepCurve`).
pub struct SmoothStepCurve {}

// domain returns the unit interval.
pub fn (c SmoothStepCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SmoothStepCurve) sample_unchecked(t f32) f32 {
	return ef_smooth_step(t)
}

// SmootherStepInCurve is the first half of `smoother_step` (Bevy's `SmootherStepInCurve`).
pub struct SmootherStepInCurve {}

// domain returns the unit interval.
pub fn (c SmootherStepInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SmootherStepInCurve) sample_unchecked(t f32) f32 {
	return ef_smoother_step_in(t)
}

// SmootherStepOutCurve is the second half of `smoother_step` (Bevy's `SmootherStepOutCurve`).
pub struct SmootherStepOutCurve {}

// domain returns the unit interval.
pub fn (c SmootherStepOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SmootherStepOutCurve) sample_unchecked(t f32) f32 {
	return ef_smoother_step_out(t)
}

// SmootherStepCurve is `f(t) = 6t⁵ - 15t⁴ + 10t³` (Bevy's `SmootherStepCurve`).
pub struct SmootherStepCurve {}

// domain returns the unit interval.
pub fn (c SmootherStepCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SmootherStepCurve) sample_unchecked(t f32) f32 {
	return ef_smoother_step(t)
}

// SineInCurve is `f(t) = 1.0 - cos(t * π / 2.0)` (Bevy's `SineInCurve`).
pub struct SineInCurve {}

// domain returns the unit interval.
pub fn (c SineInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SineInCurve) sample_unchecked(t f32) f32 {
	return ef_sine_in(t)
}

// SineOutCurve is `f(t) = sin(t * π / 2.0)` (Bevy's `SineOutCurve`).
pub struct SineOutCurve {}

// domain returns the unit interval.
pub fn (c SineOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SineOutCurve) sample_unchecked(t f32) f32 {
	return ef_sine_out(t)
}

// SineInOutCurve is `sine_in` for t < 0.5 and `sine_out` for t >= 0.5 (Bevy's `SineInOutCurve`).
pub struct SineInOutCurve {}

// domain returns the unit interval.
pub fn (c SineInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c SineInOutCurve) sample_unchecked(t f32) f32 {
	return ef_sine_in_out(t)
}

// CircularInCurve is `f(t) = 1.0 - sqrt(1.0 - t²)` (Bevy's `CircularInCurve`).
pub struct CircularInCurve {}

// domain returns the unit interval.
pub fn (c CircularInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c CircularInCurve) sample_unchecked(t f32) f32 {
	return ef_circular_in(t)
}

// CircularOutCurve is `f(t) = sqrt((2.0 - t) * t)` (Bevy's `CircularOutCurve`).
pub struct CircularOutCurve {}

// domain returns the unit interval.
pub fn (c CircularOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c CircularOutCurve) sample_unchecked(t f32) f32 {
	return ef_circular_out(t)
}

// CircularInOutCurve is `circular_in` for t < 0.5 and `circular_out` for t >= 0.5 (Bevy's `CircularInOutCurve`).
pub struct CircularInOutCurve {}

// domain returns the unit interval.
pub fn (c CircularInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c CircularInOutCurve) sample_unchecked(t f32) f32 {
	return ef_circular_in_out(t)
}

// ExponentialInCurve is `f(t) ≈ 2.0^(10.0 * (t - 1.0))`, adjusted to hit (0, 0) and (1, 1) (Bevy's `ExponentialInCurve`).
pub struct ExponentialInCurve {}

// domain returns the unit interval.
pub fn (c ExponentialInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c ExponentialInCurve) sample_unchecked(t f32) f32 {
	return ef_exponential_in(t)
}

// ExponentialOutCurve is `f(t) ≈ 1.0 - 2.0^(-10.0 * t)`, adjusted to hit (0, 0) and (1, 1) (Bevy's `ExponentialOutCurve`).
pub struct ExponentialOutCurve {}

// domain returns the unit interval.
pub fn (c ExponentialOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c ExponentialOutCurve) sample_unchecked(t f32) f32 {
	return ef_exponential_out(t)
}

// ExponentialInOutCurve is `exponential_in` for t < 0.5 and `exponential_out` for t >= 0.5 (Bevy's `ExponentialInOutCurve`).
pub struct ExponentialInOutCurve {}

// domain returns the unit interval.
pub fn (c ExponentialInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c ExponentialInOutCurve) sample_unchecked(t f32) f32 {
	return ef_exponential_in_out(t)
}

// ElasticInCurve is `f(t) = -2.0^(10.0 * t - 10.0) * sin((t * 10.0 - 10.75) * 2.0 * π / 3.0)` (Bevy's `ElasticInCurve`).
pub struct ElasticInCurve {}

// domain returns the unit interval.
pub fn (c ElasticInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c ElasticInCurve) sample_unchecked(t f32) f32 {
	return ef_elastic_in(t)
}

// ElasticOutCurve is `f(t) = 2.0^(-10.0 * t) * sin((t * 10.0 - 0.75) * 2.0 * π / 3.0) + 1.0` (Bevy's `ElasticOutCurve`).
pub struct ElasticOutCurve {}

// domain returns the unit interval.
pub fn (c ElasticOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c ElasticOutCurve) sample_unchecked(t f32) f32 {
	return ef_elastic_out(t)
}

// ElasticInOutCurve is `elastic_in` for t < 0.5 and `elastic_out` for t >= 0.5 (Bevy's `ElasticInOutCurve`).
pub struct ElasticInOutCurve {}

// domain returns the unit interval.
pub fn (c ElasticInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c ElasticInOutCurve) sample_unchecked(t f32) f32 {
	return ef_elastic_in_out(t)
}

// BackInCurve is `f(t) = 2.70158 * t³ - 1.70158 * t²` (Bevy's `BackInCurve`).
pub struct BackInCurve {}

// domain returns the unit interval.
pub fn (c BackInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c BackInCurve) sample_unchecked(t f32) f32 {
	return ef_back_in(t)
}

// BackOutCurve is `f(t) = 1.0 + 2.70158 * (t - 1.0)³ + 1.70158 * (t - 1.0)²` (Bevy's `BackOutCurve`).
pub struct BackOutCurve {}

// domain returns the unit interval.
pub fn (c BackOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c BackOutCurve) sample_unchecked(t f32) f32 {
	return ef_back_out(t)
}

// BackInOutCurve is `back_in` for t < 0.5 and `back_out` for t >= 0.5 (Bevy's `BackInOutCurve`).
pub struct BackInOutCurve {}

// domain returns the unit interval.
pub fn (c BackInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c BackInOutCurve) sample_unchecked(t f32) f32 {
	return ef_back_in_out(t)
}

// BounceInCurve is bouncy at the start (Bevy's `BounceInCurve`).
pub struct BounceInCurve {}

// domain returns the unit interval.
pub fn (c BounceInCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c BounceInCurve) sample_unchecked(t f32) f32 {
	return ef_bounce_in(t)
}

// BounceOutCurve is bouncy at the end (Bevy's `BounceOutCurve`).
pub struct BounceOutCurve {}

// domain returns the unit interval.
pub fn (c BounceOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c BounceOutCurve) sample_unchecked(t f32) f32 {
	return ef_bounce_out(t)
}

// BounceInOutCurve is `bounce_in` for t < 0.5 and `bounce_out` for t >= 0.5 (Bevy's `BounceInOutCurve`).
pub struct BounceInOutCurve {}

// domain returns the unit interval.
pub fn (c BounceInOutCurve) domain() Interval {
	return interval_unit
}

// sample_unchecked returns the easing function at `t`.
pub fn (c BounceInOutCurve) sample_unchecked(t f32) f32 {
	return ef_bounce_in_out(t)
}
