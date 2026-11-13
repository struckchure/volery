# Todo: Phase 5 — Window, input, render core

Spec: [docs/phases/phase-05-window-input-render-core.md](../docs/phases/phase-05-window-input-render-core.md) · Plan: [13-11-26-phase-05-window-input-render-core-plan.md](13-11-26-phase-05-window-input-render-core-plan.md)

- [ ] **T1 — inventory** (folded into each task; deferred tests in `benchmark.md`).
- [x] **T2 — window** (track A).
- [x] **T3 — input** (track A).
- [x] **T4 — SDL backend** (track A).
- [x] **T5 — input examples** (track A). `window/clear_color` and `window/window_settings` moved to T13: they need a camera's clear colour.
- [x] **T6 — sub-apps and extract** (track B).
- [x] **T7 — mesh** (track B).
- [x] **T8 — camera** (track B).
- [x] **T9 — shader preprocessor** (track B).
- [x] **T10 — shader build and slot map.**
- [x] **T11 — render core.** Slab allocator and bytes-per-frame budget deferred (benchmark.md).
- [x] **T12 — pipelines, phases, batching.** `GpuComponentArrayBufferPlugin` (main-world sync, `ShaderBuffer`), GPU preprocessing and multidraw deferred (benchmark.md).
- [ ] **T13 — views and core pipeline.**
  - [x] T13a: camera extraction into `ExtractedView` (order, Core2d/Core3d, viewport, clear colour), `ViewUniform`, per-window camera driver (clear to the first camera's colour or `ClearColor`, view draw hooks in each viewport), `window/clear_color`.
  - [x] T13b: view targets (main texture rgba8 sRGB or rgba16 float for `Hdr`, `Msaa` samples with resolve, per-view depth, first-use clear shared across cameras), upscaling blit with sRGB output encoding onto the swapchain; runs on Metal without validation errors.
  - [ ] T13c: tonemapping (embedded LUTs), output-mode blend per camera, image render targets, GL render-target y-flip, `window/window_settings`, the cube checkpoint.
- [ ] **T14 — materials and mesh pipeline.**
  - [x] T14a: `volery.material`: `Uniform` / `Texture` / `Sampler` / `Key` attributes, std140 packer, `layout_of`, `pack_uniforms`, `material_key`, `AlphaMode` and phase routing.
  - [ ] T14b: `MaterialProperties`, `MaterialPlugin[M]`, `MeshMaterial3d`, `MeshPipeline` and key, mesh and view bindings, fallback textures, `RetryNextUpdate` (needs T10 and T12).
- [ ] **T15 — screenshots and CI harness.**
  - [x] T15a: `dev_tools.ci_testing` (Bevy's config format through the RON reader, fixed frame time, events by frame, `ScreenshotRequest` and custom messages), `tools/imgdiff.vsh`.
  - [ ] T15b: `Screenshot` capture through view-target readback, saving PNGs, reference images, CI jobs on Metal, D3D11, GL (needs T13b).
- [ ] **T16 — render acceptance examples.**
- [ ] **T17 — report.**
