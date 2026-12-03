# I3 StandardMaterial renderer adapter — first thin slice

Integration: [main plan](14-11-26-phase-06-07-main-integration-plan.md).

## First-slice implementation and focused acceptance

- [x] Add an optional typed preparation callback at MaterialPlugin registration;
  default Phase 5 attribute-driven packing stays unchanged.
- [x] Register PbrPlugin's StandardMaterial adapter with the same RenderAssets,
  MaterialProperties, MeshMaterialState, shader VariantTable, cache and phases.
- [x] Define a separate 32-byte ub3 ABI for linear base color and dynamic alpha.
- [x] Reuse canonical mesh vertex/instance and tonemapping shader modules.
- [x] Compile and run focused preparation/registration/phase tests after the
  coordinated compiler slot is released (9/9 pbr/material/render test files).
- [x] Render an unlit base-color mesh, change opaque to mask/blend at runtime,
  verify stale bins are swept, and check an HDR/MSAA view's actual target.
- [x] Re-run existing generic Phase 5 custom-material regressions (Metal
  screenshot gate: 8/8 pixel-identical, no reference changes).

## Explicitly pending (not implemented by this slice)

- [x] Physical lighting, shadows, environment, prepass and old physical shader
  adaptation (I4); StandardMaterial.unlit remains false by default. Audited 2026-12-01 (tasks/archive/01-12-26-phase-06-07-close-out-todo.md): done in I4; native evidence in the integration todo slice results (2026-11-16).
- [x] Material textures and the larger physical material ABI, constrained by
  canonical material views20..31 and samplers6..11. Audited 2026-12-01 (tasks/archive/01-12-26-phase-06-07-close-out-todo.md): done (i4-material-textures todo; SimpleTexture glTF).
- [x] View-dependent alpha-to-coverage cutoff and single-sample fallback. Audited 2026-12-01 (tasks/archive/01-12-26-phase-06-07-close-out-todo.md): `standard_material.v` single-sample fallback; `a2c` case in examples/3d/material_features.v.
- [x] Material culling and depth-bias pipeline overrides. Audited 2026-12-01 (tasks/archive/01-12-26-phase-06-07-close-out-todo.md): `pkg/pbr/material_raster.v`.
- [x] Resolve macOS GL default-vsync swap wait (also blocks the unchanged
  Phase 5 clear-color baseline); immediate-presentation probe passes. Resolved 2026-12-01 (C6 in tasks/01-12-26-phase-06-07-close-out-todo.md): no longer reproduces; default-vsync GL 4.1 runs finish normally.

Unsupported inputs fail preparation explicitly rather than silently pretending
to render physical PBR. Opaque, mask, blend, premultiplied, add and multiply are
the supported unlit alpha routes; double-sided lighting is irrelevant to unlit.

The module manifest has 1280 variants per dialect (5120 for four dialects):
position × 32 optional-attribute sets × 2 discard × 10 tonemap × 2 dither.
HDR/no-tonemap plus dither includes unused combinations. Initial validation
uses only the requested tuples; broad generation needs coordination. Focused
canonical generation produced 176 engine and 34 example-material variants for
Metal + GLSL 4.1, preserving all baseline roots.

Metal passed all three native configurations (MSAA off, MSAA4, HDR+MSAA4).
GLSL 4.1 passed the same configurations only with explicitly requested immediate
presentation; default-vsync GL stalls at first swap. The probe asserts actual
phase entity counts and checks PNG patches against a CPU color/alpha reference.
See [acceptance details](../../examples/3d/standard_material-acceptance.md).
No full physical-PBR, D3D11, full-manifest or repository-wide acceptance claim
is made. No commit was made.
