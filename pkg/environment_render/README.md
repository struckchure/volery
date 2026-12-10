# Canonical environment integration

`environment` preserves portable `EnvironmentMap`, `CubeLevel`,
`EnvironmentMapLight`, `Skybox`, `DistanceFog`, `FogFalloff`,
`DepthPrepass`, `NormalPrepass` and `cube_address`. CPU radiance is finite,
nonnegative linear RGBA, up to 65504. Faces are +X,-X,+Y,-Y,+Z,-Z.
Diffuse stores irradiance / PI; specular stores offline GGX-filtered radiance
with increasing perceptual roughness per authored mip.

`EnvironmentPlugin` is added **after RenderPlugin**. Its dedicated background
hook stage draws the sky before geometry even when a material plugin was
registered first. It enables the canonical `RenderContext.linear_3d` float-target
policy even for standalone skyboxes. It does not create a renderer, frame
submission, view target or tone pass. Non-PBR Phase 5 apps are unchanged unless
they opt into this plugin.

`RenderAssetPlugin[EnvironmentMap,GpuEnvironmentMap]` owns uploads and asset
replacement/removal/reopen. Upload is one continuous RGBA16F mip-major block:
for every mip, diffuse layers 0..5, then specular layers 6..11. Authored mips are
not regenerated. Binary16 conversion preserves HDR and rounds subnormals and
ties to even. `render.Texture`/`render.Sampler` wrappers are the only GPU API
used outside `render`; there is no `internal.sokol_gfx` import here.

Camera extraction publishes immutable keys and validated metadata. Prepare
resolves the current canonical GPU store each frame, never holds an old GPU
map across replacement, and creates a black twelve-layer fallback when IBL is
disabled. A pending required IBL map skips that view's receiver binding;
a pending skybox alone does not suppress valid IBL/fog. Every core3d camera
gets disabled defaults when components are absent. Invalid snapshots are
logged and not published, rather than showing the previous frame's fog.
The state cleanup hook forgets borrowed handles and destroys its fallback and
sampler before render-asset/device cleanup.

## Source integration edges owned by the parent / I4

1. Add `environment_render.EnvironmentPlugin{}` in `PbrPlugin`, guarding against
   duplicate addition. Skybox ordering comes from the background stage, not
   plugin registration order.
2. Add `root environment/skybox.glsl` (no axes) to `shaders/variants.manifest`.
3. Call exported `pbr.bind_environment(viewkey, mut pass)` from the canonical
   Standard shader view callback, propagating `.skip`.
4. Import `pbr::render::environment::{environment_lighting_full,
   environment_apply_fog}` in the full Standard fragment root. Add the full
   receiver's result to scene radiance before the root multiplies by exposure.
   The scalar `environment_lighting(n,v,base,metallic,perceptual_roughness,reflectance)`
   compatibility path remains available and delegates to the same energy rule.
5. Apply `environment_apply_fog(exposed_rgb,distance,scattering)` after
   exposed surface/emission, including runtime-unlit, before tone/alpha finish.
   Distance is camera-to-surface world distance; `scattering` is the
   directional lights' glow (`fog_directional_scattering` in `pbr_functions`).
   As in Bevy the fog colour is mixed in as it is, not scaled by the exposure.
   This function preserves alpha.
6. Keep full Standard/skybox scene-linear; no in-shader tone LUT. The full
   sixteen-image resource budget includes the environment; the canonical camera
   driver tones the resolved HDR target once.

The full GLSL receiver contract is:

```glsl
vec3 environment_lighting_full(vec3 n, vec3 v, vec3 base, float m, float pr, vec3 dielectric_f0, vec3 aniso_b, float anisotropy, vec3 coat_n, float coat_strength, float coat_pr, float ao, bool lightmapped)
```

