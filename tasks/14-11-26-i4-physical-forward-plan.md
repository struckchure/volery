# I4 constant physical forward preparation

## Scope and contract proposal

The first native target is a constant quad/sphere using the existing
StandardMaterial material phases, shader variants, pipeline cache and tracked
pass. Physical shading is linear base color, metallic, perceptual roughness and
scalar reflectance, with Burley diffuse, GGX correlated Smith, Schlick, Bevy's
polynomial DFG multiscatter compensation and ambient approximation. Directional
lux and point/spot isotropic-equivalent lumens use `light`'s existing conversions.
Nonzero local-light radius uses the preserved representative-sphere algorithm.

Unlit stays independent of exposure. Physical output alone receives canonical
view exposure, before the existing tonemapping/alpha finishing path. Alpha mode
and cutoff remain dynamic prepared-material inputs, not a second queue.

## Integration boundary (parent-approved binding contract)

- One PbrLightStore, owned by the canonical PbrPlugin render-world state, keyed by
  the full camera entity bits. No device, pipeline, pass or frame ownership here.
- Extraction copies actual ECS lights, propagated transforms, view layer masks,
  visibility and camera ambient override. The canonical extracted projection,
  viewport and view transform drive the CPU clusters; never extract exposure a
  second time.
- Prepare uploads each view's lighting outside all passes via RenderContext and
  canonical resource wrappers. Invalidate readiness before replacing a snapshot;
  prune dead views and destroy replaced/removed resources in this one owner.
- Proposed optional material-property `bind_view` callback takes ViewKey,
  PreparedMaterial and a mutable TrackedRenderPass, returns DrawResult, and only
  looks up/binds prepared handles. Missing/not-ready data skips the physical draw.
  Custom/2D materials default to no callback. All StandardMaterial variants bind
  a valid neutral table unless reflection proves the lighting declarations absent;
  a runtime unlit branch alone does not remove declared resource requirements.
- Group0 texture view0 / nearest nonfiltering sampler0; tonemapping LUT remains
  view15/sampler5. Small separate reserved UB6 holds four vec4s (64 bytes):
  ambient RGB/count, grid dimensions/enabled, near/far/perspective/cell count,
  reserved. This is not a 256-light UBO and does not change view/material ABIs.
- RGBA32F row0 stores 256 lights, four texels per light. Cluster masks begin at
  row1: four texels per cell, sixteen exact numeric u16 words, no float bitcasts.
  Canonical ub0 remains the vertex view; ub7 mirrors the identical view bytes
  into the fragment stage. One macro-selected field declaration prevents drift.
  Sokol-shdc blocks are stage-specific. Ub1 globals and ub2 mesh remain unchanged;
  ub3 grows to64B for constant physical material inputs. The existing u8 pipeline
  uniform-declaration mask covers UB6/7; bind only when declared by reflection.

The parent subsequently granted the source-only GPU-store and StandardMaterial
root integration. Shared material registration/draw APIs, render view fields and
mesh exposure uniforms remain parent-owned. The adapter now uses the accepted
bind_view API, a 64-byte UB3 and separate UB6 without another renderer.

## Ordered tasks

1. I4a: Parent binding contract accepted; prepare numeric BRDF oracle/tests.
2. I4b: Prepare neutral light data, strict packed texture/mask helpers and tests.
3. I4c: Prepare ECS snapshot/cluster helpers and GLSL lighting functions, without
   plugin registration or caller hacks.
4. Source integration after contract approval: canonical extraction/prepare owner,
   accepted shared bind_view callback, fixed-superset physical root and explicit
   unsupported material validation. Bound native cuboid probe compares actual ECS
   directional/point/spot lighting, ambient, empty and index255 against the CPU
   oracle; emission weights0/1 and unlit exercise nondefault exposure.
5. Compiler grant: focused CPU tests, then native constant quad/sphere comparison
   with directional/point/spot/ambient CPU oracle on Metal and GL.

## Explicitly pending

Textures, normal maps, specular tint/encoding extensions, anisotropy,
clearcoat, parallax, lightmaps, shadows, environment, fog and prepasses are not
implemented by this first slice. Reject active unsupported material capabilities
at preparation rather than silently accepting them. Default dormant fields do
not imply a capability is implemented (notably default `fog_enabled = true`:
actual fog support must remain explicitly pending). Shadow intent on lights
does not allocate shadows in this slice.

Constant emissive is now implemented: LinearRgba.alpha is the exposure weight,
not opacity/padding. Physical output is radiance*exposure plus
emissive.rgb*mix(1,exposure,clamp(weight,0,1)); unlit ignores emission/exposure.
UB3 stores base RGBA, alpha cutoff/mode/unlit/reserved, surface
roughness/metallic/reflectance/reserved, emissive RGB/weight (64 bytes total).

The new state owns immutable textures and one sampler for the current canonical
context. Texture reuse compares hash, dimensions and exact bytes. UB6 updates
independently. Pruning/replacement destroys resources outside passes. The state
registers destruction with canonical register_device_cleanup, before device
teardown, and resets handles/readiness for reopen without another renderer owner.

Future full-texture integration also needs the parent's HDR/post-tonemap or
validated variant-packing decision: the old physical root already used sixteen
fragment images, so adding the canonical TonyMcMapface LUT would exceed macOS
GL's sixteen-image limit. Never omit a texture silently. Group3 keeps its twelve
views20..31; a future per-mesh lightmap may use reserved group0 view14, not a
generic material range expansion. The first no-texture slice uses only light
view0 and optional tone-LUT view15 and does not need that policy yet.

## Validation limits

The coordinator granted the sole compiler slot after the 2D cycle. Focused
generation, own fmt/vet, CPU suites and native Metal/GL-immediate physical probes
have begun passing; see examples/3d/physical_material-acceptance.md for exact
coverage. No commits/pushes or recursive children. Old native results remain
algorithm references, not validation of this canonical integration.
