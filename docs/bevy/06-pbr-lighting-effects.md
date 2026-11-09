# Bevy 0.20.1 reference: 3D PBR, lighting and effects

> **Status:** research notes · 2026-11-08 · source: `.ref/bevy` at `a0577b5 Release 0.20.1` (`git describe` = `v0.20.1`).
> Covers `bevy_pbr`, `bevy_light`, `bevy_post_process`, `bevy_anti_alias`, `bevy_solari` (overview) and `bevy_gizmos_render`. It also covers the parts of `bevy_core_pipeline`, `bevy_render` and `bevy_camera` that decide how 3D looks: tonemapping, prepass, deferred, OIT, skybox and exposure.
> Paths are `crates/<crate>/src/<file>:<line>` unless stated otherwise. Shader files are `.wesl`. Claims not checked against source are marked *(unverified)*.
> `_release-content/` notes used here (`transmission_opt_in`, `material_oit_changes`, `tonemapping_moved_to_bevy_render`, `tonemapping_none_passthrough`) describe code that **is already in the 0.20.1 tree**. `atmosphere_multicam.md` describes a change that may come after 0.20; it is flagged where it is used.
> **sokol baseline.** The sokol bundled with the local V toolchain (`~/v/thirdparty/sokol/sokol_gfx.h`) predates compute support:
> - `SG_MAX_COLOR_ATTACHMENTS = 4` (`:1645`)
> - `SG_MAX_SHADERSTAGE_IMAGES = 12`, `SAMPLERS = 8`, `UBS = 4` (`:1647-1651`)
> - storage buffers must be read-only (`:976`, validation at `:3683`)
> - on GL, uniform blocks go through `glUniform4fv` (`:9528`)
> - no texture-to-texture copy
>
> Upstream sokol (2025 compute, storage-image and view updates) raises these limits *(exact upstream numbers unverified)*. **Every compute item below assumes decision D3 resolves to vendored upstream sokol.**

## 0. Headline findings

1. **Bevy's 3D renderer runs on GLES3/WebGL2.** Bevy drops to a non-compute path there, and Volery should copy that path as its baseline, not treat it as a fallback:
   - CPU cluster assignment (`crates/bevy_light/src/cluster/assign.rs`) and a 16 KiB uniform light list (`crates/bevy_pbr/src/cluster/mod.rs:31-35`)
   - CPU batching with `BatchedUniformBuffer` (`crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:23-57`)
   - single cubemap and single cascade shadows (`crates/bevy_pbr/src/render/light.rs:227-246`)
   - no GPU preprocessing on the GL backend (`crates/bevy_render/src/batching/gpu_preprocessing.rs:1550-1591`)

   The spec's "Directional, point, spot lights: storage buffers, compute" row describes only the optional fast path.
2. **Out of the box Bevy's look is `Tonemapping::TonyMcMapface` with a 48³ 3D LUT, `DebandDither::Enabled` on `Camera3d`, `Msaa::Sample4`, `Exposure` EV100 9.7, and the polynomial `F_AB`, not the DFG LUT.**
   - Default tonemapping: `crates/bevy_render/src/view/mod.rs:283-337`.
   - Dither default: `crates/bevy_core_pipeline/src/core_3d/mod.rs:104`.
   - MSAA default: `crates/bevy_render/src/view/mod.rs:251-252`.
   - Exposure default: `crates/bevy_camera/src/camera.rs:264-283`.
   - `dfg_lut` is missing from `3d_api` (`Cargo.toml:232-242`).
   - LDR cameras tonemap **inside the PBR fragment shader** (`TONEMAP_IN_SHADER`, `crates/bevy_pbr/src/render/mesh.rs:484-493`).

   Screenshot parity depends on all of these.
3. **sokol's hard gaps are narrower and different from what the spec lists.** The real blockers are:
   - read-write storage in fragment shaders, needed for OIT and GPU clustering
   - binding arrays, needed for clustered decals, light textures and multi-probe blending
   - indirect draw/dispatch, needed for GPU preprocessing, GPU clustering and meshlets
   - 64-bit image atomics, needed for meshlets
   - ray queries, needed for Solari
   - cube-map arrays, texture copies, dual-source blending, polygon-line mode and depth-clamp control, each of which has a cheap workaround

   Everything else is raster or compute that sokol already has.
4. **Several spec rows misdescribe the technique.**
   - SSAO is **VBAO** (visibility bitmask), not GTAO (`crates/bevy_pbr/src/ssao/ssao.wesl:1`).
   - Volumetric fog is **raster per fog volume**, not compute or froxels (`crates/bevy_pbr/src/volumetric_fog/volumetric_fog.wesl:1-14`).
   - Contact shadows are an **inline raymarch in the forward fragment shader** (`crates/bevy_pbr/src/render/pbr_functions.wesl:288-322`).
   - SSR is **deferred-only** (`crates/bevy_pbr/src/ssr/mod.rs:54-62`).
   - OIT needs **fragment-writable storage plus atomics** (`crates/bevy_core_pipeline/src/oit/resolve/mod.rs:71-88`).
5. **Raster-only V designs reach further than Bevy.** Atlases or array textures in place of binding arrays, a fullscreen depth-copy pass, and fragment ports of compute LUT passes would give Volery reflection probes, decals, SSR, DoF, volumetric fog and atmosphere on GLES3. Bevy disables all of these on WebGL2. Each one is a documented divergence, not a parity requirement.

---

## 1. Cross-cutting constraints for the V port

| Constraint | Bevy assumption | sokol reality | V design |
|---|---|---|---|
| Bind groups | 4 groups: view 0, view-env 1, mesh 2, material 3 (`crates/bevy_pbr/src/material.rs:75`) | One flat `sg_bindings` per draw plus uniform slots | A comptime slot map per shader permutation. Generated by reflecting over material struct attributes plus a fixed view/mesh prefix |
| Binding budget | View group alone uses bindings 0–38 (`crates/bevy_pbr/src/render/mesh_view_bindings.wesl:11-112`); StandardMaterial adds about 20 texture+sampler pairs (`crates/bevy_pbr/src/pbr_material.rs:55-745`) | 12 images and 8 samplers per stage (bundled); about 28 views and 16 samplers (upstream, *unverified*) | Merge LUTs into one array texture (LTC 2 layers, DFG, blue noise). Share one filtering sampler across material textures. Gate optional maps by permutation defines, as Bevy's cargo features do (`pbr_material.rs:858-956`) |
| Uniform data on GL | UBOs up to 16 KiB | `glUniform4fv` arrays; GLES3 guarantees about 224 fragment vec4s *(unverified)* | Large per-view arrays (lights, cluster indices) go in RGBA32F/32UI **data textures** read with `texelFetch` on GLES3, and read-only storage buffers elsewhere |
| Texture copy | `copy_texture_to_texture` (depth prepass copy `crates/bevy_core_pipeline/src/prepass/node.rs:245-253`, transmission `crates/bevy_pbr/src/transmission/node.rs:69-84`) | None | One shared fullscreen **blit pass** in the render core (Phase 5), with colour and `frag_depth` variants |
| Cube arrays | Point shadows and probes (`crates/bevy_pbr/src/render/light.rs:1486-1530`) | `SG_IMAGETYPE_CUBE` and `ARRAY` only (`sokol_gfx.h:1975-1978`) | A 2D-array atlas with 6 layers per cube and manual face selection, or octahedral layers |
| Fragment RW storage and atomics | OIT, GPU clustering, cluster raster | Storage buffers in vertex and fragment stages must be read-only | Gap. Patch sokol, or use raster alternatives |
| Indirect draws and dispatch | GPU preprocessing, GPU clustering, meshlets | Not confirmed (spec) | Gap. Phase 0 spike; CPU paths meanwhile |
| Pipeline state | Dynamic blend constant (bloom), polygon mode (wireframe), unclipped depth, dual-source blend (atmosphere) | Static `sg_pipeline` state, no polygon mode *(unverified upstream)* | Bake values into pipelines or encode them in alpha, use barycentric wireframe, and use Bevy's own `frag_depth` and `SrcAlpha` fallbacks |
| Runtime shader defs | naga_oil/WESL with runtime `shader_defs` (`crates/bevy_pbr/src/pbr_material.rs:1474-1590`) | Offline sokol-shdc | Enumerate reachable key bits at build time. Index a flat permutation table with a packed u64 key instead of hashing strings |
| Reverse-Z | Everywhere: `GreaterEqual` compare, sky at depth 0 | Metal, D3D11 and WebGPU fine. GL clip space is [-1,1] without `glClipControl` *(unverified for sokol)* | Render-core decision. GL may need its own projection matrices |

**Rust-shaped mechanisms used throughout this area → V**

| Bevy mechanism | Why Bevy has it | V replacement |
|---|---|---|
| `#[derive(AsBindGroup)]` with `#[texture(n)]`, `#[sampler(n)]`, `#[uniform]`, `#[bindless(...)]` (`crates/bevy_pbr/src/pbr_material.rs:22-26`) | No reflection, so a proc-macro builds layouts | Comptime `$for field in T.fields` over attributes generates the slot table, the std140 struct and the upload function |
| `ShaderType` / encase + `_webgl2_padding` cfg fields (`crates/bevy_pbr/src/deferred/mod.rs:44-49`, `crates/bevy_post_process/src/motion_blur/mod.rs:142-144`, skybox `crates/bevy_core_pipeline/src/skybox/mod.rs:81-101`) | encase cannot pad per backend | A comptime std140 generator pads automatically; drop every padding field |
| `trait Material` + generic `MaterialPlugin<M>`, `SpecializedMeshPipelines<M>` (`crates/bevy_pbr/src/material.rs:147-391`) | Monomorphisation per material type | A material struct plus a `MaterialDesc` value (shader ids, flags, fn pointers) registered at runtime, with a pipeline cache of type `map[u64]sg.Pipeline` |
| `ExtendedMaterial<B, E: MaterialExtension>` (`crates/bevy_pbr/src/extended_material.rs:31-151`) | Generic composition of two bind groups | A struct embedding `base StandardMaterial` and `ext E`. Comptime concatenates slot tables, with extension slots following the base slots, not a fixed offset of 100 |
| `bitflags!` (`StandardMaterialFlags`, `MeshPipelineKey`, `MeshFlags`) | Ergonomics | `@[flag] enum` or `u32`/`u64` consts with identical bit positions, so keys can be diffed against Bevy |
| `#[cfg(feature = "...")]` struct fields | Cargo features | Keep the field (costs memory only). `$if flag ?` for shader permutations |
| `ExtractComponentPlugin` + `UniformComponentPlugin` for one value (e.g. `crates/bevy_pbr/src/deferred/mod.rs:93-94`) | Generic plumbing | A direct `sg_apply_uniforms` from an extract function |
| `#[extract_component_sync_target]`, retained render entities | Cleanup without destructors | Rebuild per-view render data every frame from flat arrays |
| `Arc<Mutex<..>>` + `map_async` readback (`crates/bevy_pbr/src/cluster/gpu.rs:327-420`) | Async wgpu readback | No sokol equivalent. Size buffers conservatively |
| `const IS_LATE: bool` generic shadow passes (`crates/bevy_pbr/src/render/light.rs:2924-3029`) | Monomorphised hot path | A runtime bool |
| Extract written around the orphan rule (`crates/bevy_pbr/src/render/light.rs:285-298`) | Orphan rule | A generic extract |
| `#[require(...)]` | **Real design** (required components) | Keep |

