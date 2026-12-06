# Module map

Settles decision D4. One V module per Bevy crate, named after the crate without `bevy_`, in `pkg/<name>` and imported as `volery.pkg.<name>` (since 2026-11-15; before that the directories were at the repository root and imported as `volery.<name>`). C bindings are in `internal/<lib>` (`volery.internal.<lib>`), the C libraries in `vendor/`. A module directory is created by the phase that first needs it.

## Layout rules

- The repository root is the `volery` module root. There is **no `v.mod` at the root**: with one, every plain `import` inside the repo resolves against the repo first, so Volery's `math`, `time`, `log`, `image` and `clipboard` would hide vlib's modules of the same name (verified on V 0.5.2 `fe88363`). `tools/check.vsh` fails if a root `v.mod` appears.
- Without a `v.mod`, V finds `volery.*` modules through the directory name, so **the repository must be checked out in a directory named `volery`** (GitHub Actions does this by default). [Game projects](start-a-game.md) vendor it as `volery/`, beside their `src/` directory.
- Inside Volery and in user code, `import math` means vlib and `import volery.pkg.math` means Volery. A file that needs both aliases the vlib one: `import math as stdmath`.
- V has no re-exports, so there is no prelude. Users import the modules they use. The root module `volery` (`volery.v`) holds only the plugin groups.

## Modules by phase

| Phase | Modules |
|---|---|
| 1 | `math`, `shape`, `curve`, `color`, `utils`, `platform`, `log`, `time` |
| 2 | `ecs`, `app`, `internal`; submodule `log.plugin` |
| 3 | `tasks`, `state`, `transform`, `diagnostic` |
| 4 | `reflect`, `asset`, `image`, `world_serialization`, `settings` |
| 5 | `window`, `sdl`, `input`, `extract`, `render`, `shader` (with `shader.build`, `shader.compile`, `shader.plugin`), `mesh`, `camera`, `material`, `pbr` (mesh pipeline, `Material`, `MaterialPlugin`), `dev_tools.ci_testing`; Bevy's `core_pipeline` parts (camera driver, upscaling, tonemapping) live in `render` |
| 6 | `sprite`, `sprite_render`, `gizmos`, `gizmos_render` |
| 7 | `pbr` (the rest), `light`, `gltf`, `post_process`, `anti_alias`, `camera_controller` |
| 8 | `text`, `ui`, `ui_render` |
| 9 | `picking`, `input_focus`, `ui_widgets`, `feathers`, `a11y`, `clipboard` |
| 10 | `animation`, `audio` |
| 12 | `android` |
| 13 | `dev_tools` (the rest; `ci_testing` is Phase 5), `remote` |
| 14 | `solari` |

The `volery.pkg.tasks` module is `pkg/tasks/`; the plan and todo files AGENTS.md asks for stay in the root `tasks/`. Bevy's `TaskPoolPlugin` lives in `volery.pkg.app` (`pkg/app/task_pool_plugin.v`), as in `bevy_app`: `ecs` imports `tasks` for the executor, so `tasks` cannot import `app`.

## Bevy crates that do not map one to one

| Bevy crate | Volery | Why |
|---|---|---|
| `bevy` / `bevy_internal` | root module `volery` | Holds the plugin groups only; V has no re-exports |
| `bevy_ptr` | inside `ecs` | Raw pointers are plain `voidptr` in V |
| `bevy_winit`, `bevy_gilrs` | `sdl` | One SDL3 backend for window, input, gamepad and clipboard (D2) |
| `bevy_derive`, `bevy_macro_utils`, `bevy_encase_derive` | none | Macros; comptime replaces them |
| `bevy_dylib` | none | Exists to cut Rust link times |
| `bevy_scene` (BSN) | none | Out of scope (roadmap) |
| `bevy_mikktspace` (external crate) | inside `mesh` | Tangent generation, Phase 7 |
| `glam` (external crate) | `math` | Bevy re-exports glam; Volery mirrors glam 0.33 as Bevy configures it (D20) |
| `libm` (external crate) | `math.libm` | Pure-V port of musl's libm, the crate Bevy's `libm` feature uses (Principle 7) |
| `bevy_math::ops` | `math.ops` | Bevy's f32 transcendentals, routed through `math.libm` |
| glam's `camera` / `dcamera` modules | `math.camera` | glam 0.33's projections and view matrices (the `Mat4` constructors they replace are deprecated) |
| `bevy_math::proj`, `bevy_math::dproj` | `math.proj`, `math.dproj` | Bevy's re-exports of glam's camera module; submodules because `math.camera` imports `math` |
| `bevy_color::palettes::{basic, css, tailwind}` | `color.palettes.basic`, `.css`, `.tailwind` | One directory per V module; `css` repeats `basic`'s 15 colours, as V has no re-exports |

If T12 adopts `vlang/sdl`, whose module is also named `sdl`, T12 checks that our backend module can import it under that name; if not, the backend module is renamed and this table updated.

