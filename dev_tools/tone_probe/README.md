# Canonical HDR post-tone acceptance probe

`examples/3d/tonemapping.v` is a bounded normal-SDL program, not a headless or
scripted runner. It exercises all ten current `render.Tonemapping` modes through
the physical HDR path, with MSAA off and MSAA4 by default. The first mode leaves
the camera's method unauthored so it exercises default Tony McMapface.

The rotated planar source has constant physical emissive radiance `(400,200,80)`,
exposure weight one, black base color, no lights/environment and zero per-view
ambient. Its uniform interior has an independent CPU reference; its sloped
silhouette supplies actual FXAA edge evidence. Every capture stage asserts that
the extracted camera is HDR and has the expected method/sample count.

For each mode, fresh PNGs compare the full 7x7 center patch with CPU expectations:

1. EV100 9.7 and neutral grading.
2. The same camera exposure with authored grading exposure +0.75 stops.
3. Camera exposure increased to EV100 10.7, retaining authored grading.

The oracle applies camera exposure **once**, grading exposure unless method
`none` bypasses it, the selected operator, then one sRGB output transfer. RGB
tolerance remains the archived probe's **three 8-bit code values**; alpha must
remain at least 250. No existing screenshot is treated as an approved baseline.

The CPU equations and LUT interpolation are adapted from the frozen
`post_process` reference, without its enum, renderer or GPU resources. LUT
decoding uses the canonical engine's existing embedded VLUT assets. Linear is
the identity curve; Khronos PBR Neutral uses its published toe/compression
equations because it was absent from the old enum. General grading (temperature,
hue, sectional grading) is not claimed: the authored offset here is grading EV.

Optional acceptance branches:

- `VOLERY_BLOOM=1`: compares the exposed baseline with bloom enabled, requires
  positive source brightening beyond tolerance and rejects any darkened center
  channel. It is not merely a plugin/allocation check.
- `VOLERY_FXAA=1`: resets exposure/grading and disables bloom, then compares the
  same scene against its baseline. At least eight changed intermediate pixels
  must lie near measured baseline edges; uniform interior RGB still matches the
  CPU reference.
- `VOLERY_PROBE_MSAA=off` or `4`: selects one configuration instead of both.
- `VOLERY_PROBE_NO_VSYNC=1`: explicitly opts into immediate presentation.
  Otherwise the normal vsynced SDL window is used.

Outputs are under `build/tonemapping/`. Known capture paths are removed before
each run, and missing PNGs fail rather than reusing stale output.

Suggested validation when the coordinated compiler/native slot is available:

```sh
v -W test dev_tools/tone_probe
VOLERY_BLOOM=1 VOLERY_FXAA=1 v run examples/3d/tonemapping.v
```

This source addition has only been formatted, vetted and inspected. No compiler,
unit tests, shader generation or native runs were performed by its author; no
Metal/GL/D3D11 acceptance result is implied.
