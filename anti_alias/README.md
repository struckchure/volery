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
