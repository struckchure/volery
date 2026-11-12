# Implementation Plan: Phase 1 — Foundation libraries

> **2026-11-12:** the modules moved under `pkg/` (D4 amendment): file paths below such as `math/vec2.v` are now `pkg/math/vec2.v`, and imports are `volery.pkg.<module>`.

> **Spec:** [docs/phases/phase-01-foundation-libraries.md](../docs/phases/phase-01-foundation-libraries.md) (approved 2026-11-11)
> **Task details:** [tasks/11-11-26-phase-01-foundation-libraries-todo.md](11-11-26-phase-01-foundation-libraries-todo.md). Task ids match the spec (T1–T17); spec tasks too large for one session are split with letter suffixes (T2a, T2b, …). A spec task is ticked in the spec once all its parts are done.

## Overview

Phase 1 builds the pure-V libraries the rest of Volery uses: `math` (glam 0.33 as Bevy configures it, plus Bevy's additions), `shape`, `curve`, `color`, `log`, `time`, `platform` and `utils`. Correctness is measured by porting Bevy's and glam's own tests; speed by benchmarks that show plain V vectorises and that each inline-assembly path beats its pure-V fallback. Everything is pure V (roadmap Principle 7). `math` comes first because everything else uses it and because the generic-family decision (T1) sets the shape of most of the code.

## Architecture decisions (from the spec)

- **Scalar families are V generics with type aliases** (`Vec3T[T]`; `Vec3`, `DVec3`, `IVec3`, `UVec3`), pending the T1 benchmark. The eight SIMD types are concrete, 16-byte-aligned structs.
- **Constructors and constants are module-level** (`vec3(…)`, `vec3_y`), because V cannot call static methods through a generic alias.
- **Operators only between same types;** scalar operations are `mul_scalar` / `div_scalar` / `add_scalar` / `sub_scalar` / `rem_scalar`; negation is `neg()`.
- **Full glam API per enabled type**, with glam's tests (decided 2026-11-11).
- **Pure V (roadmap Principle 7, decided 2026-11-11).** No C calls: transcendentals are a pure-V port of musl's libm (T1b); the eight SIMD-layout types are plain V that clang vectorises (measured as fast as hand NEON); `raw` inline assembly only for single register instructions (sqrt, arm64 fma) and kernels a benchmark shows faster, each with a pure-V fallback (`-d volery_scalar_math`).
- **`curve` is complete in Phase 1** (decided 2026-11-11).
- **Log targets are explicit** (`const log = vlog.target('volery.pkg.render')`), because V binds default arguments at the definition and `@MOD` is only the last part of the module path.

## Definition of done (every task)

- `v run tools/check.vsh` passes (format, vet, allowlist, examples, `v -W test`; from T5b on, also the no-assembly test step).
- The task's ported tests keep their upstream names and cite the upstream file and line.
- The module's `README.md` lists any parity note or divergence the task introduced.
- All three task lists are updated in the same commit: the todo, this plan's index, and the spec's §5.
- One commit per task, message prefixed with the task id (`T2a: …`). Nothing under `.ref/`, `thirdparty/` or the cargo registry is edited.

## Task list

### Part A: `math` core types
- [x] T1: Generic family spike and `math` skeleton
- [x] T1b: Pure-V libm (musl port) and `ops` on top of it
- [x] T2a: `Vec2T` and `BVec2`
- [x] T2b: `Vec3T` and `BVec3`
- [x] T2c: `Vec4T` and `BVec4`
- [x] T3a: `Mat2T` and `Mat3T`
- [x] T3b: `Mat4T` and projections
- [x] T3c: `QuatT` and `EulerRot`
- [x] T3d: `Affine2T` and `Affine3T`

### Checkpoint A: generic families (after T1, again after T3d)
- [x] After T1: the generic-versus-concrete numbers and the decision, reviewed with you before T2a
- [x] After T3d: every scalar type passes glam's tests for f32, f64, i32 and u32 where they apply

### Part B: SIMD types and Bevy's additions
- [x] T4a: `Vec3A`, `Vec4`, `BVec3A`, `BVec4A` (pure V, glam layout)
- [x] T4b: `Quat`, `Mat2`, `Mat3A`, `Mat4` (pure V, glam layout)
- [x] T4c: `Affine2`, `Affine3A` (pure V, glam layout)
- [x] T5a: Register-instruction assembly (sqrt, arm64 fma) with fallbacks; amd64 container
- [x] T5b: `math` benchmarks, assembly kernels only where measured, and the no-assembly check step
- [x] T6a: `Dir*`, `Rot2`, `FloatOrd`, `FloatExt`, `ops`
- [x] T6b: `Isometry*`, rects, compass, aspect ratio, `smooth_nudge`, projections, `Affine3` packing

### Checkpoint B: `math` done (gate A1)
- [x] glam's, `bevy_math`'s and libm's tests pass with and without assembly, on arm64 (macOS, Linux) and amd64 (Linux)
- [x] Benchmark table in `math/README.md`; every assembly path faster than its pure-V fallback, or removed
- [ ] Review with you

### Part C: `log`, `time`, `platform`, `utils` (Phase 2 needs these)
- [x] T14: `log`
- [x] T15: `time`
- [x] T16: `platform` and `utils`

### Checkpoint C: Phase 2 prerequisites (gates A1, A3)
- [x] Tests pass; `Time` behaviour rows from spec §3.8 each have a test
- [ ] Review with you; Phase 2's spec can start from here

### Part D: `shape`, `curve`, `color`
- [x] T7a: `shape` 2D primitives, measurements, polygon simplicity, inset
- [x] T7b: `shape` 3D primitives and measurements
- [x] T8a: 2D bounding volumes and casts
- [x] T8b: 3D bounding volumes, casts, `ViewFrustum`, `HalfSpace`
- [x] T9: `shape` sampling
- [x] T10a: `curve` intervals, the `Curve` interface and adaptors
- [x] T10b: easing
- [x] T11a: cubic and rational splines
- [x] T11b: sample curves and cores
- [x] T12a: `color` RGB-family spaces, `Xyza` and the fixture
- [x] T12b: `color` Lab, LCH and Ok* spaces and the `Color` sum type
- [x] T13a: `color` operations, ranges, gradients, primaries
- [x] T13b: `color` palettes and hex

### Checkpoint D: gate A2
- [x] All in-scope `bevy_shape` (152), `bevy_curve` (50) and `bevy_color` (54 + fixture) tests pass (macOS; Linux arm64 with and without assembly)
- [ ] Review with you

### Part E: report
- [ ] T17: Checks and report

### Phase 1 exit
- [ ] Gates A1–A5 ticked in the spec with links to results
- [ ] Roadmap and `docs/modules.md` updated; review with you

## Dependency graph

```
T1 ── T1b ── T2a ── T2b ── T2c ──┬── T3a ── T3b ── T3c ── T3d ──┐
                                 │                              ├── T4a ── T4b ── T4c ── T5a ── T5b
                                 │                              └── T6a ── T6b
T1 ── T14, T15, T16 (independent of the vector work; scheduled after Checkpoint B)
T6b ── T7a ── T7b ── T8a ── T8b ── T9
T6b ── T10a ── T10b ── T11a ── T11b
T6b ── T12a ── T12b ── T13a ── T13b
all ── T17
```

## Order and parallelisation

One agent works the list top to bottom: `math` first (highest risk, and every other math-using module needs it), then Part C (Phase 2 is waiting on `log` and `time`), then Part D, then the report. Parts C and D are independent of each other and of T4–T5, so they could run in parallel worktrees if you want to speed the phase up; the shared contract they depend on is `math`'s public API after T6b.

## Testing on both architectures

- **arm64:** this Mac, and the Linux container from Phase 0.
- **amd64:** the Linux CI job, and locally an amd64 container under emulation (`tools/linux.vsh --amd64`, added in T5a), so x86 assembly paths are tested before a push.
- **No assembly:** `-d volery_scalar_math` on every machine, as a `check.vsh` step from T5b.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| T1 shows generics cost run time or compile time | High: about 20 types to write by hand | Decide per family; fall back to concrete types only where measured; review at Checkpoint A |
| glam's tests depend on Rust features (`approx` tolerances, `#[should_panic]`, debug-only asserts) | Medium | One `abs_diff_eq` helper with glam's tolerances; `should_panic` cases become `-d volery_math_assert` checks or are listed as divergences |
| The libm port is large (about 50 functions) | Medium | Port function by function with the crate's tests; f32 first, as glam's f32 types and Bevy's `ops` need them |
| Pure-V transcendentals differ from the platform libm glam's tests were written against | Low | Within glam's tolerances; results match Bevy built with `libm` |
| Generic test files compile slowly (about 5 ms per instantiated function) | Medium: slow `check.vsh` | One test file per type family; measure in T1; split further if a file takes over 30 s |
| amd64 emulation is slow or unavailable | Low | Fall back to the Linux CI job for the x86 assembly paths, pushed at checkpoints |
| Bevy behaviour depends on `rand` sequences | Low | Tests check distributions, as Bevy's do; documented in `shape/README.md` |

## Pushes

You push at checkpoints, as in Phase 0. The CI checks job covers amd64 and Linux; no CI changes are planned except the no-assembly step, which lives in `tools/check.vsh` and needs no workflow edit.

## Open questions

None. The spec's three questions were resolved on 2026-11-11.
