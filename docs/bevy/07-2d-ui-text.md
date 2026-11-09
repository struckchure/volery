# Bevy 0.20.1 reference: 2D, UI, text, interaction

> **Status:** research notes · 2026-11-08 · source: `.ref/bevy` at `a0577b5 Release 0.20.1` (workspace `version = "0.20.1"`, `Cargo.toml:3`).
> Paths are `crates/<crate>/src/<file>:<line>` unless stated otherwise. External crate sources (Taffy, Parley, Fontique, HarfRust, Swash) were read from the local cargo registry (`~/.cargo/registry/src/*/{taffy-0.14.0,parley-0.11.1,fontique-0.11.1,harfrust-0.12.0,swash-0.2.10}`), not from the Bevy checkout; those paths are prefixed `taffy:`/`parley:` etc. Claims not checked against source are marked *(unverified)*.
> `_release-content/` notes cited here match the 0.20.1 code (e.g. `PointerPress`, `Sprite::alpha_mode`, `CalculatedClip::Rects` all exist), so they read as the 0.20 cycle's notes; treat them as possibly describing post-0.20 work where code and note disagree.

## 0. Headline findings

1. **Bevy 0.20 text is Parley, not cosmic-text.** `bevy_text` depends on `parley = 0.11` and `swash = 0.2.6` (`crates/bevy_text/Cargo.toml`), and nothing in the workspace references cosmic-text. Parley 0.11 shapes with **HarfRust 0.12** (a Rust port of HarfBuzz; `parley:src/shape/mod.rs:4,30-34`), segments with **ICU4X** (`icu_segmenter`, `icu_properties`), runs **its own UBA** (`parley:src/bidi.rs`), and discovers/falls back fonts through **Fontique** (CoreText / DirectWrite / fontconfig behind `fontique/system`). Swash rasterises glyphs (`crates/bevy_text/src/font_atlas.rs:195-260`). The spec's "Bevy uses cosmic-text" line is wrong for 0.20.
2. **Sprites now render through `Mesh2d` + `Material2d`** (`_release-content/migration-guides/sprite_mesh_migration.md`, `crates/bevy_sprite_render/src/sprite_mesh/`). The old batched sprite pipeline (`crates/bevy_sprite_render/src/render/mod.rs`) still exists, but only because `Text2d` uses it. `Sprite` gained `alpha_mode` (`crates/bevy_sprite/src/sprite.rs:41`).
3. **`Interaction` and `bevy_ui::widget::Button` are deprecated in 0.20** (`crates/bevy_ui/src/focus.rs:61-65`, `crates/bevy_ui/src/widget/button.rs:24`). Their replacements are `picking::hover::Hovered` plus `ui::Pressed`, and `ui_widgets::Button`. Roadmap Phase 8 plans `Interaction` as a stepping stone, so it would build a deprecated API.
4. **Bevy uses only part of Taffy 0.14.** It enables `std, block_layout, flexbox, grid, content_size, taffy_tree` (`crates/bevy_ui/Cargo.toml`) and leaves out `calc`, `float_layout`, `flexbox_balance`, `detailed_layout_info` and `parse`. `convert::from_node` never sets grid template areas or named lines, `text_align` or `item_is_table` (`crates/bevy_ui/src/layout/convert.rs:92-174`). The V port is flexbox + grid (numeric lines only) + block (with margin collapse) + leaf measure + cache + rounding. That is about 11k of Taffy's 17k compute/tree lines.
5. **UI clipping is CPU-side and rotation-aware.** `CalculatedClip` is a list of `(Rect, Affine2)` pairs (`crates/bevy_ui/src/ui_node.rs:2757-2838`). Quads are clipped with a simplified Sutherland-Hodgman pass (`_release-content/release-notes/transformed_ui_clipping.md`), not with scissor rects.
6. **Pointer events are flat structs**, e.g. `PointerPress { pointer: Pointer, .. }` (`crates/bevy_picking/src/events.rs:74,316`), not `Pointer<Press>`. That suits V directly.
7. **System fonts are opt-in.** The default `bevy` feature set includes `default_font` (FiraMono subset, `crates/bevy_text/src/lib.rs`) but not `system_font_discovery` or `complex_script_segmentation` (root `Cargo.toml:192,623-629`). By default, font fallback searches only the fonts the app has loaded.

---

## 1. bevy_text

### 1.1 Purpose and public surface
- Plugin: `TextPlugin` (`crates/bevy_text/src/lib.rs`). It registers `Font` assets with `FontLoader`, and the resources `FontAtlasSet`, `TextPipeline`, `FontCx`, `LayoutCx`, `ScaleCx`, `TextIterScratch` and `RemSize`. In `PostUpdate` it runs `load_font_assets_into_font_collection → detect_text_needs_rerender` (chained, after `PropagateSet::<TextFont>`) and `apply_text_edits` (`EditableTextSystems`). In `Last` it runs `trim_source_cache`. It also adds `ClipboardPlugin` if missing.
- Components:
  - `TextLayout { justify, linebreak }` requires `ComputedTextBlock` and `TextLayoutInfo` (`crates/bevy_text/src/text.rs:131-134`).
  - `TextSpan(String)` requires `TextFont`, `TextColor`, `LineHeight` and `LetterSpacing` (`text.rs:191-194`).
  - `TextFont { font: FontSource, font_size: FontSize, weight, width, style, font_smoothing, font_features, font_variations }` (`text.rs:671-706`). The default `font_size` is `FontSize::Rem(1.)` (`text.rs:758-770`), and the default `RemSize` is 20 px (`text.rs:868`).
  - `TextColor`, `TextBackgroundColor`, `Strikethrough`/`StrikethroughColor`, `Underline`/`UnderlineColor` (`text.rs:1405-1500`), and `FontHinting` (`Disabled` by default, `text.rs:1544`).
  - `InlineBox { kind: InFlow|OutOfFlow, size }` (`inline_box.rs:9-18`).
  - `EditableText` and `TextCursorStyle` (`editing.rs`, `cursor.rs:14`).
- Sum types:
  - `FontSource = Handle | Family(SmolStr) | Families(css list) | List(Vec<FontSource>) | Generic(GenericFontFamily)` (`text.rs:284-303`).
  - `GenericFontFamily` has 13 CSS generics, including `SystemUi`, `Emoji` and `Math` (`text.rs:597-644`).
  - `FontSize = Px | Vw | Vh | VMin | VMax | Rem` (`text.rs:783-795`). `FontSize::eval` is at `text.rs:800-816`.
  - `LineHeight = Px | RelativeToFont(1.2 default)` (`text.rs:1349-1375`) and `LetterSpacing = Px | Rem` (`text.rs:1377-1400`).
  - `LineBreak = WordBoundary(default) | AnyCharacter | WordOrCharacter | NoWrap` (`text.rs:1453`).
  - `Justify = Left|Center|Right|Justified|Start|End`, mapped to `parley::Alignment` (`text.rs:234-280`).
  - `FontSmoothing = None | AntiAliased`. Subpixel AA is a TODO (`text.rs:1522-1530`).
- `FontFeatures` and `FontVariations` are vectors of 4-byte OpenType tags with builders (`text.rs:1065-1330`).
- System params `TextReader<R: TextSection>` and `TextWriter<R>` walk a root and its span children depth-first (`text_access.rs:10-215`).
- `FontCx` wraps `parley::FontContext` (a Fontique `Collection` plus `SourceCache`) and keeps a backup map of generic-family overrides with `set_*_family` helpers (`parley_context.rs:36-163`). `LayoutCx` wraps `parley::LayoutContext<TextBrush>` and `ScaleCx` wraps `swash::scale::ScaleContext` (`parley_context.rs:165-171`).
- `TextBrush { section_index: u32, font_smoothing }` (`parley_context.rs:16-21`) is the per-span payload that Parley carries through shaping. It is how a glyph run is mapped back to its span entity.

### 1.2 Internals and data flow
1. **Font registration** (`font.rs:52-142`). This runs every frame and diffs `Assets<Font>` ids against a `Local<HashSet>`. A new font is registered twice in the Fontique collection: once under its embedded family name and once under an alias `"asset_id:{id}"`, so a `Handle` resolves to that exact face (`font.rs:79-99`). If any font was removed, the **whole collection is cleared and rebuilt** and the generic-family overrides are restored (`font.rs:58-64,102-104`). Every `TextFont` whose source could resolve to a new family is marked changed. The doc comment explains why it does not wait for asset events: that would add a frame of latency (`font.rs:47-51`).
2. **Dirty detection** (`text.rs:1562-1673`). Roots are dirty when `TextFont`, `TextLayout`, `LineHeight`, `LetterSpacing` or `Children` change. Spans walk up `ChildOf` to the nearest `ComputedTextBlock` and set `needs_rerender = true`. `ComputedTextBlock::needs_rerender(viewport_changed, rem_changed)` also re-runs text that uses viewport or rem sizes (`text.rs:96-106`).
3. **Shaping** (`TextPipeline::update_buffer`, `pipeline.rs:72-295`):
   - Spans (from `TextReader`) are flattened into one `String` (`pipeline.rs:180-190`), and `ComputedTextBlock.entities` records `(entity, depth, smoothing)`.
   - A `RangedBuilder` is created with `ranged_builder(font_cx, text, scale_factor, quantize=true)` (`pipeline.rs:193-195`; signature at `parley:src/context.rs:87-93`).
   - The line-break mode becomes a default `WordBreak` / `OverflowWrap` / `TextWrapMode` property (`pipeline.rs:197-210`).
   - Each span pushes ranged properties: `FontFamily` (resolved from `FontSource`), `Brush`, `FontSize` (logical; Parley applies the scale), `LineHeight`, `LetterSpacing`, `FontWeight`, `FontWidth`, `FontStyle`, `FontFeatures` and `FontVariations` (`pipeline.rs:212-269`).
   - An `InlineBox` becomes `builder.push_inline_box(parley::InlineBox { id: entity.to_bits(), index: byte_offset, width, height })` (`pipeline.rs:270-279`).
   - `build_into(layout)` then runs the whole Parley pipeline: itemize, bidi, select fonts with fallback, shape with HarfRust. The shaped `parley::Layout<TextBrush>` is stored in `ComputedTextBlock.layout` (`text.rs:40-69`). The `sections_buffer` is reused across calls through a lifetime-erasing `map(|_| unreachable!())` trick (`pipeline.rs:96-99,288-292`). That trick is a pure Rust borrow-checker workaround.
4. **Measure for UI** (`create_text_measure`, `pipeline.rs:298-340`). The text is shaped once and line-broken twice: min-content uses width 0 (`TextBounds::new_horizontal(0.0)`) and max-content uses unbounded width. The result is `TextMeasureInfo { min, max }` (`pipeline.rs:588-596`). `compute_size(bounds)` re-runs only `break_all_lines` + `align` (`pipeline.rs:600-612`). Shaping is not repeated.
5. **Glyph placement and rasterisation** (`update_text_layout_info`, `pipeline.rs:343-476`):
   - Lines are re-broken at the final bounds, then each `GlyphRun` is visited. The atlas key is `FontAtlasKey { font blob id, face index, font_size bits, hash(normalized variation coords), hinting, smoothing }` (`pipeline.rs:372-379`; `font_atlas_set.rs:12-25`).
   - On a cache miss a Swash `Scaler` is built lazily, once per run (`pipeline.rs:402-415`).
   - Each glyph yields a `PositionedGlyph { position: size/2 + pos (+ floor() if smoothing None) + offset, atlas_info, section_index, line_index }` (`pipeline.rs:429-440`). One `RunGeometry` per run carries underline and strikethrough metrics (`pipeline.rs:443-456`). Inline boxes come back as `(Entity, kind, Rect)` (`pipeline.rs:458-467`).
   - `TextLayoutInfo.size = ceil(full_width, height)` (`pipeline.rs:473`).