## Submodules (Phase 1)

| Module | Holds |
|---|---|
| `volery.pkg.math.libm` | f32 and f64 transcendentals, sqrt and fma (hardware instructions where measured faster, T5a) |
| `volery.pkg.math.ops` | Bevy's `ops` |
| `volery.pkg.math.camera` | glam's `camera` / `dcamera` |
| `volery.pkg.math.proj`, `volery.pkg.math.dproj` | Bevy's `proj` / `dproj` |
| `volery.pkg.color.palettes.basic`, `.css`, `.tailwind` | Bevy's named colours |

## Submodules (Phase 2)

| Module | Holds |
|---|---|
| `volery.pkg.log.plugin` | `LogPlugin`. `volery.pkg.log` cannot import `volery.pkg.app` (`app` imports `ecs`, which logs through `log`) |
| `volery.pkg.internal` | Bevy's `bevy_internal`: `MinimalPlugins` and `DefaultPlugins`, which the root module wraps |

`TimePlugin` stays in `volery.pkg.time`, as in Bevy: `time` imports `app` and `ecs`, and neither imports `time`. The plugin groups are built in `volery.pkg.internal`, not in the root's `volery.v`: V gives a dotted import such as `volery.pkg.time` the identity of its last part (`time`) when a plain `import time` made beside the importing file would find the same directory. From the repository root `time/` is beside `volery.v`, so there `volery.pkg.time` would collide with vlib's `time` and programs would fail to compile. **Rule:** files at the repository root never import `volery.pkg.time`, `volery.pkg.log` or `volery.pkg.math`.

Each Phase 1 module has a `README.md` with its parity notes and divergences: [`math`](../math/README.md) (and [`libm`](../math/libm/README.md)), [`shape`](../shape/README.md), [`curve`](../curve/README.md), [`color`](../color/README.md), [`log`](../log/README.md), [`time`](../time/README.md), [`platform`](../platform/README.md), [`utils`](../utils/README.md).

## C binding allowlist

Raw C bindings live in `internal/<lib>`, imported as `volery.internal.<lib>` (or, for an adopted third-party V binding, under its own module name). The C libraries themselves are in `vendor/`: git submodules, plus downloaded or built binaries in the git-ignored `vendor/bin/` ([vendor/README.md](../vendor/README.md)). For the MVP, binding an existing C library is preferred over writing it in V when that is faster. Only the listed modules may import them (roadmap Principle 4). `tools/check.vsh` reads the table below and fails on any other importer; `spikes/` and `testdata/` directories are exempt. An importer listed as `render` also covers its submodules (`render.*`).

<!-- allowlist:start -->
| Import path | Allowed importers |
|---|---|
| `volery.internal.sokol_gfx` | `render` |
| `volery.internal.sdl3` | `sdl`, `audio`, `clipboard` |
| `volery.internal.wuffs` | `image` |
| `volery.internal.stb_vorbis` | `audio` |
| `volery.internal.dr_wav` | `audio` |
| `volery.internal.freetype` | `text` |
| `volery.internal.harfbuzz` | `text` |
| `volery.internal.sheenbidi` | `text` |
| `volery.internal.unibreak` | `text` |
| `volery.internal.coretext` | `text` |
| `volery.internal.glslang` | `shader` |
| `volery.internal.spirv_cross` | `shader` |
| `volery.internal.tracy` | `log` |
| `volery.internal.zstd` | `image` |
| `volery.internal.tinyexr` | `image` |
| `volery.internal.basisu` | `image` |
| `volery.internal.texcomp` | `image` |
| `volery.internal.sysinfo` | `diagnostic` |
<!-- allowlist:end -->

## Submodules and notes (Phase 3)

