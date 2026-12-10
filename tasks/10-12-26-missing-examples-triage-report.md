# Missing 3D and 2D examples: triage report (PF19)

Plan: [10-12-26-build-and-runtime-performance-plan.md](10-12-26-build-and-runtime-performance-plan.md).
Written 2026-12-10. Read-only: nothing was built or run. Every verdict comes from reading the Bevy
0.20.1 example (`.ref/bevy/examples/3d`, `examples/2d`) and searching `pkg/` for the types it uses.
"Exists" means the type or function is declared in `pkg/`; it does not mean an example has exercised it.

Bevy has 68 3D and 28 2D examples. Volery has 43 and 5 of the same name, so 25 3D and 23 2D
examples are missing (48 in all).

## 1. Summary

| Category | 3D | 2D | Total |
|---|---|---|---|
| Plain port (new example file only) | 19 | 18 | 37 |
| Needs a small engine addition | 3 | 3 | 6 |
| Needs a missing feature | 2 | 1 | 3 |
| Not portable as written | 1 | 1 | 2 |
| Total | 25 | 23 | 48 |

Things that apply to many rows:

- **Assets.** Bevy's sample assets are not in the repo (`assets/textures` holds three images; no
  `branding/`, no `models/`, no `lightmaps/`). The Phase 11 report already records this. A plain
  port uses a generated or fixture stand-in, as the existing examples do. Rows that depend on a
  specific Bevy asset say so.
- **Small API differences that do not need engine work.** There is no `CascadeShadowConfigBuilder`
  (set the `light.CascadeShadowConfig` fields directly), no `GltfAssetLabel` (load `'file.glb#Scene0'`),
  no `ImagePlugin::default_nearest` (set `ImagePlugin.default_sampler`), and no `ParamSet`.
- **Sprite rendering.** `pkg/sprite_render/README.md` still says the sprite adapter's native
  validation was pending. `examples/2d/sprites.v` exists and pixel-checks atlas, flips, slicing and
  tiling, so I treat those paths as working, but the README was not updated to confirm it.

## 2. Tables

Port size: small is under about 150 lines of V, medium 150 to 400, large above that.

### 3D (25 missing)

