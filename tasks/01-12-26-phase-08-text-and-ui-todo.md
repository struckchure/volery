# Phase 8 — Text and UI: todo

Plan: [01-12-26-phase-08-text-and-ui-plan.md](01-12-26-phase-08-text-and-ui-plan.md). Tick each box in the commit that lands it.

## Decisions

- [x] Q1: text stack chosen by the user 2026-12-01: A, FreeType + HarfBuzz + SheenBidi + libunibreak. Recorded in the spec §8, roadmap D6 and the plan.
- [x] Q2–Q8: defaults recorded in the plan (Taffy V port with vendored XML fixtures; RGBA atlas; no subpixel bins; no dictionary segmentation; system fonts last and opt-in; `Hovered`/`Pressed`; Noto subsets for H2).

## Text track

- [x] T8a: vendor the text libraries (per Q1) as pinned submodules; `tools/deps.vsh` builds them; `internal/<lib>` bindings with focused tests; `vendor/README.md`, `docs/modules.md` allowlist. 2026-12-01 (macOS): FreeType 2.15.0, HarfBuzz 15.2.0, SheenBidi 3.0.0, libunibreak 8.0.1 as submodules; `deps.vsh --text` compiles them with `cc`/`c++` into static archives (no CMake, 38 s cold); bindings `internal/{freetype,harfbuzz,sheenbidi,unibreak}` (FreeType through a small flat-struct glue); focused tests pass, HarfBuzz output equal to `hb-shape`. Test font `assets/fonts/FiraMono-subset.ttf` (OFL, from Bevy). Linux/Windows builds owed.
- [x] T8b: `pkg/text` fonts: `Font` asset and loader, embedded default `FiraMono-subset.ttf`, collection with family and `asset_id:` alias, rebuild on removal, `FontSource` resolution and fallback over loaded fonts; port `font.rs` and `text.rs` tests (`FontSource` flatten, `FontSize::eval`). 2026-12-02 (macOS): font, collection, `FontSource` and `FontSize` tests ported and passing.
- [x] T8c: shaping and lines: itemize (bidi levels, scripts), font selection, shape into `ShapedParagraph`, `break_lines(width)`, `align`, `LineHeight`, `LetterSpacing`, `InlineBox`, underline/strikethrough metrics, `LineBreak` modes; H2 fixtures and tests (Latin, Arabic, Devanagari, CJK). 2026-12-02 (macOS): HarfBuzz shaping, SheenBidi itemizing, libunibreak breaking; Latin, Arabic, Devanagari and CJK tests pass on Noto subsets (H2). Newline clusters draw no glyph.
- [x] T8d: glyph atlas: dynamic atlas builder in `pkg/image`, `FontAtlasSet` keyed as Bevy, 2 px padding, page sizes `max(512, next_pow2(glyph + 4))`, `FontSmoothing::None` threshold and nearest sampler, GPU upload on growth; 1021 px regression test. 2026-12-02 (macOS): atlas tests pass, including the 1021 px regression.
- [x] T8e: text components and systems (`TextFont`, `TextColor`, `TextLayout`, `TextSpan`, `RemSize`, dirty detection, `ComputedTextBlock`, `TextLayoutInfo`), `Text2d` through `InstanceSprites`; `examples/2d/text2d.v` with a Metal screenshot reference. 2026-12-02 (macOS): components, systems and `Text2d` tests pass; the same pipeline draws UI text correctly on Metal (`ui/text`, T8j). Owed: the `text2d` Metal reference, since building it needs about 12 GB (render generics); see T8e-shot.
- [ ] T8e-shot: `examples/2d/text2d.v` Metal reference, once the compile-memory work (separate thread) brings sprite-rendering examples under the 10 GB compiler limit.

## Layout track

