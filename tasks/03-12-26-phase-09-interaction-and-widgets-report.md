# Phase 9 — Interaction and widgets: report

Spec: [docs/phases/phase-09-interaction-and-widgets.md](../docs/phases/phase-09-interaction-and-widgets.md).
Plan and todo (shared with Phase 10): [plan](02-12-26-phase-09-10-interaction-animation-audio-plan.md),
[todo](02-12-26-phase-09-10-interaction-animation-audio-todo.md). Done 2026-12-03 on macOS (Metal).

## What landed

- **Picking (`volery.pkg.picking`)**: pointers (mouse, touch, custom),
  `PointerInput`, `HoverMap`, `Pickable`, `PickingSettings`, and the 17 flat
  pointer events (Over, Out, Enter, Leave, Press, Release, Click, Move, Cancel,
  Scroll, DragStart, Drag, DragEnd, DragEnter, DragOver, DragDrop, DragLeave)
  sent through observers and bubbling up `ChildOf`. The ECS gained
  `EventTraversal`: an event follows its own route and its entity field is
  updated as it moves (Bevy's `set_event_target`). Backends: UI
  (`ui.UiPickingPlugin`, rounded corners and clipping respected), sprites
  (`sprite.SpritePickingPlugin`, alpha threshold), meshes
  (`picking.MeshPickingPlugin`, ray cast with a bounding-box pre-pass).
- **Focus (`volery.pkg.input_focus`)**: `InputFocus`, `InputFocusVisible`,
  gained/lost events, autofocus, `TabIndex`/`TabGroup`, directional navigation
  (map and automatic neighbours, `ui.AutoDirectionalNavigation`), pointer focus.
- **Headless widgets (`volery.pkg.ui_widgets`)**: button, checkbox, radio
  group, slider, scrollbar, scroll area, popover, menu, tabs, list, dialog,
  modal, and `TextInput`, with Bevy's interaction states (`Pressed`,
  `InteractionDisabled`, `Checkable`, `Checked`, `Selectable`, `Selected`).
- **`EditableText`**: Parley's `PlainEditor` ported to V in `pkg/text` (cursor,
  selection, editing keys, IME preedit, viewport scrolling); UI layout and
  drawing of the caret, selection and preedit.
- **Feathers (`volery.pkg.feathers`)**: the theme and semantic tokens generated
  from Bevy's, fonts and icons, and every control the three Feathers examples
  use (all but `virtual_keyboard`). Supporting work: `app.HierarchyPropagatePlugin`
  and UI materials (`quads.UiMaterialPlugin`, `MaterialNode`).
- **Clipboard (`volery.pkg.clipboard`)** on SDL3: text and images by MIME type.
- **Accessibility (`volery.pkg.a11y`)**: node data and `build_tree`;
  `AccessibleLabel`, `Label`, roles, bounds and interaction states from UI.
- **Dev tools**: the infinite grid (`pkg/dev_tools/infinite_grid`) and the
  interactive transform gizmo (`pkg/gizmos/transform_gizmo` and its renderer).
- **Examples moved from Phase 8**: `testbed/ui` (Grid, Borders, BoxShadow,
  TextWrap, Overflow and EditableText scenes), `window/window_resizing`,
  `window/custom_cursor_image`. Custom cursor images now take Bevy's shape
  (`image.TextureAtlas`, flips, rect, hotspot).

## Gates

| Gate | Result |
|---|---|
| Tests | Passed with the patched compiler, per package as each task landed: picking, ui (34), ui_widgets, input_focus, text, ui_render (4), feathers (20), app (6), clipboard, a11y, sprite, render (16), sdl, window. |
| Screenshots | Metal references committed for `picking/mesh_picking`, `ui/standard_widgets` and `ui/feathers_gallery`. GL and D3D11 are owed off-Mac. |
| `tools/check.vsh` | Passed on macOS (Metal, patched compiler), in pieces: no single run fit the 2-hour background limit. Version, layout, shaders, imports, format and vet were green. The 89 examples related to the branch built after four fixes (`9044987`). All 88 test directories passed with `-W -nocache`, plus the no-assembly runs of `pkg/math` and `pkg/shape`, after `-W` fixes in `pkg/audio`, `pkg/picking`, `pkg/input_focus`, `pkg/ui`, `pkg/time` and the gizmo renderer. One job per core swapped this 16 GB Mac, so `check.vsh` now sizes `VJOBS` by memory (8 GB per job). |

## Not done, and where it went

| Item | Why | Now in |
|---|---|---|
| AccessKit platform adapter | The accessibility tree is built; publishing it to the OS (AccessKit's macOS, Windows and Linux adapters) is not bound. | Later phase |
| Feathers `virtual_keyboard` | No example in scope uses it. | Later phase |
| HSL and Okhsl hue sliders | UI gradients have no HSL interpolation space, so the hue track draws red→cyan instead of the full wheel. | Later phase (with more gradient spaces) |
| GL / D3D11 screenshots; clipboard and cursor checks on Linux and Windows | Need another OS or backend. | [Non-macOS todo](30-11-26-non-macos-verification-todo.md) |

Differences from Bevy kept on purpose (details in each package README):

- Feathers widgets are V constructor functions with a `@[params]` struct
  returning `EntityCommands`; children are passed as `?Contents`, not a
  `ChildSpawner` callback (a callback cannot reach `Commands`). Bevy writes them
  in BSN.
- `PointerEnter` bubbles to parents, as Bevy 0.20's code does; Bevy's own
  `enter_leave_events` test assumes it does not (`pkg/picking/README.md`).
- `gizmos/transform_gizmo` uses keys and a label instead of Bevy's Feathers
  controls.

## Findings worth keeping

- **UI layout is not ordered against transform propagation.** An ordering edge
  we had added (not Bevy's) closed a cycle in `PostUpdate` once Feathers added
  hierarchy propagation; removed (`05e83f4`).
- **Exclusive systems and other params.** A system with a mutable
  `WorldAccess` cannot also take `Commands`; `HandleTabNavigation` failed with
  B0002 on the first key press. A read-only `WorldAccess` outside `mut:` can.
- **Compiler (pinned V) workarounds**, evidence for the compiler-patch review:
  - `-check` panics in `transform_infix_struct_ops` for examples that import
    `ui_widgets`; full builds succeed, so build to verify.
  - A module constant (`log`) is captured by name inside generic functions;
    moved to a non-generic helper (`pkg/render/render_asset.v`).
  - Two types with the same name in different modules collide in generic
    queries (`EmitterItem` in `pkg/audio` and an example).
  - Assigning through a call result (`b.bg.get_mut().color = …`) is rejected;
    bind the `Mut` first.
- **Build memory**: `ui/button` 2.9 GB, `testbed/ui` 4.6 GB, Feathers examples
  6.5–7.4 GB, `gizmos/transform_gizmo` 2.6 GB.
