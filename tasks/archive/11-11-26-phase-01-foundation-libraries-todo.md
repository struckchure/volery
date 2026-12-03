# Phase 1 tasks

Plan: [tasks/archive/11-11-26-phase-01-foundation-libraries-plan.md](11-11-26-phase-01-foundation-libraries-plan.md) · Spec: [docs/phases/phase-01-foundation-libraries.md](../../docs/phases/phase-01-foundation-libraries.md)

Every task also meets the Definition of done in the plan. Sizes: S = 1–2 files, M = 3–5 files. Upstream paths: glam = `~/.cargo/registry/src/*/glam-0.33.12`, Bevy = `.ref/bevy/crates`.

---

## Part A: `math` core types

### T1: Generic family spike and `math` skeleton

**Description:** Decide, with numbers, whether the scalar families are V generics with aliases (spec §3.2), and set up the `math` module: README, test helper, `ops`, constant and constructor conventions.

**Acceptance criteria:**
- [x] `Vec3T[T]` (aliases `Vec3`, `DVec3`, `IVec3`, `UVec3`) and a hand-written concrete f32 `Vec3` compared under `-prod` over 1M elements: add, dot, length, normalize, cross; plus build time of a test file that uses about 50 methods on four aliases
- [x] Decision per family written in `math/README.md` (generics kept if within 5% run time and the build cost is proportionate)
- [x] `math/ops/ops.c.v` (Bevy's f32 `ops`; f64 through `scalar.c.v`), approximate-comparison helper with glam's tolerances (`testing.v`), the `vec3(…)` / `vec3_x` convention documented (the types arrive in T2). Note: these first called C's `math.h`; T1b replaces that with pure V (Principle 7)

**Verification:**
- [x] `v run tools/bench.vsh math-spike` and `v run math/bench/compile_cost.vsh` print the comparison; numbers in the README
- [x] Review with you (Checkpoint A)

**Dependencies:** None
**Files:** `math/math.v`, `math/ops.v`, `math/testing.v`, `math/bench/generic_spike.v`, `math/README.md`, `tools/bench.vsh`
**Size:** M

### T1b: Pure-V libm (musl port) and `ops` on top of it

**Description:** Roadmap Principle 7: no C in `volery.math`. Port the musl functions glam and Bevy use from Rust's `libm` crate 0.2.16 (MIT) to V as `volery.math.libm`, f32 and f64, then route `volery.math.ops` and the generic helpers (`scalar.c.v`) through it instead of `math.h`.

**Acceptance criteria:**
- [x] f32: `sqrtf`, `fabsf`, `floorf`, `ceilf`, `truncf`, `roundf`, `copysignf`, `fmodf`, `fmaf`, `sinf`, `cosf`, `sincosf`, `tanf`, `asinf`, `acosf`, `atanf`, `atan2f`, `sinhf`, `coshf`, `tanhf`, `asinhf`, `acoshf`, `atanhf`, `expf`, `exp2f`, `expm1f`, `logf`, `log2f`, `log10f`, `log1pf`, `powf`, `cbrtf`, `hypotf`; f64: the same set without the `f` suffix where glam's f64 types or Bevy need them
- [x] The crate's unit tests for those functions ported; compared with Apple's libm and glibc over 200k+ inputs each: exact functions, sqrt, fma, fmaf and cbrt bit-exact or proved correctly rounded; the rest within 1 ulp, or 2–3 ulp where an 80–900-digit reference shows the platform (or musl itself) is the less accurate side (math/libm/README.md)
- [x] `ops`, `scalar.v` and every `math` file call no C (`math/no_c_test.v`); `-ffp-contract=off` keeps clang and gcc from fusing multiply-adds, so results are identical across compilers

**Verification:**
- [x] `v -W test math`; `v run tools/linux.vsh -- v -W test math`

**Dependencies:** T1
**Files:** `math/libm/*.v`, `math/libm/README.md`, `math/ops/ops.v`, `math/scalar.v`, tests
**Size:** M (split by function family if a session runs out: exp/log/pow, trig, the rest)

### T2a: `Vec2T` and `BVec2`

**Description:** The full glam 0.33 API of `Vec2`, `DVec2`, `IVec2`, `UVec2` and `BVec2` as one generic plus aliases: constructors, constants, operators, scalar methods, float-only and integer-only methods (rejected at compile time on the wrong type), the spec's swizzles, `with_*`, `extend`.

**Acceptance criteria:**
- [x] Every public glam method of `Vec2`, `DVec2`, `IVec2`, `UVec2`, `BVec2` exists, or is listed in the README as excluded with the reason (feature Bevy disables); checked by script against glam's sources
- [x] glam's `tests/vec2.rs` cases for f32, f64, i32 and u32 ported (same names, same values; reference-operator, `should_panic`, Hash and Debug cases listed as not ported)
- [x] Integer-only and float-only methods fail to compile on the other kind (one negative-compile test each, plus `neg` on `UVec2`)

**Verification:**
- [x] `v -W test math` (macOS and the Linux container)

**Dependencies:** T1b
**Files:** `math/vec2.v`, `math/bvec.v`, `math/vec2_test.v`, `math/README.md`
**Size:** M

### T2b: `Vec3T` and `BVec3`

**Description:** As T2a for `Vec3`, `DVec3`, `IVec3`, `UVec3`, `BVec3`, including `cross`, `any_orthogonal_vector`, `any_orthonormal_pair`, `truncate`.

**Acceptance criteria:**
- [x] Full glam API, or listed exclusions
- [x] glam's `tests/vec3.rs` cases for the four element types ported

**Verification:**
- [x] `v -W test math`

**Dependencies:** T2a
**Files:** `math/vec3.v`, `math/bvec.v`, `math/vec3_test.v`
**Size:** M

### T2c: `Vec4T` and `BVec4`

**Description:** As T2a for `DVec4`, `IVec4`, `UVec4`, `BVec4`, and the scalar f32 `Vec4T[f32]` that T4a's SIMD `Vec4` builds on.

**Acceptance criteria:**
- [x] Full glam API, or listed exclusions
- [x] glam's `tests/vec4.rs` cases for f64, i32 and u32 ported (f32 runs against the SIMD `Vec4` in T4a)

**Verification:**
- [x] `v -W test math`

**Dependencies:** T2b
**Files:** `math/vec4.v`, `math/bvec.v`, `math/vec4_test.v`
**Size:** M

### T3a: `Mat2T` and `Mat3T`

**Description:** Column-major `Mat2T[T]` (`DMat2`) and `Mat3T[T]` (`Mat3`, `DMat3`) with glam's API: construction from columns, angles, scale, quaternions; transpose, determinant, inverse, `mul_vec*`, `mul_mat*`, `transform_point2` / `transform_vector2`.

**Acceptance criteria:**
- [x] Full glam API for `DMat2`, `Mat3`, `DMat3`, or listed exclusions
- [x] glam's `tests/mat2.rs` (f64) and `tests/mat3.rs` (f32, f64) cases ported

**Verification:**
- [x] `v -W test math`

**Dependencies:** T2c
**Files:** `math/mat2.v`, `math/mat3.v`, `math/mat2_test.v`, `math/mat3_test.v`
**Size:** M

### T3b: `Mat4T` and projections

**Description:** `Mat4T[T]` (`DMat4`, and the scalar base for `Mat4`) with glam's API, including `look_at_rh/lh`, `perspective_*`, `orthographic_*`, `to_scale_rotation_translation`, `project_point3`.

**Acceptance criteria:**
- [x] Full glam API for `DMat4`, or listed exclusions
- [x] glam's `tests/mat4.rs` (f64) and `tests/camera.rs` cases ported

**Verification:**
- [x] `v -W test math`

**Dependencies:** T3a
**Files:** `math/mat4.v`, `math/mat4_test.v`, `math/camera/camera.v`, `math/camera/camera_test.v` (glam 0.33's `camera` module, which replaces the deprecated `Mat4` projection constructors and which Bevy re-exports as `bevy_math::proj`)
**Size:** M

### T3c: `QuatT` and `EulerRot`

**Description:** `QuatT[T]` (`DQuat`, scalar base for `Quat`) and `EulerRot` with glam's API: axis-angle, rotation arcs, Euler conversions for all orders, `slerp`, `lerp`, `mul_vec3`, `angle_between`, `rotate_towards`.

**Acceptance criteria:**
- [x] Full glam API for `DQuat` and `EulerRot`, or listed exclusions
- [x] glam's `tests/quat.rs` (f64) and `tests/euler.rs` cases ported

**Verification:**
- [x] `v -W test math`

**Dependencies:** T3b
**Files:** `math/quat.v`, `math/euler.v`, `math/quat_test.v`, `math/euler_test.v`
**Size:** M

### T3d: `Affine2T` and `Affine3T`

**Description:** `Affine2T[T]` (`DAffine2`) and `Affine3T[T]` (`Affine3`, `DAffine3`) with glam's API.

**Acceptance criteria:**
- [x] Full glam API, or listed exclusions
- [x] glam's `tests/affine2.rs` and `tests/affine3.rs` cases for these types ported

**Verification:**
- [x] `v -W test math`

**Dependencies:** T3c
**Files:** `math/affine2.v`, `math/affine3.v`, `math/affine2_test.v`, `math/affine3_test.v`
**Size:** M

## Checkpoint A: generic families

- [x] After T1: numbers and decision reviewed with you before T2a
- [x] After T3d: every scalar type passes glam's tests for the element types that apply (table in `math/README.md`)

---

## Part B: SIMD types and Bevy's additions

### T4a: `Vec3A`, `Vec4`, `BVec3A`, `BVec4A` (pure V, glam layout)

**Description:** The SIMD-layout vector types as concrete 16-byte-aligned structs with glam's layout and full API, in plain V written so the C compiler vectorises it (Principle 7).

**Acceptance criteria:**
- [x] `sizeof` and alignment match glam (16 bytes, 16-byte aligned) and are pinned by a test
- [x] Full glam API, or listed exclusions; conversions to and from `Vec3` / `Vec4T`
- [x] glam's `tests/vec3.rs` (`Vec3A`) and `tests/vec4.rs` (f32) cases pass

**Verification:**
- [x] `v -W test math`

**Dependencies:** T3d
**Files:** `math/vec3a.v`, `math/vec4_f32.v`, `math/bvec_a.v`, `math/vec3a_test.v`
**Size:** M

### T4b: `Quat`, `Mat2`, `Mat3A`, `Mat4` (pure V, glam layout)

**Description:** The aligned f32 quaternion and matrix types in plain V, matrices as columns of 4-vectors (glam-style, measured as fast as hand-written NEON).

**Acceptance criteria:**
- [x] Layout pinned by tests; full glam API, or listed exclusions
- [x] glam's f32 cases of `quat.rs`, `mat2.rs`, `mat3.rs` (`Mat3A`), `mat4.rs`, `camera.rs` pass

**Verification:**
- [x] `v -W test math`

**Dependencies:** T4a
**Files:** `math/quat_f32.v`, `math/mat2_f32.v`, `math/mat3a.v`, `math/mat4_f32.v`, `math/quat_f32_test.v`, `math/mat2_f32_test.v`, `math/mat3a_test.v`, `math/mat4_f32_test.v`
**Size:** M

### T4c: `Affine2`, `Affine3A` (pure V, glam layout)

**Acceptance criteria:**
- [x] Layout pinned; full glam API, or listed exclusions
- [x] glam's f32 cases of `affine2.rs` and `affine3.rs` (`Affine3A`) pass

**Verification:**
- [x] `v -W test math`

**Dependencies:** T4b
**Files:** `math/affine2_f32.v`, `math/affine3a.v`, `math/affine2_f32_test.v`, `math/affine3a_test.v`
**Size:** S

### T5a: Register-instruction assembly with fallbacks; amd64 container

**Description:** `raw` inline assembly for the single register instructions where hardware beats any V code: square root (`fsqrt` on arm64, `sqrtss`/`sqrtsd` on amd64) and fused multiply-add on arm64 (`fmadd`). Each has the pure-V libm fallback, chosen with `-d volery_scalar_math`, on other targets, and under tcc (`$if tinyc`). `tools/linux.vsh --amd64` runs the Linux container under amd64 emulation.

**Acceptance criteria:**
- [x] Assembly and fallback give bit-identical results over the libm tests and a sweep of inputs, on arm64 and amd64 (amd64: `asm_test.v` under Rosetta; NaN sign/payload differences counted, as in Rust's `libm`)
- [x] All `math` tests pass with and without assembly (macOS, Linux arm64 and Linux amd64)
- [x] A benchmark shows each assembly path faster than its fallback; otherwise it is removed (all kept; numbers in `math/README.md`)

**Verification:**
- [x] `v -W test math`; `v -W -d volery_scalar_math test math`; `v run tools/linux.vsh -- v -W test math`; `v run tools/linux.vsh --amd64 -- v -W test math`

**amd64 container (2026-11-11):** OrbStack's DNS fails inside `docker build`, so the `-amd64` image was built by hand: the Dockerfile's steps in a container started with `--dns 1.1.1.1`, committed under the tag `tools/linux.vsh --amd64` expects. V's `make` fetches the latest `vlang/vc`, which no longer compiles on x86-64 glibc (`struct pollfd` redefinition), so V was bootstrapped from vc `aaf7a08c` (the last before the pin) instead; CI's Linux V build now pins that commit (`VC_COMMIT` in `ci.yml`, Phase 1 wrap-up; the same steps built V in an arm64 `docker build` that day). The Docker container itself was removed on 2026-11-12: Linux runs in CI only. The run found one test fault: `explog_test.v`'s checksum hashed NaN bits, whose sign is the hardware's; it now canonicalises NaNs, and every non-NaN result matches across architectures.

**Dependencies:** T4c
**Files:** `math/libm/asm_arm64.v`, `math/libm/asm_amd64.v`, `tools/linux.vsh`, `math/README.md`
**Size:** M

### T5b: `math` benchmarks, assembly kernels only where measured, and the no-assembly check step

**Acceptance criteria:**
- [x] The spec §6 benchmark set in `math/README.md`: each SIMD-layout operation in plain V, with the generated code checked for vector instructions; any assembly kernel only with a measured win over plain V (`Aabb3d` slab test pending `shape`, T8b; no kernel needed)
- [x] `tools/check.vsh` runs `math` (and later `shape`) tests a second time with `-d volery_scalar_math`

**Verification:**
- [x] `v run tools/bench.vsh math`; `v run tools/check.vsh` shows the no-assembly step

**Dependencies:** T5a
**Files:** `math/bench/*.v`, `tools/bench.vsh`, `tools/check.vsh`, `math/README.md`
**Size:** M

### T6a: `Dir*`, `Rot2`, `FloatOrd`, `FloatExt`, `ops`

**Description:** Bevy's direction types with their error kinds, debug length checks and `fast_renormalize`; `Rot2`; `FloatOrd`; `FloatExt`; `StableInterpolate` methods.

**Acceptance criteria:**
- [x] Bevy's tests in `direction.rs` (13), `rotation2d.rs` (13), `float_ord.rs` (4), `common_traits.rs` (3) ported
- [x] `dir3(v) !Dir3` reports `zero`, `infinite` or `nan` as Bevy classifies them

**Verification:**
- [x] `v -W test math`

**Dependencies:** T5b
**Files:** `math/direction.v`, `math/rotation2d.v`, `math/float_ord.v`, `math/common.v`, tests
**Size:** M

### T6b: `Isometry*`, rects, compass, aspect ratio, `smooth_nudge`, projections, `Affine3` packing

**Acceptance criteria:**
- [x] Bevy's tests in `isometry.rs` (12), `rects/rect.rs` (7), `rects/irect.rs` (5), `rects/urect.rs` (5), `compass.rs` (20) ported, plus `aspect_ratio` and `Affine3` packing tests of our own
- [x] All 82 `bevy_math` tests pass with and without assembly

**Verification:**
- [x] `v -W test math`; `-d volery_scalar_math`; `tools/linux.vsh` arm64
- [x] `tools/linux.vsh --amd64` (2026-11-12, in the hand-built amd64 image, see T5a; CI's Linux job is amd64 too)

**Dependencies:** T6a
**Files:** `math/isometry.v`, `math/rect.v`, `math/compass.v`, `math/aspect_ratio.v`, `math/affine3_ext.v`, `math/proj/proj.v`, `math/dproj/dproj.v` (submodules over `volery.math.camera`, which imports `math`), tests
**Size:** M

## Checkpoint B: `math` done (gate A1)

- [x] glam's, `bevy_math`'s and libm's tests pass with and without assembly, on arm64 (macOS, Linux) and amd64 (Linux)
- [x] Benchmark table in `math/README.md`; every assembly path faster than its pure-V fallback, or removed
- [x] Review with you (closed at the Phase 1 wrap-up, 2026-11-12)

---

## Part C: `log`, `time`, `platform`, `utils`

### T14: `log`

**Description:** Spec §3.7: a global logger, targets, filter strings, sinks, spans, `*_once`, `NO_COLOR`, reset for tests.

**Acceptance criteria:**
- [x] Filter parsing follows Bevy's rules: default level, then directives; `RUST_LOG` then `VOLERY_LOG` appended so the environment wins per target; a bad value is reported and ignored
- [x] Spans nest and the stderr sink prints the span path; `warn_once` fires once per call site; `-d volery_log_max_info` removes debug and trace calls
- [x] Installing twice reports an error, does not panic

**Verification:**
- [x] `v -W test log` (tests capture output through a test sink)

**Dependencies:** T1
**Files:** `log/log.v`, `log/filter.v`, `log/sink.v`, `log/span.v`, `log/log_test.v`
**Size:** M

### T15: `time`

**Description:** Spec §3.8: `Time[T]` with `Real`, `Virtual`, `Fixed`; `Timer`, `TimerMode`, `Stopwatch`; `TimeUpdateStrategy`.

**Acceptance criteria:**
- [x] Bevy's tests in `time.rs` (6), `real.rs` (3), `virt.rs` (7), `fixed.rs` (3), `timer.rs` (9) ported
- [x] One test per behaviour row in spec §3.8 (first delta 0, `max_delta` clamp, pause and speed, 64 Hz fixed with overstep, hourly wrap, repeating timer overflow)
- [x] `Timer` and `Stopwatch` hold no references (`isreftype` false)

**Verification:**
- [x] `v -W test time`

**Dependencies:** T1
**Files:** `time/time.v`, `time/real.v`, `time/virt.v`, `time/fixed.v`, `time/timer.v` (+ tests)
**Size:** M

### T16: `platform` and `utils`

**Acceptance criteria:**
- [x] `Instant`, `preferences_dir()` with Bevy's per-OS rules (Linux test `empty_is_not_absolute` ported), `Hashed[T]`, `fixed_hash`
- [x] `utils.once` (first call per key true, thread-safe), `AtomicId` (unique, increasing)

**Verification:**
- [x] `v -W test platform utils`

**Dependencies:** T1
**Files:** `platform/*.v`, `utils/*.v` (+ tests)
**Size:** M

## Checkpoint C: Phase 2 prerequisites (gates A1, A3)

- [x] Tests pass; every `Time` behaviour row in spec §3.8 has a test
- [x] Review with you; Phase 2's spec can start from here (closed at the Phase 1 wrap-up, 2026-11-12)

---

## Part D: `shape`, `curve`, `color`

### T7a: `shape` 2D primitives, measurements, polygon simplicity, inset

**Acceptance criteria:**
- [x] The 2D primitives of `dim2.rs` with their methods, `Measured2d`, `Inset`, `is_polygon_simple` (Shamos–Hoey)
- [x] Bevy's tests in `dim2.rs` (22), `polygon.rs` (2) and `inset` ported

**Verification:**
- [x] `v -W test shape`

**Dependencies:** T6b
**Files:** `shape/dim2.v`, `shape/polygon.v`, `shape/inset.v`, `shape/dim2_test.v`
**Size:** M

### T7b: `shape` 3D primitives and measurements

**Acceptance criteria:**
- [x] The 3D primitives of `dim3.rs`, `Measured3d`, `Extrusion[T]`, `Ray2d` / `Ray3d`
- [x] Bevy's tests in `dim3.rs` (16) and `ray.rs` (2) ported

**Verification:**
- [x] `v -W test shape`

**Dependencies:** T7a
**Files:** `shape/dim3.v`, `shape/ray.v`, `shape/dim3_test.v`
**Size:** M

### T8a: 2D bounding volumes and casts

**Acceptance criteria:**
- [x] `Aabb2d`, `BoundingCircle`, `aabb_2d` / `bounding_circle` for every 2D primitive, `RayCast2d`, `AabbCast2d`, `BoundingCircleCast`
- [x] Bevy's tests in `bounded2d/mod.rs` (24), `bounded2d/primitive_impls.rs` (16), `raycast2d.rs` (8) ported

**Verification:**
- [x] `v -W test shape`

**Dependencies:** T7b
**Files:** `shape/bounded2d.v`, `shape/bounded2d_impls.v`, `shape/raycast2d.v`, tests
**Size:** M

### T8b: 3D bounding volumes, casts, `ViewFrustum`, `HalfSpace`

**Acceptance criteria:**
- [x] `Aabb3d` on `Vec3A`, `BoundingSphere`, bounds for every 3D primitive and extrusion, `RayCast3d` with NaN-ignoring min/max, sphere casts, `ViewFrustum`, `HalfSpace`
- [x] Bevy's tests in `bounded3d/mod.rs` (24), `bounded3d/primitive_impls.rs` (13), `bounded3d/extrusion.rs` (10), `raycast3d.rs` (8), `view_frustum.rs` (4), `half_space.rs` (1) ported, with and without assembly

**Verification:**
- [x] `v -W test shape`; `v -W -d volery_scalar_math test shape`

**Dependencies:** T8a
**Files:** `shape/bounded3d.v`, `shape/bounded3d_impls.v`, `shape/raycast3d.v`, `shape/frustum.v`, tests
**Size:** M

### T9: `shape` sampling

**Acceptance criteria:**
- [x] `sample_interior` / `sample_boundary` for each primitive Bevy samples, over vlib `rand.PRNG`; `UniformMeshSampler` with a Walker alias table
- [x] Bevy's tests in `sampling/shape_sampling.rs` (2) ported, plus distribution checks of our own

**Verification:**
- [x] `v -W test shape`

**Dependencies:** T8b
**Files:** `shape/sampling.v`, `shape/mesh_sampling.v`, `shape/sampling_test.v`
**Size:** S

### T10a: `curve` intervals, the `Curve` interface and adaptors

**Acceptance criteria:**
- [x] `Interval`, `Curve[T]`, `sample` / `sample_clamped`, and the adaptors of `adaptors.rs`
- [x] Bevy's tests in `interval.rs` (8) and `lib.rs` (12 of 17; `linear_curve`, `easing_curves_step` and `easing_curves_quadratic` need `EasingCurve` and move to T10b, `resampling` and `uneven_resampling` need the sample curves and move to T11b) ported

**Verification:**
- [x] `v -W test curve`

**Dependencies:** T6b
**Files:** `curve/interval.v`, `curve/curve.v`, `curve/adaptors.v`, tests
**Size:** M

### T10b: easing

**Acceptance criteria:**
- [x] `lib.rs`'s `linear_curve`, `easing_curves_step` and `easing_curves_quadratic` ported (carried from T10a)
- [x] `EaseFunction` (39 variants), `EasingCurve`, `JumpAt`, easing for every type Bevy eases (shortest-path `Quat`, `Dir3` through rotation arcs)
- [x] Bevy's 12 tests in `easing.rs` ported, including `ease_functions_zero_to_one` and `ease_function_inout_deciles`

**Verification:**
- [x] `v -W test curve`

**Dependencies:** T10a
**Files:** `curve/easing.v`, `curve/easing_test.v`
**Size:** S

### T11a: cubic and rational splines

**Acceptance criteria:**
- [x] Bezier, Hermite, cardinal (Catmull-Rom), B-spline, NURBS, linear; `CubicSegment[P]` with precomputed coefficients; `CubicCurve`, `RationalCurve`; Newton–Raphson `ease` with Bevy's limits
- [x] Bevy's 7 tests in `cubic_splines/mod.rs` ported

**Verification:**
- [x] `v -W test curve`

**Dependencies:** T10b
**Files:** `curve/cubic.v`, `curve/rational.v`, `curve/cubic_test.v`
**Size:** M

### T11b: sample curves and cores

**Acceptance criteria:**
- [x] `lib.rs`'s `resampling` and `uneven_resampling` ported, and `CurveResampleExt` (carried from T10a)
- [x] `EvenCore`, `UnevenCore`, `ChunkedUnevenCore`, `SampleCurve`, `SampleAutoCurve`, `UnevenSampleCurve`, `UnevenSampleAutoCurve`, resampling
- [x] Bevy's tests in `cores.rs` (3) and `sample_curves.rs` (3) ported; all 50 in-scope `bevy_curve` tests pass

**Verification:**
- [x] `v -W test curve`

**Dependencies:** T11a
**Files:** `curve/cores.v`, `curve/sample_curves.v`, tests
**Size:** M

### T12a: `color` RGB-family spaces, `Xyza` and the fixture

**Acceptance criteria:**
- [x] `Srgba`, `LinearRgba`, `Hsla`, `Hsva`, `Hwba`, `Xyza` with Bevy's conversion routes, sRGB transfer passing values ≤ 0 through, u8 packing
- [x] `test_colors.rs` ported as a V fixture; Bevy's tests in `srgba.rs` (4), `linear_rgba.rs` (4), `hsla.rs` (5), `hsva.rs` (2), `hwba.rs` (2), `xyza.rs` (2) ported

**Verification:**
- [x] `v -W test color`

**Dependencies:** T6b
**Files:** `color/srgba.v`, `color/linear_rgba.v`, `color/hsx.v`, `color/xyza.v`, `color/test_colors.v` (+ tests)
**Size:** M

### T12b: `color` Lab, LCH and Ok* spaces and the `Color` sum type

**Acceptance criteria:**
- [x] `Laba`, `Lcha`, `Oklaba`, `Oklcha`, `Okhsla`, `Okhsva`, `Okhwba`; the `Color` sum type with conversions to every space along Bevy's routes
- [x] Bevy's tests in `laba.rs` (2), `lcha.rs` (3), `oklaba.rs` (3), `oklcha.rs` (3), `okhsla.rs` (4), `okhsva.rs` (4), `okhwba.rs` (5) ported; fixture round trips pass for every space

**Verification:**
- [x] `v -W test color`

**Dependencies:** T12a
**Files:** `color/lab.v`, `color/oklab.v`, `color/okhsx.v`, `color/okcolor_convert.v`, `color/routes.v` (generated from Bevy's conversion routes), `color/color.v` (+ tests)
**Size:** M

### T13a: `color` operations, ranges, gradients, primaries

**Acceptance criteria:**
- [x] Mix (in `self`'s space), hue along the shortest arc, alpha, luminance (no clamping), gray, saturation, Euclidean distance, `ColorRange`, gradients, `primaries` (BT709, BT2020, Display P3, ACEScg)
- [x] Bevy's tests in `color_ops.rs` (3), `color_range.rs` (1), `color_gradient.rs` (1), `interpolate.rs` (1), `primaries.rs` (5) ported

**Verification:**
- [x] `v -W test color`

**Dependencies:** T12b
**Files:** `color/range.v`, `color/gradient.v`, `color/primaries.v` (+ tests; the operations were already methods from T12a/T12b, so there is no `ops.v`)
**Size:** M

### T13b: `color` palettes and hex

**Acceptance criteria:**
- [x] `css` (132), `tailwind` (242), `basic` (16) constants; `Srgba.hex` parse and format
- [x] All 54 `bevy_color` tests pass

**Verification:**
- [x] `v -W test color`; a script count of palette constants against Bevy's sources

**Dependencies:** T13a
**Files:** `color/palettes/css/css.v`, `color/palettes/tailwind/tailwind.v`, `color/palettes/basic/basic.v` (one directory per V module; hex was complete in T12a's `srgba.v`)
**Size:** M

## Checkpoint D: gate A2

- [x] All in-scope `bevy_shape` (152), `bevy_curve` (50) and `bevy_color` (54 + fixture) tests pass (macOS; Linux arm64 with and without assembly)
- [x] Review with you (closed at the Phase 1 wrap-up, 2026-11-12)

---

## Part E: report

### T17: Checks and report

**Acceptance criteria:**
- [x] `check.vsh` runs `math` and `shape` tests without assembly too; green locally, in the Linux container (arm64, amd64) and in CI ([CI run 43179380253](https://github.com/struckchure/volery/actions/runs/43179380253) on `033d993`)
- [x] Each module's README carries its parity notes, divergences and (for `math`) benchmark table
- [x] Spec §6 gates A1–A5 ticked with links; roadmap Phase 1 notes and `docs/modules.md` updated

**Verification:**
- [x] Review with you (closed at the Phase 1 wrap-up, 2026-11-12)

**Dependencies:** all
**Files:** `tools/check.vsh`, module READMEs, `docs/phases/phase-01-foundation-libraries.md`, `roadmap.md`, `docs/modules.md`
**Size:** M

## Phase 1 exit

- [x] Gates A1–A5 ticked in the spec with links to results
- [x] Roadmap and `docs/modules.md` updated; review with you (Phase 1 closed 2026-11-12)
