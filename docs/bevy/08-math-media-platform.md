# 08 — Maths, media, input and platform

> **Status:** research notes · 2026-11-08 · for Phases 1, 5, 10, 12 and decisions D2, D12
> **Source:** Bevy v0.20.1 (`git describe` = `v0.20.1`, commit a0577b5, "Release 0.20.1"), read-only checkout at `.ref/bevy`. All paths below are relative to that checkout.
> **V:** V 0.5.2 c300164 at `~/v`. Claims about V were checked with small programs in `/tmp/volery-vcheck-media/` unless marked **(unverified)**.
> **Third party:** rodio 0.22.2 source read from the local cargo registry (`~/.cargo/registry/src/*/rodio-0.22.2`). SDL3 and cgltf claims are from memory, because neither is installed here; they are marked **(unverified)**.

Crates covered: `bevy_math`, `bevy_shape`, `bevy_curve`, `bevy_color`, `bevy_animation`, `bevy_audio`, `bevy_gltf`, `bevy_input`, `bevy_window`, `bevy_winit`, `bevy_gilrs`, `bevy_clipboard`, `bevy_camera_controller`, `bevy_dev_tools`, `bevy_android`.

**Baseline note.** `_release-content/migration-guides/bevy_shape.md` (PR 25302) and `bevy_curve.md` (PR 25380) describe the split of `bevy_shape` and `bevy_curve` out of `bevy_math`. `release-notes/bevy_color_primaries.md` (PR 25393) and `migration-guides/bevy_color_hdr_clamps.md` (PR 25394) describe colour changes. All four are already in the v0.20.1 tree (the crates and `crates/bevy_color/src/primaries.rs` exist), so this document treats them as baseline. Whether 0.20.0 already had them is **(unverified)**. `_release-content` may describe changes made after 0.20.

---

## 0. Top findings

1. **Maths is now three crates.** `bevy_math` keeps glam plus `Dir*`, `Rot2`, `Isometry*`, `Rect`, `FloatOrd` and `ops`. Primitives, bounding volumes and ray casts moved to `bevy_shape`. `Curve`, splines and easing moved to `bevy_curve`. glam is built with `f64` enabled (`crates/bevy_math/Cargo.toml:13`), and `bevy_camera_controller`'s pan-orbit camera uses `DVec2`, `DQuat` and `DAffine3`, so Volery needs f64 types too. The spec lists only f32, integer and bool types.
2. **Bevy's animation evaluator is a stack machine over a cached post-order graph.** Clip nodes push samples; Blend and Add nodes fold them into a running weighted average (`interpolate(acc, v, w/Σw)`); the result is committed per target (`crates/bevy_animation/src/animation_curves.rs:464-561`). It is fast because of per-target pruned subgraphs and per-worker reusable evaluators. The polymorphism (`Box<dyn AnimationCurve>`, `TypeId`-keyed evaluators, `Reflect`) is Rust-shaped. In V this maps to generic `Evaluator[T]` over a closed set of value types plus comptime-generated field setters (verified in V).
3. **`bevy_audio` is a thin layer over rodio 0.22.** rodio provides per-sink source chains, a linear-interpolation resampler, `speed` implemented as resampling (so it changes pitch), control changes polled every 5 ms, and a two-ear inverse-square "spatial" model with no HRTF and no Doppler. Volery must build all of this on sokol_audio's raw callback. sokol_audio works from V: the callback ran at 48 kHz, stereo, with the default 2048-frame buffer (about 43 ms). rodio has a downmix bug that Bevy users inherit (§6.6).
4. **sokol_app falls well short of D2 parity.** Of the 62 window, input and platform items in §15, V's vendored sokol_app fully covers about 22 and partly covers 13. It misses multiple windows, monitors, runtime window properties (position, resizable, level, theme, visibility, present mode), Confined grab, mouse back/forward buttons, scroll units, IME, gestures, gamepads and image clipboard. Gamepads need SDL3 (or another library) whatever D2 decides. V's copy of `sokol_app.h` is patched (`__v_` fields, an X11-only present-on-demand mode and a Wayland backend), which also affects D3.
5. **V's operator rule works for glam's shape, with two surprises.** Same-type binary operators work, and `+=` and `*=` are derived from them. `==` and `<` can be overloaded. Mixed-type operators (`Vec3 * f32`) are rejected. Unary `-v` **cannot** be overloaded, so a `neg()` method is needed. An operator may return a different type (`Vec3 * Vec3 -> f32` compiled), which should be banned by convention. `@[aligned: 16]` gives a 16-byte `Vec3A`. NEON intrinsics work through C interop under `-prod`. V's `math.vec` (generic, f64 `distance`, no matrices or quaternions) and `math.easing` (f64, easings.net formulas) differ from glam and from `bevy_curve` easing, so they cannot be reused for parity.

---

## 1. bevy_math

### 1.1 Purpose and public surface
- `#![forbid(unsafe_code)]`, `#![no_std]` (`crates/bevy_math/src/lib.rs:1,15`). Re-exports all of glam (`lib.rs:81` `pub use glam::prelude::*`) plus the right-handed DirectX-style projection modules `proj`/`dproj` (`lib.rs:50-51`).
- glam 0.33.2 features: `f64`, `i32`, `u32`, `bytemuck` (`Cargo.toml:13-18`). Optional features: `serialize`, `approx`, `mint`, `libm`, `nostd-libm`, `glam_assert`, `debug_glam_assert`, `rand` (`Cargo.toml` `[features]`). `std` and `rand` are on by default.
- Prelude (`lib.rs:64-79`): constructors `vec2..vec4`, `ivec*`, `uvec*`, `bvec*`, `mat2..mat4`, `quat`; types `Vec2/3/3A/4`, `IVec*`, `UVec*`, `BVec*`, `Mat2/3/3A/4`, `Quat`, `EulerRot`, `Dir2/3/3A`, `Isometry2d/3d`, `Rect/IRect/URect`, `Rot2`, `FloatExt`, `StableInterpolate`, the swizzle traits, and `FromRng`.
- Own modules: `common_traits` (`VectorSpace` :31, `ScalarField` :118, `Sum<V,W>` :160, `NormedVectorSpace` :246, `StableInterpolate` :426, `HasTangent`/`WithDerivative` :669-693), `direction` (`Dir2` :93, `Dir3` :409, `Dir3A` :812, `Dir4` ~:1183), `rotation2d` (`Rot2` :52), `isometry` (`Isometry3d` :375), `affine3` (`Affine3Ext`: GPU packing as a transposed 3x4 matrix), `mat3` (`reflection_matrix` :21), `ops`, `float_ord` (:29), `rects/` (`Rect{min,max: Vec2}` `rect.rs:28`), `compass` (`CompassQuadrant` :32, `CompassOctant` :139), `aspect_ratio` (:17), `sampling/standard.rs` (`FromRng` :42).

### 1.2 Internals
- **Directions.** `DirN(VecN)` is a newtype whose invariant is unit length. `new()` returns `InvalidDirectionError::{Zero, Infinite, NaN}`, classified by the length (`direction.rs:20-45`). `new_unchecked` runs `assert_is_normalized` in debug builds: it warns when |len²−1| > 2e-4 and panics above 2e-2 (`direction.rs:55-75`). `fast_renormalize` does one Taylor step: `v * (0.5 * (3 - len²))` (`direction.rs:286-291`). `Dir3::slerp` is built on `Quat` (:649).
- **Rot2** stores `cos`, `sin` (a unit complex number) (`rotation2d.rs:52-61`). `nlerp` lerps the components, then `try_normalize`, and falls back to `self` for opposite angles at s=0.5 (`:424-434`). `slerp = self * Rot2::radians(angle_to(end) * s)` (`:462`).
- **Isometry3d** is `{rotation: Quat, translation: Vec3A}` (`isometry.rs:375-380`), so it is SIMD-aligned. It implements `Mul<Isometry3d>`, `Mul<Vec3>`, `Mul<Vec3A>` and `Mul<Dir3>` (`:504-534`).
- **`ops`** routes every transcendental with unspecified precision through either `std` or `libm` (`ops.rs:22`, `:236`, `:451`). The `libm` feature makes results **cross-platform deterministic**. `FloatPow` (`squared`, `cubed`) is exported. A clippy lint forbids using `f32::sin` and friends directly elsewhere in the crate (`ops.rs:1-21`).
- **FloatOrd** gives a total order and hash: NaN == NaN, and ±0 hash the same (`float_ord.rs:70-90`).
- **StableInterpolate** requires interpolation that is stable under subdivision (slerp yes; `Quat::lerp` and `Rot2::nlerp` no; `common_traits.rs:400-426`). `smooth_nudge(target, decay, dt) = interpolate_stable(target, 1 - exp(-decay*dt))` (`:469-471`) is the frame-rate-independent smoothing used by the camera controllers.

### 1.3 Hot paths
- All work is glam: SIMD on `Vec3A`, `Vec4`, `Quat`, `Mat3A`, `Mat4` and `Affine3A` (SSE2/NEON/wasm simd128). `Vec3` is scalar (12 bytes). Bevy picks `Vec3A` for hot data (`Aabb3d`, `Isometry3d`, `Dir3A`, ray casts).
- `#[inline]` everywhere; `const fn` constructors and constants (`Dir2::X`, `CARDINALS`, `ALL_NEIGHBORS`).
- `Affine3Ext::to_transpose` packs transforms for GPU upload in a 48-byte form (`affine3.rs`).

### 1.4 Rust-shaped mechanisms → V

| Bevy | Why in Rust | V replacement |
|---|---|---|
| `VectorSpace`/`NormedVectorSpace`/`ScalarField` trait bounds (`Mul<Scalar>`, `Neg`, `const ZERO`) | Generic numeric code needs trait bounds | No trait. Generic functions use comptime `$if T is f32 {..} $else $if T is Vec3 {..}` plus duck-typed methods (`a.lerp(b,t)`); verified in `ops.v` |
| `impl Mul<f32> for Dir3`, `Mul<Vec3> for Quat` | Mixed-type operator traits | Methods: `d.scale(s)`, `q.mul_vec3(v)`, `m.mul_vec4(v)`, `iso.transform_point(p)` |
| `impl Neg for Dir3` | Operator trait | `neg()` method. V refuses unary `-` on structs (verified: "operator `-` can only be used with numeric types") |
| `derive(Reflect, Serialize, PartialEq, Debug)` | No runtime reflection | Plain structs; V comptime reflection; `==` is auto-derived for structs |
| `Result<Dir3, InvalidDirectionError>` | Error enum | `!Dir3` with an `IError` that carries the kind |
| `#[cfg(feature = "libm")]` re-exports | Cargo features | `$if volery_libm ? { C libm (bundled) } $else { C math.h }` |
| `FromRng`/`Distribution` (rand 0.10) | rand ecosystem | A `Rng` interface or a concrete PCG struct in `engine.math.sampling` |
| `debug_assertions` normalisation checks | Build profile | `$if debug { ... }` |

