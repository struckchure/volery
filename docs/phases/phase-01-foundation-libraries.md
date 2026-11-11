# Phase 1 — Foundation libraries

> **Status:** draft for review · 2026-11-11 · Mohammed
> **Roadmap:** [Phase 1](../../roadmap.md#phase-1--foundation-libraries) · **Decisions exercised:** D4 (module layout), D7 (memory), D8 (errors), D20 (maths types and SIMD)
> **Bevy reference:** `docs/bevy/08` §1–4 (math, shape, curve, color), `docs/bevy/03` §4 (time), §9 (log), §11 (platform, utils)
> **Upstream sources:** Bevy 0.20.1 at `.ref/bevy`; glam 0.33.12 at `~/.cargo/registry/src/*/glam-0.33.12` (Bevy requires `^0.33.2`)

## 1. Goal

At the end of Phase 1, Volery has the pure-V libraries every later phase uses, matching Bevy 0.20.1's behaviour and checked against Bevy's and glam's own tests:

- `volery.math` mirrors glam 0.33 as Bevy configures it (f32, f64, i32, u32 and bool types; SIMD on the same eight f32 types as glam) plus Bevy's own `Dir*`, `Rot2`, `Isometry*`, `Rect`, `FloatOrd` and `ops`.
- `volery.shape`, `volery.curve` and `volery.color` port `bevy_shape`, `bevy_curve` and `bevy_color`.
- `volery.log`, `volery.time`, `volery.utils` and `volery.platform` provide logging, clocks and timers, and the small utilities later phases need.

No ECS, App or rendering is involved. Phase 2 wires `time` and `log` into the App; Phase 6 runs the rendering math examples.

## 2. Scope

### In scope

| Module | What | Bevy crate | Bevy tests to port |
|---|---|---|---|
| `math` | glam types (§3.2), `Dir2/3/3A/4`, `Rot2`, `Isometry2d/3d`, `Rect/IRect/URect`, `FloatOrd`, `ops`, `CompassQuadrant/Octant`, `AspectRatio`, `FloatExt`, `smooth_nudge`, `Affine3` GPU packing, right-handed projections | `bevy_math` + glam | 82 (`bevy_math`) + glam's tests for the enabled types (glam has about 700 test cases; some cover integer widths Bevy does not enable) |
| `shape` | 2D and 3D primitives, `Measured2d/3d`, bounding volumes, ray and volume casts, `ViewFrustum`, `HalfSpace`, polygon simplicity, shape sampling, `UniformMeshSampler` | `bevy_shape` | 152 |
| `curve` | `Curve[T]` interface and adaptors, the 39 easing functions and `EasingCurve`, cubic and rational splines, `SampleCurve` / `UnevenSampleCurve` and their cores | `bevy_curve` | 61 |
| `color` | The 13 colour spaces, `Color` sum type, conversions along Bevy's routes, mixing, hue, alpha, luminance, primaries, `css` / `tailwind` / `basic` palettes, hex | `bevy_color` | 54 + the `test_colors.rs` fixture |
| `log` | Levels, targets, filter strings (`RUST_LOG` / `VOLERY_LOG` syntax), sinks, spans, `*_once`, `NO_COLOR` | `bevy_log` | none upstream; our own |
| `time` | `Time[T]` with `Real`, `Virtual`, `Fixed` contexts, `Timer`, `TimerMode`, `Stopwatch`, `TimeUpdateStrategy` (types and update logic only) | `bevy_time` | 33 (the ones that do not need an App) |
| `platform` | Monotonic `Instant`, `preferences_dir`, the hashing helpers later phases need (`Hashed[T]`, fixed-seed hash of bytes) | `bevy_platform` | the `dirs` and `hash` tests |
| `utils` | `once` helpers, `AtomicId` counters | `bevy_utils` | 2 |

### Out of scope

| Item | Where it goes |
|---|---|
| `TimePlugin`, `LogPlugin`, run conditions (`on_timer`), delayed commands, message-update gating | Phase 2 (App) and Phase 3 |
| `Parallel[T]`, `BufferedChannel`, `BloomFilter`, `TypeIdMap`, `AlignedVec` | Phases 2, 3 and 5, with their first user |
| Chrome / Tracy trace sinks | Phase 13 (dev tools); Phase 1 provides the span API they will consume |
| `curve` derivatives and `IterableCurve` ("wide" multi-value curves) | Phase 10, with animation |
| wasm `simd128` backend | Phase 12 (web target) |
| `libm` (cross-platform deterministic transcendentals) | Gap register (Phase 14), as in `docs/features.md` |
| glam's `mint`, `bytemuck`, `serde`, `approx`, `rand` integrations; i8/i16/i64/u8/u16/u64/usize vectors | Not enabled by Bevy |
| Running Bevy's `examples/math/*`: all five render | Phase 6 |

### Rules for this phase

- **Parity first.** Formulas, edge cases and error classes follow Bevy and glam, cited by file and line in comments where the behaviour is not obvious. Divergences are listed in §7 and in each module's README.
- **Tests come from upstream.** Every Bevy test in the scope above is ported, plus glam's tests for each enabled type, with the same input and expected values. Our own tests cover V-specific behaviour.
- **Every pub item has a doc comment** (Phase 0 code style, §3.11).
- **No new C dependencies.** SIMD uses the compiler's own intrinsic headers (`arm_neon.h`, `emmintrin.h`).

## 3. Design

### 3.1 Layout

```
math/      volery.math     glam types, Dir, Rot2, Isometry, Rect, FloatOrd, ops, projections
shape/     volery.shape    primitives, bounding, ray casts, sampling
curve/     volery.curve    Curve, adaptors, easing, splines, sample curves
color/     volery.color    colour spaces, palettes
log/       volery.log
time/      volery.time
platform/  volery.platform
utils/     volery.utils
```

Each module has a `README.md` with its parity notes and divergences, `_test.v` files next to the code, and benchmarks under `<module>/bench/` run by `tools/bench.vsh <module>`. Module names that match vlib (`math`, `log`, `time`) work as verified in Phase 0: inside the repo, `import math` is vlib's and `import volery.math` is ours.

### 3.2 `math`: types

D20 fixes the types. Bevy builds glam 0.33 with `f64`, `i32` and `u32`:

| Family | Types | Storage |
|---|---|---|
| f32, SIMD | `Vec3A`, `Vec4`, `Quat`, `Mat2`, `Mat3A`, `Mat4`, `Affine2`, `Affine3A` | 16-byte aligned (`@[aligned: 16]`); padding as in glam |
| f32, scalar | `Vec2`, `Vec3`, `Mat3`, `Affine3` | Packed (`Vec3` is 12 bytes) |
| f64 | `DVec2`–`DVec4`, `DMat2`–`DMat4`, `DQuat`, `DAffine2`, `DAffine3` | Scalar |
| Integer | `IVec2`–`IVec4`, `UVec2`–`UVec4` | Scalar |
| Bool | `BVec2`–`BVec4`, `BVec3A`, `BVec4A` (masks from SIMD comparisons) | As in glam |

**Generic families with type aliases.** The scalar families are one V generic per shape, named after glam's types through aliases:

```v
pub struct Vec3T[T] {
pub mut:
	x T
	y T
	z T
}

pub type Vec3 = Vec3T[f32]
pub type DVec3 = Vec3T[f64]
pub type IVec3 = Vec3T[i32]
pub type UVec3 = Vec3T[u32]

// Float-only methods reject integer vectors at compile time.
pub fn (v Vec3T[T]) length() T {
	$if T is f32 {
		return math.sqrtf(v.dot(v))
	} $else $if T is f64 {
		return math.sqrt(v.dot(v))
	} $else {
		$compile_error('length is defined for float vectors only')
	}
}
```

Verified on the pinned V (2026-11-11): aliases of generic instances, same-type operators on the generic struct, `$if T is f32` dispatch, and `$compile_error` for a float-only method called on `IVec3`. The SIMD types are separate concrete structs, because their layout and code differ. **T1 benchmarks a generic family against a hand-written concrete type** before the rest is built (D20: "decides per family after a benchmark"); the rule is to keep generics if `-prod` run time is within 5% and the compile cost stays proportionate.

**Constructors and constants are module-level**, as glam's free functions are. V cannot call a static method through a generic alias (`DVec3.new(…)` does not compile, verified), so:

```v
p := math.vec3(1, 2, 3)          // glam: vec3(1., 2., 3.) / Vec3::new
d := math.dvec3(1, 2, 3)
up := math.vec3_y                // glam: Vec3::Y
m := math.mat4_identity          // glam: Mat4::IDENTITY
```

**Operators.** `+ - * / %` between two values of the same type, component-wise as in glam (`Mat4 * Mat4` is the matrix product, as in glam). Everything else is a method, named after glam's existing methods where glam has one:

| glam | Volery |
|---|---|
| `v * 2.0`, `2.0 * v`, `v / 2.0` | `v.mul_scalar(2)`, `v.div_scalar(2)` (also `add_scalar`, `sub_scalar`, `rem_scalar`) |
| `-v` | `v.neg()` (V cannot overload unary minus) |
| `m * v`, `q * v` | `m.mul_vec4(v)`, `q.mul_vec3(v)` (glam already has these methods) |
| `a < b` (component-wise) | `a.cmplt(b)` returning a `BVec` (glam's name; `<` is not overloaded) |
| `v[i]` | `v.get(i)` / `v.set(i, s)`; V cannot overload indexing |

By convention no operator returns a different type than its operands, although V allows it.

**API size.** Each type gets glam 0.33's full public API for that type, minus the excluded integrations (§2). glam's tests for that type are ported with it. Measured on 2026-11-11, Bevy itself calls about 60% of glam's vector method names and 30–40% of its matrix method names, so this is about 1.6× the strict minimum; full parity keeps later ports from stalling on a missing method (Open question 1).

**Swizzles.** Bevy and its examples use 11 swizzles: `xy` (38 uses), `xyz` (25), `xz` (11), `zw` (10), `yx`, `zxy`, `yz`, `yzx`, `xzy`, `zy`, `xw`. Volery provides those on every vector type where they are valid, plus glam's `with_x/y/z/w`, `truncate` and `extend`. Others are added when a port needs them; glam's generated full set (hundreds per type) is not reproduced.

**SIMD.** The eight SIMD types have three implementations, selected at compile time:

| Build | Implementation |
|---|---|
| arm64 | NEON intrinsics (`arm_neon.h`) through C interop |
| amd64 | SSE2 intrinsics (`emmintrin.h`) |
| `-d volery_scalar_math`, or any other target | Plain f32 code; same 16-byte layout, so data and GPU uploads do not change |

Each SIMD operation follows glam's own NEON or SSE2 implementation for that operation (`src/f32/neon/*.rs`, `src/f32/sse2/*.rs`), so results match glam bit for bit where glam's do across its backends. Fields stay plain `f32` (`v.x` is an ordinary field); operations load registers internally.

**Integer arithmetic** wraps on overflow in every build, matching glam in Rust release builds (Rust debug builds panic). glam's `wrapping_*`, `saturating_*` and `checked_*` methods are provided.

**Transcendentals** go through one internal `ops` file, as in `bevy_math::ops`: `math.sinf` / `cosf` / `sqrtf` and friends from C's `math.h` for f32, never the f64 versions in f32 code.

### 3.3 `math`: Bevy additions

- **`Dir2`, `Dir3`, `Dir3A`, `Dir4`**: wrappers over a unit vector. `dir3(v) !Dir3` fails with an error carrying Bevy's kind (`zero`, `infinite`, `nan`, classified from the length as in `direction.rs:20-45`). `dir3_unchecked` checks the length in debug builds: warn when |len²−1| > 2e-4, panic above 2e-2. `fast_renormalize` is `v * (0.5 * (3 − len²))`.
- **`Rot2`** stores `cos` and `sin`; `nlerp` falls back to `self` when the angles are opposite at s = 0.5; `slerp` follows `rotation2d.rs:462`.
- **`Isometry2d`, `Isometry3d`** (`rotation Quat`, `translation Vec3A`), with `mul`, `transform_point`, `inverse`.
- **`FloatOrd`**: total order and hash; NaN equals NaN, ±0 hash the same.
- **`StableInterpolate` and `smooth_nudge`** as methods on the types that implement them in Bevy (no trait; comptime duck typing in generic code, as Phase 0 used).
- **`Rect`, `IRect`, `URect`**, `CompassQuadrant`, `CompassOctant`, `AspectRatio`, `FloatExt` (`lerp`, `inverse_lerp`, `remap` on f32).
- **Projections**: glam's right-handed perspective and orthographic constructors and Bevy's `proj`/`dproj` helpers; `Affine3` packing for the GPU (`to_transpose`).

### 3.4 `shape`

Each primitive is a struct with methods, not a trait implementation: `fn (c Circle) aabb_2d(iso Isometry2d) Aabb2d`, `fn (c Circle) area() f32`. A `Primitive2d` / `Primitive3d` sum type exists only where heterogeneous lists need it (gizmos and meshing later). `Aabb3d` stays on `Vec3A`. The slab test in `RayCast3d::aabb_intersection_at` uses NaN-ignoring `fmaxf` / `fminf`, as glam's `max_element` does (`raycast3d.rs:61-64`); `a > b ? a : b` would break rays parallel to an axis. `Polygon` and `Polyline` hold V arrays. Sampling takes vlib's `rand.PRNG` interface (`mut rng rand.PRNG`), so any vlib generator works; exact random sequences differ from Rust's `rand` (the tests check distributions, as Bevy's do).

### 3.5 `curve`

`pub interface Curve[T] { domain() Interval; sample_unchecked(t f32) T }` with `sample` (returning `?T`) and `sample_clamped` as functions over it. Adaptors (`map`, `reparametrize`, `chain`, `reverse`, `repeat`, `ping_pong`, …) are structs holding a `Curve[T]` and, where needed, an `fn`. `EaseFunction` is an enum plus a parameter struct for the two variants that carry data (`Steps`, `Elastic`). Formulas match Bevy, including `ExponentialIn`'s rescaling to hit exactly 0 and 1, and the shortest-path `Quat` ease. Cubic segments store precomputed polynomial coefficients and evaluate with Horner's rule; `CubicSegment::ease` uses Newton–Raphson with Bevy's limits (1e-5, 8 iterations). Splines are generic over the point type (`CubicSegment[P]`), using the `add` / `mul_scalar` methods every vector type has.

### 3.6 `color`

Thirteen structs (`Srgba`, `LinearRgba`, `Hsla`, `Hsva`, `Hwba`, `Laba`, `Lcha`, `Oklaba`, `Oklcha`, `Okhsla`, `Okhsva`, `Okhwba`, `Xyza`) and a `Color` sum type. Each struct converts to and from its neighbour on Bevy's conversion graph, and `to_<space>()` methods chain along the same routes, so rounding matches Bevy bit for bit. sRGB's transfer function passes values ≤ 0 through unchanged; `with_luminance` does not clamp (PR 25394); packing to u8 is `round(clamp(v, 0, 1) * 255)`. `test_colors.rs` (generated by Bevy from the `palette` crate) is ported as a V fixture file.

### 3.7 `log`

A process-global logger with a compiled filter (`[](target prefix, level)`) and a list of sinks (`interface LogSink { write(rec &LogRecord) }`). Default level INFO; `RUST_LOG`, then `VOLERY_LOG`, extend the filter with Bevy's directive syntax (`"info,volery.render=warn"`); a bad value is reported on stderr and ignored. The default sink writes to stderr and honours `NO_COLOR`.

**Targets are explicit.** V evaluates default arguments such as `@MOD` where the function is defined, not where it is called (verified 2026-11-11), so a call cannot discover its module the way Rust's macros do. Each module declares its target once:

```v
const log = vlog.target(@MOD) // `vlog` aliases volery.log

fn load() {
	log.info('loading ${path}')
	log.warn_once('fallback font in use')
}
```

`log.enabled(.debug)` guards expensive messages (V has no lazy formatting); `-d volery_log_max_info` removes debug and trace calls at compile time. Spans: `s := log.span('extract'); defer { s.exit() }` nests; the stderr sink prints the span path before each message, as tracing's fmt layer does. `warn_once` and friends are keyed by call site (`@FILE_LINE` passed explicitly by the method). Installing twice is an error message, not a panic, and tests can reset the logger.

### 3.8 `time`

`Time[T]` is one generic clock with context `T` in `Real`, `Virtual`, `Fixed`, or `Empty` for the generic `Time` systems read. Context-specific methods use `$if T is Fixed` inside generic methods (verified on V 0.5.2 during the Bevy scan). Durations are vlib's `time.Duration` (i64 nanoseconds); instants come from `time.sys_mono_now()`. Behaviour to match: the first `Real` update has delta 0; `Virtual` clamps to `max_delta` = 250 ms and scales by `relative_speed` (0 when paused); `Fixed` defaults to 64 Hz and accumulates `overstep`; `elapsed_wrapped` wraps every hour; repeating `Timer`s carry overflow and report how many times they finished in one tick. `Timer` and `Stopwatch` hold no references, so they can live in noscan columns (D7).

### 3.9 `platform` and `utils`

- `platform.Instant` (monotonic, nanoseconds) and `platform.preferences_dir() ?string` (the base directory, as Bevy's `dirs::preferences_dir`): `$XDG_CONFIG_HOME` on Linux when absolute, else `~/.config`; `~/Library/Preferences` on macOS; LocalAppData on Windows.
- `platform.Hashed[T]` (a value and its precomputed hash) and `fixed_hash(bytes []u8) u64` for keys that must hash the same in every run. V's `map` keeps insertion order (verified), so cold paths need no special hasher.
- `utils.once(key string) bool` (true the first time per key, mutex-protected) and `utils.AtomicId` counters for ids such as render resource ids.

### 3.10 Commands

```sh
v run tools/check.vsh                         # every commit: fmt, vet, examples, all tests
v -W test math                                # one module
v -W -d volery_scalar_math test math          # scalar build
v run tools/bench.vsh math                    # SIMD vs scalar tables
v run tools/linux.vsh -- v -W test math       # arm64 Linux, NEON
```

`tools/check.vsh` gains one step: `math` (and `shape`, which uses its SIMD types) are tested a second time with `-d volery_scalar_math`. The Linux CI job (amd64) covers the SSE2 path, the Mac and the Linux container cover NEON.

### 3.11 Code style

As in Phase 0 (`v fmt`, `v vet`, `-W`, doc comment on every pub item, `unsafe` only in SIMD and storage code with a comment saying why it is sound), plus:

- glam's and Bevy's method names are kept (`length_squared`, `normalize_or_zero`, `from_rotation_arc`), so ports read like the Rust they came from.
- Every ported test keeps the upstream test name and cites its source file and line.
- Approximate comparisons use glam's tolerances (`abs_diff_eq` with glam's epsilons), through one helper per module.

## 4. Dependencies

None new. SIMD headers ship with the C compiler. Tests read upstream sources only to port them; nothing at build or run time depends on `.ref/` or the cargo registry.

## 5. Tasks

Ordered by dependency. `math` comes first; `shape`, `curve` and `color` depend on it; `log`, `time`, `platform` and `utils` are independent and can run in parallel with them.

- [ ] **T1 — Generic family spike and `math` skeleton**
  - Acceptance: `Vec3T[T]` with aliases and a hand-written concrete `Vec3` compared under `-prod` (dot, length, normalize, cross, add over 1M elements) and on compile time; decision recorded in `math/README.md`; module skeleton, test helpers (`abs_diff_eq`), constants convention.
  - Verify: `v run tools/bench.vsh math`; numbers in the README.
- [ ] **T2 — Scalar vectors**: `Vec2T`, `Vec3T`, `Vec4T` with all four aliases each, `BVec2–4`, constructors, constants, swizzles; glam's `vec2.rs`, `vec3.rs`, `vec4.rs` tests for f32, f64, i32 and u32.
- [ ] **T3 — Scalar matrices, quaternions, affines**: `Mat2T`, `Mat3T`, `Mat4T`, `QuatT`, `Affine2T`, `Affine3T` for f32 scalar and f64 types, `EulerRot`; glam's `mat*.rs`, `quat.rs`, `affine*.rs`, `euler.rs`, `camera.rs` tests.
- [ ] **T4 — SIMD types, scalar path**: `Vec3A`, `Vec4`, `Quat`, `Mat2`, `Mat3A`, `Mat4`, `Affine2`, `Affine3A`, `BVec3A`, `BVec4A` with glam's layout and full API; same tests; `sizeof` and alignment pinned.
- [ ] **T5 — NEON and SSE2 backends**: per-operation intrinsics following glam's backends; tests pass in all three builds; benchmarks of SIMD against scalar.
- [ ] **T6 — Bevy math additions**: `Dir*`, `Rot2`, `Isometry*`, `Rect`s, `FloatOrd`, compass, aspect ratio, `FloatExt`, `smooth_nudge`, projections, `Affine3` packing; `bevy_math`'s 82 tests.
- [ ] **T7 — `shape` primitives and measurements**: 2D and 3D primitives, `Measured2d/3d`, `Inset`, polygon simplicity; the `dim2`, `dim3`, `polygon`, `inset` tests.
- [ ] **T8 — `shape` bounding and casts**: `Aabb2d/3d`, bounding circle and sphere, `Bounded2d/3d` methods per primitive, ray and volume casts, `ViewFrustum`, `HalfSpace`; their tests.
- [ ] **T9 — `shape` sampling**: `sample_interior` / `sample_boundary` per primitive, `UniformMeshSampler` (Walker alias table), over `rand.PRNG`; Bevy's sampling tests.
- [ ] **T10 — `curve` core and easing**: `Interval`, `Curve[T]`, adaptors, `EaseFunction` (39), `EasingCurve`, `JumpAt`; `easing.rs` and adaptor tests.
- [ ] **T11 — `curve` splines and sample curves**: cubic Bezier, Hermite, cardinal, B-spline, NURBS, linear, rational; `EvenCore`, `UnevenCore`, `ChunkedUnevenCore`, sample curves; their tests.
- [ ] **T12 — `color` spaces and conversions**: 13 spaces, `Color`, conversion routes, `test_colors.rs` fixture, round-trip tests.
- [ ] **T13 — `color` operations and palettes**: mix, hue, alpha, luminance, distance, ranges, gradients, primaries, hex, `css` / `tailwind` / `basic`; the remaining tests.
- [ ] **T14 — `log`**: logger, filter parsing, sinks, spans, `*_once`, `NO_COLOR`, reset for tests; our own tests for the filter and sink rules.
- [ ] **T15 — `time`**: `Time[T]`, contexts, `Timer`, `Stopwatch`, `TimeUpdateStrategy` logic; `bevy_time`'s tests that need no App.
- [ ] **T16 — `platform` and `utils`**: `Instant`, `preferences_dir`, `Hashed`, `fixed_hash`, `once`, `AtomicId`; their tests.
- [ ] **T17 — Checks and report**: scalar-math step in `check.vsh`; module READMEs with parity notes and divergences; benchmark tables; roadmap and `docs/modules.md` updated.

Checkpoints: after T1 (generic decision), after T6 (`math` done), after T13, and at the end.

## 6. Acceptance

| Gate | Passes when | Blocks |
|---|---|---|
| A1 — math parity | glam's tests for every enabled type and `bevy_math`'s 82 tests pass in the NEON, SSE2 and scalar builds | Phase 2 (`transform`, `time` users) |
| A2 — shape, curve, color parity | All in-scope Bevy tests pass (152, 61, 54 + fixture) | Phases 5–7 |
| A3 — log, time, platform, utils | Ported and own tests pass; `Time` behaviour rows in §3.8 each have a test | Phase 2 |
| A4 — performance | Every SIMD operation in the benchmark set is at least as fast as the scalar build; generic families within 5% of concrete code (T1) | — (a miss needs an explanation and a plan) |
| A5 — checks | `tools/check.vsh` green, including the scalar-math step, locally, in the Linux container and in CI | Phase 2 |

Benchmark set (`-prod`, 1M elements unless noted): `Vec3A` add / dot / normalize, `Vec4` lerp, `Quat` mul and `mul_vec3`, `Mat4` × `Mat4`, `Mat4.mul_vec4`, `Mat4.inverse`, `Affine3A.transform_point3`, `Aabb3d` ray slab test. Comparison with glam itself waits, as Bevy's ECS benchmarks did, until a Rust toolchain is approved.

## 7. Rust-shaped designs replaced

| glam / Bevy | Why Rust does it | Volery |
|---|---|---|
| Code generated from templates for every type | No generic numeric traits that compile to the same code | V generics over `T` with comptime dispatch; concrete SIMD types |
| `impl Mul<f32> for Vec3`, `Neg`, `Index` | Operator traits | `mul_scalar`, `neg`, `get` / `set` methods |
| `Vec3::ZERO`, `Vec3::new` | Associated constants and functions | Module-level `vec3_zero`, `vec3(…)` |
| `Deref` to fake `.x` on SIMD types | SIMD register types have no fields | Plain `f32` fields in an aligned struct |
| `VectorSpace`, `Ease`, `Mix` traits | Generic code needs trait bounds | Methods with the same names; comptime duck typing in generic code |
| `Result<Dir3, InvalidDirectionError>` | Error enum | `!Dir3` with an error kind |
| `info!` macros with static callsites | Zero-cost, per-callsite metadata | Per-module `log` target constant; `enabled()` guards; `$if` removal |
| `once!` per-call-site statics | Macro statics | Keyed `once` with `@FILE_LINE` |
| `rand` crate traits | Ecosystem | vlib `rand.PRNG` |

## 8. Risks and open questions

**Risks**
- **Volume.** Full glam parity is about 35 types × 50–110 methods. Generics (T1) are what make this tractable; if T1 rejects them for a family, that family is written out by hand and the phase gets longer.
- **Compile time.** Phase 0 measured about 5 ms of V time per instantiated generic function. Only methods a program uses are instantiated, so a typical program pays for a few hundred, but test files that touch the whole API will be slow to build. T1 measures it.
- **Bit-exact SIMD.** Matching glam across backends requires following its operation order (fused multiply-add on NEON, reciprocal estimates). Where glam's backends themselves differ, our tests use glam's tolerances.

**Open questions**
1. **API size:** full glam 0.33 API per enabled type (recommended; about 1.6× what Bevy calls), or only what Bevy 0.20.1 calls, adding the rest on demand?
2. **`curve` timing:** all of §3.5 in Phase 1 (recommended; gizmos need curves in Phase 6), or only easing now and splines with animation in Phase 10?
3. **Scalar-operation names:** `mul_scalar` / `div_scalar` (recommended; glam has no names for these), or a shorter pair such as `scale` / `div_s`? `scale` reads oddly next to `Transform.scale`.
