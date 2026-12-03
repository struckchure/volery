# Phase 6 — 2D and gizmos

> **Status:** draft · 2026-11-13 · Mohammed. **Done** on macOS (2026-12-03); close-out in [tasks/archive/01-12-26-phase-06-07-close-out-todo.md](../../tasks/archive/01-12-26-phase-06-07-close-out-todo.md). Linux GL and D3D11 runs are owed with the non-macOS todo. Builds on Phase 5's render core; written before Phase 5 is finished, so §4 is re-checked when it ends.
> **Roadmap:** [Phase 6](../../roadmap.md#phase-6--2d-and-gizmos) · **Decisions exercised:** D5 (shaders), D7, D11 (sprite material cache lifetime), D14 (wireframe without line polygon mode)
> **Bevy reference:** `docs/bevy/07-2d-ui-text.md` (sprite, sprite_render, gizmos), `05-render-core.md`
> **Upstream sources:** `.ref/bevy/crates/bevy_sprite`, `bevy_sprite_render`, `bevy_gizmos`, `bevy_gizmos_render`, `examples/2d`, `examples/gizmos`

## 1. Goal

2D games draw: sprites (with atlases, flipping, 9-slice and tiling), 2D meshes with `ColorMaterial` or custom `Material2d`s, tilemap chunks, and debug gizmos in 2D and 3D, all through Phase 5's retained render core on Metal, D3D11 and GL.

```v
s.commands.spawn(camera.Camera2d{})
s.commands.spawn(sprite.Sprite.from_image(s.server.get().load[image.Image]('textures/volery_test.png')))
s.gizmos.circle_2d(math.Vec2{0, 0}, 50, color.red) // drawn this frame
```

## 2. Scope

| Module | What | Bevy tests (approx.) |
|---|---|---|
| `sprite` | `Sprite` (image, texture atlas + index, rect, flip_x/y, anchor, color, custom_size, `SpriteImageMode` auto / scale / sliced / tiled), `TextureSlicer`, `Anchor`, `SpritePlugin`, picking-free bounds (`calculate_bounds_2d`) | `bevy_sprite` tests |
| `sprite_render` | 0.20's path: sprites become `Mesh2d` + a cached `SpriteMaterial` (identical sprites share one material; cache entries freed by D11 reference counts or `Assets.remove`); 9-slice and tiling in the fragment shader; `Mesh2d`, `ColorMaterial`, `Material2d` / `Material2dPlugin[M]`, 2D phases (`Opaque2d`, `AlphaMask2d`, `Transparent2d`) fed by the mesh2d pipeline; `TilemapChunk`; the older instanced sprite pipeline that 0.20 still uses for `Text2d` (Phase 8 needs it); barycentric wireframe for `Wireframe2d` | `bevy_sprite_render` tests |
| `gizmos` | `Gizmos` system param with immediate lines, line strips, rays, arrows, circles, ellipses, arcs, rectangles, rounded rects, grids (2D/3D), spheres, cuboids, AABBs (`ShowAabbGizmo`), axes; gizmo config groups (`GizmoConfigStore`, line width, joints, depth bias, render layers); retained gizmos (`GizmoAsset` + `Gizmo` component). Bevy's builders draw on `Drop`; Volery's draw on an explicit `.draw()` call or immediately from `@[params]` structs | `bevy_gizmos` tests |
| `gizmos_render` | Line pipelines (instanced quads, joints), 2D and 3D, depth / HDR / MSAA aware | via screenshots |

**Out of scope:** `Text2d` and text gizmos (Phase 8), light gizmos (Phase 7), the transform gizmo (Phase 9), bloom (Phase 7), `2d/cpu_draw` dynamic mip generation (Phase 11).

**Rules:** development speed first (focused tests, full check per batch, deferred items in `benchmark.md`); examples may be adapted; screenshot references are Volery's own reviewed Metal output.

## 3. Design

- **Sprites as meshes (0.20).** `Sprite` extraction produces a quad `Mesh2d` (shared unit quad) and a `SpriteMaterial` key (image, atlas rect, flip, slice/tile params, color). A `SpriteMaterialCache` maps the key to one material asset; an entry is freed when its count reaches zero. Counting uses D11's hybrid reference counting (component hooks and asset dependencies), which is built as T0 of this phase for every asset type.
- **Material2d** mirrors Phase 5's `Material`: attribute schemas (`Uniform`, `Texture`, `Sampler`, `Key`), generated std140 packer, one generic registration edge (`Material2dPlugin[M]`), non-generic specialise and queue systems, material bind group in slot range 3.
- **Gizmos** buffer line segments per config group in the main world each frame (cleared in `Last`), extracted as one vertex buffer per group per frame; retained gizmos are assets drawn by their transform. `Gizmos` is a system param holding a pointer to the frame's buffers (no `Drop`).
- **Wireframe:** barycentric coordinates generated per triangle (duplicated vertices) and a fragment shader edge test, because sokol has no line polygon mode (D14).
- **Shaders:** port `sprite.wesl`, `mesh2d*.wesl`, `color_material.wesl`, `sprite_material.wesl`, `line*.wesl`, `wireframe2d.wesl` to GLSL with the D5 preprocessor.

## 4. Dependencies

Phase 5 (render core, mesh, camera, material, shader build, screenshots), Phase 4 (image, asset). No new C libraries.

## 5. Tasks

- [x] **T0 — D11 asset lifetime**: hybrid reference counting in `volery.asset`:
  - component-hook counting through compile-time handle fields;
  - asset dependency counting with cascade;
  - `StrongHandle[T]`, `pin` / `unpin`;
  - the one-frame grace period;
  - a queue applied in `PreUpdate`;
  - a debug audit;
  - Bevy's handle-lifetime tests listed in D11.
- [x] **T1 — sprite data**: `Sprite`, `Anchor`, image modes, `TextureSlicer`, bounds; tests.
- [x] **T2 — Mesh2d and ColorMaterial**: 2D mesh pipeline, `Material2d` / plugin, 2D phases; `2d/2d_shapes`, `2d/mesh2d`.
- [x] **T3 — sprite rendering**: sprite → mesh2d + cached material, 9-slice and tiling shader; `2d/sprite`, `sprite_sheet`, `texture_atlas`, `sprite_slice`, `sprite_tile`, `sprite_flipping`.
- [x] **T4 — instanced sprite pipeline** (for `Text2d` in Phase 8), tilemap chunks.
- [x] **T5 — gizmos core**: `Gizmos` param, shapes, config groups, retained gizmos.
- [x] **T6 — gizmo rendering**: line pipelines 2D / 3D; `gizmos/2d_gizmos`, `gizmos/3d_gizmos`, `gizmos/axes`.
- [ ] **T7 — wireframe**: barycentric `Wireframe2d` / `Wireframe`; `2d/wireframe_2d`.
- [ ] **T8 — examples and report**: screenshot references, `.out`-less render examples run in the CI harness, deferred list.

## 6. Acceptance

| Gate | Passes when |
|---|---|
| F1 — features | §2 implemented with core tests |
| F2 — screenshots | The examples below match their references on Metal, D3D11 and GL (CI) |
| F3 — checks | `tools/check.vsh` green |

Examples (present in `.ref/bevy/examples`): `2d/sprite`, `2d/sprite_sheet`, `2d/texture_atlas`, `2d/2d_shapes`, `2d/mesh2d`, `2d/sprite_slice`, `2d/sprite_tile`, `2d/sprite_flipping`, `2d/move_sprite`, `2d/tilemap_chunk`, `2d/wireframe_2d`, `gizmos/2d_gizmos`, `gizmos/3d_gizmos`, `gizmos/axes`, `math/render_primitives`.

## 7. Rust-shaped designs replaced

| Bevy | V |
|---|---|
| `Gizmos` builders drawing on `Drop` | Explicit `.draw()` or immediate drawing from a `@[params]` struct |
| `Material2d` trait + `AsBindGroup` derive | Attribute schemas + generated packer (as Phase 5) |
| Sprite material cache entries freed by handle drop | D11 hybrid reference counting (component hooks, asset dependencies, `StrongHandle`) |

## 8. Open questions and risks

1. ~~Sprite material cache lifetime~~ **Decided 2026-11-13:** D11 is revised to hybrid reference counting with no polling sweep. It is built first (T0) for all assets.
2. Risk: line width beyond 1 px needs instanced quads (no wide lines in sokol) — as Bevy does; low risk.
