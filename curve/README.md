# volery.curve

Bevy 0.20's `bevy_curve`: the `Curve[T]` interface, intervals and adaptors (T10a); easing (T10b), splines (T11a) and sample curves (T11b) follow. Spec: [Phase 1](../docs/phases/phase-01-foundation-libraries.md) §3.5.

```sh
v -W -cc cc test curve
```

| Path | What |
|---|---|
| `interval.v` | `Interval` and its errors (Bevy's `interval.rs`) |
| `curve.v` | The `Curve[T]` interface, sampling, the adaptor functions (`map`, `reverse`, `chain`, …), `Pair` and the errors (Bevy's `lib.rs`: `Curve`, `CurveExt`) |
| `adaptors.v` | `ConstantCurve`, `FunctionCurve` and the adaptor curve types (Bevy's `adaptors.rs`) |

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
- **Tests:** all 8 of `interval.rs` (`interval_test.v`, internal so it can check `linear_map_to`) and 12 of `lib.rs`'s 17 (`curve_test.v`, external, so it reads `curve.map(…)` as users do), plus tests of our own for the adaptors and errors Bevy does not test (`chain`, `graph`, `zip`, `flip`, `reparametrize_linear`, `reparametrize_by_curve`, `samples`, the error kinds and messages, vector-valued curves). `lib.rs`'s `linear_curve`, `easing_curves_step` and `easing_curves_quadratic` need `EasingCurve` (T10b); `resampling` and `uneven_resampling` need the resampled curves (T11b).

### V bug: generic calls inferred from an interface argument

Pinned in `spikes/v_capabilities/compile_test.v` (`test_generic_call_inferred_from_interface_not_instantiated`, 2026-11-11). Called from another module, a function such as `curve.sample[T](c Curve[T], t f32)` whose T V infers from the interface argument is emitted uninstantiated, and the C compiler rejects the program, when the call is a bare operand of `==` (`curve.sample(c, t) == none`), an `if x := …` guard, or has an argument with `!` propagation (`curve.reparametrize(c, curve.interval(0, 1)!, f)`). Plain assignments and calls ending in `?` / `!` are fine. In those positions give the type argument (`curve.sample[f32](c, t) == none`) or assign the argument or result first; `curve_test.v` does so.
