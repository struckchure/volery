# Canonical 2D rendering

## Current source integration (not yet compiler-validated)

The follow-up integration extends the earlier color-only slice:

- `ColorMaterial` samples an optional texture, applies its affine UV transform,
  modulates vertex colors, and implements opaque, mask and straight-alpha blend.
  Alpha is resolved after all tint/texture inputs multiply.
- `Material2dPlugin[M]` registers `CustomMeshMaterial2d[M]` with the canonical
  `pbr.MaterialPlugin`. `@[volery.sprite_render.Material2d(fragment: ..., alpha:
  .blend)]` chooses the shader/phase; field schemas come from `volery.pkg.material`
  (`Uniform`, `Texture`, `Sampler`, `Key`). The optional
  `specialize(mut pbr.MaterialSpecialization)` method selects generated variants
  through shader definitions and vertex attributes. `shader_module` can select
  an engine module directly. Pinned V requires both `fragment` and `alpha` in
  every annotation: supply `fragment: ''` explicitly when selecting the default
  mesh shader or using the plugin's `shader_module` override; attribute-schema
  fields cannot declare defaults. This deliberately reuses Phase 5's schema and slots
  rather than reviving the old renderer's independently numbered schema.
- `SpriteRenderPlugin` resolves image/atlas assets, maintains immutable
  sampling-material cache entries and a shared unit quad, and synchronizes owned
  child draws. Anchor/fit geometry becomes a local child transform, never a
  modification to the author's transform. Cache ids are weak `AssetId` values,
  not automatically counted resource handles; D11 component/asset dependencies
  own live meshes, materials and images. Explicit removal recreates live entries.
- Nine-slicing and tiling stay in the fragment shader. Asymmetric flips reflect
  both sets of slice knots. `map_sprite_uv` is a CPU reference for the same rule.
- Sparse `TilemapChunk.new/set/remove/tile/bounds/geometry_revision` preserves
  the frozen source's Y-up grid, pixel rectangles, tint and flips. A `Tile`
  also has Bevy's `TileOrientation` (the eight rotations and mirrors, with
  `from_bools`, `inverse`, `and_then`, `apply_to_ivec2`): `geometry` maps the
  cell's UVs as Bevy's chunk shader does, and `sprite_instances` turns the
  tile's sprite about the cell's centre.
- `InstanceSprites` accepts validated retained `QuadInstance` atlas quads.
  Snapshots are detached and mutations are atomic. Arbitrary finite affine
  transforms are applied before culling/extraction without TRS decomposition.
  `SpriteInstances` is a higher-level list of complete `Sprite`/TRS inputs.
  Both adapt to retained children and canonical automatic instancing. Equal-depth
  quads keep stable child entity order; distinct depth/material/mesh tuples can
  split draws. This is **not** the old indivisible one-draw batch contract.
- `Wireframe2dPlugin` draws barycentric edges through canonical materials and
  suppresses source fills through the domain-aware extraction filter, without
  altering arbitrary typed material components. Global selection, per-entity
  color and `NoWireframe2d` opt-out follow the frozen rules. Removing the marker
  restores the source draw naturally.

All adapters use canonical render assets, material preparation, mesh instance
uniforms and `Opaque2d` / `AlphaMask2d` / `Transparent2d` phases. No adapter
imports Sokol, owns a device/pass, or replaces Phase 5 custom materials.

New source tests cover packing, schema keys/defs, cache sharing/removal, sparse
tile mutations, asymmetric flipped slices and instance validation. The bounded
`examples/2d/sprites.v` writes `build/phase6-sprites.png`; that capture is an
inspection artifact, not an approved screenshot baseline.

**Validation boundary:** only formatting and source/diff inspection have run for
this follow-up. Compiler, shader-generation, unit tests, native examples and
`v run tools/check.vsh` are intentionally deferred until the owner grants the
compiler/native slot. The results below describe the earlier color-only state,
not this integration.

## Earlier color-only slice and its historical evidence

