# PBR data and conversion foundations

This module keeps the canonical Phase 5 generic material stack (`Material`,
`MaterialPlugin[M]`, `MeshMaterial3d[M]` and the mesh material pipeline).
The concrete `StandardMaterial`, texture/extension settings and `Lightmap`
added here are **renderer-independent data only**. They do not install a
renderer adapter, GPU bindings, shaders, extraction or a plugin. Using
`MeshMaterial3d[StandardMaterial]` only stores a typed handle; it does not
enable PBR rendering.

`pbr.AlphaMode` is deliberately distinct from the generic renderer's
`material.AlphaMode`. Its mask threshold lives in
`StandardMaterial.alpha_cutoff`. No second generic material stack is introduced.

## Concrete material data

- Base color, emissive, metallic/roughness, reflectance/specular tint;
  base/emissive/metallic-roughness/normal/occlusion/specular/depth maps with UV0/UV1.
- Seven alpha modes, mask cutoff, transparent classification and the
  single-sample alpha-to-coverage discard classification.
- Unlit/fog intent, normal-Y flip, independent double-sided lighting and culling,
  depth bias, UV transform and lightmap exposure.
- Anisotropy, clearcoat and parallax settings, including extension textures.
- `Lightmap` stores a baked irradiance image, UV1 atlas rectangle and sampling
  preference; no lightmap binding or sampling is enabled.

`StandardMaterial.pipeline_key(samples)!` describes local material data
specialization. It is **not** Bevy's bit layout, a complete mesh/view pipeline
key, or a promise that any permutation has a shader. It rejects nonfinite depth
bias and sample counts other than 1, 2, 4, 8 or 16; negative zero bias is
canonicalized. Texture identity, color, cutoff and ordinary scalar values do
not create permutations. Authored scalar inputs are not silently clamped.

## Explicit glTF material conversion

`insert_gltf_materials(&model, mut materials, mut images, handlers)!` consumes
decoded `gltf.Gltf` and inserts `StandardMaterial` and `image.Image` assets.
Use the App's stores registered with `asset.init_asset[StandardMaterial]` and
`asset.init_asset[image.Image]` for automatic nested dependency ownership.
Standalone stores keep the result's explicit leases but have no automatic
dependency registry.

The result maps material indices to handles and image labels
`TextureN/sRGB` / `TextureN/Linear` to handles. These labels belong to the
conversion result, **not** AssetServer's label namespace. Conversion and handler
validation finish before insertion begins. Only referenced images are created.
Uses of the same texture index and color space share an asset; different
texture indices preserve different samplers even with the same source image.

Conversion semantics:

- glTF base-color RGBA and emissive RGB factors are already linear. Emissive
  strength multiplies RGB without clamping HDR values.
- Metallic and roughness retain glTF defaults of 1, unlike a new
  `StandardMaterial`. Packed roughness uses G, metallic B and occlusion R.
- OPAQUE/MASK/BLEND, cutoff, normal scale and occlusion strength are preserved.
  Double-sided sets lighting intent and disables culling; unlit is preserved.
  glTF's normal Y convention is not flipped.
- Base/emissive and specular-color images use sRGB format interpretation;
  normal/metallic-roughness/occlusion and other extension data images use linear
  formats. Encoded pixel values are not transfer-converted. Sampler settings
  come from `Gltf.texture_image`.
- `KHR_materials_anisotropy` maps strength, rotation and its linear texture.
  `KHR_materials_clearcoat` maps factors, linear coat R/roughness G textures,
  normal texture and scale. glTF clearcoat roughness defaults to 0.
- `KHR_materials_ior` establishes dielectric F0 as
  `((ior - 1) / (ior + 1))^2`. `KHR_materials_specular` multiplies that by
  linear scalar/color factors. Reflectance and tint store square-root factors
  for the representation `0.16 * (reflectance * tint)^2`.
  `SpecularTextureEncoding.khronos` distinguishes linear F0-alpha modulation
  from legacy Bevy reflectance-alpha semantics.