6. **Glyph atlas** (`font_atlas.rs`). `FontAtlasSet = HashMap<FontAtlasKey, Vec<FontAtlas>>` (`font_atlas_set.rs:29`). Each `FontAtlas` has a `DynamicTextureAtlasBuilder` (shelf packer from `bevy_image`) with 2 px padding (`font_atlas.rs:11`), a `HashMap<GlyphCacheKey{glyph_id:u16}, GlyphAtlasLocation>`, and an `Rgba8UnormSrgb` image kept in **both** main and render worlds so it can grow (`font_atlas.rs:45-71`).
   - New atlases are `max(512, next_pow2(glyph + 4))` square (`font_atlas.rs:160-173`).
   - Swash renders `ColorOutline → ColorBitmap(best fit) → Outline` with `Format::Alpha`. Masks are expanded to RGBA white plus alpha. With `FontSmoothing::None` the alpha is thresholded at 127 and the sampler is nearest (`font_atlas.rs:58-60,200-243`).
   - **There is no subpixel-offset binning**: one raster per (face, size, glyph), drawn at fractional positions.
7. **Cache trim**: `font_cx.source_cache.prune(2, false)` in `Last` (`pipeline.rs:631-638`). The comment says age 2 reduces frame-time variance.
8. **Editing**: `EditableText` wraps `parley::PlainEditor` and `PlainEditorDriver` (`text_edit.rs:6`). Features are listed at `editing.rs:10-29`: IME, bidi, multi-click selection, clipboard, filters, scrolling. Viewport and caret-reveal rules are in `scroll.rs:1-35`.

### 1.3 Hot paths and how Bevy makes them fast
- Parley's structure gives **"shape once, break many"**. Taffy can call `measure` several times per node, and each call only re-breaks lines (`pipeline.rs:600-612`). For `NoWrap` text, the UI uses a `FixedMeasure` built from the max size and caches it across frames (`crates/bevy_ui/src/widget/text.rs:30-60,345-352`).
- `TextMeasure::needs_buffer` skips the `ComputedTextBlock` query lookup when no line-breaking is needed (`crates/bevy_ui/src/widget/text.rs:194-202`; `layout/ui_surface.rs` `get_text_buffer`).
- Parley's shaper keeps LRU caches of HarfRust `ShaperData`, `ShaperInstance` and `ShapePlan` (`parley:src/shape/mod.rs:30-32`). `LayoutContext` is reused scratch memory.
- Atlas lookup is a hash map per (face, size). The Swash scaler is built only on a miss. Atlases keep their CPU copy, so a glyph insert is a sub-rectangle write followed by re-upload of the image *(unverified whether partial)*.
- Change detection is coarse but cheap. The TODO at `text.rs:52-58` admits that colour changes trigger re-measurement.

### 1.4 Rust-shaped mechanisms → V replacement
| Bevy mechanism | Why Rust needs it | V design |
|---|---|---|
| `TextSection` trait + `TextReader<'w,'s,R>` / `TextWriter<R>` generic over `Text`, `Text2d`, `TextSpan` (`text_access.rs:10-215`) | Trait-bound generic system params with lifetimes | One `text_iter(root)` that walks `Children` and reads `TextSpan` / root text by component id. Make it comptime-generic over the root type only if needed. |
| `sections_buffer` lifetime laundering (`pipeline.rs:96-99,288-292`) | Reusing a `Vec<T<'a>>` across calls | Plain `[]SectionView` field cleared with `.clear()`. Store byte ranges, not borrowed `&str`. |
| `#[require(ComputedTextBlock, TextLayoutInfo)]`, `#[require(..., FontHinting::Enabled)]` | Required-components derive | Bundle struct with field defaults (D10). UI `Text` bundle defaults `hinting: .enabled`. |
| `FontSource::Families(SmolStr)` + `From<&str>` / `From<Handle>` / `From<[FontSource;N]>` impls | `Into` conversions for ergonomics | Sum type `FontSource = FontHandle \| FamilyName \| FamilyList \| []FontSource \| GenericFamily`. Constructors as plain functions. |
| `FromTemplate` derive, `#[template(built_in)]` on `FontSource::List` (`text.rs:301,669`) | BSN / scene templates | Drop. V struct literals plus `@[params]`. |
| `Deref`/`DerefMut` on `FontCx`, `LayoutCx`, `ScaleCx` | Newtype ergonomics | Plain structs with named fields. |
| `Blob<u8>` (Arc-shared bytes) in `Font` (`font.rs:30-35`) | Shared ownership without GC | `[]u8` owned by the asset, plus an id. The C libraries hold a borrowed pointer. Font lifetime follows D11. |
| `FontAtlasSet(HashMap<..>)` newtype with `Deref` | Newtype pattern | `map[FontAtlasKey]AtlasChain`, where the key is a packed `u64`/`u128` struct. |

