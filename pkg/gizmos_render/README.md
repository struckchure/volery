# Canonical gizmo renderer

Install `render.RenderPlugin` then `gizmos_render.GizmoRenderPlugin`.
The canonical overlay hook stage draws depth-tested debug geometry after scene
hooks, regardless of plugin registration order.
The renderer installs the existing CPU `gizmos.GizmoPlugin`; no material
plugin, mesh asset store, or separate rendering device is required.

- CPU frame/config snapshots run in PostUpdate after `GizmoSystems.draw`,
  before Last clears the frame. PostUpdate producers must join that draw set
  or order before `GizmoRenderSystems.capture`.
- Every canonical view uses its own projection, physical viewport and
  `render_layers`. Immediate and retained geometry share this path.
- Homogeneous clipping preserves near-plane crossings and stroke-expanded
  offscreen coverage. Positive depth bias is additive reverse-Z NDC bias.
- One immutable six-vertex quad is shared by all bodies. Each visible segment
  uploads one 48-byte instance. Only bevel/miter/round joint triangles are
  tessellated on CPU; miters have a four-half-width limit.
- Pipelines use the canonical pass color/depth formats and sample count,
  straight alpha blending, reverse-Z depth testing and no depth writes.
  Gizmo colors are linear display colors, not physical-light radiance;
  HDR compositing remains owned by `render`.
- The hook never begins/ends a pass or submits/presents. Buffer uploads occur
  outside the pass; cleanup is registered with the canonical device owner.
- Frame uploads are immutable and released at the next queue stage, including disappeared
  views. This intentionally favors simple ownership over persistent caching.

Algorithms were ported from `.cache/phase67-reference/gizmos_render/`
(`gizmos_render.v`, `joints.v`), not its obsolete renderer interfaces.
The shader composer owns GL clip-depth conversion; shaders must not repeat it.

## Validation

Tests cover instance packing/pixel widths, clipping, joint styles/path
boundaries, target specialization, pre-Last snapshotting and camera masks.
They have **not been run in this worker**: I4 owns the compiler/native slot.
Shader generation is required before GPU examples:

```sh
v run tools/shaders.vsh
v -W test gizmos_render
v -W test light_gizmos
v -W test render
v -W run examples/gizmos/instanced_gizmos.v
VOLERY_GIZMOS_3D=1 VOLERY_PROBE_HDR=1 VOLERY_PROBE_MSAA=4 v -W run examples/gizmos/instanced_gizmos.v
v -W run examples/gizmos/light_gizmos.v
```

Repeat native probes with `-d volery_gl`. Their image checks are CPU pixel
predictions, not approved screenshot references. Metal/GL/D3D11 runtime,
GPU depth occlusion against a scene, and the full `v run tools/check.vsh`
remain unverified until the integration owner runs them.

## Transform gizmo rendering

`transform_gizmo_render/` ports Bevy's `transform_gizmo_render.rs`: unlit,
unculled `StandardMaterial` handle meshes on render layer 15 under a
`TransformGizmoRoot`, drawn by an order-1 overlay camera. Differences:

- Add `TransformGizmoRenderPlugin` explicitly (after `pbr.PbrPlugin`); Bevy's
  `GizmoPlugin` adds it when `PbrPlugin` exists, but this module keeps
  `gizmos_render` free of `pbr`.
- The overlay camera clears nothing (`ClearColorConfig.none`): Volery only
  merges cameras into one main texture without view batch hooks, so the
  overlay loads the preceding scene colour instead of relying on first-use
  clears.
- `propagate_transforms_for` is replaced by setting the root's, parts' and
  overlay camera's `GlobalTransform` in `UpdateGizmoMeshes`.
- `TransformGizmoRenderStep` lives here (Bevy puts it in `bevy_app`).

```sh
v -W test pkg/gizmos_render/transform_gizmo_render
```
