# Full StandardMaterial source checkpoint

## Status

Focused validation is underway under the sole compiler grant:

- Own formatting/vet passed.
- The approved nineteen-root focused builder completed576 engine variants and34
  asset variants in the REAL canonical table for Metal/GL4.1. This is focused
  tuple coverage, not the complete committed manifest.
- Initial pbr/material/render run:29/34 files passed. The three I4 failures were
  corrected (numerical UV equality, canonical qualification of auxiliary nested
  types); their isolated cold rerun passed3/3, including656B/16-image reflection,
  raster/A2C/input contracts and physical-store cleanup/reopen.
- The owned callback-uniform regression passed in that initial run.
- Native Metal cold C compilation passed after the reviewed concrete insertion
  edges, wireframe constructor and quaternion-default fixes.
- One bounded full656 directional native/CPU-reference case passed after the
  unchanged insertion/camera fixtures passed2/2 with the immutable-write guard.
  This preceded the BundleInfo address-stability followup and is not the final
  integrated native gate.

The ECS prerequisite is now green in aggregate:29 unchanged files passed in the
full30-file run; the stability fixture initially had invalid Option/Result
propagation and assumed tick5 despite observer dispatch advancing it to6.
After compile-only unwrapping fixes and the evidence-backed explicit
`world.change_tick=6, added=3, changed=world.change_tick` assertion, its isolated rerun passed.
Address identity, typed/by-ID reentrant registration, requirements, hooks,
claims/releases and cache checks were retained. This is not a claim that the
original full invocation returned success.

Current-source native replay passed:

- Physical:18 Metal +18 GL-immediate cases (nine cases × MSAA1/4).
- Material features:28 Metal +28 GL-immediate cases (fourteen cases × MSAA1/4).
- Total:92 current656-byte numerical native checks. All use the canonical
  linear/HDR policy, not distinct LDR/HDR paths.

The metallic/roughness fixture initially exceeded the RGB8 output range
(expected green276 versus legitimate saturation255). Its authored light was
reduced to2lux and an explicit expected-channel headroom assertion was added.
The RGB tolerance remains four levels; no shader correction or oracle clipping
was used to hide this fixture error.

The live image/sampler replacement probe also passed on Metal and GL-immediate,
bringing these bounded material checks to94. The material identity, revision and
immutable prepared UB3 remained unchanged while the current image/sampler changed.
The Metal two-furnace probe passed110 material patches against its existing ≤1%
criterion, with two skies and two black raster sentinels. This is not GL furnace
coverage.

The current656 I3 phase-transition/CPU-RGB replay passed four runs: Metal and
GL-immediate, each with MSAA1/4. The subsequent exact eight-example Metal
screenshot gate failed at compilation for every example; no pixel comparison
ran. Six examples hit a missing generated EnvironmentMap handle type, and two
hit alias-sensitive `camera.VisibilityClass` references. These are current
regression blockers, not accepted screenshot differences.

After the reviewed own-module camera-name correction and natural environment
handle constructors were pulled, the exact gate still failed8/8 at compilation.
The camera-name errors disappeared, but all eight now report the same missing
`volery__asset__Handle_environment__EnvironmentMap` C type. The constructors did
not fix that missing instantiation. No pixel comparison or reference update ran.

The final current-source `v -nocache -W -cc cc test pbr material render` invocation
passed34/34 files with `V_MACOS_V3_NO_FALLBACK=1 VJOBS=2`. This is a new successful
full invocation, distinct from the initial29/34 and isolated repair evidence.
Broad regression acceptance remains pending.
The lifecycle rerun passed. Both wireframe preservation fixtures initially failed
even after the explicit-selection candidate API. Emitted C then established the
actual cause: a captured callback pushed directly into the array was destroyed at
plugin-build return. Registering it through the explicit escaping
`add_instance_filter` method removed that premature destruction; the cold
wireframe2D/wireframe3D and dual-domain extraction rerun passed3/3. This was an
ownership/escape bug, not evidence of an optional-return ABI failure.
The earlier64-byte checkpoint's54 cases and eight pixel-identical Metal goldens
are separate predecessor evidence.

The source now wires texture/UV/normal/specular/anisotropy/clearcoat/parallax,
per-entity lightmaps, real cull/fractional-bias/A2C state, identity-safe shadows
and the environment owner's approved `environment_lighting_full` contract.
That helper's implementation remains environment-worker owned and must be
included before generation (the current reviewed implementation is included).
No second renderer, device, pass owner, material
image cache or source callback is introduced.

## Fixed ABI and binding budget

UB3 is41 std140 vec4s =656 bytes:

| Byte offset | Data |
|---|---|
| 0 | Linear base RGBA |
| 16 | Alpha cutoff, mode, unlit, reserved |
| 32 | Perceptual roughness, metallic, reflectance, actual sample count |
| 48 | Emissive RGB and exposure weight |
| 64 | Normal scale/Y sign, occlusion strength, double-sided lighting |
| 80 | Specular RGB tint and Bevy/Khronos encoding |
| 96 | Thirteen two-row UV transforms,416 bytes |
| 512 | Anisotropy strength/rotation, coat strength/roughness |
| 528 | Parallax scale/layers/refinement/method |
| 544 | Lightmap exposure/bicubic/reserved/presence |
| 560 | Coat normal scale, fog enabled, two reserved |
| 576 | Five current extension-sampler descriptors,80 bytes |

