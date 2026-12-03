# Phase 7 — 3D PBR core and glTF · M4

> **Status:** draft · 2026-11-13 · Mohammed. **Done** on macOS (2026-12-03); close-out in [tasks/archive/01-12-26-phase-06-07-close-out-todo.md](../../tasks/archive/01-12-26-phase-06-07-close-out-todo.md). Linux GL and D3D11 runs are owed with the non-macOS todo. Builds on Phase 5; §4 re-checked when Phase 5 ends.
> **Roadmap:** [Phase 7](../../roadmap.md#phase-7--3d-pbr-core-and-gltf--m4) · **Milestone:** M4 3D scene · **Decisions exercised:** D5, D14 (cube-map arrays, depth clamp), D16 (binding arrays), D18 (reverse-Z on GL)
> **Bevy reference:** `docs/bevy/06-pbr-lighting-effects.md`, `05-render-core.md`, `08-math-media-platform.md` §7 (glTF)
> **Upstream sources:** `.ref/bevy/crates/bevy_pbr`, `bevy_light`, `bevy_gltf`, `bevy_post_process` (bloom), `bevy_anti_alias` (MSAA, FXAA), `bevy_camera_controller`, `examples/3d`, `examples/testbed/3d.rs`

## 1. Goal

Lit 3D scenes that look like Bevy's: `StandardMaterial`, directional / point / spot lights with shadows, environment maps and skyboxes, Bevy's default tonemapping and exposure, bloom, MSAA and FXAA, glTF models and scenes, and camera controllers. The exit test is Bevy's `testbed/3d` with its white-furnace scenes.

## 2. Scope

| Module | What |
|---|---|
| `pbr` | `StandardMaterial` (base colour, metallic-roughness, emissive, normal maps, occlusion, all alpha modes incl. alpha-to-coverage, lightmaps on UV1, depth bias, unlit, double-sided); anisotropy, clearcoat, specular and parallax behind permutation bits; Bevy's polynomial `F_AB` BRDF (DFG LUT off, as Bevy's default); `MeshMaterial3d[StandardMaterial]`; the full mesh view bind group packed into sokol's slots (§3) |
| `light` | `DirectionalLight`, `PointLight`, `SpotLight`, spherical area lights, physical units, `AmbientLight` / `GlobalAmbientLight`; clustered forward shading with **CPU cluster assignment** and a uniform light list (Bevy's GLES3/WebGL2 path) on every backend; shadows: cascades, point-light cubes as 6 layers of a 2D array (D14), spot maps; depth clamp emulated by writing depth in the shader (D14); PCF, `ShadowFilteringMethod` Hardware2x2 / Gaussian; `NotShadowCaster`, `NotShadowReceiver`; light gizmos |
| environment | One `EnvironmentMapLight`, `Skybox`, `DistanceFog`; depth prepass with depth copy, normal prepass |
| defaults | `Exposure` (EV100 9.7), `Tonemapping::TonyMcMapface` (LUT from Phase 5) and the other operators, `DebandDither` on for `Camera3d`, tonemapping in the PBR shader for LDR cameras, `Msaa::Sample4` default |
| `post_process`, `anti_alias` | Bloom (mip chain through upstream sokol views), MSAA, FXAA |
| `mesh` | MikkTSpace tangents, ported to pure V |
| `gltf` | Pure-V glTF 2.0 loader (§3): JSON through `x.json2`, GLB, buffers (embedded / data URI / external), accessors, meshes and primitives, materials as `GltfMaterial` converted to `StandardMaterial` by `pbr` through Bevy's extension-handler API, textures and samplers, cameras, `KHR_lights_punctual`, scenes as `WorldAsset`s with labels (`#Scene0`, `#Mesh0/Primitive0`, …), `GltfExtras`; skins and animations read but wired in Phase 10 |
| `camera_controller` | `FreeCamera`, `PanCamera`, `PanOrbitCamera` (f64, as Bevy) |

**Out of scope:** SSAO, SSR, volumetric fog, atmosphere, decals, OIT, transmission, TAA/SMAA, DoF, motion blur, GPU clustering and culling (Phase 11); Solari, meshlets (Phase 14).

## 3. Design

- **View bind group packing (Phase 5 risk).** Bevy's group 0 has about 48 bindings; sokol gives 32 view slots. Packing: lights, clusters and fog in uniform blocks (the uniform light list is already Bevy's fallback), shadow maps as two 2D-array textures (directional cascades; point and spot maps as layers), environment map diffuse + specular as one 2D array (6 layers per cube, D14/D16), tonemapping LUT and blue noise kept, prepass textures as views only when the pipeline key asks. The slot table lives in `render/README.md` and is checked at shader build time.
- **CPU clustering**: Bevy's cluster grid (16×9×24 default) computed per view on the CPU with `par_iter` over lights; results uploaded as uniform arrays with Bevy's GLES limits (`MAX_UNIFORM_BUFFER_POINT_LIGHTS`).
- **glTF in pure V** (standing rule; the roadmap named cgltf): a typed reader over `x.json2`, binary chunks for GLB, base64 data URIs, accessor reads into `Mesh` attributes (normalised ints, sparse accessors), `KHR_texture_transform`, `KHR_materials_emissive_strength`, `KHR_materials_*` that Bevy supports. Images go through Phase 4's `ImageLoader` (PNG/JPEG); KTX2 later.
- **Shader ports**: `pbr*.wesl`, `pbr_lighting`, `pbr_ambient`, `shadows`, `shadow_sampling`, `clustered_forward`, `mesh_view_bindings` (packed), `environment_map`, `skybox`, `fog`, `prepass*`, `bloom`, `fxaa`.

