# Renderer-neutral sprites

I2 port of the frozen Phase 6–7 `sprite/` source in `azm30nebw2pf`
(preservation provenance: integration plan stash
`2c84601e11bf900dd8f815c5a76b572683789b6b`). No old renderer is imported.

`Sprite` holds image and optional atlas handles, tint, anchor, flips, explicit
pixel rect, custom size and auto/scale/slice/tile intent. `source_rect` resolves
full image → atlas cell → cell-relative explicit rect without clipping.
Missing layouts and invalid indices fail explicitly. The caller resolves assets
for pure CPU calculations. Custom sizes permit bounds before assets load.

`calculate_bounds_2d` returns a conservative local Y-up footprint.
`geometry` computes fit/fill and sampling flips; flips do not change the pivot.
Start/end mean top-left/bottom-right. Zero-sized axes are valid.
`TextureSlicer.layout` computes nine-slice breakpoints with shared corner
shrinkage; `Tiled.repeats` reports fractional repeat spans, not CPU quads.

## App integration

`SpritePlugin` initializes image/layout stores and schedules local `camera.Aabb`
updates in the existing camera calculate-bounds set before culling. Add
`transform.TransformPlugin` and `camera.CameraPlugin` for propagation/culling.
Sprites require the existing transform/visibility chain. Existing hooks and
visibility classes are preserved.

Bounds resolve current assets each frame, including late loads, in-place edits,
removal and changed selections. Identical boxes are not rewritten. Invalid or
unresolved inputs remove stale boxes; no bounds means conservative culling, not
draw readiness. `camera.NoFrustumCulling` leaves manual bounds untouched.

## Canonical rendering adapter

This module does not extract, draw, create GPU resources or replace `mesh.Mesh2d`.
Install `sprite_render.SpriteRenderPlugin` after the canonical render/camera/image
plugins for cached material/shared-quad draws, including slice/tile sampling.
The adapter owns retained child draws and leaves the author's local transform
unchanged. See `sprite_render/README.md` for the source integration and its current
validation boundary. Native visual validation of the new adapter is pending;
historical frozen-source GPU results are not evidence for the new path.

Focused validation commands (run only in the coordinated compiler slot):

```sh
v -W test sprite
v fmt -verify sprite
v vet -W sprite
```

## Picking (Phase 9 T9c)

`picking_backend.v` is Bevy 0.20's sprite picking backend
(`SpritePickingPlugin`): rays from orthographic cameras meet each sprite's
plane, front to back by z; the texel's alpha must pass `alpha_cutoff` (0.1)
unless `picking_mode` is `.bounding_box`. Only sprites with `picking.Pickable`
are picked. Bevy's `SpritePickingMode::AlphaThreshold(f32)` is the mode
`.alpha_threshold` plus the `alpha_cutoff` field. `compute_pixel_space_point`
returns the point and whether it is inside (Bevy's `Ok`/`Err`); Bevy's tests
for it are ported in `picking_backend_test.v`. `image.Image.pixel_alpha` stands
in for Bevy's `get_color_at(..).alpha()` on our four texture formats.
