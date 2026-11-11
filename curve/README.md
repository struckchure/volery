# volery.curve

Bevy 0.20's `bevy_curve`: the `Curve[T]` interface, intervals and adaptors (T10a) and easing (T10b); splines (T11a) and sample curves (T11b) follow. Spec: [Phase 1](../docs/phases/phase-01-foundation-libraries.md) §3.5.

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
import volery.curve
import volery.math.ops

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
- **Deferred:** `CurveResampleExt` (`resample`, `resample_auto`, `resample_uneven`, `resample_uneven_auto`) needs the sample curves and their cores, and comes with T11b. `flip` returns a `FlipCurve` where Bevy returns `impl Curve` (a `map`).
- **Not provided:** reflection, serde, `Debug`, `TryFrom<RangeInclusive<f32>>` (use `interval(start, end)!`), `PartialOrd` on `Interval`.
- **Tests:** all 8 of `interval.rs` (`interval_test.v`, internal so it can check `linear_map_to`) and 12 of `lib.rs`'s 17 (15 since T10b) (`curve_test.v`, external, so it reads `curve.map(…)` as users do), plus tests of our own for the adaptors and errors Bevy does not test (`chain`, `graph`, `zip`, `flip`, `reparametrize_linear`, `reparametrize_by_curve`, `samples`, the error kinds and messages, vector-valued curves). `lib.rs`'s `linear_curve`, `easing_curves_step` and `easing_curves_quadratic` came with `EasingCurve` in T10b; `resampling` and `uneven_resampling` need the resampled curves (T11b).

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