- Every texture slot keeps its own affine transform, applied before the
  material-wide transform. `KHR_texture_transform.texCoord` overrides the slot
  UV set. Only UV0 and UV1 are supported.
- Unsupported material, texture-info and texture-source extensions fail
  conversion, even when optional. Source-less used textures fail. There is no
  Khronos parallax height-map conversion; volume thickness is not a depth map.

Each `GltfMaterialHandler` owns one extension name and validates its complete
payload. Handlers run in registration order after core factors and built-in
extensions, before core texture assignment and asset insertion. Empty/duplicate
names and replacement of built-in conversions fail. Final validation includes
callback-populated scalar values and optional texture transforms.

`GltfPbrAssets` holds strong leases for inserted images/materials. Call
`release()` after consumers establish ownership. Plain handle copies do not
own assets; result copies share leases. Releasing the result does not remove
assets or consumer claims. In registered App stores, materials retain nested
image dependencies until the material is removed.

This conversion performs no GPU upload, mipmap/tangent generation, scene
instantiation or rendering. Scene integration and renderer adapters are separate
work; no rendering acceptance is claimed here.

## Forward shader structure

`shaders/pbr/render/standard_material.glsl` follows Bevy's `pbr.wesl`:
`pbr_input_from_standard_material` (`pbr_fragment`) samples the material into
a `PbrInput` (`pbr_types`), then `alpha_discard`, `apply_pbr_lighting` and
`main_pass_post_lighting_processing` (`pbr_functions`). Materials that extend
StandardMaterial call the same functions.

## Rect lights

`light.RectLight` (Bevy's, T11n) is a kind-3 record of the view's light
texture (position, right axis, 1/range², luminance, up axis, width, height),
clustered like the other local lights. `apply_pbr_lighting` shades it with
Bevy's `rect_light` (`pbr::render::rect_light`: linearly transformed cosines
over Bevy's LTC tables, `assets/luts/ltc.lut` from `ltc.ktx2` by
`tools/luts.vsh`), under `AREA_LIGHT_LUTS`. Bevy sets that def from its
`area_light_luts` cargo feature; Volery sets it (`mesh_key_area_light_luts`)
only for views that have a rect light, so other scenes keep their variants and
GL 4.1 its image units. `rect_light_reference` is the CPU oracle.

## Soft shadows (PCSS)

Bevy's percentage-closer soft shadows (T11o): a light with a size
(`DirectionalLight.soft_shadow_size`, or a point or spot light's `radius`
with `soft_shadows_enabled`) gets Bevy's blocker search and Jimenez '14
filter (`shadow_sampling.glsl`), the size riding in the shadow block's layer
allocation. Bevy samples the shadow maps a second time through a plain
sampler; sokol pairs depth textures only with comparison samplers and every
view slot is assigned, so views with such a light use the
`PCSS_SAMPLERS_AVAILABLE` variant (`mesh_key_pcss`), which reads the array as
unfilterable through the nearest sampler 0 and compares in the shader with
the hardware's bilinear 2x2 weights (`pcss.v`). It needs no extra image unit,
so it also runs on GL 4.1. Point lights keep their six faces as 2D layers and
use Bevy's spot-light (2D) PCSS per face rather than its cubemap variant.

## Light textures

Bevy's light textures (T11p): Bevy keeps each mask as a clustered decal in a
binding array; Volery packs the masks of all views into one rgba8 sRGB
2D-array texture (D16) at the largest mask's size (view 9, sampler 2), built
on the CPU from the main-world images when their revisions change
(`light_texture.v`). A textured light's record holds 1 + its texture record in
texel 3's z; the records (local_from_world rows, layer, tag, tan of the outer
angle) follow the cluster masks in the light table, from row
1 + ceil(cells × 16 / 4096), which the shader derives from the cell count. `pbr::render::light_texture` is Bevy's `cubemap_uv` and mask
lookups, under `LIGHT_TEXTURES` (`mesh_key_light_textures`, views with a
textured light only). A mask whose image has no main-world pixels
(render-only assets) leaves its light untextured, with one warning.

