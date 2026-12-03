# Todo: Phases 9 and 10 — interaction, widgets, animation and audio

Written 2026-12-02. [Plan and decisions](02-12-26-phase-09-10-interaction-animation-audio-plan.md).
Task ids: `T9x` for Phase 9; Phase 10 continues after the audio slice's `T10a`–`T10g`.
Tick each task here, in the plan and in the phase spec in the same commit.

## Setup

- [x] **T9-setup — worktree builds.** Done 2026-12-02: submodules checked out
  (plan decision 6), `deps.vsh --text --wuffs --stb-vorbis --spirv` built,
  `$VP -nocache test pkg/ui` 31 of 31 passed (peak 1.0 GB).

## Phase 9 — interaction and widgets (spec T1–T8)

- [x] **T9a — picking core.** `pkg/picking`: `PointerId`, `PointerLocation`,
  `PointerPress`, mouse and touch input, `PointerHits` messages, `HoverMap`,
  `Pickable`, `PickingSettings`, flat event structs (Over, Out, Enter, Leave,
  Press, Release, Click, Move, Cancel, Scroll, DragStart, Drag, DragEnd,
  DragEnter, DragOver, DragDrop, DragLeave) dispatched through observers and
  bubbling up `ChildOf`. Tests: event order, bubbling, `PointerEnter` bubbling as
  Bevy 0.20, drag sequence. (spec T1)
  Done 2026-12-02: `pkg/picking` (README lists the differences) and the ECS's
  `EventTraversal`. `$VP -nocache test pkg/picking`: 17 + 1 tests passed (peak
  1.3 GB); `pkg/ecs/observer_test.v` passed. `PointerEnter` bubbles as Bevy's
  code does; Bevy's own `enter_leave_events` counts assume it does not (README).
- [x] **T9b — UI backend.** Replaces the hit test in `pkg/ui/interaction.v`;
  `Hovered`/`Pressed` driven by picking; clipping and stack order respected.
  Done 2026-12-02: `pkg/ui/picking_backend.v` (`UiPickingPlugin`, added by
  `UiPlugin` as Bevy does; text spans picked), `ComputedNode.contains_point`
  with rounded corners, `interaction_states.v` (Bevy's states; `Hovered` now
  `picking.Hovered`). `Pressed` is set by the headless `Button`, so
  `pkg/ui_widgets` started here with `ButtonPlugin` (part of T9f).
  `ui/button`, `gradients`, `overflow` and `scroll` follow Bevy 0.20 (picking,
  `Button` + `Activate`, `HoverMap` for scrolling); each passes `v -check`
  (about 1.4 GB), not built or run. Tests: `pkg/ui` 31 of 31,
  `pkg/ui_render` 1 of 1, `pkg/ui_widgets` 4 of 4.
- [x] **T9c — sprite backend**; `picking/simple_picking`, `picking/sprite_picking`.
  Done 2026-12-02: `pkg/sprite/picking_backend.v` (`SpritePickingPlugin`),
  `image.Image.pixel_alpha`; 7 of 7 tests (Bevy's five
  `compute_pixel_space_point` tests, blocking and depth, alpha threshold).
  `picking/sprite_picking` written (generated images), `v -check` only.
  `simple_picking` needs mesh picking: moved to T9d.
- [x] **T9d — mesh backend** (ray cast with bounding-box pre-pass, `MeshPickingPlugin`);
  `picking/mesh_picking` (screenshot).
  Done 2026-12-02: `pkg/picking/mesh_picking.v`; 13 of 13 tests (Bevy's ten ray
  cast tests and three of ours). `picking/mesh_picking` and
  `picking/simple_picking` written, `v -check` only; the mesh_picking
  screenshot is taken with the phase's screenshots in T9m.
