# Phase 8 — Text and UI · M5 (with Phase 6)

> **Status:** draft · 2026-11-13 · Mohammed. Builds on Phases 5 and 6.
> **Roadmap:** [Phase 8](../../roadmap.md#phase-8--text-and-ui--m5-with-phase-6) · **Milestone:** M5 2D game-capable · **Decisions exercised:** D6 (text shaping), D7
> **Bevy reference:** `docs/bevy/07-2d-ui-text.md`
> **Upstream sources:** `.ref/bevy/crates/bevy_text`, `bevy_ui`, `bevy_ui_render`, Taffy 0.14 (as Bevy pins it), `examples/ui`, `examples/2d/text2d.rs`

## 1. Goal

Text (`Text`, `Text2d`, spans, fonts, wrapping, alignment, bidi) and Bevy's `Node` UI: flexbox and grid layout, styling (backgrounds, borders, radius, shadows, gradients, outlines), images, scrolling, clipping, z-order and UI scaling, drawn through the render core.

## 2. Scope

| Module | What |
|---|---|
| `text` | Font assets (TrueType/OpenType incl. variable fonts), glyph rasterisation, shaping, bidi, line breaking, font fallback, `TextFont`, `TextColor`, `TextLayout` (justify, linebreak), `TextSpan` rich text, glyph atlases (dynamic texture atlas from Phase 4), `Text2d` (instanced sprite pipeline from Phase 6), `InlineBox` / `InlineImage`, `TextBounds`; system fonts opt-in |
| `ui` layout | Pure-V port of the Taffy 0.14 subset Bevy uses: flexbox, grid (numeric lines), block with margin collapse, leaf measure (text), caching, rounding; `Node` style mapping, `Val` (`Px`, `Percent`, `Vw`, `Vh`, `VMin`, `VMax`, `Em`, `Rem`, `Auto`), `FixedNode`, overflow and clipping, scroll position, `ZIndex` / `GlobalZIndex`, `UiScale`, `UiTransform`, ghost nodes, `UiTargetCamera` |
| `ui` visuals | `BackgroundColor`, `BorderColor`, `BorderRadius` (per corner, elliptical), `BoxShadow`, gradients (linear, radial, conic), `Outline`, `ImageNode` with slicing and tiling, debug overlay; `Hovered` / `Pressed` (0.20; no deprecated `Interaction`) |
| `ui_render` | One sorted phase by stack index, CPU clipping with rotation, rounded corners / borders / anti-aliasing in the shader, batching broken only by image changes |

**Out of scope:** picking backends and widgets (Phase 9), UI materials beyond the base `UiMaterial` path (later), `calc()`, float layout, named grid areas (not used by Bevy).

## 3. Design

- **Text stack: C libraries (§8 Q1, decided 2026-12-01).** FreeType, HarfBuzz, SheenBidi and libunibreak (D6), bound in `internal/`; the Parley layer (itemizing, fallback, line breaking, alignment, inline boxes) is V. The earlier pure-V proposal, kept for reference: a pure-V TrueType/OpenType reader and rasteriser (glyf + CFF outlines, variable-font `gvar`), a pure-V shaper covering GSUB/GPOS for Latin, Cyrillic, Greek, Arabic joining, Devanagari conjuncts and CJK, Unicode bidi (UAX #9) and line breaking (UAX #14) from the Unicode data files. That is a large amount of work; HarfBuzz parity on complex scripts is the risk.
- **Taffy port**: the algorithms are ported file by file (flexbox.rs, grid/*, block.rs, compute/leaf.rs, cache, rounding), verified against Taffy's generated fixture tests (converted once to V test tables).
- **UI rendering** follows `bevy_ui_render`: extracted nodes sorted by stack index into one transparent phase, quads with per-corner radius and border widths in instance data.

## 4. Dependencies

Phases 5, 6 (instanced sprite pipeline for `Text2d`), 4 (assets, atlases). C libraries: FreeType, HarfBuzz, SheenBidi, libunibreak (§8 Q1).

## 5. Tasks

- [x] **T1 — font reader and rasteriser** (or C bindings, per Q1); glyph atlas.
- [x] **T2 — shaping, bidi, line breaking**; script samples (Latin, Arabic, Devanagari, CJK).
- [x] **T3 — text layout and `Text2d`**; `2d/text2d`.
- [x] **T4 — Taffy port: flexbox, block, leaf, cache, rounding**; fixtures.
- [x] **T5 — Taffy port: grid**; fixtures.
- [x] **T6 — `Node` mapping, UI systems** (layout, clipping, scroll, z-order, scaling, transforms).
- [x] **T7 — UI rendering** (backgrounds, borders, radius, shadows, gradients, outlines, images).
- [x] **T8 — `Text` in UI**, `Hovered` / `Pressed`.
- [x] **T9 — examples and report**; examples moved from Phase 5 (`window/window_resizing`, `window/custom_cursor_image`). Closed 2026-12-02 ([report](../../tasks/02-12-26-phase-08-text-and-ui-report.md)): those two and `testbed/ui` moved to Phase 9; the `2d/text2d` reference waits on compile memory.

## 6. Acceptance

| Gate | Passes when |
|---|---|
| H1 — layout (exit) | All Taffy fixtures for the ported features pass |
| H2 — text (exit) | Shaping tests on Latin, Arabic, Devanagari and CJK samples pass |
| H3 — screenshots | Examples below match references on Metal, D3D11, GL |
| H4 — checks | `tools/check.vsh` green |

Examples: `ui/text/text`, `ui/layout/flex_layout`, `ui/layout/grid`, `ui/widgets/button`, `ui/styling/borders`, `ui/styling/box_shadow`, `ui/styling/gradients`, `ui/scroll_and_overflow/overflow`, `ui/scroll_and_overflow/scroll`, `2d/text2d`, `testbed/ui`.

## 7. Rust-shaped designs replaced

| Bevy | V |
|---|---|
| Parley + HarfRust + swash (Rust) | Per §8 Q1: pure-V font stack, or HarfBuzz/FreeType bindings |
| Taffy's trait-based tree (`LayoutPartialTree`) | A concrete node arena with index ids |
| `children![]` UI trees | Closures (`with_children`) and `@[params]` constructors (D10) |

## 8. Open questions and risks

1. ~~Text stack~~ **Decided 2026-12-01: C libraries (D6), option A of the Phase 8 plan**, reversing the 2026-11-13 choice after the 2026-11-15 rule allowing C libraries for the MVP. The 2026-11-13 decision was: pure V for the whole stack: font reading, rasterising, shaping, bidi and line breaking. D6's C libraries are dropped. Assembly is allowed in hot paths, such as rasterising and atlas blits, but only where it measures faster than V. Latin, Cyrillic, Greek and CJK come first; Arabic and Devanagari shaping follow in their own task.
2. Risk (high): Taffy port size (~11k lines in Rust); fixtures keep it honest.
