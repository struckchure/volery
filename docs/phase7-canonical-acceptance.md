# Phase 7 canonical native acceptance sources

These are source probes, not evidence of a completed native QA run. No candidate
image is checked in or treated as an approved reference. All render through the
ordinary asset/material pipeline, canonical camera driver and screenshot entity.
There is no legacy `PbrRenderer`, `PbrView`, `MeshDraw`, extraction callback or
second renderer.

## Plugin graph and output

Every example starts with the intentionally headless `DefaultPlugins` foundation
(time, transforms, frame count, tasks, runner), then explicitly adds window,
input, asset, image, mesh, camera, render, environment and PBR plugins. SDL
replaces the headless runner. The controller examples explicitly install
`CameraControllerPlugin`; the glTF example installs `GltfScenePlugin`, which
installs WorldAsset spawning.

These probes request HDR float targets with neutral `Tonemapping.none` and
disabled debanding. Furnaces and glTF disable MSAA for numeric probes; controller
scenes keep the canonical four-sample default. Radiance/exposure remain linear until canonical
composition encodes the PNG to sRGB. Frame systems inspect canonical material
phases before SDL's shutdown clears GPU state; screenshot bytes are checked
after exit. Each run removes only its own default `build/*.png` before running,
so an absent screenshot cannot accidentally reuse an earlier passing result.
An optional first argument copies the captured PNG for inspection.

## Commands (run only with the sole compiler/native slot)

```sh
v run tools/shaders.vsh
v -nocache -W -cc cc run examples/testbed/3d.v
VOLERY_GLTF_FIXTURE=Triangle v -nocache -W -cc cc run examples/gltf/load_gltf.v
VOLERY_GLTF_FIXTURE=SimpleTexture v -nocache -W -cc cc run examples/gltf/load_gltf.v
v -nocache -W -cc cc run examples/camera/free_camera_controller.v
v -nocache -W -cc cc run examples/camera/pan_orbit_camera_cad.v
v -nocache -W -cc cc test dev_tools/furnace
```

Use the pinned V and `V_MACOS_V3_NO_FALLBACK=1` for these commands. The probes
also accept `VOLERY_PROBE_NO_VSYNC=1` to request immediate presentation
explicitly when investigating the documented GL/SDL default-vsync stall. That
flag does not change engine defaults, and GL-immediate results must not be
reported as default-vsync acceptance.

The furnace and camera probes capture at frame 8 and exit at frame 14.
The glTF probe waits up to 15 seconds for an actual `WorldInstance`, then lets
six ready frames elapse before capture and exits at ten ready frames.
Neither controller's bounded capture proves mouse/keyboard interaction;
that remains a separate interactive check:

```sh
VOLERY_INTERACTIVE=1 v -W run examples/camera/free_camera_controller.v
VOLERY_INTERACTIVE=1 v -W run examples/camera/pan_orbit_camera_cad.v
```

Check focus loss/capture release, explicit active camera/window ownership,
free motion, CAD orbit/pan/zoom, snap axes and projection toggle manually.

## Two independent white furnaces

`examples/testbed/3d.v` places two cameras in real backing-pixel split viewports.
Each sees the same 11x5 white sphere sweep: metallic 0..1, roughness 0..1.
One uses a solid HDR cube; the other an authored four-mip twelve-layer cube
array. Constant radiance 500 is invariant under convolution, so it needs no
external filtering approximation. Default exposure maps it to about 0.5 linear,
leaving enough headroom to detect excessive energy rather than hiding it in
display clipping.

The probe checks all 110 sphere interiors and both sky backgrounds against
authored radiance, decoding sRGB and dividing exposure. The preserved budget is
1% energy plus half an sRGB8 quantization step. It does not compare against
the receiver's DFG formula or broadly accept any visible geometry. Each view
also needs 56 canonical opaque entities and an opaque black raster sentinel,
preventing a skybox-only or clear-only false pass.

**Energy source correction, not yet native-validated:** source review caught
the initial receiver multiplying diffuse irradiance by the specular DFG fit at
roughness 1 (about 0.4524 at normal view). The receiver now preserves archived
`pbr.glsl`'s separate dielectric/metal single- and multiple-scatter partition.
For white dielectric, `ss + ms + (1 - ss - ms) = 1`; the metallic interpolation
also conserves unit-albedo furnace energy. New `pbr/environment_brdf_test.v`
fixtures sweep roughness, view angle, metallic and reflectance and pin colored
and low-F0 cases independently. These tests and the actual native furnaces
still require execution after the compiler slot is granted. The screenshot
acceptance budget was not relaxed.

## Real Khronos pending WorldAsset

`examples/gltf/load_gltf.v` uses the vendored, hash-documented Khronos Triangle
and SimpleTexture fixtures from `assets/fixtures/khronos`. It starts with a
pending `Scene0` handle in a real `WorldAssetRoot`, without retaining the parent
model. Acceptance requires:

- A real instance hierarchy parented under that root.
- Parent reclamation while Scene0, its exact labelled mesh/material handles,
  and referenced texture survive through their actual owners.
- One lit canonical drawable with generated normals, never an unlit fallback.
- Opaque black background, official silhouette area within .003, and
  interior pixels within two sRGB code values of the CPU physical direct BRDF.
- For SimpleTexture, official gradient identity, exact texture-use ownership
  and four predicted interior gradient patches, not a generic textured quad.

The constant-only Standard adapter that once rejected all textures has been
replaced by the full canonical base-color texture path; SimpleTexture now
passes natively with its gradient assertions intact.

## Validation record

2026-11-16, macOS M4, Metal, patched compiler (`-nocache`), bounded runs with
the `tools/screenshots.vsh` environment. All exited 0 and printed their
`*_PASS` line; captures were inspected independently:

- `load_gltf` with `VOLERY_GLTF_FIXTURE=Triangle` and `=SimpleTexture`
  (fixture hashes verified against `assets/fixtures/khronos/README`).
- `testbed/3d`: both white furnaces, 539,856 pixels exactly (188,188,188).
- `free_camera_controller`, `pan_orbit_camera_cad` (bounded; interactive
  input not exercised by a human).
- `physical_material` (9 cases) and `material_features` (14 cases).
- `tonemapping` (10 modes x MSAA off/4, LUTs, grading/camera exposure, bloom,
  FXAA), `render_to_texture`, `render_window_reopen`.

GL and D3D11 were not run.
