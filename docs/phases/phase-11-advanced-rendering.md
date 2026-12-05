# Phase 11 — Advanced rendering

> **Status:** done on macOS 2026-12-05 (reviewed Metal references owed; [report](../../tasks/05-12-26-phase-11-advanced-rendering-report.md)) · 2026-12-03 · Mohammed. Builds on Phase 7 (done on macOS 2026-12-03, including C7: GL renders top row first) and Phase 10 (skinning, morph targets).
> **Roadmap:** [Phase 11](../../roadmap.md#phase-11--advanced-rendering) · **Decisions exercised:** D14 (sokol gaps), D15 (GLES3 / reduced tier), D16 (binding arrays), D17 (OIT), D18 (GL clip space)
> **Bevy reference:** `docs/bevy/06-pbr-lighting-effects.md` (§3.2, §4, §8–§16, §18–§21), `05-render-core.md`
> **Upstream sources:** `.ref/bevy/crates/bevy_pbr` (`render/pbr_*.wesl`, `extended_material.rs`, `deferred`, `ssao`, `ssr`, `contact_shadows.rs`, `ltc`, `bluenoise`, `light_probe`, `decal`, `volumetric_fog`, `atmosphere`, `transmission`), `bevy_core_pipeline` (`oit`, `prepass`), `bevy_post_process` (`dof`, `motion_blur`, `auto_exposure`, `effect_stack`), `bevy_anti_alias` (`smaa`, `taa`, `contrast_adaptive_sharpening`), `bevy_sprite_render/src/mesh2d/extended_material.rs`, `examples/3d`, `examples/shader`, `examples/testbed/3d.rs`

## 1. Goal

The rest of Bevy 0.20's 3D feature table that sokol can carry: `ExtendedMaterial` (3D and 2D), deferred shading and motion vectors, SSAO, SSR and contact shadows, rectangular area lights and PCSS, transmission, light probes and irradiance volumes, decals, volumetric fog and the atmosphere, order-independent transparency, Bevy's remaining post-processing and anti-aliasing, skinned and morphed meshes in every pass, and the debug views. Each feature behaves like Bevy's on Metal, D3D11 and desktop GL 4.3+. On macOS GL 4.1 the features that need compute or storage are switched off, as Bevy does on WebGL2 (D15).

## 2. Scope

| Area | What |
|---|---|
| Shader structure | The standard forward shader split into Bevy's callable functions: `PbrInput`, `pbr_input_from_standard_material`, `alpha_discard`, `apply_pbr_lighting`, `main_pass_post_lighting_processing` (`pbr_types`, `pbr_fragment`, `pbr_functions`), and the prepass equivalents (`pbr_prepass_functions`). Output identical to today's shader. |
| `ExtendedMaterial` | `ExtendedMaterial[B, E]` with Bevy's `MaterialExtension` hooks (vertex, fragment, prepass and deferred shaders, `alpha_mode`, `enable_prepass`, `enable_shadows`, `specialize`); shadow and prepass extraction for any registered material, not only `StandardMaterial`. `ExtendedMaterial2d[B, E]` over `Material2d` (`ColorMaterial`). |
| Skinning and morphs | Skinned and morphed meshes in the depth/normal prepass, the shadow passes and the motion-vector prepass (previous-frame joints and weights). A no-storage path for GL 4.1: joints in a uniform array, morph deltas in a texture (Bevy's path where storage buffers are missing). |
| Prepass and deferred | Motion-vector prepass (`MotionVectorPrepass`, previous view and transforms); `DeferredPrepass` with Bevy's G-buffer (`Rgba32Uint` packed `PbrInput`, `R8Uint` lighting pass id), the deferred lighting pass, `OpaqueRendererMethod` and `DefaultOpaqueRendererMethod`. |
| Screen space | `ScreenSpaceAmbientOcclusion` (VBAO, compute, Bevy's quality levels and its temporal-denoise hook), `ScreenSpaceReflections` (deferred only), `ContactShadows` (inline raymarch in `apply_pbr_lighting`), interleaved gradient noise where Bevy's optional `bluenoise_texture` feature loads NVIDIA's STBN texture (not shipped: non-commercial licence, plan decision 6). |
| Lights | `RectLight` with the LTC lookup tables (`area_light_luts`), PCSS (`soft_shadow_size`, blocker search), light textures (`PointLightTexture`, `SpotLightTexture`, `DirectionalLightTexture`) in one array texture (D16). |
| Materials | Specular and diffuse transmission with the blit-based transmissive phase (`ScreenSpaceTransmission` steps and quality); Bevy's examples for the material features already in the shader (anisotropy, clearcoat, specular tint, parallax). |
| Light probes | `LightProbe` with `EnvironmentMapLight` reflection probes, parallax-corrected cubemaps (`pccm`), `IrradianceVolume`, blending of up to 8 probes per fragment through a probe array and a 3D atlas (D16), `GeneratedEnvironmentMapLight` (compute filtering), `rotate_environment_map`, mixed lighting with lightmaps. |
| Decals | `ForwardDecal` (depth prepass), `ClusteredDecal` with base-colour, normal, metallic-roughness and emissive maps in fixed-size array textures (D16). |
| Fog and sky | `VolumetricFog`, `VolumetricLight`, `FogVolume` (raster per volume, 3D density textures), scrolling fog; `Atmosphere` on a planet entity with `ScatteringMedium` and per-camera `AtmosphereSettings` (compute LUTs, 3D storage textures, sky blended with grey transmittance, D14), `AtmosphereEnvironmentMapLight`. |
| Transparency | `OrderIndependentTransparencySettings`: per-pixel linked lists written from the fragment stage, resolve pass (D17). |
| Post-processing | `DepthOfField` (Gaussian and bokeh), `MotionBlur`, `AutoExposure` (compute histogram), the effect stack (`ChromaticAberration`, `Vignette`, `LensDistortion` as Bevy 0.20 has them), the `color_grading` and `post_processing` examples on the existing `ColorGrading`. |
| Anti-aliasing | SMAA (presets, area and search LUTs), TAA (jitter, history, `TemporalAntiAliasing`), CAS (`ContrastAdaptiveSharpening`). |
| GPU-driven, within D14 | `VisibilityRange` (CPU, with dithered cross-fade); compute mesh preprocessing (Bevy's `PreprocessingOnly`: per-instance data built on the GPU, CPU culls and draws) on compute backends. |
| Debug views | Normals, cascades and clusters visualisers as Bevy 0.20 ships them: the render debug overlay (`RenderDebugOverlay`, its normals, depth, motion-vector and G-buffer modes) and the forward shader's `DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES` and `CLUSTERED_FORWARD_DEBUG_*` defs. |
| testbed | Bevy's `testbed/3d` remaining scenes (Light, Bloom, Gltf, Animation, Gizmos, GltfCoordinateConversion, RenderLayers), moved here from Phase 7's G2. |

**Out of scope:** GPU occlusion culling, GPU light clustering and indirect draws (D14: no indirect draws in sokol; CPU culling and clustering stay the path everywhere, a recorded divergence from Bevy's desktop default); bindless materials (`shader_material_bindless`, `extended_material_bindless`: D16 keeps Bevy's non-bindless path); meshlets, Solari, DLSS (Phase 14); WebGL2/GLES3 builds (Phase 12; the D15 switches this phase adds are reused there); `.glsl` hot reload (Phase 13).

## 3. Design

### 3.1 Render core as it is

- **sokol_gfx (vendored, unpatched, D3/D14).** Per stage: 32 views (textures, storage buffers, storage images), 12 samplers, 8 uniform blocks; 8 colour attachments (4 portable). Compute, storage buffers and storage images need GL 4.3; macOS stops at GL 4.1 (`sokol_gfx.h:1743`). Fragment shaders may write storage buffers, provided the buffer has no other role in the same pass (`sokol_gfx.h:1855`), which is what OIT needs. No indirect draws, no cube-map arrays, no texture copies (the Phase 5 blit replaces them), no dual-source blending.
- **Shaders compile at run time** (`pkg/shader`: our GLSL 450 preprocessor with WESL-style imports and `@if`, glslang to SPIR-V, SPIRV-Cross to MSL, HLSL 5, GLSL 410 or 430). A variant compiles on first use; new effects add shader modules under `shaders/` and need no build step. sokol-shdc is out of the build.
- **Binding slots** (`pkg/shader/slots.v`, `pkg/render/README.md`). The forward `standard_material` program uses all 8 uniform blocks (0 view VS, 1 globals, 2 mesh, 3 material — 41 vec4s, 43 since T11q, 4 shadow, 5 environment, 6 physical lighting, 7 view FS) and all 12 samplers. Views 0–2, 14, 16–19 (mesh, joint and morph buffers, Phase 10) and 20–31 are in use; **views 3–13 and 15 are free** (15 is the tonemapping LUT's, unused in scene-linear 3D; T11d gives it to extensions). On GL 4.1 the program already samples 16 images, the limit there.
- **CPU paths stay**: CPU frustum culling, CPU batching, CPU light clustering into a data texture (view 0), read with `texelFetch`.
- **Hooks**: effects attach to the camera driver through `RenderContext.add_before_view_hook`, `add_background_view_hook`, `add_overlay_view_hook` and `add_view_batch_hook` (post-processing stages before and after tonemapping), as bloom and FXAA do.

### 3.2 Backend tiers

A `render.RenderCapabilities` resource is filled from `sg_query_features()` / `sg_query_limits()` when the device is created: `compute`, `storage_buffers`, `fragment_storage_write`, `max_fragment_images` (16 on GL 4.1). Each effect plugin declares what it needs; when the device lacks it, the plugin logs once through the D8 fallback handler and the effect is off for that device, as Bevy does on WebGL2 (D15).

| Feature | Metal, D3D11, GL 4.3+ | macOS GL 4.1 |
|---|---|---|
| ExtendedMaterial, transmission, rect lights, PCSS, light textures, forward decals, contact shadows, motion vectors, deferred, SSR, volumetric fog, DoF, motion blur, effect stack, SMAA, TAA, CAS, visibility ranges, debug views | On | On within the 16-image budget (§3.3) |
| SSAO, generated environment maps, atmosphere, auto exposure, OIT, GPU preprocessing | On | Off (compute or storage) |
| Clustered decals, multi-probe blending, irradiance volumes | On | Off (image budget; Bevy has them off on WebGL2) |
| Skinning, morph targets | Storage buffers | Joint, weight and morph-target data textures (§3.6) |

### 3.3 Binding budget for new forward-shader inputs

Every new input the forward shader reads takes one of the free views (3–13) and **shares an existing sampler**; there is no sampler slot left. Group-0 samplers get fixed roles: 0 nearest-clamp (data textures, prepass and SSAO textures), 2 linear-clamp (environment and probe arrays, LUTs, decal and light-texture arrays), 1 comparison (shadows). The table is extended in `pkg/render/README.md` as each slice lands, and the shader build checks it.

| Input | View | Sampler | Slice |
|---|---|---|---|
| Prepass depth, normals, motion vectors (when the key asks) | 3, 4, 5 | 0 | T11h, T11k |
| SSAO texture | 6 | 0 | T11l |
| Blue noise (STBN array): not shipped (plan decision 6, NVIDIA's licence is non-commercial); interleaved gradient noise instead, view 7 free | 7 | 0 | — |
| LTC LUTs (2-layer array) | 8 | 2 | T11n |
| Light textures (array) | 9 | 2 | T11p |
| Transmission (view colour copy) | 10 | 2 | T11q |
| Irradiance volume atlas (3D) | 11 | 2 | T11t |
| Decal arrays (base, normal, MR, emissive as layers of one array per size) | 12 | 2 | T11v |
| Volumetric fog / atmosphere transmittance | 13 | 2 | T11w–T11y |
| Extension image (`ExtendedMaterial`, one) | 15 (the tonemapping LUT's, unused in scene-linear 3D) | 5 | T11d |
| OIT heads, nodes, counter and settings (one read-write fragment storage buffer: an 8-word header, then heads, then nodes; T11z) | 7 (left free by the blue noise) | — | T11z |

**GL 4.1 image budget.** The program's sampled images are counted per variant; a variant over 16 on `glsl410` fails at compile time with the list of inputs. To make room, the five extension-material images (anisotropy, three clearcoat maps, specular colour) move behind shader defs set only when the material has those textures, as Bevy gates them with cargo features (`pbr_anisotropy_texture`, `pbr_multi_layer_material_textures`, `pbr_specular_textures`). A material without them frees five units for the new inputs (T11c).

**Uniform data.** All eight uniform blocks are taken, so per-view effect settings (SSAO on, contact-shadow steps, fog-volume and probe counts, OIT layer limits) grow the physical-lighting block 6 from 64 bytes to a fixed `ViewEffects` layout, and per-object records (rect lights, probes, decals, fog volumes) become extra rows of the view-0 data texture, clustered by the CPU like lights (Bevy clusters probes and decals as clusterable objects).

### 3.4 Splitting the standard shader (T11a)

Today `shaders/pbr/render/standard_material.glsl` is one `main()`. It becomes Bevy's structure, function for function:

- `pbr::render::pbr_types` — `PbrInput`, `StandardMaterial` flags as Bevy's `STANDARD_MATERIAL_FLAGS_*` bits, `pbr_input_new()`.
- `pbr::render::pbr_fragment` — `pbr_input_from_vertex_output(in, is_front, double_sided)`, `pbr_input_from_standard_material(in, is_front)` (UV transforms, parallax, alpha, normal mapping, extension maps).
- `pbr::render::pbr_functions` — `alpha_discard`, `apply_pbr_lighting` (lights with clusters and shadows, ambient, lightmap, environment; later SSAO, contact shadows, transmission, probes, decals), `main_pass_post_lighting_processing` (fog, alpha premultiply; tonemapping when the view is LDR).
- `standard_material.glsl` keeps a ten-line `main` calling them, exactly like Bevy's `pbr.wesl`.

Proof: every Metal reference that uses `StandardMaterial` (the screenshot gate's 3D recipes) and both white furnaces pass unchanged before and after, and the GL 4.1 build of the program still fits 16 images.

### 3.5 ExtendedMaterial (T11d, T11e, T11g)

```v
// Per extension type, read at compile time (Bevy's `MaterialExtension` trait):
@[volery.pbr.MaterialExtension(fragment: 'shaders/extended_material.glsl')]
struct MyExtension {
	quantize_steps u32 @[material.Uniform: 100]
}

a.add_plugins(pbr.ExtendedMaterialPlugin[MyExtension]{}) // Bevy: MaterialPlugin::<ExtendedMaterial<StandardMaterial, MyExtension>>
w.spawn(pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, MyExtension]]{handle})
```

- **Bindings (T11d, as built).** Bevy starts extension bindings at 100; here they follow the base's in fixed slots. The extension's uniform fields (`material.Uniform: 100`) form one std140 block in **uniform block 5**, freed by moving the environment's 64 bytes into the per-view fragment block 6 (now 128 bytes: physical lighting, then environment). One extension image (`material.Texture: 100`) goes to view 15 and one extension sampler (`material.Sampler: 100`) to sampler 5: the tonemapping LUT's slots, unused in scene-linear 3D views, and the forward shader's only free ones. Views 16–19 hold the mesh, joint and morph buffers (Phase 10), so the first draft's views 17–19 clashed with skinned and morphed meshes (fixed 2026-12-03). More is a preparation error naming the field; use an array texture for more images. The extension shader declares `layout(binding = 5) uniform ...` as Bevy's declares `@binding(100)`; sokol uniform blocks hold float and int members only, so a `u32` field is an `int` in GLSL.
- **Shader.** The extension program uses `pbr::render::standard_vertex` (the standard vertex stage, which passes the mesh flags) and the T11a functions; the sample-type hints for StandardMaterial's unfilterable bindings live in `pbr_fragment`, so extension shaders inherit them. `MATERIAL_EXTENSION` is defined for extension programs.
- **Plugin.** `ExtendedMaterialPlugin[E]` registers `MaterialPlugin[ExtendedMaterial[StandardMaterial, E]]` with the standard preparation and bindings plus the extension's; the base is StandardMaterial only. A type alias of the generic instance makes the pinned V emit two C names for one type, so examples write the full type.
- **Pipeline key**: base key and defs, plus the extension's `@[material.Key]` fields and its `specialize` defs.
- **Shadows and prepass for any material (T11e, as built).** StandardMaterial and each `ExtendedMaterialPlugin[E]` register a `PrepassMaterialSource` for the main world: the material's component and asset ids, a reader that returns the StandardMaterial the auxiliary passes draw (an extension's base, as Bevy's default prepass and shadow shaders do), and the `prepass` / `shadows` flags (Bevy's `enable_prepass()` / `enable_shadows()` methods on the material or extension, found at compile time; V allows only one `volery.pbr.*` attribute per struct, so not attributes). Attribute-driven custom materials register a source too (T11h): an untextured StandardMaterial of their alpha mode, as Bevy's default prepass draws them. The snapshot shared by shadows and prepasses iterates the sources instead of reading `MeshMaterial3d[StandardMaterial]`. A custom prepass fragment shader for an extension comes with deferred (T11j).
- **2D (T11g, as built).** `ExtendedMaterial2d[B, E]` with `MaterialExtension2d`, over `ColorMaterial`, added by `ExtendedMaterial2dPlugin[E]`; as in Bevy the extension's fragment shader replaces ColorMaterial's, and `sprite_render::color_material_functions` (`color_material_color`, `color_material_alpha`, `color_material_output`) lets it reuse ColorMaterial's steps. Slots (`pbr.ExtensionSlots`): uniform block 4, views 21–23, sampler 7. Bevy has no 2D extended-material example; `examples/2d/extended_material_2d.v` is Volery's.

### 3.6 Skinning and morphs everywhere (T11f, T11h, T11i)

- The prepass and shadow vertex stages import `skinning` and `morph` as the forward stage does; the mesh pipeline key's `SKINNED` / `MORPH_TARGETS` bits reach the shadow and prepass pipeline keys; shadow-casting skinned meshes use skinned bounds.
- **Motion vectors**: the joint and weight buffers keep the previous frame's values (Bevy's `SkinUniforms` previous buffer, `MorphUniforms` previous weights), bound when `MOTION_VECTOR_PREPASS` is on.
- **GL 4.1**: joints in a uniform array of 256 matrices (`MAX_JOINTS`, Bevy's uniform path) in the mesh block's free space or a dedicated data texture, and morph deltas in an `Rgba32Float` texture indexed by vertex and target (Bevy's morph texture). Closes the non-macOS todo's GL 4.1 item.
- **GL 4.1, as built (T11i).** Data textures for all three: the joints, the morph weights (with their descriptors) and each mesh's displacements are `Rgba32Float` textures 1024 texels wide holding the storage buffers' bytes, in the same views 17–19 (the prepass's previous joints and weights in 16 and 15), read with `texelFetch` (`pbr::render::deform_textures`, under Bevy's `SKINS_USE_UNIFORM_BUFFERS`). Uniform joints do not fit: sokol's GL uniform blocks are plain uniforms, GL 4.1 gives a vertex stage 1024 vectors, and the 64-mesh batch in block 2 already takes 705. The vertex-stage sampler is slot 3, freed by reading the lightmap (only ever `texelFetch` and `textureSize`) through the group-0 nearest sampler 0.

### 3.7 Deferred (T11j)

Bevy's G-buffer as is: `Rgba32Uint` with `PbrInput` packed by `pbr_deferred_functions` (base colour, emissive, roughness/metallic/reflectance, normal octahedral, occlusion, flags) and an `R8Uint` deferred-lighting-pass-id target. The deferred lighting fragment calls the same `apply_pbr_lighting` as forward, which is why T11a comes first. sokol supports `RGBA32UI` and `R8UI` attachments on every backend.

As built, two divergences from Bevy:

- **A separate G-buffer pass with its own depth.** Bevy writes the G-buffer in the depth prepass itself. sokol pipelines must match a pass's attachments exactly, so the G-buffer is a second pass (`render.begin_gbuffer_pass`) that draws the material's own fragment stage with `DEFERRED_PREPASS`. It clears and writes its own `depth32_float` target: the forward vertex stage computes clip positions differently from the prepass (`clip_from_world * (world_from_local * p)` against a CPU `clip_from_local`), so a depth-equal test against the prepass depth dropped about 1.6 % of the fragments.
- **Pass ids by discard.** The lighting pass is one fullscreen triangle at the start of the main pass. It discards pixels whose id is not its own (Bevy: the id as depth plus a depth-equal test; sokol has no `Depth16Unorm`) and writes the G-buffer depth as `gl_FragDepth`, so forward items drawn after it depth-test against the deferred surfaces.

Deferred needs `Msaa.off` (as in Bevy; otherwise one D8 error and the camera stays forward). `ExtendedMaterial` items stay forward until an extension can write its own G-buffer fragment.

**SSR (T11m).** Bevy's SSR reads the main texture after the deferred lighting pass and writes the other post-process texture before the forward draws. Volery's lighting pass runs inside the main pass, so with `ScreenSpaceReflections` it renders off screen before the main pass (`DEFERRED_LIGHTING_OFFSCREEN`, no depth attachment, cleared to the camera's clear colour) and the SSR pass (`pbr::ssr::ssr`) draws into the main pass in its place: lit colour plus reflections on the lighting pass id only, writing the G-buffer depth. The raymarch reads the G-buffer pass's depth, so forward items are not reflected (in Bevy they are not drawn yet either). SSR's own bindings take the material range (Bevy's group 2): settings in block 3, the lit image in view 20 with a linear sampler in slot 6.

### 3.8 OIT (T11z)

D17 unchanged. sokol now allows fragment-writable storage buffers on Metal, D3D11 and GL 4.3+, so Bevy's linked lists port directly: heads (one u32 per pixel) and nodes in storage buffers bound only to the transparent pass, `atomicAdd` / `atomicExchange` from GLSL through SPIRV-Cross. The first step of the slice confirms the atomics translate and run on Metal through our run-time compiler; only if they fail does that backend fall back to weighted blended OIT (D17). Off on GL 4.1. With MSAA: error through D8, camera renders without OIT.

As built (T11z): the atomics translate (MSL `atomic_fetch_add_explicit` / `atomic_exchange_explicit` on `device atomic_uint*`, HLSL 5 `RWByteAddressBuffer` `InterlockedAdd` / `InterlockedExchange` at `u1`, GLSL 4.3 unchanged) and run on Metal, so no weighted blended fallback. Three divergences from Bevy: (1) one storage buffer per view at view 7 holds the node counter, capacity, alpha threshold and target size (an 8-word header written when the buffer is made), the heads and the nodes, since view 7 is the forward shader's only free view and sokol storage buffers hold one flexible array of a struct; (2) the material program forces early fragment tests (`layout(early_fragment_tests) in;`), so fragments behind opaque ones never reach the lists and neither the draw nor the resolve tests depth by hand; (3) the resolve runs after the transparent phase in a new pass (`render.restart_view_main_pass` ends and resumes the main pass), as sokol forbids reading a fragment-written buffer in the same pass and Bevy's resolve node is its own pass.

### 3.9 Post-processing and AA order

The camera driver gains Bevy's 0.20 ordering: prepass → deferred → main opaque → transmissive → transparent (or OIT resolve) → TAA → motion blur → bloom → DoF → effect stack → auto exposure → tonemapping → SMAA / FXAA → CAS → upscaling. Each is a `ViewBatchHook` at a named `PostProcessStage` (T11aa, as built): `early_post_process` (TAA), `motion_blur`, `bloom`, `depth_of_field`, `effect_stack`, `auto_exposure`, then the tonemapping pass, `after_tonemapping` (FXAA, SMAA), `contrast_adaptive_sharpening`. Corrected 2026-12-04 from Bevy's source (`bevy_post_process`, `bevy_anti_alias`): the first draft had TAA → DoF → motion blur → bloom and the effect stack after tonemapping, but Bevy schedules `motion_blur.before(bloom)`, `depth_of_field.after(bloom)`, `post_processing.after(depth_of_field).before(tonemapping)` and `auto_exposure.before(tonemapping)`.

## 4. Dependencies

Phase 7 (forward PBR, shadows, prepass, bloom, FXAA), Phase 10 (skinning, morphs), Phase 5 (blit, hooks, pipeline cache), Phase 6 (`Material2d` for `ExtendedMaterial2d`). **Phase 7 close-out C7** (GL image-target orientation) landed 2026-12-03 (`605afc3`, naga's y flip), so GL screenshots of features that sample a camera's own render targets (transmission, SSR, deferred, TAA history) no longer wait on it.

**C dependencies:** none new. Assets Bevy ships as embedded data (LTC LUTs, SMAA area and search textures) are copied from `.ref/bevy` into `assets/` under their licences (Bevy's MIT/Apache; SMAA MIT). STBN blue noise is not: NVIDIA's licence is non-commercial (checked in T11k, plan decision 6), so Volery takes Bevy's default interleaved gradient noise, decoded once like the tonemapping LUTs (`tools/luts.vsh`).

## 5. Tasks

Slices and their order are in the [plan](../../tasks/archive/03-12-26-phase-11-advanced-rendering-plan.md) and [todo](../../tasks/archive/03-12-26-phase-11-advanced-rendering-todo.md) (todo ids in brackets).

- [x] **T1 — foundations**: standard shader split, backend tiers, GL 4.1 image budget [T11a–T11c].
- [x] **T2 — ExtendedMaterial** 3D forward, shadows and prepass for any material, 2D [T11d, T11e, T11g]; `shader/extended_material`.
- [x] **T3 — skinning and morphs** in prepass, shadows, motion vectors; GL 4.1 path [T11f, T11i; previous-frame joints in T11h].
- [x] **T4 — motion vectors and deferred** [T11h, T11j]; `3d/deferred_rendering`, `shader/shader_prepass`.
- [x] **T5 — screen space**: blue noise, SSAO, contact shadows, SSR [T11k–T11m]; `3d/ssao`, `3d/contact_shadows`, `3d/ssr`.
- [x] **T6 — lights**: rect lights, PCSS, light textures [T11n–T11p]; `3d/rect_light`, `3d/pcss`, `3d/light_textures`.
- [x] **T7 — materials**: transmission; anisotropy, clearcoat, specular tint, parallax examples [T11q, T11r]; `3d/transmission`, `3d/anisotropy`, `3d/clearcoat`, `3d/specular_tint`, `3d/parallax_mapping`.
- [x] **T8 — light probes** [T11s–T11u]; `3d/reflection_probes`, `3d/pccm`, `3d/irradiance_volumes`, `3d/light_probe_blending`, `3d/rotate_environment_map`, `3d/mixed_lighting`.
- [x] **T9 — decals** [T11v]; `3d/decal`, `3d/clustered_decals`, `3d/clustered_decal_maps`.
- [x] **T10 — fog and atmosphere** [T11w–T11y]; `3d/volumetric_fog`, `3d/fog_volumes`, `3d/scrolling_fog`, `3d/atmosphere`.
- [x] **T11 — OIT** [T11z]; `3d/order_independent_transparency`.
- [x] **T12 — post-processing** [T11aa–T11ad]; `3d/depth_of_field`, `3d/motion_blur`, `3d/auto_exposure`, `3d/color_grading`, `3d/post_processing`.
- [x] **T13 — anti-aliasing** [T11ae–T11ag]; `3d/anti_aliasing` (all modes but DLSS).
- [x] **T14 — GPU-driven within D14** [T11ah, T11ai]; `3d/visibility_range`, `shader/automatic_instancing`.
- [x] **T15 — debug views** [T11aj]; `3d/deferred_rendering` (the overlay's G-buffer normals).
- [x] **T16 — testbed/3d scenes, report** [T11ak, T11al].

## 6. Acceptance

| Gate | Passes when |
|---|---|
| K1 — features | §2 implemented; each slice's core tests pass (`v -W test` of the touched modules) |
| K2 — screenshots | Each acceptance example matches a reviewed Metal reference (`tools/screenshots.vsh`); GL 4.1 runs where §3.2 keeps the feature on; GL 4.3 and D3D11 recorded in the non-macOS todo |
| K3 — testbed (exit) | The `testbed/3d` scenes match Volery's reviewed Metal references (§8 Q3) |
| K4 — no regressions | The Phase 7 references and white furnaces pass after T11a and after every slice touching the forward shader |
| K5 — checks | ~~`tools/check.vsh` green~~ Replaced 2026-12-05 (user): focused tests and the affected examples per commit |

Examples (names checked against Bevy 0.20.1's `examples/`): `shader/extended_material`, `shader/shader_prepass`, `shader/automatic_instancing`, and in `3d/`: `deferred_rendering`, `ssao`, `ssr`, `contact_shadows`, `rect_light`, `pcss`, `light_textures`, `transmission`, `anisotropy`, `clearcoat`, `specular_tint`, `parallax_mapping`, `reflection_probes`, `pccm`, `irradiance_volumes`, `light_probe_blending`, `rotate_environment_map`, `mixed_lighting`, `decal`, `clustered_decals`, `clustered_decal_maps`, `volumetric_fog`, `fog_volumes`, `scrolling_fog`, `atmosphere`, `order_independent_transparency`, `depth_of_field`, `motion_blur`, `auto_exposure`, `color_grading`, `post_processing`, `anti_aliasing`, `visibility_range`; `testbed/3d`. Not ported: `occlusion_culling` (D14), `meshlet`, `solari`, `solari_reflections` (Phase 14), `*_bindless` (D16).

Bevy tests to port where they exist: `bevy_pbr` deferred packing (`pbr_deferred_types`), LTC and light-probe unit tests, `bevy_light` cluster tests extended to probes and decals, `tests/3d/no_prepass.rs`.

## 7. Rust-shaped designs replaced

| Bevy | V |
|---|---|
| `ExtendedMaterial<B, E: MaterialExtension>`, trait default methods for shaders and flags | Generic struct `ExtendedMaterial[B, E]` registered by `ExtendedMaterialPlugin[E]`; the extension's shader from a `@[volery.pbr.MaterialExtension(...)]` attribute read at compile time |
| `#[uniform(100)]` binding offsets to avoid colliding bind-group entries | Extension bindings 100+ mapped to fixed free slots (`pbr.ExtensionSlots`): 3D uniform block 5, view 15, sampler 5; 2D block 4, views 21–23, sampler 7 |
| `AsBindGroup` combined bind groups (`combined_bind_group`) | Concatenated slot tables generated at compile time |
| Shadow / prepass systems generic over `M: Material` (one monomorphised system per material) | One extractor over a runtime list of `PrepassMaterialSource` records, registered by each `MaterialPlugin[M]` |
| `#[cfg(feature = "...")]` texture bindings in `StandardMaterial` | Shader defs set from the material's own textures (no build flags) |
| Render-graph nodes for each effect | Named `ViewBatchHook` stages in the camera driver |
| `ViewNode` generic query types per effect | Per-view settings extracted into `ExtractedView` fields / `ViewEffects` |

## 8. Open questions and risks

1. ~~Order of the feature groups after T1–T4~~ **Decided 2026-12-03 (user): dependency order**: screen space → lights → materials → light probes → decals → fog and atmosphere → OIT → post-processing → anti-aliasing → GPU-driven → debug views (§5 order).
2. ~~GL 4.1~~ **Decided 2026-12-03 (user): Bevy's WebGL2 rule** (§3.2): compute and storage effects and the image-hungry ones are off on GL 4.1; raster effects stay on within 16 images; skinning and morphs get Bevy's no-storage path.
3. ~~testbed/3d references~~ **Decided 2026-12-03 (user): Volery-reviewed references only**, as in Phases 6–10; no Bevy build. Gate K3 changed accordingly.
4. Risk (high): the standard shader is dense and hand-packed (41-vec4 block, flag rows); the split must be pixel-identical. Mitigation: K4 before any new feature.
5. Risk (high): binding pressure. Views and samplers are nearly full and every new forward input competes; §3.3 assigns them up front and the shader build checks it.
6. Risk: compiler memory for `MaterialPlugin[ExtendedMaterial[...]]` and for many new plugins in one app; measured in T11d and kept within the 8 GB-per-job budget.
7. Risk: SPIRV-Cross translation of fragment atomics and `RGBA32UI` targets on MSL and GLSL 410/430; each is the first step of its slice.
8. Risk: the size of the phase (about 40 slices). The order puts the carry-overs and foundations first so the later groups are independent and can be reordered or dropped.
