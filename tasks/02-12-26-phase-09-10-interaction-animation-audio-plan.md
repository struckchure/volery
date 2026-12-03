# Plan: Phases 9 and 10 — interaction, widgets, animation and audio

**Status: done on macOS (2026-12-03).** Reports: [Phase 9](03-12-26-phase-09-interaction-and-widgets-report.md), [Phase 10](03-12-26-phase-10-animation-and-audio-report.md). Decision 5 changed: morph deltas use storage buffers, as Bevy 0.20 does on desktop; gain changes step at rodio's polls (user, 2026-12-03).

Written 2026-12-02. Todo: [02-12-26-phase-09-10-interaction-animation-audio-todo.md](02-12-26-phase-09-10-interaction-animation-audio-todo.md).
Specs: [Phase 9](../docs/phases/phase-09-interaction-and-widgets.md),
[Phase 10](../docs/phases/phase-10-animation-and-audio.md). Start: `main` at `b9b690f`
(Phase 8 done on macOS). Bevy 0.20 source: `.ref/bevy/`.

## Decisions (settled 2026-12-02)

The user's rule: follow how Bevy does it, except where Bevy's choice comes from Rust.

| # | Question | Decision |
|---|---|---|
| 1 | How much of Feathers | What `feathers_gallery`, `feathers_counter` and `feathers_number_input` use. The gallery (1,287 lines) uses most controls, so this is close to the whole set; `virtual_keyboard` and `dialog` only if the gallery needs them. |
| 2 | `testbed/ui` | A subset of 4–6 scenes, the scene-switching shell as Bevy's (state per scene, next/previous keys): `Text`, `Grid`, `Borders`, `BoxShadow`, `Overflow`, `EditableText`. |
| 3 | Pointer events | Flat structs per event (`PointerOver`, `PointerClick`, `PointerDragStart` …), each with the shared pointer fields, not a generic `Pointer[E]` (Rust generic; generics drive compiler memory). Matches the roadmap. |
| 4 | Example gates I2, J2 | Behaviour is gated by `v test` (event order, bubbling, focus, widget state, graph evaluation, mixer statistics offline). Screenshots only where the picture is the point: `ui/widgets/standard_widgets`, `ui/widgets/feathers_gallery`, `picking/mesh_picking`, `animation/morph_targets` (fixed time). Other examples are built only when related to a change, never run as gates. |
| 5 | Deferrals | Keep what Bevy ships by default: transform gizmo and infinite grid (T9k, last), texture-based morph targets (Bevy's only path). Defer FLAC and MP3 (off by default in Bevy too) and streaming music. WAV via dr_wav behind `-d volery_wav`, as Bevy's `wav` feature. |
| 6 | Where to work | This Delta worktree. Submodules cloned from the main checkout's local clones where present (sokol, wuffs, stb, SPIR-V), the text libraries shallow from upstream, taffy skipped (fixture source only); `vendor/bin/sdl3` and `spirv` copied (not linked) from the main checkout, the rest built with `tools/deps.vsh`. |
| — | Accessibility | Already decided (spec §8 Q1): tree data and `AccessibleLabel` only; no AccessKit bridge. |
| — | Widgets | BSN is out of scope: each widget is a V constructor taking a `@[params]` struct (spec §7). |

## Approach

- **Order.** Phase 9 is the main track: picking → focus → headless widgets →
  `EditableText` → clipboard and a11y → Feathers → grid and gizmo → examples and
  report. Phase 10 audio (T10h–T10k) is light (`v test pkg/audio`, offline mixes),
  so it is interleaved between Phase 9's heavy builds. Animation (T10l–T10o) starts
  after Phase 9's widgets, when the UI track no longer holds the build slot.
- **One heavy build at a time.** Patched compiler: `VP=$(v run tools/bootstrap_v.vsh)`,
  `$VP -nocache test <dir>`. `v run tools/check.vsh` once per phase, at its end.
- **Picking** mirrors `bevy_picking`: input → `PointerLocation`/`PointerPress` state
  → backends write `PointerHits` messages → `HoverMap` / `PreviousHoverMap` →
  dispatch through Phase 3 observers with `@[volery.ecs.Propagate]`. Bevy 0.20
  bubbles `PointerEnter`; match it and test it. The UI backend replaces Phase 8's
  minimal hit test in `pkg/ui/interaction.v`; `Hovered` and `Pressed` are then
  driven by picking as in Bevy, keeping their Phase 8 tests.
- **New modules** (`pkg/<name>`, imported `volery.pkg.<name>`): `picking`,
  `input_focus`, `ui_widgets`, `feathers`, `a11y`, `clipboard`, `animation`.
  Mesh picking lives in `picking` as Bevy's `mesh_picking`. Infinite grid and
  transform gizmo go in `dev_tools`/`gizmos` as Bevy places them.
- **Audio** extends the first slice's mixer (D21): per-voice 5 ms gain ramps,
  pitch-changing linear resampling for `speed`, live sink controls through the
  command ring and atomics, then playback modes, `GlobalVolume`, spatial sinks.
- **Animation** follows D19: closed curve sum type plus `CustomCurve`, evaluators
  keyed by integers, graph as a stack machine over a cached post-order list,
  reflection paths resolved once. glTF parsing of skins and animations exists
  (`pkg/gltf/animation.v`); T10o wires it into clips and scenes.
- **Compiler traps** (from the user): rename locals/fields that collide with names
  in other modules; use typed pointers instead of deref copies of generic
  resources; packed byte buffers keep 8-byte alignment; every new SystemParam,
  QueryTerm or ComponentReference type gets its marker method (`pkg/ecs/README.md`).

## Verification

- Per task: `$VP -nocache test pkg/<module>` for the touched modules.
- Visual tasks: one live example and a screenshot where listed in decision 4.
- End of each phase: `v run tools/check.vsh` on macOS, then the report, roadmap
  "done", spec tasks ticked. Linux, Windows, GL and D3D11 are appended to
  [the non-macOS todo](30-11-26-non-macos-verification-todo.md).

## Risks

- Feathers size (the gallery uses nearly every control): land the theme and the
  counter first, then controls in gallery order.
- Build memory for widget-heavy examples (UI examples were 6–8 GB before the cuts).
- Text input needs IME and caret geometry from Phase 8 text layout; if layout lacks
  cursor queries, add them in `pkg/text` (our code), not upstream.
- Skinning on Metal through sokol: joint matrices as storage buffers; work around
  sokol gaps in our code (D14).
