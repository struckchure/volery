# Canonical FXAA

Add `FxaaPlugin` after `render.RenderPlugin`, then attach `Fxaa{enabled: true}`
to the camera. Disabled by default, matching the previous CPU component.
Use canonical `render.Msaa` for multisampling; FXAA receives resolved color.

The after-tonemapping batch hook uses the batch representative camera's settings.
It ports the reference directional edge search, diagonal luminance range
rejection, reduction constants, eight-pixel span and A/B range selection.
Alpha stays the center sample's coverage.

Canonical textures contain linear RGB. To preserve the reference algorithm's
display-encoded interpolation, an initial pass encodes into a linear UNORM
scratch texture. FXAA filters those display codes and decodes its result back to
linear RGB, preserving the source format/extent for canonical composition.
Only the canonical compositor performs the final output transfer.

Transient attachments remain in the texture cache through commit. Samplers,
shaders and pipelines use canonical render ownership and device teardown.

# AntiAliasPlugin

`pbr.PbrPlugin` adds `AntiAliasPlugin` (Bevy's), which adds each technique's
plugin once; a renderer without PBR adds it (or a single technique) after
`render.RenderPlugin`.

# SMAA

`Smaa{preset: .high}` on a camera runs Bevy's SMAA 1x (`smaa.rs`,
`smaa.wesl`; `shaders/anti_alias/smaa.glsl`) in the after-tonemapping stage:
luma edge detection into an Rg8 edges texture, blending weights into an
Rgba8 texture with the area and search LUTs, and neighbourhood blending into
the view's format. `SmaaPreset` (`low`, `medium`, `high`, `ultra`) picks
Bevy's shader defs; low and medium turn off diagonal and corner detection.

The LUTs are Bevy's `SMAAAreaLUT.ktx2` (160x560 Rg8Unorm) and
`SMAASearchLUT.ktx2` (64x16 R8Unorm), from Jorge Jimenez et al.'s SMAA under
its MIT licence (copyright notice in `smaa.glsl`), decoded once by
`tools/luts.vsh` into `assets/luts/smaa_area.lut` and `smaa_search.lut` and
embedded. They are uploaded on first use and freed with the device.

Divergence: Bevy masks the weight pass with a Stencil8 buffer written by the
edge pass. Volery's colour passes have no stencil attachment, so the weight
pass runs on every pixel; without edges it writes zero weights, which is what
the stencil left, so the result is the same. Bevy's per-pass vertex shaders
only compute texture-coordinate offsets (linear in the coordinate); the
fullscreen vertex stage passes the coordinate and the fragment stage computes
the same offsets. Every backend runs SMAA, macOS GL 4.1 included (four
images at most).

# TAA

`TemporalAntiAliasing{}` on a 3D camera (with `render.Msaa.off`; an MSAA
camera logs once and skips it) runs Bevy's TAA (`taa/mod.rs`, `taa.wesl`;
`shaders/anti_alias/taa.glsl`) in the `early_post_process` stage. It
requires `camera.TemporalJitter`, `camera.MipBias` (-1),
`environment.DepthPrepass` and `environment.MotionVectorPrepass`, as Bevy's
`#[require]`. Each frame the camera's `TemporalJitter` takes the Halton
(2, 3) offset of the frame (`taa_jitter`, set in `create_views`, Bevy's
`prepare_taa_jitter`); `render.ExtractedView.jittered_clip_from_view` applies
it to the view uniform, the skybox and the prepass, while
`clip_from_view`, `unjittered_clip_from_world` and the motion vectors stay
unjittered (the prepass maps its jittered clip positions back with
`unjittered_from_clip`). The view's `mip_bias` biases StandardMaterial's
texture samples. The pass reprojects the history through the motion vectors
(the closest of five depth samples), filters it with five-tap Catmull-Rom,
clips it to the 3x3 YCoCg variance box and blends by its confidence; HDR
cameras blend tonemapped values (TONEMAP), the first frame resets (RESET).

Divergences: Bevy's extraction sets the main world's `reset` back to false;
Volery's extraction only reads the main world, so a `reset: true` is
honoured once per change of the component (inserting or writing it) and the
flag stays as written. The two history textures belong to the view (Bevy
takes them from its texture cache, whose keys carry the label; Volery's do
not) and are destroyed on the render thread when the camera loses TAA; a new
or resized history starts with a reset frame. TAA is a raster effect: it runs
on every backend, macOS GL 4.1 included.

# CAS

`ContrastAdaptiveSharpening{}` (enabled, strength 0.6, no denoise) on a 2D
or 3D camera runs AMD FidelityFX's robust contrast adaptive sharpening
(Bevy's `contrast_adaptive_sharpening`, `robust_contrast_adaptive_sharpening.wesl`;
`shaders/anti_alias/robust_contrast_adaptive_sharpening.glsl`, MIT, AMD's
notice in the file) in the `contrast_adaptive_sharpening` stage, after FXAA
and SMAA. As in Bevy's extraction, a disabled component or zero strength
extracts nothing and the strength is clamped to [0, 1]; `denoise` selects
`RCAS_DENOISE`. The sampler is Bevy's default (nearest). Every backend runs
it.

DLSS (Bevy's `dlss`, NVIDIA's SDK) is not ported.
