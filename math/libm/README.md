# volery.math.libm

A pure-V port of musl's libm (roadmap Principle 7: no C maths in Volery), through Rust's `libm` crate 0.2.16, the crate Bevy's `libm` feature uses. Results are identical on every platform and match Bevy built with `libm`.

- **Source:** `libm` 0.2.16 (`~/.cargo/registry/src/*/libm-0.2.16/src/math/`), itself a port of musl, which takes many functions from FreeBSD's msun (Sun Microsystems). Each file names its origin; the Sun notice is kept where the original carries it.
- **Licence:** MIT for the `libm` crate and musl (`LICENSE-libm.txt`); Sun's msun notice permits use with the notice preserved.
- **Names** follow C: `sinf` (f32), `sin` (f64).
- **Not ported:** floating-point exception flags (`force_eval!`, `FpResult` status). Rust's `libm` computes them; nothing in Volery reads them.

| File | Functions | Exactness |
|---|---|---|
| `libm.v` | Bit views (`f32_to_bits`, …), `U128`, `mul_wide`, `mul_hi`, constants | — |
| `exact.v` | `fabs`, `copysign`, `floor`, `ceil`, `trunc`, `round`, `rint`, `fmod`, `scalbn` (f32 and f64) | Exact: bit-identical to any correct C library (tested against the platform's) |
| `sqrt.v` | `sqrtf`, `sqrt` | Correctly rounded: bit-identical to the platform's |
| `fmaf.v` | `fmaf` | Correctly rounded: bit-identical to the platform's |

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test math/libm
```

`reference_test.v` compares each function with the platform C library over special values and 200,000 deterministic random inputs. C appears only in that test, as the reference.
