# Canonical bloom

Add `BloomPlugin` after `render.RenderPlugin`, then attach `Bloom{enabled: true}`
to the camera. Defaults and fields match the previous CPU component: intensity
`0.15`, threshold `1`, and six mips; disabled unless explicitly enabled.

Bloom runs once per compatible camera batch, using the batch representative
camera's settings. It runs before canonical tonemapping on resolved `rgba16_float`
radiance; LDR cameras bypass it. It never reapplies exposure or changes coverage.
Tonemapping and exposure remain `render.Tonemapping` and `camera.Exposure`, not
the previous renderer's alternate settings or frame owner.

The reference algorithm uses a four-tap box downsample, luminance threshold on
the first mip only, distinct bilinear upsample/accumulation targets, and intensity
normalized by the actual mip count (including narrow and odd-sized targets).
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