### 1.5 V-way optimisation
- Plain structs with glam layout: `Vec3` 12 B, `Vec3A`/`Vec4`/`Quat` 16 B, a `Mat4` of four `Vec4` 64 B (verified `sizeof`). Uploads are plain `memcpy`.
- Scalar by default, written so the C compiler auto-vectorises under `-prod`. Hand-written intrinsics only after measurement, selected with `$if arm64`/`$if amd64` (verified: `vaddq_f32` through `#include <arm_neon.h>` under `-prod`).
- Use `math.sqrtf`, `math.sinf` and `math.cosf` (f32 C wrappers exist in `vlib/math/sqrt.c.v:14` and `sin.c.v:25,31`). Avoid the f64 defaults in hot loops.
- Do not build on `vlib/math/vec`: it is generic `Vec3[T]` with `distance()` returning f64 and `magnitude()` that early-outs on zero (`vlib/math/vec/vec3.v:225`), and it has no matrices or quaternions. `gg.m4.Mat4` is a `union{e [16]f32; f [4][4]f32}` with its own conventions.

### 1.6 Parity-critical behaviour and tests
- Must match: `Dir::new` error classes; the `fast_renormalize` formula; `Rot2::nlerp` fallback; `FloatOrd` NaN ordering and hash; glam's NaN-ignoring `min`/`max` (ray casts depend on it, §2.2); `smooth_nudge`; the `Affine3` GPU packing.
- `bevy_math` has 82 `#[test]`s (direction, rotation2d, isometry, float_ord, rects, compass, aspect_ratio). Port all of them. glam's own test vectors are the reference for core types.

---

## 2. bevy_shape (new crate; not in spec)

### 2.1 Surface
- Marker traits `Primitive2d`/`Primitive3d` (`crates/bevy_shape/src/lib.rs:53`), `WindingOrder` (:65), `Measured2d{perimeter, area}` (:78), `Measured3d{area, volume}` (:87), `Inset` (`inset.rs:11`), `ToRing`.
- 2D primitives (`dim2.rs`): `Circle` :35, `Arc2d` :123, `CircularSector` :291, `CircularSegment` :443, `Ellipse` :810, `Annulus` :962, `Rhombus` :1062, `Plane2d` :1198, `Line2d` :1240, `Segment2d` :1261, `Polyline2d` :1572, `Triangle2d` :1633, `Rectangle` :1808, `Polygon{vertices: Vec<Vec2>}` :1900, `ConvexPolygon` :1956, `RegularPolygon` :2042, `Capsule2d` :2190, `Ring<P>` :2258.
- 3D primitives (`dim3.rs`): `Sphere` :30, `Plane3d` :103, `InfinitePlane3d` :187, `Line3d` :364, `Segment3d` :384, `Polyline3d` :631, `Cuboid` :691, `Cylinder` :784, `Capsule3d` :863, `Cone` :934, `ConicalFrustum` :1017, `Torus` :1131 (+`TorusKind`), `Triangle3d` :1243, `Tetrahedron` :1440, `Extrusion<T>` :1546.
- Other: `Ray2d`/`Ray3d` (`ray.rs:21,78`, with `intersect_plane`), `HalfSpace` (`half_space.rs:43`), `ViewFrustum` (`view_frustum.rs:26`, `from_clip_from_world` :43, `corners` :73), `is_polygon_simple` (Shamos–Hoey sweep, O(n log n), `polygon.rs:256-259`).
- Bounding: `BoundingVolume` (`bounding/mod.rs:13`, with associated `Translation`/`Rotation`/`HalfSize` types), `IntersectsVolume<V>` (:104), `Bounded2d{aabb_2d, bounding_circle}` (`bounded2d/mod.rs:27`), `Aabb2d` :47, `BoundingCircle` :478, `Aabb3d{min,max: Vec3A}` (`bounded3d/mod.rs:55`), `BoundingSphere`, `BoundedExtrusion` (`bounded3d/extrusion.rs`), `RayCast2d/3d`, `AabbCast2d/3d`, `BoundingCircleCast`/`BoundingSphereCast` (`raycast3d.rs:14,111,156`).
- Sampling (`rand` feature): `ShapeSample{type Output; sample_interior; sample_boundary}` (`sampling/shape_sampling.rs:54`) and `UniformMeshSampler` (`sampling/mesh_sampling.rs:30`), which uses a Walker alias table weighted by triangle area (`WeightedAliasIndex`, :20-47).

### 2.2 Internals and hot paths
- `RayCast3d::aabb_intersection_at` (`raycast3d.rs:50-73`) is a branch-free slab test on `Vec3A`. It picks min/max per axis with `select(signum>0)`, multiplies by the precomputed `direction_recip`, and relies on **glam's `max_element`/`min_element` ignoring NaN** for axes parallel to the ray (comment at :61-64). A V port must use `fmaxf`/`fminf` semantics, not `a > b ? a : b`, or zero-direction axes break.
- `sphere_intersection_at` (:76) projects onto the ray and needs no square root until a hit.
- `Polygon`/`Polyline` are heap `Vec`s (behind the `alloc` feature); `arrayvec` is used for small fixed buffers.

### 2.3 Rust-shaped → V

| Bevy | V |
|---|---|
| `Primitive2d` marker trait, `Bounded2d`/`Measured2d` impl per primitive | Methods on each struct (`fn (c Circle) aabb_2d(iso Isometry2d) Aabb2d`). A `Primitive2d` sum type only where heterogeneous storage is needed (gizmos, meshing dispatch) |
| `BoundingVolume` associated types, `impl Into<Self::HalfSize>` arguments | Concrete methods per volume type; one overload name per argument type (`grow_vec`, `grow_f`) |
| `IntersectsVolume<Volume>` generic trait | `intersects_aabb`, `intersects_circle` methods |
| `ShapeSample` associated `Output` | Methods returning `Vec2`/`Vec3` directly; a generic `[R]` rng parameter |
| `Extrusion<T: Primitive2d>` generic | `Extrusion[T]` V generic struct, with methods using comptime `$if T is Circle` |

### 2.4 V-way, parity and tests
- Keep `Aabb3d` on `Vec3A` (aligned 16) so the slab test can be vectorised. Batch BVH or culling loops over `[]Aabb3d` can use SoA later.
- 152 tests (bounded2d/3d, raycast2d/3d, dim2/dim3 measurements, polygon simplicity, inset, frustum). Port them all; they are pure maths.

---

## 3. bevy_curve (new crate; not in spec)

### 3.1 Surface
- `Curve<T>{domain() Interval; sample_unchecked(t) T; sample(t) Option<T>; sample_clamped(t) T}` (`crates/bevy_curve/src/lib.rs:359-389`). There is a blanket impl for any `Deref<Target: Curve>` (:391).
- `CurveExt` (:416): `sample_iter*`, `map`, `reparametrize`, `reparametrize_linear` (:526), `reparametrize_by_curve`, `graph`, `zip`, `chain` (:606), `chain_continue`, `reverse`, `repeat`, `forever`, `ping_pong` (:705), `by_ref`. `CurveResampleExt` (:819): `resample`, `resample_auto`, `resample_uneven`, `resample_uneven_auto`.
- Adaptors (`adaptors.rs`): `ConstantCurve` :47, `FunctionCurve` :90, `MapCurve` :192, `ReparamCurve` :289, `LinearReparamCurve` :384, `CurveReparamCurve` :420, `GraphCurve` :454, `ZipCurve` :485, `ChainCurve` :527, `ReverseCurve` :578, `RepeatCurve` :620, `ForeverCurve` :680, `PingPongCurve` :735, `ContinuationCurve` :790.
- Sample curves (`sample_curves.rs`): `SampleCurve<T,I>` :30 (with an explicit interpolation fn), `SampleAutoCurve` :140, `UnevenSampleCurve` :190, `UnevenSampleAutoCurve` :315 (interpolates with `StableInterpolate`).
- Cores (`cores.rs`): `InterpolationDatum{Exact, LeftTail, RightTail, Between(i,j,s)}` :26, `EvenCore` :123, `UnevenCore` :327, `ChunkedUnevenCore{times, values}` :468 (several values per keyframe, used for morph weights).
- Splines (`cubic_splines/mod.rs`): `CubicBezier` :55, `CubicHermite` :146, `CubicCardinalSpline` (Catmull-Rom = tension 0.5) :275, `CubicBSpline` :438, `CubicNurbs` :616, `LinearSpline` :842, generators `CubicGenerator`/`CyclicCubicGenerator`/`RationalGenerator` (:918, :930, :1313), output `CubicSegment{coeff:[P;4]}` :953, `CubicCurve` :1175, `RationalSegment` :1336, `RationalCurve` :1476.
- Easing (`easing.rs`): `Ease` trait (:92), `EasingCurve<T>{start,end,ease_fn}` (:335), `JumpAt` (:385), and `EaseFunction` (:473) with **39 variants**: Linear; Quadratic/Cubic/Quartic/Quintic In/Out/InOut; SmoothStep In/Out/(InOut); SmootherStep In/Out/(InOut); Sine, Circular, Exponential, Elastic, Back and Bounce In/Out/InOut; `Steps(usize, JumpAt)`; `Elastic(f32)`. There is also one unit struct curve per variant (`LinearCurve` … `BounceInOutCurve`, :713-1004).
- `derivatives/` (`SampleDerivative`, `CurveWithDerivative`, wrappers) and `iterable.rs` (`IterableCurve`, used for "wide" multi-value curves).

### 3.2 Internals and hot paths
- **Uneven lookup** is a binary search over `times` (`cores.rs:675-693`, `binary_search_by(partial_cmp)`). **Even lookup** is O(1) `floor((t-start)/step)` (`cores.rs:239-260`).
- `CubicSegment::position` evaluates `a + (b + (c + d·t)·t)·t` from **precomputed polynomial coefficients**: generators multiply the control points by a characteristic matrix once (`:961`, `:999`). `CubicCurve::segment` is O(1) because segments have unit parameter length: `i = floor(t)` (`:1283-1290`). `RationalCurve::segment` is a **linear scan** over knot spans (`:1585-1599`).
- `CubicSegment::new_bezier_easing` and `ease(time)` solve x(t)=time with **Newton–Raphson** (`MAX_ERROR 1e-5`, `MAX_ITERS 8`, `:1066-1160`).
- `Ease for Quat` takes the **shortest path** (negates `end` if the dot product is < 0) and then uses axis-angle times s (`easing.rs:140-150`). `Dir3` eases through `Quat::from_rotation_arc` (:158).
- `ExponentialIn` is **rescaled to hit exactly 0 and 1**: `exp2(10t − log2(1023)) − 1/1023` (`easing.rs:1243-1251`). This differs from easings.net and from V's `math.easing.in_expo` (`2^(10x−10)` with a zero special case, `vlib/math/easing/easing.v:133`). Back uses c=1.70158 (:1262-1282); Elastic uses the easings.net constants (:1286-1302).

### 3.3 Rust-shaped → V

| Bevy | Why | V |
|---|---|---|
| `Curve<T>` trait + ~15 adaptor generic structs (`MapCurve<S,T,C,F>`) with closures | Zero-cost combinators via monomorphisation | `interface Curve[T] { domain() Interval; sample_unchecked(t f32) T }` (verified: generic interface works). Adaptors become structs holding a `Curve[T]` and an `fn (T) U`. For animation hot paths use concrete keyframe types, not adaptor chains |
| `impl<D: Deref<Target=C>> Curve for D` | Smart-pointer ergonomics | Not needed: V interfaces box implicitly |
| `Ease` trait with `impl Curve<Self>` return | Associated return type | `ease[T](a T, b T, t f32, f EaseFunction) T` with comptime `$if T is Quat {shortest slerp} ...` |
| `VectorSpace` bound on spline `P` | Generic splines | `CubicSegment[P]`, using methods `add`/`scale` that exist on Vec2/3/3A/4 and f32 (comptime duck typing) |
| `EaseFunction` enum with payload variants | Algebraic enum | V sum type or enum + side fields (`Steps`, `Elastic` carry data). A plain `enum` plus a `params` struct keeps it `Copy`-cheap |
| `Result<_, ChainError/ResamplingError>` | Error model | `!T` |