### 1.5 V-way optimisation opportunities (text stack)
- **One C stack that reproduces Parley's split** (details in §11.1):
  - FreeType for outlines and rasterisation (replaces Swash).
  - HarfBuzz for shaping (HarfRust is a line-by-line port of HarfBuzz, so output should match).
  - SheenBidi for UBA (replaces Parley's bidi).
  - libunibreak or ICU4C-lite for UAX#14/#29 (replaces ICU4X).
  - Platform APIs for discovery (replaces Fontique).
- Keep Parley's **two-phase layout object**: `shape(text, spans) → ShapedParagraph` (flat arrays: clusters, glyphs, runs), then `break_lines(width)` and `align(mode)` as cheap re-runs. Taffy measure calls hit only the second phase.
- **Flat glyph arrays.** Store `ShapedParagraph` as SoA (`glyph_id []u16`, `x_advance []f32`, `cluster []u32`, `run []RunInfo`) inside the component. This keeps the component pointer-free for D7, and V's GC never scans it.
- **Atlas key as a packed integer** (`face_id:u24 | size_q:u16 | var_hash:u16 | flags:2`). Use V's `map[u64]` or a custom open-addressing table. Use a single-channel `R8` atlas for masks (Bevy wastes 4× memory on RGBA white, `font_atlas.rs:217-227`) and a separate RGBA atlas only for colour glyphs. This is a deliberate improvement, not parity. Keep the per-key chain of power-of-two pages.
- **Optional subpixel x-binning** (e.g. 4 bins) is cheap with FreeType (`FT_Outline_Translate`) and fixes the shimmer that Bevy's approach shows when text moves. Mark it as a deviation behind a flag.
- `-prod` plus comptime: specialise the RGBA conversion loop and use `FT_LOAD_TARGET_LIGHT` for hinting parity with Swash's `hint(true)` *(unverified equivalence)*.

### 1.6 Parity-critical behaviour and tests
- Default font size is `Rem(1.)` with `RemSize = 20` (`_release-content/migration-guides/default_font_size_is_rem.md`). Line height defaults to 1.2× font size. A font size ≤ 0 skips the span with a warning. Above 1000 px it warns (`pipeline.rs:138-154`).
- `FontSmoothing::None` floors glyph positions and thresholds alpha (`pipeline.rs:431-435`, `font_atlas.rs:228-236`). UI `Text` defaults to `FontHinting::Enabled`, while `Text2d` keeps `Disabled` (`crates/bevy_ui/src/widget/text.rs:116-127`).
- Atlas sizing regression test: a 1021 px glyph must fit a fresh atlas once padding is added (`font_atlas.rs:279-317`).
- Glyph `position` is the quad **centre**: `size/2 + pen + offset`, with `offset = (left, -top)`. Underline and strikethrough come from run metrics (`pipeline.rs:451-455`).
- Errors drive retries. `NoSuchFont`, `NoSuchFontFamily` and `DegenerateScaleFactor` mean "retry next frame". Atlas errors are fatal panics (`crates/bevy_ui/src/widget/text.rs:356-375`).
- Tests (42 `#[test]` in the crate):
  - `font.rs:152-355`: font registration, alias, removal rebuild, selective `set_changed`.
  - `text.rs:1675-1750`: `FontSource` flatten/recursion and `FontSize` eval.
  - `text_edit.rs:677-760`: PlainEditor alignment and caret.
  - `scroll.rs` and `editing.rs`: viewport and caret-reveal rules.
  - Port all of them. They are ECS-level and font-agnostic apart from `FiraMono-subset.ttf`.
- Shaping parity tests are **not** in Bevy. Parley's own `parley:src/tests/` and HarfBuzz's test suite fill that role.

---

## 2. bevy_ui (layout, stacking, clipping, focus)

### 2.1 Purpose and public surface
- `UiPlugin` (`crates/bevy_ui/src/lib.rs`) sets up `UiSystems = Focus | Prepare | Propagate | Content | Layout | PostLayout | Stack`. `Prepare → Propagate → Content → Layout → PostLayout` are `chain_weak()` in `PostUpdate` after `CameraUpdateSystems`. `Focus` runs in `PreUpdate` after `InputSystems`.
  - Resources: `UiSurface`, `UiScale(f32)` (default 1.0), `UiStack`.
  - Propagation: `HierarchyPropagatePlugin::<ComputedUiTargetCamera>` and `::<ComputedUiRenderTargetInfo>`.
  - Observers for the `InteractionDisabled`, `Checkable`, `Checked`, `Selectable` and `Selected` marker components (`interaction_states.rs`).
- `Node` (`ui_node.rs:462-874`) is one big CSS-like struct with `const DEFAULT` (`ui_node.rs:326`). It requires `ComputedNode`, `ComputedStackIndex`, `ContentSize`, `ComputedUiTargetCamera`, `ComputedUiRenderTargetInfo`, `UiTransform`, `BackgroundColor`, `BorderColor`, `FocusPolicy`, `ScrollPosition`, `Visibility`, `ZIndex` and `EmSize` (`ui_node.rs:463-477`). Its fields:
  - `display: Flex|Grid|Block|None` and `box_sizing`.
  - `position_type: Relative|Absolute`.
  - `overflow: {x,y: Visible|Clip|Hidden|Scroll}`, `scrollbar_width` and `overflow_clip_margin {visual_box, margin}`.
  - `left/right/top/bottom`, `width/height` and `min_*`/`max_*`, all of type `Val`, plus `aspect_ratio`.
  - `align_items/justify_items/align_self/justify_self/align_content/justify_content`, each with `*Safe` variants.
  - `direction: Ltr|Rtl` (`ui_node.rs:875`).
  - `margin`, `padding` and `border` as `UiRect`. **`border_radius` now lives on `Node`.**
  - Flex: `flex_direction/wrap/grow/shrink/basis` and `row_gap/column_gap`.
  - Grid: `grid_auto_flow`, `grid_template_rows/columns: Vec<RepeatedGridTrack>`, `grid_auto_rows/columns: Vec<GridTrack>` and `grid_row/column: GridPlacement{start,span,end}` (`ui_node.rs:2387-2391`).
- `Val = Auto|Px|Percent|Vw|Vh|VMin|VMax|Em|Rem` (`geometry.rs:32-67`). It has string parsing (`geometry.rs:89`), arithmetic and `TryStableInterpolate`. `UiRect`, `UiPosition` and `CornerRadius` (elliptical, `geometry.rs:1282`) are also in `geometry.rs`.
- `ComputedNode` (`ui_node.rs:36-70`) holds **physical-pixel** results: `size`, `content_size`, `scrollbar_size`, `scroll_position`, `outline_width/offset`, `unrounded_size`, `border`, `border_radius: ResolvedBorderRadius` (Vec2 per corner), `padding`, `inverse_scale_factor`, `em_size` and `rem_size`.
- Other components:
  - `UiTransform { translation: Val2, scale, rotation: Rot2 }` → `UiGlobalTransform(Affine2)` (`ui_transform.rs:144-276`).
  - `ZIndex(i32)`, `GlobalZIndex(i32)`, `ScrollPosition(Vec2)`, `IgnoreScroll(BVec2)`, `OverrideClip`, `FixedNode` (`ui_node.rs:3539`) and `LayoutConfig { use_rounding }` (`ui_node.rs:3381`).
  - `UiTargetCamera(Entity)`, `IsDefaultUiCamera`, `Outline`, `BoxShadow(Vec<ShadowStyle>)`, and `BackgroundGradient` / `BorderGradient(Vec<Gradient>)` (`gradients.rs:465-560`).
  - Gradients come as `Linear | Radial | Conic`, with `InterpolationColorSpace` covering 11 spaces (`gradients.rs:670-693`).
- Widgets in `bevy_ui`:
  - `Text` requires `Node`, `TextLayout`, `TextFont`, `TextColor`, `LineHeight`, `LetterSpacing`, `TextNodeFlags`, `ContentSize` and `FontHinting::Enabled` (`widget/text.rs:116-128`).
  - `ImageNode { color, image, texture_atlas, flip_x/y, rect, image_mode: Auto|Stretch|Sliced(TextureSlicer)|Tiled{..}, visual_box }` (`widget/image.rs:18-44,215-225`).
  - `InlineImage` (`widget/inline_image.rs:24`), `ViewportNode { camera }` (`widget/viewport.rs:43`) and `Label`.
  - The deprecated `Button` / `Interaction`.
- `experimental::GhostNode` is behind the `ghost_nodes` feature (`experimental/ghost_hierarchy.rs:20-25`). The `UiRootNodes` / `UiChildren` system params flatten ghosts (`ghost_hierarchy.rs:32-197`). Without the feature, `UiRootNodes` is simply `Query<Entity, (With<Node>, Without<ChildOf>)>` (`ghost_hierarchy.rs:40`).

### 2.2 Internals: Node → Taffy → ComputedNode → stack → clip
1. **Prepare.** `propagate_ui_target_cameras` (`update.rs:19-110`) gives each root `Propagate(ComputedUiTargetCamera{camera})` and `Propagate(ComputedUiRenderTargetInfo{scale_factor = camera.target_scaling_factor * UiScale, physical_size})`. Non-root entities lose any stale `Propagate`. **This is where `UiScale` enters.**
2. **Content.** Several systems run here:
   - `sync_font_size_to_em_size` sets `EmSize` from the node's own `TextFont` (`layout/mod.rs:81-102`).
   - `measure_text_system` builds a `NodeMeasure::Text(TextMeasure{min,max})`, or `Fixed` for NoWrap, into `ContentSize` (`widget/text.rs:288-386`).
   - `update_image_content_size_system` handles images (`widget/image.rs:372`).
   - `update_inline_image_boxes` handles inline images.
3. **Layout.** `ui_layout_system` (`layout/mod.rs:104-541`):
   - **Style sync:** for every node whose `Node`, `ContentSize`, `EmSize` or target info changed (or when `RemSize` changed), build a `LayoutContext{scale_factor, physical_size, em, rem}` and call `UiSurface::upsert_node`. That calls `convert::from_node`, then `taffy.set_style`, which marks the node and its ancestors dirty (`taffy:src/tree/taffy_tree.rs:865-880`). A measure is moved into the Taffy node context (`ContentSize.measure.take()`).
   - **Unit resolution happens on the ECS side**, before Taffy: `Px*scale`, `Vw/Vh/VMin/VMax` against the physical viewport, `Em*scale*em_size`, `Rem*scale*rem_size`. Percent is passed through as 0..1 (`convert.rs:11-75`). Borders snap per CSS "snap as border width": >0 and <1 px becomes 1 px, otherwise floor (`convert.rs:52-68`).
   - **Children sync:** `RemovedComponents<Children>` clears children. Then, from each root and each `FixedNode`, `update_children_recursively` calls `UiSurface::update_children` when `Children` changed or when a child was newly added or fixed-toggled. Fixed children are filtered out of their parent's Taffy children (`layout/mod.rs:206-262`). Removed `Node` entities are dropped from Taffy **after** children sync, to avoid stale slotmap keys (`layout/mod.rs:186-191`).
   - **Per-root compute:** each root gets an implicit Taffy "viewport" node: `Display::Grid`, 100%×100%, `align/justify_items: START` (`ui_surface.rs` `get_or_insert_taffy_viewport_node`). This is why `ui_root_node_should_act_like_position_absolute` holds. `compute_layout_with_measure` runs with `AvailableSpace::Definite(physical_size)`. The measure closure calls `taffy::compute_leaf_layout` with the `NodeMeasure` (`ui_surface.rs` `compute_layout`).
   - **Geometry write-back:** `update_uinode_geometry_recursive` (`layout/mod.rs:296-526`) reads the Taffy layout. It optionally re-reads unrounded values by toggling `taffy.enable/disable_rounding()` (`ui_surface.rs` `get_layout`). It writes `ComputedNode` fields **only if changed**, to keep change detection quiet.
     - Global transform: `inherited * (UiTransform affine + local_center)`, where `local_center = location - parent_scroll + 0.5*(size - parent_size)`. The UI transform origin is the node centre, and the parent frame is centre-based.
     - Scroll is clamped to `[0, scroll_width/height]` and **floored to physical pixels**.
     - `content_size = scrollable_overflow_rect.{right,bottom}`.
     - The outline offset is clamped to ≥ `-0.5*min(size)`.
     - `IgnoreScroll` masks parent scroll per axis.
     - A `FixedNode` that is not the current root is skipped, since it is laid out as its own root.
4. **Text after layout.** `text_system` (PostLayout) re-breaks to the node's content box (or unbounded for NoWrap) and rasterises glyphs (`widget/text.rs:389-460`).
5. **Clipping.** `update_clipping_system` (`layout/clipping.rs:11-117`) walks down from the roots:
   - `OverrideClip` or `FixedNode` resets the inherited clip. `display: None` sets `FullyClipped`.
   - A non-visible overflow pushes `(resolve_clip_rect(overflow, clip_margin), inverse(global_transform))` onto the inherited `CalculatedClip::Rects` (a SmallVec of 2).
   - The component is inserted or removed through `Commands`.
   - `contains_point` tests a point against every rect in that rect's local space (`ui_node.rs:2810-2820`).
6. **Stack.** `ui_stack_system` (`stack.rs:30-160`) builds the draw order:
   - **Stack roots** are UI roots plus any node with `GlobalZIndex`. They are sorted by `(global_z, local_z, new_or_changed, previous_index)`, which keeps frame-to-frame stability without a stable sort.
   - Each root is flattened DFS. Children are sorted by `ZIndex` with a **stable** sort in one shared scratch `Vec<(Entity,i32)>` used as a stack (`stack.rs:120-160`).
   - The output is `UiStack { uinodes: Vec<Entity>, partition: Vec<Range> }`, and each node gets `ComputedStackIndex(u32)` via `set_if_neq`. The render phase sorts by this index.
7. **Ghost nodes.** `UiChildrenIter` is a SmallVec<8> DFS stack that yields the first non-ghost descendants (`ghost_hierarchy.rs:169-197`). Layout tracks `dirty_ghost_children_scratch` so the parent re-syncs when ghosts are added or removed (`layout/mod.rs:165-185`).

### 2.3 Hot paths and how Bevy makes them fast
- **Incremental layout through Taffy's cache.** Each node has a 9-slot measure cache plus a final-layout entry, and the key packs two f32s plus the axis into a u64 (`taffy:src/tree/cache.rs:11,87,157-181`). Dirtiness propagates up the tree and stops at an already-dirty ancestor (`taffy_tree.rs:865-880`). Bevy only calls `set_style` for changed nodes, so a frame without UI changes does no Taffy work below the roots. The `compute_layout` call per root still runs, but it hits the root cache.
- `set_if_neq` and manual field compares everywhere in the write-back keep `Changed<ComputedNode>` meaningful for the render extraction.
- Stack and clip passes are single DFS walks using reused `Local` scratch buffers.
- Taffy's own storage is SoA through `SlotMap`s: `nodes`, `children`, `parents` and `node_context_data` as a `SecondaryMap` (`taffy_tree.rs:147-162`). Bevy keeps an `EntityHashMap<Entity, LayoutNode{id, viewport_id}>` beside it.

### 2.4 Rust-shaped mechanisms → V replacement
| Bevy mechanism | Why | V design |
|---|---|---|
| `UiTree<T>(TaffyTree<T>)` with `unsafe impl Send/Sync` (`ui_surface.rs` top) | Taffy's `calc` feature stores raw pointers, which makes it `!Send` | Not needed. The V Taffy port owns flat arrays. |
| `Measure` trait + `NodeMeasure::Custom(Box<dyn Measure>)` (`measurement.rs:97-110`) | Trait objects | Sum type `NodeMeasure = FixedMeasure \| TextMeasure \| ImageMeasure \| CustomMeasure{fn_ptr, ctx voidptr}`. Or a V interface for the custom case only. |
| Measure closure capturing `&mut Query` and `&mut FontCx` (`ui_surface.rs` `compute_layout`) | Closure borrow juggling | The layout fn takes a `MeasureCtx` struct that holds a world pointer and the text arena. |
| `#[require(...)]` list on `Node` and `Text` | Required-components derive | A `NodeBundle` struct with V field defaults (D10). `Node` keeps `const DEFAULT` as V struct field defaults. |
| `UiRootNodes` / `UiChildren` `SystemParam`s with `#[cfg(feature="ghost_nodes")]` dual definitions | SystemParam derive + cfg | One `UiHierarchy` helper with `$if ghost_nodes ?` comptime branches. |
| `Option<Ref<GlobalZIndex>>`, `Has<FixedNode>` query terms | Query-tuple types | D1 data structs with optional fields. |
| `EntityHashMap<NodeId>`, `SmallVec<[CalculatedClipRect;2]>` | Allocation avoidance | Fixed-capacity `[2]ClipRect` plus overflow array. Dense entity-index → layout-index arrays. |
| `HierarchyPropagatePlugin::<ComputedUiTargetCamera>` generic plugin | Generic plugin over component type | Comptime-generic `propagate[T]()` system, or a dedicated walk merged into the layout DFS (cheaper). |
| `TryStableInterpolate`, `Mul<f32> for Val`, `FromStr for Val` | Operator and trait impls | Methods `val.mul(f)`, `val.lerp(other,t) !Val`, `parse_val(s) !Val`. |

### 2.5 V-way optimisation opportunities: Taffy port
- **Pointer-free tree.** `[]LayoutNode` SoA indexed by `u32`. Keep styles in `[]Style` (Style is plain data apart from the grid track vectors, which can live in a side arena as `(offset,len)` into `[]TrackDef`). Children go in a CSR-like `[]u32` per node, rebuilt on `Children` change, or in per-node small arrays. Store generation counters only if handles escape. Dense `entity_index → layout_index` arrays replace `EntityHashMap`.
- **Do unit resolution once on the ECS side**, as Bevy does, so the port's `Style` only has `Length(f32)|Percent(f32)|Auto` (a tagged f32, as Taffy's `CompactLength` already is). That cuts all `calc` support, which Bevy leaves disabled.
- **Port order and scope**, by what Bevy enables:
  - `compute/leaf.rs` (184 lines), `common/*`, `tree/cache.rs` (362), `round_layout` (`compute/mod.rs:212-260`).
  - `flexbox.rs` (3586, minus the `flexbox_balance` cfg blocks).
  - `block.rs` (1888, minus float interplay).
  - `grid/*` (~6.3k, of which `types/named.rs`, 769, can be skipped because Bevy never sets template areas or line names).
  - Skip `float.rs` (790) and `calc`.
- **Comptime specialisation.** Taffy dispatches per node on `display`. A V `match` on a plain enum compiles to a jump table, and the per-algorithm functions can be monomorphised on a `TreeView` interface implemented once by the flat tree. That gives zero indirection. `-prod` inlines it.
- **Measure ABI.** Pass the text measure as `(min:Vec2, max:Vec2, paragraph_index)`. The measure function calls `break_lines` on the shaped paragraph in a text arena, so nothing pointer-y sits in the layout tree.
- **Fuse passes.** Bevy does layout write-back, clipping and stacking as three separate DFS walks over `UiChildren`. A V port can fuse geometry write-back with clip computation, which share the same DFS order and inheritance. The stack needs a z-sorted order, so it stays separate.

