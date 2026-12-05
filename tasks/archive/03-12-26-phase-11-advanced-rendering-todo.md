# Todo: Phase 11 — Advanced rendering

Written 2026-12-03. [Plan and decisions](03-12-26-phase-11-advanced-rendering-plan.md).
Spec: [phase-11-advanced-rendering.md](../../docs/phases/phase-11-advanced-rendering.md).
Tick each item here and in the spec's task list (§5) in the same commit.
The order of T11k–T11aj follows the plan's decision 2.

## T1 — foundations

- [x] **T11a — split the standard shader.** `pbr::render::pbr_types` (`PbrInput`,
  flag bits), `pbr_fragment` (`pbr_input_from_standard_material`), `pbr_functions`
  (`alpha_discard`, `apply_pbr_lighting`, `main_pass_post_lighting_processing`);
  `standard_material.glsl` main calls them as Bevy's `pbr.wesl`. Check: Phase 7 3D
  references and both white furnaces unchanged on Metal; `glsl410` build of the
  program still 16 images.
  Done 2026-12-03: `shaders/pbr/render/pbr_types.glsl`, `pbr_fragment.glsl`,
  `pbr_functions.glsl`; `standard_material.glsl` is Bevy's ten-line `main`. Metal,
  before against after: `3d_scene`, `3d_shapes`, `lighting`, `split_screen`,
  `morph_targets`, `mesh_picking`, `gltf_materials` 0 pixels differ (tolerance 0);
  `material_features`, `physical_material`, `shadow_biases`, `skybox`,
  `environment_layers`, `standard_material` and the `testbed/3d` furnaces pass
  their own checks. `pkg/pbr` `standard_material_render_test.v` (every dialect,
  16 fragment images) and `skin_morph_test.v` pass.
- [x] **T11b — backend capabilities.** `render.RenderCapabilities` from
  `sg_query_features` / `sg_query_limits` (compute, storage buffers, fragment
  storage write, max fragment images); a helper effect plugins call to switch off
  with one D8 log. Tests on the dummy backend; Metal and GL 4.1 values logged.
  Done 2026-12-03: `pkg/render/capabilities.v` (`Capability` flags,
  `RenderCapabilities`, `RenderContext.supports`), `sg.query_limits` and the full
  `sg_features` in `internal/sokol_gfx`. `capabilities_test.v` passes (3 tests).
  Logged: Metal `compute | storage_buffers | fragment_storage_write |
  storage_images | msaa_texture_bindings | dual_source_blending`, 32 fragment
  images; macOS GL 4.1 `dual_source_blending` only, 16 fragment images.
- [x] **T11c — GL 4.1 image budget.** Per-variant count of sampled images in
  `pkg/shader`; a `glsl410` variant over 16 fails with the inputs listed. The five
  extension-material images move behind defs set from the material's textures.
  Tests: counts for plain, full-extension and lightmapped variants.
  Done 2026-12-03: `compile.check_image_units` rejects a `glsl410` variant whose
  fragment stage has more than 16 texture-sampler pairs, naming them. The
  extension images sit behind Bevy's def names (`PBR_ANISOTROPY_TEXTURE_SUPPORTED`,
  `PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED`, `PBR_SPECULAR_TEXTURES_SUPPORTED`),
  set by `standard_material_defs` from the material's own textures: 11 images
  plain, 16 with all three. Tests: `pkg/shader/compile/image_units_test.v`,
  `pkg/pbr/standard_material_render_test.v`. Metal: `3d_scene`, `lighting`,
  `gltf_materials` 0 pixels differ; `material_features`, `physical_material`,
  `environment_layers`, `testbed/3d` pass; GL 4.1: `material_features`,
  `physical_material` pass.

## T2 — ExtendedMaterial

