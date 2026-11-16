# volery.pkg.math.libm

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
| `asm.v`, `asm_arm64.v`, `asm_amd64.v` | `sqrtf`, `sqrt`, `fmaf`, `fma`: the hardware instruction where enabled (below), else the pure-V functions | Correctly rounded |
| `sqrt.v`, `fmaf.v`, `fma.v` | `soft_sqrtf`, `soft_sqrt`, `soft_fmaf`, `soft_fma` (pure V) | Correctly rounded |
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

**Hardware square root and fused multiply-add (T5a).** IEEE 754 requires `sqrt` and `fma` to be correctly rounded, so the instruction and the pure-V code give the same result, and the `libm` crate itself uses the instructions on these targets (`src/math/arch/aarch64.rs`, `x86.rs`):

| Function | arm64 | amd64 | Pure V (`soft_*`) |
|---|---|---|---|
| `sqrtf`, `sqrt` | `fsqrt` | `sqrtss`, `sqrtsd` (SSE2, x86-64 baseline) | other targets, tcc, msvc, `-d volery_scalar_math` |
| `fmaf`, `fma` | `fmadd` | not used | amd64, other targets, tcc, msvc, `-d volery_scalar_math` |

- **Same bits:** `asm_test.v` compares each instruction with its `soft_*` function over special values, a stride through every f32 bit pattern, exact squares and their neighbours, random bit patterns and near-cancelling `fma` triples, about 8.5 million inputs: no difference in any non-NaN result on arm64 (macOS and the Linux container) or amd64 (an x86-64 macOS build under Rosetta 2, and the emulated amd64 Linux container, 2026-11-11). NaN signs and payloads differ: the instructions propagate an input NaN (and on x86 return the negative default NaN), the pure-V code returns the positive default NaN, as the `libm` crate's arch and generic paths do.
- **Same bits across architectures:** every function returns the same bits on arm64 and amd64 for every non-NaN result (`explog_test.v`'s checksum, NaNs canonicalised; per-function comparison of 20,000 inputs each, 2026-11-11). A NaN result's sign is the hardware's: x86-64's default NaN is negative, arm64's positive.
- **amd64 `fma`:** FMA3 is not part of the x86-64 baseline (Haswell and later), and Volery does not detect CPU features at run time yet; the `libm` crate does (`arch/x86/detect.rs`). Both are correctly rounded, so only speed differs.
- **tcc** cannot assemble these instructions, so tcc builds use the pure-V functions. `asm_test.v` builds with cc (`// vtest vflags: -cc cc`).
- **Speed:** the benchmark in `math/README.md` (T5a); every path is faster than its fallback.

**Kept from musl on purpose:** `acosh(x)` for some x ≤ −2 returns a finite value where C returns NaN (musl branches on |x|); Rust's `libm` does the same.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test math/libm
```

`reference_test.v` compares each function with the platform C library over special values and 200,000 deterministic random inputs. C appears only in that test, as the reference.