---

## 2. Camera exposure, tonemapping, deband dither, colour grading

**Surface.**
- `Exposure { ev100 }`, default `EV100_BLENDER` = 9.7. `exposure() = 2^-ev100 / 1.2` (`crates/bevy_camera/src/camera.rs:233-283`). Presets: SUNLIGHT 15, OVERCAST 12, INDOOR 7.
- `Tonemapping` (`crates/bevy_render/src/view/mod.rs:283-337`, moved here from core_pipeline per `tonemapping_moved_to_bevy_render.md`). Variants: `None`, `Linear`, `Reinhard`, `ReinhardLuminance`, `AcesFitted`, `AgX`, `SomewhatBoringDisplayTransform`, **`TonyMcMapface` (default)**, `BlenderFilmic`, `KhronosPbrNeutral`.
- `None` is a full passthrough: no grading, no dither, no negative clamp. `Linear` keeps the grading, dither and clamp (`tonemapping_none_passthrough.md`; warning at `crates/bevy_core_pipeline/src/tonemapping/mod.rs:109-142`).
- `Camera2d` defaults to `Linear` (`crates/bevy_core_pipeline/src/core_2d/mod.rs:56`).
- `DebandDither` defaults to `Disabled` (`crates/bevy_render/src/view/mod.rs:351-355`), **but `Camera3d` registers it as `Enabled`** (`crates/bevy_core_pipeline/src/core_3d/mod.rs:104`).
- `ColorGrading { global, shadows, midtones, highlights }`:
  - `ColorGradingGlobal { exposure, temperature, tint, hue, post_saturation, midtones_range 0.2..0.7 }`
  - `ColorGradingSection { saturation, contrast, gamma, gain, lift }` (`crates/bevy_render/src/view/mod.rs:490-620`)
  - The GPU form is `ColorGradingUniform` with a precomputed white-balance `Mat3`.

**Technique.**
- `tone_mapping()` (`crates/bevy_core_pipeline/src/tonemapping.wesl:373`) runs in this order:
  1. exposure
  2. hue rotation
  3. white balance
  4. sectional grading (`@if(SECTIONAL_COLOR_GRADING)`)
  5. the operator
  6. post-saturation
- The pass is a fullscreen fragment, `tonemapping_frag.wesl:18`.
- `screen_space_dither` is at `tonemapping.wesl:305`.
- LUT operators read one **3D texture**:
  - TonyMcMapface: 48³, `stimulus/(stimulus+1)` mapping (`tonemapping.wesl:88-92`)
  - AgX and SBDT: `AgX-default_contrast.ktx2`, `applyLUT3D(..., 32)` (`:413`)
  - BlenderFilmic: `Blender_-11_12.ktx2`

  The LUTs are embedded only with `tonemapping_luts` (`crates/bevy_core_pipeline/src/tonemapping/mod.rs:55-83`), which **is** in the default `3d_api` collection (`Cargo.toml:240`). Without the feature a placeholder is used and an error is logged (`:226-250`).
- **LDR cameras skip the tonemapping pass.** The mesh pipeline sets `TONEMAP_IN_SHADER` (+ `DEBAND_DITHER`) when the camera is not HDR, and `main_pass_post_lighting_processing` tonemaps in the PBR fragment shader (`crates/bevy_pbr/src/render/mesh.rs:484-493`, `crates/bevy_pbr/src/render/pbr_functions.wesl:978`).
- HDR cameras render to `Rgba16Float` (`crates/bevy_render/src/view/mod.rs:990`) and tonemap in a post pass. Ping-pong goes through `ViewTarget::post_process_write` (`:1034`).

**sokol: Yes on all backends.** 3D textures exist (`SG_IMAGETYPE_3D`). Load the KTX2 LUTs once at build time and convert them to raw RGBA16F, which removes the zstd/KTX2 dependency from Phase 7.

**V-way.**
- **Uber post pass.** Bevy runs `post_processing` (CA, vignette, lens distortion) → `tonemapping` → FXAA/SMAA → CAS → upscaling blit (`crates/bevy_post_process/src/effect_stack/mod.rs:170`, `crates/bevy_anti_alias/src/fxaa/mod.rs:105`). The effect stack, the tonemapping and the final blit are per-pixel functions of one HDR texture, so they can be one fragment pass that renders straight into the sokol swapchain pass. This is bit-equivalent, because CA's offset taps go through the same per-sample tonemap.
  - With FXAA or SMAA, split it into tonemap and FXAA+upscale passes.
  - This saves one to three sokol passes and render-target switches per frame.
- Keep `TONEMAP_IN_SHADER` exactly. It is already the fast path for LDR.

**Parity.**
- Default operator and dither.
- `Linear` vs `None` semantics.
- `post_saturation` is applied after tonemapping.
- The testbed white-furnace scenes use `Tonemapping::None` + `DebandDither::Disabled` + `Hdr`.

**Examples.** `tonemapping`, `color_grading`, `auto_exposure`.

---

## 3. StandardMaterial and the BRDF

**Surface.** `StandardMaterial` is at `crates/bevy_pbr/src/pbr_material.rs:35-790`. It has:
- base colour, emissive, metallic-roughness, normal and occlusion textures, each with a `UvChannel`
- reflectance, specular_tint, diffuse/specular transmission, thickness, ior, attenuation
- clearcoat (plus roughness and normal), anisotropy strength/rotation/texture
- double_sided, cull_mode, unlit, fog_enabled, alpha_mode, depth_bias
- depth_map / parallax settings, lightmap_exposure, opaque_render_method, uv_transform

Optional textures are gated by cargo features: `pbr_transmission_textures`, `pbr_specular_textures`, `pbr_multi_layer_material_textures`, `pbr_anisotropy_texture`.

**Defaults** (`pbr_material.rs:858-956`): base_color WHITE, perceptual_roughness **0.5**, metallic 0, reflectance **0.5** (= 4 % F0), ior 1.5, attenuation_distance ∞, clearcoat_perceptual_roughness 0.5, cull_mode Back, fog_enabled true, alpha_mode Opaque, parallax_depth_scale 0.1, max_parallax_layer_count 16, parallax method Occlusion, lightmap_exposure 1, opaque_render_method Auto. `From<Color>` switches to `Blend` when alpha < 1 (`:958-969`); `Auto` resolves to Forward if diffuse_transmission > 0 (`:1424-1431`).

**GPU layout.**
- `StandardMaterialUniform` (`:1028-1071`):
  - `reflectance` is a vec3: `linear(specular_tint) * reflectance`
  - anisotropy rotation is uploaded as cos/sin
  - alpha_cutoff is 0.5 unless `Mask(c)`
- `StandardMaterialFlags` (`:981-1023`): bits 0–20 mark which textures are present. The alpha mode sits in the top 3 bits (shift 29).
- `TWO_COMPONENT_NORMAL_MAP` is set for RG8/BC5 normal maps.
- `StandardMaterialKey` is a u64 (`:1250-1279`) holding cull mode, normal map, relief, transmission, clearcoat, anisotropy and per-texture UV bits. `depth_bias` is an i32 in the high 32 bits (`:1405-1407`).

**BRDF (Filament-style).** `D_GGX` (`crates/bevy_pbr/src/render/pbr_lighting.wesl:146`), `V_SmithGGXCorrelated` (`:185`), `F_Schlick` (`:306-323`), Burley diffuse (`:510-524`).
- Multiscatter energy compensation: `Fr *= 1 + F0*(1/(F_ab.x+F_ab.y) − 1)` (`:331-344`).
- `F_AB`:
  - With the `dfg_lut` feature: a LUT from `environment_map/dfg.ktx2`, bound at view slots 37/38 (`crates/bevy_pbr/src/lib.rs:331-353`).
  - Otherwise: Karis's mobile polynomial clamped to ≥ 5e-5 (`pbr_lighting.wesl:527-540`).
- Perceptual roughness is clamped to ≥ 0.089 (`:546-552`).
- F0 = `mix(0.16·reflectance², base, metallic)` (`pbr_functions.wesl:278-286`).
- Ambient uses EnvBRDFApprox with specular occlusion (`render/pbr_ambient.wesl`).
- Clearcoat is a second GGX lobe with F0 0.04 (`pbr_lighting.wesl:435-455`).
- Anisotropy uses `D_GGX_anisotropic`/`V_GGX_anisotropic` (`:170-210`, `:458-495`) plus `bend_normal_for_anisotropy` for IBL (`pbr_functions.wesl:221`).
- KHR specular scales reflectance by `specular*0.5` (`pbr_fragment.wesl:276-290`).
- Parallax uses steep/occlusion or relief mapping (`render/parallax_mapping.wesl:40`; `ParallaxMappingMethod`, relief default 5 steps, `crates/bevy_pbr/src/parallax.rs:16-44`).

Entry points: `fragment` (`render/pbr.wesl:35`) → `pbr_input_from_standard_material` (`pbr_fragment.wesl:71`) → `apply_pbr_lighting` (`pbr_functions.wesl:326`) → `main_pass_post_lighting_processing` (fog, in-shader tonemap, dither, premultiply; `pbr_functions.wesl:978`).

**sokol: Yes,** all raster. The only constraint is the binding budget (§1).

**V-way.**
- Generate one std140 struct per permutation at comptime.
- Pack the flags u32 when the asset changes, not every frame.
- Ship the DFG LUT as raw RG16F bytes (size *unverified*) behind a runtime switch.

**Parity.**
- The default build uses the **polynomial** F_AB. A Volery that always uses the LUT will not match default-Bevy screenshots. Provide both and default to the polynomial.
- **White furnace baselines** are in `examples/testbed/3d.rs:511-680` (scenes `WhiteFurnaceSolidColorLight`, `WhiteFurnaceEnvironmentMapLight`): an 11×5 sphere grid (metallic 0→1 by roughness 0→1), `GlobalAmbientLight::NONE`, `EnvironmentMapLight::solid_color(WHITE)` or `GeneratedEnvironmentMapLight` at intensity 500, a white Rgba16Float cube skybox at brightness 500, `Hdr` + `Tonemapping::None` + `DebandDither::Disabled`, orthographic scale 0.01.
- CI screenshots each testbed scene 100 frames after it is switched to (`examples/testbed/helpers.rs:17-30`, `.github/example-run/testbed_3d.ron`). **Port this harness as Volery's first 3D baseline.**

**Dependencies.** Mesh pipeline, MikkTSpace tangents (normal maps, parallax, anisotropy), UV1 (lightmaps).

**Examples.** `pbr`, `3d_scene`, `3d_shapes`, `texture`, `vertex_colors`, `parallax_mapping`, `clearcoat`, `anisotropy`, `specular_tint`, `animated_material`, `shader/extended_material`, `testbed_3d`.

### 3.1 Alpha modes

- `AlphaMode` has seven variants (`crates/bevy_material/src/alpha.rs:9-47`): Opaque, Mask(f32), Blend, Premultiplied, Add, Multiply, AlphaToCoverage.
- Pipeline key mapping (`crates/bevy_pbr/src/material.rs:689-703`):
  - Premultiplied and Add share `BLEND_PREMULTIPLIED_ALPHA`; the shader tells them apart.
  - Mask sets `MAY_DISCARD`.
  - **AlphaToCoverage falls back to `MAY_DISCARD` when MSAA is off.**