### 2.6 Parity-critical behaviour and tests
- Physical-pixel layout: `Val::Px` is multiplied by `scale_factor = camera scale * UiScale` before Taffy. The default rounding (`LayoutConfig.use_rounding = true`) is Taffy's `round_layout`, which rounds edges and not sizes (`taffy:src/compute/mod.rs:212-219`). `unrounded_size` is still exposed.
- The implicit Grid viewport parent makes roots behave like `position: absolute` at the top-left.
- `ContentSize` measure rules: subtract padding and border for `BorderBox` before wrapping. The definite available width clamps between min and max content. The final size is `ceil()` (`widget/text.rs:204-286`).
- Scroll positions are logical in `ScrollPosition`, converted to physical, clamped and floored. Only `OverflowAxis::Scroll` axes scroll.
- Stack order: `GlobalZIndex` creates a new stack root. Within siblings, `ZIndex` uses a stable sort, so ties keep children order.
- Tests (99 in the crate):
  - `layout/mod.rs`: 47 tests, covering fixed nodes, block margin collapse, ghost nodes, scroll, `UiTransform`, Em/Rem and rounding.
  - `geometry.rs`: 17 (Val parsing and arithmetic).
  - `ui_node.rs`: 10 (grid placement, clip rects).
  - `update.rs`: 8 (camera propagation, clipping).
  - `stack.rs`: 5.
  - These are ECS-level and should be ported 1:1.
- **Taffy fixtures are not in Bevy, and not in the crates.io package** (`taffy-0.14.0/` ships no `tests/`). In the Taffy git repo they are `test_fixtures/**/*.html`, rendered by Chrome into generated Rust tests under `tests/generated/` *(unverified paths for v0.14; check the `v0.14.0` tag)*. Port the generator so it emits V tests, and filter out fixtures that use floats, calc or grid areas/line names.

---

## 3. bevy_sprite + bevy_sprite_render (2D)

### 3.1 Purpose and public surface
- **`Sprite`** (`crates/bevy_sprite/src/sprite.rs:14-41`)
  - Requires `Transform`, `Visibility`, `VisibilityClass` and `Anchor`.
  - Fields: `image`, `texture_atlas: Option<TextureAtlas>`, `color`, `flip_x/y`, `custom_size`, `rect`, `image_mode` and **`alpha_mode: SpriteAlphaMode` (`Opaque | Mask(f32) | Blend`; default `Blend`)**. `rect` is offset by the atlas rect when both are set (`sprite.rs:35-36,106-111`).
  - `SpriteAlphaMode` exists only to avoid a crate cycle with `AlphaMode2d` (`sprite.rs:167-197`).
- **`SpriteImageMode`** is `Auto | Scale(SpriteScalingMode) | Sliced(TextureSlicer) | Tiled{tile_x, tile_y, stretch_value}` (`sprite.rs:202-221`).
  - `SpriteScalingMode` is `Fill{Center,Start,End} | Fit{Center,Start,End}` (`sprite.rs:262-297`).
  - Non-`Auto` modes need `custom_size` (`crates/bevy_sprite_render/src/sprite_mesh/sprite_mesh_material.rs:172`).
- **`Anchor(Vec2)`** ranges over -0.5..0.5, with nine consts (`sprite.rs:303-326`).
- **`TextureSlicer { border: BorderRect, center_scale_mode, sides_scale_mode: Stretch|Tile{stretch_value}, max_corner_scale }`** (`crates/bevy_sprite/src/texture_slice/slicer.rs:14-55`). This module holds data only; the slicing itself happens on the GPU (§3.2).
- **Texture atlases** live in **`bevy_image`**, not `bevy_sprite`:
  - `TextureAtlasLayout { size, textures: Vec<URect> }` (`crates/bevy_image/src/texture_atlas.rs:104-109`)
  - `TextureAtlas { layout, index }` (`texture_atlas.rs:214-219`)
  - `TextureAtlasBuilder` (`crates/bevy_image/src/texture_atlas_builder.rs:39`)
  - `DynamicTextureAtlasBuilder` (also used for glyph atlases)
- **`SpritePlugin`** (`crates/bevy_sprite/src/lib.rs`) does three things:
  - Computes AABBs with `calculate_bounds_2d` (`lib.rs:107-203`, `par_iter_mut` + `set_if_neq`). Size priority is `custom_size > rect > atlas rect/image`, and the centre is `-anchor*size`.
  - Owns the `Text2d` layout systems.
  - Adds sprite picking.
- **`Text2d(String)`** (`crates/bevy_sprite/src/text2d.rs:85-102`)
  - Requires `TextLayout`, `TextFont`, `TextColor`, `LineHeight`, `LetterSpacing`, `TextBounds`, `Anchor` and `FontHinting::Disabled`, among others.
  - Its `on_add` hook adds the **Sprite** visibility class, which is how the render queue finds it.
  - `Text2dShadow` defaults to offset (4,-4), black (`text2d.rs:143-157`).
- **`bevy_sprite_render`** provides:
  - `Mesh2d`, `MeshMaterial2d<M>` (`mesh2d/material.rs:217`) and `trait Material2d: AsBindGroup + Asset` with `vertex_shader`, `fragment_shader`, `depth_bias`, `alpha_mode` and `specialize` (`material.rs:148-185`).
  - `AlphaMode2d = Opaque | Mask | Blend` (`material.rs:260-277`).
  - `ColorMaterial { color, alpha_mode (default Blend), uv_transform: Affine2, texture }` (`mesh2d/color_material.rs:36-63`).
  - `ExtendedMaterial2d<B, E: MaterialExtension2d>` (`mesh2d/extended_material.rs:21-80`).
  - `SpriteMaterial<M>` for custom sprite shaders (`sprite_mesh/sprite_extended_material.rs:215-221`).
  - `Wireframe2d` (native only, `mesh2d/wireframe2d.rs`).
  - `TilemapChunk` / `TilemapChunkTileData` / `TileData` (`tilemap_chunk/mod.rs:53-135`).

### 3.2 Internals
- **Default sprite path: `sprite_mesh`**, described in `_release-content/release-notes/sprite_backend_migration.md`.
  1. `add_mesh` gives every new `Sprite` one shared, lazily created 1×1 `Rectangle` `Mesh2d` (normals stripped, compressed) (`sprite_mesh/mod.rs:61-80`).
  2. `add_material` runs when `Sprite` or `Anchor` changes. It inserts a `MeshMaterial2d<SpriteMeshMaterial>` from a **dedup cache** (`sprite_mesh/mod.rs:84-208`). The cache key is the hashable fields (image, layout, colour as `FloatOrd`, flips, size, rect, alpha, anchor); within a bucket entries are compared with full equality, and weak handles are evicted.
  3. As a result, identical sprites share one material, and therefore one bind-group slot (the material is bindless with `binding_array(10)`, `sprite_mesh_material.rs:32-51`), so they batch.
  4. The CPU folds atlas, rect, scale modes, tiling, 9-slice insets and anchor into one `SpriteMeshMaterialUniform` (`sprite_mesh_material.rs:79-313`): `color`, `flags` (flip and tile bits, with alpha mode in the top 2 bits), `alpha_cutoff`, `vertex_scale`/`vertex_offset`, `uv_transform: Mat3`, and the tile and slice parameters.
  5. **Slicing and tiling are computed per fragment** in `functions.wesl` (`get_final_uv`: flip → tile → slice → uv transform; slicing branches at `:117-215`). A slice border that goes out of bounds logs an error and falls back to stretch (`sprite_mesh_material.rs:258-265`).
- **Legacy instanced sprite pipeline** (`crates/bevy_sprite_render/src/render/mod.rs`). It is now used **only by `Text2d`**: the extract schedule runs just `extract_sprite_events` and `extract_text2d_sprite` (`crates/bevy_sprite_render/src/lib.rs:86-95`).
  - `ExtractedSprite { transform, color, image, flip_y, kind: Single{custom_size} | Slices{range} }` plus a flat `ExtractedSlices` vector (`render/mod.rs:308-343`).
  - Each instance is an 80-byte `SpriteInstance`: a 3×Vec4 affine transpose, colour, and uv offset/scale (`render/mod.rs:362-369`).
  - There is no vertex buffer. Draws use the index buffer `[2,0,1,1,3,2]` with corners taken from `vertex_index` (`render/mod.rs:722-744`), and `draw_indexed(0..6, 0, range)`.
  - Batching walks the z-sorted `Transparent2d` items and **breaks on image change**. Bind groups are cached per image (`render/mod.rs:553-746`).
  - Depth is reverse-Z: `GreaterEqual`, no depth write.
- **Text2d extraction** (`crates/bevy_sprite_render/src/text2d/mod.rs:52-312`), in this order:
  1. a background quad per run
  2. shadow glyphs
  3. glyphs as slices, with a new `ExtractedSprite` whenever the section colour or atlas texture changes
  4. underline and strikethrough quads
  - Transform: `global * translate(top_left) * scale(1/sf, -1/sf)`.
- **Mesh2d phases** (`crates/bevy_core_pipeline/src/core_2d/mod.rs`):
  - `Opaque2d` and `AlphaMask2d` are **binned** by `(pipeline, draw_fn, mesh asset, material bind group index)` (`core_2d/mod.rs:95-240`).
  - `Transparent2d` is **sorted** by `FloatOrd(z + depth_bias)` (`core_2d/mod.rs:310-320`, `mesh2d/material.rs:1191`).
  - Depth format is `Depth32Float`. 2D has no multidraw (`BatchSetKey2d{indexed}`).
  - The per-instance `Mesh2dUniform` holds the affine, a packed inverse-transpose, flags, the material slot, tag and metadata (`mesh2d/mesh.rs:225-238`).
  - Batch compare data: mesh asset id and material bind group index (`mesh.rs:500-531`). `NoAutomaticBatching` opts out.
- **Tilemap chunk** (`tilemap_chunk/mod.rs:137-253`, `tilemap_chunk_material.rs:27-115`):
  - One quad per chunk.
  - Tiles are packed **one `Rgba16Uint` texel per tile**: R = tileset index (`u16::MAX` = empty), G/B = RGBA8 colour, A = visible bit plus a 3-bit orientation.
  - The tileset is a **2D array texture**, one layer per tile. The fragment shader does `textureLoad`, applies the H/V/D mirroring, then samples the array layer.
  - On updates the image bytes are rewritten in place.

### 3.3 Hot paths and how Bevy makes them fast
- **Sprites:** one shared mesh, a material dedup cache and bindless materials. Consecutive transparent sprites with the same quad and bind group therefore batch through the generic sorted-phase batcher. AABBs use `par_iter_mut`.
- **Opaque/Mask 2D** is binned, so order-independent batching applies, and the bins are retained across frames.
- **Tilemaps:** a whole chunk is one draw plus a small integer texture.
- **Text2d:** glyph runs become slices of a single extracted sprite, so one instance range per (colour, atlas page).

### 3.4 Rust-shaped mechanisms → V replacement
| Bevy mechanism | Why | V design |
|---|---|---|
| `trait Material2d: AsBindGroup` + `Material2dPlugin<M>(PhantomData<M>)`, instantiating `extract_mesh_materials_2d::<M>` etc. (`material.rs:326-1434`) | Monomorphised per-material systems, keyed by type | `interface Material2d { vertex_shader() string; fragment_shader() string; alpha_mode() AlphaMode2d; depth_bias() f32; write_uniform(mut buf []u8) }`, plus `app.add_material2d[M]()` that registers the type into a material registry (comptime-generic). |
| `#[derive(AsBindGroup)]` with `#[texture(1)] #[sampler(2)] #[data(0, U, binding_array(10))] #[bindless(...)]` | Derive macro generates layouts | Comptime reflection over field attributes (`@[texture: 1]`, `@[uniform]`) generates the sokol `sg_bindings` / uniform-block upload. sokol has no bindless, so the batch key becomes image ids (see §3.5). |
| `ExtendedMaterial2d<B,E>` / `MaterialExtension2d` | Generic composition | Struct embedding `struct MyMat { SpriteMeshMaterial; extra MyExt }`, plus a shader-import convention (D5). |
| `SpriteMaterialCount` hook bookkeeping (`sprite_extended_material.rs:228-276`) | Generic `SpriteMaterial<M>` cannot be queried without knowing `M` | `Sprite.material` as an optional material id field. No hooks are needed. |
| `Weak<StrongHandle>` cache eviction (`sprite_mesh/mod.rs:128-135`) | Arc refcounts | Per-frame generation sweep (D11). |
| `bitflags!` pipeline keys, `FloatOrd` | Macros, total order | `u32` const flags, a `f32_sort_key(f) u32` bit trick. |
| `Sprite: FromTemplate` derive | BSN templates | Drop it. |

