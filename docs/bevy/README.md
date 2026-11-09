# Bevy 0.20.1 code-level reference

Notes from reading Bevy's source, written to guide Volery's phase specs. Each note covers what Bevy does (with `crates/...:line` references), which parts exist only because of Rust and what V uses instead, where V can do it faster or simpler, behaviour we must match, and where `spec.md` is wrong.

**Source:** a read-only shallow checkout of Bevy `v0.20.1` (`a0577b5`) at `.ref/bevy` (git-ignored). To recreate it:

```sh
git clone --depth 1 --branch v0.20.1 https://github.com/bevyengine/bevy.git .ref/bevy
```

Upstream sokol is checked out the same way at `.ref/sokol` (`f3a4229`, 2026-11-08) for D3. Notes 05 and 06 describe V's bundled 2024 sokol; where they call something a sokol gap, check the D3 notes in `roadmap.md` first, since upstream closes several of them.

V claims marked "verified" were tested with small programs on V 0.5.2. Claims marked "(unverified)" were not. `_release-content/` material in Bevy may describe changes after 0.20; the notes say when they use it.

| Note | Bevy crates | Roadmap phases | Decisions it informed |
|---|---|---|---|
| [01 — ECS data model](01-ecs-data-model.md) | `bevy_ecs` (storage, entities, components, archetypes, bundles, change detection, queries, world), `bevy_ptr` | 0, 2, 3 | D1, D7, D9, D10, D13 |
| [02 — ECS systems and scheduling](02-ecs-systems-scheduling.md) | `bevy_ecs` (systems, params, commands, schedules, executors, observers, messages, relationships, errors) | 0, 2, 3 | D1, D7, D8, D12 |
| [03 — App and runtime](03-app-runtime.md) | `bevy_app`, `bevy_extract`, `bevy_state`, `bevy_time`, `bevy_transform`, `bevy_tasks`, `bevy_platform`, `bevy_utils`, `bevy_log`, `bevy_diagnostic`, `bevy_settings`, `bevy_internal` | 1, 2, 3 | D4, D8, D12, D13 |
| [04 — Reflection, assets, scenes](04-reflect-assets-scenes.md) | `bevy_reflect`, `bevy_asset`, `bevy_image`, `bevy_scene`, `bevy_world_serialization`, `bevy_remote`, `bevy_settings` | 4, 13 | D11, D12, D13 |
| [05 — Render core](05-render-core.md) | `bevy_render`, `bevy_extract`, `bevy_shader`, `bevy_material`, `bevy_camera`, `bevy_core_pipeline`, `bevy_mesh`, `bevy_shape` | 5 | D3, D5 |
| [06 — PBR, lighting, effects](06-pbr-lighting-effects.md) | `bevy_pbr`, `bevy_light`, `bevy_post_process`, `bevy_anti_alias`, `bevy_solari`, `bevy_gizmos_render` | 7, 11, 14 | D14–D18 |
| [07 — 2D, UI, text](07-2d-ui-text.md) | `bevy_sprite`, `bevy_sprite_render`, `bevy_text`, `bevy_ui`, `bevy_ui_render`, `bevy_ui_widgets`, `bevy_feathers`, `bevy_gizmos`, `bevy_picking`, `bevy_input_focus`, `bevy_a11y` | 6, 8, 9 | D6 |
| [08 — Maths, media, platform](08-math-media-platform.md) | `bevy_math`, `bevy_shape`, `bevy_curve`, `bevy_color`, `bevy_animation`, `bevy_audio`, `bevy_gltf`, `bevy_input`, `bevy_window`, `bevy_winit`, `bevy_gilrs`, `bevy_clipboard`, `bevy_camera_controller`, `bevy_dev_tools`, `bevy_android` | 1, 5, 10, 12 | D2, D19–D21 |

The roadmap's [Spec errata](../../roadmap.md#spec-errata-found-by-the-bevy-scan) table collects the places where these notes contradict `spec.md`.
