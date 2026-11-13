# Phase 9 — Interaction and widgets

> **Status:** draft · 2026-11-13 · Mohammed. Builds on Phases 6, 7, 8.
> **Roadmap:** [Phase 9](../../roadmap.md#phase-9--interaction-and-widgets) · **Decisions exercised:** D2 (SDL3 clipboard), D10 (code-first constructors instead of BSN)
> **Bevy reference:** `docs/bevy/07-2d-ui-text.md` (picking, input_focus, widgets, feathers), `08-math-media-platform.md` §11 (clipboard)
> **Upstream sources:** `.ref/bevy/crates/bevy_picking`, `bevy_input_focus`, `bevy_ui_widgets`, `bevy_feathers`, `bevy_a11y`, `bevy_clipboard`, `examples/picking`, `examples/ui/widgets`, `examples/ui/navigation`

## 1. Goal

Pointer and keyboard interaction across 2D, 3D and UI (picking with observer events, focus and navigation), Bevy's headless widgets and the Feathers styled widget set, clipboard and accessibility labels.

## 2. Scope

| Module | What |
|---|---|
| `picking` | Pointer abstraction (mouse, touch, custom), `PointerId`, `PointerLocation`; hit backends for meshes (ray cast against `Mesh3d` triangles with AABB pre-pass), sprites and UI; hover map; observer events (`Pointer<Over>`, `Out`, `Press`, `Release`, `Click`, `Move`, `DragStart`, `Drag`, `DragEnd`, `DragEnter`, `DragOver`, `DragDrop`, `DragLeave`, `Scroll`) as flat structs bubbling up `ChildOf`; `Pickable`; `PickingSettings`. Bevy 0.20 bubbles `PointerEnter` to parents despite its comments; match and record |
| `input_focus` | `InputFocus`, `InputFocusVisible`, tab navigation (`TabIndex`, `TabGroup`), directional navigation (`DirectionalNavigationMap`, automatic neighbours) |
| `ui.widgets` | Headless widgets: button, checkbox, radio group, slider, scrollbar, menu, tabs; `EditableText` text input (cursor, selection, IME from Phase 5) |
| `feathers` | Styled widgets and themes (semantic tokens), colour input, list view, dropdown, lazy menu, scrubbable number input; each widget a V constructor taking a `@[params]` struct (Bevy writes them in BSN, out of scope) |
| `a11y` | `AccessibleLabel`, accessibility tree data; platform bridge per §8 Q1 |
| `clipboard` | Text and image clipboard through SDL3 (`volery.sdl`) |
| dev tools | Infinite grid; interactive transform gizmo (uses `StandardMaterial`) |

## 3. Design

- Picking runs Bevy's pipeline: input → pointer state → backends write `PointerHits` messages → hover map → event dispatch through Phase 3 observers with propagation (`@[volery.ecs.Propagate]`).
- Widgets are entities with components and observers, created by functions: `widgets.button(mut commands, ButtonProps{…}, fn (mut c ChildSpawner) {…})`. Feathers widgets add theme tokens resolved by a theme resource.
- Text input reuses Phase 8 text layout for caret and selection geometry.

## 4. Dependencies

Phases 6, 7 (mesh picking, transform gizmo), 8 (UI, text), 5 (input, IME, SDL clipboard).

## 5. Tasks

- [ ] **T1 — picking core and backends** (mesh, sprite, UI); `picking/simple_picking`, `mesh_picking`, `sprite_picking`.
- [ ] **T2 — input focus and navigation**; `ui/navigation/directional_navigation`, `ui/widgets/tab_navigation`.
- [ ] **T3 — headless widgets**; `ui/widgets/standard_widgets`.
- [ ] **T4 — EditableText.**
- [ ] **T5 — feathers**; `feathers_gallery`, `feathers_counter`, `feathers_number_input`.
- [ ] **T6 — clipboard, a11y labels.**
- [ ] **T7 — infinite grid, transform gizmo**; `gizmos/transform_gizmo`.
- [ ] **T8 — report.**

## 6. Acceptance

| Gate | Passes when |
|---|---|
| I1 — features | §2 implemented with core tests (picking event order, bubbling, focus navigation) |
| I2 — examples | Examples below run under scripted input and match screenshots |
| I3 — checks | `tools/check.vsh` green |

Examples: `picking/mesh_picking`, `picking/sprite_picking`, `picking/simple_picking`, `ui/navigation/directional_navigation`, `ui/widgets/tab_navigation`, `ui/widgets/standard_widgets`, `ui/widgets/feathers_gallery`, `ui/widgets/feathers_counter`, `ui/widgets/feathers_number_input`.

## 7. Rust-shaped designs replaced

| Bevy | V |
|---|---|
| BSN widget definitions | Constructor functions with `@[params]` structs |
| `Pointer<E>` generic events | Generic event structs (`ecs.On[Pointer[Click]]`) or flat structs per event |

## 8. Open questions and risks

1. **Accessibility bridge.** Bevy uses AccessKit (Rust, with a C API). Options: (a) build only the accessibility tree data in Phase 9 and defer the platform bridge (no screen reader yet); (b) bind AccessKit's C API (new C dependency, needs approval); (c) write pure-V platform bridges (macOS NSAccessibility needs Objective-C runtime calls). Recommended: (a).
2. Risk: Feathers is large and evolving; budget the gallery first, other widgets after.
