# Phase 8 — Text and UI: plan

> 2026-12-01 · Phase 8 thread (forked from main at `0812409`).
> Spec: [docs/phases/phase-08-text-and-ui.md](../docs/phases/phase-08-text-and-ui.md) ·
> Roadmap: [Phase 8](../roadmap.md#phase-8--text-and-ui--m5-with-phase-6) ·
> Bevy reference: [docs/bevy/07-2d-ui-text.md](../docs/bevy/07-2d-ui-text.md) ·
> Todo: [01-12-26-phase-08-text-and-ui-todo.md](01-12-26-phase-08-text-and-ui-todo.md)

**Status: Q1 decided 2026-12-01 (option A, C libraries); T8a in progress.**

## Goal

Text (`Text`, `Text2d`, spans, fonts, wrapping, alignment, bidi) and Bevy 0.20's `Node` UI: flexbox, grid and block layout (a V port of the part of Taffy 0.14 Bevy uses), styling, images, scrolling, clipping, z-order and scaling, drawn through the render core. Exit: Taffy fixtures for the ported features pass (H1), shaping tests on Latin, Arabic, Devanagari and CJK pass (H2), the acceptance examples match references (H3, Metal now; GL and D3D11 owed per macOS-first), `tools/check.vsh` green (H4).

## What already exists

- `pkg/image`: `TextureAtlasBuilder` (shelf packer, static). Phase 8 needs a dynamic (growable) variant for glyph atlases, as Bevy's `DynamicTextureAtlasBuilder`.
- `pkg/sprite_render`: `InstanceSprites` / `QuadInstance`, the instanced quad pipeline Bevy 0.20 still uses for `Text2d`.
- Run-time shader compilation (S5–S6): new shaders are just `.glsl` files; no manifest entries.
- Upstream sources: `.ref/bevy/crates/bevy_text`, `bevy_ui`, `bevy_ui_render`; `~/.cargo/registry/.../taffy-0.14.0`, `parley-0.11.1`, `harfrust-0.12.0`, `swash-0.2.10`, `skrifa-0.44.0`.
- Taffy's fixtures are not in the crate. The Taffy repo at tag `v0.14.0` (`77f3856`) has them as XML with expected layouts: `tests/xml/{flex,grid,block,leaf,blockflex,blockgrid,gridflex,contain,float}` (about 5,900 files, each fixture in border-box/content-box × ltr/rtl). Example:
  ```xml
  <test name="…" use-rounding="true">
    <viewport width="max-content" height="max-content"/>
    <input><div display="flex" width="400px" height="300px">…</div></input>
    <expectations><node x="0" y="0" width="400" height="300">…</node></expectations>
  </test>
  ```
- Bevy fonts (OFL): `FiraMono-subset.ttf` (the default font), `FiraMono-Medium.ttf`, `FiraSans-Bold.ttf`, `MonaSans-VariableFont.ttf`, `EBGaramond12-Regular.otf`.
- `hb-shape` is installed locally (Homebrew HarfBuzz), usable as a shaping oracle for tests.

## Open questions

### Q1 — text stack: **decided 2026-12-01, option A** (the user chose the C stack)

The spec (§8 Q1, 2026-11-13) chose pure V for the whole stack. On 2026-11-15 the project rule changed: C libraries are welcome for MVP speed (`vendor/` submodules, `internal/<lib>` bindings). D6 in the roadmap still says HarfBuzz. The two are now in conflict, so this goes back to the user.

| | **A. C stack (D6): FreeType + HarfBuzz + SheenBidi + libunibreak** | **B. Pure V (spec as written)** |
|---|---|---|
| What we write | Bindings, plus the Parley layer in V: itemizing, font selection/fallback, line breaking with widths, alignment, inline boxes, letter spacing. That part is V under both options. | Everything in A, plus a TrueType/CFF reader, a rasteriser, variable fonts (`gvar`), a GSUB/GPOS shaper with Arabic joining and Indic reordering, UAX #9 bidi and UAX #14 line breaking. |
| Parity with Bevy | Highest for shaping: Bevy's HarfRust is a line-by-line HarfBuzz port. Rasterising differs slightly from Swash (tolerance screenshots, not bit-exact). | Shaping parity on Arabic and Devanagari is the big risk; the spec already splits them into a later task. |
| Size of work | About 2–3 weeks of the text track | Several times that; H2 (Arabic, Devanagari) likely slips past this phase |
| Build | All four build from source with `cc` like stb_vorbis (HarfBuzz has a one-file `harfbuzz.cc`; SheenBidi has a one-file amalgamation; FreeType and libunibreak are plain C file lists). Adds C++ (HarfBuzz), which S4 already links. | No new dependencies |

**Recommendation: A.** It is what D6 decided for parity, it matches the current rule, and it frees the phase to spend its effort on the Taffy port (the other high-risk part). Pure V stays possible later behind the same `pkg/text` API, since the V layer owns the data structures (shaped paragraph as flat arrays) and only calls the libraries at the leaves.

### Decided here (defaults; say if you disagree)

- **Q2 — Taffy: a V port**, as the spec says. There is no C library with Taffy's behaviour (Yoga is flexbox only and differs; linking Rust is out). Fixtures: vendor the Taffy repo at `v0.14.0` as `vendor/taffy` (test data only, never built), and convert `tests/xml` to V test tables once with `tools/taffy_fixtures.vsh`; the generated tables are committed so the check needs no XML parsing. Filter out `float`, `calc`, grid areas and named lines (Bevy never sets them).
- **Q3 — glyph atlas format: RGBA8 white + alpha, as Bevy.** An R8 mask atlas saves memory but needs a separate text shader instead of reusing the instanced sprite pipeline; later optimisation, recorded as such.
- **Q4 — no subpixel glyph binning**, as Bevy 0.20 (one raster per face, size, variation, hinting, smoothing).
- **Q5 — line segmentation without dictionaries**, as Bevy's default (`complex_script_segmentation` off). libunibreak (under A) matches that mode best.
- **Q6 — system font discovery last and opt-in** (Bevy's `system_font_discovery` is off by default). Default font is Bevy's embedded `FiraMono-subset.ttf`; fallback searches loaded fonts only.
- **Q7 — `Hovered` / `Pressed` with a minimal UI hit test**, no deprecated `Interaction` / `Button` (roadmap and Bevy 0.20).
- **Q8 — test fonts for H2:** OFL Noto subsets (Arabic, Devanagari, CJK) made with `hb-subset` from pinned upstream files, the command and hashes recorded in an `assets/fixtures/fonts/README`, as the audio fixture does. Shaping assertions are structural (joining forms differ from isolated glyphs, RTL runs come out reversed, Devanagari conjuncts reduce glyph counts, break opportunities between ideographs) plus exact glyph/cluster sequences checked against `hb-shape` output recorded in the fixtures.

## Design

### Modules

| Module | Contents |
|---|---|
| `internal/freetype`, `internal/harfbuzz`, `internal/sheenbidi`, `internal/unibreak` (option A) | Bindings; libraries built by `tools/deps.vsh` into `vendor/bin/` |
| `pkg/text` | `Font` asset + loader, font collection (registration under family name and `asset_id:` alias, rebuild on removal: `font.rs`), `FontSource` resolution and fallback, `TextFont`, `TextColor`, `TextLayout`, `TextSpan`, `LineHeight`, `LetterSpacing`, `RemSize`, `FontSmoothing`, `FontHinting`, underline/strikethrough, `InlineBox`, `TextBounds`, `ComputedTextBlock`, `TextLayoutInfo`, `TextPipeline`, glyph atlases, `text_iter(root)` in place of `TextReader`/`TextWriter` |
| `pkg/text` layout core | Parley's split kept: `shape(text, spans) → ShapedParagraph` (flat arrays: glyph ids, advances, offsets, clusters, runs; no pointers for D7), then `break_lines(width)` and `align(mode)` as cheap re-runs, so Taffy measure calls never reshape |
| `pkg/sprite_render` | `Text2d` extraction into `InstanceSprites` (Bevy keeps the legacy pipeline for this) |
| `pkg/ui/layout` (`volery.pkg.ui.layout`) | Taffy port: node arena with index ids (replaces `LayoutPartialTree`), style, flexbox, grid, block (margin collapse), leaf measure, cache, rounding |
| `pkg/ui` | `Node` and `Val` mapping (`convert.rs`), `UiSurface`, layout system, `ComputedNode`, stack (`ZIndex`, `GlobalZIndex`), `CalculatedClip` with rotation, overflow/scroll, `UiScale`, `UiTransform`, ghost nodes, `FixedNode`, `UiTargetCamera`, `Hovered` / `Pressed`, text measure |
| `pkg/ui_render` | One sorted transparent phase by stack index, CPU clipping (Sutherland–Hodgman, rotation-aware), quad shader with per-corner elliptical radius, borders and AA; box shadows, gradients (linear, radial, conic), outlines, `ImageNode` slicing and tiling, debug overlay; batches break only on image change |

### Rust-shaped designs replaced

As in the spec §7 and `docs/bevy/07-2d-ui-text.md` §§1.4, 2.4, 8.3: `TextSection` trait readers → one span walker; `sections_buffer` lifetime trick → a cleared `[]SectionView` of byte ranges; `#[require]` → bundle defaults (D10); `FontSource` `From` impls → sum type and constructor functions; Taffy traits → concrete arena; `children![]` → `with_children` closures and `@[params]` constructors.

## Slices and order

Two tracks run in parallel after T8a, in separate worktrees (one worker thread each), so neither blocks the other:

```mermaid
flowchart LR
  A["T8a vendoring + bindings"] --> B["T8b fonts"] --> C["T8c shaping + lines"] --> D["T8d glyph atlas"] --> E["T8e Text2d"]
  F["T8f Taffy flex/block/leaf"] --> G["T8g Taffy grid"]
  F --> H["T8h UI systems"]
  H --> I["T8i UI rendering"]
  E --> J["T8j Text in UI, Hovered/Pressed"]
  I --> J --> K["T8k examples + report"]
```

Each slice lands as its own commit (`T8x: …`) on a green macOS `tools/check.vsh`, with its todo boxes ticked in the same commit. Screenshot references are captured on Metal; GL and D3D11 go to `tasks/30-11-26-non-macos-verification-todo.md`.

## Risks

- **Taffy port size** (about 11k of Rust; grid alone 7.5k lines). Fixtures keep it honest; grid is its own slice.
- **Raster differences** FreeType vs Swash: tolerance screenshots on our own references, not Bevy pixels.
- **Dynamic atlas upload**: sokol images are immutable or fully re-uploaded per frame; growth means a new image. Check `sg_update_image` limits (one update per frame per image) early in T8d.
- **Windows build** of HarfBuzz/FreeType with mingw g++ (same constraint as the SPIR-V libraries): owed off-Mac.