Install `ColorMaterialPlugin` after the canonical render, camera, mesh and image
plugins. Spawn `mesh.Mesh2d{mesh_handle}` with
`sprite_render.MeshMaterial2d{color_material_handle}` and a `Camera2d`.
This first slice renders **linear tint only**, with opaque or straight-alpha
blend. Opaque forces alpha to one. Textures and alpha mask are retained in the
data API but return explicit preparation errors until their follow-up slices.
Vertex-color modulation, UV sampling, sprite instances and the generic
`Material2d` facade are not implemented here.

There is no 2D renderer backend: the adapter registers one typed preparation
callback and one concrete component reader with `pbr.MaterialPlugin`.
Both camera domains share the mesh GPU assets, layouts, material slots,
pipeline cache, instance buffer and tracked draw commands. 2D selects its own
`Opaque2d`, `AlphaMask2d` and `Transparent2d` phases, Mesh2d visibility class and
CPU instance map; an entity may carry independent Mesh2d and Mesh3d handles.
2D meshes are two-sided and otherwise reuse the canonical reverse-Z depth,
target-format, MSAA and tone keys. Transparent 2D painter order is ascending
world Z with full entity bits as the stable equal-depth tie; 3D queue and
batch predicates and rangefinder sorting remain unchanged.

Repeated registration of the same material type attaches missing domain
readers without adding another material asset store or preparation system.
Both domains must use the exact same resolved shader, typed preparation
callback and optional non-generic per-view binding callback. Incompatible
duplicate registration fails clearly rather than replacing the first domain's
ABI. ColorMaterial leaves the optional per-view binding callback unset.
Registration is scoped to the current canonical `RenderContext`: a sequential
fresh App gets fresh component ids, domain attachments, asset stores and
preparation systems. This follows render's existing one-current-context
limitation; it does not add concurrent independent render apps.

## Acceptance sources

- `examples/2d/color_material.v` is a bounded real-window colored-quad probe.
  It mutates one asset from opaque to blend, captures both phases, and checks
  interior/background pixels against CPU linear-color/alpha references.
  `VOLERY_PROBE_MSAA=4` and `VOLERY_PROBE_HDR=1` select additional pass formats.
  It uses the normal native SDL runner and exits through AppExit after twenty
  frames. `VOLERY_PROBE_NO_VSYNC=1` explicitly selects immediate presentation
  for a GL diagnostic; the default remains vsynced.
- `sprite_render/material_test.v` covers no-texture preparation and canonical
  extraction. `pbr/pbr_test.v` covers compatible duplicate registration,
  incompatible contracts, a dual-domain mesh entity with distinct handles,
  and sequential fresh Apps registering the same material type.
- `pbr/mesh_material_domain_test.v` covers phase selection, domain-correct
  instance bytes and 2D painter ties without changing 3D sort input.

Focused canonical generation has compiled the rectangle's ColorMaterial tuple
for Metal and GLSL 4.1, retaining all baseline roots and the focused
StandardMaterial tuples (178 engine variants, 34 example-material variants).
Native acceptance passed MSAA off, MSAA4 and HDR+MSAA4 on both Metal with default
presentation and GLSL 4.1 with explicitly selected immediate presentation,
including actual 2D phase-count assertions and CPU-reference pixels. No Sokol
validation or missing-variant errors appeared in those six run logs. This does
not cover default-vsync GL or the full shader manifest matrix.
After merging the camera visibility-class fix and 2D exposure normalization,
the Metal ColorMaterial configurations were rebuilt and passed again. The
existing StandardMaterial 3D native probe was also rebuilt on the generalized
shared machinery and passed opaque → mask → blend in all three Metal
configurations. This is a focused 3D regression, not a rerun of every example.

The cold `-nocache -W -cc cc` module checks now cover all 13 files across an
initial run and a targeted rerun. The initial run passed 11/13; the two failures
were an I4 cross-test helper dependency and a real automatic visibility-class
loss when Mesh2d followed Mesh3d on one entity. Integration owners fixed those
at their sources. Both failing files and the changed exposure test then passed
3/3, without masking the dual-mesh fixture. This includes separate mesh/material
handles in both domains and the sequential fresh-App registration regression.
The parent also verified both mesh insertion orders in the camera module.

This is not completion of I3, Phase 6 or Phase 7. No D3D11, full-manifest,
default-vsync GL or repository-wide acceptance is claimed here.