| Example | Category | What it needs | Size |
|---|---|---|---|
| `3d_viewport_to_world` | Plain port | `camera.viewport_to_world`, `Window.cursor_position`, `shape.Ray3d.plane_intersection_point`, `InfinitePlane3d`, `Gizmos.circle` | small |
| `animated_material` | Plain port | `StandardMaterial` asset mutation, `color.Hsla`, `EnvironmentMapLight` (needs an environment map; use a generated one) | small |
| `atmospheric_fog` | Small engine addition | `environment.FogFalloff` has only `linear`, `exponential`, `exponential_squared`. Missing: the atmospheric falloff (extinction and inscattering), `from_visibility_colors`, and `DistanceFog.directional_light_color` / `directional_light_exponent`. Also needs a terrain model (Bevy's `terrain.glb` is not in the repo) | small |
| `blend_modes` | Plain port | All seven `AlphaMode` values exist (`pbr/standard_material.v`), `render.Hdr`, `render.Msaa`, UI text | medium |
| `bloom_3d` | Small engine addition | `post_process.Bloom` has `intensity`, `threshold`, `mip_count` only. Missing: `BloomCompositeMode` (additive / energy-conserving), `low_frequency_boost` and its curvature, `high_pass_frequency`, prefilter `threshold_softness`, `scale`, the `NATURAL` preset. A cut-down port that only changes intensity and threshold would be a plain port | medium |
| `camera_sub_view` | Small engine addition | `camera.SubCameraView` is declared and `Camera.sub_camera_view` exists, but nothing in `pkg/` reads the field: the projection ignores it. Needs the sub-view applied in the perspective and orthographic projection matrices | medium |
| `fog` | Plain port | `DistanceFog` with the three falloffs, `NotShadowCaster`, `NotShadowReceiver`, UI text. Five existing examples already use `DistanceFog` | medium |
| `generate_custom_mesh` | Plain port | `mesh.Mesh` with `insert_attribute`, `insert_indices`, `attribute` (no `attribute_mut`: read, change, re-insert), `RenderAssetUsages`. Needs a texture atlas image stand-in | medium |
| `lightmaps` | Plain port, blocked on assets | `pbr.Lightmap` (`image`, `uv_rect`, `bicubic_sampling`), `StandardMaterial.lightmap_exposure`, deferred prepasses. No `GltfMeshName`: glTF nodes get `ecs.Name` (unconfirmed whether mesh primitive entities do). The Cornell box model and its three `.zstd.ktx2` lightmaps are not in the repo. No Volery example uses `Lightmap` yet, so this would be its first end-to-end use | small |
| `lines` | Plain port | Custom material through `pbr.MaterialPlugin` (as `examples/shader/shader_material.v`), `PrimitiveTopology.line_list` / `line_strip` (handled in `pbr/mesh_pipeline_key.v` and `render/pipeline.v`). Unconfirmed that a 3D custom material has been drawn with a line topology | medium |
| `mesh_ray_cast` | Plain port | `picking.mesh_ray_cast(world, ray, settings)` (a function, not a system parameter), `shape.Ray3d`, `Gizmos`, `Bloom`, `Tonemapping` | small |
| `meshlet` | Missing feature | Meshlets (virtual geometry): deferred in the Phase 14 gap register (T14i). No `Meshlet*` type exists | large |
| `mirror` | Plain port | `PerspectiveProjection.near_clip_plane` (oblique near plane exists in `camera/projection.v`), `camera.render_target_image`, `ExtendedMaterial`, feathers radio buttons, `AnimationGraph`, `AccumulatedMouseMotion`, `picking.Hovered`. Needs an animated model stand-in for the fox. Many parts meet for the first time here | large |
| `occlusion_culling` | Not portable | GPU occlusion culling and indirect draws: sokol has no indirect draws (D14, Phase 11 report). The example also reads back wgpu indirect-parameter buffers | n/a |
| `orthographic` | Plain port | `OrthographicProjection`, `ScalingMode.fixed_vertical` | small |
| `parenting` | Plain port | Transform hierarchy, cuboids, a point light | small |
| `pbr` | Plain port | `StandardMaterial` metallic/roughness grid, `ScalingMode.window_size`, `EnvironmentMapLight`, `ui.UiTransform` with `Rot2` for the rotated label. Needs an environment map (generated stand-in) | small |
| `shadow_caster_receiver` | Plain port | `NotShadowCaster`, `NotShadowReceiver`, `CascadeShadowConfig`, point and directional lights | medium |
| `solari_reflections` | Missing feature | Solari realtime lighting (`SolariLighting`: ReSTIR DI/GI, world cache, specular) is deferred (T14h); DLSS ray reconstruction is dropped. Only the pathtracer exists | large |
| `spherical_area_lights` | Plain port | `PointLight.radius` exists | small |
| `spotlight` | Plain port | `SpotLight`, `NotShadowCaster`, `Hdr`, keyboard input, V's `rand` in place of `ChaCha8Rng` (different random layout from Bevy) | medium |
| `texture` | Plain port | `StandardMaterial.base_color_texture`, `AlphaMode.blend`, `Rectangle` mesh. Needs an image stand-in | small |
| `transparency_3d` | Plain port | `AlphaMode.mask`, `.blend`, `.alpha_to_coverage` | small |
| `two_passes` | Plain port | Two cameras with `Camera.order`, `ClearColorConfig` kind `none` | small |
| `vertex_colors` | Plain port | `mesh.attribute_color`; vertex colours are handled in `pbr/mesh_pipeline.v` | small |

### 2D (23 missing)

| Example | Category | What it needs | Size |
|---|---|---|---|
| `2d_viewport_to_world` | Plain port | `camera.viewport_to_world_2d`, `Viewport`, `FixedUpdate`, `Gizmos.circle_2d` / `rect_2d`, `ColorMaterial` | medium |
| `bloom_2d` | Small engine addition | Same missing `Bloom` fields as `bloom_3d`. The bloom hook is not gated on 3D views and needs an `Hdr` camera; unconfirmed that bloom has run on a `Camera2d` | medium |
| `cpu_draw` | Plain port | `Image.new_fill`, `Image.set_color_at` (RGBA8 formats only, which is what the example uses), `Sprite` from an image handle | small |
| `dynamic_mip_generation` | Missing feature | GPU mipmap generation (`MipGenerationJobs`, `MipGenerationPipelines`, `MipGenerationPhaseId`): no equivalent in `pkg/` (`image/mipmaps.v` is CPU-side). The example also writes a render-world node against wgpu | large |
| `mesh2d_alpha_mode` | Plain port | `AlphaMode2d` (`opaque`, `mask`, `blend`), `ColorMaterial.texture`. Needs an image stand-in | small |
| `mesh2d_arcs` | Plain port | `CircularSector` / `CircularSegment` mesh builders with `CircularMeshUvMode`, `Bounded2d`, `Isometry2d`, 2D gizmos | small |
| `mesh2d_manual` | Not portable as written | The Bevy file is 828 lines of wgpu render-world code (custom pipeline, phase item, draw commands). Volery's counterparts are `examples/shader_advanced/custom_phase_item.v` and `specialized_mesh_pipeline.v` (3D). A 2D version would be a new example on Volery's render API, not a port; unconfirmed whether a custom 2D phase item is supported | large |
| `mesh2d_repeated_texture` | Plain port | `ColorMaterial.uv_transform` (`math.Affine2`), `ImageLoaderSettings` with a repeat `AddressMode`, `Text2d` | small |
| `mesh2d_vertex_color_texture` | Plain port | `ColorMaterial` multiplies vertex colours with the texture (per `sprite_render/README.md`) | small |
| `pixel_grid_snap` | Plain port | `RenderLayers`, `camera.render_target_image`, nearest default sampler, `Capsule2d`, `WindowResized`. Unconfirmed that a `Camera2d` has rendered to an image target (the 3D path is used by `render_to_texture`) | medium |
| `rotate_to_cursor` | Plain port | `Sprite`, `viewport_to_world_2d`, `Window.cursor_position`, `FixedUpdate` | small |
| `rotation` | Plain port | `Sprite`, keyboard input, `FixedUpdate`, UI text | medium |
| `sprite` | Plain port | `Sprite` with an image | small |
| `sprite_animation` | Plain port | `TextureAtlas`, `TextureAtlasLayout` `from_grid`, `time.Timer`, flips. Close to the existing `sprite_sheet` | small |
| `sprite_flipping` | Plain port | `Sprite.flip_x` / `flip_y` (already shown inside `sprites.v`) | small |
| `sprite_scale` | Plain port | `SpriteImageMode` `Scale` with all six `SpriteScalingMode` values, `Text2d`, `Anchor` | medium |
| `sprite_slice` | Plain port | `Sliced` with `TextureSlicer`, `BorderRect`, `SliceScaleMode` (already shown inside `sprites.v`) | small |
| `sprite_tile` | Plain port | `Tiled` image mode (already shown inside `sprites.v`) | small |
| `texture_atlas` | Small engine addition | `TextureAtlasBuilder.build` exists (padding, deterministic layout indices). Missing: `AssetServer.load_folder` / `LoadedFolder`, and `TextureAtlasSources` (handle to atlas index). A port that lists the files by hand and uses input order as the index avoids both | medium |
| `tilemap_chunk` | Plain port, different API | `sprite_render.TilemapChunk` is a sparse grid of `Tile{source, tint, flip_x, flip_y}` set through `set` / `remove`; Bevy's is a `TilemapChunkTileData` component over an array-texture tileset (`TileData::from_tileset_index`). The port follows Volery's API, and the draw path is not the same as Bevy's, which matters if it is used as a benchmark | small |
| `tilemap_chunk_orientation` | Small engine addition | `Tile` has flips only. Missing: the rotations of `TileOrientation` (`Rotate90`, `Rotate270`, `MirrorHRotate90`, `MirrorHRotate270`); the 180° cases can be made from two flips | small |
| `transparency_2d` | Plain port | `Sprite.color` alpha and z ordering | small |
| `wireframe_2d` | Plain port | `Wireframe2dPlugin`, `Wireframe2d`, `NoWireframe2d`, `Wireframe2dColor`, `Wireframe2dConfig{global, default_color}`, feathers radio buttons | medium |

## 3. Suggested first batch

Five plain ports that touch different parts of the renderer:

1. **`2d/tilemap_chunk`**: the 2D tile and sprite path with per-frame tile updates. Note the API difference above.
2. **`2d/pixel_grid_snap`**: 2D meshes and a sprite, two cameras, render layers and a 2D render-to-image. It also settles the unconfirmed `Camera2d` image target.
3. **`3d/spotlight`**: many spot lights with shadows over a field of cubes (light clustering and spot shadow maps).
4. **`3d/blend_modes`**: every `AlphaMode` in the transparent phase, with HDR and UI text.
5. **`3d/mesh_ray_cast`**: bloom and tonemapping, gizmos, and CPU mesh ray casts each frame.

Cheap follow-ups once those are in: `3d/fog`, `3d/shadow_caster_receiver`, `2d/mesh2d_arcs`,
`2d/sprite_scale`, and the one-screen ports (`parenting`, `orthographic`, `two_passes`,
`vertex_colors`, `transparency_3d`, `sprite`, `sprite_flipping`, `transparency_2d`).

The smallest engine additions that unlock more examples: the `Bloom` fields (two examples), tile
rotation (one), `SubCameraView` in the projection (one), atmospheric fog falloff (one).

## 4. Volery examples with no Bevy twin

| Example | Does a differently named Bevy example cover it? |
|---|---|
| `3d/environment_layers` | Partly: Bevy's `3d/skybox` (skybox) and `3d/pbr` (environment map on metallic spheres). No single twin |
| `3d/material_features` | No single twin. Its features are spread over Bevy's `3d/texture`, `3d/pbr`, `3d/parallax_mapping` and others; it is a switchable self-check |
| `3d/material_reload` | No. Nearest is `asset/hot_asset_reloading`; this one swaps a material's image and sampler in code |
| `3d/physical_material` | No. `3d/pbr` shows the same shading, but this compares pixels with a CPU BRDF; it is a test |
| `3d/render_window_reopen` | No. A Volery regression check for closing and reopening the window |
| `3d/standard_material` | Partly: `3d/transparency_3d` and `3d/blend_modes` show the alpha modes; neither switches the phase on a live entity |
| `2d/color_material` | Partly: `2d/mesh2d` and `2d/mesh2d_alpha_mode` |
| `2d/extended_material_2d` | No. Bevy has `ExtendedMaterial2d` but no example; the 3D analogue is `shader/extended_material` |
| `2d/sprites` | Yes, several at once: `2d/sprite_flipping`, `sprite_slice`, `sprite_tile`, `sprite_sheet` (atlas) and `wireframe_2d`, plus instancing |
