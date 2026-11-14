# I4 constant physical forward probe

## Status

The CURRENT continuation changes UB3 to656B, binds the full sixteen-image
superset and forces canonical linear/HDR3D policy. It has NOT been compiled or
run yet; see `standard_material-full-acceptance.md`. The evidence below is the
pinned constant-material predecessor, not acceptance of that continuation.

Focused I4 validation ran on 14 November 2026 under the coordinator's sole
compiler grant:

- Canonical focused generation passed: 178 engine + 34 asset variants across
  Metal and GLSL4.1, including the changed StandardMaterial root and stage mirror.
- Initial `v -nocache -W -cc cc test pbr material render`: 14/14 files passed.
  After lifecycle-source merge, the broader run was 14/16: identity/extraction,
  bounds, generated reflection, material, phase, exposure, tonemapping and view
  tests passed. The new physical cleanup test hit pinned-V assertion C generation;
  replacing optional-struct assertions with if-let checks made its isolated rerun
  pass, including two canonical shutdown/reopen cycles. The other failure was
  the lifecycle worker's cross-`_test.v` helper references, source-fixed by that
  owner but not rerun in this checkpoint. Do not label the broader run 16/16.
- Metal: 27/27 CPU-reference cases passed (nine cases × MSAA off/MSAA4/HDR4).
- GL4.1 immediate presentation: the same 27/27 passed. This is NOT acceptance of
  the known default-vsync GL baseline stall.
- Focused own-file formatting and `v vet -W` passed after fixing missing docs.
- I3 unlit opaque→mask→blend regression passed on Metal3/3 and GL-immediate3/3
  after the64-byte UB3 and fragment-view stage mirror change.
- Required Phase5 Metal golden gate passed8/8: zero differing pixels and zero
  maximum channel delta. No references changed.

These results cover the constant physical slice, not textures/extensions/full
PBR or the repository gate. Old PBR screenshots are algorithm references only.
This checkpoint precedes the next lead policy that opts StandardMaterial into
linear/HDR intermediates. Its MSAA-off/MSAA4/HDR4 configurations are distinct
here; after that policy lands, do not claim the same three invocations prove
distinct LDR/HDR coverage.

The final regression command actually run was:

```sh
V_MACOS_V3_NO_FALLBACK=1 VJOBS=2 v -nocache -W -cc cc run tools/screenshots.vsh --backend metal --vflags '-nocache -W -cc cc' shader_material shader_defs animate_shader fallback_image custom_vertex_attribute custom_shader_instancing specialized_mesh_pipeline custom_phase_item
```

The screenshot tool's established single-threaded capture policy is unchanged;
this is not a claim about default-executor capture determinism or GL goldens.

`physical_material.v` uses a real canonical Mesh3d/StandardMaterial cuboid,
Camera3d and directional/point/spot ECS light components. It does not register a
PbrSource, custom renderer, pipeline cache, pass or presentation path.

## Binding and material ABI

- Canonical UB0 vertex view, UB1 globals, UB2 mesh are unchanged. Fragment view
  uses UB7 with the IDENTICAL canonical bytes and one shared field declaration.
  Sokol-shdc uniform blocks are stage-specific; UB0 cannot span both stages.
- UB3 is now 64 bytes: linear base RGBA; alpha cutoff/mode/unlit/reserved;
  perceptual roughness/metallic/scalar reflectance/reserved;
  linear emissive RGB/exposure weight. Emissive alpha is NOT unused opacity.
- UB6 is four vec4s/64 bytes: ambient RGB/light count; grid XYZ/enabled;
  near/far/perspective/cell count; reserved.
- View0/sampler0 is the nearest, unfilterable/nonfiltering RGBA32F light table.
  Row0 holds all 256 four-texel records; mask rows begin at Y=1. No large
  per-light uniform block exists. The canonical tone LUT remains view15/sampler5.
- Runtime unlit and alpha keep one fixed resource superset. Even unlit binds
  valid prepared view resources. There are no new extension/UNLIT manifest axes.