| Module | Holds |
|---|---|
| `volery.pkg.tasks` | D12 task pools (`tasks/` also holds the plan files) |
| `volery.pkg.state` | `bevy_state` |
| `volery.pkg.transform` | `bevy_transform` |
| `volery.pkg.remote` | `bevy_remote`: JSON-RPC 2.0 methods answered in `RemoteLast`, an HTTP/1.1 transport on `net` with server-sent events for `+watch`, its own JSON reader and writer (exact integers, serde_json float format, f32 widened to f64) |
| `volery.pkg.diagnostic` | `bevy_diagnostic` (`FrameCount` stays in `app`); `SystemInfo` and `SystemInformationDiagnosticsPlugin` read the OS through `volery.internal.sysinfo` (Bevy's `sysinfo` crate) |

Examples of Bevy's `examples/time/` are in `examples/timing/`: a directory named `time` under `examples/` shadows vlib's `time` for every program there.

`volery.pkg.image` decodes PNG, JPEG, BMP, TGA and QOI through `volery.internal.wuffs` (Wuffs, C; until 2026-11-15 vlib's pure-V decoders through `image.codecs`).

## Phase 4 notes

| Module | Holds |
|---|---|
| `volery.pkg.reflect` | registry, `Value` (RON data model), conversion, paths |
| `volery.pkg.reflect.func` | `DynamicFunction`, `ArgList`, `FunctionRegistry` (Bevy's `bevy_reflect::func`) |
| `volery.pkg.asset` | `Assets`, handles, `AssetServer`, loaders |
| `volery.pkg.asset.web` | `http` and `https` asset sources |
| `volery.pkg.image` | `Image`, loader, decoders (Wuffs for PNG, JPEG, BMP, TGA, QOI) |
| `volery.pkg.world_serialization` | `DynamicWorld`, scene loader and spawner |
| `volery.pkg.settings` | settings groups in TOML |

`ecs` imports `reflect` (the bridge in `ecs/reflect_bridge.v`). Example assets live in `assets/` at the repository root (Bevy's layout); `AssetPlugin` resolves `assets` against the working directory or `VOLERY_ASSET_ROOT`.

## Phase 8 notes

| Module | Holds |
|---|---|
| `volery.pkg.text` | Bevy `bevy_text`: `Font` assets and loader (embedded `FiraMono-subset.ttf` default), font collection and `FontSource` fallback, shaping (HarfBuzz, SheenBidi itemizing, libunibreak line breaking) into a pointer-free `ShapedParagraph` that `break_lines` / `align` re-run without reshaping, `FontAtlasSet` glyph atlases on `image.DynamicTextureAtlasBuilder`, `TextPipeline`, text components and change detection, opt-in system fonts (`TextPlugin.system_font_discovery`: installed families, generic defaults and per-character fallback through `volery.internal.coretext`, macOS only so far). `Text2d` is in `volery.pkg.sprite_render`, UI `Text` in `volery.pkg.ui` |
| `volery.pkg.ui` | Bevy `bevy_ui` layout side: `Node`, `Val`, `ComputedNode`, `UiSurface` (implicit viewport grid per root), `UiLayoutSystem`, target camera propagation, `UiStack` / `ZIndex` / `GlobalZIndex`, clipping (`CalculatedClip`, rotated clip rects), `UiTransform`, ghost nodes, `FixedNode`, `ContentSize` / `NodeMeasure`, UI `Text` (measure and layout), `Hovered` / `Pressed` with a minimal hit test. The UI systems are exclusive systems working through component ids. `EmSize` lives here; `RemSize` is `volery.pkg.text`'s, as in Bevy |
| `volery.pkg.ui_render` | Bevy `bevy_ui_render`: `UiRenderPlugin` (ui pipeline, per-view vertex/index upload in Queue, overlay view hook draw, one draw per batch; shader `shaders/ui_render/ui.glsl`). Extraction, CPU clipping (Sutherland–Hodgman, rotated clip rects) and batching are in `volery.pkg.ui_render.quads`, which does not import `render`, so its tests build without the renderer |
| `volery.pkg.ui.layout` | Pure-V port of the Taffy 0.14 subset Bevy uses (flexbox, grid with numeric line placement, block with margin collapse, leaf measure, cache, rounding). A concrete node arena (`LayoutTree`, `TaffyTree[C]` for measure contexts) replaces Taffy's tree traits. Verified against Taffy's XML fixtures (`vendor/taffy`, test data only) converted by `tools/taffy_fixtures.vsh`; see [pkg/ui/layout/FIXTURES.md](../pkg/ui/layout/FIXTURES.md) |

## Phase 10 notes

`volery.pkg.audio` (first slice, 2026-11-30) decodes Ogg Vorbis through `volery.internal.stb_vorbis` (stb_vorbis from `vendor/stb`) and outputs through `volery.internal.sdl3`; see [pkg/audio/README.md](../pkg/audio/README.md). Bevy's `examples/audio/` port is in `examples/audio/`.

## Run-time shader compilation

`volery.pkg.shader.compile` (2026-11-30) compiles a composed shader into `shader.ShaderVariant`s with glslang, SPIRV-Tools and SPIRV-Cross (`volery.internal.glslang`, `volery.internal.spirv_cross`; C++ libraries built by `tools/deps.vsh`). It ports what sokol-shdc does for our inputs, so its output equals sokol-shdc's: `tools/shader_parity.vsh` (opt-in) builds the manifest's variants with sokol-shdc and compares every one. Since S5–S6 (2026-12-01) the generated tables (`shaders/gen/variants.v`, `tools/shaders.vsh`) are `shader.VariantTable.from_sources`: a variant is composed and compiled the first time it is asked for and kept in a `shader.VariantStore` (`gen/cache/`). The generated `gen` modules import `shader.compile`, so programs that render link the C++ libraries; `shader` itself does not. Plan: [tasks/archive/15-11-26-runtime-shader-compilation-plan.md](../tasks/archive/15-11-26-runtime-shader-compilation-plan.md).
