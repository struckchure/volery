# Implementation Plan: Phase 1 — Foundation libraries

> **Spec:** [docs/phases/phase-01-foundation-libraries.md](../docs/phases/phase-01-foundation-libraries.md) (approved 2026-11-11)
> **Task details:** [tasks/11-11-26-phase-01-foundation-libraries-todo.md](11-11-26-phase-01-foundation-libraries-todo.md). Task ids match the spec (T1–T17); spec tasks too large for one session are split with letter suffixes (T2a, T2b, …). A spec task is ticked in the spec once all its parts are done.

## Overview

Phase 1 builds the pure-V libraries the rest of Volery uses: `math` (glam 0.33 as Bevy configures it, plus Bevy's additions), `shape`, `curve`, `color`, `log`, `time`, `platform` and `utils`. Correctness is measured by porting Bevy's and glam's own tests; speed by benchmarking the SIMD build against the scalar build. `math` comes first because everything else uses it and because the generic-family decision (T1) sets the shape of most of the code.

## Architecture decisions (from the spec)

- **Scalar families are V generics with type aliases** (`Vec3T[T]`; `Vec3`, `DVec3`, `IVec3`, `UVec3`), pending the T1 benchmark. The eight SIMD types are concrete, 16-byte-aligned structs.
- **Constructors and constants are module-level** (`vec3(…)`, `vec3_y`), because V cannot call static methods through a generic alias.
- **Operators only between same types;** scalar operations are `mul_scalar` / `div_scalar` / `add_scalar` / `sub_scalar` / `rem_scalar`; negation is `neg()`.
- **Full glam API per enabled type**, with glam's tests (decided 2026-11-11).
- **SIMD follows glam's NEON and SSE2 code operation by operation**; `-d volery_scalar_math` gives the same layout without intrinsics.
- **`curve` is complete in Phase 1** (decided 2026-11-11).
- **Log targets are explicit** (`const log = vlog.target(@MOD)`), because V binds default arguments at the definition.

## Definition of done (every task)

- `v run tools/check.vsh` passes (format, vet, allowlist, examples, `v -W test`; from T5d on, also the scalar-math test step).
- The task's ported tests keep their upstream names and cite the upstream file and line.
- The module's `README.md` lists any parity note or divergence the task introduced.
- All three task lists are updated in the same commit: the todo, this plan's index, and the spec's §5.
- One commit per task, message prefixed with the task id (`T2a: …`). Nothing under `.ref/`, `thirdparty/` or the cargo registry is edited.

## Task list

### Part A: `math` core types
- [ ] T1: Generic family spike and `math` skeleton
- [ ] T2a: `Vec2T` and `BVec2`
- [ ] T2b: `Vec3T` and `BVec3`
- [ ] T2c: `Vec4T` and `BVec4`
- [ ] T3a: `Mat2T` and `Mat3T`
- [ ] T3b: `Mat4T` and projections
- [ ] T3c: `QuatT` and `EulerRot`
- [ ] T3d: `Affine2T` and `Affine3T`

### Checkpoint A: generic families (after T1, again after T3d)
- [ ] After T1: the generic-versus-concrete numbers and the decision, reviewed with you before T2a
- [ ] After T3d: every scalar type passes glam's tests for f32, f64, i32 and u32 where they apply

### Part B: SIMD types and Bevy's additions
- [ ] T4a: `Vec3A`, `Vec4`, `BVec3A`, `BVec4A` (scalar path)
- [ ] T4b: `Quat`, `Mat2`, `Mat3A`, `Mat4` (scalar path)
- [ ] T4c: `Affine2`, `Affine3A` (scalar path)
- [ ] T5a: NEON backend for the vector and quaternion types
- [ ] T5b: NEON backend for the matrix and affine types
- [ ] T5c: SSE2 backend, tested in an amd64 container
- [ ] T5d: `math` benchmarks and the scalar-math check step
- [ ] T6a: `Dir*`, `Rot2`, `FloatOrd`, `FloatExt`, `ops`
- [ ] T6b: `Isometry*`, rects, compass, aspect ratio, `smooth_nudge`, projections, `Affine3` packing

### Checkpoint B: `math` done (gate A1)
- [ ] glam's and `bevy_math`'s tests pass in the NEON, SSE2 and scalar builds
- [ ] Benchmark table in `math/README.md`; every SIMD row at least as fast as scalar, or explained
- [ ] Review with you

### Part C: `log`, `time`, `platform`, `utils` (Phase 2 needs these)
- [ ] T14: `log`
- [ ] T15: `time`
- [ ] T16: `platform` and `utils`

### Checkpoint C: Phase 2 prerequisites (gates A1, A3)
- [ ] Tests pass; `Time` behaviour rows from spec §3.8 each have a test
- [ ] Review with you; Phase 2's spec can start from here

### Part D: `shape`, `curve`, `color`
- [ ] T7a: `shape` 2D primitives, measurements, polygon simplicity, inset
- [ ] T7b: `shape` 3D primitives and measurements
- [ ] T8a: 2D bounding volumes and casts
- [ ] T8b: 3D bounding volumes, casts, `ViewFrustum`, `HalfSpace`
- [ ] T9: `shape` sampling
- [ ] T10a: `curve` intervals, the `Curve` interface and adaptors
- [ ] T10b: easing
- [ ] T11a: cubic and rational splines
- [ ] T11b: sample curves and cores
- [ ] T12a: `color` RGB-family spaces, `Xyza` and the fixture
- [ ] T12b: `color` Lab, LCH and Ok* spaces and the `Color` sum type
- [ ] T13a: `color` operations, ranges, gradients, primaries
- [ ] T13b: `color` palettes and hex

### Checkpoint D: gate A2
- [ ] All in-scope `bevy_shape`, `bevy_curve` and `bevy_color` tests pass
- [ ] Review with you

### Part E: report
- [ ] T17: Checks and report

### Phase 1 exit
- [ ] Gates A1–A5 ticked in the spec with links to results
- [ ] Roadmap and `docs/modules.md` updated; review with you

## Dependency graph

```
T1 ── T2a ── T2b ── T2c ──┬── T3a ── T3b ── T3c ── T3d ──┐
                          │                              ├── T4a ── T4b ── T4c ── T5a ── T5b ── T5c ── T5d
                          │                              └── T6a ── T6b
T1 ── T14, T15, T16 (independent of the vector work; scheduled after Checkpoint B)
T6b ── T7a ── T7b ── T8a ── T8b ── T9
T6b ── T10a ── T10b ── T11a ── T11b
T6b ── T12a ── T12b ── T13a ── T13b
all ── T17
```

## Order and parallelisation

One agent works the list top to bottom: `math` first (highest risk, and every other math-using module needs it), then Part C (Phase 2 is waiting on `log` and `time`), then Part D, then the report. Parts C and D are independent of each other and of T4–T5, so they could run in parallel worktrees if you want to speed the phase up; the shared contract they depend on is `math`'s public API after T6b.

## Testing SIMD on both architectures

- **NEON (arm64):** this Mac, and the Linux container from Phase 0.
- **SSE2 (amd64):** the Linux CI job, and locally an amd64 container under emulation (`tools/linux.vsh --amd64`, added in T5c), so SSE2 failures are found before a push.
- **Scalar:** `-d volery_scalar_math` on every machine, as a `check.vsh` step from T5d.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| T1 shows generics cost run time or compile time | High: about 20 types to write by hand | Decide per family; fall back to concrete types only where measured; review at Checkpoint A |
| glam's tests depend on Rust features (`approx` tolerances, `#[should_panic]`, debug-only asserts) | Medium | One `abs_diff_eq` helper with glam's tolerances; `should_panic` cases become `-d volery_math_assert` checks or are listed as divergences |
| Bit-exact SIMD differs from glam because of operation order | Medium | Follow glam's backend code literally; where glam's own backends differ, use glam's tolerances |
| Generic test files compile slowly (about 5 ms per instantiated function) | Medium: slow `check.vsh` | One test file per type family; measure in T1; split further if a file takes over 30 s |
| amd64 emulation is slow or unavailable | Low | Fall back to the Linux CI job for SSE2, pushed at checkpoints |
| Bevy behaviour depends on `rand` sequences | Low | Tests check distributions, as Bevy's do; documented in `shape/README.md` |

## Pushes

You push at checkpoints, as in Phase 0. The CI checks job covers SSE2 and Linux; no CI changes are planned except the scalar-math step, which lives in `tools/check.vsh` and needs no workflow edit.

## Open questions

None. The spec's three questions were resolved on 2026-11-11.