- Blend states (`crates/bevy_pbr/src/render/mesh.rs:3525-3570`): Multiply is `src=Dst, dst=OneMinusSrcAlpha`; A2C has no blend, depth write on, and `alpha_to_coverage_enabled`.
- Phases (`material.rs:1301-1311`):
  - Blend, Premultiplied, Add, Multiply → `Transparent3d`
  - Opaque, A2C → `Opaque3d`
  - Mask → `AlphaMask3d`
  - materials that read the transmission texture → `Transmissive3d`
- **sokol: Yes.** `alpha_to_coverage_enabled` exists (`sokol_gfx.h:3190`), and so do blend factors. A2C is raster-only, so it belongs in Phase 7, not 11.
- **Examples:** `blend_modes`, `transparency_3d`.

### 3.2 Transmission (specular, diffuse, thickness, IOR)

- **Surface:**
  - The material fields from §3.
  - The camera component `ScreenSpaceTransmission { steps: 1, quality: Medium }` (`crates/bevy_pbr/src/transmission/mod.rs:63-130`). Taps per quality level: Low 4, Medium 8, High 16, Ultra 32.
  - **Opt-in in 0.20.1.** `Camera3d` does not require the component (`crates/bevy_camera/src/components.rs:24`; `transmission_opt_in.md`). Without it, transmissive materials fall back to their alpha-mode phase.
- **Technique:**
  - `Transmissive3d` is depth-sorted and split into `steps` ranges.
  - Before each range the main colour is copied into a transmission texture (`transmission/node.rs:69-84`, single mip).
  - The shader does a spiral-tap blur scaled by roughness²/view_z (`crates/bevy_pbr/src/transmission.wesl:23-193`).
- **sokol: Yes with workaround.** Use the blit pass in place of the copy. MSAA targets must be resolved first.
- **V-way:** with `steps == 1`, render opaque geometry to an offscreen image and sample it directly while drawing transmissive meshes into the HDR target. That saves one pass.
- **Examples:** `transmission`.

---

## 4. Material pipeline, mesh uniforms, GPU-driven rendering, bindless

**Specialisation.** `MeshPipelineKey` is a u64 (`crates/bevy_pbr/src/render/mesh.rs:3095-3212`).
- Flag bits 0–24: `TONEMAP_IN_SHADER`, `DEBAND_DITHER`, `DEPTH/NORMAL/DEFERRED/MOTION_VECTOR_PREPASS`, `MAY_DISCARD`, `ENVIRONMENT_MAP`, `SSAO`, `UNCLIPPED_DEPTH_ORTHO`, `TEMPORAL_JITTER`, `VIEW_TRANSMISSION_TEXTURE`, `LIGHTMAPPED`, `LIGHTMAP_BICUBIC_SAMPLING`, `IRRADIANCE_VOLUME`, `VISIBILITY_RANGE_DITHER`, `SSR`, `HAS_PREVIOUS_SKIN/MORPH`, `OIT_ENABLED`, `DISTANCE_FOG`, `ATMOSPHERE`, `INVERT_CULLING`, `PREPASS_READS_MATERIAL`, `CONTACT_SHADOWS`.
- Packed fields: MSAA (3 bits), blend (3), tonemap method (4), shadow filter (2), projection (2), transmission quality (2).

A Volery cache keyed by this same u64 can be checked against Bevy. **Every combination that reaches a shader def needs a prebuilt sokol-shdc permutation; count the reachable set in Phase 5 (D5).**

**Mesh uniforms.**
- `MeshUniform` (`mesh.rs:527-572`): world_from_local and previous as transposed 3×vec4, packed inverse-transpose 3×3, flags, lightmap uv_rect as 4×unorm16, first_vertex_index, current_skin_index, material_and_lightmap_slot (lo16 material, hi16 lightmap), tag, morph descriptor index, metadata index.
- `MeshFlags` (`:739-760`): LOD in the low 16 bits; bits 27–31 are AABB visibility range, NO_FRUSTUM_CULLING, SHADOW_RECEIVER, TRANSMITTED_SHADOW_RECEIVER, SIGN_DETERMINANT.
- Without storage buffers, `GpuArrayBuffer` becomes a `BatchedUniformBuffer` with dynamic offsets. Batch size = min(max UBO, 1 MiB)/size, lowered on WebGL2 because of shader compile times (`crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:23-57`). It is declared as `array<Mesh, PER_OBJECT_BUFFER_BATCH_SIZE>` (`crates/bevy_pbr/src/render/mesh_bindings.wesl:4-7`).
- **V-way (recommended baseline on every backend).** Put per-instance data (3×vec4 transform + uvec4 flags/slots) in an **instanced vertex buffer** with `PER_INSTANCE` step. It needs no storage, works the same on GLES3 and Metal, and instances every identical mesh+material bin. Fill it from SoA transform arrays each frame with no per-entity allocation. Keep `MeshInputUniform`'s layout (`mesh.rs:578-640`) so the compute path can be added later.

**GPU preprocessing and occlusion culling.**
- `GpuPreprocessingMode` has `None`, `PreprocessingOnly` and `Culling` (`crates/bevy_render/src/batching/gpu_preprocessing.rs:150-166`).
  - It is `None` on GL, without compute, and on blocklisted Adreno ≤730 and Mali < 48 drivers.
  - `Culling` needs `INDIRECT_FIRST_INSTANCE`, immediates, ≥12 storage textures and ≥10 storage buffers per stage (`:1550-1591`).
- Compute chain (workgroup 64 unless noted): `unpack_bins` (`render/unpack_bins.wesl:67`) → `allocate_uniforms`, a Hillis–Steele scan at wg 256 (`render/allocate_uniforms.wesl:84,154,194`) → `mesh_preprocess`, frustum + Hi-Z occlusion with `EARLY_PHASE`/`LATE_PHASE` and atomics (`render/mesh_preprocess.wesl:162`) → `reset_indirect_batch_sets` (`:13`) → `build_indirect_params` (`render/build_indirect_params.wesl:61`). The chain ends in `multi_draw_indexed_indirect(_count)` (`mesh.rs:4746-4860`).
- Two-phase occlusion culling (`OcclusionCulling`, `crates/bevy_render/src/occlusion_culling/mod.rs:73`) builds its Hi-Z pyramid with `downsample_depth.wesl`, writing 12 r32float storage mips in one dispatch (`crates/bevy_core_pipeline/src/mip_generation/experimental/downsample_depth.wesl:15-24`).
- **sokol: Gap.** Compute and storage are fine, but there are no indirect draws (unconfirmed) and `base_instance` support is *unverified*. GLES3 never gets this path, just as Bevy's GL backend does not. **Interim plan:** CPU frustum culling over SoA AABBs plus CPU batching. That is competitive at the scale of Bevy's examples.