## Transmission

Bevy's specular and diffuse transmission (T11q). `StandardMaterial` has
`specular_transmission`, `diffuse_transmission`, `thickness`, `ior`,
`attenuation_distance` and `attenuation_color` (two more rows of the material
block, 43 vec4s); Bevy's transmission texture maps need its
`pbr_transmission_textures` feature, off by default, and are not ported (no
image unit left). Materials with specular transmission draw in the
`Transmissive3d` sorted phase when the camera has `ScreenSpaceTransmission`
(otherwise by their alpha mode, as in Bevy), and never in the prepass. The
phase draws after the opaque and alpha-mask phases in `steps` depth-sorted
ranges; before each, `render.copy_view_main_texture` ends the camera's main
pass, draws its colour so far (resolved, with MSAA) into the view
transmission texture and resumes it (colour and depth are stored when a
`ViewMainPassSplitQuery` asks; sokol has no texture copies).
`pbr::transmission` is Bevy's `transmission.wesl` (refraction through the
thickness, roughness blur with `ScreenSpaceTransmissionQuality` taps, depth
prepass rejection); the view texture is view 10 with sampler 2, declared only
for transmissive items (`VIEW_TRANSMISSION_TEXTURE` and the quality bits are
set on those items, not the whole view). Diffuse transmission is Bevy's second
Lambertian lobe `thickness` behind the surface in `apply_pbr_lighting`, for
every light kind, the ambient light and the environment;
`light.TransmittedShadowReceiver` adds shadows on that lobe.

## Reflection probes

