# Implementation Plan: Phase 0 — Spikes and project skeleton

> **Spec:** [docs/phases/phase-00-spikes-and-skeleton.md](../docs/phases/phase-00-spikes-and-skeleton.md) (approved 2026-11-09)
> **Task details:** [tasks/09-11-26-phase-00-spikes-and-skeleton-todo.md](09-11-26-phase-00-spikes-and-skeleton-todo.md). Task ids match the spec (T0–T16). Spec tasks that were too large are split with letter suffixes (T3a, T3b, …).
> Plan files are named `dd-mm-yy-<title>-plan.md` / `-todo.md`, so each phase's plan stays alongside the others; nothing is archived or overwritten.

## Overview

Phase 0 proves the decided designs on the pinned V compiler before real engine code depends on them. There are two tracks. The **ECS track** prototypes queries, systems, change detection, bundles and registration (D1, D9, D10, D13), then benchmarks them against a hand-written loop and against Bevy. The **graphics track** vendors upstream sokol, chooses an SDL3 binding, and gets sokol_gfx drawing into an SDL3 window with pixel readback (D2, D3). A skeleton (layout, checks, CI) comes first, because both tracks build on it.

## Architecture decisions (from the spec)

- **No root `v.mod`.** With one, imports inside the repo resolve against our own folders first, so our `math` and `time` hide vlib's (verified on `fe88363`).
- **Spikes live in `spikes/`** and stay there as reference. Phase 2 rewrites the ECS from the results.
- **C bindings live in `volery.sys.*`**, with an import allowlist that `tools/check.vsh` enforces.
- **Window side and render side are split already in the spike.** SDL3 code passes native handles to sokol code, matching the Phase 5 module boundary.
- **Readback works the way Bevy takes screenshots:** render offscreen, copy to the CPU, blit to the window.
- **The ECS track goes first.** It is the biggest risk (roadmap Principle 1), and gates G1–G4 block Phase 2. The graphics track blocks only Phase 5.

## Definition of done (every task)

- `v run tools/check.vsh` passes (from T0 on): format, vet, import allowlist, `v -W test`.
- The task's own verification step passes, with its output recorded in the relevant spike README when the task produces findings or numbers.
- Nothing under `thirdparty/` or `.ref/` was edited (Principle 5).
- One commit per task, message prefixed with the task id (`T3a: …`).
- Any surprise about V is added to the capability suite (T2), not just described in prose.

## Task list

### Part A: Skeleton
- [x] T0: Pin V and create the skeleton
- [x] T1: Module map, import allowlist, feature table
- [ ] T15a: CI with the checks job (written; first green run pending)
- [x] T2: V capability suite

### Checkpoint A: Skeleton (gate G7)
- [ ] `tools/check.vsh` green locally and in CI (first push, with your OK)
- [x] Capability suite passes, or each failure has a recorded workaround
- [ ] Review with you. Phase 1 may start in parallel from here

### Part B: ECS core
- [x] T3a: World, table storage and registration
- [x] T3b: `Query[D]` encoding
- [x] T4: Systems as structs

### Checkpoint B: Queries and systems (gates G1, G4)
- [x] The `Movement` example from spec §3.6 compiles unchanged and runs
- [x] Writing a read-only field fails to compile; conflicting queries are rejected at init
- [x] Review with you. **If G1 or G4 fails, stop and redesign (exit rule)** (2026-11-09: passed with API changes)

### Part C: ECS semantics and speed
- [x] T5: Change detection
- [x] T6: Bundles and commands
- [x] T7: Iteration tiers
- [x] T8a: Benchmark ports and hand-loop baseline
- [x] T8b: Bevy reference numbers and compile cost (compile cost done; Bevy numbers deferred at Checkpoint C)

### Checkpoint C: ECS gates (G1–G4, G6)
- [x] All ECS tests pass; `change_detection` port reports only changed rows
- [x] Performance table filled; any redesign trigger explained
- [x] Review with you (2026-11-09/10: cursor accepted as tiers, back to `?&T`, Bevy benchmarks deferred)
- [x] T16a: ADRs for D1, D4, D9, D10, D13

### Part D: Graphics on macOS
- [x] T9: Vendor sokol and pin sokol-shdc
- [x] T10: sokol_gfx bindings
- [x] T11: Shader build step
- [x] T12: SDL3 binding choice
- [x] T13a: Metal triangle through the window/render split
- [x] T13b: GL on macOS and in the Linux container

### Checkpoint D: Drawing works (part of G5)
- [x] Triangle on Metal, macOS GL and Linux GL; resize survives; `--frames N` exits cleanly
- [ ] Review with you

### Part E: Readback and Windows
- [x] T14a: Readback on Metal and GL
- [ ] T13c: D3D11 glue and Windows CI GPU job (written and cross-compiled; first Windows run pending)
- [ ] T14b: D3D11 readback in Windows CI (written; first Windows run pending)

### Checkpoint E: Graphics gates (G5, G5b)
- [ ] Four-quadrant readback test passes on Metal, macOS GL, Linux GL and Windows D3D11
- [ ] Review with you
- [x] T16b: ADRs for D2 and D3, roadmap update, gate table ticked (G5b row pending)

### Phase 0 exit
- [x] G1–G7 ticked in the spec with links to results (G5b pending the Windows run)
- [ ] Phase 1 and Phase 2 specs can start

## Dependency graph

```
T0 ── T1 ── T15a
 │
 ├── T2 ── T3a ── T3b ── T4 ──┬── T5 ──┐
 │                            ├── T6 ──┼── T8a ── T8b ── T16a
 │                            └── T7 ──┘
 │
 └── T9 ── T10 ──┬── T11 ──┐
                 │         ├── T13a ── T13b ── T14a ──┐
      T12 ───────┴─────────┘                          ├── T16b
                       T15a + T13a ── T13c ── T14b ───┘
```

## Parallelisation

- **Safe in parallel:** the ECS track (T2–T8b) and the graphics track (T9–T14b) share nothing but the skeleton. Phase 1 (`math`, `color`, …) can also start after Checkpoint A.
- **Sequential:** within the ECS track, T3a → T3b → T4, because each builds on the previous types. T5, T6 and T7 can run in any order after T4.
- **Needs coordination:** T13c and T14b depend on CI, so each fix costs a push and a CI run.

## Pushes and installs

- **Pushes** to `struckchure/volery` happen only at checkpoints, after your OK. T15a, T13c and T14b can only be verified that way.
- **`brew install sdl3`** happens at T12, after your OK.
- **Docker image** for Linux GL is built locally at T13b. Nothing is pushed to a registry.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| A V re-pin breaks comptime behaviour | High | The T2 suite runs on every re-pin; pin changes only at checkpoints |
| `$compile_error` does not work in generic branches | Medium | T2 finds out first; T6 uses the debug-build panic fallback |
| Comptime expansion makes compile times grow | Medium | T8b measures it; the fallback is type-erased cores behind thin generic shims, as Bevy does |
| ECS speed misses a redesign trigger | High | Checkpoint C stops for review before any ADR is written |
| `vlang/sdl` 3.4.0 fails T12 | Low | Own thin bindings with partial `C.` declarations; adds about one task |
| D3D11 verified only in CI | Medium | D3D11 glue follows sokol_app's D3D11 code; WARP fallback; GPU jobs run on `main` pushes and by hand only |
| Private-repo Actions minutes | Low | Heavy jobs on Windows only; macOS and Linux work stays local |
| Objective-C glue through V's build | Low | Copy vlib sokol's flags (`-fobjc-arc`) |

## Open questions

None.
