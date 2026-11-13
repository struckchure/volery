# volery.render

Bevy 0.20's render core (`crates/bevy_render`, with the camera driver, upscaling and tonemapping of `bevy_core_pipeline`) on sokol_gfx. This is the only module that imports `volery.sys.sokol_gfx` (D3), and it never imports SDL: windows reach it as `window.SurfaceHandles` (D2). Spec: [Phase 5](../docs/phases/phase-05-window-input-render-core.md).

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test render     # dummy backend, no GPU needed
v run tools/shaders.vsh                        # before building anything that draws
```

```v
a.add_plugins(render.RenderPlugin{}) // render sub-app, phases, pipeline cache
a.add_plugins(render.MeshRenderAssetPlugin{}, render.ImageRenderAssetPlugin{})
w.spawn(camera.Camera3d{}) // drawn into a main texture, tonemapped, composited
w.spawn(render.Screenshot{path: 'shot.png'}) // next frame saved as PNG
```

## Files

| File | What |
|---|---|
| `render.v` | `RenderPlugin`, the render sub-app and `Render` schedule with Bevy's `RenderSystems` sets, `RenderContext` (the render world's state, a heap object), `RenderDevice` set up from a window's surface (Metal, D3D11, GL), window extraction, `PresentWindows` |
| `view.v` | Camera extraction into `ExtractedView` (order, Core2d / Core3d, viewport, clear colour, `Msaa`, `Hdr`, output mode, tonemapping, target format), `ViewUniform` |
| `view_target.v` | The camera driver: main textures shared by cameras with equal formats (first-use clear), MSAA resolve, tonemapping of HDR textures, upscaling blit per `CameraOutputMode`, image render targets |
| `tonemapping.v` | `Tonemapping` (all of Bevy's methods), `DebandDither`, `ColorGrading`, the embedded 3D LUTs (`assets/luts`, decoded once by `tools/luts.vsh`), the tonemapping pass, defs for tonemapping in mesh shaders |
| `screenshot.v` | `Screenshot`: the composited window drawn into an RGBA8 texture, read back after commit, saved as PNG |
| `resource.v` | `GpuBuffer` (immutable or transient), `TextureFormat`, `Texture` with sampling, attachment and resolve views, `Sampler` |
| `texture_cache.v`, `fallback.v`, `globals.v` | `TextureCache` (3-frame aging), `FallbackImage` and `FallbackImageZero` in every dimension, `GlobalsUniform` |
| `render_asset.v`, `gpu_assets.v` | `RenderAssetPlugin[A, G]` with `RetryNextUpdate`, `GpuMesh`, `GpuImage` |
| `pipeline.v`, `pipeline_cache.v` | `RenderPipelineDescriptor` mapped onto `sg_pipeline_desc` (its shader named by module and defs, a compiled variant, as Bevy's shader handle and `shader_defs`), `PipelineCache` with a per-frame creation budget that remembers each shader's uniform blocks, `SpecializedRenderPipelines`, `SpecializedMeshPipelines` |
| `phase.v`, `phase_plugin.v`, `rangefinder.v` | Retained `BinnedRenderPhase` and `SortedRenderPhase` with packed keys and radix sort, the phase registry, `DirtySpecializations`, `ViewRangefinder3d` |
| `batching.v`, `gpu_component_array.v`, `draw.v`, `tracked_pass.v` | CPU batching over `GpuArrayBuffer` (storage or uniform batches), draw functions by id, `TrackedRenderPass` skipping redundant state and dropping uniform blocks the pipeline's shader does not declare (sokol rejects them; Bevy's render commands set whole bind groups) |
| `shader_desc.v`, `shader_library.v` | Generated shader variants (T10) as sokol shaders; a program's own variant tables |

## Binding slots

Each Bevy bind group owns a fixed range of every sokol slot kind, so a binding's slot never depends on the shader variant (D5; constants in `shader/slots.v`):

| sokol slot kind (limit) | Group 0 view | Group 2 mesh | Group 3 material | Reserved |
|---|---|---|---|---|
| Uniform blocks (8) | 0 view, 1 globals | 2 mesh batch / first instance | 3–5 | 6–7 |
| Views: textures, storage buffers (32) | 0–15 (tonemapping LUT at 15) | 16–19 (mesh storage buffer at 16) | 20–31 | — |
| Samplers (12) | 0–5 (LUT sampler at 5) | — | 6–11 | — |

Phase 7's full view group (about 48 bindings in Bevy) does not fit in 16 views; packing it is a Phase 7 design task.

## Divergences from Bevy

- **sokol's resource model.** Buffers are immutable or transient (rewritten every frame they are used); there are no in-place updates, so Bevy's persistent `write_buffer` uploads become transient writes. Meshes get one buffer each; Bevy's slab allocator is deferred (`benchmark.md`).
- **sRGB output.** sokol swapchains are not sRGB formats, so the upscaling blit encodes to sRGB for windows and screenshots (`OUTPUT_SRGB`). Image targets get linear values, as Bevy writes them.
- **GL orientation (D18).** GL stores render targets bottom row first: the blit flips main textures, and GL vertex shaders remap depth to [-1, 1] (no `glClipControl` in sokol).
- **Render state in one heap object.** `RenderContext` holds what Bevy keeps in render-world resources. On the pinned V, resources and component ids looked up generically from the render module's extract closure resolved to the wrong type, so render's own component ids are registered in `RenderPlugin.build` (`RenderContext.ids`) and prepared assets are found with `render_assets[G]()`.
- **Tonemapping variants.** Bevy's three independent colour-grading flags are one axis of four nested sets, keeping the variant count down; the LUT has fixed slots instead of def-driven binding numbers.
- **No render graph.** The camera driver is code (`view_target.v`): views in camera order, then tonemapping, then upscaling. Prepass, deferred and post-processing hooks come with Phases 7 and 11.

## Gaps

Device loss and recovery, timestamp queries, GL 4.1's missing storage buffers (uniform-batch fallback in place), D3D11 and GL screenshots (wired in CI, first run pending), and the open items in [benchmark.md](../benchmark.md) (worker panic hang, GL image-target orientation, RGBA8-only readback).