### 3.5 V-way optimisation opportunities
- On sokol_gfx there is no bindless and no storage-buffer instancing on GLES3. **The simplest fast path is Bevy's old instanced sprite pipeline, generalised**:
  - one 80-byte instance struct per sprite, holding the affine, colour, uv rect and slice/tile params packed into the instance;
  - a sort key of `(z, image_id)`;
  - a batch break on image change.
- Keep the `Mesh2d` path for `Mesh2d` + custom `Material2d`. Treat `Sprite` as a specialised material that never needs a per-entity material asset: its "material" is the instance data. This gives Bevy's *visible behaviour* (alpha modes, slicing in the shader, z sort, opaque binning) without the material cache. The release note itself concedes that draw order among equal-z sprites can differ.
- Keep slicing and tiling in the fragment shader, as Bevy 0.20 does, because it cuts CPU work and instance count. Port `functions.wesl` to GLSL (D5).
- Tilemaps: an `R16UI`/`RGBA16UI` texture plus a 2D array tileset works on GLES3 and sokol.

### 3.6 Parity-critical behaviour and tests
- The default sprite alpha mode is `Blend` (into `Transparent2d`). `Opaque`/`Mask` sprites go to the binned phases and **write depth**. The order of sprites with equal z is unspecified (`sprite_mesh_migration.md`).
- AABB centre and pick-space maths: `compute_pixel_space_point` flips Y by default and ignores `image_mode` (TODO at `sprite.rs:143`).
- Tests to port:
  - 11 `compute_pixel_space_point` tests (`sprite.rs:359-645`)
  - 3 AABB tests (`crates/bevy_sprite/src/lib.rs:210-357`)
  - 4 Text2d bounds tests (`text2d.rs:397-575`)
  - tile-orientation group algebra, 7 tests (`tilemap_chunk/tile_orientation.rs:190-281`)
  - sprite material cache tests (`sprite_mesh/mod.rs:254,292`)

---

## 4. bevy_gizmos + bevy_gizmos_render

### 4.1 Purpose and public surface
- **`Gizmos<Config = DefaultGizmoConfigGroup, Clear = ()>`** is a system param (`crates/bevy_gizmos/src/gizmos.rs:143-262`) that derefs to `GizmoBuffer`. The full API lives on `GizmoBuffer`:
  - `line`, `line_gradient`, `ray`, `linestrip`, `lineloop`, `rect`, `cube`, `aabb_3d`, plus `_2d` variants (`gizmos.rs:403-898`).
  - Builder shapes: `circle`, `ellipse`, `sphere`, `arc_*`, `arrow`, `grid*`, `rounded_rect`, `cross`, `curve_2d/3d` (in `circles.rs`, `arcs.rs`, `arrows.rs`, `grid.rs`, `rounded_box.rs`, `cross.rs`, `curves.rs`).
  - Primitives via `GizmoPrimitive2d`/`3d<P>` (`primitives/dim2.rs:23-36`, `dim3.rs:20-33`).
  - Stroke text: `text`, `text_2d`, `text_sections` with the Hershey Simplex font, ASCII only (`stroke_text.rs:211-337`, `simplex_stroke_font.rs`).
  - `AabbGizmoPlugin` and frustum gizmos.
- **Config.** `GizmoConfigGroup` is a marker trait. The `macros/` crate only derives an empty impl of it (`crates/bevy_gizmos/macros/src/lib.rs:11-29`).
  - `GizmoConfigStore` maps `TypeId → (GizmoConfig, Box<dyn Reflect>)` (`config.rs:99-202`).
  - `GizmoConfig { enabled, line: GizmoLineConfig{width=2, perspective, style: Solid|Dotted|Dashed{..}, joints: None|Miter|Round(n)|Bevel, animation_offset}, depth_bias, render_layers }` (`config.rs:21-283`).
- **Retained gizmos.** `GizmoAsset` derefs to a `GizmoBuffer` (`lib.rs:325-358`). The `Gizmo { handle, line_config, depth_bias }` component requires `Transform` (`retained.rs:64-85`).
- **Global access.** `gizmo()` reaches a `static Mutex<GizmoBuffer>` callable from anywhere (`global.rs:12-48`).
- **`transform_gizmo.rs`** is an interactive translate/rotate/scale manipulator, not a line gizmo (`transform_gizmo.rs:1-285`). It renders unlit `StandardMaterial` meshes on an overlay camera (`crates/bevy_gizmos_render/src/transform_gizmo_render.rs`) and needs `bevy_pbr`.

### 4.2 Internals
- **Storage** is `GizmoStorage<Config, Clear>`: four flat vectors (`list_positions/colors`, `strip_positions/colors`). Strips are separated by NaN position and NaN colour (`gizmos.rs:32-85,505-509`).
- **Per-system buffers.** Each system writes into its own `GizmoBuffer` (`Deferred` / `SystemBuffer`), which is appended to storage at the apply point, so there are no locks (`gizmos.rs:339-358`). Bevy checks `enabled` once per system run, so every draw on a disabled group returns early (`gizmos.rs:243-254`).
- **Clear contexts** (`lib.rs:143-280`). Gizmos drawn in `FixedUpdate` go to `Fixed` storage and are swapped in and out around the fixed loop. In `Last` they are re-appended to the `()` storage, so they persist until the next fixed tick.
- **Upload.** `update_gizmo_meshes` `mem::take`s the vectors into a per-group `GizmoAsset` (`lib.rs:289-320`). The render asset `GpuLineGizmo` **creates four fresh GPU buffers on every change** (`crates/bevy_gizmos_render/src/lib.rs:247-299`), so immediate gizmos re-allocate buffers every frame.
- **Draw.** Each segment is one instance, and the shader builds the 6-vertex quad from `vertex_index`:
  - Lists bind one buffer with stride 2×vec3 as `(a, b)`.
  - Strips bind the same buffer twice, offset by one element, and draw `n-1` instances.
  - Joints use three offset views (a, b, c) and draw `n-2` instances with 3, 6 or `3·res` vertices (`gizmos_render/src/lib.rs:411-618`).
- **Line shader** (`lines.wesl`): screen-space expansion, manual near-plane clip, width divided by `clip.w` when perspective is on, alpha fade below 1 px, and a depth bias where -1 means the near plane. The fragment entry point selects solid, dotted or dashed.
- **Pipelines.**
  - 2D: no depth test. Items go into `Transparent2d` with `sort_key = +∞`, so they draw last (`pipeline_2d.rs:139-162,279-391`).
  - 3D: depth `Greater` with write, into `Transparent3d` (`pipeline_3d.rs:100-101,324-329`).

### 4.3 Rust-shaped mechanisms → V replacement
| Bevy mechanism | Why | V design |
|---|---|---|
| `#[derive(GizmoConfigGroup)]` + `TypeId`-keyed `GizmoConfigStore` + `Gizmos<Config, Clear>` generic param | Type-keyed storage via generics and `PhantomData` | Group = `u16` id from `app.init_gizmo_group[T]()` (comptime type name → id). Storages indexed `[group][ctx]` with `enum GizmoCtx { update fixed }`. |
| Drop-based builders (`circle(..).resolution(64)` draws in `Drop`) | RAII | `@[params]` structs: `g.circle(pos, r, color, resolution: 64)`. The draw happens in the call. |
| `SystemBuffer` / `Deferred` per-system buffers | Parallel systems without `&mut` aliasing | A thread-local buffer per worker, merged at sync points. Or one locked buffer if gizmo systems are serialised. |
| `static Mutex<GizmoBuffer>` global | No globals without sync | V `__global` plus `sync.Mutex`, or a thread-local buffer. |
| `GizmoPrimitive2d<P>` with an associated `Output<'a>` builder type | Trait with GAT | Overloaded-by-name functions (`primitive_circle`, …) or a sum type `Primitive2d` with a `match`. |

### 4.4 V-way optimisation and parity notes
- Use one **persistent streaming vertex buffer** per frame (sokol `sg_append_buffer`) instead of recreating buffers. Keep Bevy's instanced-segment layout and joint scheme so the shader ports 1:1.
- There are no `#[test]`s in either gizmo crate. Parity is visual: the `gizmos/*` examples.

---

## 5. bevy_picking

### 5.1 Purpose and public surface
- **`PickingSystems`.** `Input → PostInput` run in `First`. `ProcessInput → Backend → Hover → PostHover → Last` run in `PreUpdate` (`crates/bevy_picking/src/lib.rs:259-277,394-411`).
- **`PickingSettings`** holds the enable flags and `multi_click_interval` = 500 ms (`lib.rs:317-357`).
- **Pointers are entities** with `PointerId = Mouse | Touch(u64) | Custom(Uuid)` (`pointer.rs:30-40`). Hooks keep `PointerMap` up to date. Each pointer also carries `PointerLocation`, `PointerPressState` and `PointerInteraction{sorted_entities}`.
- **Inputs** are `PointerInput { pointer_id, location, action: Press|Release|Move|Scroll|Cancel }` messages (`pointer.rs:254-291`), produced by `mouse_pick_events` and `touch_pick_events` (`input.rs:121-274`).
- **Backend contract** (`backend.rs:14-198`): read pointers or the `RayMap` and write unsorted `PointerHits { pointer, picks: Vec<(Entity, HitData{camera, depth, position, normal, extra})>, order: f32 }`.
  - `order` is the camera order. UI uses `order + 0.5`; the window backend uses `-∞` (`window.rs:28-60`).
  - `RayMap` holds one ray per (camera, pointer) and is rebuilt every frame (`backend.rs:284-344`).
- **`Pickable { should_block_lower, is_hoverable }`** defaults to true/true. `Pickable::IGNORE` sets both false (`lib.rs:199-255`).
- **Flat events** (`events.rs:173-594`; `_release-content/migration-guides/flat_pointer_events.md`):
  - `PointerCancel`, `Over`, `Enter{is_in_bounds}`, `Out`, `Leave{was_in_bounds}`
  - `Press{button,count}`, `Release`, `Click{duration,count}`, `Move{delta}`
  - `DragStart`, `Drag{distance,delta}`, `DragEnd`, `DragEnter{dragged}`, `DragOver`, `DragLeave`, `DragDrop{dropped}`
  - `Scroll{unit,x,y,phase}`
  - Each one carries `entity` and `pointer: Pointer{id, target, position, propagate}` (`events.rs:74-93`). A `PointerEvent` trait plus an `impl_pointer_event!` macro unify them. Each is both an `EntityEvent` (observers) and a `Message`.
- **State components:**
  - `Hovered(bool)`, CSS `:hover`-like (self or any descendant, mouse only) (`hover.rs:417,445-483`)
  - `DirectlyHovered(bool)`
  - `PickingInteraction`
  - `PointerCaptureMap` for drags (`hover.rs:85-109`)
  - `EntityCursor` / `OverrideCursor` (`cursor.rs`)

### 5.2 Internals
1. **Hover** (`hover.rs:141-291`):
   - Swap the current and previous maps.
   - Group hits per pointer into a `BTreeMap<order, Vec>` and sort each layer by depth.
   - Walk layers from high to low and near to far. Insert an entity if it is hoverable. Stop at `should_block_lower`, or at an entity that has no `Pickable`.
   - Captures override the result.
2. **Dispatch** (`pointer_events`, `events.rs:816-1314`). The order is documented at `:766-815`.
   - `Out`, then `Leave` for each ancestor not still covered, computed by hand from an ancestor cache and sent **without propagation** (`:847-933`).
   - Drag-enter/over.
   - `Enter` for ancestors newly covered, then `Over`.
   - Per input:
     - `Press` updates the multi-click count.
     - `Release` targets the **previous** hover map, because touch hovers nothing on release. It sends `Click` if the entity was pressed, then `Release`, `DragDrop`, `DragEnd` and `DragLeave`.
     - `Move` starts a drag on the first non-zero delta (no threshold), then sends `Drag`, `DragOver` and `Move`.
     - `Scroll` and `Cancel` are dispatched to the hovered entities.
