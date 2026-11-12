# volery.pkg.math

glam 0.33's types as Bevy 0.20 configures them (f32, f64, i32, u32, bool; D20), plus `bevy_math`'s own types (`Dir*`, `Rot2`, `Isometry*`, `Rect`, `FloatOrd`, …). Spec: [Phase 1](../../docs/phases/phase-01-foundation-libraries.md) §3.2–3.3.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test math
V_MACOS_V3_NO_FALLBACK=1 v -W -d volery_scalar_math test math   # without assembly
v run tools/linux.vsh --amd64 -- v -W test math                 # amd64, emulated
v run tools/bench.vsh math-spike           # T1: generic vs concrete run time
v run tools/bench.vsh math-asm             # T5a: hardware sqrt/fma vs pure V
v run tools/bench.vsh math                 # T5b: spec §6 set, SIMD-layout vs generic
v run math/bench/compile_cost.vsh          # T1: generic vs concrete build time
```

| Path | What |
|---|---|
| `math.v` | Module doc |
| `ops/` | `volery.pkg.math.ops`: Bevy's `ops` (f32 transcendentals routed through one place) |
| `libm/` | `volery.pkg.math.libm`: pure-V port of musl's libm, with hardware `sqrt` and `fma` where measured faster (T5a) |
| `camera/` | `volery.pkg.math.camera`: glam's `camera` / `dcamera` modules (view and projection matrices), generic over f32 and f64 |
| `scalar.v` | Per-type scalar helpers (`s_sqrt[T]`, checked and saturating integer arithmetic, Rust's `as`, …) that the generic families call |
| `testing.v` | Approximate comparison with glam's tolerances, for the ported tests |
| `direction.v`, `rotation2d.v`, `float_ord.v`, `common.v` | Bevy's `Dir*`, `Rot2`, `FloatOrd`, glam's `FloatExt` and Bevy's `StableInterpolate` (T6a), `smooth_nudge` (T6b) |
| `isometry.v`, `rect.v`, `compass.v`, `aspect_ratio.v`, `affine3_ext.v` | Bevy's `Isometry2d/3d`, `Rect`/`IRect`/`URect`, `CompassQuadrant/Octant`, `AspectRatio`, `Affine3Ext` GPU packing and `reflection_matrix` (T6b) |
| `proj/`, `dproj/` | `volery.pkg.math.proj` / `volery.pkg.math.dproj`: Bevy's `proj` / `dproj`, the right-handed DirectX-convention projections, f32 and f64 (T6b) |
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
- **Pure V, no C (roadmap Principle 7).** Transcendentals come from `volery.pkg.math.libm`, a pure-V port of musl's libm (T1b; accuracy in `libm/README.md`), and f32 maths goes through `volery.pkg.math.ops` as Bevy's does through `bevy_math::ops`; `rem_euclid` and `fract` follow Rust's definitions. `no_c_test.v` fails if any engine file in `math/` calls C.
- **Matrices, quaternions and affines (T3)** are generics too, over f32 and f64 only:
  - **Layout:** matrices are column-major, with glam's column fields `x_axis`, `y_axis`, `z_axis`, `w_axis` as `Vec2T` / `Vec3T` / `Vec4T`. `QuatT` has `x y z w`. Affines have `matrix2` / `matrix3` and `translation`.
  - **Aliases:** `DMat2`, `Mat3`, `DMat3`, `DMat4`, `DQuat`, `DAffine2`, `Affine3`, `DAffine3`. glam's f32 `Mat2`, `Mat4`, `Quat`, `Affine2`, `Mat3A` and `Affine3A` are SIMD-layout types (T4b, T4c) built on the f32 instance of the generic (`Mat4T[f32]`, …), which carries the full API.
  - **Constructors:** each one has a public generic form named after the family (`mat3t_from_cols[T](…)`, `quatt_from_axis_angle[T](…)`), and per-alias wrappers named after glam's types (`mat3_from_cols`, `dmat3_from_cols`, `dquat_from_axis_angle`). Constants are per alias (`mat3_identity`, `dmat4_zero`, `dquat_identity`).
  - **Operators:** `*` is the matrix product, the quaternion product and affine composition, as in glam. `+` and `-` are component-wise where glam defines them. Everything else is a method with glam's name (`mul_vec3`, `mul_scalar`, `div_scalar`, `neg`, `transform_point3`, …).
  - **Euler angles:** `EulerRot` is a V enum with glam's orders in snake case (`.xyz`, `.zyx_ex`, …).
- **The eight SIMD-layout types (T4)** are concrete `@[aligned: 16]` f32 structs with glam's layout (`Vec3A` and `BVec3A` keep glam's 4 bytes of padding; in `Vec3A` it is a private field, `pad`, so clang vectorises loops over it, T5b). Their methods forward to the f32 instance of the generic through by-value conversions (`Vec3A` → `Vec3T[f32]` → `Vec3A`), so each formula has one source and the two cannot drift; only methods whose types differ (masks, `extend`, `truncate`, constructors) are written directly. The forwarding methods are generated from the generic file's signatures, filtered to glam's API for the type, and committed as ordinary V. Masks from their comparisons are `BVec3A` / `BVec4A`: one u32 per lane (all ones or zero), 16-byte aligned, as glam defines them without SIMD.
  - **Bridging:** the generics' own methods keep returning generic types (`vec3(…).extend(w)` is a `Vec4T[f32]`), because V binds a method on an alias only where the static type is the alias: `v.normalize()` on a `Vec3` already has the type `Vec3T[f32]`, so alias methods returning `Vec4` would apply to the first call in a chain and not the next. Convert explicitly: `as_vec4()` (any 4-vector to `Vec4`), `to_vec4t()` (`Vec4` to `Vec4T[f32]`), `to_vec3a()` / `as_vec3a()`, `to_vec3()`. Functions that take the SIMD types use glam's names (`vec3_from_homogeneous(Vec4)`); their generic forms carry a `t` (`vec3t_from_homogeneous[T](Vec4T[T])`, `vec4t_select`, `vec4t_sum`).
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
- **Quaternion maths:** `rotate_axis`, `rotate_towards` and `slerp` are `Quat::from_axis_angle(axis, angle) * v` in glam, and `quatt_from_axis_angle(axis, angle).mul_vec3(v)` here (T3c; until then a private helper did the same operations).
- **4-component results:** `extend` and `to_homogeneous` return `Vec4T[T]` (`DVec4`, `IVec4`, `UVec4`; `Vec4T[f32]` for `Vec3`, where glam returns its SIMD-layout `Vec4`: add `.as_vec4()`, see the T4 convention). `vec3t_from_homogeneous[T]` takes a `Vec4T[T]`; `vec3_from_homogeneous` takes a `Vec4` and `dvec3_from_homogeneous` a `DVec4` (T4a).
- **`Vec3A` conversions (T4a):** `to_vec3a` on `Vec3` (f32 only, as glam's), `as_vec3a` on every element type, `BVec3.as_vec3a`.
- **Excluded:** the `as_i8vec3`, …, `as_usizevec3` conversions for the integer widths Bevy does not enable; the `USES_*` constants.
- **Tests not ported:** as for `Vec2`, plus everything `Vec3A` / `BVec3A` (T4a). The `Quat` comparisons in `test_rotate_axis` were added in T3c. Added beyond glam: `any_orthonormal_pair` is right-handed, `rotate_axis` agrees with `rotate_x/y/z`, the swizzles.
- **Test helpers are per file:** V compiles each `_test.v` on its own, so `vec3_test.v` repeats `vec2_test.v`'s helpers (`nan_of`, `approx1`, …).

### `DVec4`, `IVec4`, `UVec4`, `BVec4`, and `Vec4T[f32]` (T2c)

glam 0.33.12 `src/f64/dvec4.rs`, `src/i32/ivec4.rs`, `src/u32/uvec4.rs`, `src/bool/bvec4.rs`, and the scalar-math f32 `Vec4` (`src/f32/scalar/vec4.rs`) for `Vec4T[f32]`; tests from `tests/vec4.rs` (`vec4_test.v`, 52 test functions over f64, i32, u32 and `Vec4T[f32]`). Everything listed for `Vec2` above applies in the same way.

- **API coverage:** every public glam method of the three types and of the scalar f32 `Vec4` exists, checked by script against glam's sources. The vec4-only ones: `truncate` (to `Vec3T`), `project` (perspective divide, `vec3t_from_homogeneous`), `with_w`. The generic module functions are `vec4t_select`, `vec4t_sum`, `vec4t_product` and `vec4t_from_slice` (renamed in T4a, where `vec4_select` and friends became the f32 `Vec4`'s, as in glam).
- **Swizzles:** the ones Bevy uses (spec §3.2): `xy`, `xz`, `xw`, `yx`, `yz`, `zy`, `zw`, `xyz`, `xzy`, `yzx`, `zxy`.
- **The f32 `Vec4`:** glam's f32 `Vec4` is one of the eight 16-byte SIMD-layout types, so `Vec4T[f32]` has no alias. T4a added `Vec4`, `vec4(…)`, the `vec4_*` constants, `as_vec4` (on every 4-vector and on `BVec4`) and `BVec4A`, and runs glam's f32 tests against it (`vec4_f32_test.v`). `Vec4T[f32]` keeps its own tests here; its comparisons return `BVec4`.
- **Excluded:** the `as_i8vec4`, …, `as_usizevec4` conversions for the integer widths Bevy does not enable; the `USES_*` constants.

### `DMat2`, `Mat3`, `DMat3`, and `Mat2T[f32]` (T3a)

glam 0.33.12 `src/f64/dmat2.rs`, the scalar-math f32 `Mat2` (`src/f32/scalar/mat2.rs`) for `Mat2T[f32]`, `src/f32/mat3.rs`, `src/f64/dmat3.rs`; tests from `tests/mat2.rs` (`mat2_test.v`, 29 test functions over f32 and f64) and `tests/mat3.rs` (`mat3_test.v`, 31 test functions over `Mat3` and `DMat3`). The f32 and f64 sources differ only in `Mat3A` / `Vec3A` interop, so one generic body per method matches both.

- **API coverage:** every public glam method of the four types exists, checked by script against glam's sources, except the deferrals below. Constructors follow the T3 convention: `mat2t_from_angle[T](…)` / `dmat2_from_angle(…)`, `mat3t_from_axis_angle[T](…)` / `mat3_from_axis_angle(…)` / `dmat3_from_axis_angle(…)`, plus glam's `dmat2(…)`, `mat3(…)`, `dmat3(…)` free functions. Constants: `dmat2_zero`, `dmat2_identity`, `dmat2_nan`, `mat3_*` and `dmat3_*` likewise.
- **Operator traits:** `+`, `-` (element-wise) and `*` (matrix product) are operators, so `+=`, `-=` and `*=` work too. The rest are methods: `m * v` is `mul_vec2` / `mul_vec3`, `m * s` and `s * m` are `mul_scalar`, `m / s` is `div_scalar`, glam's `s / m` is `rdiv_scalar(s)`, unary `-` is `neg`. `Sum` and `Product` are `mat2t_sum` / `mat2t_product` and `mat3t_sum` / `mat3t_product`.
- **`col_mut`** returns a reference to the column (`&Vec3T[T]`); writing through it needs `unsafe { *p = v }` in V.
- **Default:** glam's `Default` is the identity; a V zero value (`Mat3{}`) is the zero matrix. Use `mat3_identity`.
- **`look_to_*` / `look_at_*`** on `Mat3` are included although glam 0.33 deprecates them in favour of its `camera` module (`volery.pkg.math.camera`, T3b).
- **`Mat4T` conversions (T3b):** `mat3t_from_mat4` / `dmat3_from_mat4` and `mat3t_from_mat4_minor` / `dmat3_from_mat4_minor`, with glam's `test_from_mat4` and `test_from_mat4_minor` (33 test functions in `mat3_test.v` now). `mat3_from_mat4` and `mat3_from_mat4_minor`, which take the SIMD-layout f32 `Mat4`, are in `mat4_f32.v` (T4b).
- **Quaternion and Euler conversions (T3c):** `mat3t_from_quat` / `dmat3_from_quat`, `mat3t_from_euler` / `mat3_from_euler` / `dmat3_from_euler` and `to_euler`, with glam's `from_quat` half of `test_from_rotation` and `test_from_ypr` (34 test functions in `mat3_test.v` now). `mat3_from_quat`, which takes the SIMD-layout f32 `Quat`, is in `quat_f32.v` (T4b).
- **SIMD-layout interop (T4b):** the f32 `Mat2` (`mat2(…)`, the `mat2_*` constructors and constants, `as_mat2`, `mat3_from_mat2`), `mat2_from_mat3a` / `mat2_from_mat3a_minor`, `Mat3.mul_vec3a` (`Mat3 * Vec3A`), `Mat3A.to_mat3` / `Mat3.to_mat3a` (glam's `From` both ways), and glam's `mod mat2` / `mod mat3a` tests, are in `mat2_f32.v`, `mat3a.v` and their test files (T4b section below).
- **Not provided:** `AsRef` / `AsMut` to a flat array (use `to_cols_array` / `from_cols_array`), `Debug`, `Hash`.
- **Tests not ported:** Rust's reference operator forms, `should_panic!` / `should_glam_assert!` cases, `impl_as_ref_tests`, `Debug` output, and `impl_as_ref_tests`; the f32 `Mat2`'s `test_align` runs against the SIMD-layout `Mat2` in `mat2_f32_test.v` (`sizeof(Mat2T[f32]) == 16` is checked here). Added beyond glam: `look_to_*` / `look_at_*` are orthonormal and map the view direction to -z or +z, and the per-alias wrappers forward to the generic constructors.

### `DMat4`, `Mat4T[f32]` and `volery.pkg.math.camera` (T3b)

glam 0.33.12 `src/f64/dmat4.rs` and the scalar-math f32 `Mat4` (`src/f32/scalar/mat4.rs`) for `Mat4T[f32]`, which have the same operation order apart from `Mat3A` / `Vec3A` interop, so one generic body per method matches both; `src/camera/` and `src/dcamera/` (generated from one template) for `volery.pkg.math.camera`. Tests from `tests/mat4.rs` (`mat4_test.v`, 31 test functions over `Mat4T[f32]` and `DMat4`) and `tests/camera.rs` (`camera/camera_test.v`, 39 test functions over f32 and f64).

- **API coverage:** every public glam method of `DMat4` and the scalar f32 `Mat4` exists, checked by script against glam's sources, except the deferrals below. Generic constructors are `mat4t_*[T]` (`mat4t_from_axis_angle[f32](…)`); `DMat4` has glam's `dmat4(…)`, the `dmat4_*` wrappers and the constants `dmat4_zero`, `dmat4_identity`, `dmat4_nan`. glam's f32 `Mat4` wrappers (`mat4(…)`, `mat4_from_*`, `mat4_identity`) are in `mat4_f32.v`, with the SIMD-layout `Mat4` (T4b).
- **Operator traits:** as for `Mat3`: `+`, `-`, `*` (matrix product) are operators; `m * v` is `mul_vec4`, `m * s` / `s * m` is `mul_scalar`, `m / s` is `div_scalar`, `s / m` is `rdiv_scalar(s)`, unary `-` is `neg`, `Sum` / `Product` are `mat4t_sum` / `mat4t_product`.
- **Deprecated constructors are kept:** glam 0.33.1 deprecates `Mat4::look_to_*`, `look_at_*`, `perspective_*`, `orthographic_*` and `frustum_*` in favour of its `camera` module, but still ships them, so they exist (`mat4t_perspective_rh[T]`, `dmat4_perspective_rh`, …) with glam's arithmetic. The camera tests check each against its replacement.
- **`volery.pkg.math.camera`** is glam's `camera` (f32) and `dcamera` (f64) as one set of generic functions; the element type comes from the arguments (f32 arguments give `Mat4T[f32]`, f64 ones `DMat4`). glam's module path becomes the name: `camera::rh::view::look_at_mat4` is `camera.rh_look_at_mat4`, `camera::lh::proj::vulkan::perspective_infinite` is `camera.lh_vulkan_perspective_infinite`. glam's const-generic `camera_impl` primitives are private functions taking `rh`, `zo` and `yflip` flags, with the same arithmetic. Bevy re-exports `camera::rh::proj::directx` as `bevy_math::proj` (T6b).
- **Quaternion and Euler conversions (T3c):** `mat4t_from_quat`, `mat4t_from_rotation_translation`, `mat4t_from_scale_rotation_translation`, `to_scale_rotation_translation`, `mat4t_from_euler`, `to_euler` (and their `dmat4_*` wrappers), and the camera's `rh_look_at_quat` / `rh_look_to_quat` / `lh_look_at_quat` / `lh_look_to_quat`, with the deferred tests: the `from_quat` half of `test_from_rotation`, the `from_scale_rotation_translation` half of `test_mat4_transform3d`, `test_from_ypr`, `test_mat4_decompose`, `test_mat4_decompose_reflections`, `test_mat4_decompose_small_determinant` (35 test functions in `mat4_test.v` now) and camera `test_look_at_quat`, `test_look_to_quat`, `deprecated::test_quat_look_at` (42 in `camera_test.v`).
- **Affine conversions (T3d):** `mat4t_from_affine3` / `dmat4_from_affine3` (glam's `From<DAffine3>`), `mul_affine3` (glam's `Mat4 * DAffine3`), and the camera's `rh_look_at_affine3` / `rh_look_to_affine3` / `lh_look_at_affine3` / `lh_look_to_affine3` (in `affine3.v` and `camera.v`), with camera `test_look_at_affine3`, `test_look_to_affine3` and `deprecated::test_affine3_look_at` (45 test functions in `camera_test.v` now).
- **SIMD-layout interop (T4b):** the f32 `Mat4` (`mat4(…)`, wrappers, constants, `as_mat4`), `mat4_from_mat3a`, `project_point3a`, `transform_point3a`, `transform_vector3a`, `mat4_from_affine3`, the camera's `*_look_at_mat3a` / `*_look_to_mat3a`, with `test_from_mat3a`, `test_transform_vec3a`, the `as_mat4` half of `test_as` and camera `mod mat3a` (T4b section below).
- **`Affine3A` interop (T4c):** `Mat4 * Affine3A` (`mul_affine3a`), `From<Affine3A> for Mat4` (`mat4_from_affine3a`), the camera's `rh_` / `lh_look_at_affine3a` and `look_to_affine3a`, with camera `mod affine3a` (T4c section below).
- **Tests:** glam's camera macro instantiates each test once per module (`view_rh::yup`, `pipeline_lh::zup`, `pipeline_rh::gltf`, …); here each glam test name is one V test that runs every module's configuration for f32 and f64. Not ported: Rust's reference operator forms, `should_panic!` / `should_glam_assert!` cases (including all of `test_deprecated_projection_glam_assert` and `test_mat4_decompose_singular`), `impl_as_ref_tests`, `Debug` output. `sizeof(Mat4T[f32]) == 64` and `sizeof(DMat4) == 128` are checked. Added beyond glam: the `DMat4` wrappers forward to the generic constructors, and the camera functions' element type follows their arguments.

### `DQuat`, `QuatT[f32]` and `EulerRot` (T3c)

glam 0.33.12 `src/f64/dquat.rs`, the scalar-math f32 `Quat` (`src/f32/scalar/quat.rs`) for `QuatT[f32]`, and `src/euler.rs`. The f32 and f64 quaternion sources differ only in `is_near_identity`'s threshold (1 - 1e-6 for f32, 1 - 1e-14 for f64; the generic body branches on T) and in `Vec3A` / `Mat3A` / `Affine3A` interop, so one generic body per method matches both. Tests from `tests/quat.rs` (`quat_test.v`, 35 test functions over `QuatT[f32]` and `DQuat`) and `tests/euler.rs` (`euler_test.v`, 5 test functions: all 24 orders over every angle triple in -180..=180 degrees by 15, for `QuatT[f32]`, `DQuat`, `Mat3`, `DMat3`, `Mat4T[f32]` and `DMat4`).

- **API coverage:** every public glam method of `DQuat` and the scalar f32 `Quat` exists, checked by script against glam's sources, except the deferrals below. Generic constructors are `quatt_*[T]` (`quatt_from_axis_angle[f32](…)`, plus `quatt_identity[T]()`); `DQuat` has glam's `dquat(…)`, the `dquat_*` wrappers and the constants `dquat_identity`, `dquat_nan`.
- **Operator traits:** `+`, `-` (element-wise) and `*` (the quaternion product, glam's `mul_quat`) are operators, so `+=`, `-=` and `*=` work too. `q * v` is `mul_vec3`, `q * s` is `mul_scalar`, `q / s` is `div_scalar`, unary `-` is `neg` (`q * -1`, as glam). `Sum` / `Product` are `quatt_sum` / `quatt_product`. `DVec4::from(q)` is `q.to_vec4()`.
- **Euler angles:** `EulerRot` has glam's 24 orders in snake case (`.yxz`, `.zyx_ex`, …). `.yxz` is declared first, so a V zero value is glam's `Default`; the others keep glam's order. Conversions follow `src/euler.rs` exactly (Shoemake's encoding, glam's sign conventions): `quatt_from_euler` / `mat3t_from_euler` / `mat4t_from_euler` and `to_euler` on all three, with `dquat_*`, `mat3_*`, `dmat3_*`, `dmat4_*` wrappers.
- **Deprecated constructors are kept:** `quatt_look_to_lh` / `_rh` and `quatt_look_at_lh` / `_rh` (glam 0.33.1 deprecates them for `camera.*_look_*_quat`), with glam's arithmetic.
- **Default:** glam's `Default` is the identity; a V zero value (`DQuat{}`) is the zero quaternion. Use `dquat_identity` or `quatt_identity[T]()`.
- **`from_affine3` (T3d):** `quatt_from_affine3` / `dquat_from_affine3`, in `affine3.v`; tested by `test_from_rotation` in `affine3_test.v`, as glam does.
- **SIMD-layout interop (T4b):** the f32 `Quat` (`quat(…)`, wrappers and constants, `as_quat`, `mat3_from_quat`, `mat4_from_quat` and friends), `quat_from_mat3a`, `mul_vec3a` (`Quat * Vec3A`), and `Mat3A`'s Euler conversions, with `test_mul_vec3a`, `test_from_mat3a`, the `as_quat` half of `test_as` and euler `mod mat3a` (T4b section below).
- **`Affine3A` interop (T4c):** `quat_from_affine3a`, with `test_from_affine3a` in `quat_f32_test.v` (T4c section below).
- **Tests not ported:** Rust's reference operator forms, `should_panic!` / `should_glam_assert!` cases (including euler's `test_to_euler_glam_assert`), `{:?}` Debug output, `as_ref`. `sizeof(QuatT[f32]) == 16` and `sizeof(DQuat) == 32` are checked. Added beyond glam: the `dquat_*` and Euler wrappers forward to the generic constructors, and `dquat_look_to_rh(-z, +y)` is the identity.

### `DAffine2`, `Affine3`, `DAffine3`, and `Affine2T[f32]` (T3d)

glam 0.33.12 `src/f64/daffine2.rs` and `src/f32/affine2.rs` for `Affine2T`, `src/f32/affine3.rs` and `src/f64/daffine3.rs` for `Affine3T`. Each f32 file has the same arithmetic as its f64 one (they differ only in `Mat3A` / `Affine3A` interop), so one generic body per method matches both. Tests from `tests/affine2.rs` (`affine2_test.v`, 21 test functions over `Affine2T[f32]` and `DAffine2`) and `tests/affine3.rs` (`affine3_test.v`, 22 test functions over `Affine3` and `DAffine3`, the f32 run using `QuatT[f32]` and `Mat4T[f32]` where glam uses the SIMD-layout `Quat` and `Mat4`).

- **API coverage:** every public glam method of `DAffine2`, the f32 `Affine2`, `Affine3` and `DAffine3` exists, checked by script against glam's sources, except the deferrals below. Generic constructors are `affine2t_*[T]` / `affine3t_*[T]` (plus `affine2t_identity[T]()` / `affine3t_identity[T]()`); `DAffine2` has the `daffine2_*` wrappers, `Affine3` the `affine3_*` ones that need no SIMD-layout type, `DAffine3` all `daffine3_*`; constants `daffine2_zero` / `_identity` / `_nan`, and likewise `affine3_*`, `daffine3_*`.
- **Operators and conversions:** `*` composes (`a * b` applies `b` first), so `*=` works. glam's mixed products are methods: `Affine2 * Mat3` is `a.mul_mat3(m)`, `Mat3 * Affine2` is `m.mul_affine2(a)`, `Affine3 * Mat4` is `a.mul_mat4(m)`, `Mat4 * Affine3` is `m.mul_affine3(a)`. `From<DAffine2> for DMat3` is `mat3t_from_affine2` / `dmat3_from_affine2`; `From<DAffine3> for DMat4` is `mat4t_from_affine3` / `dmat4_from_affine3`. `Product` is `affine2t_product` / `affine3t_product` (glam has no `Sum` for affines).
- **Columns:** glam's `Deref` to `Cols3` / `Cols4` (`a.x_axis` … `a.w_axis`) is read-only accessor methods here: `x_axis()`, `y_axis()`, `z_axis()` (and `w_axis()` on `Affine3T`); write through `matrix2` / `matrix3` and `translation`.
- **Deprecated constructors are kept:** `affine3t_look_to_lh` / `_rh` and `affine3t_look_at_lh` / `_rh` (glam 0.33.1 deprecates them for `camera.*_look_*_affine3`), with glam's arithmetic, which normalizes `dir` where the camera functions expect a unit one.
- **Default:** glam's `Default` is the identity; a V zero value (`DAffine3{}`) is the zero transform. Use `daffine3_identity` or `affine3t_identity[T]()`.
- **SIMD-layout interop (T4b):** the f32 wrappers that take or return the SIMD-layout `Quat` or `Mat4` (`affine3_from_quat`, `affine3_from_rotation_translation`, `affine3_from_scale_rotation_translation`, `affine3_from_mat4`, `mat4_from_affine3`, `quat_from_affine3`) are in `quat_f32.v` and `mat4_f32.v`. Methods of the generic `Affine3T` keep their generic types (`to_scale_rotation_translation` on an `Affine3` gives a `QuatT[f32]`, `mul_mat4` takes a `Mat4T[f32]`; convert with `as_quat()` / `to_mat4t()`, T4 convention).
- **SIMD-layout affines (T4c):** the f32 `Affine2` (`affine2_*` wrappers and constants, `as_affine2`, `affine2_from_mat3a`, `Affine2 * Mat3A`, `mat3_from_affine2` / `mat3a_from_affine2`) and `Affine3A` (`as_affine3a`, `to_affine3a` / `to_affine3` for glam's `From` both ways) are in `affine2_f32.v` and `affine3a.v`, with `test_affine2_from_mat3a`, `test_affine2_mul_mat3a`, the f32 `Affine2` layout check, `DAffine2::as_affine2`, `DAffine3::as_affine3a` and `mod affine3a` (T4c section below).
- **Tests not ported:** Rust's reference operator forms, `should_panic!` / `should_glam_assert!` cases, `{:?}` Debug output, and `assert_eq!(IDENTITY, default())`. `sizeof(Affine2T[f32]) == 24` (glam's scalar-math layout), `sizeof(DAffine2) == 48`, `sizeof(Affine3) == 48` and `sizeof(DAffine3) == 96` are checked. Added beyond glam: the wrappers forward to the generic constructors; the deprecated `affine3t_look_at_*` agree with `mat4t_look_at_*`; points, vectors, inverses and mixed products agree between the affine and matrix paths.

### `Vec3A`, `Vec4`, `BVec3A`, `BVec4A` (T4a)

glam 0.33.12 `src/f32/scalar/vec3a.rs`, `src/f32/scalar/vec4.rs`, `src/bool/scalar/bvec3a.rs`, `src/bool/scalar/bvec4a.rs` (the definitions glam uses without SIMD; Volery behaves like glam's `scalar-math` build); tests from `tests/vec3.rs` `mod bvec3a` / `mod vec3a` (`vec3a_test.v`, 48 test functions) and `tests/vec4.rs` `mod bvec4a` / `mod vec4` (`vec4_f32_test.v`, 40).

- **Layout, pinned by the tests:** `Vec3A`, `Vec4`, `BVec3A` and `BVec4A` are 16 bytes and 16-byte aligned (`@[aligned: 16]`; a probe struct puts a `u8` before each and checks the field lands at offset 16). `Vec3A`'s z is at offset 8 and the last 4 bytes are padding, as in glam; since T5b the padding is a private field `pad`, always 0, which keeps the layout and lets clang vectorise (`Vec3A{x, y, z}` positional literals work only inside the module; outside, use `vec3a(…)` or named fields). glam's scalar-math `Vec4` drops to 4-byte alignment; Volery keeps 16 everywhere (spec §3.2), as glam's SIMD builds do.
- **Forwarding:** every method of glam's `Vec3A` and `Vec4` forwards to `Vec3T[f32]` / `Vec4T[f32]` (T4 convention), so results are bit-identical to `Vec3` / `Vec4T[f32]`. The forwarding methods (`vec3a.v`, `vec4_f32.v`, below the "generated" marker) were generated from `vec3.v` / `vec4.v`'s signatures, filtered to glam's API for the type plus the trait-provided ones (operators, scalar operators, `neg`, `get`, swizzles, `str_prec`); a new generic method needs a forwarder added by hand (the coverage script lists it). `Vec3A`'s swizzles return `Vec2` / `Vec3A`; `Vec4`'s return `Vec2` / `Vec3`, as glam's `Vec3Swizzles` / `Vec4Swizzles` types say.
- **API coverage:** every public glam method of the four types exists, checked by script against glam's sources: constructors `vec3a(…)`, `vec3a_splat`, `vec3a_from_array`, `vec3a_from_slice`, `vec3a_from_vec4`, `vec3a_from_homogeneous`, `vec3a_select(BVec3A, …)`, `vec3a_sum` / `vec3a_product`, the `vec3a_*` constants, and the same for `vec4` (`vec4_select` takes a `BVec4A`); `bvec3a(…)`, `bvec3a_splat`, `bvec3a_from_array`, `bvec3a_false` / `bvec3a_true` and the `bvec4a` set. `extend` (to `Vec4`), `truncate`, `to_homogeneous`, `to_vec3` on `Vec3A`; `truncate` and `project` (to `Vec3`) on `Vec4`. Conversions added elsewhere: `as_vec4` on every 4-vector and on `BVec4` / `BVec4A`, `as_vec3a` on every 3-vector and on `BVec3` / `BVec3A`, `to_vec3a` on `Vec3`, `to_vec4t` on `Vec4`.
- **Signature changes:** the generic `vec3_from_homogeneous[T]` became `vec3t_from_homogeneous[T]` (with `vec3_from_homogeneous(Vec4)` and `dvec3_from_homogeneous(DVec4)` as glam's), and `vec4_select` / `vec4_sum` / `vec4_product` on `Vec4T` became `vec4t_select` / `vec4t_sum` / `vec4t_product`.
- **Excluded:** the `as_i8vec3`, …, `as_usizevec4` conversions for the integer widths Bevy does not enable; tuple conversions (`Vec4::from((1.0, Vec3A))` and friends; `(Vec3A, f32)` is `extend`); glam's SSE2 `__m128` interop (`test_m128`).
- **Tests:** glam's float macro for `Vec3A` and `Vec4` runs as `vec3_test.v` / `vec4_test.v`'s `check_*[T]` helpers rewritten for the concrete type by script (`Vec3T[T]` → `Vec3A`, `BVec3` → `BVec3A`, `T` → `f32`), with the same values and line citations, plus glam's type-specific tests (`test_align`, `test_mask_align16`, `test_min_max_from_vec4`, `test_to_vec3`, `test_as`, `test_vec3a`) and the `BVec3A` / `BVec4A` mask macros. Not ported: as for `Vec3` and `Vec4`.
- **V bug (tcc):** for tcc, V 0.5.2 miscompiles a value-receiver method call on a variable of an `@[aligned]` struct (it emits `T__m(*(*a))`), so tcc rejects programs that use these types and V falls back to cc, with a warning: they build and run correctly, only without tcc's fast compile. Pinned in `spikes/v_capabilities/compile_test.v` (`test_aligned_struct_method_call_for_tcc_is_miscompiled`).
- **`-prod` code (informational, for T5b):** with clang `-O3 -flto`, a forwarding method such as `Vec4.+` compiles to a jump to `Vec4T[f32].+` (clang merges the identical bodies) and is called, not inlined, from a loop, while the same loop over `Vec4T[f32]` inlines it to `fadd.4s`. Over 1M elements (Apple M4) `Vec4` add ran 6.5–8.8 ms against 5.8–9.9 ms for `Vec4T[f32]`, and `Vec3A.normalize` 10.8–12.5 ms against 9.6–10.9 ms for `Vec3`. T5b found the cause: V's module cache, not the forwarding (see T5b below).

### `Quat`, `Mat2`, `Mat3A`, `Mat4` (T4b)

glam 0.33.12 `src/f32/scalar/quat.rs`, `src/f32/scalar/mat2.rs`, `src/f32/scalar/mat3a.rs`, `src/f32/scalar/mat4.rs` (the definitions glam uses without SIMD). Tests from `tests/quat.rs` `mod quat` (`quat_f32_test.v`, 37 test functions), `tests/mat2.rs` `mod mat2` (`mat2_f32_test.v`, 30), `tests/mat3.rs` `mod mat3a` (`mat3a_test.v`, 33), `tests/mat4.rs` `mod mat4` (`mat4_f32_test.v`, 34), plus euler's `mod mat3a` (`euler_test.v`, 6 now) and camera's `mod mat3a` (`camera/camera_test.v`, 50 then; 55 with T4c's `mod affine3a`).

- **Layout, pinned by the tests:** `Quat` (x y z w) and `Mat2` (columns `Vec2`) are 16 bytes, `Mat3A` (columns `Vec3A`) 48, `Mat4` (columns `Vec4`) 64, all 16-byte aligned (probe structs, field offsets). glam's scalar-math `Quat` and `Mat2` drop to 4-byte alignment; Volery keeps 16, as glam's SIMD builds do.
- **Forwarding:** as in T4a, every method forwards to `QuatT[f32]`, `Mat2T[f32]`, `Mat3T[f32]` or `Mat4T[f32]` through private by-value conversions (`t()`, `quat_from_t`, …), so results are bit-identical to the generic f32 instance. glam's `Mat3A` computes exactly as `Mat3` does (its `mul_vec3a` is the same left-to-right sum), and its scalar `Mat2`, `Mat4` and `Quat` have the operation order of `DMat2`, `DMat4` and `DQuat` (T3a–T3c), so forwarding is exact. The methods below each file's "generated" marker were generated from the generic files' signatures (`mat2.v`, `mat3.v`, `mat4.v`, `quat.v`, `euler.v`, `affine3.v`), and the `mat4_*` / `quat_*` constructor wrappers from the `dmat4_*` / `dquat_*` ones; written directly are the constructors and constants, `col_mut`, `set_row`, `col` / `row` / `diagonal` on `Mat3A` (which return `Vec3A`), `to_scale_rotation_translation` on `Mat4` (which returns a `Quat`), the `*3a` methods and `str`.
- **API coverage:** every public glam method of the four types exists, checked by script against glam's sources (`Quat::from_affine3a`, `quat_from_affine3a`, arrived with `Affine3A` in T4c). Constructors and constants are module-level (`quat(…)`, `quat_from_rotation_y`, `quat_identity`, `mat2(…)`, `mat2_from_angle`, `mat3a(…)`, `mat3a_from_quat`, `mat4(…)`, `mat4_perspective_rh`, `mat4_identity`, `mat4_sum`, …). Bridges: `to_quatt()`, `to_mat2t()`, `to_mat4t()` (to the generic f32 instance), `as_quat()`, `as_mat2()`, `as_mat4()` (from any element type, glam's `DQuat::as_quat` and friends), `Mat3A.to_mat3()` / `Mat3.to_mat3a()` and `Mat3.mul_vec3a(Vec3A)`. The f32 wrappers that take these types live with them: `mat3_from_quat`, `mat3_from_mat2`, `mat3_from_mat4`, `mat3_from_mat4_minor`, `mat2_from_mat3a`, `mat2_from_mat3a_minor`, `affine3_from_quat`, `affine3_from_rotation_translation`, `affine3_from_scale_rotation_translation`, `affine3_from_mat4`, `mat4_from_affine3`, `quat_from_affine3`. `volery.pkg.math.camera` adds `rh_` / `lh_look_at_mat3a` and `look_to_mat3a` (f32 only); its generic functions return `Mat4T[f32]` / `QuatT[f32]` for f32 (`.as_mat4()` / `.as_quat()`).
- **Operators:** as for the generic types: `+`, `-`, `*` (matrix and quaternion products); `mul_vec2` / `mul_vec3` / `mul_vec3a` / `mul_vec4`, `mul_scalar`, `div_scalar`, `rdiv_scalar`, `neg`, `mul_affine3` (`Mat4 * Affine3`). `Mat3A * Vec3` is `mul_vec3`, `Mat3A * Vec3A` is `mul_vec3a`, `Quat * Vec3A` is `mul_vec3a`.
- **Tests:** glam's macros for these types run as the generic test files' `check_*[T]` helpers rewritten for the concrete type by script (`Mat4T[T]` → `Mat4`, `QuatT[T]` → `Quat`, `Vec4T[T]` → `Vec4`, `Mat3T[T]` → `Mat3A` with `Vec3A` columns, `T` → `f32`), with the same values and line citations; the few places where glam's signatures mix the packed and SIMD vectors (`Mat3A::from_diagonal(Vec3)`, `from_axis_angle(Vec3)`, `extend` to `Vec4`) convert explicitly. glam's type-specific tests (`test_align`, `test_from_mat3a`, `test_from_mat3a_minor`, `test_mul_vec3a`, `test_mul_transpose_vec3a`, `test_transform_vec3a`, `test_quat_deref_mut`, `test_is_near_identity_threshold`, `test_as`) are ported directly, plus a test per type of the constants, Display and the bridges. Not ported: as for the generic types. `test_from_affine3a` was added with `Affine3A` (T4c; `quat_f32_test.v` has 38 test functions now).
- **Build cost:** these tests compile with cc, not tcc (the pinned `@[aligned]` method-call bug, T4a), which makes `v -W test math` slower.

### `Affine2`, `Affine3A` (T4c)

glam 0.33.12 `src/f32/affine2.rs` and `src/f32/affine3a.rs`. Tests from `tests/affine2.rs` `mod affine2` (`affine2_f32_test.v`, 22 test functions) and `tests/affine3.rs` `mod affine3a` (`affine3a_test.v`, 23), plus `tests/quat.rs`'s `test_from_affine3a` (`quat_f32_test.v`, 38 now) and camera's `mod affine3a` (`camera/camera_test.v`, 55 now).

- **Layout, pinned by the tests:** `Affine2` (`matrix2 Mat2`, `translation Vec2`) is 32 bytes and 16-byte aligned, the translation at offset 16 followed by 8 bytes of padding, as in glam's SIMD builds (its scalar-math build is 24 bytes, 4-byte aligned). `Affine3A` (`matrix3 Mat3A`, `translation Vec3A`) is 64 bytes and 16-byte aligned, the translation at offset 48.
- **Forwarding:** as in T4a / T4b, every method forwards to `Affine2T[f32]` / `Affine3T[f32]` through private by-value conversions (`t()`, `affine2_from_t`, `affine3a_from_t`). glam's f32 `Affine2` file has the arithmetic of `DAffine2`, and `affine3a.rs` is `affine3.rs` with the vector types renamed (its `transform_point3a` is `transform_point3`'s left-to-right sum through `Mat3A * Vec3A`), so forwarding is exact. The methods below each file's "generated" marker came from `affine2.v` / `affine3.v`'s signatures; written directly are the constructors and constants, `Affine3A`'s column accessors (which return `Vec3A`), `to_scale_rotation_translation` (which returns `Quat`), `transform_point3a` / `transform_vector3a`, the products with `Mat3A` / `Mat4`, and `str`.
- **API coverage:** every public glam method of the two types exists, checked by script against glam's sources. Constructors and constants are module-level (`affine2_from_scale_angle_translation`, `affine2_identity`, `affine3a_from_quat`, `affine3a_look_at_rh`, `affine3a_identity`, `affine2_product`, …). As in glam, `Affine3A`'s constructors take the packed `Vec3`, `Mat3`, `Quat` and `Mat4` (`affine3a_from_cols` takes `Vec3A` columns), and its `transform_point3` / `transform_vector3` take `Vec3`.
- **Conversions and products (glam's traits):**

  | glam | Here |
  |---|---|
  | `Affine2 * Affine2`, `Affine3A * Affine3A` | `*` |
  | `Affine2 * Mat3`, `Affine2 * Mat3A` | `a.mul_mat3(m)`, `a.mul_mat3a(m)` |
  | `Mat3A * Affine2` | `m.mul_affine2(a)` |
  | `Mat3 * Affine2` | `m.mul_affine2(a.to_affine2t())` (the generic method takes `Affine2T[f32]`) |
  | `Affine3A * Mat4`, `Mat4 * Affine3A` | `a.mul_mat4(m)`, `m.mul_affine3a(a)` |
  | `Mat3::from(Affine2)`, `Mat3A::from(Affine2)`, `Mat4::from(Affine3A)` | `mat3_from_affine2`, `mat3a_from_affine2`, `mat4_from_affine3a` |
  | `Affine3A::from(Affine3)`, `Affine3::from(Affine3A)` | `a.to_affine3a()` (f32 only), `a.to_affine3()` |
  | `DAffine2::as_affine2`, `DAffine3::as_affine3a` | `as_affine2()`, `as_affine3a()` on any element type |
  | `Quat::from_affine3a` | `quat_from_affine3a` |
  | `Deref` to the columns | `x_axis()` … `w_axis()` (read); write through `matrix2` / `matrix3` / `translation` |

  `to_affine2t()` bridges to the generic f32 instance and `as_affine2()` back. `volery.pkg.math.camera` adds `rh_` / `lh_look_at_affine3a` and `look_to_affine3a` (f32 only).
- **Tests:** glam's macros run as `affine2_test.v` / `affine3_test.v`'s `check_*[T]` helpers rewritten for the concrete type by script (`Affine2T[T]` → `Affine2`, `Affine3T[T]` → `Affine3A`, `QuatT[T]` → `Quat`, `Mat4T[T]` → `Mat4`, `T` → `f32`), with the same values and line citations; where glam's `Affine3A` mixes the packed and SIMD vectors (columns, `matrix3 == Mat3`), the tests convert explicitly, and the macro's `Quat::from_affine3(&a.into())` is `quat_from_affine3(a.to_affine3())`. glam's type-specific tests (`test_align`, `test_affine2_from_mat3a`, `test_affine2_mul_mat3a`, `test_from_affine3a`, `test_affine3_mul_vec3a`, `test_as`) are ported directly, plus one test per type of the constants, the bridges, the wrappers and the matrix products. Not ported: as for the generic types.
- **No deferrals to T4 remain:** every SIMD-layout type and every conversion glam defines between them and the scalar types exists.

### Bevy additions: `Dir*`, `Rot2`, `FloatOrd`, `FloatExt` (T6a)

Bevy 0.20 `bevy_math/src/direction.rs`, `rotation2d.rs`, `float_ord.rs`, `common_traits.rs`; glam 0.33.12 `src/f32/float.rs` (`FloatExt`). Tests: `direction_test.v` (Bevy's 13 plus 2), `rotation2d_test.v` (Bevy's 13 plus 1), `float_ord_test.v` (Bevy's 4 plus 1), `common_test.v` (Bevy's 3, glam's `tests/float.rs` for f32 and f64, plus 1).

- **Directions.** `Dir2`, `Dir3`, `Dir3A`, `Dir4` embed their vector (`Vec2`, `Vec3`, `Vec3A`, `Vec4`), V's analogue of Bevy's `Deref`: `d.x`, `d.dot(v)`, `d.length()`, `d.mul_scalar(s)` (Bevy's `Dir * f32`, which returns the vector) work on a direction. Bevy 0.20 has no f64 directions.
  - Constructors are module-level, as for the vectors: `dir3(v) !Dir3` (Bevy's `new` and `TryFrom`), `dir3_unchecked`, `dir3_new_and_length(v) !(Dir3, f32)`, `dir3_from_xyz`, `dir3_from_xyz_unchecked`, `dir2_from_angle`; constants `dir3_x`, …, `dir2_north_east`, `dir2_cardinals`, `dir2_diagonals`, `dir2_all_neighbors`, `dir3_all_edges`, `dir3_all_vertices`, `dir3_all_neighbors`.
  - Errors follow D8: `InvalidDirectionError` embeds `Error` and carries `kind` (`.zero`, `.infinite`, `.nan`), classified from the length as `direction.rs:34-44` does; `msg()` is Bevy's message. Match with `err is InvalidDirectionError`.
  - Debug checks: `*_unchecked` and the rotations (`Rot2.mul_dir2`, `Quat.mul_dir3`, `Quat.mul_dir3a`, Bevy's `Rot2 * Dir2`, `Quat * Dir3`, `Quat * Dir3A`) run Bevy's `assert_is_normalized`: warn on stderr when |len² − 1| > 2e-4, panic above 2e-2 or on NaN. Bevy's `debug_assertions` are V's non-`-prod` builds (`$if !prod`), independent of `-d volery_math_assert`. `rot2_from_sin_cos` panics in debug builds on a non-unit rotation, as Bevy's `debug_assert!` does.
  - Other trait impls: `Neg` is `neg()`, `Display` is `str()` (the vector's), `From<Dir3>` / `From<Dir3A>` between the two are `to_dir3a()` / `to_dir3()`, `From<DirN> for VecN` is `as_vecN()`.
- **`Rot2`** keeps Bevy's `cos` / `sin` fields and every method; constants `rot2_identity`, `rot2_pi`, `rot2_frac_pi_2` … `rot2_frac_pi_8`; constructors `rot2_radians`, `rot2_degrees`, `rot2_turn_fraction`, `rot2_from_sin_cos` (Bevy's `From<f32>` is `rot2_radians`). `*` composes rotations (so `*=` works); `Rot2 * Vec2` is `mul_vec2`, `Rot2 * Dir2` is `mul_dir2`, `From<Rot2> for Mat2` is `to_mat2()`. Degrees use Rust's `to_degrees` / `to_radians` arithmetic, so Bevy's exact-value tests (`nlerp(…).as_degrees() == 28.675055`, `slerp(…) == 45.0`) pass bit for bit on the pure-V libm, with and without assembly.
- **`FloatOrd`** has a `value` field (Bevy's tuple field `.0`) and `float_ord(v)`. V derives `>`, `<=`, `>=` and `!=` from the `<` and `==` defined here, which matches Bevy's four comparison methods exactly (checked by Bevy's operator test). `cmp` returns -1, 0 or 1 (V has no `Ordering`; sort callbacks take ints). Bevy's `Hash` is `hash() u64` over `hash_bits()`, which canonicalises NaNs and ±0 the way Bevy does; V maps cannot take a custom hash, so use `hash_bits()` as a map key.
- **`FloatExt`** (glam): V cannot add methods to f32 and f64, so they are generic functions over the two: `lerp(a, b, t)`, `inverse_lerp(a, b, v)`, `smoothstep(x, e0, e1)`, `remap(x, in_start, in_end, out_start, out_end)`, `fract_gl`, `step(edge, value)`, `saturate`, `move_towards`. Same arithmetic as glam (`lerp` is the precise form).
- **`StableInterpolate`** is not a trait (spec §3.3): the types Bevy implements it for (`Vec2`, `Vec3`, `Vec3A`, `Vec4`, `Rot2`, `Quat`, `Dir2`, `Dir3`, `Dir3A`) have `interpolate_stable` and `interpolate_stable_assign` methods (`Vec2T` / `Vec3T` reject non-f32 elements at compile time). The generic functions `interpolate_stable[T]`, `try_interpolate_stable[T]` and `try_interpolate_stable_assign[T]` add f32, fixed-size arrays and (for the `try_` forms) dynamic arrays by comptime dispatch, as Bevy's blanket, tuple and `Vec<T>` impls do; f64 is rejected at compile time, as in Bevy. `VecInterpolateError` (`kind` `.mismatched_length` / `.inner`, `cause`) and `MismatchedUnitsError` are D8 error structs. `smooth_nudge` and `try_smooth_nudge` came with T6b (below). Tuples have no V equivalent and are not provided.
- **Not reified:** `VectorSpace`, `ScalarField`, `NormedVectorSpace` and `Sum` (the rest of `common_traits.rs`) are, as spec §7 says, comptime duck typing: a generic function uses the operators and methods it needs (`+`, `-`, `mul_scalar`, …) and V checks them when it is instantiated (decided in T10a; see `curve/README.md`). `HasTangent`, `WithDerivative` and `WithTwoDerivatives` belong to curve derivatives, which are out of Phase 1's scope (spec §2: Phase 10, with animation).
- **Divergences:** a V zero value `Rot2{}` is not a rotation (Bevy's `Default` is the identity; use `rot2_identity`); a `mut` direction's embedded components can be assigned in V, unlike through Bevy's read-only `Deref`. The `approx` crate impls are not provided (the tests implement `relative_eq`).
- **V bug worked around:** inside a generic function, `a.interpolate_stable(b, t)` on a `Dir2` / `Dir3` resolves to the embedded vector's generic method instantiated with the direction type and fails to compile. `interpolate_stable[T]` dispatches the directions through non-generic helpers; pinned in `spikes/v_capabilities/compile_test.v` (`test_embedded_generic_method_shadowing_in_generic_fn_fails`). User code calling `.interpolate_stable` (or any method a direction overrides, such as `slerp` on `Dir3`) on a direction inside its own generic function hits the same bug.

### Bevy additions: isometries, rects, compass, aspect ratio, projections, `Affine3` packing (T6b)

Bevy 0.20 `bevy_math/src/isometry.rs`, `rects/rect.rs`, `rects/irect.rs`, `rects/urect.rs`, `compass.rs`, `aspect_ratio.rs`, `affine3.rs`, `mat3.rs`, `common_traits.rs` (`smooth_nudge`) and `lib.rs` (`proj`, `dproj`). Tests: `isometry_test.v` (Bevy's 12 plus 1), `rect_test.v` (Bevy's 7 + 5 + 5 plus 1), `compass_test.v` (Bevy's 20 plus 1), `aspect_ratio_test.v` (6 of our own: `AspectRatio`, `Affine3` packing, `reflection_matrix`, `smooth_nudge`; Bevy has none for these), `proj/proj_test.v` and `dproj/dproj_test.v` (2 each).

- **Isometries.** `Isometry2d` (`rotation Rot2`, `translation Vec2`) and `Isometry3d` (`rotation Quat`, `translation Vec3A`) with every Bevy method. Constructors are module-level: `isometry2d(translation, rotation)` (Bevy's `new`), `isometry2d_from_rotation` / `_from_translation` / `_from_xy`, and the same for 3D with `_from_xyz`; constants `isometry2d_identity`, `isometry3d_identity`. `*` composes; Bevy's `Isometry * Vec2` is `mul_vec2`, `* Vec3A` is `mul_vec3a`, `* Vec3` is `mul_vec3`, `* Dir2` / `* Dir3` are `mul_dir2` / `mul_dir3`; the `From` impls are `to_affine2`, `to_affine3`, `to_affine3a` and the `_from_rotation` / `_from_translation` constructors. Bevy's `impl Into<Vec3A>` parameters take `Vec3A`; pass a `Vec3` as `v.to_vec3a()`. The V zero value is not a rotation (Bevy's `Default` is the identity); use the identity constants.
- **Rects.** `Rect`, `IRect`, `URect` with `min` / `max` and every Bevy method; constructors `rect(x0, y0, x1, y1)` (Bevy's `new`), `rect_from_corners`, `rect_from_center_size`, `rect_from_center_half_size` (likewise `irect_*`, `urect_*`) and `rect_empty`, `irect_empty`, `urect_empty`. `Rect` uses Rust's `f32::min` / `max`, which ignore a NaN operand, as Bevy does. Bevy's `assert!`s panic in every build and its `debug_assert!` (`IRect::from_center_size`) only in non-`-prod` builds, with Bevy's messages. Integer `center` and `half_size` truncate, as Rust's `/` does; `URect::inflate` saturates. The three Rust files reuse the same test names, so here each takes its type as a prefix (`test_irect_well_formed` is `irect.rs`'s `well_formed`).
- **Compass.** `CompassQuadrant` (`.north`, `.east`, `.south`, `.west`) and `CompassOctant` (`.north` … `.north_west`, clockwise) are V enums whose values are Bevy's indices. `compass_quadrant_from_index(i) ?CompassQuadrant` and `to_index()` (V indexes with `int`; a negative index gives none), `opposite()` and `neg()` (Bevy's `Neg`), `is_in_direction`, `to_dir2()` (Bevy's `From<…> for Dir2`) and `compass_quadrant_from_dir2(dir)` (Bevy's `From<Dir2>`), which assigns the boundary angles exactly as Bevy's ordered `match` does. Bevy's `unreachable!()` (a NaN angle, impossible for a valid `Dir2`) is a panic. Bevy's two test modules reuse names too, so here each takes its module as a prefix (`test_compass_octant_north_pie_slice`).
- **`AspectRatio`** keeps Bevy's private value: `ratio()` (Bevy's `ratio` and `Into<f32>`), `inverse`, `is_landscape`, `is_portrait`, `is_square`, `<` (Bevy's `PartialOrd`; V derives the others) and the constants `aspect_ratio_sixteen_nine`, `aspect_ratio_four_three`, `aspect_ratio_ultrawide`. `aspect_ratio(w, h) !AspectRatio` (Bevy's `try_new`), `aspect_ratio_from_pixels` and `aspect_ratio_from_vec2` (`TryFrom<Vec2>`) fail with `AspectRatioError` (`kind` `.zero`, `.infinite`, `.nan`, checked in Bevy's order; `msg()` is Bevy's message), following T6a's error convention.
- **`Affine3` packing.** Bevy's `Affine3Ext` trait is methods on the `Affine3` alias, `to_transpose() [3]Vec4` and `inverse_transpose_3x3() ([2]Vec4, f32)`, and the constructor `affine3_from_transpose([3]Vec4)`; they go through `Affine3A` as Bevy's do. Being alias methods, they need an `Affine3` value: a result typed `Affine3T[f32]` (from a generic method) converts with `Affine3(x)`. `reflection_matrix(normal Vec3) Mat3A` is Bevy's Householder matrix from `mat3.rs`.
- **`smooth_nudge`.** The generic `smooth_nudge[T](mut a, target, decay_rate, delta)` and `try_smooth_nudge[T]` cover everything `interpolate_stable` / `try_interpolate_stable` accept (T6a), and each `StableInterpolate` type has a `smooth_nudge` method. The parameter is Bevy's `1 − e^(−decay_rate · delta)`, through libm's `expf`.
- **Projections.** Bevy re-exports glam's `camera::rh::proj::directx` as `bevy_math::proj` and the f64 one as `dproj`. `volery.pkg.math` cannot import `volery.pkg.math.camera` (camera imports math), so they are the submodules `volery.pkg.math.proj` (returning `Mat4`) and `volery.pkg.math.dproj` (returning `DMat4`), with glam's five functions (`perspective`, `perspective_infinite`, `perspective_infinite_reverse`, `orthographic`, `frustum`) forwarding to `camera.rh_directx_*`. Usage reads as in Bevy: `proj.perspective_infinite_reverse(fov, aspect, near)`.
- **Not provided:** the `approx` crate impls (as in T6a; the tests implement Bevy's `abs_diff_eq` with f32::EPSILON on the rotation and translation), `Reflect` and `serde`.
- **V module-cache bug worked around:** in `compass_*_from_dir2`, `dir.to_angle()` (the embedded `Vec2`'s generic method reached through `Dir2`) left `Vec2T[f32].to_angle` out of V's cached `volery.pkg.math` object. The first program to build the cache linked, and every later program reusing it failed with an undefined symbol. Calling it on the embedded field explicitly (`dir.Vec2.to_angle()`, as `direction.v` already does) works in every build order. A standalone two-module fixture did not reproduce it, so it is not pinned in `spikes/v_capabilities`. To reproduce in this tree, revert that call, edit `compass.v` to invalidate the cache, then run `v -cc cc -W test math/dproj` and then `math/proj`: the second fails to link. Avoid calling a generic method through an embedded field from non-generic code in `volery.pkg.math`.

## Checkpoint A: the scalar families (after T3d)

Every scalar type runs glam's tests for the element types that apply (matrices, quaternions and affines are float-only in glam). The f32 cases of the SIMD-layout types (`Vec4`, `Mat2`, `Mat4`, `Quat`, `Affine2`, plus `Vec3A`, `Mat3A`, `Affine3A`) also run against those types (T4a–T4c: `vec4_f32_test.v`, `vec3a_test.v`, `mat2_f32_test.v`, `mat3a_test.v`, `mat4_f32_test.v`, `quat_f32_test.v`, `affine2_f32_test.v`, `affine3a_test.v`).

| Type | Test file | Element types | Test functions |
|---|---|---|---|
| `Vec2T`, `BVec2` | `vec2_test.v` | f32, f64, i32, u32, bool | 53 |
| `Vec3T`, `BVec3` | `vec3_test.v` | f32, f64, i32, u32, bool | 59 |
| `Vec4T`, `BVec4` | `vec4_test.v` | f32 (`Vec4T[f32]`), f64, i32, u32, bool | 52 |
| `Mat2T` | `mat2_test.v` | f32, f64 | 29 |
| `Mat3T` | `mat3_test.v` | f32, f64 | 34 |
| `Mat4T` | `mat4_test.v` | f32, f64 | 35 |
| `volery.pkg.math.camera` | `camera/camera_test.v` | f32, f64 | 45 |
| `QuatT` | `quat_test.v` | f32, f64 | 35 |
| `EulerRot` | `euler_test.v` | f32, f64, all 24 orders | 5 |
| `Affine2T` | `affine2_test.v` | f32, f64 | 21 |
| `Affine3T` | `affine3_test.v` | f32, f64 | 22 |

Passing on macOS (arm64) and in the Linux container (arm64), 2026-11-11. amd64 is covered by the CI Linux job.

## T5a: hardware square root and fused multiply-add

`volery.pkg.math.libm`'s `sqrtf`, `sqrt`, `fmaf` and `fma` use one register instruction each where that is faster (Principle 7), with the pure-V functions (`soft_*`) as the fallback on other targets, under tcc and msvc, and with `-d volery_scalar_math`. They give the same bits apart from NaN payloads; details and the bit-identity test are in `libm/README.md`. Everything in `volery.pkg.math` that takes a square root or a fused multiply-add (`length`, `normalize`, `mul_add`, Bevy's `ops`, libm's own `hypot`, `acos`, `asinh`, …) goes through them.

`v run tools/bench.vsh math-asm` (`bench/asm.v`): `-prod`, 1M elements, best of 7, milliseconds. The scalar rows call the dispatching function and the `soft_*` function in one binary; the vector rows go through the whole library and compare the default build with a `-d volery_scalar_math` build. Two runs each, 2026-11-11:

| Operation | arm64 hardware | arm64 pure V | Speed-up | amd64 hardware | amd64 pure V | Speed-up |
|---|---|---|---|---|---|---|
| `sqrtf` | 2.0–2.3 | 4.0–5.4 | 2.0–2.3× | 0.60 | 3.18 | 5.3× |
| `sqrt` | 1.6–3.2 | 11.5–12.5 | 4.0–7.0× | 0.50 | 6.20 | 12.3× |
| `fmaf` | 1.6 | 2.3–2.6 | 1.4–1.6× | — (pure V) | 2.8 | — |
| `fma` | 1.8–1.9 | 18.4–22.3 | 10–12× | — (pure V) | 17.8 | — |
| `Vec3A.normalize` | 4.9–6.3 | 8.8–9.5 | 1.4–1.9× | 8.7 | 8.5 | none |
| `DVec3.length` | 1.6–1.9 | 13.0–13.1 | 7–8× | 0.77 | 11.5 | 15× |
| `Vec4.mul_add` | 9.0–9.9 | 9.6–13.7 | 1.1–1.4× | 6.4 | 7.6 | 1.2× |

- **arm64:** Apple M4, macOS, Apple clang.
- **amd64:** the same machine running an x86-64 build under Rosetta 2, which translates `sqrtss`/`sqrtsd` to native instructions; it shows the direction, not native x86 timings. The CI Linux job runs on real amd64.
- **Every path stays:** each instruction is faster than its fallback. `Vec3A.normalize` under Rosetta was dominated by a call across V's module cache (T5b), not by the square root.
- **Re-measured with `-prod -nocache` (T5b, arm64, same day):** the calls into libm inline, and the scalar rows widen to `sqrtf` 4.2×, `sqrt` 9.1×, `fmaf` 3.2×, `fma` 24× (0.51 / 0.51 / 0.86 / 0.85 ms hardware against 2.15 / 4.65 / 2.79 / 20.5 ms pure V); `DVec3.length` 1.21 against 6.94 ms. The table above is the default (cached) build.
- **Vectorisation:** an `asm` block is opaque to clang, so a loop around one is not auto-vectorised; the pure-V square root (integer Goldschmidt iterations with a table lookup) is not vectorised either, so nothing is lost. T5b measures the SIMD-layout kernels.

## T5b: benchmarks, forwarding and the module cache

`v run tools/bench.vsh math` (`bench/math.v`): the spec §6 set, each operation on a SIMD-layout type against the same operation on the generic f32 type it forwards to. Apple M4, macOS, Apple clang, 2026-11-11; `-prod`, best of 9 inside each binary and best of 3 binary runs, milliseconds. Kernels are `@[noinline]` functions with `@[direct_array_access]`, so the loops have no bounds checks and measure the maths.

| Operation | Default `-prod`: SIMD | generic | ratio | `-prod -nocache`: SIMD | generic | ratio | Vectorised (`-nocache`) |
|---|---|---|---|---|---|---|---|
| `Vec3A + Vec3A` (1M) | 1.62 | 0.59 | 2.75 | 0.50 | 0.54 | 0.93 | yes, `fadd.4s` |
| `Vec3A.dot` (1M) | 1.02 | 0.30 | 3.40 | 0.54 | 0.29 | 1.86 | yes, `ld4` + `fmul.4s` (reads 32 bytes per pair against `Vec3`'s 24) |
| `Vec3A.normalize` (1M) | 2.20 | 0.86 | 2.57 | 0.83 | 0.92 | 0.91 | no, as for `Vec3`: one vector per iteration, 2-lane `fmul.2s`, scalar `fsqrt` and divide |
| `Vec4.lerp` (1M) | 1.66 | 0.78 | 2.13 | 0.73 | 0.84 | 0.88 | yes; same machine code as `Vec4T[f32]` |
| `Quat * Quat` (1M) | 1.48 | 0.84 | 1.76 | 0.85 | 0.97 | 0.87 | yes; same machine code as `QuatT[f32]` |
| `Quat.mul_vec3` (1M) | 2.42 | 0.85 | 2.87 | 0.82 | 0.84 | 0.97 | yes; same machine code as `QuatT[f32]` |
| `Mat4 * Mat4` (200k) | 1.55 | 0.37 | 4.14 | 0.41 | 0.43 | 0.97 | yes, `fmul.4s` by lane, glam's column form |
| `Mat4.mul_vec4` (200k) | 0.60 | 0.31 | 1.92 | 0.31 | 0.30 | 1.03 | yes; same machine code as `Mat4T[f32]` |
| `Mat4.inverse` (200k) | 2.26 | 2.07 | 1.09 | 2.05 | 2.04 | 1.00 | partly: both call the same out-of-line `inverse_raw`, which uses 2- and 4-lane operations |
| `Affine3A.transform_point3` (200k) | 0.68 | 0.22 | 3.12 | 0.25 | 0.22 | 1.12 | yes |
| `Aabb3d` ray slab test (1M, `shape/bench/raycast.v`, T17) | — | — | — | 5.7–7.1 | — | — | no: one out-of-line call per box (it returns `?f32`), scalar `fsub`/`fmul` and branch-free `fcmp`/`fcsel` for the NaN-ignoring min/max; 5.8 ns per test. Plan: revisit with Phase 9's picking benchmarks (an `f32` sentinel instead of the option, `fminnm`/`fmaxnm` per lane) |

"Same machine code" means the linker folded the SIMD-type kernel and the generic kernel into one symbol. Run-to-run noise on this machine is up to ±50% for a single binary run (one folded function timed 0.77 and 1.67 ms in the same session), so ratios between 0.85 and 1.15 are equal.

- **The cost was V's module cache, not forwarding.** By default V compiles each imported module once into a cached object and links it. Non-generic functions, which are every method of the eight SIMD-layout types and everything in `libm`, then live in another object file, and clang cannot inline across it (the cached objects are machine code, not LLVM bitcode, so `-flto` does not help). Generic instances (`Vec3T[f32]`, …) are emitted into the program's own C file, so they inline. That is the whole of T4a's "forwarding cost": a direct body for `Vec3A.+` compiled to the same call.
- **`@[inline]` does not help:** with it on every function of the eight files, the default build still calls across the cache, and under `-nocache` the kernels are instruction for instruction the same with and without it. Following §3.11 it stays off.
- **Release builds use `-prod -nocache`.** `tools/bench.vsh` builds every suite that way, and docs/features.md says so for programs.
- **`Vec3A` padding:** with implicit padding clang passed `Vec3A` through general registers and did not vectorise loops over it, even with a direct body (`+` and `dot` 1.5–2× slower in a standalone spike). Declaring the padding as a private field `pad f32` (always 0; same size and offsets) fixes it.
- **No assembly kernels:** every operation in the set vectorises in plain V under `-nocache` and matches the generic code, so none is added (Principle 7: assembly only with a measured win). `Mat4 * Mat4` compiles to glam's NEON shape (`fmul.4s` by lane, four columns).

### Compile time

Tests of the SIMD-layout types build with cc. V 0.5.2 emits C that tcc rejects for method calls on `@[aligned]` structs (pinned in `spikes/v_capabilities`), and when that happens it regenerates the program for cc, so each such file is generated twice. `tools/check.vsh` therefore builds `math`'s tests with `-cc cc` directly (`cc_test_dirs`). That also runs the libm assembly, which tcc cannot build, and then runs them again with `-d volery_scalar_math` (`no_asm_test_dirs`). Apple M4, VJOBS=10:

| `math` tests (29 files) | Wall time |
|---|---|
| `v -W test math` (tcc, falling back to cc for 10 files) | 120 s |
| `v -W -cc cc test math` | 72 s |
| `v -W -d volery_scalar_math test math` | 102 s |
| `v -W -cc cc -d volery_scalar_math test math` | 72 s |

A single test file of a SIMD-layout type takes about 14 s to build and run with cc (`vec3a_test.v`, `mat4_f32_test.v`), against about 6 s for the generic `mat4_test.v`; `vec2_test.v` takes 18 s because it builds its compile-error fixtures.

## Checkpoint B: `math` done (gate A1)

Evidence for gate A1, 2026-11-11:

- **Tests with and without assembly.** glam's tests for every enabled type (Checkpoint A above, plus the SIMD-layout types in T4a–T4c), all 82 of `bevy_math`'s tests (below) and libm's tests (`libm/README.md`: bit-exact and correctly rounded functions, the platform comparisons, `asm_test.v`) pass with `v -W -cc cc test math` and with `-d volery_scalar_math`. `tools/check.vsh` runs both (`tests` and `tests-no-asm`).
  - **macOS arm64** (Apple M4): both pass.
  - **Linux arm64** (the Phase 0 container, `tools/linux.vsh`): both pass.
  - **amd64:** `asm_test.v` passes as an x86-64 build under Rosetta (bit-identical `sqrtss` / `sqrtsd`). The full suite passes in the amd64 Linux container (`tools/linux.vsh --amd64`) with and without assembly, 2026-11-11.
- **`bevy_math`'s 82 tests**, ported with Bevy's names and values:

  | Bevy file | Tests | V file |
  |---|---|---|
  | `direction.rs` | 13 | `direction_test.v` |
  | `rotation2d.rs` | 13 | `rotation2d_test.v` |
  | `float_ord.rs` | 4 | `float_ord_test.v` |
  | `common_traits.rs` | 3 | `common_test.v` |
  | `isometry.rs` | 12 | `isometry_test.v` |
  | `rects/rect.rs` | 7 | `rect_test.v` |
  | `rects/irect.rs` | 5 | `rect_test.v` |
  | `rects/urect.rs` | 5 | `rect_test.v` |
  | `compass.rs` | 20 | `compass_test.v` |
  | **Total** | **82** | |

- **Benchmarks:** the spec §6 set is in the T5b table above. Under `-prod -nocache` every SIMD-layout operation matches the generic code and vectorises where the generic code does; the `Aabb3d` slab test (`v run tools/bench.vsh shape`, T17) is scalar, 5.8 ns per box, with a plan in the table.
- **Assembly:** every path (arm64 `fsqrt`, `fmadd`; amd64 `sqrtss`, `sqrtsd`) is faster than its pure-V fallback (T5a table); none was removed. No assembly kernel was needed (T5b).
- **Open points for review:** release builds need `-prod -nocache` (T5b); test files of the `@[aligned]` types build with cc because of the pinned tcc bug, which makes the full check about 3.5 minutes; the V module-cache bug above.