### 3.4 V-way, parity and tests
- Optimisation beyond Bevy (measure first): keep a per-sampler **last segment index cache** to exploit temporal coherence and skip the binary search in the common case.
- Parity: easing endpoint exactness, the Quat shortest path, cardinal tension, NURBS knot normalisation, Newton iteration limits.
- 61 tests. Easing tests worth porting first: `ease_functions_zero_to_one`, `ease_function_inout_deciles`, `ease_function_midpoints`, `ease_quats`, `ease_isometries_2d/3d`, `jump_at_*`, `unit_structs_match_function` (`easing.rs`). Also the cores tests (`cores.rs:696+`) and the spline tests.

---

## 4. bevy_color

### 4.1 Surface
- Thirteen spaces (`crates/bevy_color/src/lib.rs` docs, `color.rs:57`): `Srgba`, `LinearRgba`, `Hsla`, `Hsva`, `Hwba`, `Laba`, `Lcha`, `Oklaba`, `Oklcha`, `Okhsla`, `Okhsva`, `Okhwba`, `Xyza`. The `Color` enum has a variant per space.
- Traits (`color_ops.rs`): `Luminance` :6, `Mix` :34, `Gray` :47, `Alpha` :60, `Hue` :96, `Saturation` :117, `ColorToComponents` :129, `ColorToPacked` :149. Also `EuclideanDistance` (`color_difference.rs:7`), `ColorRange` (`color_range.rs:10`) and `ColorCurve`/gradient (`color_gradient.rs`).
- `primaries.rs`: `Chromaticity`, `RgbPrimaries` (BT709, BT2020, DISPLAY_P3, ACES_CG) :87, `matrix_to` :143.
- Palettes: `css` (132 consts), `tailwind` (242), `basic` (16).

### 4.2 Internals
- Conversions form a graph: every type has `From` every other type (~150 impls), mostly chained through a neighbour (`Hsla→LinearRgba` via `Hsva` `hsla.rs:339`; `Lcha→Srgba` via `Laba` `lcha.rs:298`; `Oklcha→Srgba` via `Oklaba` `oklcha.rs:373`). The graph is drawn in `docs/diagrams/model_graph.svg` (`lib.rs` doc include).
- sRGB transfer uses `powf` with no lookup table. It **passes through values ≤ 0 unchanged** (`srgba.rs:205-227`), so HDR and negative values survive. As of PR 25394, `with_luminance` no longer clamps (`_release-content/migration-guides/bevy_color_hdr_clamps.md`).
- `Color::mix` converts `other` into `self`'s space and mixes there (`color.rs:1126-1148`). Hue spaces use `lerp_hue` along the shortest arc: `rem_euclid(b−a+180,360)−180` (`color_ops.rs:163-166`).
- Packing to u8 is `round(clamp(v,0,1)*255)` (`linear_rgba.rs:315-321`).
- `impl_componentwise_vector_space!` (`lib.rs:197`) gives `Srgba`, `LinearRgba`, `Laba`, `Oklaba`, `Okhsla` and others `Add`/`Sub`/`Mul<f32>`/`Div<f32>`/`Neg` and `VectorSpace`.

### 4.3 Hot paths
Colours are cold except in UI, sprite and gizmo extraction, where it is `LinearRgba` → `[f32;4]`/`u32` (`as_u32` `linear_rgba.rs:163`). No SIMD.

### 4.4 Rust-shaped → V

