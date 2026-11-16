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