## 4. Dependencies

Phase 5 (render core, materials, camera, mesh, screenshots), Phase 4 (image, asset, world_serialization `WorldAsset`), Phase 3 (transform, hierarchy). No new C libraries.

## 5. Tasks

- [x] **T1 — view bind group packing** and the PBR shader ports (unlit first, then lit).
- [x] **T2 — StandardMaterial** and its pipeline key bits; `3d/3d_shapes`, `3d/3d_scene`.
- [x] **T3 — lights and CPU clustering**; `3d/lighting`.
- [x] **T4 — shadows** (cascades, cube layers, spot maps, PCF, depth clamp emulation); `3d/shadow_biases`.
- [x] **T5 — environment map, skybox, fog, prepasses**; `3d/skybox`.
- [x] **T6 — tonemapping defaults, bloom, MSAA, FXAA**; `3d/tonemapping`, `3d/bloom_3d`, `3d/anti_aliasing` (MSAA/FXAA modes).
- [x] **T7 — MikkTSpace in pure V.**
- [ ] **T8 — glTF loader** (JSON, GLB, accessors, meshes, materials, textures, cameras, lights, scenes); `gltf/load_gltf`, `scene/world_serialization`.
- [ ] **T9 — camera controllers**; `camera/free_camera_controller`, `camera/pan_orbit_camera_cad`.
- [ ] **T10 — testbed/3d and white furnace**, examples moved from Phase 5 (`window/screenshot`, `3d/render_to_texture`, `3d/split_screen`), report.

## 6. Acceptance

| Gate | Passes when |
|---|---|
| G1 — features | §2 implemented with core tests |
| G2 — testbed (exit) | The acceptance examples match Volery's reviewed references (Metal; GL and D3D11 within tolerance) and the two white-furnace scenes of `testbed/3d` pass their exact radiance check. Changed 2026-12-01: Bevy's remaining `testbed/3d` scenes and matching Bevy's own screenshots moved to Phase 11. |
| G3 — glTF | glTF sample models (Khronos sample set subset) load and render within tolerance |
| G4 — checks | `tools/check.vsh` green |

Examples: `testbed/3d`, `3d/3d_scene`, `3d/3d_shapes`, `3d/pbr`, `3d/lighting`, `3d/shadow_biases`, `3d/render_to_texture`, `3d/split_screen`, `gltf/load_gltf`, `scene/world_serialization`, `3d/tonemapping`, `3d/bloom_3d`, `3d/skybox`, `3d/anti_aliasing` (MSAA, FXAA), `camera/free_camera_controller`, `camera/pan_orbit_camera_cad`, `3d/wireframe`, `window/screenshot`.

## 7. Rust-shaped designs replaced

| Bevy | V |
|---|---|
| `#[derive(AsBindGroup)]` on `StandardMaterial` | Attribute schemas + generated packer |
| `gltf` crate (serde) | Typed pure-V reader over `x.json2` |
| `ExtendedMaterial<B, E>` generic | Two registrations combined by a generic plugin edge (moved to Phase 11, 2026-12-01) |
| Binding arrays for lights / textures | Uniform arrays and 2D-array textures (D16) |

## 8. Open questions and risks

1. ~~glTF loader~~ **Decided 2026-11-13:** pure V.
2. ~~White-furnace check~~ **Decided 2026-11-13:** the scenes are checked numerically (mean luminance against the furnace colour).
3. Risk (high): view-group packing may force shader changes Bevy doesn't have; budgeted in T1.
4. Risk: CPU clustering cost with many lights; benchmark deferred to CI.