| Bevy | V |
|---|---|
| ~150 `From<A> for B` impls | One `to_linear()` and `from_linear()` per type, plus generated `to_<space>()` methods that chain through the same neighbours (keep Bevy's route for bit parity) |
| `impl_componentwise_vector_space!` macro | Same-type `+ -` operators, `scale(f32)`/`div_f(f32)`/`neg()` methods. Generate them with a `build.vsh` template or write them by hand (13 types) |
| `Mix`/`Hue`/`Alpha` traits for generic code | `Color` sum type with `match`; per-type methods |
| `ColorRange<T: Mix>` over `Range<T>` | `ColorRange[T]{start, end T}` with a `mix` method looked up at comptime |

### 4.5 V-way, parity and tests
- Optional `u8 → linear` 256-entry LUT for texture or vertex-colour import. It is exact for u8 input; keep `powf` for f32 input to match Bevy.
- Reference values: `crates/bevy_color/crates/gen_tests/src/main.rs` generates `test_colors.rs` from the `palette` crate (`use palette::{Hsl, Hsv, Hwb, Lab, Lch, LinSrgb, Oklab, Oklch, Srgb, Xyz}`). Port `test_colors.rs` as fixture data.
- 54 tests, including `rgb_to_rgb_round_trip_is_identity`, `test_to_from_srgba`, `test_hue_wrap`, `test_mix_wrap`, `with_luminance_scales_unclamped`, `wide_gamut_chroma_preserved`, `bt709_matrix_matches_crate_srgb_matrix` and `hex_color`.

---

## 5. bevy_animation

### 5.1 Surface
- Assets: `AnimationClip{curves: HashMap<AnimationTargetId, Vec<VariableCurve>>, events, duration}` (`crates/bevy_animation/src/lib.rs:105-161`), where `VariableCurve(Box<dyn AnimationCurve>)` (:81). `AnimationGraph{graph: DiGraph<AnimationGraphNode>, root, mask_groups: HashMap<AnimationTargetId, AnimationMask>}` (`graph.rs:115-131`) is loaded from `.animgraph.ron` (`AnimationGraphAssetLoader` :246; `assets/animation_graphs/Fox.animgraph.ron`).
- Nodes: `AnimationGraphNode{node_type, mask: u64, weight}` (`graph.rs:172`) with `AnimationNodeType::{Clip(Handle), Blend, Add}` (:214). Builders: `add_clip`, `add_clip_with_mask`, `add_blend`, `add_additive_blend`, `add_edge`, `add_target_to_mask_group` and others (:494-776). `AnimationMask = u64` (:490), so there are **at most 64 mask groups**.
- Components: `AnimationPlayer{active_animations: HashMap<AnimationNodeIndex, ActiveAnimation>}` (:748), `AnimationGraphHandle` (`graph.rs:139`), `AnimationTargetId(Uuid)` (:187), `AnimatedBy(Entity)` (:215), `AnimationTransitions` (`transition.rs:33`).
- `ActiveAnimation{weight, repeat, speed, elapsed, seek_time, last_seek_time, completions, just_completed, paused}` (:522). `RepeatAnimation::{Never, Count(u32), Forever}` (:484).
- Curves: `AnimatableProperty` (`animation_curves.rs:190`), `AnimatedField` (:215) built by `animated_field!(Transform::translation)` (:794), `AnimatableCurve<P,C>` (:288), `AnimationCurve` trait (:566), `AnimationCurveEvaluator` trait (:650), `EvaluatorId::{ComponentField(Hashed<(TypeId, usize)>), Type(TypeId)}` (:616). glTF-specific curves (`gltf_curves.rs`): `SteppedKeyframeCurve` :11, `CubicKeyframeCurve` :49, `CubicRotationCurve` :113, `WideLinearKeyframeCurve` :173, `WideSteppedKeyframeCurve` :227, `WideCubicKeyframeCurve` :284. Morph targets use `WeightsCurve<C>` (`morph.rs:21`).
- `Animatable{interpolate(a,b,t); blend(iter BlendInput)}` (`animatable.rs:20`) is implemented for f32/f64, Vec2/3/3A/4, DVec*, `bool`, `Transform`, `Quat`, `Rot2`, and the colours LinearRgba/Laba/Oklaba/Srgba/Xyza (:82-200).
- Events: the `AnimationEvent` trait plus a derive macro (`animation_event.rs:16`, `macros/`), stored as `Arc<dyn Fn(&mut Commands, Entity, time, weight)>` (`lib.rs:128`).

### 5.2 Internals: the frame
Systems in `PostUpdate`, chained, in `AnimationSystems`, before `TransformSystems::Propagate` (`lib.rs:1312-1340`):
1. `thread_animation_graphs` rebuilds `ThreadedAnimationGraph`s on graph or clip asset events (`graph.rs:916`). It caches: the post-order node list with **siblings in descending order** (`graph.rs:300-380`, worked example table); `sorted_edges` with per-node ranges; `computed_masks[node] = parent_mask | node.mask` (`build_from` :1061-1070); and **one pruned subgraph per `AnimationTargetId`**, containing only the nodes whose clips animate that target (`rebuild_target_subgraphs` :1094).
2. `advance_transitions` (`transition.rs:111`) uses a greedy layering: newest transition first; `w_i = current_i * remaining`, `remaining -= w_i`; the main animation gets what is left. Weight declines linearly at `1/duration` per second.
3. `advance_animations` (`lib.rs:1047`) runs `par_iter_mut` over players. For each node it calls `ActiveAnimation::update(dt, clip.duration)` (:576-610): `seek_time += dt*speed`. On over- or under-run it sets `just_completed` and `completions += 1`. If finished it **returns before wrapping**, so `seek_time` stays past the end and sampling clamps. Otherwise it wraps with `%=` (forward) or `+= duration` (reverse). A zero-length clip forces seek 0.
4. `animate_targets` (:1098) runs `par_iter_mut` over **targets**, not players. For each target it walks its pruned subgraph:
   - **Clip** node: skip if weight is 0 or `target_mask & computed_masks[node] != 0`; trigger targeted events; for each curve, fetch or create the evaluator keyed by `EvaluatorId` and `apply` (push `{value, weight = active.weight*node.weight, node}` onto that evaluator's stack, `animation_curves.rs:371-392`).
   - **Blend** node: for each child edge, `blend_all(child)`. `combine` (:464-518) pops the child's stack entry and folds it into the blend register: the first entry initialises it; then `Σw += w` and `acc = interpolate(acc, v, w/Σw)` (a running normalised weighted average). Then `push_blend_register(node.weight, node)`.
   - **Add** node: same, but additive: `acc = blend([{1, acc, add}, {w, v, add}])`. For floats, additive blend is `acc + w*v` (`animatable.rs:32-57`); for Quat it is `slerp(I, v, w) * acc` (:172-197).
   - `commit_all` pops the final value and writes it into the component field through the property accessor (`:416-430`).
5. `trigger_untargeted_animation_events` (:1005). Quirk: it `return`s, not `continue`s, when one player's graph is not loaded, which skips the remaining players that frame.
6. `expire_completed_transitions` (`transition.rs:147`).

**Event window** (`TriggeredEvents::from_animation`, `lib.rs:1463-1533`): events are sorted by time and found with `partition_point`. Forward fires `[last, this)`; reverse fires `(this, last]`; on a loop wrap it fires the tail and head ranges. Only one wrap per frame is handled. A finished clip fires to the end only on the `just_completed` frame.

**Target IDs** (`lib.rs:1365-1378`): blake3 over the namespace UUID `3179f519-d927-4ff2-b596-6fd077023911` (:75), then for each name `len.to_le_bytes() || bytes`; the first 16 bytes go through `uuid::Builder::from_sha1_bytes` (which sets version and variant bits). Serialized `.animgraph.ron` files store `mask_groups` keyed by these ids (`graph.rs:455-456`), so **bit-exact ids are required to load Bevy's graph assets**. V has `crypto.blake3` (`vlib/crypto/blake3`).

**Skinning integration** is outside this crate. `SkinnedMesh`/`SkinnedMeshInverseBindposes`/`SkinnedMeshBounds` are in `crates/bevy_mesh/src/skinning.rs:16,33,88`. Joint palette upload is in `crates/bevy_pbr/src/render/skin.rs` (`MAX_JOINTS = 256` :28, `extract_skins` :272, `prepare_skins` :176). Dynamic AABBs from joint bounds (`DynamicSkinnedMeshBounds`, `update_skinned_mesh_bounds`) are in `crates/bevy_camera/src/visibility/mod.rs:331,596`. Animation only writes joint `Transform`s.

### 5.3 How Bevy makes it fast
- Parallelism over targets (bones), with a per-worker `ThreadLocal<RefCell<AnimationEvaluationState>>`, so evaluator stacks are reused across targets and frames with no allocation (`lib.rs:1108,1150`).
- Pruned per-target subgraphs mean a bone touched by one clip evaluates one node, not the whole graph.
- `AnimationTargetId` hashes with `hi ^ lo` (:189-194). `AnimationCurves` uses `NoOpHash` because ids are already uniform.
- Masks are u64 bitsets, so the test is one AND.
- Evaluators are shared by property, not by curve type: `RotationCurve<A>` and `RotationCurve<B>` share one evaluator (comment at :1270-1278).
- Clips are graph nodes indexed by `NodeIndex<u32>`, and active animations sit in a small HashMap per player.

### 5.4 Rust-shaped → V

| Bevy | Why Rust needs it | V design |
|---|---|---|
| `Box<dyn AnimationCurve>` + `Reflect` + `clone_value` | Type-erased heterogeneous curves in one asset | `VariableCurve` = `{property PropertyRef, data CurveData}`. `CurveData` is a **sum type** of concrete keyframe containers (`Constant[T]`, `Keyframes[T]{times []f32, values []T, interp: step/linear/cubic}`, `WideKeyframes` for morph weights) instantiated for a closed set of `T` (f32, Vec2/3/4, Quat, colours, bool), plus a `CustomCurve` interface escape hatch |
| `AnimatableProperty` + `animated_field!` macro (closure `&mut C -> &mut A`) | Field projection needs a macro | Comptime generic `animated_field[C, V]('translation')` generating a setter `fn (voidptr, V)`. Verified: `$for f in C.fields { $if f.typ is V { if f.name == name { c.$(f.name) = v } } }` works. The component is identified by `typeof[C]().idx` (verified) and the field by comptime index |
| `EvaluatorId::Type(TypeId)` / `(TypeId, usize)` maps of `Box<dyn AnimationCurveEvaluator>` + `downcast_mut` | No generics in trait objects | `Evaluator[T]{stack []El[T]; reg ?(T, f32)}` per value type; key = `(component_idx, field_idx)` ints in a flat map; the sum type `AnyEvaluator` is dispatched by `match` |
| `Animatable` trait (`interpolate`, `blend`) | Trait dispatch per type | `interpolate[T]`/`blend_add[T]` with comptime `$if T is Quat { slerp } $else $if T is bool { step } $else { lerp }` |
| `AnimationEventFn(Arc<dyn Fn(..)>)` + `#[derive(AnimationEvent)]` | Closures need `Arc` for `Send+Sync+Clone` | A V closure `fn (mut Commands, Entity, f32, f32)` in the clip, or event structs triggered through the ECS observer API. No derive |
| `ThreadLocal<RefCell<..>>` | Interior mutability across `par_iter` | A per-worker state array indexed by `engine.tasks` worker id |
| `EntityMutExcept<(AnimationTargetId, AnimatedBy, ..)>` | Borrow checker: write any component except the ones being read | The scheduler gives `animate_targets` an exclusive or "all components" write access set. No aliasing proof needed |
| `petgraph::DiGraph` | Crate reuse | Flat arrays: `nodes []Node`, `children [][]u32`; post-order cache as `[]u32` |
| Uuid/blake3 target id | Stable hashing | Same algorithm with `crypto.blake3` (bit-exact for `.animgraph.ron` parity) |

### 5.5 V-way optimisation
- SoA per value type (`[]Quat` stacks) with no interface calls per sample. Joint `Transform`s are written directly through the setter fn pointer.
- Keep keyframe `times []f32` contiguous. Add a cached-segment hint per (player, curve) to skip binary search (measure first).
- Prefer evaluating per target in parallel, as Bevy does, but batch targets per skeleton per worker for locality.

### 5.6 Parity-critical behaviour and tests
- Running weighted average (order matters: ascending node index, which is why siblings are stored descending); additive semantics; `bool` blend = value of the highest weight (`animatable.rs:119-131`); Quat interpolate = `slerp` (not nlerp).
- `ActiveAnimation::update` wrap rules; event windows; transitions' greedy weights; a single-keyframe glTF channel becomes `ConstantCurve` (§7.2).
- Tests: `test_events_triggers`, `test_events_triggers_looping`, `test_events_triggers_looping_after_seek_to`, `test_multiple_events_triggers`, `test_animation_target_id` (golden UUID), `test_sample_at_time`, the `test_rot2_*` blend tests, the `subgraph_*` pruning tests, and `test_animated_field_tuple_struct_simple_uses` (19 total).

---

## 6. bevy_audio

### 6.1 Backend and surface
- **rodio 0.22** with `playback` + `tracing` (`crates/bevy_audio/Cargo.toml:21-24`), on cpal. Codecs are features (`Cargo.toml:40-49`): `vorbis`→lewton, `wav`→hound, `flac`→claxon, `mp3`, `aac`/`mp4`→symphonia, `symphonia-{flac,vorbis,wav}`. The top-level `audio` feature enables **only vorbis** (`Cargo.toml:164`, `audio = ["bevy_audio", "vorbis"]`); `audio-all-formats` (:167) enables everything.
- `AudioPlugin{global_volume, default_spatial_scale}` (`lib.rs:73`). The `AudioPlaybackSystems` set runs in `PostUpdate` after `TransformSystems::Propagate`, gated on `audio_output_available` (`lib.rs:82-104`).
- Components: `AudioPlayer<Source = AudioSource>(Handle)` (`audio.rs:132`), `PlaybackSettings{mode, volume, speed, paused, muted, spatial, spatial_scale, start_position, duration}` (`audio.rs:17-26`), `PlaybackMode::{Once, Loop, Despawn, Remove}` (:9). `SpatialListener{left_ear_offset, right_ear_offset}` defaults to a gap of **4.0** units on X (`audio.rs:180-196`). `SpatialScale(Vec3)` (:112), `DefaultSpatialScale` (:128), `GlobalVolume` (`volume.rs:10`). `Volume::{Linear, Decibels}` (`volume.rs:36`; `dB = 20·log10|lin|`, `lin = 10^(dB/20)` :127-143; `fade_towards`, percent helpers, `Mul`/`Div`).
- Sinks: `AudioSink{sink: rodio::Player, managed_volume}` (`sinks.rs:139`) and `SpatialAudioSink` (:243). `AudioSinkPlayback`: `volume/set_volume/speed/set_speed/play/pause/toggle_playback/is_paused/position/try_seek/stop/empty/mute/unmute/toggle_mute/is_muted` (`sinks.rs:10-125`). Spatial adds `set_ears_position`, `set_listener_position`, `set_emitter_position` (:338-352).
- Sources: `AudioSource{bytes: Arc<[u8]>}` (`audio_source.rs:8`), decoded **lazily at play time** from the bytes. `Decodable{type Decoder: rodio::Source; decoder()}` (:83). `AddAudioSource::add_audio_source::<T>()` registers the systems per source type (`lib.rs:107-119`). `Pitch{frequency, duration}` is a built-in sine source (`pitch.rs:11`).

### 6.2 Internals and threading
- `AudioOutput{stream: Option<MixerDeviceSink>}` opens the default device once; with no device it warns and audio is disabled (`audio_output.rs:13-31`).
- `play_queued_audio_system` (:84) finds entities with an `AudioPlayer` and **no sink**, whose source asset is loaded. It builds a decoder chain (`skip_duration(start)`, `take_duration(dur)`, `repeat_infinite()` for Loop, :140-180), connects a `Player` or `SpatialPlayer` to the mixer, applies mute, speed, `volume * GlobalVolume` and pause, then inserts the sink component plus a Despawn/Remove marker. **GlobalVolume is applied only when a sink is created**; changing it later does not affect sounds already playing.
- `cleanup_finished_audio` (:284) despawns or strips components when `sink.empty()`.
- `update_emitter_positions` (:331) and `update_listener_positions` (:347) push positions times scale on `Changed<GlobalTransform>`. Only the **first** `SpatialListener` is used; more than one logs a warning (:60-80, :128).
- Threading: rodio mixes on cpal's callback thread. Each `Player` wraps its source as `speed → track_position → pausable → amplify → skippable → stoppable → periodic_access(5 ms)`. The periodic closure copies volume, pause, speed and seek from `Mutex`/atomic controls (`rodio-0.22.2/src/player.rs:121-157`). Controls therefore change in **5 ms steps with no ramp**.
- Mixer: `UniformSourceIterator` converts every source to the device's channels and rate. The sample-rate converter uses **linear interpolation** (`rodio/src/conversions/sample_rate.rs:40`). `speed` changes the reported sample rate, so it **shifts pitch** (tape-style).
- **Spatial model** (`rodio/src/source/spatial.rs:48-60`): per ear, `gain = min(1, 1/dist²) · min(1, ((d_this − d_other)/ear_gap + 1)/4 + 0.5)`. That is inverse-square attenuation clamped at 1, plus a level difference of ±25 % between ears. There is no HRTF, Doppler, occlusion, delay or rolloff curve. The source is first downmixed to mono by `ChannelVolume`, but `rodio/src/source/channel_volume.rs:80` discards the result of `map(|s| s / n)`, so a **stereo source is summed, not averaged**: twice the amplitude.

### 6.3 Hot paths
Everything that matters runs in rodio on the audio thread: per-sample iterator chains (one virtual `next()` per adaptor per sample) and per-source resampling. Bevy-side systems are O(sinks) per frame.

### 6.4 Rust-shaped → V

| Bevy / rodio | Why | V design |
|---|---|---|
| `Decodable` with associated `Decoder: Source + Iterator` | Static dispatch of decoder chains | `interface AudioGenerator { fill(mut out []f32, channels int, rate int) int }` for custom sources (Pitch, procedural). Built-in sources are PCM buffers or streaming decoders behind one struct |
| `AudioPlayer<Source>` generic component + `add_audio_source::<T>` | Generic per-source systems | `AudioPlayer{handle Handle[AudioSource]}` plus `AudioPlayer.generator` variant; one system set |
| Sinks dropped ⇒ sound stops (RAII) | `Drop` | No `Drop` in V. Removing an `AudioSink` component triggers an `on_remove` hook that sends `Stop(voice)` to the mixer |
| `Mutex` controls polled every 5 ms | Shared mutable state across threads | Single-producer/single-consumer command ring (main → audio) plus per-voice atomics (audio → main) |
| `NonSend`/`Resource` `OutputStream` | Not `Send` on some backends | Main-thread-only resource holding the sokol_audio state |
| `Arc<[u8]>` source bytes | Shared ownership | Decoded `[]f32` (or `[]i16`) in GC-free memory owned by the asset store (D11) |

### 6.5 V-way design for the mixer (input to Phase 10)
sokol_audio offers only `stream_cb(buffer &f32, num_frames i32, num_channels i32)` on its own thread, or `push()` from the main thread (V binding: `vlib/sokol/audio/audio.c.v:93-106,131-194`; verified callback mode). Proposed design:
1. **Voice pool**: a fixed `[N]Voice` owned by the audio thread. `Voice{src ptr, frames, channels, src_rate, pos_fixed (u64 32.32 fixed point), step, gain_l, gain_r, target_l, target_r, flags}`. No allocation, locks or GC in the callback. Allocate with `unsafe { malloc }` or `vmemory`, outside GC-scanned memory (D7).
2. **Commands** through an SPSC ring: `Play{voice, buffer, loop, start, duration}`, `SetGain{voice, l, r}`, `SetSpeed`, `Pause`, `Seek`, `Stop`. **Feedback** through per-voice atomics: `position_frames`, `finished`. These back `empty()`, `position()` and the Despawn/Remove cleanup.
3. **Mixing**: for each voice, linear-interpolation resample at `step = src_rate/dev_rate*speed` (matches rodio, including pitch shift). Ramp gains linearly across the callback buffer to avoid zipper noise (an improvement over rodio's 5 ms steps; ramping is not a parity issue). Accumulate into the f32 interleaved output and clamp at the end. The loop is a simple multiply-add that `-prod` auto-vectorises; consider intrinsics only if measured.
4. **Spatial**: compute ear gains on the main thread with rodio's exact formula (§6.2) in `update_emitter/listener_positions`, and send them as targets. Decide whether to reproduce the stereo "sum, not average" quirk. Recommendation: average, and document the divergence.
5. **Decoding**: on the IO pool at load time (D12), decode short clips fully (dr_wav, stb_vorbis `decode_memory`, dr_flac, dr_mp3). Long music streams: a decoder thread fills per-voice ring buffers, and the callback only reads.
6. sokol_audio's default `buffer_frames` is 2048 (verified, about 43 ms at 48 kHz). Request 512–1024 for games.
7. A C-thread callback into V is fine as long as it does not allocate (verified it runs). Whether Boehm GC needs thread registration for that thread if code ever allocates there is **(unverified)**; design so it never allocates.

### 6.6 Parity and tests
- Volume maths (`volume.rs` has most of the 12 tests, e.g. linear↔dB round trips), PlaybackMode lifecycles, `start_position`/`duration` combinations, listener defaults, the spatial formula, global volume applied only at start, speed as pitch.
- `sinks.rs:363-420` `test_audio_sink_playback` (generic over sink types) is a good contract test for `AudioSinkPlayback`.

---

## 7. bevy_gltf

### 7.1 Surface
- `gltf` crate 1.4 with `KHR_lights_punctual`, `KHR_materials_transmission`, `_ior`, `_specular`, `_volume`, `_unlit`, `_emissive_strength`, `KHR_texture_transform`, `extras`, `extensions`, `names`, `utils` (`crates/bevy_gltf/Cargo.toml:47-59`). `KHR_materials_anisotropy` and `KHR_materials_clearcoat` are parsed by Bevy's own code from raw extension JSON (`src/loader/extensions/khr_materials_{anisotropy,clearcoat,specular}.rs`). Texture-feature flags: `pbr_transmission_textures`, `pbr_multi_layer_material_textures`, `pbr_anisotropy_texture`, `pbr_specular_textures`.
- Assets (`assets.rs`): `Gltf{scenes: Vec<Handle<WorldAsset>>, named_scenes, meshes, materials, nodes, skins (each with named_*), default_scene, animations, named_animations, source}` (:18-48), `GltfMesh` :56, `GltfNode` :98, `GltfPrimitive` :164, `GltfSkin` :223, `GltfExtras`/`GltfSceneExtras`/`GltfMeshExtras`/`GltfMaterialExtras` and the `*Name` components (:268-346).
- `GltfMaterial` (`material.rs:14`) is a **renderer-neutral material description**. `bevy_pbr` converts it to `StandardMaterial` (`crates/bevy_pbr/src/gltf.rs:33`) by registering a glTF extension handler. glTF therefore does not depend on PBR.
- Labels (`label.rs:71-93`): `Scene{i}`, `Node{i}`, `Mesh{i}`, `Mesh{m}/Primitive{p}`, `Texture{i}`, `Material{i}` (plus an `(inverted)` suffix when `is_scale_inverted`), `DefaultMaterial`, `Animation{i}`, `Skin{i}`, `Skin{i}/InverseBindMatrices`. Extensions accepted: `gltf`, `glb` (`loader/mod.rs:1195`).
- `GltfLoaderSettings{load_meshes, load_materials (RenderAssetUsages), load_cameras, load_lights, load_animations, include_source, default_sampler, override_sampler, validate, convert_coordinates, skinned_mesh_bounds_policy, mesh_compression}` (`loader/mod.rs:188-223`). `GltfPlugin{default_sampler, convert_coordinates, custom_vertex_attributes, skinned_mesh_bounds_policy (BindPose | Dynamic (default) | NoFrustumCulling), mesh_compression}` (`lib.rs:208-256`).
- `GltfExtensionHandler` (`loader/extensions/mod.rs:62`) has hooks `on_root`, `on_animation`, `on_animations_collected`, `on_texture`, `on_material`, `on_gltf_mesh`, `on_spawn_mesh_and_material`, `on_scene_completed` (call sites `loader/mod.rs:266-1786`). Handlers are stored as `Arc<RwLock<Vec<Box<dyn ErasedGltfExtensionHandler>>>>` and cloned per load (:161, :260).
- `GltfConvertCoordinates{rotate_scene_entity, rotate_meshes}`: glTF is +Z forward, Bevy is −Z forward; cameras and lights are exempt (`convert_coordinates.rs:40-90`).

### 7.2 Internals and hot paths
- Textures decode **in parallel** inside `IoTaskPool::scope` (`loader/mod.rs:646`). Tangent generation runs when needed (:853).
- Animation channels map to curves. Translation, rotation and scale use `animated_field!(Transform::…)` + `AnimatableCurve`. A **single keyframe** becomes `ConstantCurve`. Linear uses `UnevenSampleAutoCurve` (slerp for rotations), Step uses `SteppedKeyframeCurve`, CubicSpline uses `CubicKeyframeCurve` (or `CubicRotationCurve`, renormalised). Morph weights use `WideLinear`/`WideStepped`/`WideCubicKeyframeCurve` + `WeightsCurve` (`loader/mod.rs:440-550`). Cubic glTF tangents are scaled by the keyframe duration in `interpolate_with_cubic_bezier` (`bevy_animation/src/animatable.rs:232`).
- Target ids are built from node name paths (`AnimationTargetId::from_names`) and must match `bevy_animation`'s hashing.

### 7.3 Rust-shaped → V

| Bevy | V |
|---|---|
| `dyn ErasedGltfExtensionHandler` with `async` loader | `interface GltfExtensionHandler` with the same hooks; loader is a blocking fn on the IO pool (D12) |
| `RwLock<Vec<Box<dyn ..>>>` shared handlers | Plain array registered at plugin build; read-only during loads |
| `serde` loader settings, `.meta` | Reflection-based settings struct (Phase 4/13) |
| `gltf` crate typed JSON | cgltf (spec), which parses KHR_materials_{clearcoat, ior, specular, sheen, transmission, volume, emissive_strength, iridescence, anisotropy, dispersion, variants}, KHR_texture_transform, KHR_lights_punctual, KHR_mesh_quantization, EXT_mesh_gpu_instancing, plus Draco/meshopt headers **(unverified)**, so the anisotropy and clearcoat side parsers become unnecessary |

### 7.4 Tests and parity
11 tests: `single_node`, `node_hierarchy_*` (cyclic, missing node), `skin_node`, `reads_buffer_in_custom_asset_source`, `reads_images_in_custom_asset_source`, `image_error_is_an_error`, `partial_loader_settings_use_defaults`. Parity points: label strings (users type them), `Material{i}` inverted-scale variants, default sampler, coordinate conversion and target-id paths.

---

## 8. bevy_input

### 8.1 Surface
- `ButtonInput<T>{pressed, just_pressed, just_released: HashSet<T>}` (`crates/bevy_input/src/button_input.rs:125-132`) with `press` (adds to `just_pressed` only if newly pressed, :149-154), `release` (:172-177), `release_all`, `any_/all_` queries, `clear_just_*`, `reset`, `reset_all`, `clear`, `get_*` iterators. `Axis<T>` (`axis.rs`).
- Keyboard: `KeyboardInput{key_code, logical_key, state, text: Option<SmolStr>, repeat, window}` (`keyboard.rs:111-140`); `KeyCode` has 195 variants (:275), `Key` (logical) 309 (:816), plus `NativeKeyCode`/`NativeKey`. Both `ButtonInput<KeyCode>` and `ButtonInput<Key>` exist. `KeyboardFocusLost`.
- Mouse: `MouseButton::{Left, Right, Middle, Back, Forward, Other(u16)}` (`mouse.rs:76`), `MouseButtonInput`, `MouseMotion`, `MouseWheel{unit: Line|Pixel, x, y}`, `AccumulatedMouseMotion` (:264), `AccumulatedMouseScroll` (:285), `MouseScrollPixelsPerLine` (default 100, :165).
- Touch: `TouchInput{phase, position, window, force: Option<ForceTouch>, id}` (`touch.rs:53`), `ForceTouch::{Calibrated{force, max_possible_force, altitude_angle}, Normalized}` (:81), `Touches{pressed, just_pressed, just_released, just_canceled}` (:249).
- Gestures: `PinchGesture(f32)`, `RotationGesture(f32)`, `DoubleTapGesture`, `PanGesture(Vec2)` (`gestures.rs:33-92`). **macOS and iOS only**; iOS needs `Window::recognize_*`.
- Gamepad: `Gamepad{vendor_id, product_id, digital: ButtonInput<GamepadButton>, analog: Axis<GamepadInput>}` (`gamepad.rs:376`) with `left_stick`, `right_stick`, `dpad` (:418-434). `GamepadButton` has 19 named buttons + `Other(u32)` (:581); `GamepadAxis` has 6 + `Other` (:675). `GamepadSettings` (:744), `ButtonSettings{press 0.75, release 0.65}` (:828-840), `AxisSettings{livezone ±1.0, deadzone ±0.05, threshold 0.01}` (:992-1015), `ButtonAxisSettings` (:1420). Raw → processed messages: `RawGamepadEvent`/`RawGamepadAxisChangedEvent`/`RawGamepadButtonChangedEvent` → `GamepadEvent`/`GamepadConnectionEvent`/`GamepadButtonStateChangedEvent`/`GamepadButtonChangedEvent`/`GamepadAxisChangedEvent`. Rumble: `GamepadRumbleRequest`, `GamepadRumbleIntensity{strong_motor, weak_motor}` (:1696-1800).
- `common_conditions.rs`: `input_toggle_active`, `input_pressed`, `input_just_pressed`, `input_just_released`.

### 8.2 Internals
- All systems run in `PreUpdate` in `InputSystems` (`lib.rs` `impl Plugin for InputPlugin`). `keyboard_input_system` clears both button sets (`bypass_change_detection`), applies events, and on `KeyboardFocusLost` calls `release_all` **only for `KeyCode`, not for `Key`** (`keyboard.rs:170-204`).
- `accumulate_mouse_scroll_system` sums deltas and takes the **last** event's unit, even when units are mixed (`mouse.rs:343-357`).
- `touch_screen_input_system` clears the `just_*` maps, copies `previous_position`/`previous_force` for pressed touches, and processes events (`touch.rs:435-459`).
- `gamepad_event_processing_system` (`gamepad.rs:1589`): clears digital, applies `AxisSettings::filter` (deadzone/livezone clamp, threshold vs the old value, then linear remap into [−1,0] or [0,1], :1270-1330) and button hysteresis (press ≥ 0.75, release ≤ 0.65). It **stores the raw value** in `Gamepad.analog` but **emits the scaled value** in events. `gamepad_connection_system` spawns or despawns `Gamepad` entities (:1511).

### 8.3 Hot paths, Rust-shaped → V, V-way
- Hash sets per frame are cheap at human input rates; parity is about semantics.
- V: `ButtonInput[T]` generic. For `KeyCode`, `MouseButton` and `GamepadButton` (dense enums), store **bitsets** (`[4]u64` covers 195 keys) with comptime specialisation `$if T is KeyCode`. For `Key` (open-ended `Character(String)`), use a small array set.
- `SmolStr` becomes `string`. `Option<ForceTouch>` becomes `?ForceTouch`. Message types are plain structs.
- Tests: 57 in `bevy_input` (button_input, axis, gamepad settings/filters, touch, conditions). Port them all; they are headless.

---

## 9. bevy_window and bevy_winit

### 9.1 bevy_window surface
- `Window` (`crates/bevy_window/src/window.rs:164`), 41 public fields: `present_mode`, `mode`, `position`, `resolution`, `title`, `name`, `composite_alpha_mode`, `resize_constraints`, `resizable`, `enabled_buttons`, `decorations`, `transparent`, `focused`, `window_level`, `canvas`, `fit_canvas_to_parent`, `prevent_default_event_handling`, `internal`, `ime_enabled`, `ime_position`, `window_theme`, `visible`, `skip_taskbar`, `clip_children`, `desired_maximum_frame_latency`, `recognize_{pinch,rotation,doubletap}_gesture`, `recognize_pan_gesture: Option<(u8,u8)>`, `movable_by_window_background`, `fullsize_content_view`, `has_shadow`, `titlebar_{shown,transparent,show_title,show_buttons}`, `borderless_game`, `prefers_home_indicator_hidden`, `prefers_status_bar_hidden`, `preferred_screen_edges_deferring_system_gestures`. Defaults: `resizable: true`, `focused: true`, `visible: true`, `PresentMode::Fifo` (`#[default]`, `window.rs:1243`), 1280×720 physical.
- `WindowMode::{Windowed, BorderlessFullscreen(MonitorSelection), Fullscreen(MonitorSelection, VideoModeSelection)}` (:1338). `MonitorSelection::{Current, Primary, Index, Entity}` (:1151). `PresentMode::{AutoVsync, AutoNoVsync, Fifo, FifoRelaxed, Immediate, Mailbox}` (:1219). `WindowResolution{physical_width, physical_height, scale_factor_override, scale_factor}` (:895). `CursorOptions{visible, grab_mode: None|Confined|Locked, hit_test}` (:752, :1080) is a **separate component**. `WindowLevel`, `WindowTheme`, `EnabledButtons`, `ScreenEdge`, `CompositeAlphaMode`, `WindowPosition`, `PrimaryWindow`, `WindowRef`, `ClosingWindow`, `OnMonitor` (:56-1560).
- Cursor: `CursorIcon::{Custom(CustomCursor), System(SystemCursorIcon)}` (`cursor/mod.rs:48-50`). 34 system icons (`cursor/system_cursor.rs`). `CustomCursor::Image{handle, texture_atlas, flip_x, flip_y, rect, hotspot}` or `Url{url, hotspot}` (web) (`cursor/custom_cursor.rs:21-79`).
- `Monitor{name, physical_width/height, physical_position, refresh_rate_millihertz, scale_factor, video_modes}` (`monitor.rs:34-46`), `VideoMode{physical_size, bit_depth, refresh_rate_millihertz}` (:78).
- Messages (`event.rs`): `WindowResized`, `RequestRedraw`, `WindowCreated`, `WindowCloseRequested`, `WindowClosed`, `WindowClosing`, `WindowDestroyed`, `CursorMoved`, `CursorEntered`, `CursorLeft`, `Ime::{Preedit, Commit, Enabled, Disabled}` (:257-282), `WindowFocused`, `WindowOccluded`, `WindowScaleFactorChanged`, `WindowBackendScaleFactorChanged`, `FileDragAndDrop::{DroppedFile, HoveredFile, HoveredFileCanceled}` (:386-402), `WindowMoved`, `WindowThemeChanged`, `AppLifecycle::{Idle, Running, WillSuspend, Suspended, WillResume}` (:463-473), and the umbrella `WindowEvent` enum.
- `WindowPlugin{primary_window, primary_cursor_options, exit_condition: OnPrimaryClosed|OnAllClosed|DontExit, close_when_requested}` (`lib.rs:74-101`). `RawHandleWrapper` (`raw_handle.rs:52`).

### 9.2 bevy_winit internals
- `winit_runner` (`crates/bevy_winit/src/state.rs:1031`) gives the **event loop control of the app**. `WinitAppRunnerState` implements winit's `ApplicationHandler`. Window, device and user events are **buffered** (`bevy_window_events`, `raw_winit_events`), then `forward_bevy_events` (:920) writes them as ECS messages just before `app.update()` (`run_app_update` :791).
- `redraw_requested` (:532) decides whether to update: `WinitSettings{focused_mode, unfocused_mode}` (`winit_config.rs:6`) chooses an `UpdateMode::{Continuous, Reactive{wait, react_to_device_events, react_to_user_events, react_to_window_events}}` (:87-117). Presets: `game()` (continuous; unfocused reactive_low_power at 60 Hz), `desktop_app()` (5 s / 60 s), `mobile()`. `should_update` (:767) also requires `lifecycle.is_active()`. There are forced updates at startup. On Android, the `RawHandleWrapper` is removed on suspend to destroy the surface (:546-560).
- `reconcile_pending_modifiers` (:815) synthesises releases for modifier keys whose key-up was swallowed (for example by macOS screen-capture overlays).
- Window state is synced **component → OS** in `Last`: `changed_windows` compares against `CachedWindow` (`system.rs:304-323`), then `changed_cursor_options`, `despawn_windows` and `check_keyboard_focus_lost` run, chained (`lib.rs:157-166`). `create_windows` (`system.rs:49`) and `create_monitors` (:185) spawn `Monitor` entities.
- Native windows live in a **thread-local** `WINIT_WINDOWS` (`lib.rs:53`) and are used only on the main thread. `WinitPlugin{run_on_any_thread}` (:66-76). An `EventLoopProxy` delivers `WinitUserEvent::WakeUp` (state.rs:195), which is how other threads wake a reactive loop.
- Custom cursors: image pixels are extracted, flipped or cropped and turned into a winit cursor (`cursor/custom_cursor.rs:42-147`). AccessKit adapters are created per window (`accessibility.rs:135-295`).

### 9.3 Rust-shaped → V
| Bevy | V |
|---|---|
| `thread_local! WINIT_WINDOWS` + `NonSend` | Main-thread-only resource; the backend module owns native handles |
| `ApplicationHandler` trait impl | Backend callbacks (sokol `event_cb`/`frame_cb`, or an SDL3 event pump in our own loop) feeding the same buffer → messages → `app.update()` pipeline |
| `CachedWindow(Window)` diffing via `Changed<Window>` | Same pattern, field-by-field compare generated with `$for f in Window.fields` |
| `RawHandleWrapper` (`raw-window-handle` traits) | `WindowHandles{ns_window, hwnd, x11_window, wl_surface, android_activity voidptr}` |
| `EventLoopProxy` wakeup | `sapp_wake()` (X11 only, V patch) or `SDL_PushEvent` **(unverified)** |

### 9.4 Parity and tests
`state.rs:1119-1353` tests `react_to_resize` and `react_to_scale_factor_change`. Port them as backend-agnostic tests of the message pipeline. Behaviour to preserve: event buffering order, a single update per redraw, `ExitCondition`, `close_when_requested` (a close request despawns the window only if enabled), and `WindowResized` carrying logical size.

---

## 10. bevy_gilrs
- gilrs 0.11 (`crates/bevy_gilrs/Cargo.toml:24`). `gilrs_event_startup_system` (PreStartup) spawns `Gamepad` entities for gamepads already connected. `gilrs_event_system` (PreUpdate, before `InputSystems`) converts gilrs events into `RawGamepad*` messages (`gilrs_system.rs:14,38`). `play_gilrs_rumble` (PostUpdate, `RumbleSystems`) builds `ff::Effect`s per motor with `Replay{play_for: duration}` and drops them at the deadline (`rumble.rs:47-160`; "`ff::Effect` uses RAII, dropping = deactivating", :102). `GilrsGamepads` keeps bidirectional `Entity ↔ GamepadId` maps (`lib.rs:59-80`). Gilrs is not `Send` on wasm, hence `SyncCell` and a thread-local (`lib.rs:40-56`).
- V: the backend (SDL3 gamepad API, or a single-purpose C library) produces the same `RawGamepadEvent` messages, so `bevy_input` processing is reused unchanged. Rumble: `SDL_RumbleGamepad(pad, low, high, ms)` takes a duration natively **(unverified)**, so no RAII effect objects are needed. sokol_app has no gamepad support (§15).

## 11. bevy_clipboard
- `Clipboard` resource (`crates/bevy_clipboard/src/lib.rs:191`): `fetch_text() -> ClipboardRead` (`Ready(Result)` or `Pending`, polled with `poll_result`; it is asynchronous on web, :66-110, :232). `set_text` (:299). With the `image` feature: `fetch_image` and `set_image` (:282, :347, arboard `image-data`). Backend: arboard 3.6 on desktop (`Cargo.toml:13-34`, `wayland` feature), `web-sys` Clipboard on wasm. Other platforms (Android, iOS) fall back to an **in-process `String`** (:196-205). `ClipboardError::{ContentNotAvailable, ClipboardNotSupported, ClipboardOccupied, ConversionFailure, Unknown}` (:362).
- V on sokol_app: text only, and only if `sapp_desc.enable_clipboard` is set and `clipboard_size` gives a fixed buffer. Web paste arrives as a `CLIPBOARD_PASTED` event. There is no image support. The spec's "text only" is therefore a **divergence**: Bevy 0.20 supports images.

## 12. bevy_camera_controller
- `FreeCamera` (`crates/bevy_camera_controller/src/free_camera.rs:78-135`): `sensitivity 0.2`, WASD + E/Q, Shift to run, right mouse to grab, M to toggle grab, Ctrl to snap-reverse, numpad 7/3/1 for axis snaps, `walk_speed 5`, `run_speed 15`, `scroll_factor 0.04879`, `friction 40`, `rotation_speed π/16·60` (:140-160). Velocity decays with `smooth_nudge(ZERO, friction, dt)` (:360-361), and scroll scales speed by `exp(scroll_factor·scroll)` (:311). It reads `Time<Real>`, `AccumulatedMouseMotion/Scroll`, `Touches` and `CursorOptions`.
- `PanCamera` (`pan_camera.rs:53-85`): 2D zoom/pan/rotate with optional keys and `MousePanSettings`.
- `PanOrbitCamera` (`pan_orbit_camera/`): a CAD-style controller written entirely in **f64** (`DVec2`, `DQuat`, `DAffine3`, `DMat4`, `dproj`; `controller/component.rs:11`). The smoothing module is an `Instant`-stamped input queue averaged over a time window (`controller/smoothing.rs:103-170`). Momentum: `speed' = max(0, speed − (damping/256·speed·10 + friction·40)·dt)` (`controller/momentum.rs:43-56`). Extensions: `anchor_indicator`, `dolly_zoom`, `look_to`, `independent_skybox`.
- No tests (0). Port by example parity.

## 13. bevy_dev_tools
- Modules (`crates/bevy_dev_tools/src/`): `fps_overlay` (`FpsOverlayPlugin`, `FpsOverlayConfig`, frame-time graph), `frame_time_graph` (a UI material shader), `diagnostics_overlay` (`DiagnosticsOverlay`, statistics, plane, style), `ci_testing`, `easy_camera`, `easy_screenshot` (screenshot plus screen recording via x264, feature `screenrecording`), `infinite_grid` (`InfiniteGridPlugin`, `InfiniteGridSettings`), `picking_debug`, `render_debug` (`RenderDebugOverlay`, keybindings F1/F2 per `_release-content/.../RenderDebugOverlay_optional_keybindings.md`), `states` (`log_transitions<S>` :10), `inspection`, `schedule_data` (BRP `schedule.graph` export; filtered accesses per `_release-content/.../schedule-data.md`), `world_asset_helpers`.
- CI harness: `CI_TESTING_CONFIG` env var → RON `CiTestingConfig{setup: {fixed_frame_time}, events: [(frame, event)]}` with `Screenshot`, `ScreenshotAndExit`, `NamedScreenshot(String)`, `AppExit`, `Start/StopScreenRecording`, `MoveCamera{..}`, `Custom(String)` (`ci_testing/config.rs:11-63`, `ci_testing/mod.rs:20-50`). Volery's Phase 5 CI harness should read the **same RON format**, so Bevy's own CI configs can be reused.

## 14. bevy_android
Only `pub static ANDROID_APP: OnceLock<AndroidApp>` and a re-export of `android_activity` (`crates/bevy_android/src/lib.rs`). V/sokol: `sapp_android_get_native_activity()` (V binding exists) fills the same role; with SDL3, `SDL_GetAndroidActivity` **(unverified)**.

---

## 15. Input for D2: sokol_app vs SDL3 checklist

sokol_app column: V's vendored `~/v/thirdparty/sokol/sokol_app.h` (patched: `__v_` fields at :2268-2273, X11 present-on-demand at :2402-2418, Wayland backend selected by `SOKOL_WAYLAND`, X11 default at :2605-2618) and the V binding `vlib/sokol/sapp`. Platform table: `sokol_app.h:160-190`. SDL3 column: **all (unverified)**.

| # | Bevy feature (source) | sokol_app (V copy) | SDL3 |
|---|---|---|---|
| 1 | Multiple `Window` entities, `WindowRef` (window.rs:72) | No | Yes |
| 2 | Runtime title (`title`) | Yes: `sapp_set_window_title` (C-declared in the V binding, no pub wrapper) | Yes |
| 3 | `name` / app_id | No | Yes (hint) |
| 4 | Runtime resize via `resolution` | No (size only at start) | Yes |
| 5 | `scale_factor` read | Yes `sapp_dpi_scale` | Yes |
| 6 | `scale_factor_override` | Engine-side only | Engine-side |
| 7 | `WindowScaleFactorChanged` event | No dedicated event | Yes |
| 8 | `position`, `WindowMoved` | No | Yes |
| 9 | `WindowMode::BorderlessFullscreen` | Partial: `sapp_toggle_fullscreen` (one platform-defined kind; no monitor choice) | Yes |
| 10 | `Fullscreen(MonitorSelection, VideoModeSelection)` | No | Yes |
| 11 | `PresentMode` at runtime | Partial: `swap_interval` at start only | Engine-owned swapchain (we set the interval) |
| 12 | `transparent` / `CompositeAlphaMode` | Partial: `alpha` flag, "ignored on some platforms" | Yes |
| 13 | `resize_constraints` | Partial: min only (`__v_` min_width/height) | Yes (min/max) |
| 14 | `resizable` | No (always resizable) | Yes |
| 15 | `enabled_buttons` | No | Partial |
| 16 | `decorations` | Partial: `borderless_window` V patch, start only | Yes |
| 17 | `focused` (request focus) | No | Yes |
| 18 | `window_level` (AlwaysOnTop/Bottom) | No | On-top yes, bottom no |
| 19 | `visible` | No | Yes |
| 20 | `window_theme`, `WindowThemeChanged` | No | Yes |
| 21 | `skip_taskbar`, `clip_children`, `borderless_game`, macOS `titlebar_*`/`has_shadow`/`fullsize_content_view`/`movable_by_window_background` | No | Mostly no |
| 22 | Web `canvas`, `fit_canvas_to_parent`, `prevent_default_event_handling` | Partial: `html5.canvas_selector`, `canvas_resize` (`sapp_structs.c.v:82-83`) | Yes |
| 23 | iOS `prefers_*`, screen edges | No | Partial (hints) |
| 24 | `CursorOptions.visible` | Yes `sapp_show_mouse` | Yes |
| 25 | `CursorGrabMode::Locked` + raw motion | Yes `sapp_lock_mouse`, `mouse_dx/dy` | Yes (relative mode) |
| 26 | `CursorGrabMode::Confined` | No | Yes |
| 27 | `hit_test` (click-through) | No | Partial (hit-test callback) |
| 28 | `SystemCursorIcon` (34) | Partial: 11 cursors (`sokol_app.h:2311-2322`) | Partial: ~20 |
| 29 | `CustomCursor::Image` | Yes: `sapp_bind_mouse_cursor_image` (16 custom slots; C-declared in the V binding) | Yes |
| 30 | `CustomCursor::Url` (web) | No | No |
| 31 | `Monitor` entities, video modes | No | Yes |
| 32 | `WindowResized` | Yes `RESIZED` | Yes |
| 33 | `WindowFocused` | Yes `FOCUSED/UNFOCUSED` | Yes |
| 34 | `WindowOccluded` | Partial: `ICONIFIED/RESTORED` (desktop) | Yes |
| 35 | `WindowCloseRequested` + veto | Yes: `QUIT_REQUESTED` + `sapp_cancel_quit` | Yes |
| 36 | `WindowCreated/Closing/Closed/Destroyed` | Implicit (one window) | Yes |
| 37 | `CursorMoved/Entered/Left` | Yes `MOUSE_MOVE/ENTER/LEAVE` | Yes |
| 38 | `FileDragAndDrop::DroppedFile` | Yes `FILES_DROPPED` (`max_dropped_files`, web async fetch) | Yes |
| 39 | `HoveredFile`, `HoveredFileCanceled` | No | Yes (drop begin/position) |
| 40 | `AppLifecycle` Suspended/Resumed | Partial: mobile only, no `Will*` | Yes |
| 41 | `UpdateMode::Reactive`, low power, `RequestRedraw`, wake from thread | Partial: X11 only (`sapp_set_frame_deadline_cb`, `sapp_wake`, present-on-demand). Elsewhere `frame_cb` runs every vsync | Yes (`SDL_WaitEventTimeout`) |
| 42 | `RawHandleWrapper` for renderer and AccessKit | Yes: NSWindow, HWND, X11 window/display, EGL, Android activity; Wayland handle **(unverified)** | Yes (properties) |
| 43 | sokol_gfx environment and swapchain glue | Yes, built in (`sapp_get_environment/swapchain`) | **We write it** (Metal layer, D3D11 device/swapchain, GL context; roughly sokol_glue plus device setup, size **(unverified)**) |
| 44 | `KeyCode` physical (195) | Partial: `sapp_keycode` (GLFW-style, ~120 keys) | Yes (scancodes ~250) |
| 45 | `Key` logical (309) | Partial: `CHAR` UTF-32 events only; named logical keys must be derived from keycodes (layout-unaware) | Yes (layout-aware keycodes) |
| 46 | `KeyboardInput.text`, `repeat` | Yes: `CHAR` + `key_repeat` (needs merging into one message) | Yes |
| 47 | Modifier state | Yes: `modifiers` on every event | Yes |
| 48 | `MouseButton` L/R/M | Yes | Yes |
| 49 | `MouseButton::Back/Forward/Other` | No (`SAPP_MAX_MOUSEBUTTONS = 3`) | Yes (X1/X2) |
| 50 | `MouseWheel` with `Line`/`Pixel` unit | Partial: floats, no unit | Yes |
| 51 | `TouchInput` phases, id, position | Yes: 4 phases, ≤ 8 points | Yes |
| 52 | `ForceTouch` | No (Android tooltype only) | Yes (pressure) |
| 53 | Pinch/Rotation/DoubleTap/Pan gestures (macOS, iOS) | No | Partial: pinch in 3.4+, others engine-side |
| 54 | IME `Preedit/Commit/Enabled/Disabled`, `ime_position` | No (IME "TODO" in the sokol table) | Yes |
| 55 | On-screen keyboard | Yes `sapp_show_keyboard` (mobile and web) | Yes |
| 56 | Gamepads: connect, buttons, axes, vendor/product | No | Yes (+ mapping DB) |
| 57 | Gamepad rumble | No | Yes |
| 58 | Clipboard text | Yes, fixed buffer, opt-in | Yes |
| 59 | Clipboard image | No | Yes (MIME data) |
| 60 | Window icon | Yes `sapp_set_icon` (not a Bevy `Window` field) | Yes |
| 61 | Wayland | Partial: V-patched backend, opt-in | Yes |
| 62 | Web, iOS, Android | Yes | Yes |

**Verdict.** sokol_app fully covers about 22 of 62 items and partly covers 13. That is enough for the roadmap's Phase 5 acceptance list except `window/window_settings`, which needs `window_level`, `enabled_buttons`, `window_theme`, `visible` and runtime `present_mode`. It also blocks `window/multiple_windows`, `window/monitor_info`, `window/multi_window_text`, `window/low_power` (except on X11), `window/window_drag_move` **(unverified: needs OS drag)**, the three `input/gamepad_*` examples, `tools/gamepad_viewer`, `ui/text/ime_support`, and IME-dependent `EditableText`. Gamepads alone force a second library. **Recommendation:** use SDL3 for window, input, gamepad and clipboard from Phase 5, and keep sokol_gfx. Put `engine.window` behind a narrow backend interface (create/sync window, poll events → messages, handles), so the sokol_app path stays a fallback for web or tiny builds. The cost is writing our own sokol_gfx swapchain glue (item 43).

---

## 16. Input for decisions: audio mixer

See §6.5. Decision points to record (in an audio ADR or in Phase 10's spec):
- **Threading:** use the sokol_audio callback mode (pull), not push mode. Communicate with the main thread only through an SPSC command ring and per-voice atomics. Nothing in the callback allocates or locks. This replaces rodio's `Mutex` controls and `Arc` sources (Rust-shaped) and fits D12 (threads, not async).
- **Parity knobs:** linear resampler (matches rodio), speed as pitch, the spatial formula from rodio `spatial.rs:48-60`, `GlobalVolume` applied only at start, `Volume` dB maths. **Deliberate divergences:** gain ramps instead of 5 ms steps, and averaging (not summing) when downmixing stereo for spatial voices.
- **Decoders:** dr_wav, stb_vorbis, dr_flac, dr_mp3 (the spec's set). Bevy's default feature set is vorbis only, so `.ogg`/`.oga` is the parity minimum. Supporting AAC/MP4 needs symphonia-level work (already in the gap register).
- **Latency:** set `buffer_frames` to 512–1024 at 48 kHz (the default 2048 ≈ 43 ms, verified).

## 17. Input for decisions: math API shape under V's operator rule

Verified on V 0.5.2:
- `fn (a Vec3) + (b Vec3) Vec3` works, and `v += w` and `v *= w` are derived. `==`/`!=` and `<` (with `>` derived, used by `sort`) work. Generic `lerp[T]` with `$if T is f32 {..} $else $if T is Vec3 {..}` works.
- `fn (a Vec3) * (s f32) Vec3` is rejected: "both operands must be the same type". Unary `-v` on a struct is rejected.
- An operator may return another type (`Vec3 * Vec3 -> f32` compiled). Ban this by convention: glam's `Vec3 * Vec3` is component-wise and must stay so.

Proposed shape (`engine.math`):

| glam / Bevy | Volery |
|---|---|
| `a + b`, `a - b`, `a * b`, `a / b` (component-wise, same type) | Same operators |
| `v * 2.0`, `2.0 * v`, `v / s` | `v.scale(2.0)`, `v.div_f(s)`; or `v * Vec3.splat(2.0)` |
| `-v` | `v.neg()` |
| `q * q`, `m * m`, `a * a` (Affine3A), `rot * rot`, `iso * iso` | Same operators (same type) |
| `q * v`, `m * v`, `iso * p`, `Rot2 * Vec2`, `Quat * Dir3` | `q.mul_vec3(v)`, `m.mul_vec4(v)`, `m.transform_point3(p)`, `m.transform_vector3(v)`, `iso.transform_point(p)`, `r.mul_vec2(v)`, `q.mul_dir3(d)` |
| `Dir3 * f32` | `d.scale(s)` returns `Vec3` |
| `Vec3A` (16-B aligned SIMD) | `@[aligned: 16] struct Vec3A` (verified size 16) |
| f64 `DVec*`, `DQuat`, `DMat*`, `DAffine3` | Needed for pan-orbit camera parity. Generate from the f32 sources (`build.vsh` template) rather than generics, so field types stay concrete |
| `ops::*` (`libm` determinism) | `engine.math.ops` wrapping f32 C functions; `-d volery_libm` to link a bundled libm |
| `FloatOrd` | Struct with `<` and `==` operators (verified) |
| Traits `VectorSpace`/`StableInterpolate`/`Ease`/`Animatable` | No traits. Comptime-specialised generic functions over a known set of types |

Choose concrete structs over `math.vec.Vec3[T]` generics: concrete types keep `sizeof` and layout fixed, avoid generic instantiation cost in compile time, and match glam's API names (`length`, `length_squared`, `normalize_or_zero`, `try_normalize`, `lerp`, `dot`, `cross`, `min_element`, `select`).

## 18. Spec and roadmap divergences

1. **New crates.** `bevy_shape` (primitives, bounding, ray casts, sampling) and `bevy_curve` (Curve, adaptors, splines, easing) are separate crates in 0.20.1 (`_release-content/migration-guides/bevy_shape.md`, `bevy_curve.md`). The spec folds them into `engine.math`. Suggest `engine.shape` and `engine.curve` modules, to keep Bevy's import paths recognisable and keep `math` minimal (Phase 1 then splits: math+color in early Phase 1; shape later in Phase 1; curve in Phase 1 or Phase 10).
2. **Colour spaces.** The spec lists 10. 0.20.1 has 13 (adds `Okhsla`, `Okhsva`, `Okhwba`) plus the `primaries` module (`RgbPrimaries`, `matrix_to`) and unclamped `with_luminance`.
3. **Curves.** The spec lists Bezier, B-spline, Hermite, Catmull-Rom and cardinal. Bevy also has `CubicNurbs`, `RationalCurve`, `LinearSpline`, the generic `Curve` trait with 14 adaptors, resampling, derivatives, and 39 easing variants.
4. **f64 maths.** The spec omits `DVec*`, `DQuat`, `DMat*` and `DAffine3`. `bevy_camera_controller` needs them, and glam is built with `f64`.
5. **Clipboard.** The spec says "text plus image" in Windowing but the crate map says "sokol_app clipboard (text only)". Bevy 0.20 has image clipboard (arboard `image-data`) and an async `ClipboardRead` on web.
6. **Gestures.** Bevy has four (`PanGesture` too), macOS and iOS only. The spec lists three.
7. **Audio speed.** Bevy's (rodio's) `speed` is pitch-shifting resampling. The spec's "speed" should say so. Default Bevy audio formats are vorbis only.
8. **glTF.** Bevy emits `GltfMaterial` (renderer-neutral). `bevy_pbr` converts it through a `GltfExtensionHandler`. Scenes are `WorldAsset` (bevy_world_serialization). A public extension-handler API exists (examples `gltf/gltf_extension_animation_graph`, `gltf/gltf_extension_mesh_2d`). The spec's glTF line misses the handler API and `GltfSkinnedMeshBoundsPolicy`.
9. **Dev tools.** The infinite grid lives in `bevy_dev_tools/src/infinite_grid.rs` (the spec lists it under gizmos). System stepping lives in `bevy_ecs` (the spec lists it under dev tools). The CI harness format is RON through `CI_TESTING_CONFIG`; Volery should adopt it. `RenderDebugOverlay` (F1/F2) and `schedule_data` are not in the spec.
10. **Window backend.** The spec says Wayland support needs verifying. V's vendored sokol_app has a V-patched Wayland backend (opt-in) and X11-only reactive-update APIs. The roadmap's Phase 5 acceptance `window/window_settings` is not achievable on sokol_app (§15).
11. **Roadmap operator note.** The roadmap's "Operator traits → methods (Decided)" row should add `neg()`, since unary minus cannot be overloaded, and a ban on non-`Self` operator return types.
12. **Decisions affected.**
    - **D2:** leans SDL3 (§15).
    - **D3:** V's `sokol_app.h` carries `__v_` patches (min size, borderless, native render, present-on-demand, wake, Wayland) that a move to vendored upstream would lose or need to re-apply.
    - **D7:** the audio voice pool and decoded PCM must live outside GC-scanned memory.
    - **D12:** an audio thread plus SPSC ring is a new concurrency pattern to record.
    - **D13:** `typeof[T]().idx` (verified) is the `TypeId` stand-in for animation evaluators.
    - **New ADRs to add:**
      - An animation curve and evaluator representation decision (§5.4).
      - A math f64 and SIMD policy decision (§17).
      - An audio mixer decision (§16).

## 19. Examples (from `Cargo.toml` `[[example]]`)

| Category | Examples |
|---|---|
| math | `bounding_2d`, `cubic_splines`, `custom_primitives`, `random_sampling`, `render_primitives` |
| animation | `animated_mesh`, `animated_mesh_control`, `animated_mesh_events`, `animated_transform`, `animated_ui`, `animation_events`, `animation_graph`, `animation_masks`, `color_animation`, `custom_skinned_mesh`, `eased_motion`, `easing_functions`, `morph_targets` |
| audio | `audio`, `audio_control`, `decodable`, `pitch`, `play_sound_effect`, `soundtrack`, `spatial_audio_2d`, `spatial_audio_3d` |
| input | `char_input_events`, `gamepad_input`, `gamepad_input_events`, `gamepad_rumble`, `keyboard_input`, `keyboard_input_events`, `keyboard_modifiers`, `mouse_grab`, `mouse_input`, `mouse_input_events`, `touch_input`, `touch_input_events` |
| window | `clear_color`, `custom_cursor_image`, `low_power`, `monitor_info`, `multi_window_text`, `multiple_windows`, `persisting_window_settings`, `scale_factor_override`, `screenshot`, `transparent_window`, `window_drag_move`, `window_resizing`, `window_settings` |
| camera | `2d_on_ui`, `2d_screen_shake`, `2d_top_down_camera`, `camera_orbit`, `custom_projection`, `first_person_view_model`, `free_camera_controller`, `pan_camera_controller`, `pan_orbit_camera_cad`, `pan_orbit_camera_minimal`, `pan_orbit_camera_ortho`, `projection_zoom` |
| dev_tools | `fps_overlay`, `infinite_grid`, `schedule_data` |
| gltf | `custom_gltf_vertex_attribute`, `edit_material_on_gltf`, `gltf_extension_animation_graph`, `gltf_extension_mesh_2d`, `gltf_skinned_mesh`, `load_gltf`, `load_gltf_extras`, `query_gltf_primitives`, `update_gltf_scene` |
| related elsewhere | `app/drag_and_drop`, `ui/text/ime_support`, `3d/mesh_ray_cast`, `2d/2d_shapes`, `3d/3d_shapes`, `movement/smooth_follow` (`smooth_nudge`), `tools/gamepad_viewer`, `tools/scene_viewer`, `stress_tests/many_foxes`, `stress_tests/many_morph_targets`, `stress_tests/many_animated_sprites`, `diagnostics/log_diagnostics` |
| mobile | `examples/mobile` is a separate crate (`bevy_mobile_example`, `examples/mobile/Cargo.toml`), with `src/lib.rs` using `#[bevy_main]` (:17) plus Android (`android_example`, `android_example_native`, `android_basic`) and iOS (`bevy_mobile_example.xcodeproj`, `ios-src`) projects |

Phase mapping: math (non-render) → Phase 1; `render_primitives`, `bounding_2d` → Phase 6. Input keyboard/mouse/touch → Phase 5; gamepad → Phase 12 (Phase 5 if D2 = SDL3). Window basics → Phase 5; multi-window, monitor and `low_power` → Phase 12 (Phase 5 if SDL3). Camera controllers → Phase 7. Animation, audio and glTF skin → Phase 10. dev_tools → Phase 13.

## 20. V verification log (`/tmp/volery-vcheck-media/`)

| File | Checked | Result |
|---|---|---|
| `ops.v` | Same-type `+`/`*`/`==`, derived `+=`/`*=`/`!=`, `@[aligned:16]`, `sizeof`, comptime `$if T is` generic lerp, `Quat*Quat` | All work; sizes Vec3 12, Vec3A 16, Vec4 16, Quat 16, Mat4 64 |
| `mixed.v` | `Vec3 * f32` | Rejected: "both operands must be the same type for operator overloading" |
| `unary.v` | `-v` on struct | Rejected: "operator `-` can only be used with numeric types" |
| `lt.v` | `<` overload, `sort(a < b)`, derived `>` | Works |
| `ret.v` | Operator with a different return type | Compiles (`Vec3 * Vec3 -> f32`) |
| `curves.v` | `interface Curve[T]`, sum type with a generic member | Works |
| `field.v` | Comptime field setter by name/type (`c.$(f.name) = v`), field index, `typeof[T]().idx` | Works |
| `simd.v` | NEON `vaddq_f32` via `#include <arm_neon.h>` under `-prod` | Works on darwin/arm64 |
| `aud.v` | `sokol.audio` stream callback (`fn (&f32, i32, i32)` signature) | valid=true, 48000 Hz, 2 ch, buffer_frames 2048, 6 callbacks in 300 ms |