- [x] **T11d — `ExtendedMaterial[B, E]`, 3D forward.** `MaterialExtension`
  attribute, extension uniforms appended to block 3, extension images in views
  17–19, key and `specialize` chaining. Port `shader/extended_material` (with
  `assets/shaders/extended_material.glsl`). Tests: packing and slot tables; build
  memory measured against `3d_scene`. Metal recipe.
  Done 2026-12-03: `pkg/pbr/extended_material.v` (`ExtendedMaterial[B, E]`,
  `MaterialExtension`, `ExtendedMaterialPlugin[E]`). Design changed from the
  spec's first draft (§3.5 updated): extension uniforms take uniform block 5,
  freed by moving the environment's 64 bytes into the per-view block 6; one
  extension sampler in slot 5; `pbr::render::standard_vertex` shared by
  extension programs. `examples/shader/extended_material.v` and
  `assets/shaders/extended_material.glsl` (Bevy's port) pass their pixel check on
  Metal and GL 4.1; build 1.0 GB. Tests: `extended_material_test.v` (2),
  `standard_material_render_test.v`, `environment_render/data_test.v`. After the
  block move, Metal `3d_scene`, `lighting`, `gltf_materials` 0 pixels differ;
  `3d_shapes` 2 of 1.44 M pixels off by 1 (deterministic, within the Metal gate);
  `skybox` (also with fog), `environment_layers`, `material_features`,
  `testbed/3d` pass. Recipe `examples/ci/pending/extended_material.ron` awaits
  review.
  Fixed 2026-12-03: extension images in views 17–19 clashed with the joint
  and morph buffers (Phase 10, views 17–19) on skinned or morphed meshes; a 3D
  extension now has one image in view 15 with sampler 5 (`ExtensionSlots.view_count`).
- [x] **T11e — prepass and shadows for any material.** `PrepassMaterialSource`
  registered by `MaterialPlugin[M]`; the shadow and prepass extractors iterate the
  sources; `enable_prepass` / `enable_shadows`; extension prepass fragment shader.
  Tests: existing shadow and prepass tests unchanged; an extended material casts
  and receives shadows.
  Done 2026-12-03: `PrepassMaterialSource` (`shadow_extract.v`), registered per
  main world by StandardMaterial and by `ExtendedMaterialPlugin[E]` (its reader
  returns the base, as Bevy's default prepass and shadow shaders for an
  extension do); `enable_prepass()` / `enable_shadows()` methods (changed from marker
  attributes in T11h: V allows one `volery.pbr.*` attribute per struct)
  are Bevy's `enable_prepass` / `enable_shadows`. A custom prepass fragment
  shader for an extension is not done yet: it needs a prepass program that
  binds the extension's slots, left for when deferred (T11j) adds
  `deferred_output`. Tests: `extended_material_test.v` (4), `shadow_test.v`,
  `prepass_test.v`. Metal: `3d_scene` and `lighting` 0 pixels differ;
  `3d_scene` (shadow check), `shadow_biases`, `extended_material` pass.
- [x] **T11g — `ExtendedMaterial2d[B, E]`.** `MaterialExtension2d` over
  `ColorMaterial`, `color_material.glsl` split into callable functions. Tests:
  packing; a small Volery example (Bevy has no 2D extended-material example).
  Done 2026-12-03: `pkg/sprite_render/extended_material2d.v`
  (`ExtendedMaterial2d[B, E]`, `MaterialExtension2d`, `ExtendedMaterial2dPlugin[E]`),
  `pbr.ExtensionSlots` (2D: uniform block 4, views 21-23, sampler 7; sampler 5
  is the in-shader LUT's in 2D), `shaders/sprite_render/color_material_functions.glsl`.
  `examples/2d/extended_material_2d.v` passes on Metal and GL 4.1 (build 1.4 GB).
  Tests: `extended_material2d_test.v`, `pbr/extended_material_test.v`,
  `material_test.v`. `2d_shapes`, `mesh2d` 0 pixels differ from their
  references; `color_material` passes. Recipe
  `examples/ci/pending/extended_material_2d.ron` awaits review.

## T3 — skinning and morphs in every pass

- [x] **T11f — prepass and shadows.** `SKINNED` / `MORPH_TARGETS` in the shadow
  and prepass keys and vertex stages; skinned bounds for casters. Tests: key bits;
  a skinned caster's shadow moves with its pose (`animation/animated_mesh` with
  shadows, Metal).
  Done 2026-12-04: `shaders/pbr/render/auxiliary_deform.glsl` (skin and morph
  for the auxiliary passes, per-draw skin offset and morph descriptor),
  `shadow.glsl` and `prepass.glsl` use it under `SKINNED` / `MORPH_TARGETS`;
  `ShadowState.skin_morph` holds the joints and weights of every auxiliary mesh
  (off-screen casters included), shared with the prepass;
  `append_deform_attributes` adds the joint attributes on storage backends.
  Metal: `animation/animated_mesh` frame 40, the bent strip's shadow follows its
  pose (before: the bind pose's straight wedge); `3d_scene` 0 pixels differ,
  `morph_targets` 0 pixels differ from its reference, `shadow_biases` passes.
  Tests: `shadow_test.v`, `prepass_test.v` (vertex uniform now 288 bytes),
  `skin_morph_test.v`. Previous-frame joints for motion vectors come with T11h.
  Full check: batched at the end of T3–T4 (user, 2026-12-04).

## T4 — motion vectors and deferred

- [x] **T11h — motion-vector prepass.** `MotionVectorPrepass`, previous view and
  previous world transforms, previous joints and morph weights; prepass textures
  bound in views 3–5 when the key asks. Port `shader/shader_prepass`. Tests:
  previous-transform bookkeeping; motion vectors of a moving cube.
  Done 2026-12-04: `environment.MotionVectorPrepass`; the prepass writes
  Rg16Float motion vectors (Bevy's `calculate_motion_vector`) after the normals
  (`render.begin_prepass_pass_with`), with last frame's view, mesh transforms
  and, for skinned and morphed meshes, joints and weights (`SkinMorphData`
  `track_previous`, views 15-16 in the prepass program); `PrepassData.motion_vectors`.
  `pbr::prepass::utils` (`prepass_depth`, `prepass_normal`,
  `prepass_motion_vector`, views 3-5, sampler 0) is bound for materials whose
  shader reads it. Attribute-driven custom materials now draw in shadows and
  the prepass (Bevy's default), with Bevy's `enable_prepass()` /
  `enable_shadows()` methods to opt out. `examples/shader/shader_prepass.v`
  (simplified port; checks depth, normals and motion vectors) passes on Metal
  and GL 4.1, build 1.2 GB. Tests: `prepass_test.v` (motion variants, previous
  transforms, every def compiling on Metal, GL 4.3, HLSL), `extended_material_test.v`.
  `3d_scene`, `animated_mesh` 0 pixels differ; skybox depth and normal
  prepasses pass. StandardMaterial does not read the prepass yet (T11k).

- [x] **T11i — skinning and morphs on GL 4.1.** *Deferred (user, 2026-12-04) to the end of Phase 11: the forward shader on GL 4.1 has no free uniform block or vertex-stage sampler for Bevy's WebGL2 path; GL 4.1 keeps drawing them undeformed.* Uniform joints (256) and the morph
  texture where storage buffers are missing. Check: `animation/morph_targets` and
  `animation/animated_mesh` animate on macOS GL; non-macOS todo item ticked.
  Done 2026-12-05: without storage buffers `render.StorageData` writes an
  `Rgba32Float` data texture (1024 texels wide, `write_transient`) of the same
  bytes and `GpuMorphTargets` an immutable one; `pbr::render::deform_textures`
  reads them with `texelFetch` in views 17–19 (prepass: last frame's in 16, 15)
  under `SKINS_USE_UNIFORM_BUFFERS`, which the mesh, shadow and prepass pipelines
  set on GL 4.1 for skinned or morphed layouts. Room: the vertex-stage sampler is
  slot 3, freed by reading the lightmap (only `texelFetch`/`textureSize`) through
  the nearest sampler 0; uniform joints were ruled out (sokol's GL blocks are
  plain uniforms; the 64-mesh batch takes 705 of GL 4.1's 1024 vertex vectors).
  GL 4.1: `morph_targets` frame 105 0 pixels differ from Metal; `animated_mesh`
  frames 40 and 70 differ from Metal by 9 and 8 pixels, the bent strip's shadow
  follows its pose, frames 40 vs 70 differ by 1.2 % (it animates; before, the
  strip stood straight); with depth, normal and motion-vector prepasses added
  (temporary copy, not committed) 0 pixels differ from without. Metal:
  `morph_targets` 2412/3686400 pixels from its reference, the same as on main
  without this change (within tolerance; GL matches it exactly). Tests:
  `skin_morph_test.v` (new GL 4.1 test: texture views 17–19 and 15–16, vertex
  sampler 3, lightmap on sampler 0, no storage buffers; storage dialects
  unchanged), `prepass_test.v`, `lightmap_binding_test.v`.
- [x] **T11j — deferred.** `DeferredPrepass`, `Rgba32Uint` G-buffer with Bevy's
  packing, lighting-pass id target, deferred lighting pass calling
  `apply_pbr_lighting`, `OpaqueRendererMethod`, `DefaultOpaqueRendererMethod`.
  Port Bevy's packing tests; `3d/deferred_rendering`.
  Done 2026-12-04: `pbr::deferred::{types, functions, deferred_lighting}`,
  `pbr::render::rgb9e5` and `render::utils` (octahedral normals) ported from
  Bevy; StandardMaterial's fragment writes the G-buffer under
  `DEFERRED_PREPASS`. `pkg/pbr/deferred.v`: `OpaqueRendererMethod`
  (StandardMaterial `opaque_render_method: .auto`), `DefaultOpaqueRendererMethod`
  (forward by default), `DeferredPlugin` in `PbrPlugin`; Opaque3dDeferred and
  AlphaMask3dDeferred phases. Divergences (spec §3.7): a separate G-buffer pass
  with its own depth (a depth-equal test against the prepass depth dropped
  1.6 % of fragments, as the forward and prepass vertex stages compute clip
  positions differently), and pass ids by discard plus `gl_FragDepth`.
  Needs `Msaa.off` (one error per camera otherwise); `ExtendedMaterial` stays
  forward. `examples/3d/deferred_rendering.v` (simplified port; compares a
  deferred capture with a forward one) passes on Metal and GL 4.1, 11 of
  1,228,800 pixels differ, max 17 levels. The packing lives in GLSL only and
  is checked end to end by the example's forward comparison, not by unit tests.
  Tests: `deferred_test.v` (routing, lighting pipeline, programs compiling on
  Metal, GL 4.1, GL 4.3, HLSL). `3d_scene`, `3d_shapes`, `lighting`: 0 pixels
  differ from before.
  Follow-up 2026-12-04 (after T11k–T11p): the lighting pass takes the view's
  lighting bits from the forward key (`deferred_lighting_view_key`: SSAO,
  contact shadows, rect lights, PCSS, light textures) as shader defs, binds
  views 6, 8 and 9 and the globals, and drops optional views on GL 4.1 in the
  forward order. The G-buffer pipelines no longer take those bits: they read
  SSAO before this frame's SSAO ran, and the lighting pass applied it again
  (deferred SSAO was black in the shade). The depth is now
  `prepass_depth_texture` at view 3, where contact shadows read it. Checked by
  temporary deferred copies of each example against forward, all passing their
  own checks: `rect_light` 0 pixels differ (Metal, GL 4.1; 45 % and a failing
  check before), `light_textures` at most 57, `contact_shadows` 5, `pcss` at
  most 3, `ssao` 0 (Metal; no compute on GL 4.1). `deferred_rendering` and
  `ssr` pass. Tests: `deferred_test.v` (view key to defs, every input on
  every dialect, GL 4.1 within its 16 images).

## T5 — screen space

- [x] **T11k — blue noise and contact shadows.** STBN array asset (licence
  checked), `ContactShadows` raymarch in `apply_pbr_lighting`; `3d/contact_shadows`.
  Done 2026-12-04. Blue noise: NVIDIA's STBN texture is under a non-commercial
  licence, so it is not shipped (plan decision 6, user); contact shadows use
  Bevy's default interleaved gradient noise (`pbr::render::utils`), view 7
  stays free. `pbr.ContactShadows` (requires `DepthPrepass`), the lights'
  `contact_shadows_enabled` in texel 3 of each light record, the settings in
  block 6's `reserved.yzw`; Bevy's `DEPTH_PREPASS` / `CONTACT_SHADOWS` key bits
  and defs; `pbr::ssr::raymarch` (Bevy's port of `raymarch.hlsl`, kept for
  SSR) and `calculate_contact_shadow` in `apply_pbr_lighting`. Sampler 0 is
  one declaration (`view_nearest_sampler` in `mesh_view_bindings`) shared by
  the light table and the prepass textures; identical `@sampler_type` /
  `@image_sample_type` repeats from a module imported by both stages are
  accepted. Missing prepass outputs bind the zero fallback (far depth). On GL
  4.1 a material already at 16 images drops contact shadows with a warning.
  `examples/3d/contact_shadows.v` (simplified port: shapes for the
  FlightHelmet, keys for the radio buttons, no environment map, SSAO, TAA,
  bloom or motion blur) passes its self-check on Metal and GL 4.1 (38 358 of
  1 228 800 pixels darkened near the contacts, none brightened beyond 1/20);
  its recipe screenshot is identical on Metal and GL 4.1 (0 pixels differ,
  max delta 1). Without TAA the jittered self-shadowing on the sphere stays
  visible, as in Bevy without TAA. Tests: `contact_shadows_test.v` (5: every
  dialect compiles, 12 GL 4.1 images), `compile_test.v`, `pkg/pbr` (22 files) and `pkg/shader`
  (8) pass. Metal gate: `3d_scene`, `3d_shapes`, `lighting`, `fallback_image`,
  `shader_material` 0 pixels differ; `shader_prepass` (Metal, GL 4.1) and
  `extended_material` pass. Recipe `examples/ci/pending/contact_shadows.ron`
  awaits review.
- [x] **T11l — SSAO.** VBAO compute passes (preprocess depth, SSAO, spatial
  denoise), quality levels, view 6; off without compute. `3d/ssao`.
  Done 2026-12-04. Compute support first (Volery had none above sokol):
  `@cs` snippets and `@program name cs` in `pkg/shader/compile` (storage-image
  access formats, write-only flags and the workgroup size reflected; variant
  cache format 2), sokol bindings (`sg_dispatch`, storage-image views and
  shader views, Metal threads per threadgroup, `sg_query_pixelformat`,
  texture-view ranges), `render.ComputePipelineDescriptor`,
  `PipelineCache.queue_compute_pipeline` / `get_compute_pipeline`,
  `render.ComputePass`, `render.StorageTexture` (per-mip storage views),
  `r16_float` / `r32_uint` formats. SSAO: `pbr.ScreenSpaceAmbientOcclusion`
  (Bevy's defaults and quality levels, requires depth and normal prepasses,
  Msaa off), `ScreenSpaceAmbientOcclusionPlugin` (in `PbrPlugin`), Bevy's
  three shaders ported to `shaders/pbr/ssao/` (texel fetches for gathers,
  the Hilbert index computed in-shader with the LUT's transposition, signed
  normals), R16Float where storage-writable and filterable else R32Float,
  forward `SCREEN_SPACE_AMBIENT_OCCLUSION` reading view 6 with Bevy's
  multibounce and specular occlusion; ambient and environment now apply
  diffuse and specular occlusion separately (identical without SSAO). No
  TAA, so no temporal jitter. `examples/3d/ssao.v` (no TAA or help text)
  passes on Metal (92 413 of 1 228 800 pixels darkened in the creases, none
  brightened beyond 1/20); on GL 4.1 SSAO is off with one warning and the
  example runs. Tests: `compile_test.v` (compute programs on Metal, GL 4.3,
  HLSL), `render/compute_test.v`, `ssao_test.v` (every compute dialect, both
  storage formats). Metal gate: `3d_scene`, `3d_shapes`, `lighting`,
  `split_screen`, `morph_targets` 0 pixels differ; `material_features`,
  `environment_layers`, `contact_shadows` pass. Recipe
  `examples/ci/pending/ssao.ron` awaits review.
- [x] **T11m — SSR.** Deferred-only raymarch pass; `3d/ssr`.
  Done 2026-12-04. `pbr.ScreenSpaceReflections` (Bevy's defaults, `SsrRange`
  for Bevy's `Range<f32>`, requires `DepthPrepass` and `DeferredPrepass`,
  48-byte settings in block 3), `ScreenSpaceReflectionsPlugin` (in
  `PbrPlugin`, after `DeferredPlugin`), Bevy's `ssr.wesl` ported to
  `pbr::ssr::ssr` with `pbr::ssr::raymarch` (T11k), Bevy's
  `sample_visible_ggx` and PCG noise (no STBN). Divergence (spec §3.7): the
  deferred lighting pass renders off screen (`DEFERRED_LIGHTING_OFFSCREEN`,
  `render.begin_color_pass_cleared`) before the main pass and the SSR pass
  draws into the main pass in its place, on the lighting pass id only,
  writing the G-buffer depth; the raymarch reads the G-buffer pass's depth.
  Until the SSR pipeline is ready the deferred lighting pass draws as
  before. On GL 4.1 SSR is on (Bevy's WebGL2 cut-off is a naga bug).
  `render::maths::copysign` became `copysign_` (Metal's built-in clashed,
  first hit by `orthonormalize`). `examples/3d/ssr.v` (simplified: no water,
  helmet, environment map, skybox, TAA or buttons; keys instead) passes on
  Metal (52 789 of 1 228 800 pixels change with SSR, 47 432 on the floor
  below the cube) and GL 4.1 (52 792, 47 435). Tests: `ssr_test.v` (4: Bevy's
  defaults and required prepasses, uniform packing, the pipeline, every
  dialect compiles with views 3-5 and 20, sampler 6, block 3),
  `deferred_test.v` (off-screen pipeline). `deferred_rendering` still passes
  (deferred matches forward). Recipe `examples/ci/pending/ssr.ron` awaits
  review.

## T6 — lights

- [x] **T11n — rect lights.** `RectLight`, LTC LUTs as a 2-layer array (view 8),
  clustered as lights; `3d/rect_light`.
  Done 2026-12-04: `light.RectLight`; kind-3 records of the light texture
  (Bevy's extraction: scaled size, lumens / (w·h·π)), clustered by range, no
  shadows; `pbr::render::rect_light` (Bevy's `ltc_integrate_edge`,
  `ltc_integrate_quad`, `rect_light` with clearcoat) in `apply_pbr_lighting`
  under `AREA_LIGHT_LUTS`, set by `mesh_key_area_light_luts` (bit 48, Volery)
  only for views with a rect light. Bevy's `ltc.ktx2` decoded by
  `tools/luts.vsh` to `assets/luts/ltc.lut`, bound in view 8 with the
  environment's sampler 2; a GL 4.1 variant over 16 images drops the def with
  one warning. Rect gizmo in `light_gizmos`. Tests: `rect_light_test.v` (LTC
  table decode; the identity-matrix integral equals the analytic form factor
  within 1%; CPU `rect_light_reference`; packing, clustering, extraction;
  variants on every dialect, 12 images on GL 4.1, 17 with all extension
  images, which GL 4.1 rejects), `light_test.v`, `gizmos_test.v`;
  `lighting_test.v`, `standard_material_render_test.v`, `shadow_test.v` pass.
  `examples/3d/rect_light.v` passes its checks on Metal and GL 4.1; Metal
  against GL 4.1 0 pixels differ (max delta 1); build 0.7 GB.
  `3d_scene`, `lighting` 0 pixels differ from their references (K4).
  `examples/ci/pending/rect_light.ron` awaits review. The deferred lighting
  pass got the def and view 8 in T11j's follow-up.
- [x] **T11o — PCSS.** `soft_shadow_size`, blocker search for directional, point
  and spot; `3d/pcss`.
  Done 2026-12-04: `DirectionalLight.soft_shadow_size` (Bevy's `Option`,
  replacing the unused `soft_shadows_enabled`), point/spot `soft_shadows_enabled`
  with `radius`; `ShadowRequest.soft_size` in the layer allocation's w and the
  cascade texel size in `extra.y`. `shadow_sampling.glsl`: Bevy's
  `search_for_blockers_in_shadow_map`, `sample_shadow_map_jimenez_fourteen`
  (non-temporal) and `sample_shadow_map_pcss`, under `PCSS_SAMPLERS_AVAILABLE`
  (`mesh_key_pcss`, bit 49, Volery: only views with a soft light). sokol pairs
  depth only with comparison samplers and no view slot is free, so that
  variant reads the array unfilterable through sampler 0 and compares in the
  shader (bilinear 2x2, the hardware's weights): no extra image unit, on on GL
  4.1. Point faces use Bevy's 2D spot PCSS (no cubemaps in Volery). Tests:
  `pcss_test.v` (Bevy's light sizes per kind, plan packing, the variant on
  every dialect: shadow view unfilterable, no comparison sampler, same pair
  count, GL 4.1 with every extension image <= 16), `shadow_test.v`,
  `lighting_test.v`, `standard_material_render_test.v`, `pkg/light`.
  `examples/3d/pcss.v` (simplified: stand-in tree, no skybox/TAA/buttons)
  passes on Metal and GL 4.1: directional penumbra edge blocks 3273 soft
  against 2375 hard; point and spot change (975 and 1272 blocks) and keep
  their shadows, narrow by Bevy's formula at near 50 m; Metal against GL 4.1
  at most 18 pixels differ per capture. `3d_scene`, `lighting` 0 pixels
  differ (K4). `examples/ci/pending/pcss.ron` awaits review.
- [x] **T11p — light textures.** Point, spot and directional light textures in one
  array (view 9, D16); `3d/light_textures`.
  Done 2026-12-04: `light.PointLightTexture` (with `camera.CubemapLayout`),
  `SpotLightTexture`, `DirectionalLightTexture`; records (local_from_world,
  layer, tag, tan of the outer angle) in light-table rows after the cluster
  masks (start row derived from the cell count; block 6's `reserved` is contact shadows'), the light's texel 3 z pointing at its record; the masks of all views
  in one rgba8 sRGB array at the largest mask's size, rebuilt on the CPU when
  an image's revision changes (`light_texture.v`); `pbr::render::light_texture`
  (Bevy's `cubemap_uv` and the three mask lookups) under `LIGHT_TEXTURES`
  (`mesh_key_light_textures`, bit 50, Volery: views with a textured light).
  GL 4.1: a plain material with LTC, PCSS and light textures uses 13 image
  units; over 16 the pipeline drops `LIGHT_TEXTURES`, then `AREA_LIGHT_LUTS`,
  then `CONTACT_SHADOWS`, with one warning each. Tests: `light_texture_test.v` (resampling to one size,
  extraction and packing of all three kinds, unloaded masks untextured, the
  variant on every dialect, 13 units on GL 4.1). `examples/3d/light_textures.v`
  (simplified: generated masks, no faces model or UI) passes on Metal and GL
  4.1: 10 lit and 11 dark checker cells where the directional mask projects
  them, the spot mask's dark half dark and lit half lit on the cube, no blue
  under the point light's black -Y face; Metal against GL 4.1 3 and 0 pixels
  differ. `3d_scene`, `lighting` 0 pixels differ (K4).
  `examples/ci/pending/light_textures.ron` awaits review.

## T7 — materials

- [x] **T11q — transmission.** Transmissive phase, view colour copy by blit
  (view 10), specular and diffuse transmission, thickness, IOR, steps and quality;
  `3d/transmission`.
  Done 2026-12-04: `StandardMaterial` `specular_transmission`,
  `diffuse_transmission`, `thickness`, `ior`, `attenuation_distance`,
  `attenuation_color` (key bits 29-30, Bevy's `STANDARD_MATERIAL_*_TRANSMISSION`
  defs, material block 43 vec4s); Bevy's transmission maps (cargo feature
  `pbr_transmission_textures`, off by default) not ported: no image unit.
  `pbr.ScreenSpaceTransmission` (`steps`, `quality`; replaces the unused
  `Camera3d.screen_space_specular_transmission_steps`), the `Transmissive3d`
  sorted phase (fallback to the alpha mode without the component; skipped by
  the prepass), `split_range`, view transmission texture from the texture
  cache before the main pass; `render.copy_view_main_texture` ends the main
  pass, blits its colour (resolved with MSAA) and resumes it (colour and depth
  stored when a `ViewMainPassSplitQuery` asks). `pbr::transmission` (Bevy's
  `transmission.wesl`; view 10, sampler 2; `VIEW_TRANSMISSION_TEXTURE` and the
  quality on transmissive items only) and Bevy's diffuse-transmission lobe,
  transmitted ambient and environment, Beer attenuation in
  `apply_pbr_lighting`; `light.TransmittedShadowReceiver` (mesh flag bit 30).
  GL 4.1 drops `VIEW_TRANSMISSION_TEXTURE` last when over 16 images. Tests:
  `transmission_test.v` (Bevy's `split_range`, quality keys and taps, key bits,
  defs, uniform rows, phase, validation; variants with and without the view
  texture, with diffuse and depth prepass, on every dialect, GL 4.1 within 16
  images), `standard_material_test.v`, `standard_material_render_test.v`,
  `extended_material_test.v`, `lighting_test.v`, `prepass_test.v`,
  `render/phase_test.v`, `render/view_hooks_test.v`. `examples/3d/transmission.v`
  (simplified: no controls, TAA or flicker, generated environment) passes on
  Metal and GL 4.1 (MSAA 4): glass luminance deviation 39.8 with
  transmission against 1.9 without, 0 of 1 593 834 pixels outside the glass
  change (pass split and resumed losslessly), the R/G/B spheres tinted,
  diffuse transmission changes the candle by 7.9 and the paper by 14.1;
  Metal against GL 4.1 1 pixel differs per capture (max delta 11); build
  0.57 GB. `3d_scene`, `lighting` 0 pixels differ (K4), `testbed/3d` furnaces
  pass. `examples/ci/pending/transmission.ron` awaits review.
- [x] **T11r — material examples.** `3d/anisotropy`, `3d/clearcoat`,
  `3d/specular_tint`, `3d/parallax_mapping` on the existing shader paths; fix what
  they show.
  Done 2026-12-04: four examples with generated stand-ins for Bevy's assets
  (brick colour/depth/normal maps, noise/dimple/scratch normal maps, a colour
  noise tint map, a stripe anisotropy map; two-tone environments instead of
  Pisa; no animation, controls or UI). Fixed: `StandardMaterial` validation
  capped `reflectance` at 1, which Bevy's specular-tint map mode (2.0) needs
  above; it is bounded below only now (`standard_material_test.v`). Found:
  a `Handle` kept in a resource does not keep an image alive (Volery's
  claims), so the example retains its map (`Assets.retain`), as Bevy's
  `AppAssets` holds a strong handle. Each passes its checks on Metal and
  GL 4.1: `parallax_mapping` relief and occlusion shift the cube faces by
  17.4 and 17.6 against no depth map, 0.26 against each other;
  `clearcoat` changes car paint 14.8, golf ball 0.7, gold 1.0 (bubble drawn),
  the scratched coat spreads the gold's highlight over 85 bright pixels
  against the car paint's 21; `specular_tint` mean RGB 113/28/27 red,
  26/28/112 blue, the map gives red-, green- and blue-dominant reflections;
  `anisotropy` highlight elongation 11.5 against 3.0 isotropic, the map
  changes 5547 pixels of its sphere. Metal against GL 4.1: at most 3 pixels
  differ per capture. Recipes in `examples/ci/pending/` await review.

## T8 — light probes

- [x] **T11s — reflection probes.** `LightProbe` + `EnvironmentMapLight` probes in
  a cube-layer array (D14/D16), parallax correction, clustering as objects;
  `3d/reflection_probes`, `3d/pccm`, `3d/rotate_environment_map`.
  Done 2026-12-04: `light.LightProbe` (falloff), `light.ParallaxCorrection`
  (`none`/`auto`/`custom`, `auto` for probes without one, as Bevy adds it);
  the view's 8 nearest probes (Bevy's `MAX_VIEW_LIGHT_PROBES`) extracted with
  the lights, their records (light_from_world, falloff, intensity, parallax
  box, first layer) the light texture's last row, the count in block 6's
  `environment_map_info.w`. The view's map and its probes' maps are copied
  into one rgba16 float array per view (`render.ColorArray`, per-layer and
  per-mip attachments; `pbr::light_probe::copy`, resampled to the largest
  size and mip count; rebuilt when a map's texture changes) in a before-view
  hook and bound at view 2 in place of the view's map: no extra image unit,
  so probes are on GL 4.1 too. `environment_radiances` is Bevy's
  `compute_radiances` (falloff weights, `compute_cubemap_sample_dir`
  parallax correction, view map filling the remaining weight, normalised)
  for the base, coat and transmitted environment light. Divergence: probes
  are not clustered; the shader tests the view's probes per fragment (Bevy's
  path without storage buffers). Tests: `reflection_probe_test.v` (Bevy's
  falloff ramp, parallax bounds, record packing and the texture's last row,
  extraction: nearest 8, needs a map, hidden skipped), `transmission_test.v`
  variants, `standard_material_render_test.v`. Examples, Metal and GL 4.1:
  `reflection_probes` sphere saturation 82.7 with the probe, 0.5 without, 0
  sky pixels change; `pccm` 37 687 of 89 856 box-top pixels move with
  parallax correction, 0 wall pixels change; `rotate_environment_map` 102 870
  of 125 561 sphere pixels change, the sky turns from the blue -Z face to a
  side face. Metal against GL 4.1: 0 pixels differ (max delta 1).
  `3d_scene`, `lighting` 0 pixels differ (K4), `testbed/3d` furnaces pass,
  `transmission` captures unchanged. Recipes in `examples/ci/pending/` await
  review.
- [x] **T11t — irradiance volumes and blending.** 3D atlas (view 11), up to 8
  probes per fragment; `3d/irradiance_volumes`, `3d/light_probe_blending`,
  `3d/mixed_lighting`.
  Done 2026-12-04: `light.IrradianceVolume` (Bevy's, requires `LightProbe`);
  `image.Image` gained Bevy's 3D dimension (`depth`, `dimension`,
  `Image.new_3d`; GPU upload as a 3D texture). The view's 8 nearest volumes
  are extracted with the probes; all views' voxels are packed side by side
  along X into one rgba32 float 3D atlas on the CPU (rebuilt on image
  revisions, like the light textures), bound at view 11 with sampler 2 for
  `IRRADIANCE_VOLUME` (`mesh_key_irradiance_volume`, bit 14) pipelines;
  records from texel 512 of the light texture's last row, count × 16 in block
  6's `environment_map_info.w`. `pbr::light_probe::irradiance_volume` is
  Bevy's `irradiance_volume_light` (edge clamp, negative halves, Valve's
  ambient cube, falloff weights); `apply_pbr_lighting` takes Bevy's diffuse
  priority (lightmap, volume, environment; a view with volumes takes no
  environment diffuse). Off on GL 4.1 (Bevy's WebGL2 rule). Multi-probe
  blending (T11s) needs no extra image unit here, so it stays on on GL 4.1,
  unlike the spec's §3.2 table. Tests: `irradiance_volume_test.v` (Bevy's
  layout validation, atlas packing along X, records after the probes', the
  probe row for volumes alone, the variant with a 3D view 11 on Metal, HLSL 5
  and GLSL 4.3). Examples: `irradiance_volumes` (Metal: sphere RGB +67/+112/
  +130 with the volume, green from -X and blue from +Z; GL 4.1: unchanged,
  volumes off); `light_probe_blending` red share 0.69, 0.69, 0.50, 0.31,
  0.31 from room to room on Metal and GL 4.1 (0 pixels differ);
  `mixed_lighting` lightmapped floor 208 with and without the volume, sphere
  133.7 against 0.7 (Metal; GL 4.1 volumes off, floor unchanged).
  `3d_scene`, `lighting` 0 pixels differ (K4). Recipes in
  `examples/ci/pending/` await review.
- [x] **T11u — generated environment maps.** Compute filtering
  (`GeneratedEnvironmentMapLight`); off without compute.
  Done 2026-12-04: `environment.GeneratedEnvironmentMapLight` on cameras and
  reflection probes; `environment_render/generate.v` builds a twelve-layer
  rgba16 float map per source revision: the source radiance mip chain
  averaged on the CPU (sokol cannot sample and store one image in a
  dispatch, so no GPU downsampler), Bevy's `generate_irradiance_map` and
  `generate_radiance_map` ported as `pbr::light_probe::environment_irradiance`
  and `environment_radiance` (bounded-VNDF GGX, filtered importance
  sampling, Bevy's sample counts, PCG noise as Bevy without STBN), one
  dispatch per face: found that sokol storage-image views cover a single
  array slice (writes to other layers were dropped), so
  `render.create_layered_storage_texture` makes a view per mip and slice.
  Off without compute or storage images (GL 4.1, one warning). Tests:
  `generate_test.v` (CPU mip chain, Bevy's sample counts, both filters on
  Metal, GLSL 4.3 and HLSL 5 with an rgba16f storage image at view 1),
  `environment_render` tests. `3d/reflection_probes` gained Bevy's generated
  mode: a probe with a map generated from the sky reflects it within a mean
  difference of 2.9 of the authored sky map on Metal (0 on GL 4.1, where
  generation is off and the view's map shows).

## T9 — decals

- [x] **T11v — decals.** `ForwardDecal`; `ClusteredDecal` with map arrays (view
  12, D16); `3d/decal`, `3d/clustered_decals`, `3d/clustered_decal_maps`.
  Forward decals done 2026-12-05: `pbr.ForwardDecal` (requires `Mesh3d`; its
  on-add hook fills a default one with the shared quad, Bevy's unit rectangle
  turned to +Y with tangents), `ForwardDecalMaterialExt` (`depth_fade_factor`,
  zero meaning Bevy's default 8 m; no prepass, no shadows) and
  `ForwardDecalPlugin`, added by `PbrPlugin` as Bevy's. Two additions for it:
  `MaterialSpecialization.depth_compare` (Bevy's `specialize` setting
  `depth_stencil.depth_compare`), carried as `MaterialRasterState.depth_compare`
  into the pipeline and its key, merged from an extension onto its base; and
  the standard vertex stage passes the mesh's linear transform to the
  fragment (locations 9-11) for `FORWARD_DECAL` as for transmission. An
  extension without `MaterialExtension(fragment: ...)` draws with
  StandardMaterial's program (Bevy's default `fragment_shader`).
  `pbr::decal::forward` is Bevy's `get_forward_decal_info` (prepass depth in
  view 3, uv parallax, fade); `pbr_input_from_standard_material_at` takes the
  moved position and uv offset (Bevy passes a modified `VertexOutput`).
  Tests: `forward_decal_test.v` (quad, specialization and raster key, the
  variant on Metal, GLSL 4.3, HLSL 5 and GLSL 4.1 within 16 images),
  `extended_material_test.v`. `3d/decal` (Metal and GL 4.1): blue corner mean
  95/95/95 → 57/62/70, green 114/114/114 → 100/107/100, red 138/138/138 →
  150/138/138, an uncovered corner unchanged; Metal against GL 4.1 34 of
  1 228 800 pixels differ (max 15). `3d_scene`, `lighting` 0 pixels differ
  (K4), `testbed/3d` furnaces pass. Recipe in `examples/ci/pending/`.
  Clustered decals done 2026-12-05: `light.ClusteredDecal` (four optional
  images, tag); the view's nearest 64 visible decals are extracted with the
  lights, their images (one layer per distinct image, resampled to the
  largest, bytes kept, sRGB decoded in the shader) packed into one rgba8 2D
  array in view 12 with sampler 2, their records (local_from_world rows,
  four layers, tag and sRGB bits) in the light texture's last row from texel
  640 with the count at 639, after the probes' and volumes'.
  `pbr::decal::clustered` is Bevy's iterator (`clustered_decal_iterator_new`
  / `_next`, `clustered_decal_sample`) and `apply_decals` (OVER base colour,
  metallic-roughness by alpha, Whiteout normals, added emissive), called by
  StandardMaterial's program after the alpha discard, before the G-buffer
  write, for `CLUSTERED_DECALS_ARE_USABLE` pipelines (`mesh_key_clustered_decals`,
  bit 51). Divergence: decals are not clustered; the shader tests the view's
  decals per fragment, as for probes. Off on GL 4.1 (one warning), as Bevy's
  on WebGL 2. Tests: `clustered_decal_test.v` (extraction: nearest 64,
  hidden skipped, Bevy's local_from_world; record packing; layers and
  formats; the variant with view 12 on Metal, GLSL 4.3, HLSL 5, with and
  without tangents), `reflection_probe_test.v`. `3d/clustered_decals` with
  Bevy's custom tag shader: Metal 4936 red and 8148 blue ring pixels, 127
  edge pixels of neither, A right of B; GL 4.1 decals off, 0 pixels change,
  and its cube matches Metal's outside the 13 211 ring pixels. `3d_scene`,
  `lighting` 0 pixels differ (K4). Recipe in `examples/ci/pending/`.
  Decal maps done 2026-12-05: `3d/clustered_decal_maps` (six seeded decals
  with the four maps on a crimson plane with its own normal map, HDR camera;
  captured with all maps, base colour only, emissive added and no decals).
  Metal, at all six decal centres: the base colour changes the plane (e.g.
  151/40/53 → 152/133/87), the normal and metallic-roughness maps change the
  lit result (→ 71/60/34, shiny metallic domes), the emissive map brightens
  it by 0.3–1.1 (Bevy adds it as radiance, scaled by the camera's physical
  exposure), an uncovered corner never changes; GL 4.1 decals off, 0 pixels
  change, its plain plane matches Metal's (0 pixels differ). The example
  pins its maps in `Assets` (Bevy's strong handles in `AppTextures`): plain
  Volery handles in a resource do not keep images alive, and unpinned maps
  were collected while no decal used them. Recipe in `examples/ci/pending/`.

## T10 — fog and atmosphere

- [x] **T11w — volumetric fog.** `VolumetricFog`, `VolumetricLight`, `FogVolume`
  (raster per volume, 3D density textures); `3d/volumetric_fog`,
  `3d/fog_volumes`, `3d/scrolling_fog`.
  Done 2026-12-05: `light.VolumetricFog`, `light.VolumetricLight`,
  `light.FogVolume` (Bevy's fields and defaults; requires transform and
  visibility); `pbr.VolumetricFogPlugin` (added by `PbrPlugin`): Bevy's
  extraction (nothing without a volumetric light), per-volume uniforms
  (`get_far_planes`, `fog_volume_reaches_near_plane`, the interior
  near-plane quad, bounding radius, `UVW_FROM_LOCAL`) and
  `pbr::volumetric_fog::volumetric_fog` (Bevy's raymarch: Beer's law,
  Henyey-Greenstein, jitter by interleaved gradient noise, directional
  cascades with points outside them unlit, point and spot lights with their
  shadows by one hardware 2x2 lookup, density texture with offset). Runs in
  a new `PostProcessStage.volumetric_fog` before `early_post_process`
  (Bevy: after the main pass, before `EarlyPostProcess`), on a copy of the
  resolved colour (`RenderContext.copy_texture`; the resolve has no
  attachment view), blended One / OneMinusSrcAlpha with alpha kept, hulls
  culled back. Volumetric lights carry bit 2 of the light table's texel-3
  flags (contact shadows bit 1; the forward test is now `mod(s.y, 2)`).
  Divergence: every volumetric light is tested per step rather than
  Bevy's clustered list (out of range attenuates to zero). Slots: vertex
  block 2, fragment block 3, depth view 3 / sampler 0, density view 20 /
  sampler 6 (the material range, like SSR); view 13 stays for the
  atmosphere. GL 4.1: on without MSAA; with MSAA the multisampled depth
  cannot be bound, so the fog is off with one warning (as depth of field).
  Tests: `volumetric_fog_test.v` (Bevy's defaults, Bevy's
  `orthographic_camera_outside_rotated_fog_volume`, interior quad and hull
  transform, uniform packing, outward hulls, light flag packing, stage
  order and blend, the program on Metal, GLSL 4.1/4.3 and HLSL 5 with and
  without MSAA, density texture and PCSS, GL 4.1 within 16 images),
  `lighting_test.v`, `render/view_hooks_test.v`. Examples: `fog_volumes`
  (Metal: 89 443 pixels change inside the cube, 0 outside, the body +93,
  the empty corners +0; GL 4.1 with MSAA: fog off, 0 pixels change);
  `scrolling_fog` (Metal and GL 4.1, Msaa off: mean luminance 118.8 with
  fog against 52.5 without, scrolling moves 0.67 a pixel in a second; Metal
  against GL 4.1 870 of 1 228 800 pixels differ, max delta 15);
  `volumetric_fog` (Metal: the point light adds red +5.62 / green -0.06,
  the spot +4.16 / +5.65, the sun +12.05 with 5 band edges of slat shafts
  down the middle; GL 4.1 not run, MSAA keeps it off as in `fog_volumes`).
  `contact_shadows` unchanged (38 358 pixels darkened, as at T11k). Builds
  1.35–2.9 GB. Recipes in `examples/ci/pending/` await review.
- [x] **T11x — atmosphere.** `Atmosphere` planet entity, `ScatteringMedium`,
  `AtmosphereSettings`, compute LUTs, sky with grey transmittance (D14);
  `3d/atmosphere`. Off without compute.
  Done 2026-12-05: `light.Atmosphere` (earth, mars), the
  `light.ScatteringMedium` asset with Bevy's terms, falloffs (linear,
  exponential, tent, curve as a closure) and phase functions (isotropic,
  Rayleigh, Mie, grey and chromatic curves; Bevy's `ChromaticTexture` not
  ported, so no Mars medium preset), `light.SunDisk`;
  `pbr.AtmosphereSettings` (Bevy's sizes, samples, `AtmosphereMode`;
  requires Hdr) and `pbr.AtmospherePlugin` (added by `PbrPlugin`): the
  nearest atmosphere per camera (an untransformed one sits at -Y × inner
  radius, Bevy's `on_add` hook), the medium baked on the CPU into Bevy's
  density and scattering LUTs (RGBA32F), Bevy's atmosphere transforms,
  and `pbr::atmosphere::*` (Bevy's bruneton functions, functions, the
  transmittance, multiscattering (64-way workgroup reduction), sky-view and
  aerial-view compute LUTs, `render_sky`) dispatched before the main pass.
  The sky draws after the opaque phase through the new
  `RenderContext.draw_over_view_main_pass` (sokol cannot sample the open
  pass's depth), with Bevy's grey-transmittance blend (D14). Divergences:
  the aerial-view LUT is a 2D atlas of its slices (sokol's storage views
  hold one 3D slice on D3D11 and GL) interpolated in the shader; the
  planet's record is in the light table's last row (texels 1016-1019) and
  directional lights' sun disks in their records (no free uniform block);
  the volumetric fog's ATMOSPHERE term is not ported. Directional lights
  are attenuated by the transmittance LUT (view 13, sampler 2) in the
  forward and deferred lighting shaders (`mesh_key_atmosphere`). Off
  without compute or storage images (GL 4.1, one warning). Tests:
  `atmosphere_test.v` (Bevy's defaults, falloffs and phase functions,
  medium baking, the default transform, atmosphere space, the uniform and
  light-table packing, the four LUT programs, the sky with and without
  MSAA, and forward and deferred ATMOSPHERE variants on Metal, GLSL 4.3 and
  HLSL 5), `deferred_test.v`, `lighting_test.v`, `render/view_hooks_test.v`.
  `3d/atmosphere` (Metal: sky RGB 166/197/224 with a high sun, a low sun
  reddens the horizon (R/B 0.94 against 0.74), raymarched against LUT max
  delta 2, reruns 0 pixels differ; GL 4.1: off, black sky). `transmission`
  (39.8 / 1.9, 0 outside pixels) and `contact_shadows` (38 358) unchanged.
  Build 1.6 GB. `examples/ci/pending/atmosphere.ron` awaits review.
- [x] **T11y — atmosphere environment light.** `AtmosphereEnvironmentMapLight`.
  Done 2026-12-05: `light.AtmosphereEnvironmentMapLight` (Bevy's intensity,
  lightmapped flag, size rounded to powers of two) on a camera with
  `AtmosphereSettings`: each frame, after the LUTs, `pbr::atmosphere::environment`
  (Bevy's `environment.wesl`) renders the sky-view LUT into every mip of a
  six-layer cube (one dispatch per face and mip: sokol cannot sample and
  store one image in a dispatch, so Bevy's downsample becomes rendering each
  mip from the LUT), and T11u's filters, split out as
  `environment_render.filter_generated_environment_map`, turn it into the
  view's environment map, published under `atmosphere:<camera>`
  (`set_atmosphere_environment_map`; Bevy inserts a
  GeneratedEnvironmentMapLight from an observer). Cameras only (Bevy also
  allows probes; not ported). Off without compute. Tests:
  `atmosphere_test.v` (sizes, the environment program on Metal, GLSL 4.3,
  HLSL 5), `environment_render/generate_test.v`, `extract_test.v`.
  `3d/atmosphere` gained Bevy's light on the camera and a sphere on its
  sunless side: RGB 179/186/196 with the light, 0/0/0 without (Metal); the
  sky captures unchanged; GL 4.1 off (0/0/0 both).

## T11 — OIT

- [x] **T11z — order-independent transparency.** First: fragment atomics through
  glslang/SPIRV-Cross on Metal. Then linked lists, resolve, MSAA error (D8);
  `3d/order_independent_transparency`. Off on GL 4.1.
  Done 2026-12-05. Spike: a fragment shader with `atomicAdd` /
  `atomicExchange` on a storage buffer compiles through the run-time
  compiler to MSL (`atomic_fetch_add_explicit` / `atomic_exchange_explicit`
  on `device atomic_uint*`, buffer 8, `[[ early_fragment_tests ]]`), HLSL 5
  (`RWByteAddressBuffer` at `u1`, `InterlockedAdd` / `InterlockedExchange`,
  `[earlydepthstencil]`) and GLSL 4.3 (std430, binding 7), and runs on
  Metal (the example below); no weighted blended fallback. Our reflector,
  like sokol-shdc, takes one flexible array of a struct per storage buffer.
  `pbr.OrderIndependentTransparencySettings` (Bevy's defaults: 8 sorted, 4
  fragments per pixel, threshold 0) and `OrderIndependentTransparencyPlugin`
  (added by `PbrPlugin`); `enable_oit()` on materials and extensions (Bevy's,
  default true; `MaterialPlugin.enable_oit`; forward decals opt out, as
  in Bevy). Bevy's `draw.wesl` and
  `oit_resolve.wesl` as `core_pipeline::oit::draw` / `::resolve`; the
  StandardMaterial program calls `oit_draw` under `MATERIAL_OIT_ENABLED`
  (mesh key bit 19, Bevy's `OIT_ENABLED`, on the transparent items of
  blend, premultiplied and add materials only; blending and depth writes
  off). View 7 (spec §3.3): one word buffer per view, header (counter,
  capacity, threshold, size) then heads then nodes; early fragment tests
  instead of Bevy's depth tests by hand; the resolve (premultiplied OVER,
  `SORTED_FRAGMENT_MAX_COUNT` def) after the transparent phase in a new pass
  (`render.restart_view_main_pass`). MSAA: one D8 error, the camera draws
  sorted. GL 4.1: off with one warning. Tests: `oit_test.v` (defaults,
  buffer layout and header, alpha modes, `enable_oit`, the material variant
  on Metal, GLSL 4.3 and HLSL 5 with the atomics and early tests in the
  translated source and view 7 a read-write fragment buffer, the resolve
  program, the resolve pipeline). `examples/3d/order_independent_transparency.v`
  (Bevy's three balls, stacked quads, occlusion test; no UI, drag,
  auto-instancing or custom-material scenes; plus a check scene of two
  unlit half-transparent quads crossing at the origin) passes on Metal:
  every check point is the depth-ordered blend (188/0/137 and 137/0/188
  over black, 207/99/164 and 164/99/207 over the grey plate, within 4),
  sorted blending is wrong at 2 of 4, the opaque strip hides the lists,
  OIT changes 114 618 pixels of the stacked quads, MSAA 4 logs the error
  and matches sorted. GL 4.1: OIT off, one warning, the scene draws
  sorted; Metal against GL 4.1 0 of 1 228 800 pixels differ on every
  shot both draw sorted. `3d_scene`, `lighting` 0 pixels differ (K4).
  Build 2.1 GB, test 0.9 GB. `examples/ci/pending/order_independent_transparency.ron`
  awaits review.

## T12 — post-processing

- [x] **T11aa — effect stack.** Chromatic aberration, vignette, lens distortion;
  `3d/post_processing`, `3d/color_grading`.
  Done 2026-12-04: `render.PostProcessStage` now has Bevy 0.20's Core3d
  stages in order (`early_post_process`, `motion_blur`, `bloom` (was
  `before_tonemapping`), `depth_of_field`, `effect_stack`, `auto_exposure`,
  tonemapping, `after_tonemapping`, `contrast_adaptive_sharpening`); spec §3.9
  corrected to Bevy's source order. `pkg/post_process/effect_stack.v`
  (`ChromaticAberration`, `Vignette`, `LensDistortion`, `EffectStackPlugin`,
  added by `PbrPlugin`), `shaders/post_process/effect_stack/` (ports of Bevy's
  four `.wesl` files; views 0-1, sampler 0, uniform blocks 0-2). Tests:
  `effect_stack_test.v` (defaults, extraction thresholds, packing with Bevy's
  clamps, block sizes on every dialect, stage gating), `view_hooks_test.v`
  (stage order), `bloom_test.v`, `fxaa_test.v`, `view_target_policy_test.v`.
  `examples/3d/post_processing.v` (centre unchanged, corners black, distorted
  edges) and `examples/3d/color_grading.v` (exposure, temperature, saturation,
  gain) pass on Metal and GL 4.1, GL 0 pixels differ from Metal (tolerance 2)
  in all 7 captures; simplified ports (no glTF scenes, KTX2 environment map
  or UI). `tonemapping` with bloom and FXAA passes. Recipes
  `examples/ci/pending/post_processing.ron`, `color_grading.ron` await review.
- [x] **T11ab — depth of field.** Gaussian and bokeh; `3d/depth_of_field`.
  Done 2026-12-04: `pkg/post_process/dof.v` (`DepthOfField`,
  `DepthOfFieldMode`, `DepthOfFieldPlugin` added by `PbrPlugin`,
  `calculate_focal_length`), `camera.PhysicalCameraParameters`,
  `shaders/post_process/gaussian_blur.glsl` and `dof/dof.glsl` (Bevy's entry
  points as defs). Render: `ViewDepthTextureQuery` makes a view's main depth
  sampleable and stored, passed to hooks as `ViewTargetInfo.depth`;
  `begin_color_pass_targets` for bokeh's two targets. MSAA depth is read at
  sample 0; without `msaa_texture_bindings` (macOS GL 4.1) an MSAA camera
  logs once and renders without it. Tests: `dof_test.v` (defaults, focal
  length and packing, perspective-only, extraction, all 4 passes with and
  without MSAA compiling on every dialect), `view_hooks_test.v` (depth
  queries), `fullscreen_pass_test.v`. `examples/3d/depth_of_field.v`
  (simplified port: cubes at known depths; the focused cube keeps >= 0.6 of
  its edge strength, the near and far ones drop to <= 0.45, measured 0.22 and
  0.12-0.15) passes on Metal with MSAA 4 and off, and on GL 4.1 with MSAA off
  (at most 17 of 1.23 M pixels differ from Metal, shadow edges). Recipe
  `examples/ci/pending/depth_of_field.ron` awaits review.
- [x] **T11ac — motion blur.** `3d/motion_blur`.
  Done 2026-12-04: `pkg/post_process/motion_blur.v` (`MotionBlur` requiring
  `MotionVectorPrepass`, `MotionBlurPlugin` added by `PbrPlugin`),
  `shaders/post_process/motion_blur/motion_blur.glsl`,
  `shaders/pbr/render/utils.glsl` (`interleaved_gradient_noise` only).
  `render.ViewPrepassTextures` with `set_view_prepass_textures` (pbr's
  `PrepassPlugin` provides them) so post-processing reads the prepass; the
  view depth comes from a `ViewDepthTextureQuery`. Colour and motion vectors
  take Bevy's single-sampled path (Volery's post-processing and prepass are
  single-sampled); MSAA depth is read at sample 0; without
  `msaa_texture_bindings` an MSAA camera logs once and renders without it.
  Tests: `motion_blur_test.v` (defaults, required prepass, extraction,
  packing, program with and without MULTISAMPLED on every dialect).
  `examples/3d/motion_blur.v` (Bevy's race track, moved by frame; two runs
  render the same frame without and with blur: the chased car's pixels are
  unchanged, the side scenery's edge strength drops to 0.62-0.64) passes on
  Metal with MSAA 4 and off, and on GL 4.1 with MSAA off (79 of 1.23 M
  pixels differ from Metal in the blurred frame). Simplified: wheels do not
  spin, no logo, Chase camera only, no help text. Bevy's inside-out sky
  sphere (scale -4000) does not show in Volery (the clear colour does): a
  negative-scale mesh issue outside this group, left as is. Recipe
  `examples/ci/pending/motion_blur.ron` awaits review.
- [x] **T11ad — auto exposure.** Compute histogram, compensation curve;
  `3d/auto_exposure`. Off without compute.
  Done 2026-12-04: `post_process.AutoExposurePlugin` (added by the app,
  as Bevy's is not in the default plugins), `AutoExposure` (Bevy's
  defaults; requires `render.Hdr`), `AutoExposureCompensationCurve` asset
  with `from_curve` over a `curve.CubicCurve[math.Vec2]`. Two compute
  passes of `shaders/post_process/auto_exposure/auto_exposure.glsl`
  (COMPUTE_HISTOGRAM / COMPUTE_AVERAGE) on T11l's compute support, with
  new `render.StorageBuffer` histogram and per-view state buffers. Bevy
  writes the result into the view's colour-grading exposure on the GPU;
  Volery's view block is CPU-filled, so the tonemapping pass reads the state
  buffer (`render.set_view_auto_exposure`, AUTO_EXPOSURE def of
  `tonemapping_frag`, new manifest axis). sokol departures: 256x1 curve
  texture, 32-thread average pass (Metal), histogram accumulation guarded to
  64 bins. `pkg/post_process/auto_exposure_test.v` (defaults, packing,
  Bevy's example curve, stage gating, both programs and the tonemapping
  variant compile on metal/glsl430/hlsl5). `examples/3d/auto_exposure.v`
  (1/60 s frames; Bevy's metering mask and curve; a bright emissive panel
  stands in for the KTX2 skybox) passes on Metal: the slot's sky goes from
  238.8 to 201.6 mean luma in 4 s, the dim wall from 4.1 to 89.8 in 11 s.
  On GL 4.1 it logs `AutoExposure is off` once and reports no compute.
  Recipe `examples/ci/pending/auto_exposure.ron` (frame 120, the adapted
  sky) awaits review; the metering mask is Bevy's
  `assets/textures/basic_metering_mask.png`.

## T13 — anti-aliasing

- [x] **T11ae — SMAA.** Presets, area and search LUT assets.
  Done 2026-12-04: `anti_alias.Smaa`, `SmaaPreset` (Bevy's defs),
  `SmaaPlugin` in the after-tonemapping stage, and Bevy's `AntiAliasPlugin`
  (added by `PbrPlugin` in place of `FxaaPlugin`).
  `shaders/anti_alias/smaa.glsl` ports Bevy's `smaa.wesl` (three passes as
  defs; the vertex-stage offsets computed in the fragment stage). The LUTs
  are Bevy's `SMAAAreaLUT.ktx2` / `SMAASearchLUT.ktx2` (SMAA, MIT), decoded
  by `tools/luts.vsh` (now plain 2D, R8 and RG8) into
  `assets/luts/smaa_{area,search}.lut`; `render.parse_lut` reads R8/RG8.
  Divergence: no stencil mask on the weight pass (Volery's colour passes have
  no stencil; the result is the same). Fixed on the way: `CameraSystem` now
  calls `Projection.update` when the projection is replaced (Bevy's
  `camera_projection.is_changed()`), so a swapped projection gets the
  viewport's aspect. Tests: `smaa_test.v` (defaults, preset defs, info
  packing, LUT sizes and formats, extraction, every pass at every preset
  compiling on every dialect), `fxaa_test.v`, `pkg/camera`.
  `examples/3d/anti_aliasing.v` (started here, finished in T11ag; simplified
  port: stand-in shapes for the FlightHelmet, ambient light for the KTX2
  environment map, menu on stdout) captures no AA, MSAA 4, FXAA, the four
  SMAA presets and orthographic SMAA, and checks each against no AA: SMAA
  changes 0.47-0.58 % of the pixels, at most 5.5 % of them more than two
  pixels from an edge, and the edges' squared luma steps fall to 0.49-0.52
  of no AA's (FXAA 0.33, MSAA 4 0.57). Passes on Metal and GL 4.1; GL
  differs from Metal in at most 15 of 1,228,800 pixels for the perspective
  SMAA captures (31 orthographic).
- [x] **T11af — TAA.** Jitter, history, reprojection with motion vectors.
  Done 2026-12-04: `anti_alias.TemporalAntiAliasing` (requires
  `camera.TemporalJitter`, `camera.MipBias`, depth and motion-vector
  prepasses), `TemporalAntiAliasPlugin` in `AntiAliasPlugin`, the
  `early_post_process` hook, `shaders/anti_alias/taa.glsl` (Bevy's
  `taa.wesl`). Jitter: `ExtractedView.temporal_jitter` / `mip_bias` from the
  camera, `jittered_clip_from_view` (Bevy's `jitter_projection`) in the pbr
  view uniform (with the unjittered `clip_from_world` and `mip_bias` now
  filled), the tonemapping view block, the skybox and the prepass, whose
  motion vectors stay unjittered (`unjittered_from_clip`, prepass vertex
  block 480 bytes); StandardMaterial samples with `view.mip_bias` (Bevy's
  `textureSampleBias`). The Halton offset is set in `create_views` (Bevy's
  `prepare_taa_jitter`), not in the parallel extraction. Divergences
  (README): `reset` honoured once per component change without writing the
  main world; per-view history textures. Tests: `taa_test.v` (defaults,
  required components, Halton, defs, reset semantics, Bevy's perspective
  and orthographic jitter, every variant compiling on every dialect),
  `prepass_test.v` (jittered raster, unjittered motion vectors).
  `3d/anti_aliasing` adds TAA (key 5) and three shots: static (80 frames;
  edge roughness 0.56 of no AA, no strong change away from edges),
  orthographic (0.47) and a cube sliding 3 px a frame compared with the same
  frame without AA (no ghosting: no pixel off the edges moves by more than
  24 levels). Reprojection checked by zeroing the motion vectors once: near
  the sliding cube the pixels more than 48 levels off no AA go from 1050
  to 563 with them. Passes on Metal and GL 4.1 (GL within 48, 151 and 720
  of 1.23 M pixels of Metal for the static, orthographic and sliding
  shots). Metal gate after the view-uniform and mip-bias changes:
  `3d_scene`, `3d_shapes`, `lighting` 0 pixels differ.
- [x] **T11ag — CAS**; `3d/anti_aliasing` with every mode but DLSS.
  Done 2026-12-04: `anti_alias.ContrastAdaptiveSharpening`, `CasPlugin` (in
  `AntiAliasPlugin`) in the `contrast_adaptive_sharpening` stage,
  `shaders/anti_alias/robust_contrast_adaptive_sharpening.glsl` (Bevy's
  RCAS port, `RCAS_DENOISE`). Tests: `contrast_adaptive_sharpening_test.v`
  (defaults, Bevy's extraction rules and clamp, packing, both variants
  compiling on every dialect). `examples/3d/anti_aliasing.v` now has every
  mode but DLSS with Bevy's keys (1-5, Q-T, 0, -/+, D, O; menu on stdout)
  and 16 deterministic captures (the shot systems are ordered; two Metal
  runs are identical): CAS steepens the edges to 1.12 of no AA and 1.11 of
  TAA without strong changes off the edges. Final Metal numbers (edge
  roughness against no AA): MSAA 4 0.57, FXAA 0.33, SMAA 0.49-0.52, TAA
  0.57 (sliding 0.54, orthographic 0.50). macOS GL 4.1 passes the same
  self-check; every capture is within 162 of 1,228,800 pixels of Metal
  (tolerance 2). Recipe `examples/ci/pending/anti_aliasing.ron` (TAA and
  CAS through `Custom` events, frame 90) awaits review.

## T14 — GPU-driven within D14

- [x] **T11ah — visibility ranges.** `VisibilityRange` with dithered cross-fade;
  `3d/visibility_range`.
  Done 2026-12-05: `camera.VisibilityRange` (`start_margin` /
  `end_margin` as `camera.DistanceRange`, `use_aabb`, Bevy's `abrupt`,
  `is_abrupt`, `is_visible_at_all`, `is_culled`), the
  `VisibleEntityRanges` resource and `CheckVisibilityRanges` (Bevy's
  `check_visibility_ranges`, up to 32 cameras) chained before
  `CheckVisibility`, which skips entities out of range of the view. Render
  side: the instance's range, `MeshPipelineKey::VISIBILITY_RANGE_DITHER`
  for crossfading ranges (`VISIBILITY_RANGE_DITHER`), Bevy's
  `get_visibility_range_dither_level` in the vertex stage (from
  `lod_view_world_position` and the mesh's own origin, a flat
  `visibility_range_dither` output) and `visibility_range_dither` (Bevy's
  4x4 threshold map) at the start of the standard fragment, forward and
  deferred G-buffer. Shadows and prepasses skip meshes out of range of the
  view's camera (Bevy's prepass fragment does not dither, so neither does
  Volery's). Divergence: Bevy reads the range from a table in mesh view
  binding 14 indexed by the low 16 bits of the mesh flags; every forward
  view and uniform slot is taken (§3.3), so the margins ride as four halves
  in `MeshUniform`'s two padding words (`visibility_range`, decoded by
  hand: GLSL 4.1 has no `unpackHalf2x16`); WGSL's saturating conversion of
  an empty margin's infinite quotient is an explicit step. Tests:
  `camera/visibility_range_test.v` (predicates; range culling by camera
  distance, origin and AABB centre), `pbr/visibility_range_test.v` (half
  packing with ties to even, the uniform words and AABB flag, crossfading
  key, auxiliary-mesh range filter, the dithered standard and mesh
  programs on Metal, GLSL 4.1 (uniform batch), GLSL 4.3 and HLSL 5 with no
  extra binding). Example `3d/visibility_range` (generated 64 x 32 and
  8 x 4 spheres coloured by level for the FlightHelmet models; Bevy's keys,
  menu on stdout): Metal captures high/low pixels near 69 851/0, crossfade
  at 3.5 units 11 273/10 470, far 0/7 180, culled 0/0, mode 2 7 673/0,
  prepass 69 851/0; macOS GL 4.1 passes the same self-check and every
  capture matches Metal (0 of 1 228 800 pixels over tolerance 2, max
  delta 1). Recipe `examples/ci/pending/visibility_range.ron` awaits
  review.
- [x] **T11ai — GPU mesh preprocessing.** Per-instance data built by compute on
  compute backends (`PreprocessingOnly`); `shader/automatic_instancing`. CPU path
  unchanged elsewhere.
  Done 2026-12-05: `render.GpuPreprocessingMode` (`none`,
  `preprocessing_only`; Bevy's `Culling` needs indirect draws, D14) from
  the backend (compute and the storage instance path; Bevy also turns it
  off on GL, Volery keeps it on GL 4.3), `render.PreprocessWorkItem`,
  `render.create_compute_storage_buffer` and a GPU-built mode of
  `GpuArrayBuffer` (slots counted, no CPU upload, the compute output bound
  at view 16). `pbr.MeshInputUniform` (Bevy's 112 bytes; the visibility
  range halves in its padding) built once per entity per frame from the
  render instance, and `MeshMaterialGpuBatchData`, which records a work
  item where the CPU provider writes a `MeshUniform`, so binning, batching
  and draws are unchanged. `pbr::render::mesh_preprocess` is Bevy's
  `mesh_preprocess.wesl` in direct mode (64 per workgroup, the inverse
  transpose on the GPU), dispatched once before the first view's draws.
  Divergences: no previous-input buffer (the CPU path also writes the
  current transform as the previous one; the prepass carries motion), the
  work-item count in uniform block 0 (no `arrayLength`: sokol gives Metal
  no buffer sizes). Frames before the pipeline is ready, GL 4.1 and
  `MeshMaterialPlugin{ use_gpu_instance_buffer_builder: false }` (Bevy's
  field) build on the CPU. `mesh.MeshTag` (Bevy's) reaches
  `Mesh.tag` on both paths. Tests: `pbr/mesh_preprocess_test.v` (input
  layout and offsets, input fields against the CPU `MeshUniform`, one
  input per entity and core, GPU-built buffer, the program on Metal, GLSL
  4.3 and HLSL 5 with views 3, 5, 6 and block 0). Example
  `shader/automatic_instancing` (a generated 128 x 128 image for Bevy's
  icon, 16 384 cubes; `--cpu-instancing` for the CPU path): Metal passes
  on the GPU path and the CPU path, and the two captures are identical
  (0 of 1 228 800 pixels, max delta 0); macOS GL 4.1 passes on the CPU
  path (against Metal 12.3 % of pixels differ at the 5-pixel cubes'
  multisampled edges, max delta 47; the colours inside match).
  `3d/visibility_range` rerun on Metal through the GPU path: all six
  captures identical to the CPU-built ones of T11ah (max delta 0). Recipe
  `examples/ci/pending/automatic_instancing.ron` awaits review.
## T15 — debug views

- [x] **T11aj — debug views.** Normals, cascades, clusters.
  Normals done 2026-12-05: Bevy 0.20's normals view is the render debug
  overlay (`bevy_dev_tools::render_debug`), so `dev_tools.render_debug`
  ports it (pulled forward from Phase 13's dev_tools): `RenderDebugOverlayPlugin`,
  `RenderDebugOverlay`, `GlobalRenderDebugOverlay`,
  `RenderDebugOverlayKeybindings` (F1/F2, off by default),
  `RenderDebugOverlayEvent`, `RenderDebugMode` (depth, normal, motion
  vectors, deferred, G-buffer base colour, emissive, metallic-roughness;
  not `DepthPyramid`: no GPU occlusion culling, D14), Bevy's `handle_input`
  and `update_overlay`; `shaders/dev_tools/debug_overlay.glsl` (Bevy's
  `debug_overlay.wesl`) in a new `debug_overlay` stage after CAS (Bevy's
  `.after(PostProcess)`). `render.ViewPrepassTextures.deferred` gives post
  passes the G-buffer. Tests: `render_debug_test.v` (defaults, Bevy's mode
  and opacity cycling, extraction, packing, defs, every mode with and
  without its buffer compiling on every dialect, the G-buffer as `uint`),
  `view_hooks_test.v`. `3d/deferred_rendering` adds the overlay with its
  keybindings (Bevy has no example using it) and checks the G-buffer
  normals: the floor shows linear (0.5, 1, 0.5); passes on Metal and GL 4.1,
  0 of 1,228,800 pixels differ between them. Its recipe shot (frame 9) is
  unchanged.
  Cascades done 2026-12-05: Bevy has them only as the forward def
  `DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES` (no Rust switch, no example);
  `shadow_sampling.glsl` ports `get_cascade_index` and
  `cascade_debug_visualization` over Volery's layer allocation, applied to
  each directional light's contribution before its shadow, as Bevy does. A
  material enables it from `specialize` (an `ExtendedMaterial` extension).
  Test: `debug_views_test.v` (compiles on every dialect, same views and
  blocks as the plain program). Checked with an uncommitted probe (12 cubes,
  4 cascades to 60 m, the def from an extension's `specialize`): at EV100 0
  with a 1 lx sun the floor shows Bevy's bands, red, yellow-green, green,
  blue, then magenta past the last cascade; at the default exposure the lit
  areas go dark, as in Bevy (its debug colour is not in physical units).
  Metal and GL 4.1 within 1 level, 0 of 1,228,800 pixels over tolerance.
  K4: `3d_scene`, `3d_shapes`, `lighting` match their references (0 pixels).
  Clusters done 2026-12-05: Bevy's `CLUSTERED_FORWARD_DEBUG_Z_SLICES`,
  `_CLUSTER_COMPLEXITY` and `_CLUSTER_COHERENCY` defs (again no Rust switch,
  no example) in `pbr_functions.glsl`: Bevy's `cluster_debug_visualization`
  over Volery's CPU clusters (`lighting_cluster_cell`, factored out of
  `lighting_cluster_texel` unchanged; the complexity count is the popcount of
  the cluster's light masks; the coherency hash, Bevy's `rand_f` now in
  `pbr::render::utils`, is of Bevy's cluster index). `debug_views_test.v`
  compiles each def and all four together on every dialect, with no new
  inputs. The same probe with 8 point lights shows the 10 % tints (z-slice
  bands, per-cluster tiles, a green low-count tint), each changing 751 k of
  1.23 M pixels by up to 36-57 levels; Metal and GL 4.1 within 1 level, 0
  pixels over tolerance. `deferred_test.v` and `volumetric_fog_test.v`
  (shaders importing the changed modules) pass. Bevy ships no example for
  the cascade or cluster views, so none was added; the probe stayed
  uncommitted.

## T16 — close

- [x] **T11ak — testbed/3d.** Light, Bloom, Gltf, Animation, Gizmos,
  GltfCoordinateConversion and RenderLayers scenes; references per plan
  decision 4.
  Progress 2026-12-05: `examples/testbed/3d.v` is Bevy's scene switcher
  (state scenes, `DespawnOnExit`, Space) with Bevy's `switch_scene_in_ci`
  as its bounded run: each scene is screenshot 30 frames after the switch
  and checked. Light, Bloom, RenderLayers and the Phase 7 white furnaces
  (one scene, the same 704x192 band centred in Bevy's 1280x720 window)
  pass on Metal and GL 4.1; GL 4.1 against Metal at most 2 pixels differ per
  scene. Added `light` lux/lumen constants (Bevy's `light_consts`) and a
  scene mode in `tools/screenshots.vsh` (a config without events: each
  `screenshot-<Scene>.png` against `reference/<name>/<Scene>.png`);
  `examples/ci/pending/3d.ron` awaits review.
  Gizmos scene: `pkg/gizmos` gained Bevy's stroke text (`text`,
  `text_sections`, `_2d`; Simplex Hershey tables converted from Bevy),
  `draw_grid` with per-axis outer edges and skew (`GridOptions`; Bevy's
  default draws no outer edges, `gizmos/3d_gizmos` passes all three and
  still matches its reference, 0 pixels differ) and `cube`
  (`gizmos_test.v`). Passes on Metal and GL 4.1 (0 pixels differ); bounded
  runs ignore Space, which a stray key press in the focused window sent.
  Gltf and Animation scenes, with stand-ins for Bevy's assets (the
  repository has no FlightHelmet, Fox or Pisa KTX2): the materials fixture
  scaled to the helmet's size with a two-tone environment, and the skinned
  strip fixture's `Wave` clip paused at 0.5 s by Bevy's
  `pause_animation_frame` observer of `WorldInstanceReady`. Fixed: the glTF
  material conversion set the emissive exposure weight to 1, which Bevy's
  loader leaves at 0, so glTF emission dimmed with the exposure
  (`gltf_test.v`; `gltf/gltf_materials` passes). All seven scenes pass on
  Metal and GL 4.1, at most 2 pixels differ per scene.
  GltfCoordinateConversion scene: Bevy's `GltfConvertCoordinates`
  (`GltfLoaderSettings.convert_coordinates` from a `.meta` file, or the
  `SpawnOptions` default; Volery's reflect reads no optional structs, so a
  load's settings apply when either flag is set): the scene root turns
  half about Y, meshes have x and z negated (positions, normals, tangents,
  morph targets; inverse bind poses times the flip) and every primitive
  gets a child turned back, as Bevy's mesh entities (`loader_test.v`). A
  new CC0 fixture `assets/fixtures/faces/` (generated) stands in for
  faces.glb; `show_aabbs` and the axes gizmo as in Bevy.
  Done 2026-12-05: all eight scenes (Light, Bloom, Gltf, Animation,
  Gizmos, GltfCoordinateConversion, the white furnaces, RenderLayers) pass
  their checks in one bounded run on Metal and GL 4.1; GL 4.1 against
  Metal: at most 2 pixels differ per scene, 15 in GltfCoordinateConversion
  (its one-pixel bounding-box lines). `examples/ci/pending/3d.ron`
  (per-scene references in `examples/ci/reference/3d/`) awaits review; the
  GL 4.3 and D3D11 runs are in the non-macOS todo.
- [x] **T11al — report and close.** Report in `tasks/`, roadmap status, spec
  ticked, non-macOS todo updated, plan and todo archived.
  Done 2026-12-05: [report](../05-12-26-phase-11-advanced-rendering-report.md);
  roadmap Phase 11 Done (100%), spec T16 ticked, plan and todo archived. Closed
  with the reviewed Metal references owed (user, 2026-12-05): the 38 recipes in
  `examples/ci/pending/`, listed in the non-macOS todo's macOS section.