Extraction preregisters component IDs at build and reads the main world's
already-updated Projection. It does not rederive projection from physical pixels
or extract camera exposure a second time. `prepare_views` creates/replaces
immutable textures outside all passes. Reuse checks hash, dimensions AND exact
bytes; UB6 can change without rebuilding the texture. Removed views destroy their
textures; the last removed view releases the shared sampler. One current-context
owner registers its `destroy()` edge with canonical `register_device_cleanup`,
before the shared render owner shuts down the device. The persistent callback
clears textures, sampler and CPU readiness before reopen; it never owns teardown.

## Focused future validation

First format the changed V files, then run the focused suites under the sole
compiler grant:

```sh
v fmt -w pbr/lighting_brdf.v pbr/lighting_data.v pbr/lighting_extract.v pbr/lighting_texture.v pbr/lighting_test.v pbr/lighting_bounds_test.v pbr/physical_lighting_state.v pbr/physical_lighting_state_test.v pbr/standard_material_render.v pbr/standard_material_render_test.v examples/3d/physical_material.v
VJOBS=2 V_MACOS_V3_NO_FALLBACK=1 v -nocache -W -cc cc test pbr material render
```

Regenerate the changed StandardMaterial root into the canonical VariantTable
before compiling a native probe; stale I3 generated shaders expect 32-byte
UB3 and declare no light bindings. Start with existing focused cuboid tuples:
VERTEX_POSITIONS + VERTEX_NORMALS + VERTEX_UVS_A, Metal storage or GL
PER_OBJECT_BUFFER_BATCH_SIZE=64u. No new manifest axis is required. Verify shader
reflection reports UB3=64B, UB6=64B, image0 unfilterable_float and sampler0
nonfiltering before attempting draw acceptance. Reflection regression source now
checks those properties and identical 784-byte vertex/fragment View sizes.

```sh
v -nocache -W -cc cc -o build/physical_material examples/3d/physical_material.v
for case in directional point spot ambient empty index255 emissive0 emissive1 unlit; do
  VOLERY_INTERACTIVE=0 VOLERY_PHYSICAL_CASE="$case" build/physical_material
  VOLERY_INTERACTIVE=0 VOLERY_PHYSICAL_CASE="$case" VOLERY_PROBE_HDR=1 VOLERY_PROBE_MSAA=4 build/physical_material
done
```

Repeat with the backend's normal configuration. For GLSL4.1 on macOS:

```sh
v -nocache -W -cc cc -d volery_gl -o build/physical_material_gl examples/3d/physical_material.v
SDL_VIDEO_DRIVER=cocoa VOLERY_INTERACTIVE=0 VOLERY_PROBE_NO_VSYNC=1 VOLERY_PHYSICAL_CASE=point build/physical_material_gl
```

Immediate presentation is an explicit diagnostic for the pre-existing macOS GL
vsync stall, not acceptance of default-vsync GL. No production policy is changed.

The probe exits after fourteen frames. It checks one actual canonical opaque
entity, reads the screenshot after the runner returns and compares a 5x5 interior
patch against per-pixel CPU physical lighting extracted from the real ECS.
Exposure is the actual canonical extracted value (authored EV100=2, nondefault).
Emissive0/1 exercise the old unweighted/fully-exposed emission semantics in LDR
and HDR; unlit remains base-only and exposure independent. The index255 case has
255 zero-energy directional lights followed by one contributing point light.
Empty has zero ambient/lights and must be black. RGB tolerance is four 8-bit
levels; no alpha readback or golden-reference acceptance is claimed.

Each run overwrites `build/physical-material.png`; retain copies when comparing
backend/configuration evidence. Re-run the I3 dynamic opaque/mask/blend probe
after regenerating: its expected colors stay unchanged despite UB3 growth.

## Explicitly pending

Textures, normal mapping, specular tint/encoding extensions, anisotropy,
clearcoat, double-sided lighting, material cull/depth overrides and
alpha-to-coverage remain preparation errors. Dormant texture-control fields
have no effect without their rejected texture/extension. Fog intent remains
data-only (default fog_enabled does not create a fog implementation); shadows,
lightmaps, environment and prepasses are not implemented here.

Full material textures require the parent's HDR/post-tonemap or validated packing
policy before a sixteen-image GL shader adds the canonical LUT. Do not silently
drop textures, grow the generic material view range, or change Hdr/view targets
as part of this slice.