The first64 offsets remain compatible with the numeric input oracle, not with
old generated shader reflection. UB0 vertex and UB7 fragment remain identical
784-byte canonical View data. UB4 shadows, UB5 environment and UB6 lighting are
separate canonical per-view owners.

The full fragment stage uses exactly16 texture/sampler pairs:

- Twelve material images at views20..31.
- Light table view0/sampler0, shadow array view1/sampler1, environment view2/sampler2.
- Per-entity lightmap view14/sampler3.
- Six ordinary material samplers6..11; independent depth sampler4.
- Extended maps share light-nearest sampler0 with manual address/min/mag filtering.

No PBR tone-LUT view15/sampler5 is declared. PbrPlugin opts only its current
context's3D views into scene-linear/HDR intermediates; canonical postprocessing
owns the authored tone/deband/output policy exactly once. Generic Phase5-only
contexts retain their existing LDR behavior. Consequently old “MSAA-off/MSAA4/
authored-HDR4” invocations no longer prove distinct LDR/HDR configurations for
StandardMaterial.

Only the StandardMaterial root's now-unreachable tone/dither manifest axes were
removed. Its32 actual mesh layouts × discard yes/no remain; all other roots and
the lead's auxiliary/environment/prepass roots are preserved.

## Data and lifetime contracts

Prepared materials store image keys/slots, never replaceable borrowed image
views. Canonical shared draw resolves the current GpuImage, including reloads
and render-target substitution, and rejects feedback. The Std mesh callback
finalizes UB3 once from immutable material inputs + actual view sample count +
CURRENT extension sampler descriptors + per-entity lightmap metadata. This is a
CPU clone only, with no GPU allocation/update inside the pass.

Lightmaps are not material fields. Canonical extraction/batching partitions
their exact image/UV rectangle/bicubic identity; binding resolves the current
image, requires mesh UV1 and rejects the active view's image as input. Lightmap
UVs are not modified by material UV transforms or parallax.

Missing required normals, selected UV channels or tangents are rejected by the
canonical required-attribute subset check, without replacing the mesh's available
layout. glTF routes must generate flat normals where the format permits absent
NORMAL, rather than making the material unlit or adding fake fixture attributes.

Runtime uniform features do not create a2^extensions pipeline key/matrix.
Canonical view/alpha/layout/raster keys already describe real pipeline state.
A2C enables hardware coverage only with sample count >1; sample1 uses the exact
mask fallback. Cull mode and fractional bias use actual shared descriptor state.

## Verification when the slot returns

1. Pull the agreed safe environment/helper fixes and consolidated renderer source.
2. Format/vet own V files, then run focused pbr/material/render suites.
3. Rebuild the REAL canonical VariantTable. Never reuse64-byte or32-byte UB3
   artifacts. First generate focused valid layouts for both Metal and GL4.1,
   then all64 StandardMaterial layout/discard tuples per dialect.
4. Check reflection: UB3=656B, UB0/7=784B with correct stages, UB6=64B, exactly16
   active fragment images/pairs, no tone LUT. Verify data-image sample types.
5. Re-run the existing constant physical, unlit/dynamic-alpha and Phase5 gates.
6. Add/run fresh native texture/UV1/normal/specular encoding/anisotropy/coat/
   constant-depth parallax/per-mesh lightmap fixtures, sampler/image reload and
   render-target feedback checks. Include true multisampled A2C and fractional
   bias/mirrored-winding coverage.
7. Run the environment worker's energy fixtures and true HDR furnace with the
   existing ≤1% criterion. Do not reuse the ambient DFG approximation as diffuse
   environment amplitude or loosen the assertion.

Metal, GL-immediate, default-vsync GL and D3D runtime claims remain separate.
Full repository checks, screenshot-reference approval and landing remain with
the integration coordinator; no commits/pushes are part of this checkpoint.

## Added bounded feature fixture

`material_features.v` passed its28 cases on Metal and28 on GL-immediate.
It authors a real canonical quad with normals, UV0/UV1, tangents and white
vertex colors; real image assets feed the actual StandardMaterial phase path.

Cases are `base`, `uv1`, `uv_transform`, `normal`, `mr`, `occlusion`, `emissive`,
`parallax`, `specular_bevy`, `specular_khronos`, `anisotropy`, `coat`, `lightmap`,
and `a2c`. They use uniform texels or interior regions with numerical CPU
references, not self-approved screenshots. Coat normal data uses a real RGBA32F
extension image. The lightmap case shares ONE material across two entities with
different baked images and checks both patches, exercising batching separation.
A2C checks actual canonical pipeline sample/coverage state and half-alpha
sample4 versus single-sample mask fallback.

After the stability prerequisite and compiler-slot approval:

```sh
v -nocache -W -cc cc -o build/material_features examples/3d/material_features.v
for case in base uv1 uv_transform normal mr occlusion emissive parallax specular_bevy specular_khronos anisotropy coat lightmap a2c; do
  VOLERY_INTERACTIVE=0 VOLERY_MATERIAL_FEATURE="$case" build/material_features
  VOLERY_INTERACTIVE=0 VOLERY_PROBE_MSAA=4 VOLERY_MATERIAL_FEATURE="$case" build/material_features
done
```

Repeat explicitly on GL-immediate using its backend flag/presentation diagnostic;
do not label that default-vsync GL acceptance. Active RTT feedback and
material-bias/mirrored-raster visual fixtures remain additional coverage.
`material_reload.v` passed separately on Metal and GL-immediate for a
nearest→linear image/sampler replacement on unchanged material identity,
revision and immutable prepared UB3.
