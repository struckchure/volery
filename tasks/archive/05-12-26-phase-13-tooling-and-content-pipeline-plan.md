# Plan: Phase 13 — Tooling and content pipeline

Written 2026-12-05. Todo: [05-12-26-phase-13-tooling-and-content-pipeline-todo.md](05-12-26-phase-13-tooling-and-content-pipeline-todo.md).
Spec: [docs/phases/phase-13-tooling-and-content-pipeline.md](../../docs/phases/phase-13-tooling-and-content-pipeline.md).
Start: `main` at `4a07637`. Runs in parallel with Phase 11 (closing out) and
Phase 12; this phase touches only its own modules, its roadmap section and row,
and rebases on shared files (`docs/modules.md`, `examples/README.md`).
Bevy 0.20.1 source: `.ref/bevy/` in the main checkout.

## Decisions

| # | Question | Decision |
|---|---|---|
| 1 | Texture encoders to vendor | bc7enc_rdo (BC1/3/4/5/7), astc-encoder, zstd, Basis transcoder (loading), tinyexr (user, 2026-12-05). BC6H stays a gap: HDR images keep `Rgba16Float` until an encoder is chosen. |
| 2 | BRP wire-compatibility depth | Full (user, 2026-12-05): every built-in method, batches, `+watch` SSE, schema, schedules, discovery, render port 15703. |
| 3 | Chrome trace vs Tracy first | Chrome first, then Tracy behind `-d volery_trace_tracy` (user, 2026-12-05). |
| 4 | Hot patching | Keep V `-live` (user, 2026-12-05): port `ecs/hotpatching_systems`, one `-d volery_hot_reload` switch, document the `module main` limit. |
| 5 | Order of groups | Tracing and diagnostics → dev_tools → remote → asset I/O and processor → textures → shaders, reflection, hot patching. Small, independent pieces first; the processor before textures because `CompressedImageSaver` is a processor saver. |
| 6 | Linux and Windows | Implemented in the same slice, run later (standing rule): GL 4.3 / D3D11 paths and per-OS code (system information, file paths) are written and compiled; runs go to `30-11-26-non-macos-verification-todo.md`. |

## Approach

- **Thin slices**, one todo item each, committed with the id prefix (`T13a: …`)
  and pushed to `main` after `git pull --rebase`.
- **Checks per commit** (AGENTS.md): `v fmt`, the focused tests of the changed
  modules (`v -W test pkg/<module>` or one `_test.v`), the examples the change
  affects. No full `tools/check.vsh` unless asked.
- **Memory**: 16 GB Mac. One heavy job at a time, `VJOBS=1`; check
  `memory_pressure` before C++ builds (encoders, Tracy); every example run has a
  `timeout` and exits by itself (`ci_testing` config or a frame limit).
- **C libraries** are added as submodules under `vendor/`, unmodified, bound in
  `internal/<name>`, prebuilt by `tools/deps.vsh` into `vendor/bin`, and linked
  only by builds that use them.
- **Wire formats** (`.meta`, hashes, BRP JSON, KTX2) are checked against strings
  and fixtures from Bevy's sources.
- Tick the todo, the spec's §5 and the roadmap Progress (row and Overall) in the
  same commit as the slice.

## Verification

- Per slice: focused tests; the related example built and run once under a
  watchdog; screenshots only for overlays (`examples/ci/pending/`).
- End of phase: report in `tasks/`, roadmap status Done, spec ticked, plan and
  todo moved to `tasks/archive/` with `git mv`.
