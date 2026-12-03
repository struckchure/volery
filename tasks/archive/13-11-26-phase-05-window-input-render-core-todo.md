# Todo: Phase 5 — Window, input, render core

Spec: [docs/phases/phase-05-window-input-render-core.md](../../docs/phases/phase-05-window-input-render-core.md) · Plan: [13-11-26-phase-05-window-input-render-core-plan.md](13-11-26-phase-05-window-input-render-core-plan.md)

- [x] **T1 — inventory** (folded into each task; deferred tests in `benchmark.md`).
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
- [x] **T13 — views and core pipeline.**
  - [x] T13a: camera extraction into `ExtractedView` (order, Core2d/Core3d, viewport, clear colour), `ViewUniform`, per-window camera driver (clear to the first camera's colour or `ClearColor`, view draw hooks in each viewport), `window/clear_color`.
  - [x] T13b: view targets (main texture rgba8 sRGB or rgba16 float for `Hdr`, `Msaa` samples with resolve, per-view depth, first-use clear shared across cameras), upscaling blit with sRGB output encoding onto the swapchain; runs on Metal without validation errors.
  - [x] T13c: tonemapping pass for HDR cameras with Bevy's camera defaults (Camera3d TonyMcMapface + deband, Camera2d linear) and `ColorGrading`; output-mode blend per camera; image render targets (render-attachment texture replaces the image's `GpuImage`; linear values as Bevy writes); sRGB encoding only for windows and screenshots; GL render-target y-flip; `window/window_settings`; cube checkpoint met by T14b. Verified on Metal by readback: image target (54, 54, 200) for linear (0.214, 0.214, 0.787); HDR Reinhard (213, 156, 85) for (2, 0.5, 0.1).
- [x] **T14 — materials and mesh pipeline.**
  - [x] T14a: `volery.material`: `Uniform` / `Texture` / `Sampler` / `Key` attributes, std140 packer, `layout_of`, `pack_uniforms`, `material_key`, `AlphaMode` and phase routing.
  - [x] T14b: `volery.pbr`: `MaterialProperties`, `MaterialPlugin[M]`, `MeshMaterial3d`, `MeshPipelineKey` (Bevy's bits), mesh uniforms through `GpuArrayBuffer`, view and mesh bindings, `None` textures on `FallbackImage`, `RetryNextUpdate`; extraction, specialise, queue (Opaque3d / AlphaMask3d / Transparent3d), draw as a view hook; `examples/shader/shader_material`, `shader_defs` (program shaders in `assets/shaders`, `render.ShaderVariantsPlugin`). Deferred: material bind-group reuse across frames, mesh layouts with gaps in attribute locations (sokol needs contiguous slots), image changes re-preparing their materials.
- [x] **T15 — screenshots and CI harness.**
  - [x] T15a: `dev_tools.ci_testing` (Bevy's config format through the RON reader, fixed frame time, events by frame, `ScreenshotRequest` and custom messages), `tools/imgdiff.vsh`.
  - [x] T15b: `render.Screenshot` (spawn with a path; the composited window is drawn into an RGBA8 texture, read back after commit and saved as PNG), ci_testing spawns screenshots (`ScreenshotAndExit` exits the next frame); verified on Metal: a cleared window reads back sRGB (127, 127, 229) for (0.5, 0.5, 0.9).
  - [x] T15c: reference images reviewed, CI jobs on Metal, D3D11, GL running examples with `CI_TESTING_CONFIG` and `tools/imgdiff.vsh`. `tools/screenshots.vsh` with Metal references for all ten render examples; the Linux GL and Windows D3D11 / GL jobs run it (first results with the next push).
- [x] **T16 — render acceptance examples.** `shader/animate_shader`, `shader/fallback_image`, `shader_advanced/custom_vertex_attribute`, `custom_shader_instancing`, `specialized_mesh_pipeline`, `custom_phase_item`, each with a screenshot gate.
- [x] **T17 — report.** `render/README.md`, `docs/modules.md`, roadmap status, spec results; open items in `benchmark.md`.
