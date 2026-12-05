# Plan: Phase 14 — Experimental and gap register

Written 2026-12-05. Todo: [05-12-26-phase-14-experimental-and-gap-register-todo.md](05-12-26-phase-14-experimental-and-gap-register-todo.md).
Spec: [docs/phases/phase-14-experimental-and-gap-register.md](../../docs/phases/phase-14-experimental-and-gap-register.md). Report: [../05-12-26-phase-14-experimental-and-gap-register-report.md](../05-12-26-phase-14-experimental-and-gap-register-report.md).
Start: `main` at `f66cf08`. Runs beside Phase 12 (web build, another thread); this phase
touches its own modules and files, its roadmap section and row, and rebases on shared
files (`docs/modules.md`, `examples/README.md`, `docs/features.md`).
Bevy 0.20.1 source: `.ref/bevy/` in the main checkout.

## Findings from prep

- This Mac: Apple M4, Metal 4, macOS 26.5. `supportsRaytracing` yes, Apple9 (64-bit
  atomic min/max) yes, Metal 3 mesh shaders yes.
- Metal counter sampling on the M4: `AtStageBoundary` only (draw, dispatch, blit
  boundaries: no). Per-pass GPU times would need sample buffers on sokol's pass
  descriptors, which means patching sokol (D14). Whole-frame times work with marker
  command buffers on sokol's queue.
- sokol exposes `sg_mtl_device`, `sg_mtl_command_queue`, the open render and compute
  encoders, raw resource info and `sg_reset_state_cache`; no command-buffer getter.
- sokol enqueues its frame command buffer at the frame's first pass, not at `sg_commit`.
- Vendored SPIRV-Cross MSL: ray-query and mesh-shader paths present.
- V `-freestanding` on macOS: a `math` program builds; an `ecs` program passes the
  checker and fails in C (`conflicting types for 'write'`).
- Bevy sizes: Solari 1.9k lines Rust + 2.5k lines WESL; meshlets 5.9k lines Rust + shaders;
  DLSS 0.7k lines Rust over NVIDIA's SDK.

## Decisions

| # | Question | Decision |
|---|---|---|
| 1 | Keep / defer / drop | Keep T14a–T14g; defer realtime Solari (T14h), meshlets (T14i), WebGPU (T14k, after Phase 12's web build); drop DLSS (T14j) (user, 2026-12-05) |
| 2 | Order | Spec §5: T14a → T14b → T14c → T14d → T14e → T14f → T14g → T14z (user, 2026-12-05) |
| 3 | Metal timestamps | Whole frame, no sokol patch; per span on GL 4.3 and D3D11 (user, 2026-12-05) |
| 4 | Linux and Windows | Standing rule: GL/D3D11 paths implemented and compiled, runs listed in `30-11-26-non-macos-verification-todo.md` |

## Approach

- Thin slices, one todo item each, committed as `T14x: …`, pulled with rebase and pushed to `main`.
- Per commit: `v fmt`, the focused tests of changed modules, the affected examples
  (VJOBS=1, `memory_pressure` before heavy builds, a watchdog and bounded exit on
  every example run).
- Screenshot recipes for new examples go to `examples/ci/pending/`.
- Native work stays in our code (`internal/sokol_gfx` glue, `pkg/render/native`);
  sokol and SPIRV-Cross unpatched.
