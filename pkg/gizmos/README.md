# Renderer-neutral gizmos

I2 port from frozen Phase 6–7 `gizmos/` in `azm30nebw2pf`, preserved by
stash `2c84601e11bf900dd8f815c5a76b572683789b6b`. This is CPU source,
not the old renderer or a canonical rendering bridge.

`gizmos.new(mut frame, &configs)` provides headless immediate drawing.
`Gizmos` is also an ECS system parameter: exclusive `GizmoFrame` access and
shared `GizmoConfigStore` access participate in the existing scheduler.
Copies share buffers; `with_group` and `with_transform` select independent
contexts. Transforms replace the context transform. Emission applies it once.

Lines, strips, rays, circles, ellipses, arcs, rectangles, rounded rectangles,
arrows, spheres, boxes, axes and grids emit segments immediately. XY primitives
can be oriented with a context transform. Curve resolution counts segments,
angles are radians, closed paths add last → first; do not repeat the first point.
Path boundaries retain adjacency for future joints. Zero-length arrows emit
nothing. Sphere output is three great circles, not a triangulated surface.
`grid_3d` is Bevy's `draw_grid`: outer edges per axis and skew come from
`GridOptions` (none by default, as in Bevy). `cube` draws the unit cube
through an affine. `text` and `text_sections` draw Bevy's stroke text with
the Simplex Hershey font (`simplex_stroke_font.v`, converted from Bevy's
tables): printable ASCII, `font_size` is the cap height, the anchor is
normalized ((0, 0) the centre, (-0.5, 0.5) the top left).

Groups keep independent enablement, width, joints, depth-bias and render-layer
metadata. Configure before drawing; missing groups use defaults. The CPU core
does not apply screen-space width, depth bias or layer filtering to endpoints.

## Retained and App use

`GizmoFrame.snapshot(group)` clones geometry into a `GizmoAsset`, excluding
config. `draw_asset` validates path partitioning before replaying through the
current transform/config. `Gizmo` references an asset plus local transform and
group. Explicit `draw` returns false for unavailable assets.

`GizmoPlugin` installs resources, retained traversal in PostUpdate and clearing
in Last. Automatic drawing applies `GlobalTransform * Gizmo.transform` after
transform propagation. Order PostUpdate consumers after `GizmoSystems.draw`.
Inspect or snapshot before Last; buffers clear each frame, config persists.
Add `transform.TransformPlugin` for automatic propagated transforms.

`ShowAabbGizmo` draws existing local `camera.Aabb` first, otherwise loaded
`Mesh3d`/`Mesh2d` bounds, through the entity global affine (including shear).
Missing/unbounded data is skipped. This is explicit opt-in, not visibility
inheritance or a picking/culling implementation.

Headless immediate/bounds drawing needs no asset server. With AssetPlugin,
the plugin initializes `Assets[GizmoAsset]` during build/finish; otherwise
callers may insert standalone stores.

## Pending canonical rendering

No GPU plugin, pipeline, frame submission, light-gizmo bridge or example is
included. Canonical Phase 5 extraction/phases, line-width/joint/depth/layer
render behavior and native visual checks remain pending. Frozen-source GPU
captures do not validate this integration.

Coordinated focused commands:

```sh
v -W test gizmos
v fmt -verify gizmos
v vet -W gizmos
```

## Transform gizmo

`transform_gizmo/` (`volery.pkg.gizmos.transform_gizmo`) ports Bevy 0.20's
`bevy_gizmos::transform_gizmo`: `TransformGizmoPlugin`, `TransformGizmoFocus`,
`TransformGizmoCamera`, `TransformGizmoSettings` (mode, space, snapping,
screen-scale, scale sensitivity) and `TransformGizmoState`. As in Bevy, hover
and drag are screen-space hit tests of the primary window's cursor against the
projected handles with the left mouse button (not picking); the drag system runs
before transform propagation, hover after it, in `TransformGizmoSystems`.
Hover and drag math are plain functions (`hovered_axis`, `drag_start_point`,
`drag_transform`) so they are tested without a window. Bevy's camera macro is
`resolve_gizmo_camera`; `warn_once!` is per-system `CameraWarnings` state.
Reflection registration is not done. Rendering is
`gizmos_render.transform_gizmo_render`.

```sh
v -W test pkg/gizmos/transform_gizmo
```
