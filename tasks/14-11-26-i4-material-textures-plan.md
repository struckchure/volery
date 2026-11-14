# I4 material textures and extensions continuation

## Status and dependency

This continues the constant physical checkpoint, not a replacement renderer.
Do not mix broad source into that checkpoint until the coordinator captures it.
The integration lead owns the next compiler slot; continuation work is source-only
until the slot is explicitly returned. No commits/pushes or recursive children.

## Accepted shared contracts

- StandardMaterial opts its context into canonical linear3D/HDR intermediates.
  The lead owns extraction/view-target policy; PbrPlugin enables it. Authored
  tonemapping, AA and output settings survive. Generic Phase5-only apps do not
  change. Remove only unreachable StandardMaterial in-shader tone/dither axes.
- Canonical vertex view UB0 and fragment mirror UB7 use identical packed bytes
  and ONE field declaration. Physical metadata stays UB6.
- Light view0/sampler0; combined shadow depth-array view1/sampler1/UB4;
  environment view2/sampler2/UB5; per-mesh lightmap view14/sampler3.
- Material views20..31 and samplers6..11 remain generic. Extended maps use
  nearest sampler0 and exact manual filtering. Independently filtered depth map
  may use reserved sampler4 after verifying its final lead contract.
- PreparedMaterial.image_bindings carries image asset keys/slots/dimensions.
  Shared draw resolves CURRENT GpuImage and rejects render-target feedback.
  Never retain borrowed image SG views in a material snapshot.
- Extended sampler-state metadata must also follow CURRENT images. The lead
  approved CPU-only cloning/patching of the material UB3 in its binding callback;
  this allocates no GPU resources and does not mutate immutable prepared assets.
- PreparedMaterial.raster_state overrides only cull/bias. The shared descriptor
  preserves topology/index/targets/MSAA and fingerprints actual raster state.
  DepthBiasState.constant_f32/effective_constant preserve fractional depth bias
  without breaking the existing integer API.
- bind_mesh(view, RenderMeshInstance, PreparedMaterial, pass) runs after bind_view.
  RenderMeshInstance.lightmap is extracted per entity; batching partitions by
  exact image key, UV-rectangle bits and bicubic flag. Std binds view14/sampler3
  and patches per-mesh UB3, never baking a lightmap into a material asset.
- Shadow extraction uses the exact PhysicalLightingState.snapshot(ViewKey)
  PhysicalLighting record and PhysicalLight.entity identity. Never scan/filter
  lights a second time. The lead owns NotShadowReceiver mesh flag extraction.

## Ordered thin slices

1. Texture preparation and numeric UV packing: base/emissive/metallic-roughness/
   normal/occlusion inputs, per-slot UV0/UV1 transforms, current-image keys and
   canonical fallback handling. Add explicit mesh-input requirements rather
   than silently substituting UV0/tangent data. Required-attribute metadata is
   proposed to the lead and must be confirmed before shared edits.
2. Root sampling and normal math: use canonical vertex IO and preserve raw
   interpolated Mikk TBN, face handling and final-result normalization. No new
   renderer buffers or mesh packing path. Add focused texture/UV/normal fixtures.
3. Real material raster/A2C: use the accepted raster metadata and existing
   multisample/alpha-mode keys. Preserve old cutoff derivatives and single-sample
   fallback; verify fractional bias and mirrored winding through actual pipelines.
4. Specular encodings, anisotropy and clearcoat: port the tested algorithms,
   extension texture manual address/filter functions and sampler metadata. Keep
   scalar roughness/material data dynamic; avoid a 2^extensions variant matrix.
5. Parallax and per-entity lightmaps: bound layer/refinement loops, invert the
   actual depth UV transform, and preserve lightmap UV-rectangle/bicubic batching.
6. Combine the lead's shadow/environment functions and run consolidated physical
   acceptance only after compiler-slot return and canonical generation.

Each slice must retain explicit preparation errors for capabilities not yet
implemented. Clearing a pending error is justified only by a complete real path.

## Exactness notes from preserved algorithms

- Emissive alpha is exposure weight. Emission RGB is additionally multiplied by
  final material alpha (after opaque/mask normalize alpha to1), then weighted
  exposure is applied. Unlit ignores emission/exposure. The first constant
  checkpoint's emission fixtures are opaque, not translucent-emission evidence.
- Clamp linear HDR output to representable half-float range before target write.
- Environment is NOT the ambient approximation: F_AB(1,nv).x is not a diffuse
  irradiance amplitude. Preserve dielectric/metal single- and multi-scatter DFG
  partition and energy-remainder diffuse; do not loosen the 1% furnace assertion.
- Full PBR uses thirteen material images including lightmap plus three view
  images. The canonical Tony LUT must be a later post pass, not a seventeenth
  active PBR image. Inactive prepass textures are not counted as PBR samples.

## Verification boundaries

Use the preserved old renderer/math source as algorithm reference ONLY. No
PbrRenderer, RenderView, source callbacks, raw SG device/frame/pipeline ownership,
CUDA or new C runtime dependencies. Rebuild the real canonical VariantTable after
root changes and inspect resource reflection before native draws. Keep Metal,
GL-immediate, default-vsync GL and D3D runtime claims distinct.
