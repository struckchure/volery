# Canonical bloom

Add `BloomPlugin` after `render.RenderPlugin`, then attach `Bloom.natural()`
(or `Bloom{enabled: true}`) to an HDR camera, 2D or 3D. The settings are Bevy
0.20's: `intensity`, `low_frequency_boost`, `low_frequency_boost_curvature`,
`high_pass_frequency`, `prefilter` (`BloomPrefilter{threshold,
threshold_softness}`), `composite_mode` (`BloomCompositeMode.energy_conserving`
or `.additive`), `max_mip_dimension` and `scale`, with Bevy's defaults and the
presets `Bloom.natural()`, `.anamorphic()`, `.old_school()` and
`.screen_blur()`. Unlike Bevy's component, a `Bloom` acts only when `enabled`
is set (the presets set it); `Bloom{}` is off.

Bloom runs once per compatible camera batch, using the batch representative
camera's settings. It runs before canonical tonemapping on resolved `rgba16_float`
radiance; LDR cameras bypass it. It never reapplies exposure or changes coverage.

The algorithm is Bevy's (`shaders/post_process/bloom.glsl` is a port of
`bloom.wesl`): a pyramid of images, the largest `max_mip_dimension` pixels
high, each a 13-tap downsample of the one above (the first with Karis
firefly reduction and the optional soft threshold), then each a 3x3 tent
upsample blended into the sharper one with `Bloom.blend_factor`, ending on
the scene. Differences from Bevy: the blend is computed in the shader from
two inputs, not with the pass's blend constant, so each upsample writes a new
target; the images are separate `rgba16_float` textures, not mips of one
`rg11b10_float` texture; and the pyramid covers the whole target, not the
camera's viewport.
All targets stay checked out from the texture cache through composition/commit.
Pipeline, sampler and texture lifetimes use canonical render cleanup/reopen.

`anti_alias.FxaaPlugin` adds the separate after-tonemapping stage.

# Effect stack

`EffectStackPlugin` (added by `pbr.PbrPlugin`, as Bevy's `PostProcessPlugin`
adds it) is Bevy 0.20's built-in postprocessing stack: `ChromaticAberration`,
`Vignette` and `LensDistortion` on a camera, with Bevy's defaults. An effect
at or below Bevy's visual threshold (intensity 1e-4) is not extracted; a
camera with none skips the pass. The three run in one fullscreen pass
(`shaders/post_process/effect_stack/`, ports of Bevy's `.wesl` files: lens
distortion, then chromatic aberration, then vignette) in the
`effect_stack` stage, after depth of field and before tonemapping, on HDR
and LDR views alike. Bindings: source view 0 and the bilinear common
sampler 0, the aberration LUT in view 1 (Bevy's 3x1 red, green, blue texture
unless `color_lut` names an image; the pass waits until that image is
prepared), settings in uniform blocks 0 (aberration, 16 bytes), 1 (vignette,
48) and 2 (lens distortion, 32), packed with Bevy's clamps.

`render.PostProcessStage` lists the post-processing stages in Bevy 0.20's
Core3d order: `early_post_process` (TAA), `motion_blur`, `bloom`,
`depth_of_field`, `effect_stack`, `auto_exposure`, tonemapping,
`after_tonemapping` (FXAA, SMAA), `contrast_adaptive_sharpening`.

# Depth of field

