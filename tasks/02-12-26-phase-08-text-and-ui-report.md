# Phase 8 — Text and UI: report

Spec: [docs/phases/phase-08-text-and-ui.md](../docs/phases/phase-08-text-and-ui.md).
Plan and todo: [plan](01-12-26-phase-08-text-and-ui-plan.md),
[todo](01-12-26-phase-08-text-and-ui-todo.md). Closed 2026-12-02 on macOS (Metal).

## What landed

- **Text (`volery.pkg.text`)** on FreeType, HarfBuzz, SheenBidi and libunibreak
  (decision D6, vendored and bound in `internal/`). The Parley layer is V:
  itemizing, font selection and fallback, shaping into a pointer-free
  `ShapedParagraph`, line breaking, alignment, inline boxes, glyph atlases on
  `image.DynamicTextureAtlasBuilder`, text components and change detection.
  `Text2d` renders through the instanced sprite pipeline (`pkg/sprite_render`).
- **System fonts (optional T8l)**, opt-in with
  `TextPlugin{system_font_discovery: true}` as Bevy's cargo feature: installed
  families by name, generic families mapped to macOS defaults, and per-character
  fallback through CoreText (`internal/coretext`). macOS only.
- **Layout**: a file-by-file port of Taffy 0.14 (flexbox, block, leaf, grid,
  cache, rounding) in `pkg/ui/layout`. All 5,764 converted Taffy fixtures pass; 168
  are skipped for features Bevy does not enable (`FIXTURES.md`).
- **UI (`volery.pkg.ui`, `volery.pkg.ui_render`)**: `Node` mapping, the layout
  system with an implicit viewport grid per root, clipping, scrolling, z-order,
  `UiScale`, `UiTransform`, ghost nodes, UI `Text` with two-phase measure,
  `Hovered` / `Pressed` with a minimal hit test, and rendering of backgrounds,
  borders, per-corner radius, outlines, box shadows, gradients and images
  (sliced and tiled) in one sorted transparent phase.

## Gates

| Gate | Result |
|---|---|
| H1 — layout | Passed: 5,764 of 5,764 converted fixtures. |
| H2 — text | Passed: shaping tests on Latin, Arabic, Devanagari and CJK. |
| H3 — screenshots | Passed on Metal for the Phase 8 examples that were kept (below). GL and D3D11 are owed off-Mac (non-macOS todo). |
| H4 — checks | Passed on macOS: 248 of 248 tests (patched compiler), format and vet clean, the earlier gates green; example builds not run by the user's call (see the todo). |

Metal references committed: `ui/text`, `button`, `flex_layout`, `grid`,
`borders`, `box_shadow`, `gradients`, `overflow`, `scroll`, and
`generic_font_families` (the T8l check). [examples/EXAMPLES.md](../examples/EXAMPLES.md)
records how every example is tested.

## Not done, and where it went

| Item | Why | Now in |
|---|---|---|
| `2d/text2d` reference | Its build reached the 10 GB limit before the memory cuts; they report 4.7 GB since, unverified here. Skipped by the user's call; `check.vsh` skips its build (`build_skipped`). The systems are covered by `pkg/sprite_render/text2d_test.v`. | One build and run, then a reference; `examples/EXAMPLES.md` |
| `testbed/ui` | Deferred by the user to close the phase (Bevy's is 4,178 lines). | Phase 9 spec, T8 |
| `window/window_resizing`, `window/custom_cursor_image` | Deferred by the user (moved here from Phase 5). | Phase 9 spec, T8 |
| GL / D3D11 screenshots, Linux and Windows system fonts | Need another OS or backend. | [Non-macOS todo](30-11-26-non-macos-verification-todo.md) |

Differences from Bevy kept on purpose:

- `ui/box_shadow` replaces Bevy's Feathers settings panel (Feathers is Phase 9)
  with a text readout and keyboard controls; `BoxShadowSamples` is not ported.
- `ui/gradients` has the Oklab and linear RGB interpolation spaces (Bevy has eleven).

## Findings worth keeping

- **Collector and packed bytes (T8i-gc).** Queued commands packed component bytes
  back to back; a part after an odd-sized component put its pointers at
  misaligned addresses, which V's conservative collector does not scan, so it
  freed live arrays (box shadows vanished). Parts now start on 8-byte boundaries
  (`pkg/ecs/commands.v`). Any packed buffer holding V values must keep pointer
  alignment.
- **`ui/scroll`'s wide page is correct CSS.** Its 100-item, percent-width scroll
  list pushes its min-content (20,000 px) into the viewport grid's auto track;
  Chrome lays out the same HTML identically. `pkg/ui/layout/scroll_blowout_test.v`
  pins Chrome's sizes.
- **Apple system fonts FreeType cannot read.** CoreText's first fallback for CJK
  is a private `PingFangUI.ttc` FreeType rejects (error 2), so fallback walks
  CoreText's cascade list until a font opens.
- **Compiler name capture.** The pinned V compiler binds a local or field name to
  a same-named identifier in another module (a field `labels` broke
  `pkg/app`; a test variable `run` clashed with a function). Worked around by
  renaming; evidence for the compiler-patch review.
- **Build memory.** Before the compiler memory cuts (`097d412`, merged into this
  phase) UI examples built in 6–8 GB, 3D ones in about 5.4 GB, 2D sprite examples
  in 8.6–8.8 GB, and `text2d` hit the 10 GB limit. The cuts report `text2d` at
  4.7 GB; re-measuring is deferred (no compute on examples for now).