3. **Bubbling.** `PointerTraversal` (`events.rs:121-157`) goes to the `ChildOf` parent, and when there is none, to the window entity. The generic engine is `PropagateEntityTrigger` (`crates/bevy_ecs/src/event/trigger.rs:236-314`). Observers stop it with `propagate(false)`.
4. **Backends:**
   - **Mesh** (`mesh_picking/ray_cast/mod.rs:214-317`):
     - There is **no BVH**.
     - Broad phase: a parallel ray-AABB test on every mesh, with results sent over a channel and sorted by near distance.
     - Narrow phase: brute-force Möller-Trumbore over the triangles (`intersections.rs:81-280`). 2D meshes always include backfaces.
     - Scanning stops once an AABB starts beyond the nearest blocking hit.
   - **UI** (`crates/bevy_ui/src/picking_backend.rs:113-297`):
     - Walk the `UiStack` partitions top-down.
     - Test the node rect, then `CalculatedClip::contains_point`.
     - Text nodes resolve to the span under the cursor (`pick_ui_text_section`).
     - Depth is a fake `i·1e-5`, and order is `camera.order + 0.5`.
     - This backend ignores `FocusPolicy`.
   - **Sprite** (`crates/bevy_sprite/src/picking_backend.rs`):
     - Only entities that have `Pickable`, and only orthographic cameras.
     - Sort by -z with a radix sort.
     - Intersect the ray with the sprite plane, then `compute_pixel_space_point`.
     - `SpritePickingMode::AlphaThreshold(0.1)` by default reads the **CPU image pixel**. `BoundingBox` is the alternative.

### 5.3 Rust-shaped → V
| Bevy mechanism | Why | V design |
|---|---|---|
| `#[derive(EntityEvent, Message)]` + `#[entity_event(propagate = PointerTraversal, auto_propagate)]` | Derive generates trigger and traversal impls | Plain event structs. `world.trigger_bubbling(ev, parent_fn)`, where `parent_fn` is a function pointer (ChildOf → window). A `propagate` flag lives in the trigger context. |
| `PointerEvent` trait + `impl_pointer_event!` macro | Generic access to `.pointer` | Every event struct embeds `Pointer` as its first field (V struct embedding). A sum type `PointerEventKind` is used for buffered messages. |
| `HitData.extra: Option<Arc<dyn HitDataExtra>>` + downcast (`backend.rs:135-198`) | Type-erased extension | Sum type, or `extra_kind u16 + extra_index u32` into a backend-owned array. |
| `MeshRayCastSettings { filter: &dyn Fn, early_exit_test: &dyn Fn }` | Closure trait objects | V closures or `fn (Entity) bool` fields with `@[params]` defaults. |
| `PointerId::Custom(Uuid)` | — | Keep. A `u64` is fine. |

### 5.4 Parity notes and tests
- **Probable 0.20 bug.** The code comments say `Enter` is sent without propagation (`events.rs:1009-1011`), but it is built with `pointer.clone()`, whose `propagate` is true. Only `Leave` uses `without_propagate()` (`events.rs:904`). Decide deliberately whether to mirror this.
- Tests (22):
  - `hover.rs:524-842` (10): `Hovered` memoisation, captures.
  - `events.rs:1384` `enter_leave_events`: the ancestor-diff logic. This one matters most.
  - `intersections.rs:340-519` (10): pure maths.
  - `backend.rs:361`.

---

## 6. bevy_input_focus and legacy UI focus

- **Core** (`crates/bevy_input_focus/src/lib.rs`):
  - `InputFocus` resource. It queues changes in `recorded_changes`, and the gained/lost events are emitted later in `PostUpdate` (`InputFocusSystems::FocusChangeEvents`) by `process_recorded_focus_changes` (`gained_and_lost.rs:64-107`). A frame with several changes emits the whole Lost/Gained sequence.
  - `InputFocusVisible(bool)`.
  - `FocusedInput<M>` is dispatched to the focused entity, or to the primary window when nothing is focused. It bubbles through `WindowTraversal` (`lib.rs:191-436`). Instances: `KeyboardInput`, `GamepadButtonChangedEvent`, `MouseWheel`.
  - `AcquireFocus` bubbles up. When it reaches a window, focus is cleared, which gives click-outside-to-unfocus (`lib.rs:221-312`).
  - `AutoFocus` is set through an `on_add` hook.
  - `click_to_focus` reacts to `PointerPress`, but only on the original target (`pointer_focus.rs:29-52`).
- **Tab navigation** (`tab_navigation.rs`):
  - `TabIndex(i32)`: values ≥ 0 are tabbable; negative values are focusable but skipped. `TabGroup { order, modal }`.
  - Modal groups are navigated alone. Otherwise all non-modal groups are stable-sorted by `order`. Each group is gathered by a pre-order DFS that skips hidden subtrees and does not enter nested groups. Entries are then stable-sorted by `(group, TabIndex)` and the cursor wraps around (`:263-364`).
  - Tab and Shift+Tab are handled by an observer on the window (`:427-465`).
- **Directional navigation:**
  - The manual `DirectionalNavigationMap` stores `[NavNeighbor; 8]` per entity, each `Auto | Blocked | Set` (`directional_navigation.rs:162-391`).
  - Automatic scoring (`navigator.rs:70-177`), lower score wins:
    - **Direction gate:** a half-plane test (dot product > 0), not a cone.
    - **Overlap gate:** for cardinal directions only, `overlap/min(size) ≥ min_alignment_factor`.
    - **Distance:** edge-to-edge.
    - **Penalty:** `(1-alignment)·distance·2` when `prefer_aligned`.
    - Candidates are compared by linear argmin.
  - The UI version computes candidates on demand within the same camera, from logical rects and rotated AABBs (`crates/bevy_ui/src/auto_directional_navigation.rs:119-280`).
- **Legacy `ui_focus_system`** (`crates/bevy_ui/src/focus.rs:167-360`; deprecated `Interaction`):
  - Walks the `UiStack` top-down and writes `RelativeCursorPosition` (centre-origin, ±0.5).
  - Hovered nodes become `Pressed` on a left-mouse or touch press. `FocusPolicy::Block` stops the walk.
  - Note the defaults: `FocusPolicy::default()` is `Pass`, but a missing component is treated as `Block` (`:121-136,342`).
- **Marker states** (`crates/bevy_ui/src/interaction_states.rs`): `InteractionDisabled`, `Pressed`, `Checkable`, `Checked`, `Selectable`, `Selected`. Observers mirror them into `AccessibilityNode` flags.
- **Rust → V:**
  - `FocusedInput<M: Message>` becomes one struct with `input FocusedInputKind` (a sum type over keyboard, gamepad and wheel).
  - The `TabNavigation` / `DirectionalNavigation` `SystemParam` derives become plain helper structs.
  - The `IsFocused` trait implemented for both `World` and a SystemParam becomes free functions taking `&InputFocus` and a parent lookup.
- **Tests (40):**
  - `lib.rs:577-825` (7)
  - `gained_and_lost.rs:152-334` (10)
  - `tab_navigation.rs:475-578` (4)
  - `directional_navigation.rs:568-923` (12)
  - `navigator.rs:184-249` (3, pure functions; port first)
  - `pointer_focus.rs:151-212` (4)

---

## 7. bevy_a11y and UI accessibility

- **`bevy_a11y`** (`crates/bevy_a11y/src/lib.rs`) depends on `accesskit = 0.24`. It provides:
  - `AccessibilityNode(accesskit::Node)`. Its tree follows `ChildOf` among accessible entities, and anything else attaches under the window (`:189-244`).
  - `AccessibilityRequested(Arc<AtomicBool>)`, set by the platform activation handler (`:113-136`).
  - `ManageAccessibilityUpdates(bool)` (`:163-181`).
  - `ActionRequest` message.
  - `AccessibilitySystems::Update`.
- **UI side** (`crates/bevy_ui/src/accessibility.rs`):
  - Sets roles and labels for `Button`, `ImageNode` and `Label`. Note that `calc_label` keeps only the **last** child's text (`:33-51`).
  - Syncs bounds and the parent-relative transform from `ComputedNode` / `UiGlobalTransform` (`:53-92`).
  - **`AccessibleLabel(String)`** exists. It requires `AccessibilityNode` and sets the label through insert/remove hooks (`:209-235`).
- **Platform adapter** (`crates/bevy_winit/src/accessibility.rs`, `accesskit_winit 0.33`):
  - A thread-local map from window to adapter.
  - Activation builds a `Role::Window` root with `NodeId = entity.to_bits()`.
  - Action requests are queued.
  - `update_adapter` **rebuilds and sends every node every frame** whenever any `AccessibilityNode` exists (`:239-308`). There is no dirty tracking.
- **V design.**
  - AccessKit has a C API (`accesskit_c`). Bind it behind one module (Principle 4).
  - Represent the node as a V struct (role, label, flags, bounds, transform, children) converted to C at send time.
  - Track `Changed<AccessibilityNode>` and send incremental `TreeUpdate`s. This is cheaper than Bevy's resend-everything loop.
  - Under D2 (sokol_app vs SDL3), adapter integration needs native window handles. sokol_app exposes them through `sapp_*_get_*_window`. That is a Phase 9 risk, not a blocker.
- 0 tests.

---

## 8. bevy_ui_render

### 8.1 Purpose and surface
- `UiRenderPlugin` (`crates/bevy_ui_render/src/lib.rs:211-309`) has three parts:
  - Extract sets `RenderUiSystems`, in this order: ExtractChanges → CameraViews → BoxShadows → Backgrounds → ViewportNodes → Images → TextureSlice → Borders → TextBackgrounds → TextShadows → Text → Cursor → Debug → InlineImages (`lib.rs:133-149,245-264`).
  - Render systems: `queue_uinodes` → `sort_phase_system::<TransparentUi>` → `prepare_uinodes` → `clear_batches`.
  - Sub-plugins for texture slicing, gradients and box shadows.
- Camera components: `UiAntiAlias {On, Off}` (`lib.rs:171-179`) and `BoxShadowSamples(u32 = 4)` (`lib.rs:198-206`).
- `UiMaterial` trait plus `MaterialNode<M>` (`ui_material.rs:103-182`).
- Debug overlay `UiDebugOptions` / `GlobalUiDebugOptions` (`debug_overlay.rs:41-160`), behind feature `bevy_ui_debug`.
- Shaders are `.wesl`: `ui.wesl`, `box_shadow.wesl`, `gradient.wesl`, `ui_texture_slice.wesl`, `ui_material.wesl`.

### 8.2 Internals
- **Camera attachment.** Each active 2D/3D camera gets a second render-world view, `RetainedViewEntity(main, None, UI_CAMERA_SUBVIEW=1)`.
  - Projection: ortho top-left, far = 1000 (`lib.rs:1205-1294`).
  - Linking components: `UiCameraView` and `UiViewTarget` (`lib.rs:1225-1235`).
  - `ui_pass` is a plain system in `Core2d`/`Core3d`, after post-processing and before upscaling (`lib.rs:296-303`).
  - The pass renders into the **unsampled (non-MSAA) colour target with no depth attachment** (`render_pass.rs:24-75`, `:59`).