`DepthOfFieldPlugin` (added by `pbr.PbrPlugin`) is Bevy 0.20's depth of
field: `DepthOfField` on a perspective camera (an orthographic one renders
without it), Gaussian (default) or hexagonal bokeh, with Bevy's defaults
(focus 10 m, Super 35 sensor, f/1, 64 px maximum circle of confusion).
`camera.PhysicalCameraParameters` and `DepthOfField.from_physical_camera`
are Bevy's. It runs in the `depth_of_field` stage (after bloom, before the
effect stack) and reads the view's own depth: the plugin registers a
`render.ViewDepthTextureQuery`, so the camera's main depth texture is
created sampleable and stored (Bevy's `TEXTURE_BINDING` in
`depth_texture_usages`) and reaches the hook as `ViewTargetInfo.depth`.
Multisampled depth is read at sample 0 (Bevy's `MULTISAMPLED`); a device
without `msaa_texture_bindings` (macOS GL 4.1) logs once and renders an MSAA
camera without depth of field. Each pass is one program variant of
`shaders/post_process/dof/dof.glsl` selected by a def named after Bevy's
entry point; bokeh's first pass writes two targets
(`render.begin_color_pass_targets`). Bindings: view block 7, parameters in
block 0 (32 bytes), depth view 1, colour views 2-3, bilinear sampler 0,
nearest sampler 1.

# Motion blur

`MotionBlurPlugin` (added by `pbr.PbrPlugin`) is Bevy 0.20's per-object
motion blur: `MotionBlur` on a camera (shutter angle 0.5, 1 sample each way
by default) requires `environment.MotionVectorPrepass`, as Bevy's
`#[require]`. It runs in the `motion_blur` stage (before bloom) on the
resolved scene colour, with the prepass motion vectors (read through
`render.ViewPrepassTextures`, which pbr's `PrepassPlugin` provides) and the
view's own depth (a `ViewDepthTextureQuery`, as depth of field). Volery's
post-processing and prepass are single-sampled, so colour and motion vectors
follow Bevy's non-MULTISAMPLED path; MSAA depth is read at sample 0 where
Bevy shades each sample. Without `msaa_texture_bindings` (macOS GL 4.1) an
MSAA camera logs once and renders without motion blur (Bevy's example turns
MSAA off on WebGL2). Bindings: colour view 0, motion vectors view 1, depth
view 2, bilinear sampler 0, nearest sampler 1, settings in block 0, globals
in block 1.

# Auto exposure

`AutoExposurePlugin` is Bevy 0.20's auto exposure and, like Bevy's, is not
added by the default plugins: add it next to `pbr.PbrPlugin`.
`AutoExposure` on a camera requires `render.Hdr` and has Bevy's defaults
(range -8..8 EV, filter 10%..90%, brighten 3 and darken 1 stops per second,
exponential transition 1.5 stops). Bevy's `RangeInclusive` fields are
`range_min`/`range_max` and `filter_low`/`filter_high`. The metering mask is
an optional `Handle[image.Image]` (none is the white fallback), the
compensation curve an optional `Handle[AutoExposureCompensationCurve]`
(none is a flat line at 0), built with `from_curve` from a
`curve.CubicCurve[math.Vec2]` (`curve.linear_spline(points).to_curve()`).
In the `auto_exposure` stage two compute passes of
`shaders/post_process/auto_exposure/auto_exposure.glsl` (Bevy's entry
points as the defs COMPUTE_HISTOGRAM and COMPUTE_AVERAGE) build a 64-bin
histogram of the HDR colour and move the view's exposure, kept in a storage
buffer, towards the target. Bevy then adds it to the view's colour-grading
exposure on the GPU; Volery's view block is filled on the CPU, so the
tonemapping pass reads the buffer instead (`render.set_view_auto_exposure`
and the AUTO_EXPOSURE def of `core_pipeline::tonemapping_frag`, view slot
1). Without compute (macOS GL 4.1, GLES3, WebGL2; Bevy has it off on
WebGL2), the same math runs as raster passes (Phase 12 T12m, D15):
`auto_exposure_histogram` draws one point per sampled pixel (one per
stride × stride block above 512² samples) into a 64×1 R32F target with
additive blending, and `auto_exposure_average` writes the adapted exposure
into one of two 1×1 R32F textures used in turn, which tonemapping reads
with AUTO_EXPOSURE_TEXTURE. It needs blendable R32F targets
(`Capability.float32_blend`; `EXT_float_blend` on WebGL2). On this Mac the
GL 4.1 run of `examples/3d/auto_exposure.v` gives the same numbers as the
Metal compute path. Departures forced by sokol: the curve is a 256x1 2D texture (no 1D
textures), the average pass runs 32 threads of which the first works
(Metal needs a multiple of 32), and only the first 64 histogram invocations
add their bin (Bevy relies on WGSL bounds clamping). It needs compute and
storage buffers, so on macOS GL 4.1 it logs once and is off, as Bevy on
WebGL2. Bindings: settings in block 0 (32 bytes), globals in block 1, the
curve's extents in block 2 (16 bytes), colour, mask and curve views 0-2 with
nearest sampler 0, histogram view 3, state view 4.
