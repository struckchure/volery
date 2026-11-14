# Environment layer / authored mip probe

Source-only at handoff. No compiler, test, shader build or native execution was
performed while I4 held the sole slot. Formatting, vet and source inspection
are not evidence that its numeric assertions passed.

After the lead grants the slot and builds canonical shader variants:

```sh
v -W run examples/3d/environment_layers.v
# Optional vsync-free run and copy of the resulting capture:
VOLERY_PROBE_NO_VSYNC=1 v -W run examples/3d/environment_layers.v build/environment-layers-inspect.png
```

The 768x384 window contains eight square backing-pixel viewports in a 4x2 grid:

| Top row | +X | -X | +Y | -Y |
| --- | --- | --- | --- | --- |
| Bottom row | +Z | -Z | roughness .089 | roughness 1 |

The six skybox cameras use a real twelve-layer RGBA16F environment array.
All diffuse faces are black. Specular faces in +X,-X,+Y,-Y,+Z,-Z order are red,
green, blue, yellow, cyan, magenta with radiance 4 in active channels.
At EV100=2, their displayed linear channels are 4/(1.2*2^2), below clipping.
Every face-center 5x5 patch must match the predicted sRGB code within three
values and alpha must be 255. This distinguishes layer offset, signed face
selection, camera orientation and split viewport output; it does **not** claim
to test within-face UV handedness or seams because each face is constant.

The last two cameras render ordinary canonical white-metal cuboids, isolated by
render layers. Global ambient is zero, no direct lights exist, diffuse faces
are black, no skybox is drawn there. Their authored specular mip0 is red
radiance 4; mip1 is blue radiance 4, with all six faces identical at each mip.
Dimensions are 2x2 then 1x1, with no runtime mip generation.

With the canonical linear mip sampler, the low-roughness radiance is
`4*(1-.089)` red plus `4*.089` blue; roughness 1 samples pure last-mip blue.
For white metal at NdotV=1, the independent CPU DFG fit gives the specular
single-scatter weight `sa.x+sa.y`. Black diffuse irradiance removes the
multiple-scattering contribution. Predicted exposed RGB is that weight times
authored mip radiance times exposure. Both 5x5 receiver patches must satisfy
the same three-code budget, with an additional explicit red-low/blue-high
ordering check. Reversing layers/mips, omitting the last authored mip, uploading
only mip0, or regenerating the constant-red source chain must fail.

The probe asserts eight canonical extracted views and one ordinary opaque
receiver per mip viewport before shutdown. It requests `render.Screenshot` at
frame 10, exits at frame 16, and decodes its fresh PNG after the shared commit.
It owns no renderer, pass or device. All maps/materials/meshes are retained by
ordinary ECS asset handles. A missing native screenshot fails; no synthetic
pixels or checked-in candidate references are accepted.
