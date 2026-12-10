# Example test status

How each example is tested, and why when it isn't. What the examples do is in
[README.md](README.md).

**Build memory figures are out of date.** They were measured 2026-12-02 on macOS
(Metal, 16 GB Mac) with the pinned patched compiler and its 10 GB limit, *before*
the compiler memory cuts (commit `097d412`: marker interfaces, unchained generic
calls) were merged. Those cuts lower every render build: the commit reports
`2d/sprites` 7.3 → 3.2 GB, `window/clear_color` 4.0 → 2.2 GB and `2d/text2d` from
over the limit to 4.7 GB, and `2d/2d_shapes` now measures 3.1 GB. Read the figures
below as upper bounds until they are measured again; nothing else here changed.

| Status | Meaning |
|---|---|
| **screenshot** | `v run tools/screenshots.vsh` runs it with `ci/<name>.ron` and compares the frame with `ci/reference/<name>.png` (Metal). |
| **ran** | Ran by hand and exited 0 (headless, or a scripted session in a window). Until 2026-12-02 `tools/check.vsh` ran these on every check; it no longer runs examples. |
| **self-check** | Builds, runs and exits 0 on its own, checking its own output (pixels read back, values printed). Not in an automated list: run by hand. |
| **build** | Built by `tools/check.vsh` when related to the changes; nothing checks what it does. |
| **not tested** | See the reason. |

Examples are not test cases. `tools/check.vsh` only *builds* the examples related to the changes: those whose own file, CI config or reference changed, and those of a changed engine package's feature (`examples/<package>/`, or its `feature_examples` entry). `VOLERY_CHECK_EXAMPLES=all` builds every one; `build_skipped` (the not-tested ones below) are never built. Package behaviour is tested by `v test`, rendered output by `tools/screenshots.vsh`.

## Not tested

| Example | Why | What it needs |
|---|---|---|
| `2d/text2d.v` | Before the memory cuts its build hit the 10 GB limit (it reached 10.7 GB). Commit `097d412` reports 4.7 GB since, but that has not been checked on this tree, and the example has never run, so it has no reference. `pkg/sprite_render/text2d_test.v` covers the systems. `tools/check.vsh` still skips its build (`build_skipped`). | One build and run to confirm, then drop it from `build_skipped` and add a Metal reference (Phase 8 T8e-shot). Deferred: no compute on examples for now. |

## Type-checked only (Phase 9 and 10)

Phase 9 and 10 examples are written to follow Bevy and checked with `v -check`
(parser and checker, about 1.5 GB), not built or run, unless the plan lists them
for a screenshot. Behaviour is tested in the packages.

| Example | Notes |
|---|---|
| `picking/sprite_picking.v` | Needs a real pointer. `pkg/sprite/picking_backend_test.v` covers the backend. |
| `picking/simple_picking.v` | Needs a real pointer. `pkg/picking` and `pkg/ui` tests cover the backends. |
| `ui/tab_navigation.v`, `ui/directional_navigation.v` | Need a keyboard and pointer. `pkg/input_focus` and `pkg/ui` tests cover navigation. |
| `window/window_resizing.v`, `window/custom_cursor_image.v` | Need a keyboard. `pkg/sdl/custom_cursor_test.v` covers the cursor image processing. |
| `testbed/ui.v` | Scenes for inspection; a screenshot per scene is possible with `VOLERY_UI_SCENE`, not taken. |
| `picking/mesh_picking.v` | Screenshot planned at the end of Phase 9 (T9m). `pkg/picking/mesh_picking_test.v` covers the ray cast. |

## Screenshot

| Example | Build memory | Notes |
|---|---|---|
| `2d/2d_shapes.v` | 3.1 (after the cuts) | |
| `2d/mesh2d.v` | under 10 GB | Also checks pixels itself. |
| `shader/animate_shader.v`, `fallback_image.v`, `shader_defs.v`, `shader_material.v` | under 10 GB | |
| `shader_advanced/custom_phase_item.v`, `custom_shader_instancing.v`, `custom_vertex_attribute.v`, `specialized_mesh_pipeline.v` | under 10 GB | |
| `window/clear_color.v`, `window/window_settings.v` | under 10 GB | Also **ran** with scripted input. |
| `ui/text.v`, `button.v`, `flex_layout.v`, `grid.v`, `borders.v`, `gradients.v`, `overflow.v`, `box_shadow.v` | 6–8 GB | Hover and press need a real pointer; only the startup frame is compared (`pkg/picking`, `pkg/ui` and `pkg/ui_widgets` tests cover picking, the UI backend and the button). Since Phase 9 T9b `button`, `gradients`, `overflow` and `scroll` use picking and the headless `Button` as Bevy 0.20 does. `box_shadow` replaces Bevy's Feathers settings panel with text and keys. |
| `picking/mesh_picking.v`, `ui/standard_widgets.v`, `ui/feathers_gallery.v`, `animation/morph_targets.v` | 3–7 GB | Phase 9 and 10 references (Metal), reviewed 2026-12-02; startup frames only (hover, press and drags need a real pointer). |
| `ui/scroll.v` | 8.1 GB | The page is 20,000 px wide, as Chrome lays out the same CSS (`pkg/ui/layout/scroll_blowout_test.v`), so three of the four columns are off-screen. Scrolling needs a real mouse wheel. |
| `ui/generic_font_families.v` | 6.4 GB | Uses installed fonts (system font discovery, macOS only); the reference depends on the fonts of the macOS version that made it. |

## Ran (until 2026-12-02, by `check.vsh`)