- **Retained, change-driven extraction.**
  - `ExtractedUiNodes` is a persistent `MainEntityHashMap<(camera, EntityIndexMap<render_entity, ExtractedUiNode>)>` plus a `changed` set (`lib.rs:358-418`).
  - `extract_uinode_changes` ORs about 26 `Changed<T>` and `RemovedComponents<T>` filters. For each hit it despawns the old sub-items, and it walks span → root text (`lib.rs:439-707`).
  - Each `extract_*` system then visits only `changed`.
  - Item payload:
    - `ExtractedUiNode { z_order, image, clip, item, transform: Affine2 }`
    - `item` is either `Node{color, rect, atlas_scaling, flip, border_radius (Vec2×4), border, node_type: Rect|Inverted|Border(flags)}` or `Glyphs{Vec<{color, translation, rect}>}` (`lib.rs:358-401`).
  - Borders with per-side colours become one to four quads, with sides grouped by colour (`lib.rs:1094-1150`).
  - Outlines are border quads.
  - `OuterColor` is an `Inverted` quad.
  - Image corner radii are clamped on the CPU (`lib.rs:984-993`).
  - Glyph runs are flushed into one `Glyphs` item whenever the atlas texture changes (`lib.rs:1588`).
- **Sort key** is `ComputedStackIndex as f32 + stack_z_offsets::*` (`lib.rs:116-129,2101`). Offsets in order:

  | Item | Offset |
  |---|---|
  | shadow | -0.1 |
  | background | 0 |
  | border | .01 |
  | gradient | .02 |
  | border-gradient | .03 |
  | image | .04 |
  | material | .05 |
  | selection | .055 |
  | text | .06 |
  | strikethrough | .07 |
  | cursor | .08 |
  | inline image | .09 |

  One `TransparentUi` phase is shared by all UI pipelines. Items are re-added every frame with `add_transient` (`lib.rs:2097`).
- **Batching** (`prepare_uinodes`, `lib.rs:2116-2428`).
  - One `RawBufferVec<UiVertex>` and one `u32` index buffer are rebuilt every frame.
  - `UiVertex` is 104 bytes: `position, uv, color, flags, radius[2][4], border[4], size, point` (`lib.rs:1976-1995`).
  - A batch breaks only when **two non-default images differ**. Untextured quads join any batch, because the shader selects colour versus texture per vertex through the `TEXTURED` flag (`lib.rs:2180-2240`).
  - Items of another pipeline break the batch.
  - Bind groups are cached per image (`lib.rs:2112-2141`).
- **Clipping is CPU-side.** `clip_polygon` runs Sutherland-Hodgman against each `CalculatedClipRect` in that rect's local space and interpolates uv and `point`, so the SDF stays correct. The output is a triangle fan (`clipping.rs:16-110`, `lib.rs:2327-2333`).
- **SDF shading** (`ui.wesl`).
  - Rounded box with elliptical corners uses the Taubin approximation (`ui.wesl:102,287-292`).
  - The inset box gives the inner border edge (`:123-162`).
  - Per-side border masking: `nearest_border_active` (`:164-184`).
  - AA is `saturate(0.5 - d)`. A comment says `fwidth` artefacts led to this choice (`:186-189`).
- **Box shadow.** Separate pipeline, **one draw per shadow** (`box_shadow.rs:570-572`).
  - The quad is `size + 6·blur`.
  - Blur is analytic: closed-form erf horizontally, `SHADOW_SAMPLES`-step numeric integration vertically (`box_shadow.wesl:22-70`).
- **Gradients.** **Each adjacent stop pair becomes its own quad**, carrying `start/end colour, start/end len, hint` as vertex attributes (`gradient.rs:924-982`). The colour space is a pipeline-key shader def (11 spaces), and colours are converted on the CPU (`gradient.rs:138-195,792`). Gradients are not batched (one item per batch).
- **Texture slicing.** One quad per node, with the 9-slice and tile maths in the fragment shader (`ui_texture_slice.wesl:75-128`). Batched by image.
- **`UiMaterial`.** Vertex `{position, uv, size, border, radius}`. The user shader gets `UiVertexOutput` so it can do its own SDF. Consecutive items with the same material are merged (`ui_material_pipeline.rs:100-108,536-551`).

### 8.3 Rust-shaped → V and V-way notes
| Bevy mechanism | V design |
|---|---|
| `#[derive(Pod, Zeroable)] #[repr(C)] UiVertex` | Plain V struct (C layout). `unsafe { vmemcpy }` into the sokol buffer. |
| `RenderCommand` tuples (`DrawUi = (SetItemPipeline, SetUiViewBindGroup<0>, ...)`) | One `draw_ui_batch(pass, batch)` function. |
| `SpecializedRenderPipelines<UiPipeline>` keyed cache | `map[u32]sg.Pipeline`, keyed by `(target_format, anti_alias)` packed into a u32. |
| `UiMaterialPlugin<M>` + `AsBindGroup` derive | Same as `Material2d` (§3.4): an interface plus comptime attribute reflection. |
| 26-term `Changed<..>` OR filter for retained extraction | A per-node `render_dirty` bit set by the systems that write render-affecting components, or simply **re-extract all visible nodes each frame**. UI node counts are small, and sokol needs a full buffer rewrite anyway (`sg_update_buffer` once per frame). |

- sokol mapping:
  - One pass per UI camera with load-action `LOAD`, using the resolved colour image (D3: needs sokol views/attachments).
  - One streaming vertex buffer and one index buffer, written with `sg_append_buffer`.
  - Per batch: `sg_apply_bindings` (image changes only) plus `sg_draw(range)`.
  - Keep the CPU clipper. That avoids scissor-stack state and keeps rotated clipping.
- Batch gradients and shadows by putting them into the main über-vertex: add `flags` for gradient/shadow and reuse the `radius`/`border` slots. That removes Bevy's one-draw-per-shadow and one-draw-per-gradient-pair costs. It is a deliberate deviation, so measure it first.

### 8.4 Tests
- 5 clip tests (`clipping.rs:130-198`): unclipped, fully clipped, axis-aligned trim, nested composition, outside. Port these 1:1.

---

## 9. bevy_ui_widgets (headless)

- `UiWidgetsPlugins` (`crates/bevy_ui_widgets/src/lib.rs:89-108`) bundles the plugins for Button, Checkbox, TextInput, ListBox, Menu, Dialog, ModalDialog, Popover, RadioGroup, ScrollArea, Scrollbar, Slider, Tab and PointerFocus.
- **Pattern.** Each widget is a marker component with `#[require(AccessibilityNode(Role::..))]` plus **global observers** filtered by that marker. There are no callbacks and no `SystemId`s.
  - Button (`button.rs:39-152`):
    - `PointerPress` → insert `Pressed`.
    - `PointerRelease`/`DragEnd`/`Cancel` → remove it.
    - `PointerClick` while `Pressed` and not `InteractionDisabled` → trigger `Activate`.
    - `FocusedInput<KeyboardInput>` Enter/Space → `Activate`.
- **Output events** (`lib.rs:110-132`):
  - `Activate { entity }`.
  - `ValueChange<T> { source, value, is_final }`. `is_final = false` during a drag or while typing.
- **State is controlled by default.** The widget emits `ValueChange` and the app writes the state back. Opt-in "self update" observers make it uncontrolled: `checkbox_self_update` (`checkbox.rs:280`), `radio_self_update` (`radio.rs:349`), `slider_self_update` (`slider.rs:737`), `tablist_self_update` (`tabs.rs:109`).
- **Per-widget notes:**
  - Slider: `SliderValue` and `SliderRange` are **immutable components** (changes only via insert, `slider.rs:129-140`). It also has `SliderStep`, `SliderPrecision` and `TrackClick`.
  - Scrollbar: writes `ScrollPosition` directly. Its thumb is positioned after layout (`scrollbar.rs:285,470-486`).
  - Popover: picks the first `PopoverPlacement` that fits (`popover.rs:66-324`).
  - Dialog: `DialogStack` sets `GlobalZIndex`.
  - `ModalDialog` auto-spawns a barrier (`modal.rs:29-139`).
  - `TextInput`: requires `EditableText`, with IME support (`text_input.rs:71-739`).
- **`observe.rs`** is a fake zero-component `Bundle` (`unsafe impl Bundle`) whose only effect is to attach an entity observer at spawn (`observe.rs:12-82`). This is a pure Rust or BSN artefact. In V, call `world.observe(entity, fn)` after spawning.
- **V design.**
  - `ValueChange<T>` becomes a sum type `WidgetValue = bool | f32 | Entity | ?Entity | string` inside one `ValueChange` struct, or one struct per value type.
  - Observers filtered by marker become a V `match` inside one dispatcher per widget kind. That is fewer observer invocations than Bevy's N global observers per pointer event.
- **Tests (43), mostly driving `PointerPress`/`Release`/`Click` directly:**
  - checkbox: 4 (`checkbox.rs:379-467`)
  - radio: 3
  - slider: 7 (`slider.rs:824-972`)
  - menu: 3
  - tabs: 15 (`tabs.rs:429-792`)
  - text_input: 11 (`text_input.rs:839-1126`)

---

## 10. bevy_feathers

- **Theming** (`crates/bevy_feathers/src/theme.rs`, `tokens.rs`, `dark_theme.rs`):
  - Tokens:
    - `ThemeToken(SmolStr)`: about 150 consts such as `"feathers.button.bg.hover"`.
    - `SemanticToken(SmolStr)`: 33 consts such as `"surface.window"`.
  - Resolution:
    - `ThemeProps { token_assignments: token→semantic, semantic_base: semantic→Color, semantic_overrides: SurfaceLevel→(semantic→Color) }`.
    - `context_color(token, level)` resolves token → semantic → override(level) → base. On a miss it warns once and returns **FUCHSIA** (`theme.rs:103-165`).
    - `SurfaceLevel = Base|Higher|Highest|Floating`, propagated as `ThemeContext` via `Propagate` (`theme.rs:23-41`; containers at `group.rs:28`, `subpane.rs:49`).
  - Components:
    - Immutable `ThemeBackgroundColor`, `ThemeBorderColor`, `InheritableThemeTextColor` and `ThemeTextColor` hold tokens.
    - Insert observers recolour the entity. `update_theme` recolours everything when `UiTheme` or `ThemeContext` changes (`theme.rs:191-347`).
    - Text colour and font inherit via `HierarchyPropagatePlugin::<TextColor, With<ThemedText>>` and `::<TextFont, With<ThemedText>>` (`crates/bevy_feathers/src/lib.rs:82-84`).
- **Controls are built with BSN.**
  - 73 `bsn!` uses and 37 `#[derive(SceneComponent)]` controls. Example: `FeathersButton` (`controls/button.rs:66,93-122`).
  - Props hold `Box<dyn SceneList>` children. Inline observers are written as `on(|ev: On<Activate>| ..)` inside the scene.
  - There are no `children![]` or `Spawn(` calls in feathers or ui_widgets.
- **Dynamic styling.** Per-control systems map `(variant, disabled, pressed, hovered)` to a token. They react to `Changed<Hovered>`, `Added<Pressed>` and `RemovedComponents`, and run in `PreUpdate` / `PickingSystems::Last` (`button.rs:161-292`).
  - The slider fill is a 4-stop hard-edged `LinearGradient` (`slider.rs:73-105`).
  - The number input (`number_input.rs`, 2110 lines) supports units and scrubbing.
  - Colour controls use `UiMaterial` shaders (alpha pattern, colour plane, colour wheel).
- **V design.**
  - **BSN and `SceneComponent` have no V equivalent and are not needed.** Each control becomes `fn feathers_button(mut w World, p ButtonProps) Entity`, where `ButtonProps` is a `@[params]` struct with field defaults (`variant`, `caption string`, `children []Entity`, `on_activate ?fn (Entity)`).
  - Tokens become an `enum ThemeToken` (comptime-dense) instead of strings. Use `[ThemeToken.len]SemanticToken` and `[SurfaceLevel.len][Semantic.len]?Color` arrays: O(1) lookups and no hashing.
  - Unknown tokens become impossible, so the FUCHSIA fallback goes away. If user-extensible tokens are wanted, keep a `map[string]` side table.
- **Tests:** 11 (`number_input.rs:1980-2076` unit parse/format; `menu.rs:632`).

---

## 11. Input for decisions