- [x] T8f: `tools/taffy_fixtures.vsh` (vendored Taffy `v0.14.0` XML → committed V tables, filtered); Taffy port: arena, style, flexbox, block with margin collapse, leaf, cache, rounding; flex, block, leaf, blockflex, contain fixtures pass. 2026-12-01 (macOS): `vendor/taffy` submodule (test data only); fixtures encoded as strings (big struct-literal tables made the C compiler slow); flex 2512, block 932, leaf 56, blockflex 44, contain 20 pass, 156 skipped (float, `flex-wrap: balance`); see `pkg/ui/layout/FIXTURES.md`. The grid algorithm lands here too, since style and dispatch reference it; its fixtures are T8g.
- [x] T8g: Taffy grid (numeric lines, `repeat`, `minmax`, `fit-content`, `fr`, dense flow); grid, blockgrid, gridflex fixtures pass (H1). 2026-12-02 (macOS): grid 2120, blockgrid 56, gridflex 24 pass; 12 skipped (named lines and template areas, which Bevy never sets). Track lists are parsed at run time from the string-encoded trees.
- [x] T8h: `pkg/ui`: `Node`/`Val` mapping, `UiSurface`, layout system, `ComputedNode`, stack and z-index, rotation-aware `CalculatedClip`, overflow and scroll, `UiScale`, `UiTransform`, ghost nodes, `FixedNode`, `UiTargetCamera`; port Bevy's layout tests (incl. margin collapse). 2026-12-02 (macOS): 37 of Bevy's layout, stack and ghost-node tests ported and passing (margin collapse, scroll position, `UiTransform`, rem sizes, target camera propagation, overflow clipping, fixed and ghost roots). UI systems are exclusive systems over component ids. `RemSize` lives in `pkg/ui` until the text track lands, then moves to `pkg/text` as in Bevy.
- [x] T8i: `pkg/ui_render`: sorted phase, CPU clipping, quad shader (radius, borders, AA), backgrounds, borders, outlines, box shadows, gradients, `ImageNode` slicing and tiling, debug overlay; batching broken only by image change. 2026-12-02 (macOS): 12 CPU tests (clipping incl. rotated and nested rects, stack-order extraction, shadows, gradients, sliced and tiled images, debug overlay, batching). GPU path run on Metal with a temporary probe: backgrounds, borders, per-corner radius, outlines and linear gradients draw correctly. Box shadows are extracted but their data is corrupted in a full app: see T8i-gc below. Layout fix: a captured local named `contexts` in `pkg/ui/layout/tree.v` was bound by the compiler to render's `__global contexts`; renamed.
- [ ] T8i-gc (blocks box shadows): in a full windowed app, a `BoxShadow` inserted through `Commands` in a startup system has its `[]ShadowStyle` buffer freed by the collector (vgc) during the first frame and reused for a component-id list. Correct with `gc_disable()`; a test making the same calls with forced collections passes. Ruled out: ECS column scanning, command-queue memory, threads, closures, `isreftype` of `ShadowStyle`/`color.Color`. Next: bisect the probe's plugins until the buffer survives. Probe and notes from the investigation thread.

## Joining up

- [ ] T8j: `Text` in UI (two-phase measure, `FixedMeasure` for `NoWrap`), `Hovered` / `Pressed` with a minimal hit test.
- [ ] T8k: acceptance examples with Metal references: `ui/text/text`, `ui/layout/flex_layout`, `ui/layout/grid`, `ui/widgets/button`, `ui/styling/borders`, `ui/styling/box_shadow`, `ui/styling/gradients`, `ui/scroll_and_overflow/overflow`, `ui/scroll_and_overflow/scroll`, `2d/text2d`, `testbed/ui`; `window/window_resizing`, `window/custom_cursor_image` moved from Phase 5; report; GL/D3D11 entries added to the non-macOS todo.
- [ ] T8l (optional, last): system font discovery (CoreText first), opt-in.

## Gates

- [x] H1: Taffy fixtures for ported features pass. 2026-12-02: 5764 of 5764 converted fixtures pass, 168 skipped for features Bevy does not enable (`pkg/ui/layout/FIXTURES.md`).
- [x] H2: shaping tests on Latin, Arabic, Devanagari, CJK pass.
- [ ] H3: screenshots match on Metal (GL, D3D11 owed off-Mac).
- [ ] H4: `v run tools/check.vsh` green on macOS.