- [x] **T9e — input focus.** `InputFocus`, `InputFocusVisible`, focus gained/lost,
  autofocus, `TabIndex`/`TabGroup`, directional navigation (map and automatic
  neighbours); `ui/widgets/tab_navigation`, `ui/navigation/directional_navigation`. (spec T2)
  Done 2026-12-02: `pkg/input_focus` (focus, `FocusedInput`, `AcquireFocus`,
  gained/lost, autofocus, tab and directional navigation, pointer focus),
  `ui.AutoDirectionalNavigation`; the button activates on Enter and Space.
  ECS: an event with `EventTraversal` propagates without `@[Propagate]`
  (generic events' attributes are invisible to V). Tests: `pkg/input_focus`
  9 + 11, `pkg/ui/widget_text_test.v` 6, `pkg/ui_widgets` 5. Both examples
  pass `v -check`.
- [x] **T9f — headless widgets** (`pkg/ui_widgets`): button, checkbox, radio group,
  slider, scrollbar, menu, tabs; `ui/widgets/standard_widgets` (screenshot). (spec T3)
  Done 2026-12-02 (agent, reviewed): all eleven headless widgets (checkbox, radio, slider, scrollbar, scroll area, popover, menu, tabs, list, dialog, modal) and `ui/standard_widgets`; Bevy's tests ported where they exist, 53 widget tests; differences in `pkg/ui_widgets/README.md`. Fixed with it: `HandleTabNavigation` took exclusive world access next to `Commands` (B0002 on any key reaching the window); new App-level Tab test. Open: scrollbar thumbs (no `ui.Node`) are not drawn or picked: `pkg/ui` walks `Node`, Bevy walks `ComputedNode`.
- [x] **T9g — `EditableText`**: caret, selection, editing keys, IME, clipboard
  copy/paste. (spec T4)
  Done 2026-12-02 (agent, reviewed): Parley's `PlainEditor`, cursor and selection on Volery's layout, Bevy's `EditableText`, `TextEdit`, viewport scrolling (`pkg/text`, README), UI layout of editable text with caret, selection and preedit drawing (`pkg/ui/text_input_layout.v`, `pkg/ui_render/quads/editable_text.v`), and the `TextInput` widget. Tests: `pkg/text` 9 files (editor 12, scroll 25, editing 11), `text_input_layout` 1, `editable_text` quads, `text_input` 9.
- [x] **T9h — clipboard** (`pkg/clipboard`, SDL3 text and image). (spec T6)
  Done 2026-12-02: `pkg/clipboard` on SDL3 (allowlist: `clipboard` may import
  `volery.internal.sdl3`), clipboard data by MIME type in `internal/sdl3`;
  3 of 3 tests, including SDL text and PNG image round trips (dummy video).
- [x] **T9i — a11y**: `AccessibleLabel`, accessibility tree data. (spec T6)
  Done 2026-12-02: `pkg/a11y` (node data, resources, `build_tree`),
  `pkg/ui/accessibility.v` (`AccessibleLabel`, `Label`, image and label roles,
  bounds and transforms, interaction-state observers; `UiPlugin` adds it).
  Tests: `pkg/a11y` 2, `pkg/ui/accessibility_test.v` 2.
- [x] **T9j — Feathers**: theme and semantic tokens, then controls in gallery order;
  `feathers_counter`, `feathers_number_input`, `feathers_gallery` (screenshot). (spec T5)
  Done 2026-12-02 (agent, reviewed): `pkg/feathers` with every control the
  three examples use (all but `virtual_keyboard`), tokens and the dark theme
  generated from Bevy's, fonts and icons in `assets/feathers`; supporting
  pieces: `app.HierarchyPropagatePlugin` (Bevy's, 17 tests), UI materials
  (`quads.UiMaterialPlugin`, `MaterialNode`), feathers shaders, `ComputedNode`
  nodes without `Node` stacked and drawn (scrollbar thumbs). Widgets are
  constructors returning `EntityCommands` with `?Contents` children (not the
  spec's `ChildSpawner` callback: it cannot reach `Commands`). Tests:
  `pkg/feathers` 20 files, `pkg/app` 6, `pkg/ui` 34, `pkg/ui_render` 4. All
  three examples build (6.5–7.4 GB footprint); none run yet. Open: HSL/Okhsl
  hue sliders draw red→cyan (no HSL gradient space in UI); no screen check yet.
- [x] **T9k — infinite grid and transform gizmo**; `gizmos/transform_gizmo`. (spec T7)
  Done 2026-12-02 (agent, reviewed): `pkg/dev_tools/infinite_grid` (Bevy's
  grid, shader ported to GLSL in `shaders/dev_tools/`, drawn first in the
  transparent 3D phase), `pkg/gizmos/transform_gizmo` (Bevy's cursor and mouse
  hit tests, drag math split out for tests), `pkg/gizmos_render/transform_gizmo_render`,
  `gizmos/transform_gizmo` (keys and a label replace Bevy's Feathers controls).
  Tests: 9 + 21 + 4; `pkg/render` 16 of 16 after the added
  `TrackedRenderPass.clear_bindings()`. The example builds (2.6 GB) after a
  fix in `pkg/render/render_asset.v` (compiler name capture of the `log`
  constant in a generic); the agent's one Metal run showed grid and gizmo.
  Found: `-check` crashes in the compiler's transform pass for examples that
  import `ui_widgets`, but the builds succeed (`ui/button` 2.9 GB).
- [x] **T9l — moved examples**: `testbed/ui` subset (Text, Grid, Borders, BoxShadow,
  Overflow, EditableText), `window/window_resizing`, `window/custom_cursor_image`. (spec T8)
  2026-12-02: `window/window_resizing` and `window/custom_cursor_image` written
  (`v -check`); custom cursor images now work as in Bevy:
  `window.CustomCursorImage` takes an image handle, atlas, flips, rect and
  hotspot, `image.TextureAtlas` exists (Bevy's place), and `pkg/sdl` cuts,
  flips and caches the cursor (`custom_cursor.v`, 4 tests). `testbed/ui`
  written with Grid, Borders, BoxShadow, TextWrap (for Bevy's asset-heavy Text)
  and Overflow (`v -check`); EditableText scene added after T9g (built, 4.6 GB).
- [x] **T9m — checks and report**: `v run tools/check.vsh` green on macOS, report,
  `examples/EXAMPLES.md`, roadmap Phase 9 "done", non-macOS todo appended.
  Done 2026-12-03: [report](03-12-26-phase-09-interaction-and-widgets-report.md);
  checks green on macOS in pieces (see the report); screenshot references for
  `mesh_picking`, `standard_widgets`, `feathers_gallery`, `morph_targets`.

## Phase 10 — animation and audio

Audio (interleaved with Phase 9):

- [x] **T10h — live sink controls**: volume, speed (pitch-changing resampling),
  pause, mute, seek; 5 ms gain ramps; read-back through atomics. (spec T1)
  Done 2026-12-02 (agent, reviewed): live controls on the mixer (gain, speed as resampling, pause, seek, played position through atomics); `AudioSink`/`SpatialAudioSink` with Bevy's `AudioSinkPlayback` surface, applied once a frame; gains ramp over 5 ms (README). `controls_test` 14.
- [x] **T10i — playback modes and global volume**: Loop, Despawn, Remove,
  `GlobalVolume`; `audio/audio_control`, `audio/pitch`. (spec T3)
  Done 2026-12-02 (agent, reviewed): Loop/Despawn/Remove, all `PlaybackSettings` fields, start-only `GlobalVolume`, `Volume` helpers, `Pitch`; `audio/audio_control` and `audio/pitch` (`v -check`). `modes_test` 15.
- [x] **T10j — spatial audio**: `SpatialListener`, `SpatialAudioSink`,
  `DefaultSpatialScale`, two-ear inverse-square gains; `audio/spatial_audio_3d`;
  offline statistics tests. (spec T3)
  Done 2026-12-02 (agent, reviewed): `SpatialListener`, `SpatialAudioSink`, `SpatialScale`/`DefaultSpatialScale`, rodio 0.22.2's exact ear formula; `audio/spatial_audio_3d` without the 3D scene (`v -check`). `spatial_test` 7. Downmix settled 2026-12-02: a stereo clip is summed to mono, as rodio does (user decision, `bac0310`).
- [x] **T10k — WAV** via dr_wav behind `-d volery_wav`. FLAC, MP3 and streaming
  deferred. (spec T2)

Animation (after T9f):
  Done 2026-12-02 (agent, reviewed): dr_wav v0.14.6 vendored (`vendor/dr_libs`, tag `wav-0.14.6`), `internal/dr_wav`, `deps.vsh --dr-wav`, `-d volery_wav` loader, generated `sine440.wav`. `wav_test` 2 (with the flag 1), `internal/dr_wav` 1.
- [x] **T10l — curves, clips, player**: D19 curve set, `AnimationTargetId`,
  `AnimatedField`, `AnimationPlayer` (play, pause, seek, speed, repeat);
  `animation/animated_transform`, `animation/eased_motion`. (spec T4)
  Done 2026-12-02 (agent, reviewed): `pkg/animation`: one `AnimValue` kind, D19 curve sum type plus a `CustomCurve` wrapper for any `curve.Curve[V]`, `animated_field[C, V]` with compile-time field offsets, `AnimationTargetId` (Bevy's UUID scheme), clips, `ActiveAnimation`, `AnimationPlayer`, integer-keyed evaluators; `animated_transform`, `eased_motion`.
- [x] **T10m — graph, transitions, masks, events**; `animation/animation_graph`,
  `animation/animation_events`. (spec T5)
  Done 2026-12-02 (agent, reviewed): flat `AnimationGraph` (clip, blend, additive, 64 mask groups, Bevy's threading), `AnimationTransitions`, events through observers, `.animgraph.ron` loading (parses Bevy's Fox graph); `animation_graph`, `animation_events`. `pkg/animation` 4 files, 39 tests (Bevy's event, target id, sampling, rot2 and subgraph tests ported).
- [x] **T10n — skinning and morph targets** (render side, culling bounds);
  `animation/custom_skinned_mesh`. (spec T6)
  Done 2026-12-02 (agent, reviewed): `SkinnedMesh`, inverse bindposes, `MorphWeights`/`MeshMorphWeights`, joint matrices and morph weights in per-frame storage buffers (views 17–19), skinned bounds; skinning/morph shaders ported to GLSL; `custom_skinned_mesh`. Morph deltas use storage buffers, not textures: Bevy 0.20 uses textures only on uniform-buffer platforms (plan decision corrected). Open: skinning in prepass/shadows, the GL 4.1 path, previous-frame joints for motion vectors.
- [x] **T10o — glTF skins, animations, morphs** wired into clips and scenes;
  `animation/animated_mesh`, `animation/morph_targets` (screenshot). (spec T7)
  Done 2026-12-02 (agent, reviewed): glTF morph targets and names, animations to clips (LINEAR, STEP, CUBICSPLINE; weights as wide curves), `AnimationPlayer`/`AnimationTargetId`/`AnimatedBy`/`SkinnedMesh`/`MorphWeights` spawned as Bevy's loader does; generated CC0 fixtures in `assets/fixtures/animation/`; `animated_mesh`, `morph_targets` (built 3.65 GB footprint, run once with `ci/pending/morph_targets.ron`; screenshot shows the morph). Tests: gltf 6, gltf_scene 6, mesh 5, pbr 20, render 16.
- [x] **T10p — checks and report**: `v run tools/check.vsh` green on macOS, report,
  roadmap Phase 10 "done", non-macOS todo appended. (spec T8)
  Done 2026-12-03: [report](03-12-26-phase-10-animation-and-audio-report.md);
  gain changes now step at rodio's polls (user decision, `fdba401`).
