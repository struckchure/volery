# Plan: Phase 11 — Advanced rendering

Written 2026-12-03. Todo: [03-12-26-phase-11-advanced-rendering-todo.md](03-12-26-phase-11-advanced-rendering-todo.md).
Spec: [docs/phases/phase-11-advanced-rendering.md](../../docs/phases/phase-11-advanced-rendering.md).
Start: `main` at `1431a77` (Phases 8–10 done on macOS; Phases 6–7 closing out
elsewhere — their close-out files are not touched here). Bevy 0.20.1 source:
`.ref/bevy/`.

## Decisions

| # | Question | Decision |
|---|---|---|
| 1 | Carry-overs first | `ExtendedMaterial` (from Phase 7) and skinning/morphs in every pass (from Phase 10) come right after the shader split, before any new effect. |
| 2 | Order of the feature groups after T11j | Dependency order (user, 2026-12-03): screen space → lights → materials → light probes → decals → fog and atmosphere → OIT → post-processing → anti-aliasing → GPU-driven → debug views. |
| 3 | GL 4.1 | Bevy's WebGL2 rule (user, 2026-12-03): compute/storage and image-hungry effects off; raster effects on within 16 images; Bevy's no-storage skinning and morph path. |
| 4 | testbed/3d references | Volery-reviewed Metal references only (user, 2026-12-03); no Bevy build. |
| 5 | GL 4.1 skinning and morphs (T11i) | Deferred to the end of the phase (user, 2026-12-04): no free uniform block or vertex sampler on GL 4.1's forward shader. Done 2026-12-05: data textures in views 17–19 through sampler 3, freed by moving the lightmap (texelFetch only) to sampler 0. |
| 6 | Blue noise (T11k) | Bevy's default path (user, 2026-12-04): NVIDIA's STBN texture is under a non-commercial licence, so it is not shipped; contact shadows use interleaved gradient noise, as Bevy does without its `bluenoise_texture` feature. View 7 stays free. |
| 7 | Linux and Windows | Implemented, not yet tested (user, 2026-12-04): deferring Linux and Windows means writing their GL 4.3 and D3D11 paths and compiling their shader variants in tests, with the runs listed in `30-11-26-non-macos-verification-todo.md`. |
| — | Bindless, occlusion culling, meshlets | Out (D14, D16, Phase 14). |

## Approach

- **Foundations before features.** T11a splits the standard shader into Bevy's
  functions with no visible change (the Phase 7 references and white furnaces
  are the proof). T11b adds `RenderCapabilities` so every later effect can turn
  itself off on a device that lacks compute or storage. T11c makes the GL 4.1
  image budget a compile-time check and frees five units.
- **Every slice is thin and verifiable**: one feature, its core tests
  (`$VP -nocache test pkg/<module>`), and where the picture is the point, one
  example with a Metal screenshot recipe in `examples/ci/pending/` for review.
  Examples are built only when related to the change, never run as a gate.
- **Binding slots are assigned up front** (spec §3.3); each slice that adds a
  forward input updates the slot table in `pkg/render/README.md` and
  `pkg/shader/slots.v` in the same commit.
- **One heavy build at a time.** Patched compiler: `VP=$(vvm which)`
  (vvm, README step 2); `VTEST_NO_BATCH=1` for large folders;
  `-nocache` against the shared module cache (PATCHES.md).
- **Off-Mac work** goes into `tasks/30-11-26-non-macos-verification-todo.md` as
  each slice lands (GL 4.3 and D3D11 references, Linux/Windows runs).

## Verification

- Per slice: the touched modules' tests; the related example builds; the Metal
  screenshot where listed. For slices touching the forward shader, the Phase 7
  3D references and both furnaces (K4).
- Before every commit: `v run tools/check.vsh`. Changed 2026-12-04 (user): from T3 on, slices are verified with focused tests and screenshots and committed; one full check runs per batch (T3–T4), before its push. Commit messages start with the
  todo id (`T11a: …`). `git pull --rebase`, push to `main`.
- End of phase: report in `tasks/`, roadmap status, spec ticked, plan and todo
  archived.