**Bindless.**
- Shared binding arrays: an index table at binding 0, samplers at 1–3, and texture arrays at 4–9 for 1d/2d/2d_array/3d/cube/cube_array (`crates/bevy_render/src/bindless.wesl:1-40`).
- The slab limit is 64 on macOS/iOS and 2048 elsewhere (`crates/bevy_render/src/render_resource/bindless.rs:24-32`).
- Without arrays, Bevy falls back to one bind group per material. WebGL2 always takes this fallback.
- **sokol: Gap for true bindless.** V workaround (the spec's "partial bindless"):
  - per-material uniforms in one read-only storage buffer indexed by slot
  - textures in `sg_image` 2D-array atlases bucketed by (size, format), resized at asset-processing time
  - GLES3 stays per-draw

**Examples.** `occlusion_culling`, `visibility_range`, `shader/automatic_instancing`, `shader/shader_material_bindless`, `shader/extended_material_bindless`.

---

## 5. Lights and units (`bevy_light`)

**Surface and defaults.**

| Light | Location | Intensity | Other defaults | Biases |
|---|---|---|---|---|
| `PointLight` | `crates/bevy_light/src/point_light.rs:130-154` | 1 000 000 lm (`VERY_LARGE_CINEMA_LIGHT`, `lib.rs:117`) | range 20, radius 0; `shadow_maps_enabled`, `contact_shadows_enabled`, `soft_shadows_enabled` all false | depth 0.08, normal 0.6, `shadow_map_near_z` 0.1 |
| `SpotLight` | `spot_light.rs:128-168` | 1 000 000 lm | inner 0, outer π/4 (< π/2) | depth 0.02, normal 1.8 |
| `DirectionalLight` | `directional_light.rs:148-167` | `lux::AMBIENT_DAYLIGHT` = 10 000 | `soft_shadow_size` only with `experimental_pbr_pcss` | depth 0.02, normal 1.8 |
| `RectLight` | `rect_light.rs:13-51` | 1 000 000 lm | 1×1 m, faces −Z, range 20; **no shadows**; needs `area_light_luts` | — |

- `SunDisk` (EARTH 0.00930842 rad) is used only by the atmosphere (`directional_light.rs:268-316`).
- `GlobalAmbientLight` is a resource: white, **80 cd/m²** (`crates/bevy_light/src/ambient_light.rs:83-94`). The per-camera override is `AmbientLight`.
- Shadow map sizes:
  - `DirectionalLightShadowMap { size: 2048 }` is shared with spot lights (`directional_light.rs:183-214`); sizes that are not a power of two are corrected.
  - `PointLightShadowMap { size: 1024 }`.
- Markers: `NotShadowCaster`, `NotShadowReceiver`, `TransmittedShadowReceiver` (`lib.rs:264-282`), and `VolumetricLight` (`volumetric.rs:16`).
- `LightPlugin` runs cluster assignment, frusta, cascades and light visibility in main-world `PostUpdate` (`lib.rs:166-252`).

**Unit conversion at extraction (parity-critical).**
- Point: lm / 4π → cd (`crates/bevy_pbr/src/render/light.rs:571-574`).
- **Spot: also lm / 4π.** It is not divided by the cone's solid angle (`:707-713`).
- Rect: lm / (w·h·π) (`:918-927`).
- Directional: lux as-is.
- All of them are multiplied by `view.exposure` in the shader (`pbr_functions.wesl:850,901`).
- Range window: `saturate(1−(d²/r²)²)² / max(d², 1e-4)` (`pbr_lighting.wesl:128-137`).
- Spot cone: scale/offset precomputed on the CPU (`light.rs:1348-1349`) and squared in the shader.

**Spherical area lights.** `radius` drives Karis representative-point specular `a' = saturate(a + r/(2d))` with a solid-angle clamp (`pbr_lighting.wesl:360-399,678-682`). It does not affect diffuse.

**Rect lights (LTC).**
- Heitz 2016: transform the quad, clip it to the horizon (≤ 5 vertices) and sum the edge integrals (`pbr_lighting.wesl:955-1019`).
- The LUT `ltc/ltc.ktx2` is a 2-layer 2D array, bound at view slots 35/36 (`crates/bevy_pbr/src/lib.rs:162-172,302-327`).
- At most 8 rect lights. They are clustered only when storage buffers exist (`light.rs:227-246,1176-1179`).

**sokol: Yes**, all shader maths. Ship the LTC LUT as raw float layers.

**Rust → V.** `add_visibility_class::<Marker>` keyed by TypeId → an enum or bitmask.

**Parity.** The units table, exposure, and the testbed `Light` scene (PointLight/SpotLight/RectLight at 100 000 lm, DirectionalLight `lux::OVERCAST_DAY`, `examples/testbed/3d.rs:~128-205`).

**Examples.** `lighting`, `spotlight`, `rect_light` (needs `area_light_luts`), `spherical_area_lights`, `gizmos/light_gizmos`.

---

## 6. Clustered forward: assignment and light storage

**Config.** `ClusterConfig` is `None`, `Single`, `XYZ` or `FixedZ` (`crates/bevy_light/src/cluster/mod.rs:107-140`).
- Default: `FixedZ { total: 4096, z_slices: 24, first_slice_depth: 5.0, far_z_mode: MaxClusterableObjectRange, dynamic_resizing: true }` (`:289-306`).
- X and Y come from the aspect ratio.

**CPU assignment** (`crates/bevy_light/src/cluster/assign.rs`, Bevy's GL path and Volery's baseline):
- Logarithmic z slices: slice 0 covers [0, near], and slice k starts at `near·(far/near)^((k−1)/(n−1))` (`:905-923`). Orthographic projections use linear slices.
- The shader inverts this with `cluster_factors` (`:819-833`; `crates/bevy_pbr/src/render/clustered_forward.wesl:38-55`).
- Each object is a sphere:
  1. frustum test
  2. NDC AABB
  3. per-z-plane and per-row refinement (`assign.rs:495-650`)
  4. a cone test for spots (`:713-731`)
- Order: point, spot, rect, reflection probe, irradiance volume, decal (`:114-131`). **Probes and decals share the cluster lists with lights.**

**Storage.**
- `GpuClusteredLight` is 80 B (3 vec4s + 8 scalars), shared by point, spot and rect lights (`crates/bevy_pbr/src/cluster/mod.rs:112-136`; `mesh_view_types.wesl:1-16`).
- Directional lights live in the per-view `Lights` uniform (`mesh_view_types.wesl:64-86`). Limits (`light.rs:227-246`): `MAX_DIRECTIONAL_LIGHTS` 10 (1 on WebGL2) and `MAX_CASCADES_PER_LIGHT` 4 (1 on WebGL2).
- **Uniform fallback** (fewer than 3 storage bindings), packed to fit a 16 KiB UBO:
  - at most **204** clusterable objects (`cluster/mod.rs:31-35`)
  - per cluster, one u32 holding a 14-bit offset, a 9-bit point count and a 9-bit spot count (`:834-859`; `clustered_forward.wesl:116-122`)
  - u8 indices packed four per u32 (`:149-153`)
  - no probes and no decals in clusters (`cluster/mod.rs:197-199`)
  - on overflow, objects are sorted (type, shadows first, volumetric first, entity) and the list is truncated (`assign.rs:107-131,296-321`)

**GPU clustering** (`crates/bevy_pbr/src/cluster/gpu.rs:1-47`).
- It is the default when compute and ≥ 1 storage buffer per stage are available. It is disabled on Android and the iOS simulator (`cluster/mod.rs:61-103`).
- Passes:
  1. `z_slice_main` compute: `atomicAdd` into indirect args and `atomicMax` on the far z (`cluster_z_slice.wesl:46-193`).
  2. A count pass: rasterise per-slice instances with `draw_indexed_indirect` into a dummy R8 target. The fragment `atomicAdd`s per-cluster counters (`cluster_raster.wesl:162-245,464-480`).
  3. Two prefix-sum computes (`cluster_allocate.wesl:42-111`).
  4. A populate raster pass.
  5. Overflow handling through async readback (`gpu.rs:327-420`).
- **sokol: Gap.** It needs indirect draws, RW storage plus atomics in the fragment stage, and readback.

**sokol verdicts.**
- CPU path: **Yes with workaround on GLES3.** Bevy's 16 KiB UBO does not map to sokol's `glUniform4fv` path, so on GLES3 put the light records, cluster offsets and indices in RGBA32F/RGBA32UI data textures read with `texelFetch`. Use read-only storage buffers elsewhere.
- A later **compute-only clusterer** (one thread per cluster, sized conservatively, no raster or readback) is a valid Phase 11 item.

**V-way.**
- Spheres as SoA, written straight into the upload staging array.
- u16 indices when storage is available.
- Parallelise per z slice.
- Sort with a packed-u64 radix sort in place of `sort_by_cached_key`.
- A comptime size check replaces `const _: () = assert!` (`cluster/mod.rs:34`).
- **Decide the clusterable-object layout (lights + probes + decals) in Phase 7**, so Phase 11 does not have to rework it.

**Tests.** Port the two tests in `crates/bevy_light/src/cluster/test.rs:28,40` (4096-cluster cap, screen fit).

---

## 7. Shadows: cascades, cubemaps, PCF, PCSS, biases

**Textures and passes.**
- All shadow maps are `Depth32Float` (`crates/bevy_pbr/src/render/mod.rs:19-20`).
- Point lights: 6·N layers viewed as a `CubeArray`, or a single `Cube` on WebGL2 (`light.rs:1486-1530`).
- Directional cascades and spot lights share one `D2Array`, cascades first (`:1532-1578`).
- On WebGL2: 1 layer and 1 cube (`:1171-1174`). The layer budget limits how many lights can cast shadows (`:1225-1278`).
- Comparison samplers use `GreaterEqual` (reverse-Z), linear filtering and clamp. PCSS adds a non-comparison linear sampler (`:248-283`).
- Each face, cascade or spot light is a retained view with its own binned `Shadow` phase (`:1642-1715`).
- Draws use the depth-prepass pipeline, depth-only unless the material may discard (`:2380-2391,2627-2640`).
- Projections:
  - cube faces: `perspective_infinite_reverse(π/2, 1, near)` (`:1320`)
  - spot lights: `2·outer` field of view (`crates/bevy_light/src/spot_light.rs:202-205`)
  - directional lights: `UNCLIPPED_DEPTH_ORTHO`, emulated by writing `frag_depth` when `DEPTH_CLIP_CONTROL` is missing (`crates/bevy_pbr/src/prepass/mod.rs:427-493`)

**Cascades** (`crates/bevy_light/src/cascade.rs`).
- Defaults: 4 cascades (1 on WebGL2), min 0.1, max **150**, first far bound **10**, overlap 0.2 (`:137-158`).
- Far bounds are exponential (`:41-55`). Each near bound is `(1−overlap)·previous far` (`:235-240`).
- Each cascade fits a sphere: diameter = ceil(largest diagonal), with the centre snapped to whole texels (`:264-336`).
- In the shader: the first cascade with `far_bound > −view_z`, with a linear blend across the overlap (`crates/bevy_pbr/src/render/shadows.wesl:134-142,244-260`). A cascade debug overlay is at `:263-278`.

**Biases (parity-critical).**
- Point: normal bias × `2/size·√2`, then × largest-axis distance in the shader. The depth bias is applied along the light direction (`light.rs:461-466,580-584`; `shadows.wesl:17-66`).
- Spot: normal bias × `2·tan(outer)/size·√2` (`light.rs:702,719-723`).
- Directional: normal bias × √2 on the CPU and × cascade texel size in the shader (`light.rs:880`; `shadows.wesl:188-190`).

**Filtering.** `ShadowFilteringMethod` is a camera component (`crates/bevy_light/src/lib.rs:291-318`; `shadow_sampling.wesl:252-270`):
- `Hardware2x2`
- **`Gaussian` (default)**: Castaño 2013, 9 taps (`:101`)
- `Temporal`: Jimenez 2014, 8-tap spiral rotated per frame by IGN (`:149-215`); needs TAA to look right

Cube maps apply the 2D kernels through an orthonormal basis (`:415-520`).

**PCSS** (`experimental_pbr_pcss`).
- An 8-tap blocker search, then penumbra `max((zb−d)·size/d, 0.5)`, then Jimenez filtering (`:217-310`).
- For point and spot lights the light size is `radius`.
- **On WebGL2 the blocker search returns 0**, because sampling one texture with two samplers breaks there (`:34-37`).

**sokol: Yes with workaround.**
- Comparison samplers, depth images, `ARRAY` and `CUBE` types, and per-layer attachments (2025 views) cover everything except cube arrays.
- **V design:** one 2D-array **shadow atlas** with cascades + spots + 6 layers per point light, manual face selection, and a single `sampler2DArrayShadow` binding. It works on every backend including GLES3. Bevy's single-cascade limit on WebGL2 comes from wgpu, not GLES3 *(unverified)*, so Volery can offer 4 cascades there.
- Keep the `frag_depth` unclipped-depth emulation, since sokol has no depth-clamp toggle *(unverified)*.
- PCSS needs only shader code and one sampler. sokol's GL backend uses sampler objects, so two samplers on one texture should work on GLES3 *(unverified)*.

**V-way.** One atlas and one comparison sampler. Optional cached static-light maps (a Volery extension).

**Rust → V.** `const IS_LATE` → a runtime bool; the orphan-rule extract → a generic extract (§1).

**Examples.** `shadow_biases`, `shadow_caster_receiver`, `pcss` (needs `experimental_pbr_pcss`), `lighting`, `spotlight`.

**Tests.** `cascade.rs` has no tests. Add a golden test for texel snapping in `calculate_cascade`.

---

## 8. Prepass and deferred

**Prepass surface.**
- Camera markers: `DepthPrepass`, `NormalPrepass`, `MotionVectorPrepass`, `DeferredPrepass` (`crates/bevy_core_pipeline/src/prepass/mod.rs:65-85`).
- `*DoubleBuffer` variants keep the previous frame (`:88-97`).
- `NoBackgroundMotionVectors`.
- `PreviousViewData` (`:102-110`).
- Per-material `prepass_enabled`.
- The prepass draws only opaque and mask meshes, and fills the main depth buffer.

**Prepass formats.**

| Target | Format | Notes |
|---|---|---|
| Normals | `Rgb10a2Unorm` | world normal ×0.5+0.5 |
| Motion vectors | `Rg16Float` | +x right, +y down |
| Depth | `Depth32Float` | reverse-Z |

- Sources: `prepass/mod.rs:59-60`; `crates/bevy_pbr/src/prepass/prepass.wesl:75-76,181`; `crates/bevy_core_pipeline/src/core_3d/mod.rs:5`.
- Fragment outputs: up to 4 MRTs plus optional `frag_depth` (`crates/bevy_pbr/src/prepass/io.wesl:140-154`).
- Background motion vectors: a fullscreen `GreaterEqual` pass where depth == 0 (`prepass/background_motion_vectors.rs:3-8,197`).
- Shadow passes reuse the prepass pipeline.

**Depth copy and WebGL2.**
- Without deferred, `DepthPrepass` copies main depth into a separate texture (`prepass/node.rs:245-253`).
- WebGL2 cannot copy depth, sample MSAA, or sample (only compare) depth. So `DEPTH_PREPASS_TEXTURE_SUPPORTED = false` (`core_3d/mod.rs:7-31`), and Bevy disables DoF and SSR there.

**sokol: Yes with workaround.**
- 4 MRTs fit `SG_MAX_COLOR_ATTACHMENTS = 4` exactly.
- Replace the copy with a fullscreen pass that writes `frag_depth` or `R32F`. With MSAA off this works on GLES3 too, which is better than Bevy.

**Deferred.**
- Surface:
  - `OpaqueRendererMethod {Forward (default), Deferred, Auto}` (`crates/bevy_material/src/opaque.rs:23-28`)
  - `DefaultOpaqueRendererMethod`
  - `PbrDeferredLightingDepthId` (default 1, `crates/bevy_pbr/src/deferred/mod.rs:34-41`)
  - The example forces `Msaa::Off`.
- **G-buffer: one `Rgba32Uint`** (`crates/bevy_core_pipeline/src/deferred/mod.rs:17`), packed in `crates/bevy_pbr/src/deferred/functions.wesl:21-85`:

  | Channel | Contents |
  |---|---|
  | `.r` | unorm4x8(base^(1/2.2), roughness) |
  | `.g` | RGB9E5 emissive; unlit stores base colour here, and lightmap light is premultiplied |
  | `.b` | unorm4x8(reflectance luma, metallic, AO luma, clearcoat 4b + clearcoat roughness 4b) |
  | `.a` | oct24 normal + 8 flag bits (unlit, fog, shadow receiver; `deferred/types.wesl:7-9,37-41`) |

  On WebGL2, `.b` becomes unorm3x4 + 20-bit depth (`functions.wesl:31-36`).
- **Lighting.**
  - The prepass writes an `R8Uint` lighting-pass id.
  - A copy pass converts it to `Depth16Unorm` with `frag_depth = id/255` (`copy_deferred_lighting_id.wesl`).
  - Each lighting pass is a fullscreen triangle at `z = id/255` with depth compare `Equal` (`crates/bevy_pbr/src/deferred/deferred_lighting.wesl:38-66`).
  - SSAO `ssao_multibounce` is applied here.
- **sokol: Yes with workaround.**
  - Needs `RGBA32UI` and `R8UI` render targets (present: `sokol_gfx.h:1731,1771`).
  - `Depth16` is not a sokol depth format (only `DEPTH`/`DEPTH_STENCIL`, `:1776-1777`).
  - **V-way:** write the id into **stencil** during the G-buffer pass and give each lighting pipeline a stencil-Equal test with `ref = id`. That drops the R8Uint target and the copy pass.
- **Parity.** Bit-exact packing (gamma 2.2 rather than the sRGB curve, oct24, RGB9E5). Clearcoat roughness is clamped to [0, 0.5].

**Dependencies.** The prepass is needed by SSAO, SSR, contact shadows, forward decals, TAA, motion blur, DoF, OIT (optional) and deferred.

**Examples.** `deferred_rendering`, `shader/shader_prepass`. Test: `tests/3d/no_prepass.rs`.

---

## 9. Environment maps, skybox, light probes, irradiance volumes, generated maps, lightmaps

**Surface** (`crates/bevy_light/src/probe.rs`).
- `Skybox { image, brightness: 0.0 (!), rotation }` (`:235-262`). It does not light the scene, and brightness is multiplied by exposure (`crates/bevy_core_pipeline/src/skybox/mod.rs:79`).
- `EnvironmentMapLight { diffuse_map, specular_map, intensity, rotation, affects_lightmapped_mesh_diffuse }` (`:107-138`). On a camera it is the view environment; on a `LightProbe` it is a reflection probe.
- `LightProbe { falloff }` is a unit cube and clusterable (`:72-91`).
- `IrradianceVolume { voxels: 3D image, intensity, .. }` (`:338-362`).
- `ParallaxCorrection {None, Auto (default), Custom}` (`:376-452`).
- `GeneratedEnvironmentMapLight { intensity: 0.0, .. }` (`:269-292`).
- `AtmosphereEnvironmentMapLight` (`:306-324`).
- Priority (`:40-52`):
  - diffuse: lightmap > irradiance volume > reflection probe > view env map
  - specular: lightmap > reflection probe > view env map
  - ambient is always added

**Technique.**
- Skybox: fullscreen at z = 0, `GreaterEqual`, no depth write, samples `ray_dir*(1,1,−1)` (`skybox.wesl:64-80`).
- Probes:
  - at most 8 per type per view (`crates/bevy_pbr/src/light_probe/mod.rs:52,125-129`), iterated from the fragment's cluster (`light_probe.wesl:64-148`)
  - blend weight is the min over axes of `saturate((1−2|p|)/(2·falloff))`; the view env map fills `1 − total` (`environment_map.wesl:100-213`)
  - PCCM: a ray-box intersection in probe space (`:41-90`)
  - specular mip = `perceptual_roughness·(levels−1)`, with a uniform replacing `textureNumLevels` because of WebGL2 (`:161,240-241`)
- Multiple probes need `TEXTURE_BINDING_ARRAY` + non-uniform indexing (`light_probe/mod.rs:775-796`). Otherwise only the **closest** probe is used.
- Irradiance volumes are HL2 ambient cubes in one 3D texture (Rx, 2Ry, 3Rz) read with 3 samples (`irradiance_volume.rs:1-69`; `irradiance_volume.wesl:69-71`). They are **disabled on all wasm** (`irradiance_volume.rs:157-161`).
- Generated maps (`light_probe/generate.rs:49-123`, compute only, needs ≥ 6 storage textures):
  1. copy
  2. SPD downsample (two dispatches)
  3. GGX radiance convolution per mip
  4. Lambertian irradiance to a 32×32 cube

  Entry points: `generate_radiance_map` and `generate_irradiance_map` (`environment_filter.wesl:57,146`).
- Lightmaps:
  - `Lightmap { image, uv_rect, bicubic_sampling }` (`crates/bevy_pbr/src/lightmap/mod.rs:86-108`), sampled from UV1 (`pbr_fragment.wesl:681-689`)
  - slabs of 4 with bindless, 1 without (`lightmap/mod.rs:74,338-397`)
  - bicubic is the 4-tap GPU Gems 2 method (`lightmap.wesl:16-50`)
  - lights can skip diffuse on lightmapped meshes

**sokol.**
- Skybox, single env map and lightmaps: **Yes**.
- Multiple probes: **Yes with workaround.**
  - **V-way:** all reflection probes in one 2D-array texture (6 layers per probe, or octahedral), and all irradiance volumes in **one 3D atlas** with a per-probe UVW scale and offset.
  - This gives full 8-probe blending on every backend, where Bevy falls back to the closest probe or disables the feature on wasm.
- Generated maps:
  - **Yes** on compute backends; split the SPD passes if storage-image slots are short.
  - On GLES3, a fragment path renders each face and mip as an attachment view.
  - Prefer offline prefiltering in the asset processor (KTX2).
- Lightmaps: one atlas per scene, so instances still batch.

**Rust → V.** `RenderViewIrradianceVolumeBindGroupEntries::{Single, Multiple}` and the `LightProbeComponent` generics exist only to cope with wgpu feature variance. One atlas path and two concrete loops replace them.

**Parity.**
- The priority table and weight formula.
- The roughness→mip mapping.
- Skybox brightness default 0.
- `GeneratedEnvironmentMapLight.intensity` default 0.
- The white-furnace env-map scene.

**Examples.** `skybox`, `reflection_probes`, `irradiance_volumes`, `pccm`, `light_probe_blending`, `rotate_environment_map`, `mirror` (second camera + extended material, no probes), `lightmaps`, `mixed_lighting`.

---

## 10. Screen-space effects: SSAO, SSR, contact shadows

**SSAO.**
- `ScreenSpaceAmbientOcclusion { quality_level: High, radius: 0.7285, constant_object_thickness: 0.25 }` requires `DepthPrepass + NormalPrepass` (`crates/bevy_pbr/src/ssao/mod.rs:113-145`).
- Quality levels as (slices, samples): Low (1,2), Medium (2,2), High (3,3), Ultra (9,3) (`:155-180`).
- The docs say "not supported on WebGL2" (`:105-111`).
- **Technique: VBAO** on XeGTAO 1.30 (`ssao.wesl:1-11`), three compute passes at 8×8:
  1. `preprocess_depth`: 5 mips in one dispatch with workgroup memory and 5 storage textures (`preprocess_depth.wesl:12-100`).
  2. `ssao`: a 32-sector bitmask using `insertBits`/`countOneBits`; Hilbert-LUT noise (R16Uint 64²) plus `288·(frame%64)` under TAA; writes R32Uint edges (`ssao.wesl:39-199`).
  3. `spatial_denoise`: 3×3 bilateral with `textureGather` (`spatial_denoise.wesl:30-38`).
- Output is R16Float, or R32Float if R16F storage is missing (`mod.rs:300-310`). Requires ≥ 5 storage textures per stage (`:61-69`).
- **sokol:** **Yes** on compute backends. Use the R32F path on WebGPU, and split the mip pass if storage slots are fewer than 5 *(unverified)*. GLES3: **Yes via a fragment port.** That means per-mip passes, VBAO writing AO+edges to 2 MRTs, and a denoise pass. Replace `textureGather` with 4 `texelFetch`; `bitCount`/`bitfieldInsert` exist in ES 3.0.
- **Parity.** Defaults; the temporal offset; `ssao_multibounce` combined via `min` with material AO (`deferred_lighting.wesl:62-66`).
- **Examples.** `ssao`.

**SSR.**
- Defaults (`crates/bevy_pbr/src/ssr/mod.rs:80-136`):

  | Field | Default |
  |---|---|
  | min roughness fade | 0.08..0.12 |
  | max roughness fade | 0.55..0.6 |
  | `linear_steps` | 10 |
  | `bisection_steps` | 5 |
  | `use_secant` | true |
  | `thickness` | 0.25 |
  | `linear_march_exponent` | 1 |

- Requires `DepthPrepass + DeferredPrepass` and is deferred-only. Disabled on WebGL2 (`:461-467`).
- Technique: one fullscreen fragment pass after deferred lighting, through the post-process ping-pong (`ssr.wesl:126`; `mod.rs:218,281-296`). Per pixel it:
  1. decodes the G-buffer
  2. samples a stochastic GGX direction from **STBN blue noise** (`bluenoise_texture` feature; hash fallback; `crates/bevy_pbr/src/lib.rs:270-298`)
  3. runs a hybrid linear + bisection/secant depth march (`ssr/raymarch.wesl:1-104`)
  4. falls back to the env map or atmosphere on a miss
- **sokol: Yes** on all backends once the depth copy exists. Raster only, plus a 2D-array texture.
- **Examples.** `ssr` (needs `bluenoise_texture`).

**Contact shadows.**
- `ContactShadows { linear_steps: 16, thickness: 0.1, length: 0.3 }` requires `DepthPrepass` (`crates/bevy_pbr/src/contact_shadows.rs:25-58`). Lights opt in with `contact_shadows_enabled`.
- Technique: an **inline** `ssr::raymarch` in the forward PBR fragment shader for each shadow-receiving light, jittered with STBN or IGN (`pbr_functions.wesl:20,288-322,458-488`).
- **sokol: Yes**, given a sampleable prepass depth image.
- **Examples.** `contact_shadows` (needs `bluenoise_texture`).

**V-way (all three).**
- Store the Hilbert LUT as constant data.
- Merge STBN, DFG and LTC into one array texture.
- A half-resolution SSAO on GLES3 is a documented divergence.

---

## 11. Fog, volumetrics, atmosphere

**Distance fog.**
- `DistanceFog { color: WHITE, falloff: Linear{0,100}, directional_light_color: NONE, directional_light_exponent: 8 }` (`crates/bevy_pbr/src/fog.rs:56-75,466-479`).
- `FogFalloff` variants: `Linear`, `Exponential`, `ExponentialSquared`, `Atmospheric{extinction, inscattering}`.
- Applied per fragment using **spherical distance** `length(view_to_world)` (`pbr_functions.wesl:866-880`) when the material has `fog_enabled`.
- **sokol: Yes, every backend.** Fold `GpuFog` (`render/fog.rs:18-46`) into the view uniform block.
- **This is a Phase 7 item.** The `fog` and `atmospheric_fog` examples run on wasm.

**Volumetric fog.**
- Components:
  - `VolumetricFog { ambient_color, ambient_intensity: 0.1, jitter: 0.0, step_count: 64 }` on the camera
  - `FogVolume { density_factor: 0.1, density_texture: Option<3D image>, absorption: 0.3, scattering: 0.3, scattering_asymmetry: 0.5, light_intensity: 1.0, .. }` (`crates/bevy_light/src/volumetric.rs:25-158`)
  - `VolumetricLight` on lights that contribute
- **Raster technique:**
  - One cube draw per volume, back faces culled. A fullscreen plane is used when the camera is inside (`volumetric_fog/render.rs:113,342-347,533`).
  - The fragment shader clips the ray to the scene depth and marches `step_count` steps.
  - At each step it samples directional cascades with comparison, plus clustered point and spot shadows, using a Henyey–Greenstein phase function and an optional 3D density (`volumetric_fog.wesl:74-404`).
  - Output is blended `One, OneMinusSrcAlpha` onto HDR (`render.rs:541-556`).
- **sokol: Yes.** Require MSAA off on GLES3, where MSAA depth is a renderbuffer *(unverified)*.
- **V-way:** opt-in half-resolution march plus bilateral upsample (a divergence).
- **Examples.** `volumetric_fog`, `fog_volumes`, `scrolling_fog`.

**Atmosphere.**
- **0.20.1 models it as a planet entity:** `Atmosphere { inner_radius 6 360 000, outer_radius 6 460 000, ground_albedo 0.3, medium: Handle<ScatteringMedium> }`. Its `GlobalTransform` is the planet centre (`crates/bevy_light/src/atmosphere.rs:25-81`).
- `ScatteringMedium` is an asset of `ScatteringTerm`s (falloff + phase), with an earthlike preset of Rayleigh, Mie and an ozone tent (`:135-222,285-400`).
- `AtmosphereSettings` goes on each camera and requires `Hdr` (`crates/bevy_pbr/src/atmosphere/mod.rs:296-360`).
- LUT defaults (`AtmosphereMode::LookupTexture`; the alternative is `Raymarched`):

  | LUT | Size | Samples / other |
  |---|---|---|
  | transmittance | 256×128 | 40 |
  | multiscattering | 32² | 64 dirs × 20 |
  | sky-view | 400×200 | 16 |
  | aerial-view | 32³ | 10 samples, 32 km |

- **Technique:**
  - Hillaire LUTs computed in Rgba16Float compute passes. Aerial-view is a **3D storage texture**, and multiscattering uses a workgroup reduction (`resources.rs:65-454`; `multiscattering_lut.wesl:34-63`).
  - The medium is baked into LUTs on the CPU (`crates/bevy_pbr/src/medium.rs:42-89`).
  - `render_sky` runs fullscreen after opaque, with **dual-source blending** when available, otherwise `SrcAlpha` with grey transmittance (`render_sky.wesl:32-62`; `resources.rs:316-345`).
  - Per-light transmittance in PBR comes from `@if(ATMOSPHERE)` (`pbr_lighting.wesl:927-940`).
  - The environment probe is computed by `environment.wesl`.
  - The plugin refuses to load without compute or Rgba16F storage (`atmosphere/mod.rs:132-149`), so **WebGL2 has no atmosphere**.
  - `_release-content/migration-guides/atmosphere_multicam.md` (**possibly post-0.20**) moves `AtmosphereBuffer` to a per-camera component.
- **sokol: Yes with workaround.** Store the aerial LUT as a 2D array or atlas if 3D storage images are unavailable *(unverified)*. Use the `SrcAlpha` path because sokol lacks dual-source blending *(unverified)*. On GLES3, fragment ports of every LUT are cheap.
- **V-way:** recompute transmittance and multiscattering only when the medium or radii change. Bevy may rerun them every frame *(unverified)*.
- **Examples.** `atmosphere`, `atmospheric_fog` (distance fog, not this plugin).

---

## 12. Clustered decals, forward decals, light textures

- **Clustered decals** (`crates/bevy_light/src/cluster/mod.rs:219-284`):
  - `ClusteredDecal` is a unit cube projecting along −Z, with optional base colour, normal, metallic-roughness and emissive images, plus a `tag`.
  - The shader walks the cluster's decals, blends them by alpha, and combines normals with Whiteout (`crates/bevy_pbr/src/decal/clustered.wesl:80-257`).
  - Bindings are a storage buffer + a `binding_array<texture_2d>` of 1024 entries (8 without partial binding) (`decal/clustered.rs:58,455-604`).
  - **Disabled on WebGL2 and WebGPU** because of the binding-array requirement.
- **Light textures (cookies)** reuse the decal records through each light's `decal_index` (`pbr_lighting.wesl:776-904`):
  - `PointLightTexture` (packed cubemap, `CubemapLayout::CrossVertical` default, `crates/bevy_camera/src/primitives.rs:407-416`)
  - `SpotLightTexture`
  - `DirectionalLightTexture { tiled }`

  Only the R channel is read.
- **Forward decals:** a quad + `ForwardDecalMaterialExt { depth_fade_factor: 8.0 }` at binding 200, with parallax-shifted UVs and depth fade (`decal/forward.rs:49-155`; `forward.wesl:22-52`). Needs the depth prepass.
- **sokol:**
  - Clustered decals and cookies: **Gap** for binding arrays. **V-way:** one fixed-size 2D-array texture holds every decal and cookie image, which works on every backend, including those where Bevy disables them.
  - Forward decals: **Yes**.
- **Examples.** `decal`, `clustered_decals` and `clustered_decal_maps` (need `pbr_clustered_decals`), `light_textures` (needs `pbr_light_textures`).

---

## 13. Order-independent transparency

- **Surface:**
  - `OrderIndependentTransparencySettings { sorted_fragment_max_count: 8, fragments_per_pixel_average: 4.0, alpha_threshold: 0.0 }` (`crates/bevy_core_pipeline/src/oit/mod.rs:44-66`).
  - **Panics if MSAA > 1** (`:136-142`).
  - Per-material `enable_oit()` and premultiplied input (`material_oit_changes.md`, already in 0.20.1).
- **Technique: per-pixel linked lists.**
  - Nodes hold an rgb9e5 colour, 24-bit depth + 8-bit alpha, and a next index.
  - Heads are stored in a **buffer**, one u32 per pixel, 1-based. They are not in a storage texture, because `TEXTURE_ATOMIC` is native-only (`mod.rs:145-163`).
  - Capacity = viewport × average fragments per pixel.
  - Insert in the transparent pass: `atomicAdd` on the counter, then `atomicExchange` on the head (`oit/draw.wesl:24-33`).
  - Resolve is a fullscreen fragment pass: insertion-sort up to 8 fragments, approximate tail blend, then reset the heads and counter itself (`resolve/oit_resolve.wesl:28-117`).
  - Requires `FRAGMENT_WRITABLE_STORAGE` and ≥ 3 storage buffers (`resolve/mod.rs:34,71-88`).
- **sokol: Gap.** Storage buffers in graphics stages must be read-only, so fragment atomics are impossible without a sokol patch. GLES3 has no storage buffers at all. Options:
  1. Patch sokol for read-write fragment storage on Metal, D3D11 UAV, GL 4.3, Vulkan and WebGPU.
  2. **Weighted-blended OIT** (McGuire–Bavoil): 2 MRTs (RGBA16F accumulation, R8/R16F revealage). It works on every backend, but looks different from Bevy and must be documented as a divergence.
- **Examples.** `order_independent_transparency`.

---

## 14. Post-processing (`bevy_post_process`)

**Order in `Core3d`:** `temporal_anti_alias` (EarlyPostProcess) → motion blur → bloom → DoF → effect stack (CA + lens distortion + vignette) → auto exposure → tonemapping → FXAA/SMAA → CAS → upscaling. Sources: `motion_blur/mod.rs:179`, `bloom/mod.rs:79`, `dof/mod.rs:236`, `effect_stack/mod.rs:170`, `auto_exposure/mod.rs:83`, `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/mod.rs:122-129`.

**Bloom** (`crates/bevy_post_process/src/bloom/`).
- `Bloom::NATURAL` (default): intensity 0.15, low_frequency_boost 0.7, curvature 0.95, high_pass_frequency 1.0, threshold 0, `EnergyConserving`, `max_mip_dimension` 512 (`settings.rs:127-145`).
- Other presets: `ANAMORPHIC` (scale 4×1, mip dimension 1024), `OLD_SCHOOL` (threshold 0.6, Additive), `SCREEN_BLUR`.
- **Technique:**
  - Texture: `Rg11b10Ufloat` (`mod.rs:41`), with mip count `log2(max_mip_dimension) − 1` (`:326`).
  - First downsample: 13-tap with Karis average and soft threshold. Later downsamples: 13-tap. Upsample: 3×3 tent (`bloom.wesl:23-191`).
  - Upsampling blends with **`BlendFactor::Constant` / `OneMinusConstant`** (energy-conserving) or `Constant` / `One` (additive), using `set_blend_constant` per mip (`upsampling_pipeline.rs:94-101`; `mod.rs:268-279`).
  - On WebGL2 there is one texture per mip, because sampling a single mip is not possible there (`mod.rs:276-312`).
- **sokol: Yes with workaround.** The blend colour is static pipeline state, so write the per-mip factor into the fragment's **alpha** and use `SRC_ALPHA/ONE_MINUS_SRC_ALPHA` (energy-conserving) or `SRC_ALPHA/ONE` (additive). Results are identical and one pipeline serves all mips. Per-mip views make the WebGL2 multi-texture workaround unnecessary *(unverified on sokol GL)*.
- **Examples.** `bloom_3d`.

**Depth of field.**
- `DepthOfField { mode: Gaussian (default) | Bokeh, focal_distance: 10, aperture_f_stops, sensor_height (from PhysicalCameraParameters), max_circle_of_confusion_diameter: 64, max_depth: ∞ }` (`dof/mod.rs:78-140,310-320`).
- Passes:
  - Gaussian: `gaussian_horizontal` then `gaussian_vertical`.
  - Bokeh: `bokeh_pass_a` with dual output (2 MRT), then `bokeh_pass_b` (`dof.wesl:115-232`).
- Disabled where the depth prepass texture is unsupported, i.e. WebGL2 (`mod.rs:669-671`).
- **sokol: Yes** on all backends with the depth copy.
- **Examples.** `depth_of_field`.

**Motion blur.**
- `MotionBlur { shutter_angle: 0.5, samples: 1 }` requires `MotionVectorPrepass` (`motion_blur/mod.rs:75-113`).
- One fragment pass samples along the motion vector with a depth/velocity foreground test (`motion_blur.wesl:27-103`).
- **sokol: Yes.** Needs a sampleable depth (and MSAA-sampled depth on desktop).
- **Examples.** `motion_blur`.

**Auto exposure.**
- `AutoExposure { range: −8..=8, filter: 0.10..=0.90, speed_brighten: 3, speed_darken: 1, exponential_transition_distance: 1.5, metering_mask, compensation_curve }` (`auto_exposure/settings.rs:31-103`). The compensation curve is a 1D `u8` LUT texture (`compensation_curve.rs:32,220`).
- **Compute:**
  1. `compute_histogram` (16×16): a 64-bin histogram in workgroup memory with `atomicAdd`, flushed to a storage buffer.
  2. `compute_average` (1 thread): writes `exposure` and **adds it to `view.color_grading.exposure` in a read-write storage `View`** (`auto_exposure.wesl:56-193`).
- **sokol: Yes** on compute backends, but the result cannot flow back through a CPU-written uniform without a stall. **V-way:** tonemapping reads the exposure from a 1-element read-only storage buffer or 1×1 R32F image, not from the view uniform. 1D textures become 256×1 2D textures. GLES3: **Gap via compute.** A fragment port (log-luminance mip chain + 1×1 adaptation pass) is the workaround, and it diverges from the histogram filter.
- **Examples.** `auto_exposure`.

**Effect stack** (`effect_stack/`).
- One combined fragment pass `post_process.wesl:9 fragment_main` with:
  - `ChromaticAberration { intensity: 0.02, max_samples: 8, color_lut: Option }`
  - `LensDistortion { intensity: 0.5, scale: 1.0, edge_curvature: 0.0, .. }`
  - `Vignette { intensity: 1.0, radius: 0.75, smoothness: 5.0, roundness: 1.0, edge_compensation: 1.0, .. }`

  Sources: `chromatic_aberration.rs:46-77`, `lens_distortion.rs:24-77`, `vignette.rs:31-85`.
- **sokol: Yes.** Merge it into the tonemapping uber pass (§2).
- **Examples.** `post_processing`.

**`msaa_writeback`.** Copies the resolved main texture back into an MSAA target when a later camera renders to the same target with MSAA (`crates/bevy_post_process/src/msaa_writeback.rs`). On sokol, this is a blit draw into the MSAA pass.

---

## 15. Anti-aliasing (`bevy_anti_alias`)

- **MSAA:** `Msaa::Sample4` default (`crates/bevy_render/src/view/mod.rs:248-253`). sokol has native MSAA with resolve attachments. Disallowed with deferred, OIT and TAA.
- **FXAA:**
  - `Fxaa { enabled: true, edge_threshold: High, edge_threshold_min: High }`. Sensitivity runs Low through Extreme as shader defs (`fxaa/mod.rs:28-56`).
  - One fragment pass after tonemapping (`:105`).
  - **sokol: Yes.** Merge it with the upscale blit.
- **SMAA:**
  - `SmaaPreset::High` default (`smaa/mod.rs:107-121`). Three passes: edge detection to `Rg8Unorm` + `Stencil8`, blend weights to `Rgba8Unorm` using the area/search LUTs (`SMAAAreaLUT.ktx2`, `SMAASearchLUT.ktx2`, `smaa_luts` feature, in `3d_api`), and neighbourhood blending (`:330-736`).
  - **sokol: Yes with workaround.** sokol has no standalone `Stencil8` format, so use `DEPTH_STENCIL` for the stencil mask. Convert the LUTs at build time.
- **TAA:**
  - `TemporalAntiAliasing { reset }` requires `TemporalJitter, MipBias, DepthPrepass, MotionVectorPrepass`. It warns if MSAA is on (`taa/mod.rs:101-153`).
  - Jitter is an 8-sample Halton(2,3) − 0.5 indexed by `FrameCount` (`:365-381`).
  - History is two ping-pong textures in the view target format (`:391-425`).
  - Shader: YCoCg 3×3 variance clipping, Karis tonemap-weighted blend (`taa.wesl:30-144`). Runs in `EarlyPostProcess`.
  - **sokol: Yes.** Raster only, but needs the motion-vector prepass and background motion vectors.
- **CAS:** `ContrastAdaptiveSharpening { enabled: true, sharpening_strength: 0.6, denoise: false }` (`contrast_adaptive_sharpening/mod.rs:39-61`). Runs after FXAA/SMAA. **sokol: Yes.**
- **DLSS / DLSS-RR:**
  - Needs an NVIDIA RTX GPU, the **Vulkan backend** on Windows/Linux, the `dlss_wgpu` crate with raw Vulkan instance/device extension injection, and `DlssProjectId` (`dlss/mod.rs:1-111`).
  - **sokol: Gap.** It would need sokol's experimental Vulkan backend plus a native escape hatch that exposes `VkDevice` and command buffers. Phase 14.
- **Examples.** `anti_aliasing` (MSAA, FXAA, SMAA, TAA, CAS; DLSS behind its feature).

---

## 16. Wireframe, debug views, gizmo rendering

- **Wireframe** (`crates/bevy_pbr/src/wireframe.rs`):
  - Public types: `WireframePlugin`, `Wireframe`, `NoWireframe`, `WireframeColor`, `WireframeLineWidth` (1.0), `WireframeTopology::{Triangles, Quads}`, `WireframeXray`, `WireframeConfig { global, default_color, default_line_width }` (`:203,853-930`).
  - Thin path: `PolygonMode::Line` + 16 B of immediates. Wide path (width > 1 or Quads): vertex pulling from mesh storage buffers plus edge-distance alpha (`render/wireframe.wesl`, `wireframe.rs:442,776-801`).
  - **The plugin refuses to load without `POLYGON_MODE_LINE | IMMEDIATES`** (`:130-138`), so Bevy has no wireframe on WebGL2 or WebGPU.
  - **sokol: Yes with workaround.** sokol has no polygon mode. Use barycentric edge-distance shading everywhere:
    - storage-buffer vertex pulling on compute backends
    - a de-indexed copy with a barycentric attribute on GLES3, built at asset time
  - This gives wider backend coverage than Bevy, and it is cheap enough for Phase 6/7 as a debug tool.
- **Debug views:**
  - The cascade overlay (`shadows.wesl:263-278`) and cluster visualisers (`clustered_forward.wesl:156-216`) are shader defines. **Yes.**
  - Light gizmos: `LightGizmoPlugin`, `ShowLightGizmo` (`crates/bevy_light/src/gizmos.rs:33-216`).
- **Gizmo rendering** (`crates/bevy_gizmos_render/src/`; front-end in `07-2d-ui-text.md` §4):
  - Lines are **instanced screen-space quads**: `draw(0..6, 0..segments)` (`lib.rs:432`). Strips bind the same buffer twice at offsets shifted by one element (`lib.rs:411-422`).
  - The algorithm is from wwwtyro (`lines.wesl:53`). Width is divided by `clip.w` under `PERSPECTIVE`, widths below 1 fade alpha, and depth bias uses `clip.z·(1−bias)` or an exp2 form (`:75-128`).
  - Fragment variants: `fragment_solid`, `fragment_dotted`, `fragment_dashed`. Joints: `vertex_bevel`, `vertex_miter`, `vertex_round` (`line_joints.wesl:34-152`).
  - Depth compare `Greater`, with depth write on (`pipeline_3d.rs:100-101`).
  - The transform gizmo is meshes drawn with an unlit `StandardMaterial` on an overlay camera and `RenderLayers` (`transform_gizmo_render.rs:1-4`).
  - **sokol: Yes.** `sg_bindings.vertex_buffer_offsets` covers the offset trick; instancing is native.
- **Examples.** `wireframe`, `gizmos/3d_gizmos`, `gizmos/light_gizmos`, `gizmos/transform_gizmo`, `gizmos/axes`, `3d/lines`.

---

## 17. Experimental: meshlets, Solari

**Meshlets** (`crates/bevy_pbr/src/meshlet/`).
- Required features: `TEXTURE_INT64_ATOMIC`, `TEXTURE_ATOMIC`, `SHADER_INT64`, `SUBGROUP`, `DEPTH_CLIP_CONTROL`, immediates. Vulkan/Metal only, MSAA off (`mod.rs:94-135`).
- Technique:
  - persistent cluster buffers with BVH culling (`cull_bvh.wesl`) and two-pass occlusion culling
  - a **software rasteriser** in compute doing `textureAtomicMax` into an **R64Uint** visibility buffer (`visibility_buffer_software_raster.wesl:170-176`)
  - a hardware raster path for large triangles
  - `dispatch_workgroups_indirect`/`draw_indirect` (`visibility_buffer_raster_node.rs:378-592`)
  - material resolve passes
- **sokol: Gap.** No 64-bit image atomics, no subgroups, no indirect. It also depends on GPU preprocessing. Phase 14.
- **Examples/tests:** `meshlet`, `tests/3d/test_meshlet.rs`.

**Solari** (`crates/bevy_solari/src/`, overview).
- `SolariPlugins::required_wgpu_features()` lists `EXPERIMENTAL_RAY_QUERY`, `BUFFER_BINDING_ARRAY`, `TEXTURE_BINDING_ARRAY`, non-uniform indexing of sampled textures and storage buffers, and `PARTIALLY_BOUND_BINDING_ARRAY` (`lib.rs`). The plugin is not loaded otherwise (`realtime/mod.rs:71-74`).
- `SolariLighting` requires `Hdr, DeferredPrepass, DepthPrepass, MotionVectorPrepass` and `Msaa::Off` (`realtime/mod.rs:108-217`). Settings cover ReSTIR toggles, DI sample counts, `max_bounces` and the world cache.
- Scene bindings are binding arrays of vertex and index buffers, textures and samplers, plus `tlas` and `previous_frame_tlas` acceleration structures, with `rayQueryInitialize` in shaders (`scene/bindings.wesl:4-109`). BLAS/TLAS are built in `scene/blas.rs` and `scene/binder/tlas_build.rs`.
- Compute passes:
  - `presample_light_tiles` (wg 1024)
  - ReSTIR `initial_and_temporal` and `spatial_and_shade` (8×8, `realtime/restir.wesl:18-45`)
  - the world-cache passes `sample_di`, `sample_gi`, `blend_new_samples` (`world_cache_update.wesl:17-58`)
  - an optional DLSS-RR resolve
- There is also a reference `pathtracer` plugin.
- **sokol: Gap** (ray queries, acceleration structures, binding arrays). This needs the native-API escape hatch, Vulkan first.
- **Examples.** `solari`, `solari_reflections`.

---

## 18. Feasibility summary

| Feature | Needs | Bevy on WebGL2 | sokol verdict | Phase (proposed) |
|---|---|---|---|---|
| StandardMaterial core, alpha modes incl. A2C | raster | yes | Yes | 7 |
| Clearcoat, anisotropy, specular, parallax | raster | yes | Yes | 7 (permutation-gated) or 11 |
| Transmission | raster + copy | yes | Yes (blit) | 11 |
| Point/spot/dir lights, CPU clusters | uniforms/storage | yes, 204 lights, 1 dir/1 cascade | Yes (data textures on GLES3) | 7 |
| GPU clustering | compute, indirect, fragment atomics, readback | no | **Gap** | 11 (compute-only redesign) |
| Shadows, PCF | depth, comparison, arrays | 1 cube, 1 layer | Yes (2D-array atlas) | 7 |
| PCSS | extra sampler | blocker search off | Yes | **11** (from 14) |
| Rect lights (LTC), sphere lights | raster + LUT | yes | Yes | 7 (sphere), 11 (rect) |
| Exposure, tonemapping, dither, grading | 3D LUT | yes | Yes | 7 |
| Distance fog, skybox, single env map | raster, cube | yes | Yes | 7 |
| Depth/normal prepass + depth copy | MRT, copy | no depth texture | Yes (blit) | 7 |
| Motion vectors, TAA, motion blur | MRT | TAA yes*, MB yes | Yes | 11 |
| Deferred | RGBA32UI MRT, Depth16 | yes | Yes (stencil id) | 11 |
| SSAO (VBAO) | compute, 5 storage images | no | Yes; GLES3 fragment port | 11 |
| SSR | raster, deferred | no | Yes | 11 |
| Contact shadows | inline raymarch | no (no depth texture) | Yes | 11 |
| Multi-probe, PCCM, irradiance volumes | binding arrays, 3D tex | closest probe / none | Yes (atlases) | 11 |
| Generated env maps | compute, 6 storage images | no | Yes; GLES3 fragment | 11 |
| Atmosphere | compute, 3D storage, dual-source | no | Yes (workarounds) | 11 |
| Volumetric fog | raster, 3D tex, cascades | no (docs say WebGPU only) | Yes | 11 |
| Clustered decals, light textures | binding arrays | no (nor WebGPU) | **Gap** → array-texture design | 11 |
| Forward decals | depth prepass | no | Yes | 11 |
| OIT (linked lists) | fragment RW storage + atomics | no | **Gap** → patch or WBOIT | **14** or WBOIT in 11 |
| Bloom, DoF, motion blur, effect stack | raster | bloom yes, DoF no | Yes | 7 (bloom), 11 (rest) |
| Auto exposure | compute, atomics | no | Yes; GLES3 divergent | 11 |
| FXAA, SMAA, CAS, TAA | raster | yes | Yes | 7 (FXAA), 11 |
| Wireframe | polygon mode | no | Yes (barycentric) | **6/7** |
| GPU preprocessing, occlusion culling, bindless | compute, indirect, binding arrays | no | **Gap** (indirect) | 11 behind Phase 0 spike |
| Meshlets, DLSS, Solari | int64 atomics, subgroups, Vulkan interop, ray queries | no | **Gap** | 14 |

\*TAA on WebGL2 is not explicitly blocked in code *(unverified)*.

---

## 19. Dependency order

```
render core: blit pass, MRT, comptime slot map, permutation table, CI screenshot harness
 └─ mesh pipeline (instanced per-object data, CPU batching, CPU frustum culling)
     └─ StandardMaterial + BRDF (polynomial F_AB) + alpha modes ─┬─ exposure + tonemapping (+ LUT) + dither
         ├─ lights + units ── CPU clusters (layout already includes probes & decals)
         │    ├─ shadow atlas ── PCF ── PCSS
         │    │    └─ volumetric fog (also needs clusters, 3D textures)
         │    ├─ sphere lights (free), rect lights (LTC LUT)
         │    ├─ light probes (atlases) ── PCCM ── irradiance volumes
         │    └─ clustered decals + cookies (array texture)
         ├─ skybox, single env map, distance fog
         ├─ prepass (depth+copy, normal) ─┬─ SSAO ── (TAA improves)
         │    ├─ motion vectors + background MV ── TAA, motion blur, (Temporal PCF)
         │    ├─ contact shadows (shares ssr::raymarch) · forward decals · DoF
         │    └─ deferred ── SSR
         ├─ generated env maps ── atmosphere ── AtmosphereEnvironmentMapLight
         ├─ transmission (blit) · lightmaps (UV1) · wireframe (barycentric)
         └─ bloom → effect stack/tonemap uber pass → FXAA/SMAA → CAS
GPU-driven (indirect spike) ── occlusion culling (Hi-Z) ── GPU clustering ── meshlets (int64 atomics)
native escape hatch (Vulkan) ── DLSS/DLSS-RR, Solari
```

### Proposed corrections to roadmap Phases 7 and 11

**Phase 7 (M4): add these.**
- `Exposure` (EV100 9.7) and the full tonemapping set with the 48³ TonyMcMapface LUT as the default.
- `DebandDither` default-on for `Camera3d`.
- `TONEMAP_IN_SHADER` for LDR cameras.
- `Msaa::Sample4` default.
- `DistanceFog`.
- Alpha-to-coverage (raster-only, so it moves from 11).
- Spherical area lights (free with the BRDF).
- Lightmaps (raster-only, and they share UV1 with glTF).
- `ShadowFilteringMethod` Hardware2x2/Gaussian.
- `NotShadowCaster`/`NotShadowReceiver`.
- Light gizmos.
- Barycentric wireframe as a debug tool.
- The **testbed_3d harness** with the two white-furnace scenes.
- An explicit statement that **the CPU batching and CPU clustering paths are the baseline on every backend**.
- Decisions on the depth-copy mechanism, the shadow-atlas layout and the clusterable-object layout.

**Phase 5 additions that Phase 7 relies on:**
- the fullscreen blit pass (colour and depth)
- the comptime slot map and std140 generator
- permutation enumeration for `MeshPipelineKey`

**Phase 11: changes.**
- Pull PCSS in from Phase 14.
- Move OIT linked lists out to Phase 14, unless sokol is patched for fragment read-write storage. If WBOIT ships in 11, document it as a divergence.
- Add "compute-only GPU clustering" and "GLES3 fragment ports" (SSAO, atmosphere LUTs, generated env maps, auto exposure) as explicit items, or mark those features desktop/WebGPU-only on GLES3, as Bevy does.
- Add the array-texture designs for decals, cookies and probes.
- Rect lights (LTC) can stay here.

**Phase 14:** OIT (linked lists), meshlets, DLSS/DLSS-RR, Solari, mesh shaders.

**New decisions to add to `roadmap.md`:**
- **D14:** sokol patch list, ranked: indirect draw/dispatch, fragment read-write storage, texture copy, cube arrays, dual-source blend, depth clamp.
- **D15:** GLES3 tier policy: port to fragment shaders, or disable as Bevy does.
- **D16:** bindless substitute: atlas and array-texture bucketing.
- **D17:** OIT algorithm.
- **D18:** GL reverse-Z and clip-space handling.

---

## 20. Spec and roadmap divergences

**Spec.**
1. "Directional, point, spot lights: storage buffers, compute" is wrong. Bevy's baseline is CPU clustering with a uniform fallback (§6). Storage and compute are only the fast path, and GPU clustering also needs indirect draws, fragment atomics and readback.
2. "SSAO: GTAO-style" should read **VBAO** (§10).
3. "Volumetrics and sky: compute, 3D textures" needs splitting. Volumetric fog is raster plus 3D textures. Only the atmosphere uses compute, and it needs 3D storage textures and optionally dual-source blending. The atmosphere is a **planet entity + `ScatteringMedium` asset + per-camera `AtmosphereSettings`**, not a camera feature.
4. "Contact shadows: compute or fullscreen pass" should read **inline in the forward PBR fragment shader**, requiring a depth prepass.
5. "Clustered decals, light textures: storage buffers" should read **binding arrays**. Bevy disables these on WebGL2 and WebGPU.
6. "OIT: storage buffers, atomics" should read **fragment-writable** storage. Also, OIT panics with MSAA.
7. "Light probes: cubemaps, compute". Compute is only for generated maps. More than one probe per fragment needs binding arrays, otherwise only the closest probe is used.
8. "Deferred and prepass: MRT". It also needs integer colour targets (`RGBA32UI`, `R8UI`) and `Depth16Unorm`, or a stencil redesign.
9. "Debug views: raster". Bevy's wireframe needs `POLYGON_MODE_LINE`, which sokol lacks, so it needs the barycentric workaround.
10. "Rectangular area lights: raster". This needs the `area_light_luts` LUT, has no shadows, and is capped at 8 lights without storage buffers.
11. "Shading must pass the white furnace test that Bevy passes since 0.19". The result depends on `dfg_lut`, which is **off by default**. The baseline is `examples/testbed/3d.rs`, not a unit test.
12. The spec lists PCSS as experimental in the gap register. It needs only shader code and one sampler, so it is **not** a sokol gap.
13. The spec's tonemapping row omits the defaults that matter for parity: TonyMcMapface + LUT, dither on for `Camera3d`, `None` vs `Linear` semantics (0.20), and the `Camera2d` default of `Linear`.
14. The foundation table should say what the **V-bundled sokol** lacks: compute, views, and image/sampler slots (12/8). D3 must choose upstream for anything in Phase 11.

**Roadmap.**
1. Phase 7 example `3d/load_gltf` is actually `gltf/load_gltf`.
2. Phase 11 lists `3d/decal` correctly, but `clustered_decals`, `clustered_decal_maps` and `light_textures` need feature flags and binding arrays (§12).
3. `3d/ssr` and `3d/contact_shadows` require `bluenoise_texture`. `3d/rect_light` requires `area_light_luts`. `3d/pcss` requires `experimental_pbr_pcss`.
4. Phase 7 should not claim `3d/anti_aliasing` as a subset without stating which modes. The example toggles MSAA, FXAA, SMAA, TAA and CAS.

---

## 21. Examples by proposed phase

From `Cargo.toml` `[[example]]`, all in `examples/3d/` unless prefixed.

| Phase | Examples |
|---|---|
| **7** | `3d_scene`, `3d_shapes`, `pbr`, `lighting`, `spotlight`, `spherical_area_lights`, `shadow_biases`, `shadow_caster_receiver`, `texture`, `vertex_colors`, `blend_modes`, `transparency_3d`, `tonemapping`, `bloom_3d`, `skybox`, `fog`, `atmospheric_fog`, `anti_aliasing` (MSAA/FXAA), `lightmaps`, `wireframe`, `orthographic`, `parenting`, `split_screen`, `render_to_texture`, `two_passes`, `generate_custom_mesh`, `animated_material`, `gltf/load_gltf`, `gizmos/3d_gizmos`, `gizmos/light_gizmos`, `testbed_3d` |
| **11** | `parallax_mapping`, `clearcoat`, `anisotropy`, `specular_tint`, `transmission`, `rect_light`, `pcss`, `contact_shadows`, `deferred_rendering`, `ssao`, `ssr`, `reflection_probes`, `irradiance_volumes`, `pccm`, `light_probe_blending`, `rotate_environment_map`, `mirror`, `mixed_lighting`, `volumetric_fog`, `fog_volumes`, `scrolling_fog`, `atmosphere`, `decal`, `clustered_decals`, `clustered_decal_maps`, `light_textures`, `depth_of_field`, `motion_blur`, `auto_exposure`, `color_grading`, `post_processing`, `anti_aliasing` (SMAA/TAA/CAS), `occlusion_culling`, `visibility_range`, `shader/shader_prepass`, `shader/extended_material`, `shader/automatic_instancing`, `shader/shader_material_bindless`, `shader/extended_material_bindless` |
| **14** | `order_independent_transparency` (unless WBOIT), `meshlet`, `solari`, `solari_reflections`, `anti_aliasing` (DLSS) |

**Baselines worth porting first:**
- the testbed_3d scenes `Light`, `Bloom`, `Gltf`, `WhiteFurnaceSolidColorLight`, `WhiteFurnaceEnvironmentMapLight` (`examples/testbed/3d.rs:26-87`)
- `crates/bevy_light/src/cluster/test.rs`
- `tests/3d/no_prepass.rs`
- a new cascade texel-snapping golden test