Supply textured dielectric F0, the world-space anisotropy bitangent, mapped coat
normal and final material factors from the Standard root. This preserves the
archived anisotropic bent-normal/reflection sampling, dielectric/metal
single-/multiple-scattering energy partition, coat IBL attenuation/addition
and overall AO. `lightmapped` excludes the environment diffuse term (including
its multiple scattering), not specular. There is no exposure or tone operation
inside either receiver. The scalar wrapper supplies scalar dielectric F0,
zero anisotropy/coat, AO 1 and `lightmapped=false`; it duplicates no formulas.

Receiver resources are **view2/sampler2**, metadata exactly 112 bytes (bytes 64–175 of the forward shader's per-view fragment block 6, which `pbr` binds; block 5 is left to material extensions):
inverse map quaternion; intensity/max mip/enabled/reserved; linear fog RGBA;
fog mode/start/end/density (0 disabled,1 linear,2 exp,3 exp2,4 atmospheric);
the fog's directional light RGB and strength; atmospheric extinction and the
directional light exponent; atmospheric inscattering (Bevy's `GpuFog`).
Skybox has its own **vertex UB0**, 96 bytes: inverse clip, quaternion, options.
It uses the same texture2/sampler2 and reverse-Z greater-equal without depth
writes. Two unprojected points support perspective/infinite/orthographic views.
Shader composition supplies the GL clip-space remap; skybox adds none itself.

## Generated environment maps (Phase 11 T11u)

`environment.GeneratedEnvironmentMapLight` on a camera (or on a reflection
probe, through pbr) is filtered on the GPU from its source map's first
specular level (`generate.v`): the source mip chain is averaged on the CPU
(sokol cannot bind one image as texture and storage image at once, so no GPU
downsampler), then Bevy's `generate_irradiance_map` (1024 cosine samples)
fills the diffuse layers and its `generate_radiance_map` (bounded-VNDF GGX,
32 × 2^⌊4 roughness⌋ samples, PCG noise in place of STBN) each specular mip,
one dispatch per face (sokol storage views hold one array slice;
`render.create_layered_storage_texture`). A map is built once per source
revision under a `generated:` key and dropped when unused.

Without compute or storage images (GLES3, WebGL2, macOS GL 4.1), where Bevy
has no generated maps, the same filters run as fullscreen fragment passes
(D15, T12m, `filter_generated_environment_map_raster`): the output is a
`render.ColorArray` (an attachment view per layer and mip), and
`environment_irradiance_raster` / `environment_radiance_raster` render one
face layer of one mip each, one fragment a texel
(`ivec2(gl_FragCoord.xy)`), with the same constants, sample counts and noise
seeds as the compute dispatches. Both paths call the per-texel functions of
`pbr::light_probe::environment_filter_texels` (`irradiance_texel`,
`radiance_texel`), so the compute programs are thin wrappers.
`GeneratedEnvironmentOutput` holds either output; the path follows
`generated_environment_uses_compute`. The fragment path needs a renderable,
filterable RGBA16F (EXT_color_buffer_half_float on GLES3); otherwise the
light is off with one warning. On macOS GL 4.1 `examples/3d/reflection_probes`'
generated probe matches the Metal compute run (max channel delta 1).

## Validation status

Focused tests cover cube mapping/ties, fog math, validation, authored mip/layer
packing, HDR half rounding/subnormals, inverse rotation, metadata layout,
per-camera extraction/defaults and handle lifetime, target/MSAA/depth pipeline
policy. They require the parent's canonical `linear_3d` addition.

During this worker's initial implementation no compiler, test or native jobs
were run: the user reserved the sole slot for I4. Formatting and static source
inspection are not test evidence. After source integration and a slot grant,
run focused environment/environment_render tests, shader composition/build,
then `v run tools/check.vsh`. Native skybox orientation, HDR readback, fog
rendering, multi-camera removal and device reopen still need real GPU evidence.

**Native evidence (2026-12-01, Metal):** skybox, skybox with fog
(`VOLERY_SKYBOX_FOG=1`), environment layers, render-window reopen and the
furnaces pass their self-checks on the integrated source
(tasks/archive/01-12-26-phase-06-07-close-out-todo.md, C2); the integration's
slice results (2026-11-16) cover skybox orientation, HDR faces and both
plugin orders.