Bevy's reflection probes (T11s): an entity with `light.LightProbe` and
`environment.EnvironmentMapLight` lights the fragments in its unit cube
(transformed by its `GlobalTransform`) with its map, weighted by Bevy's
falloff ramp; overlapping probes blend, and the view's environment map fills
the remaining weight (`environment_radiances`, Bevy's `compute_radiances`).
Reflections are parallax-corrected to the probe's box unless its
`light.ParallaxCorrection` is `none` (Bevy's `Auto` default; `custom` sets
the box). Each view takes its 8 nearest probes (Bevy's
`MAX_VIEW_LIGHT_PROBES`). Volery copies the view's environment map and its
probes' maps into one rgba16 float 2D array per view (`render.ColorArray`,
`pbr::light_probe::copy`; twelve layers per map, resampled to the largest
face size and mip count, rebuilt when the maps change) in a before-view hook,
and binds it in place of the view's map at view 2 / sampler 2, so probes use
no extra image unit and work on GL 4.1. The probes are tested per fragment,
not clustered (Bevy's path without storage buffers); their records, eight
texels each, are the last row of the view's light texture, and block 6's
`environment_map_info.w` holds their count. A probe whose map is not uploaded
yet leaves the view without probes for that frame.

## Irradiance volumes

Bevy's irradiance volumes (T11t): `light.IrradianceVolume` (voxels a 3D
`image.Image` in Bevy's ambient-cube layout, x wide, 2y high, 3z deep;
`image.Image` gained Bevy's 3D dimension for it) on a `light.LightProbe`
gives fragments in its box diffuse light (Valve's ambient cube), blended by
falloff weights; a view with volumes takes no environment diffuse light and
lightmaps take precedence, as in Bevy. The voxels of all views' volumes
(8 nearest per view) are packed side by side along X into one rgba32 float
3D atlas on the CPU (view 11, sampler 2), rebuilt when an image changes;
records from texel 512 of the light texture's last row hold each volume's
atlas column and grid, and block 6's `environment_map_info.w` adds 16 × the
count. `IRRADIANCE_VOLUME` (`mesh_key_irradiance_volume`) is set for views
with volumes, never on GL 4.1 (Bevy's WebGL2 rule).

## Atmosphere

Bevy's procedural atmosphere (T11x, `atmosphere.v`, shaders in
`shaders/pbr/atmosphere/`): a camera with `AtmosphereSettings` renders the
nearest `light.Atmosphere` from four LUTs filled before its main pass
(transmittance, multiscattering, sky view, and aerial view as a 2D atlas of
its depth slices), composites the sky and aerial perspective after the
opaque phase (`render_sky`), and attenuates directional lights in the
forward and deferred shaders with the transmittance LUT (`ATMOSPHERE`,
view 13).

With compute and storage images (Metal, D3D11, GL 4.3+) the LUTs are
Bevy's compute passes. Without them (GLES3, WebGL2, macOS GL 4.1), where
Bevy has the atmosphere off, Volery renders them as fullscreen fragment
passes into RGBA16F targets, one fragment a texel (D15, T12m,
`run_luts_raster` and the `*_lut_raster` programs). Both paths call the same
per-texel functions (`transmittance_lut_functions`,
`multiscattering_lut_functions`, `view_lut_functions`): the multiscattering
fragment samples all 64 directions and sums them in the workgroup
reduction's pairwise order, and each aerial-view fragment marches from the
camera through its own slice. The fragment path needs renderable,
filterable RGBA16F and filterable RGBA32F (the medium LUTs); on GLES3 that
is EXT_color_buffer_half_float and OES_texture_float_linear, otherwise the
atmosphere is off with one warning.

`AtmosphereEnvironmentMapLight` (`render_environment`) renders the sky into
every face and mip of the camera's cube and filters it with the generated
environment filters (environment_render, `filter_generated_environment_map`)
every frame. On the fragment path both are fullscreen passes too: the cube
is a `render.ColorArray` that `environment_raster` renders a face layer and
mip at a time (`render_environment_raster`, the compute program's math in
`environment_functions`), and the filters take their fragment path (T12m).
On macOS GL 4.1 `examples/3d/atmosphere` matches the Metal compute run pixel
for pixel (max channel delta 1), the environment light included (sphere
179.3/186.3/196 on both).

Differences on the fragment path: in the
forward and deferred shaders the transmittance LUT takes one of GL 4.1's
sixteen image units: a plain material fits, and a material over the budget
drops `ATMOSPHERE` last, after the light textures, LTC tables, contact
shadows and transmission texture (`optional_view_defs`, one warning), so
its directional lights reach it unattenuated while the sky and aerial
perspective stay.

## Debug views

Bevy 0.20 ships its cascade and cluster visualisers as shader defs of the
forward program, with no component or resource to switch them: a material
turns them on from its `specialize` (for StandardMaterial, an
`ExtendedMaterial` extension), as in Bevy. Volery has the same defs:

- `DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES` (`shadow_sampling.glsl`,
  Bevy's `get_cascade_index` and `cascade_debug_visualization`): each
  directional light's contribution is replaced, at 95 %, by its cascade's
  colour before the shadow factor. As in Bevy, the colour is not in physical
  units, so it is only visible with a high camera exposure (EV100 near 0) and
  a dim light; at the default exposure the lit areas turn dark.
- `CLUSTERED_FORWARD_DEBUG_Z_SLICES`, `CLUSTERED_FORWARD_DEBUG_CLUSTER_COMPLEXITY`,
  `CLUSTERED_FORWARD_DEBUG_CLUSTER_COHERENCY` (`pbr_functions.glsl`, Bevy's
  `cluster_debug_visualization` after the exposed light, before fog): a 10 %
  tint per z slice, by the number of lights in the fragment's cluster (the
  popcount of Volery's CPU cluster masks; Bevy counts its point and spot
  lights, Volery's masks also hold rect lights), or by a hash of Bevy's
  cluster index. A view without clustering counts as one cluster.

Bevy's normals, depth, motion-vector and G-buffer views are the render debug
overlay, `volery.pkg.dev_tools.render_debug`.
