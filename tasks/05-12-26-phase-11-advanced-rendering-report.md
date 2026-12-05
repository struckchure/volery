# Phase 11 — Advanced rendering: report

Spec: [docs/phases/phase-11-advanced-rendering.md](../docs/phases/phase-11-advanced-rendering.md).
Plan and todo (archived): [plan](archive/03-12-26-phase-11-advanced-rendering-plan.md),
[todo](archive/03-12-26-phase-11-advanced-rendering-todo.md). Done 2026-12-05 on macOS
(Metal, with macOS GL 4.1 under Bevy's WebGL2 rule). The reviewed Metal references for
the new examples and the `testbed/3d` scenes are owed (see Gates).

## What landed

Every todo entry lists its commits, divergences and evidence; this is the summary.

- **Foundations (T11a–T11i)**: the standard shader split into Bevy's callable
  functions (pixel-identical to Phase 7), backend tiers and the GL 4.1 image budget,
  `ExtendedMaterial[B, E]` in 3D and `ExtendedMaterial2d[B, E]`, prepass and shadows
  for any material, skinning and morphs in the prepass, shadows and motion vectors,
  and on GL 4.1 through data textures (Bevy's no-storage path).
- **Deferred (T11j)**: `Rgba32Uint` G-buffer with Bevy's packing, `DeferredPrepass`,
  the deferred lighting pass with the view's SSAO, contact shadows, rect lights, PCSS
  and light textures, `OpaqueRendererMethod` and `DefaultOpaqueRendererMethod`.
- **Screen space (T11k–T11m)**: blue noise and contact shadows, SSAO (Bevy's
  visibility-bitmask AO in compute), SSR on the deferred G-buffer.
- **Lights (T11n–T11p)**: rect lights with Bevy's LTC tables, PCSS, light textures in
  one array.
- **Materials and light probes (T11q–T11u)**: screen-space specular and diffuse
  transmission; anisotropy, clearcoat, specular tint and parallax examples;
  reflection probes with parallax correction; irradiance volumes in a 3D atlas with
  probe blending and mixed lighting; generated environment maps filtered on the GPU.
- **Decals (T11v)**: forward decals, clustered decals in a view-12 array, decal maps.
- **Fog and atmosphere (T11w–T11y)**: volumetric fog with fog volumes, density
  textures and volumetric lights; the atmosphere with compute LUTs and a scattering
  medium; `AtmosphereEnvironmentMapLight`.
- **OIT (T11z)**: per-pixel linked lists with fragment atomics, resolve in a fresh
  pass after the transparent phase.
- **Post-processing (T11aa–T11ad)**: Bevy 0.20's Core3d stage order, the effect stack
  (chromatic aberration, vignette, lens distortion), depth of field (Gaussian and
  bokeh), motion blur, auto exposure.
- **Anti-aliasing (T11ae–T11ag)**: SMAA with Bevy's presets and LUTs, TAA with
  Bevy's jitter and history, CAS.
- **GPU-driven within D14 (T11ah, T11ai)**: visibility ranges with the dithered
  cross-fade, GPU mesh preprocessing (`PreprocessingOnly`) on compute backends.
- **Debug views (T11aj)**: render debug overlay (normals, depth, motion vectors,
  G-buffer), cascade and cluster views.
- **testbed/3d (T11ak)**: Bevy's scene switcher with the Light, Bloom, Gltf,
  Animation, Gizmos, GltfCoordinateConversion and RenderLayers scenes plus the white
  furnaces; Bevy's glTF coordinate conversion; gizmo stroke text, `grid_3d` and `cube`.
- **Examples**: all 36 of spec §6's examples and `testbed/3d`, each with its own
  self-check. The FPS demo (`demos/fps`) now uses TAA, CAS, the atmosphere, bloom,
  decals and depth of field behind `FPS_QUALITY`.

## Gates

| Gate | Result |
|---|---|
| K1 — features | Spec §2 implemented. Each slice's focused tests pass on macOS; the GLSL 4.3 and HLSL 5 variants compile in those tests. |
| K2 — screenshots | Every example passes its own self-check on Metal, and on GL 4.1 where §3.2 keeps the feature on (GL and Metal agree within a few hundred pixels, mostly 0). **Owed:** the 38 recipes in `examples/ci/pending/` have no reviewed Metal references yet (user, 2026-12-05: close now, review owed). |
| K3 — testbed | All eight `testbed/3d` scenes pass their checks on Metal and GL 4.1 (at most 15 pixels differ). **Owed:** the per-scene reviewed references (`examples/ci/pending/3d.ron`). |
| K4 — no regressions | `3d_scene`, `3d_shapes`, `lighting`, the white furnaces and `gizmos/3d_gizmos` matched their references after the forward-shader slices. |
| K5 — checks | Replaced 2026-12-05 (user): commits land on focused tests and the affected examples, not a full `tools/check.vsh`. No full check was run on the final tree. |

## Owed

| Item | Where |
|---|---|
| Review the 38 pending recipes, move them to `examples/ci/`, write the Metal references with `tools/screenshots.vsh --update` | [Non-macOS todo](30-11-26-non-macos-verification-todo.md), "Still owed on macOS" |
| GL 4.3 (Linux) and D3D11 (Windows) runs of every Phase 11 feature; their code is written and the shader variants compile | [Non-macOS todo](30-11-26-non-macos-verification-todo.md) |
| `ui/button` panics on main (`ui_widgets.MenuOnLoseFocus` without `InputFocus`), seen by the testbed thread; not Phase 11 code | Not yet tracked; next UI touch |
| sokol pool sizes: the device uses the defaults (`pkg/render/render.v`, 32 shaders, 64 pipelines, 256 views). The FPS demo ran out of views with `AtmosphereEnvironmentMapLight` and of shaders with volumetric fog on top of its other effects | Not yet tracked |

## Not done, and where it went

| Item | Why | Now in |
|---|---|---|
| GPU occlusion culling, GPU light clustering, indirect draws | sokol has no indirect draws (D14) | Documented divergence; CPU culling and clustering stay |
| `meshlet`, `solari`, `*_bindless` examples | Need features sokol lacks (D14, D16) | Phase 14 |
| Atmosphere effect on volumetric fog, the Mars medium preset (phase texture), the atmosphere environment light on light probes | Left out of T11x–T11y | Later |
| Transmission texture maps | No free image unit; off by default in Bevy | Later |
| Bevy's sample assets (FlightHelmet, Fox, KTX2 maps) | Not in the repo; examples use generated CC0 stand-ins | User decision if wanted |

## Differences from Bevy kept on purpose

Recorded in the todo entries and spec §3.7–§3.8; the main ones:

- Deferred: a separate G-buffer pass with its own depth; pass ids by discard plus
  `gl_FragDepth`.
- Probes and decals are tested per fragment (at most 8 probes per view), not
  clustered: Bevy's path for platforms without storage buffers. Probes stay on GL 4.1
  because they cost no extra image unit.
- PCSS reads the shadow array unfilterable with in-shader comparisons (sokol pairs no
  depth texture with a plain sampler).
- Atmosphere: the aerial-view LUT is a 2D atlas of slices; planet data and sun disks
  ride in the light table.
- OIT forces early depth tests and resolves in a fresh pass
  (`render.restart_view_main_pass`).
- Visibility ranges travel in the mesh uniform's padding words, not Bevy's table.
- Point-light PCSS uses Bevy's 2D spot path per cube face (faces are array layers).
