# volery.pkg.curve

Bevy 0.20's `bevy_curve`: the `Curve[T]` interface, intervals and adaptors (T10a), easing (T10b), cubic and rational splines (T11a), and the sample curves, their cores and resampling (T11b). Spec: [Phase 1](../../docs/phases/phase-01-foundation-libraries.md) §3.5.

```sh
v -W -cc cc test curve
```

| Path | What |
|---|---|
| `interval.v` | `Interval` and its errors (Bevy's `interval.rs`) |
| `curve.v` | The `Curve[T]` interface, sampling, the adaptor functions (`map`, `reverse`, `chain`, …), `Pair` and the errors (Bevy's `lib.rs`: `Curve`, `CurveExt`) |
| `adaptors.v` | `ConstantCurve`, `FunctionCurve` and the adaptor curve types (Bevy's `adaptors.rs`) |
| `easing.v` | `EaseFunction`, `EaseKind`, `JumpAt`, `EasingCurve[T]`, `interpolating_curve_unbounded` and the easing formulas (Bevy's `easing.rs`) |
| `easing_curves.v` | The single-function curves (`SmoothStepCurve`, …), generated from the `EaseKind` list |
| `cubic.v` | The cubic spline generators (Bézier, Hermite, cardinal and Catmull-Rom, B-spline, linear), `CubicSegment`, `CubicCurve` and their errors (Bevy's `cubic_splines/mod.rs` and `curve_impls.rs`) |
| `rational.v` | `CubicNurbs`, `RationalSegment`, `RationalCurve` and `CubicNurbsError` (the same files) |
| `cores.v` | `EvenCore`, `UnevenCore`, `ChunkedUnevenCore`, `InterpolationDatum`, `even_interp`, `uneven_interp` and the core errors (Bevy's `cores.rs`) |
| `sample_curves.v` | `SampleCurve`, `SampleAutoCurve`, `UnevenSampleCurve`, `UnevenSampleAutoCurve` (Bevy's `sample_curves.rs`) and resampling (`resample`, `resample_auto`, `resample_uneven`, `resample_uneven_auto`: Bevy's `CurveResampleExt`) |

## Design

A curve is any value with a domain and a sampler, matched structurally by V's generic interface:

```v
pub interface Curve[T] {
	domain() Interval
	sample_unchecked(t f32) T
}
```

Bevy's `CurveExt` methods are generic functions over that interface, as spec §3.5 says, and V infers the type arguments from the curve:

```v
import volery.pkg.curve
import volery.pkg.math.ops

c := curve.function_curve(curve.interval(0.0, 1.0)!, fn (t f32) f32 {
	return t * 3.0 + 1.0
})
rev := curve.reverse(c)!                 // Bevy: c.reverse().unwrap()
doubled := curve.map(rev, fn (x f32) f32 { // Bevy: rev.map(|x| x * 2.0)
	return x * 2.0
})
y := curve.sample(doubled, 0.25) or { 0 } // Bevy: doubled.sample(0.25)
```

- **Functions, not methods.** V allows methods on a generic interface but not with their own type parameters, so `map`, `zip` and `flip` could not be methods (checked 2026-11-11). Methods would also only exist on interface values, not on the curve structs. One calling style for everything keeps it simple: `curve.reverse(c)!`, `curve.map(c, f)`.
- **Adaptors hold their inputs as `Curve[T]` interface values**, where Bevy holds them as generic type parameters (`MapCurve<S, T, C, F>`). The adaptor structs therefore have fewer type parameters (`MapCurve[S, T]`), and any curve, including another adaptor, can be passed. Each interface value is one heap allocation when the adaptor is built; sampling is an indirect call per layer. Bevy's `by_ref` and the `Curve` impl for `Deref` types are not needed: V copies the curve into the interface, and curves are immutable.
- **Tuples are `Pair[A, B]`** (`first`, `second`): `graph` gives `Pair[f32, T]`, `zip` gives `Pair[S, T]`.
- **Iterators are arrays.** `sample_iter`, `sample_iter_unchecked`, `sample_iter_clamped`, `samples` and `Interval.spaced_points` return arrays; `sample_iter` returns `[]?T`.
- **`VectorSpace` is not a trait.** `chain_continue` needs `+` and `-` on T, which V checks when it is instantiated: f32, f64 and the math vector types all work. The same comptime duck typing replaces `ScalarField` and `NormedVectorSpace` (spec §7, "Rust-shaped designs replaced").
- **Errors** follow D8: structs embedding `Error` with a `kind` enum where Bevy's has variants, and Bevy's messages from `msg()`. `ResamplingError.count` carries `NotEnoughSamples(usize)`.
- **`Interval`'s fields are private**, so every value is a valid interval: build one with `interval(start, end)!` or use `interval_unit` / `interval_everywhere`. `linear_map_to` (crate-private in Bevy) is public and returns a `LinearMap` struct (`apply(x)`) rather than a closure.

## Parity notes and divergences (T10a)

`.ref/bevy/crates/bevy_curve/src/interval.rs`, `lib.rs`, `adaptors.rs`.

- **API coverage:** every public item of `interval.rs` and `adaptors.rs`, and `Curve` / `CurveExt` from `lib.rs`: `sample`, `sample_clamped`, `sample_iter`, `sample_iter_unchecked`, `sample_iter_clamped`, `map`, `reparametrize`, `reparametrize_linear`, `reparametrize_by_curve`, `graph`, `zip`, `chain`, `reverse`, `repeat`, `forever`, `ping_pong`, `chain_continue`, `samples`, `flip`, and the errors (`InvalidIntervalError`, `SpacedPointsError`, `LinearMapError`, `LinearReparamError`, `ReverseError`, `RepeatError`, `PingPongError`, `ChainError`, `ResamplingError`).
- **Same arithmetic as Bevy:** the adaptors sample in Bevy's order (`chain_continue` takes its offset as Bevy does, sampling the second curve at the first curve's start), `repeat`/`forever` use `rem_euclid` with Bevy's seam rule, `intersect` orders ends by IEEE 754 total order as `f32::total_cmp`, and `clamp` keeps NaN like Rust's `f32::clamp`.
- **`CurveResampleExt`** (`resample`, `resample_auto`, `resample_uneven`, `resample_uneven_auto`) came with the sample curves in T11b. `flip` returns a `FlipCurve` where Bevy returns `impl Curve` (a `map`).
- **Not provided:** reflection, serde, `Debug`, `TryFrom<RangeInclusive<f32>>` (use `interval(start, end)!`), `PartialOrd` on `Interval`.
- **Tests:** all 8 of `interval.rs` (`interval_test.v`, internal so it can check `linear_map_to`) and 12 of `lib.rs`'s 17 (all 17 since T11b) (`curve_test.v`, external, so it reads `curve.map(…)` as users do), plus tests of our own for the adaptors and errors Bevy does not test (`chain`, `graph`, `zip`, `flip`, `reparametrize_linear`, `reparametrize_by_curve`, `samples`, the error kinds and messages, vector-valued curves). `lib.rs`'s `linear_curve`, `easing_curves_step` and `easing_curves_quadratic` came with `EasingCurve` in T10b; `resampling` and `uneven_resampling` came with the resampled curves in T11b.

## Parity notes and divergences (T10b: easing)

`.ref/bevy/crates/bevy_curve/src/easing.rs`.

```v
c := curve.easing_curve(math.vec2(0, 0), math.vec2(1, 2), curve.ease(.smooth_step))
p := c.sample_unchecked(0.25)              // Bevy: EasingCurve::new(a, b, EaseFunction::SmoothStep)
s := curve.ease_steps(4, .start)           // Bevy: EaseFunction::Steps(4, JumpAt::Start)
e := curve.ease_elastic(50.0)              // Bevy: EaseFunction::Elastic(50.0)
```

- **`EaseFunction` is an enum plus parameters** (spec §3.5): `EaseKind` names Bevy's 39 variants in snake case (`.smooth_step`, `.exponential_in_out`, `.steps`, `.elastic`), and the `EaseFunction` struct holds the kind with the parameters of the two that take them (`num_steps` and `jump_at` for `.steps`, `omega` for `.elastic`). Build one with `ease(kind)`, `ease_steps(n, jump_at)` or `ease_elastic(omega)`; it is a `Curve[f32]` over the unit interval, and two are equal when kind and parameters are.
- **Same arithmetic as Bevy:** every formula keeps Bevy's f32 operation order (Bevy's constants such as `LOG2_1023` round to the same f32 from the decimal and through f64; Rust's `4.0 / 11.0` between f32 literals is an f32 division, `fdiv`). `ExponentialIn`/`Out`/`InOut` are Bevy's rescaled forms and hit exactly 0 and 1 (tested); Bevy's `Elastic*` kinds miss 0 and 1 by about 2^-10, and so do ours.
- **`Ease` is a generic function, not a trait.** `interpolating_curve_unbounded(start, end)` returns an `InterpolatingCurve[T]` defined everywhere, for the types Bevy implements `Ease` for: f32, `Vec2`, `Vec3`, `Vec3A`, `Vec4` (`VectorSpace::lerp`, `a * (1 - t) + b * t`), `Rot2` and `Dir2` (`slerp`), `Quat` (shortest path: `end` is negated when the dot product is negative, then `start` turns about the difference's axis), `Dir3` and `Dir3A` (the rotation arc eased from the identity, applied to `start`), `Isometry2d` and `Isometry3d` (rotation and translation eased separately). Other types are a compile error naming the supported ones. `EasingCurve[T]` samples it at the eased time, as Bevy's does.
- **Per-sample work:** Bevy's `Quat` easing computes the difference's axis and angle when the curve is built; ours computes them per sample (same operations, same results). Bevy's `EasingCurve` rebuilds the interpolating curve per sample anyway.
- **`JumpAt`'s `None` is `.@none`** (`none` is a V keyword), and `.end` is declared first so that the zero value is Bevy's `Default`.
- **Not provided:** `Ease` for tuples and for `Sum<V, W>`, the `EaseVectorSpace` marker trait (V checks the operations when it instantiates), reflection, serde, `Debug`.
- **Tests:** all 12 of `easing.rs` (`easing_test.v`, internal, as Bevy's use the crate-private `eval`), `lib.rs`'s `linear_curve`, `easing_curves_step` and `easing_curves_quadratic` (carried from T10a, in `curve_test.v`) and the doc examples of `EasingCurve` and `EaseFunction`, plus tests of our own: exact 0 and 1 for the exponential kinds, every kind's ends, zero steps, the `JumpAt` default, the shortest `Quat` path, direction easing, unbounded vector easing.

### V bug: generic calls inferred from an interface argument

Pinned in `spikes/v_capabilities/compile_test.v` (`test_generic_call_inferred_from_interface_not_instantiated`, 2026-11-11). Called from another module, a function such as `curve.sample[T](c Curve[T], t f32)` whose T V infers from the interface argument is emitted uninstantiated, and the C compiler rejects the program, when the call is a bare operand of `==` (`curve.sample(c, t) == none`), an `if x := …` guard, or has an argument with `!` propagation (`curve.reparametrize(c, curve.interval(0, 1)!, f)`). Plain assignments and calls ending in `?` / `!` are fine. In those positions give the type argument (`curve.sample[f32](c, t) == none`) or assign the argument or result first; `curve_test.v` does so.

## Parity notes and divergences (T11a: cubic and rational splines)

`.ref/bevy/crates/bevy_curve/src/cubic_splines/mod.rs` and `curve_impls.rs` (Bevy 0.20 moved the splines from `bevy_math` to `bevy_curve`).

```v
p := [math.vec2(0, 0), math.vec2(1, 2), math.vec2(3, 1), math.vec2(4, 3)]
c := curve.cubic_catmull_rom(p).to_curve()! // Bevy: CubicCardinalSpline::new_catmull_rom(p).to_curve()?
pos := c.position(1.5)
e := curve.cubic_segment_new_bezier_easing(math.vec2(0.25, 0.1), math.vec2(0.25, 1))
y := e.ease(0.5)                          // CSS cubic-bezier(.25, .1, .25, 1)
nurbs := curve.cubic_nurbs(p, weights: [f32(1), 2, 2, 1])!
n := nurbs.to_curve()!
```

- **Generic over the point type.** Every spline is generic over P, which must support `+`, `-` and scaling by an f32: f32 itself or a vector with `mul_scalar` and `div_scalar` (math's `Vec2`, `Vec3`, `Vec3A`, `Vec4`; as in Bevy, whose bound is `VectorSpace<Scalar = f32>`, the f64 types do not apply). Private helpers (`vs_scale`, `vs_div`, `vs_zero`) dispatch with `$if P is f32`; V checks the operations when it instantiates. Tested with f32, `Vec2`, `Vec3`, `Vec3A` and `Vec4`.
- **Same arithmetic as Bevy:** the characteristic matrices (Bézier, Hermite, cardinal, B-spline divided by 6 at run time, NURBS from Qin's formulas), the coefficient products, Horner evaluation of position, velocity and acceleration, the rational quotient-rule derivatives, the knot rescaling and the segment lookup (`floor(t)` saturated as Rust's `as usize`, rational spans walked in order) keep Bevy's f32 operation order. `CubicSegment.ease` is Bevy's Newton–Raphson: clamp to [0, 1] (NaN stays NaN), error 1e-5, at most 8 iterations.
- **API coverage:** every public item of `cubic_splines`: `CubicBezier`, `CubicHermite`, `CubicCardinalSpline` (`cubic_catmull_rom` is `new_catmull_rom`), `CubicBSpline`, `CubicNurbs` (`cubic_nurbs_uniform_knots`, `cubic_nurbs_open_uniform_knots`), `LinearSpline`, `CubicSegment` (`cubic_segment_new_bezier`, `cubic_segment_new_bezier_easing`, `ease`, `position`, `velocity`, `acceleration`, `iter_*`), `CubicCurve` and `RationalCurve` (`*_from_segments`, `position`, `velocity`, `acceleration`, `iter_*`, `push_segment`, `extend`, `length` for rational), `RationalSegment`, the errors (`CubicBezierError`, `InsufficientDataError`, `CubicNurbsError` with a kind), the `From` conversions (`to_rational_segment`, `to_rational_curve`) and the `Curve` impls of the four curve types (`domain`, `sample_unchecked`).
- **Generator traits are methods.** Bevy's `CubicGenerator`, `CyclicCubicGenerator` and `RationalGenerator` are the methods `to_curve()` and `to_curve_cyclic()` on each spline, returning `!CubicCurve[P]` / `!RationalCurve[P]`. They are not V interfaces: a generic interface whose method returns a generic struct, instantiated with an alias such as `math.Vec2`, does not compile (V bug, pinned).
- **Curves store coefficients, not segments.** Bevy's `CubicCurve` holds `Vec<CubicSegment<P>>`; ours holds each segment's `[4]P` coefficients (and `RationalCurve` the weights and knot spans), and `segment(i)` / `segment_count()` replace Bevy's `segments()` slice. A generic struct of P nested in another generic type gets two C names when P is an alias (the same V bug), and V's generated `==` for a `[][4]P` field does not compile, so compare curves segment by segment. `CubicHermite` keeps its points and tangents in two parallel arrays where Bevy stores `(point, tangent)` pairs.
- **Optional NURBS arguments** are named: `cubic_nurbs(points, weights: [...], knots: [...])` (`@[params]` struct `CubicNurbsParams`), because V cannot pass `none` to an option parameter of a generic function.
- **Iterators are arrays** (`iter_positions(n)` returns `n + 1` points); `iter_samples` takes a `fn (segment_or_curve, f32) P`.
- **Bevy quirks kept:** an empty cyclic B-spline reports `expected: 2` (its acyclic form says 4); the cyclic cardinal spline's first segment joins the first two points while the cyclic B-spline's extra segments come last; a curve's zero value (`CubicCurve[P]{}`) is empty and its `domain()` panics, as Bevy's `expect` would on an invalid curve.
- **Not provided:** `SampleDerivative` / `SampleTwoDerivatives` and `WithDerivative` (derivative traits are out of Phase 1; `velocity` and `acceleration` give the same values), reflection, serde, `Debug`.
- **Tests:** all 7 of `mod.rs` (`cubic_test.v`: `cubic`, `easing_simple`, `easing_overshoot`, `easing_undershoot`, `cardinal_control_pts`, `cubic_to_rational`, `nurbs_circular_arc`, with Bevy's tolerances), plus 10 of our own: every generator's error and message, NURBS validation, default weights and knots and both knot helpers, Hermite and Catmull-Rom interpolation, closed cyclic curves, linear splines with extrapolation, derivatives against finite differences, the `Curve` interface and segment access, rational segment lookup across uneven spans, f32 / `Vec3` / `Vec3A` / `Vec4` points, and `ease` clamping and NaN.

## Parity notes and divergences (T11b: sample curves and cores)

Bevy 0.20 `crates/bevy_curve/src/cores.rs`, `sample_curves.rs`, and `CurveResampleExt` from `lib.rs`.

- **API coverage:** every public item of `cores.rs` and `sample_curves.rs`, and `CurveResampleExt`: `InterpolationDatum` (with `map`), `EvenCore` (`even_core`, `domain`, `sample_with`, `sample_interp`, `sample_interp_timed`), `EvenCoreError`, `even_interp`, `UnevenCore` (`uneven_core`, the same methods, `map_sample_times`), `UnevenCoreError`, `ChunkedUnevenCore` (`chunked_uneven_core`, `chunked_uneven_core_width_inferred`, `domain`, `width`, `sample_interp`, `sample_interp_timed`), `ChunkedUnevenCoreError`, `uneven_interp`, the four sample curves with their constructors (`sample_curve`, `sample_auto_curve`, `uneven_sample_curve`, `uneven_sample_auto_curve`) and `map_sample_times` on the uneven ones, and `resample`, `resample_auto`, `resample_uneven`, `resample_uneven_auto` as functions over `Curve[T]`.
- **`InterpolationDatum` is a struct with a kind** (`.exact`, `.left_tail`, `.right_tail`, `.between`) and fields `a`, `b`, `s`, where Bevy's is an enum whose variants carry values: `a` holds the value of the first three, `.between` uses all three. Bevy's variants carry references into the core; ours carry copies, and `ChunkedUnevenCore`'s carry slices (`[]T`) that share the core's array. The timed forms carry `Pair[f32, T]`.
- **Interpolation is a function value.** Bevy's `SampleCurve<T, I>` and `UnevenSampleCurve<T, I>` are generic over the interpolation's type; ours hold `fn (T, T, f32) T` (`sample_curve(domain, samples, f)!`), so a named function, a closure or a function variable all work. V anonymous functions declare their argument types, which Bevy infers. The automatic curves use `math.interpolate_stable` (Bevy's `StableInterpolate`): f32, the f32 vectors, `Rot2`, `Quat`, the directions; other types fail to compile.
- **Constructors take arrays of `Pair[f32, T]`** for timed samples (Bevy's `IntoIterator<Item = (f32, T)>`) and copy the samples. The cores' fields are public, as Bevy's are, so code can build or change a core directly; the constructors establish the invariants the methods rely on. The sample curves' cores are private, as Bevy's are crate-private; `core()` returns a copy.
- **Same arithmetic as Bevy:** `even_interp` and `uneven_interp` keep Bevy's operations (an inner sample time is `.between` with fraction 0 for even cores, `.exact` for uneven ones); times are filtered to finite ones, sorted by `f32::total_cmp` (so -0.0 sorts before 0.0) and deduplicated with `==` (so -0.0 and 0.0 count as one), and resampling keeps only times inside the domain. `uneven_interp` panics on a NaN time, as Bevy's `partial_cmp().unwrap()` does. Sampling outside the domain returns the nearer end sample, as Bevy's `sample_with` clamps implicitly.
- **Repeated times:** Bevy sorts timed samples with an unstable sort and keeps the first of each run of equal times, so which sample survives a repeated time is unspecified there; ours keeps the one given first.
- **`ChunkedUnevenCore` keeps its values in the order given** while sorting the times, as Bevy's does; give times already sorted if the chunks must follow them.
- **Not provided:** reflection, serde, `Debug`.
- **`ColorCurve`** (`volery.pkg.color`) is now built on `EvenCore`, as Bevy's is; `color.EvenCoreError` is an alias of `curve.EvenCoreError`.
- **Tests:** all 3 of `cores.rs` (`cores_test.v`, internal, as Bevy's are), all 3 of `sample_curves.rs` (`sample_curves_test.v`, external; Bevy's two `reflect_*` tests check that a named function, a closure and a function pointer are accepted, which ours check by building and sampling each, without reflection) and `lib.rs`'s `resampling` and `uneven_resampling` (carried from T10a, in `curve_test.v`), plus tests of our own: the core errors and messages, filtering, `total_cmp` ordering and -0.0 deduplication, `sample_with`, the timed data, `map_sample_times` (re-sorting and losing keyframes), width inference, `InterpolationDatum.map`, sampling and clamping through the `Curve` interface, the automatic curves over `Vec2`, `Rot2` and `Quat`, and the resampling errors.
- **`bevy_curve`'s in-scope tests:** 8 (`interval.rs`) + 17 (`lib.rs`) + 12 (`easing.rs`) + 7 (`cubic_splines/mod.rs`) + 3 (`cores.rs`) + 3 (`sample_curves.rs`) = 50, all ported and passing.

### V bug: generic structs over an alias get two C names

Pinned in `spikes/v_capabilities/compile_test.v` (`test_generic_interface_with_alias_type_argument_fails`, `test_generic_call_on_generic_result_with_alias_fails`, 2026-11-11). When the type argument is an alias of a generic instance (`math.Vec2` is `Vec2T[f32]`), V sometimes names the instance after the alias (`CubicCurve_Vec2`) and sometimes after the base type (`CubicCurve_Vec2T_f32`), and the C compiler rejects the mix. It happens with a generic interface returning a generic struct, with a generic struct nested in another generic type, with a non-generic signature spelling the instance with the alias (`fn f() CubicSegment[math.Vec2]`; `cubic_segment_new_bezier_easing` is therefore declared with `math.Vec2T[f32]`, the same type), when a generic call's argument is another generic call's result (`curve.cubic_segment_new_bezier(quad(a, b, c, d))`), and when a method is called on a propagated generic result (`curve.cubic_nurbs(p)!.to_curve()!`). In user code: bind intermediate results to variables (the points before building a spline, the spline before `to_curve()` when it came through `!`) (`p := quad(…)`, then `curve.cubic_segment_new_bezier(p)`), and write helpers that take or return spline types as generic functions or with the base type. Values built directly from `math.vec2(…)` lists, as in the example above, are fine.
