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

### `Vec2`, `DVec2`, `IVec2`, `UVec2`, `BVec2` (T2a)

glam 0.33.12 `src/f32/vec2.rs`, `src/f64/dvec2.rs`, `src/i32/ivec2.rs`, `src/u32/uvec2.rs`, `src/bool/bvec2.rs`; tests from `tests/vec2.rs` (`vec2_test.v`, 53 test functions over all four element types).

- **API coverage:** every public glam method of the four types exists, checked by script against glam's sources. glam's associated functions are module-level: `vec2(…)`, `vec2_splat`, `vec2_from_array`, `vec2_from_slice`, `vec2_select`, `vec2_from_angle` (and `dvec2_…`, `ivec2_…`, `uvec2_…`); constants likewise (`vec2_x`, `ivec2_max`, …). `vec2_sum` / `vec2_product` replace the `Sum` / `Product` traits and work for every alias.
- **Excluded:** `as_i8vec2`, `as_u8vec2`, `as_i16vec2`, `as_u16vec2`, `as_i64vec2`, `as_u64vec2`, `as_isizevec2`, `as_usizevec2`: Bevy does not enable those integer widths. Also the `USES_*` backend constants: Volery always behaves like glam's `scalar-math` build.
- **Type restrictions are compile errors:** float-only methods (`length`, `normalize`, `sin`, …) on `IVec2`/`UVec2`, integer-only ones (`wrapping_add`, `bitand`, …) on `Vec2`/`DVec2`, and the signed-only ones (`neg`, `perp`, …) on `UVec2` fail to compile with a message naming the method (`testdata/`, built by `test_type_restrictions_are_compile_errors`).
- **Operators that V cannot overload become methods:** scalar operands (`add_scalar`, `sub_scalar`, `mul_scalar`, `div_scalar`, `rem_scalar`; glam's `s - v` is `vec2_splat(s) - v`), unary minus (`neg`), indexing (`get` / `set`), bitwise operators (`not`, `bitand`, `bitor`, `bitxor`, `*_scalar` forms) and shifts (`shl_scalar`, `shr_scalar`, `shl_ivec2`, `shr_ivec2`, `shl_uvec2`, `shr_uvec2`; Rust's `Shl<IVec2>` and `Shl<UVec2>`). Shift amounts are masked to the type width, as Rust does in release builds.
- **Conversions:** `as_vec2`, `as_dvec2`, `as_ivec2`, `as_uvec2` follow Rust's `as` (float to integer truncates and saturates; NaN becomes 0). glam's `TryFrom` between `IVec2` and `UVec2` is `try_into_ivec2` / `try_into_uvec2` returning `!`; `From<BVec2>` is `BVec2.as_vec2()` and friends.
- **Integer division:** division by zero panics, as in Rust; `i32::MIN / -1` wraps in V where Rust panics (`wrapping_div` matches Rust's wrapping form exactly).
- **Formatting:** `str()` follows glam's `Display` (`[1, 2]`, `[1.5, -0.25]`; `str_prec(n)` for `{:.n}`). Very large floats keep V's exponent notation where Rust prints every digit. Each alias defines `str()` because V otherwise generates `math.Vec2([1, 2])` for aliases. glam's `Debug` form and `Hash` are not provided.
- **Tests not ported:** Rust's reference operator forms (`&a + b`, identical in V), `should_panic!` / `should_glam_assert!` cases (V tests cannot catch a panic; the panics and `-d volery_math_assert` checks exist), `Hash`, `Debug`, and the disabled integer widths.
- **V bug worked around in the tests:** an array literal built from a local closure returning a generic struct loses its element type inside a generic function; pinned in `spikes/v_capabilities/compile_test.v`.

### `Vec3`, `DVec3`, `IVec3`, `UVec3`, `BVec3` (T2b)

glam 0.33.12 `src/f32/vec3.rs`, `src/f64/dvec3.rs`, `src/i32/ivec3.rs`, `src/u32/uvec3.rs`, `src/bool/bvec3.rs`; tests from `tests/vec3.rs` (`vec3_test.v`, 59 test functions over all four element types). Everything listed for `Vec2` above applies in the same way (module-level constructors and constants, operators as methods, `as_*` conversions, `try_into_ivec3` / `try_into_uvec3`, `shl_ivec3` and friends, formatting, compile-time type restrictions).

- **API coverage:** every public glam method of the four types exists, checked by script against glam's sources. The vec3-only ones: `cross` (all four types; wraps for integers), `truncate`, `extend`, `with_z`, `to_homogeneous`, `vec3_from_homogeneous`, `angle_between`, `angle_to(rhs, axis)`, `rotate_x` / `rotate_y` / `rotate_z`, `rotate_axis`, `rotate_towards`, `any_orthogonal_vector`, `any_orthonormal_vector`, `any_orthonormal_pair`, `slerp`.
- **Swizzles:** the ones Bevy uses that are valid on three components (spec §3.2): `xy`, `xz`, `yx`, `yz`, `zy`, `xyz`, `xzy`, `yzx`, `zxy`.
- **Quaternion maths before `QuatT`:** `rotate_axis`, `rotate_towards` and `slerp` are `Quat::from_axis_angle(axis, angle) * v` in glam. Until T3c they use a private helper with the same operations in the same order as glam's scalar `Quat::mul_vec3`.
- **4-component results:** `extend` and `to_homogeneous` return `Vec4T[T]` (`DVec4`, `IVec4`, `UVec4`), and `vec3_from_homogeneous` takes one. For f32 that is `Vec4T[f32]` until T4a's SIMD-layout `Vec4` (see T2c below).
- **Excluded:** `as_vec3a` and `to_vec3a` arrive with `Vec3A` in T4a; the `as_i8vec3`, …, `as_usizevec3` conversions for the integer widths Bevy does not enable; the `USES_*` constants.
- **Tests not ported:** as for `Vec2`, plus the `Quat` comparisons in `test_rotate_axis` (T3c) and everything `Vec3A` / `BVec3A` (T4a). Added beyond glam: `any_orthonormal_pair` is right-handed, `rotate_axis` agrees with `rotate_x/y/z`, the swizzles.
- **Test helpers are per file:** V compiles each `_test.v` on its own, so `vec3_test.v` repeats `vec2_test.v`'s helpers (`nan_of`, `approx1`, …).

### `DVec4`, `IVec4`, `UVec4`, `BVec4`, and `Vec4T[f32]` (T2c)

glam 0.33.12 `src/f64/dvec4.rs`, `src/i32/ivec4.rs`, `src/u32/uvec4.rs`, `src/bool/bvec4.rs`, and the scalar-math f32 `Vec4` (`src/f32/scalar/vec4.rs`) for `Vec4T[f32]`; tests from `tests/vec4.rs` (`vec4_test.v`, 52 test functions over f64, i32, u32 and `Vec4T[f32]`). Everything listed for `Vec2` above applies in the same way.

- **API coverage:** every public glam method of the three types and of the scalar f32 `Vec4` exists, checked by script against glam's sources. The vec4-only ones: `truncate` (to `Vec3T`), `project` (perspective divide, `vec3_from_homogeneous`), `with_w`.
- **Swizzles:** the ones Bevy uses (spec §3.2): `xy`, `xz`, `xw`, `yx`, `yz`, `zy`, `zw`, `xyz`, `xzy`, `yzx`, `zxy`.
- **The f32 `Vec4`:** glam's f32 `Vec4` is one of the eight 16-byte SIMD-layout types, so `Vec4T[f32]` has no alias yet. T4a adds `Vec4`, `vec4(…)`, the `vec4_*` constants, `as_vec4` (on every vector and on `BVec4`) and `BVec4A`, and re-runs glam's f32 tests against it. Until then the f32 methods run on `Vec4T[f32]{…}` and its comparisons return `BVec4`.
- **Excluded:** the `as_i8vec4`, …, `as_usizevec4` conversions for the integer widths Bevy does not enable; the `USES_*` constants.