### 11.1 D6: text shaping
- **What Bevy 0.20 actually uses:**
  - **Parley 0.11.1** for layout, with **HarfRust 0.12** for shaping. HarfRust is a Rust port of HarfBuzz, with LRU caches of shaper data, instance and plan (`parley:src/shape/mod.rs:4-45`).
  - **Skrifa 0.44 / read-fonts 0.41** for parsing.
  - **ICU4X** for grapheme, word and line segmentation (`parley:src/analysis/mod.rs:40-108`). The word and line segmenters are dictionary-based only with `complex-scripts`, which Bevy exposes as `complex_script_segmentation`, off by default.
  - **Parley's own UBA** (`parley:src/bidi.rs`).
  - **Fontique 0.11** for collection, generic families and script/locale fallback (`parley:src/shape/mod.rs:528-613`, `FallbackKey::new(script, locale)`), with CoreText, DirectWrite or fontconfig behind `system`.
  - **Swash 0.2** for scaling and rasterisation (`crates/bevy_text/src/font_atlas.rs:195-207`).
  - **No cosmic-text.**
- **C stack that reproduces it:**

  | Bevy 0.20 component | C replacement | Parity risk |
  |---|---|---|
  | HarfRust (HarfBuzz port) | **HarfBuzz** | Lowest. Same algorithm and OpenType shaping data. |
  | Parley UBA | **SheenBidi** | Low. Both implement UAX#9. |
  | ICU4X line/word/grapheme | **libunibreak** (UAX#14/29). For dictionary CJK/Thai segmentation (the `complex_script_segmentation` equivalent), ICU4C or skip it. | Medium. Tailorings and dictionary breaks differ. Bevy's default (non-dictionary) mode is what libunibreak matches best. |
  | Fontique (discovery + fallback) | CoreText / DirectWrite / fontconfig, plus a V fallback table keyed by (script, locale) | Medium. Fallback order is policy. Bevy defaults to *no* system fonts, so the first milestone needs only an in-memory collection. |
  | Swash (scaler + zeno raster, hinting) | **FreeType** | Medium. Raster AA and hinting differ slightly. Visual tolerance tests are needed, not bit-exact. |
  | Parley line breaking / alignment / inline boxes / `PlainEditor` | **V** | This is the bulk of the parity work. |

- **HarfBuzz vs kb_text_shape.** Since Bevy's shaper is a HarfBuzz port, **HarfBuzz is the parity choice**. kb_text_shape would add a second source of shaping differences on top of raster differences. Keep kb_text_shape only as a benchmark baseline. The D6 ADR can be decided now without the benchmark, unless binary size on web is a hard constraint.
- **Things the V layer must reproduce from Parley:**
  - shape once, then re-break and re-align cheaply
  - `quantize = true` metrics (`parley:src/context.rs:87-93`)
  - `LineHeight::FontSizeRelative`
  - letter spacing
  - `Alignment::{Start, End, Left, Right, Center, Justify}`
  - `WordBreak::BreakAll`, `OverflowWrap::Anywhere`, `TextWrapMode::NoWrap`
  - `InlineBox{InFlow, OutOfFlow}` positions
  - per-run underline and strikethrough metrics
  - `PlainEditor` cursor and selection semantics for `EditableText`

### 11.2 Taffy-port scope (what Bevy exercises)
- **Enabled features:** `std, block_layout, flexbox, grid, content_size, taffy_tree` (`crates/bevy_ui/Cargo.toml`). **Unused:** `calc`, `float_layout`, `flexbox_balance`, `detailed_layout_info`, `parse`/`cssparser`, `serde`.
- **Style fields Bevy sets** (`convert.rs:92-174`):

  | Area | Fields |
  |---|---|
  | Box | display (Flex, Grid, Block, None), box_sizing, overflow (Visible, Clip, Hidden, Scroll), scrollbar_width, position, inset, margin, padding, border, size/min/max, aspect_ratio |
  | Direction | `direction` (Ltr/Rtl, a 0.14 addition) |
  | Alignment | all six alignment properties, including **safe** variants and Baseline |
  | Flex | direction, wrap, grow, shrink, basis |
  | Gap | gap |
  | Grid | auto_flow (incl. dense), template rows/cols with `repeat(count/auto-fill/auto-fit)`, `minmax`, `fit-content(px/%)`, `fr`, min/max-content; auto rows/cols; placement by line, span, or start/end |
  | Not set | `grid_template_areas`, named lines, `text_align`, `item_is_table` (`Default` used) |

- **Tree API used:**
  - `new_leaf`, `new_leaf_with_context`, `set_style`, `set_node_context`, `set_children`, `add_child`, `remove_child`, `remove`, `parent`, `layout`, `compute_layout_with_measure`, `enable/disable_rounding`, `child_count`, `total_node_count`, `taffy::compute_leaf_layout` (`ui_surface.rs`).
  - Output read: `size, location, border, padding, scrollbar_size, scrollable_overflow_rect` (via `content_size`), `scroll_width/height()` (`layout/mod.rs:330-520`).
- **Port size:** about 11k Rust lines (§2.5). Block layout must include **margin collapsing**, which Bevy tests (`layout/mod.rs:1821-1906`).
- **Fixtures:** in the Taffy repo, not the crate *(unverified paths)*. Filter out `float`, `calc` and grid-area fixtures.

---

## 12. Spec and roadmap divergences

| Where | Says | Bevy 0.20.1 reality | Action |
|---|---|---|---|
| spec.md §"2D, UI and text" › Text | "Bevy uses cosmic-text" | Parley 0.11 + HarfRust + ICU4X + Fontique + Swash (§11.1) | Fix the spec. Swap the Bidi/line-breaking row's rationale accordingly. |
| spec.md › Text table | System font discovery as a baseline stage | Opt-in `system_font_discovery`. The default is the embedded FiraMono subset (`default_font`) plus loaded assets | Make platform discovery a later sub-milestone. |
| spec.md › Text | "glyph atlases with subpixel positioning" | No subpixel binning. Glyphs are rasterised once per (face, size, variation, hinting, smoothing) and drawn at fractional positions. `FontSmoothing::SubpixelAntiAliased` is a TODO (`text.rs:1527`) | Reword. Mark subpixel bins as a V extension, if wanted. |
| spec.md › 2D | "sprites render through the shared 3D infrastructure" | True for `Sprite` (`Mesh2d` + `SpriteMeshMaterial`). **`Text2d` still uses the legacy instanced sprite pipeline** | Phase 6 must build both paths, or render `Text2d` glyphs through the UI-style quad batcher. |
| roadmap Phase 8 | "`Interaction` component (basic hover and press, before full picking)" | Deprecated in 0.20 for `Hovered` + `Pressed` (`focus.rs:61`, `deprecate_button_and_interaction.md`) | Implement `Pressed`/`Hovered` with a minimal UI hit test instead. Port `Interaction` only as a compat shim, or drop it. |
| roadmap Phase 8 | "ui visuals … `ImageNode` with slicing" | Also `NodeImageMode::Tiled` and `VisualBox` (`widget/image.rs:18-44,215-225`) | Add to scope. |
| roadmap Phase 9 | "picking … observer-based pointer events" with `Pointer<E>` naming implied | Flat events `PointerPress` etc. (`flat_pointer_events.md`) | Use the flat names. They are a natural V fit. |
| roadmap Phase 9 | feathers "same code-first spawn API" (spec) | Feathers is written in **BSN** (`bsn!`, `SceneComponent`) | The V port re-expresses each control as an `@[params]` constructor. Record it in the Rust-shaped table: "BSN / `bsn!` / `SceneComponent` → `@[params]` builder functions". |
| roadmap Phase 9 | "Interactive transform gizmo and infinite grid" | The transform gizmo renders with `StandardMaterial` meshes, so it depends on Phase 7 PBR | Order it after Phase 7, which the roadmap already does. Note the dependency. |
| roadmap Phase 8 acceptance | `ui/flex_layout`, `ui/grid`, `ui/button`, `ui/borders`, `ui/box_shadow`, `ui/gradients`, `ui/overflow`, `ui/scroll`, `ui/text` | Names exist but live in subdirectories: `ui/layout/flex_layout`, `ui/layout/grid`, `ui/widgets/button`, `ui/styling/{borders,box_shadow,gradients}`, `ui/scroll_and_overflow/{overflow,scroll}`, `ui/text/text` | Use full paths. |
| roadmap Phase 9 acceptance | `ui/directional_navigation`, `ui/tab_navigation`, `ui/standard_widgets`, `ui/feathers` | `ui/navigation/directional_navigation`, `ui/widgets/tab_navigation`, `ui/widgets/standard_widgets`. **No `ui/feathers`**: it is `ui/widgets/feathers_gallery`, `feathers_counter`, `feathers_number_input` | Fix the names. |
| roadmap Phase 6 acceptance | `2d/sprite_slice`, `2d/sprite_tile`, … | All exist. Add `2d/tilemap_chunk`, `2d/mesh2d_alpha_mode`, `2d/text2d` (listed in Phase 8) | — |
| Rust-shaped table | — | Missing rows: `AsBindGroup` derive, `Material2d`/`UiMaterial` generic plugins, `GizmoConfigGroup` derive + `TypeId` store, Drop-based gizmo builders, `EntityEvent` derive + `Traversal`, BSN | Add the rows from §§1.4, 2.4, 3.4, 4.3, 5.3, 8.3 and 10. |

---

## 13. Examples (from root `Cargo.toml` `[[example]]`; names match file stems)

- **2d/** (28): `2d_shapes`, `2d_viewport_to_world`, `bloom_2d`, `cpu_draw`, `dynamic_mip_generation`, `mesh2d`, `mesh2d_alpha_mode`, `mesh2d_arcs`, `mesh2d_manual`, `mesh2d_repeated_texture`, `mesh2d_vertex_color_texture`, `move_sprite`, `pixel_grid_snap`, `rotate_to_cursor`, `rotation`, `sprite`, `sprite_animation`, `sprite_flipping`, `sprite_scale`, `sprite_sheet`, `sprite_slice`, `sprite_tile`, `text2d`, `texture_atlas`, `tilemap_chunk`, `tilemap_chunk_orientation`, `transparency_2d`, `wireframe_2d`. Related: `shader/sprite_material`.
- **ui/** (65):
  - root: `relative_cursor_position`, `render_ui_to_texture`, `ui_drag_and_drop`, `ui_material`, `ui_scaling`, `ui_target_camera`, `ui_transform`, `window_fallthrough`
  - `images/`: `image_node`, `image_node_resizing`, `ui_texture_atlas`, `ui_texture_atlas_slice`, `ui_texture_slice`, `ui_texture_slice_flip_and_tile`
  - `layout/`: `anchor_layout`, `display_and_visibility`, `fixed_node`, `flex_layout`, `ghost_nodes`, `grid`, `size_constraints`, `z_index`
  - `navigation/`: `directional_navigation`, `directional_navigation_overrides`
  - `scroll_and_overflow/`: `drag_to_scroll`, `overflow`, `overflow_clip_margin`, `overflow_debug`, `overflow_transform`, `scroll`, `scrollbars`
  - `styling/`: `borders`, `box_shadow`, `gradients`, `stacked_gradients`, `transparency_ui`
  - `text/`: `editable_text_filter`, `font_atlas_debug`, `font_query`, `font_variations`, `font_weights`, `generic_font_families`, `ime_support`\*, `inline_image`, `letter_spacing`, `multiline_text_input`, `multiple_text_inputs`, `strikethrough_and_underline`, `system_fonts`\*, `text`, `text_background_colors`, `text_debug`, `text_input`, `text_wrap_debug`
  - `widgets/`: `button`, `feathers_counter`, `feathers_gallery`, `feathers_number_input`, `headless_tabs`, `standard_widgets`, `standard_widgets_observers`, `tab_navigation`, `vertical_slider`, `viewport_node`, `virtual_keyboard`
  - \* requires `system_font_discovery` (`Cargo.toml:1052` and others).
- **picking/** (7): `custom_hit_data`, `debug_picking`, `dragdrop_picking`, `draggable_slider`, `mesh_picking`, `simple_picking`, `sprite_picking`.
- **gizmos/** (9): `2d_gizmos`, `2d_text_gizmos`, `3d_gizmos`, `3d_text_gizmos`, `anchored_text_gizmos`, `axes`, `light_gizmos`, `text_gizmos_font`, `transform_gizmo`.