Headless (print and exit): `hello_world.v`, `app/headless.v`, `app/plugin.v`, `app/plugin_group.v`, `app/settings.v`, `asset/custom_asset.v`, `audio/audio.v` (offline render; `VOLERY_AUDIO_DEVICE=1` for a real device), `async_tasks/async_compute.v`, `app/log_layers.v`, every `diagnostics/` example, `dev_tools/schedule_data.v`, every `ecs/` example, every `reflection/` example, every `state/` example, every `timing/` example.

Scripted window input: `app/drag_and_drop.v`, every `input/` example, `window/clear_color.v`, `window/window_settings.v`.

## Self-check (run by hand)

All of these built under the limit and exited 0 on 2026-12-02 (before the memory cuts). Peak compiler memory in GB, from that run:

| Example | Build memory | Notes |
|---|---|---|
| `3d/solari.v` | — | Phase 14 T14g, 2026-12-05: Solari's pathtracer, 48 accumulated frames; checks lit and coloured pixels. Recipe in `ci/pending/` for review (the noise pattern depends on the frame count). |
| `shader_advanced/mesh_shader_intro.v` | — | Phase 14 T14e, 2026-12-05: Metal mesh shaders; checks the red (1, 0, 0) and green (0, 1, 0) cubes at frame 150. Recipe in `ci/pending/` for review. |
| `no_std/library.v` | — | Phase 14 T14c, 2026-12-05: exits 0 built normally and with `-freestanding` (macOS); Linux `-freestanding` in the CI `checks` job. |
| `2d/color_material.v` | 8.6 | Checks captured colours and alpha. |
| `2d/sprites.v` | 8.8 | Writes `build/phase6-sprites.png` for inspection. |
| `3d/environment_layers.v` | 5.4 | |
| `3d/material_features.v` | 5.5 | One case per run (`VOLERY_MATERIAL_FEATURE`); the default case was run. |
| `3d/material_reload.v` | 5.5 | |
| `3d/physical_material.v` | 5.4 | One case per run (`VOLERY_PHYSICAL_CASE`); the default case was run. |
| `3d/render_to_texture.v` | 4.5 | |
| `3d/render_window_reopen.v` | 4.7 | |
| `3d/shadow_biases.v` | 5.4 | Default light and case only; the `VOLERY_SHADOW_*` variants were not run. |
| `3d/skybox.v` | 5.3 | Default options only. |
| `3d/standard_material.v` | 5.4 | |
| `3d/tonemapping.v` | 5.4 | Without `VOLERY_BLOOM` / `VOLERY_FXAA`. |
| `3d/wireframe.v` | 5.6 | Nothing is compared: it ran, but its images are for inspection. |
| `gizmos/instanced_gizmos.v` | 4.7 | 2D camera (default). |
| `gizmos/light_gizmos.v` | 4.3 | |
| `gltf/load_gltf.v` | 7.5 | `Triangle` fixture (default). |
| `testbed/3d.v` | 5.4 | Every scene; `VOLERY_TESTBED_SCENE=WhiteFurnaces` checks the furnaces alone. |
| `app/skeleton.v` | 2.3 | Layout check; prints. |
| `asset/hot_asset_reloading.v` | 1.4 | Edits a file and prints the reload. |
| `camera/free_camera_controller.v` | 4.6 | Exits on its own; driving the camera with a real mouse and keyboard still needs a person (non-macOS todo, "Still owed on macOS"). |
| `camera/pan_orbit_camera_cad.v` | 4.6 | Same as above. |
| `2d/extended_material_2d.v` | 1.4 (2026-12-03) | Checks red and black stripes across the quad. Passes on Metal and GL 4.1. |
| `2d/sprite.v` | — (2026-12-10) | Checks the image's 64 cells in the capture and the background around the sprite. Metal only so far. Recipe in `ci/pending/`. |
| `2d/sprite_animation.v` | — (2026-12-10) | Sends arrow-key messages itself; checks each sprite's frame order and timing, the captured frames, their sharp borders and the help text. Metal only so far. Recipe in `ci/pending/`. |
| `2d/sprite_flipping.v` | — (2026-12-10) | Checks the image's 64 cells at their mirrored places. Metal only so far. Recipe in `ci/pending/`. |
| `2d/sprite_scale.v` | — (2026-12-10) | Checks texture points and empty points of all 23 sprites against the scaling modes' definitions, and that each label drew. Metal only so far. Recipe in `ci/pending/`. |
| `2d/sprite_slice.v` | — (2026-12-10) | Checks corner sizes, side and centre colours and their repeat counts for all 12 sprites, and that each label drew. Metal only so far. Recipe in `ci/pending/`. |
| `2d/transparency_2d.v` | — (2026-12-10) | Checks ten points under one, two and three sprites against the blend computed from the image. Metal only so far. Recipe in `ci/pending/`. |
| `2d/rotation.v` | — (2026-12-10) | Sends arrow-key messages itself; checks the ship's turn, flight and stop at the level edge, the snapping and speed-limited enemies, and all five sprites' place and direction in the capture. Metal only so far. Recipe in `ci/pending/`. |
| `2d/rotate_to_cursor.v` | — (2026-12-10) | Sets the window's cursor position itself; checks the sprite's heading for three positions and the arrowhead's direction in three captures. Metal only so far. Recipe in `ci/pending/`. |
| `shader/shader_prepass.v` | 1.2 (2026-12-04) | Checks depth (cube nearer than the background), the floor's normal and that only the spinning cube moves. Passes on Metal and GL 4.1. |
| `shader/extended_material.v` | 1.0 (2026-12-03) | Checks that the sphere is black or magenta (red copied to blue, one quantization step). Passes on Metal and GL 4.1. |

## Not on macOS

Nothing here has been run on Linux or Windows, nor with the GL or D3D11
backends: see [the non-macOS todo](../tasks/30-11-26-non-macos-verification-todo.md).
