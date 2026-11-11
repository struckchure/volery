# volery.math.libm

A pure-V port of musl's libm (roadmap Principle 7: no C maths in Volery), through Rust's `libm` crate 0.2.16, the crate Bevy's `libm` feature uses. Results are identical on every platform and match Bevy built with `libm`.

- **Source:** `libm` 0.2.16 (`~/.cargo/registry/src/*/libm-0.2.16/src/math/`), itself a port of musl, which takes many functions from FreeBSD's msun (Sun Microsystems). Each file names its origin; the Sun notice is kept where the original carries it.
- **Licence:** MIT for the `libm` crate and musl (`LICENSE-libm.txt`); Sun's msun notice permits use with the notice preserved.
- **Names** follow C: `sinf` (f32), `sin` (f64).
- **Not ported:** floating-point exception flags (`force_eval!`, `FpResult` status). Rust's `libm` computes them; nothing in Volery reads them.

| File | Functions | Accuracy |
|---|---|---|
| `libm.v` | Bit views (`f32_to_bits`, …), `U128`, `mul_wide`, `mul_hi`, constants | — |
| `words.v` | High and low 32-bit word access for f64 (musl's `GET_HIGH_WORD`, …) | — |
| `contract.v` | `#flag -ffp-contract=off` (see below) | — |
| `exact.v` | `fabs`, `copysign`, `floor`, `ceil`, `trunc`, `round`, `rint`, `fmod`, `scalbn` (f32 and f64) | Exact |
| `sqrt.v`, `fmaf.v`, `fma.v` | `sqrtf`, `sqrt`, `fmaf`, `fma` | Correctly rounded |
| `cbrt.v` | `cbrtf`, `cbrt` (CORE-MATH) | Correctly rounded (proved on 60,000+ inputs with exact arithmetic) |
| `trig_f32.v`, `trig_f64.v`, `rem_pio2.v` | `sinf`, `cosf`, `tanf`, `sincosf`, `sin`, `cos`, `tan`, `sincos`, argument reduction | Within 0.8 ulp of the true value |
| `atrig.v`, `hypot.v` | `asinf`, `acosf`, `atanf`, `atan2f`, `hypotf` and f64 versions | Within 1 ulp of the platform |
| `exp.v`, `exp2_table.v`, `log.v`, `pow.v` | `expf`, `exp2f`, `expm1f`, `logf`, `log2f`, `log10f`, `log1pf`, `powf` and f64 versions | Within 1 ulp of the platform |
| `hyperbolic.v` | `sinhf`, `coshf`, `tanhf`, `asinhf`, `acoshf`, `atanhf` and f64 versions | Within 2 ulp (musl's own documented bound for some) |

**Error measurement.** Each family's test compares with the platform's C library over special values and 200,000+ deterministic inputs, on macOS (Apple libm) and Linux (glibc). Where the two disagree by more than 1 ulp, the disputed inputs were checked against an 80- to 900-digit reference, and in every case Volery's result is the better-rounded or within musl's documented bound. Platform errors found that way:
- Apple's `tan` is off by up to 2.6 ulp (ours is within 0.70); Apple's `sinf` and `cosf` are off by up to 0.84 (ours correctly rounded where they differ).
- glibc's `cbrt` is off by up to 2.55 ulp (ours correctly rounded); glibc's `log10f` and `coshf` by up to 1.6.
- musl's `sinh`, `tanh`, `atanh` families are up to 2.1 ulp off (inherited; this is what Rust's `libm` and Bevy with `libm` compute).

**No fused multiply-add contraction.** Rust never fuses `a * b + c`; clang (`-ffp-contract=on`) and gcc (`=fast`) do by default, which changed 0.4 to 0.9% of f64 results in `-prod` builds. `contract.v` sets `#flag -ffp-contract=off` for the whole program (not under MSVC, which does not contract by default), so tcc, clang `-prod` and gcc give the same bits; `explog_test.v` pins a checksum of results to catch any regression. Explicit fused operations use `fma`/`fmaf`.

**Kept from musl on purpose:** `acosh(x)` for some x ≤ −2 returns a finite value where C returns NaN (musl branches on |x|); Rust's `libm` does the same.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test math/libm
```

`reference_test.v` compares each function with the platform C library over special values and 200,000 deterministic random inputs. C appears only in that test, as the reference.
