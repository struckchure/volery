# volery.pkg.render

Bevy 0.20's render core (`crates/bevy_render`, with the camera driver, upscaling and tonemapping of `bevy_core_pipeline`) on sokol_gfx. This is the only module that imports `volery.internal.sokol_gfx` (D3), and it never imports SDL: windows reach it as `window.SurfaceHandles` (D2). Spec: [Phase 5](../docs/phases/phase-05-window-input-render-core.md).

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
| `view_target.v` | The camera driver: ordered compatible camera batches, scene-color load across batch boundaries, MSAA resolve, canonical tone pass, viewport-scissored output/clears and image targets |
| `view_hooks.v` | Outside-pass preparation, ordered background/scene/overlay draws and resolved-color batch postprocessing before/after tonemapping (stages from `volumetric_fog` to `contrast_adaptive_sharpening`), `copy_texture` (a blit standing in for texture copies), `draw_over_view_main_pass` (a colour-only pass over the paused main pass with its depth bound) |
| `lifecycle.v` | Pre-device cleanup, neutral window-surface teardown callbacks, resource release and reopen |
| `tonemapping.v` | `Tonemapping` (all of Bevy's methods), `DebandDither`, `ColorGrading`, the embedded 3D LUTs (`assets/luts`, decoded once by `tools/luts.vsh`), the tonemapping pass, defs for tonemapping in mesh shaders |
| `capabilities.v` | `RenderCapabilities` from sokol's features and limits (compute, storage, fragment storage writes, images per stage); `RenderContext.supports(effect, needs)` turns an effect off once, with one log line, on a device that lacks what it needs (D15) |
| `screenshot.v` | `Screenshot`: the composited window drawn into an RGBA8 texture, read back after commit, saved as PNG |
| `resource.v` | `GpuBuffer` (immutable or transient), `TextureFormat`, `Texture` with sampling, attachment and resolve views, `Sampler` |
| `texture_cache.v`, `fallback.v`, `globals.v` | `TextureCache` (3-frame aging), `FallbackImage` and `FallbackImageZero` in every dimension, `GlobalsUniform` |
| `render_asset.v`, `gpu_assets.v` | `RenderAssetPlugin[A, G]` with `RetryNextUpdate`, `GpuMesh`, `GpuImage` |
| `pipeline.v`, `pipeline_cache.v` | `RenderPipelineDescriptor` mapped onto `sg_pipeline_desc` (its shader named by module and defs, a compiled variant, as Bevy's shader handle and `shader_defs`), `PipelineCache` with a per-frame creation budget that remembers each shader's uniform blocks, `SpecializedRenderPipelines`, `SpecializedMeshPipelines` |
| `phase.v`, `phase_plugin.v`, `rangefinder.v` | Retained `BinnedRenderPhase` and `SortedRenderPhase` with packed keys and radix sort, the phase registry, `DirtySpecializations`, `ViewRangefinder3d` |
| `batching.v`, `gpu_component_array.v`, `draw.v`, `tracked_pass.v` | CPU batching over `GpuArrayBuffer` (storage or uniform batches), draw functions by id, `TrackedRenderPass` skipping redundant state and dropping uniform blocks the pipeline's shader does not declare (sokol rejects them; Bevy's render commands set whole bind groups) |
| `compute.v` | `ComputePipelineDescriptor` and the cache's compute pipelines, `ComputePass` (views, samplers, uniforms applied at dispatch), `StorageTexture` with per-mip storage views; compute needs `Capability.compute` |
| `shader_desc.v`, `shader_library.v` | Generated shader variants (T10) as sokol shaders; a program's own variant tables |

## Binding slots

Each Bevy bind group owns a fixed range of every sokol slot kind, so a binding's slot never depends on the shader variant (D5; constants in `shader/slots.v`):

| sokol slot kind (limit) | Group 0 view | Group 2 mesh | Group 3 material | Reserved |
|---|---|---|---|---|
| Uniform blocks (8) | 0 view, 1 globals | 2 mesh batch / first instance | 3–5 | 6–7 |
| Views: textures, storage buffers (32) | 0–15 (tonemapping LUT at 15) | 16–19 (mesh storage buffer at 16) | 20–31 | — |
| Samplers (12) | 0–2, 4–5 (LUT sampler at 5) | 3 (GL 4.1 vertex stage: joint and morph data textures) | 6–11 | — |

Phase 7's full view group (about 48 bindings in Bevy) does not fit in 16 views; packing it is a Phase 7 design task.

The concrete physical shader specializes that map without changing generic
Phase 5 material slots:

| Resource | Uniform block | View / sampler |
|---|---|---|
| Shared view bytes | Vertex 0, fragment mirror 7 | — |
| Globals / mesh instances | 1 / 2 | Mesh storage 16 when supported |
| Standard material | Fragment 3 | Material images 20–31 |
| Combined directional/local shadow array | Fragment 4 | 1 / 1 |
| Twelve-layer diffuse/specular environment | Fragment 6, bytes 64–127 | 2 / 2 |
| Physical lights and CPU cluster masks | Fragment 6, bytes 0–63 | 0 / 0 |
| Prepass depth, normals, motion vectors (`pbr::prepass::utils`; contact shadows read the depth) | — | 3, 4, 5 / 0 |
| SSAO visibility (`ScreenSpaceAmbientOcclusion`) | — | 6 / 0 |
| Contact-shadow settings (`ContactShadows`: steps, thickness, length) | Fragment 6, bytes 52–63 (`reserved.yzw`) | — |
| SSR pass only (`pbr::ssr::ssr`): settings, deferred-lit image; G-buffer depth, G-buffer, pass ids | Fragment 3 | 20 / 6; 3, 4, 5 / 0 |
| Volumetric fog pass only (`pbr::volumetric_fog::volumetric_fog`, T11w): hull transform; settings; view depth; density texture (the light table, shadows, globals and view blocks as in the forward shader) | Vertex 2; fragment 3 | 3 / 0; 20 / 6 |
| Atmosphere transmittance LUT (`ATMOSPHERE`, views with `AtmosphereSettings`; on GL 4.1 dropped last when a material is over sixteen images); the planet's record in the light table's last row from texel 1016 | — | 13 / 2 |
| Atmosphere passes only (`pbr::atmosphere::*`, T11x): parameters; light table; medium LUTs; transmittance, multiscattering, sky-view and aerial-view LUTs; sky depth; compute output (without compute the LUT passes and the environment cube's `environment_raster` are fragment programs writing colour attachment 0, T12m; the cube's face and size in block 4) | 3 | 0 / 0; 1, 2 / 1; 4–7 / 2; 8 / 0; 9 (storage) |
| Material extension (`ExtendedMaterial`) | Fragment 5 | 15 / 5 (one image; 16–19 are the mesh, joint and morph buffers) |
| Per-mesh lightmap (read with `texelFetch`) | Material metadata | 14 / 0 |
| Joints, morph weights, morph targets (`SKINNED`, `MORPH_TARGETS`): storage buffers; on GL 4.1 (`SKINS_USE_UNIFORM_BUFFERS`, T11i) `Rgba32Float` data textures of the same bytes, 1024 texels wide, read in the vertex stage (`pbr::render::deform_textures`); the prepass adds last frame's joints and weights | — | 17, 18, 19 (prepass 16, 15) / GL 4.1: 3 (vertex stage) |
| Mesh preprocessing pass only (`pbr::render::mesh_preprocess`, T11ai, compute backends): work-item count; current input, work items, output mesh array (bound at view 16 in the draws) | 0 | 3, 5, 6 (storage) |
| Visibility range (`VISIBILITY_RANGE_DITHER`, meshes with a crossfading `VisibilityRange`, T11ah): the margins as four halves in the mesh uniform's two padding words; Bevy's ranges table (mesh view binding 14) has no free view or uniform slot | Mesh instance data (block 2 / view 16) | — |
| Rect-light LTC tables (`AREA_LIGHT_LUTS`, views with a `RectLight`) | — | 8 / 2 (the environment's linear-clamp sampler) |
| Light-texture array (`LIGHT_TEXTURES`, views with a textured light) | — | 9 / 2 |
| View transmission texture (`VIEW_TRANSMISSION_TEXTURE`, transmissive items of views with `ScreenSpaceTransmission`) | — | 10 / 2 |
| Irradiance-volume atlas (`IRRADIANCE_VOLUME`, views with irradiance volumes; not on GL 4.1) | — | 11 / 2 |
| OIT word buffer (`MATERIAL_OIT_ENABLED`, transparent items of views with `OrderIndependentTransparencySettings`; read-write fragment storage: header, heads, nodes; also the resolve's; not on GL 4.1) | — | 7 / — |
| Clustered-decal array (`CLUSTERED_DECALS_ARE_USABLE`, views with clustered decals; not on GL 4.1) | — | 12 / 2 |
| Reflection-probe array (views with reflection probes: the view's environment map and its probes' maps, replacing the environment binding; count in block 6 `environment_map_info.w`, records in the light texture's last row) | Fragment 6 | 2 / 2 |
| Shadow array with PCSS (`PCSS_SAMPLERS_AVAILABLE`, views with a soft-shadowed light) | — | 1 / 0 (unfilterable, compared in the shader; no comparison sampler) |

Uniform block 7 is a stage mirror of the **same view field source and packed
bytes**, not another independently maintained view ABI. Dedicated auxiliary
pass shaders use their own small blocks; they do not bind the full forward
shader simultaneously.

The complete physical shader has at most sixteen active sampled images, the GL
4.1 limit: up to twelve material images, light/cluster table, shadow array,
environment array and lightmap. The five extension images are declared only
when the material has them (Bevy's `PBR_*_TEXTURE(S)_SUPPORTED` defs), so a
plain material uses eleven (thirteen with the LTC tables and light textures);
a `glsl410` variant over sixteen fails to compile, and the material pipeline
then drops `LIGHT_TEXTURES`, then `AREA_LIGHT_LUTS`, for that material with
one warning each. Extension maps share the nearest sampler with explicit filtering
metadata. A PBR/environment plugin opts the context's 3D views into a float
scene-linear intermediate; canonical camera post-tonemapping therefore does
not consume a seventeenth in-material LUT image. Generic-only Phase 5 apps keep
their LDR in-shader tone path and original sampler slots.

Prepared material image bindings retain asset keys and resolve current GPU
views at draw. They do not own image textures or retain views invalidated by
reload. Render-target textures have one owner in the context; prepared images
borrow them, and active-target sampling is rejected as feedback. All resource
owners release through the cleanup edge before Sokol/native surface shutdown.

These are integration contracts, not a claim that the complete Phase 6–7
native acceptance matrix has passed. See the dated integration task record.

## Divergences from Bevy

- **sokol's resource model.** Buffers are immutable or transient (rewritten every frame they are used); there are no in-place updates, so Bevy's persistent `write_buffer` uploads become transient writes. Meshes get one buffer each; Bevy's slab allocator is deferred (`benchmark.md`).
- **sRGB output.** sokol swapchains are not sRGB formats, so the upscaling blit encodes to sRGB for windows and screenshots (`OUTPUT_SRGB`). Image targets get linear values, as Bevy writes them.
- **GL orientation (D18).** As naga does for Bevy on GL, GL vertex shaders flip clip-space y and remap depth to [-1, 1] (no `glClipControl` in sokol), appended by the shader composer. Render targets are then stored top row first on every backend, so images, `gl_FragCoord` and readback need no GL cases; viewports in texture passes skip sokol's bottom-left conversion and pipelines swap the front face. The one exception is the upscaling pass into a window's default framebuffer, built with `VOLERY_GL_WINDOW` (no y flip), which is naga's flip back at presentation.
- **Render state in one heap object.** `RenderContext` holds what Bevy keeps in render-world resources. On the pinned V, resources and component ids looked up generically from the render module's extract closure resolved to the wrong type, so render's own component ids are registered in `RenderPlugin.build` (`RenderContext.ids`) and prepared assets are found with `render_assets[G]()`.
- **Tonemapping variants.** Bevy's three independent colour-grading flags are one axis of four nested sets, keeping the variant count down; the LUT has fixed slots instead of def-driven binding numbers.
- **Native-API escape hatch.** `native.v` (Phase 14 T14a) reaches Metal through sokol's native getters, as Bevy reaches wgpu's HAL: native command buffers on sokol's queue, sokol's open encoders, raw buffer and texture handles, MSL from GLSL with ray queries and mesh shaders. `testdata/native_probe.v` checks it on a real device (`VOLERY_NATIVE_PROBE=1`).
- **No render graph.** The camera driver is code (`view_target.v`): views in camera order, then tonemapping, then upscaling. Prepass, deferred and post-processing hooks come with Phases 7 and 11.

## Gaps

Device loss and recovery, per-pass GPU times on Metal (whole frame only: `gpu_timer.v`, Phase 14 T14b), GL 4.1's missing storage buffers (uniform-batch fallback in place), D3D11 and GL screenshots (wired in CI, first run pending), and the open items in [benchmark.md](../benchmark.md) (worker panic hang, RGBA8-only readback).
