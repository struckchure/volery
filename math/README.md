# volery.math

glam 0.33's types as Bevy 0.20 configures them (f32, f64, i32, u32, bool; D20), plus `bevy_math`'s own types (`Dir*`, `Rot2`, `Isometry*`, `Rect`, `FloatOrd`, …). Spec: [Phase 1](../docs/phases/phase-01-foundation-libraries.md) §3.2–3.3.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test math
v run tools/bench.vsh math-spike           # T1: generic vs concrete run time
v run math/bench/compile_cost.vsh          # T1: generic vs concrete build time
```

| Path | What |
|---|---|
| `math.v` | Module doc |
| `ops/` | `volery.math.ops`: Bevy's `ops` (f32 transcendentals routed through one place) |
| `libm/` | `volery.math.libm`: pure-V port of musl's libm |
| `scalar.v` | Per-type scalar helpers (`s_sqrt[T]`, checked and saturating integer arithmetic, Rust's `as`, …) that the generic families call |
| `testing.v` | Approximate comparison with glam's tolerances, for the ported tests |
| `bench/` | Benchmarks |

## Conventions

- **Scalar families are V generics with glam's names as aliases** (decided in T1, below):

  ```v
  pub struct Vec3T[T] { pub mut: x T  y T  z T }
  pub type Vec3 = Vec3T[f32]
  pub type DVec3 = Vec3T[f64]
  pub type IVec3 = Vec3T[i32]
  pub type UVec3 = Vec3T[u32]
  ```

  Methods that glam defines only for floats (or only for integers) contain `$compile_error` in the other branch, so `IVec3{…}.length()` does not compile. The eight SIMD types (`Vec3A`, `Vec4`, `Quat`, `Mat2`, `Mat3A`, `Mat4`, `Affine2`, `Affine3A`) are separate concrete structs.
- **Constructors and constants are module-level**, as glam's free functions are: `math.vec3(1, 2, 3)`, `math.dvec3(…)`, `math.vec3_y`, `math.mat4_identity`. V cannot call a static method through a generic alias (`DVec3.new(…)` does not compile; checked 2026-11-11).
- **Operators** `+ - * / %` work between two values of the same type, component-wise, as in glam (`Mat4 * Mat4` is the matrix product). No operator returns another type.
- **Scalar operations are methods:** `mul_scalar`, `div_scalar`, `add_scalar`, `sub_scalar`, `rem_scalar` (glam: `v * 2.0`, `2.0 * v`, …). Negation is `neg()`; indexing is `get(i)` / `set(i, s)`; component-wise comparisons keep glam's names (`cmplt`, …) and return a `BVec`.
- **Pure V, no C (roadmap Principle 7).** Transcendentals come from `volery.math.libm`, a pure-V port of musl's libm (T1b; accuracy in `libm/README.md`), and f32 maths goes through `volery.math.ops` as Bevy's does through `bevy_math::ops`; `rem_euclid` and `fract` follow Rust's definitions. `no_c_test.v` fails if any engine file in `math/` calls C.
- **Integer arithmetic wraps** in every build, as glam does in Rust release builds; glam's `wrapping_*`, `saturating_*` and `checked_*` methods give explicit control.
- **Tests** port glam's (`tests/*.rs`) and Bevy's cases with the same names and values and cite their source.

## T1: generic families versus hand-written types

Apple M4, 16 GB, V 0.5.2 `fe88363`, 2026-11-11. `math/bench/generic_spike.v` defines `Vec3T[T]` with the alias `Vec3T[f32]` and a hand-written f32 `CVec3` with identical method bodies (`@[inline]` on both), and runs the same kernels over 1M elements under `-prod`. A rebuild without `@[inline]` gives the same machine code shape (no calls to the methods; clang inlines them across V's single C file under `-flto`) and the same timings within noise, so Volery leaves `@[inline]` off unless a benchmark shows a win (spec §3.11).

**Run time: identical by construction.** The C that V generates for the two is the same for every kernel (`add`, `dot`, `length`, `normalize`, `cross`) and every method, apart from one extra pair of braces around a `$if` branch and one explicit `(float)` cast on an integer literal that C converts anyway. Timings agree within noise: over three runs each operation's ratio ranged from 0.68 to 1.21, in both directions, which is the variance of this machine at these sizes rather than a difference between the two.

**Build time: about 1.3 ms more per instantiated method.** `math/bench/compile_cost.vsh` generates a program that calls N methods on four aliases of one generic, and the same program as four concrete structs (debug build, median of 3, source changed before each build so V's cache cannot serve it):

| Methods per type | Generic + 4 aliases | 4 concrete structs | Extra per instantiated method |
|---|---|---|---|
| 50 (200 instantiations) | 685 ms | 399 ms | 1.4 ms |
| 150 (600 instantiations) | 1446 ms | 677 ms | 1.3 ms |

The cost is linear and paid only for methods a program uses. A test file that covers a whole glam type (about 110 methods) on four aliases pays roughly 0.6 s; an engine program using a few hundred math methods pays well under a second.

**Decision (T1):** every scalar family (`Vec2T`, `Vec3T`, `Vec4T`, `Mat2T`, `Mat3T`, `Mat4T`, `QuatT`, `Affine2T`, `Affine3T`) is one V generic with glam's names as aliases. The run-time rule (within 5%) is met exactly; the build cost is proportionate (writing each family four times by hand would cost far more and drift).

## Parity notes and divergences

Filled in as each type lands (T2a onwards).
