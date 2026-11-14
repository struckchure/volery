# Phase 6 T2 named Mesh2d examples

## Source coverage

`2d_shapes.v` is a real `Mesh2d` primitive gallery: the canonical rectangle,
64-segment circle and 64-segment ellipse, repeated across opaque, alpha-mask and
straight-alpha rows. All three actual 2D phase counts are asserted after stable
frames: **3 Opaque2d, 3 AlphaMask2d, 3 Transparent2d**. No 3D instances may appear.

- Opaque tint deliberately authors alpha 0.25; output must still be full color.
- Mask texture has transparent-white/opaque-white halves and cutoff 0.5.
  Numeric checks include discarded *interior* pixels, not only clear background.
- Blend tint authors alpha 0.25 over black. Expected RGB is calculated in linear
  space before the sRGB output transfer.
- Dense sample grids compare analytic rectangle/circle/ellipse interiors and
  exteriors. A 15% normalized silhouette boundary band is excluded to avoid
  coverage ambiguity, while all RGB samples retain the fixed ±4-code tolerance.
  Every shape/row must supply filled and exterior samples; mask rows must also
  supply discarded interior samples. This is not a nonblack-only check.

`mesh2d.v` registers a real attribute-schema `Material2dPlugin[PatternMaterial]`
and `CustomMeshMaterial2d` components. Both required annotation fields are
explicit. Its uniform tint and boolean `Key` drive two actual specializations
of the existing `sprite_render::custom_material2d` shader.

- Both CPU material keys and prepared GPU material keys must differ.
- Exactly one prepared material declares `CHECKERED`; exactly two canonical
  specialized pipelines and two opaque 2D entities must exist.
- Every one of the 64 checker-cell centers is checked against its UV parity,
  with dark squares at 0.25 times the linear tint. The unpatterned quad is
  checked at the same 64 UVs. Missing UVs, ignored specialization, or an
  always-on checker cannot satisfy these comparisons.
- Samples outside every quad edge check the clear background numerically.

Both examples use canonical assets, transforms, Camera2d and RenderPlugin,
without PbrPlugin, an external renderer or raw Sokol calls. They run the normal
SDL window loop, capture once at frame 10 and exit through AppExit at frame 16.
Default presentation remains vsynced; only `VOLERY_PROBE_NO_VSYNC=1` opts into
immediate presentation. MSAA is explicitly off for these focused T2 probes.
Known output PNGs under `build/mesh2d-probe/` are removed before each run.
Expected samples account for the actual readback dimensions, including HiDPI.

The numeric helpers and their source tests live outside `examples/`, under
`dev_tools/mesh2d_probe`; that directory contains no executable entry point.
No build-discovery exclusions or masks are added.

## Validation boundary

These files are **source-only and unvalidated**. At the integration owner's
request, their author did not run the compiler, formatting, vet, unit tests,
shader generation or native examples. Existing tests and thresholds elsewhere
were not changed. No screenshots were captured or approved.

Commands for the owner of the coordinated compiler/native slot:

```sh
v fmt -verify examples/2d/2d_shapes.v examples/2d/mesh2d.v dev_tools/mesh2d_probe
v vet -W examples/2d/2d_shapes.v examples/2d/mesh2d.v dev_tools/mesh2d_probe
v -W test dev_tools/mesh2d_probe
v run examples/2d/2d_shapes.v
v run examples/2d/mesh2d.v
```

The generated canonical shader table must contain the ColorMaterial texture/
mask variants and both custom-material `CHECKERED` specializations. Native
Metal, GL and D3D11 acceptance remains pending; source presence is not a pass.
