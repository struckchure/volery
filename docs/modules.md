# Module map

Settles decision D4. One V module per Bevy crate, named after the crate without `bevy_`, imported as `volery.<name>`. A module directory is created by the phase that first needs it.

## Layout rules

- The repository root is the `volery` module root. There is **no `v.mod` at the root**: with one, every plain `import` inside the repo resolves against the repo first, so Volery's `math`, `time`, `log`, `image` and `clipboard` would hide vlib's modules of the same name (verified on V 0.5.2 `fe88363`). `tools/check.vsh` fails if a root `v.mod` appears.
- Without a `v.mod`, V finds `volery.*` modules through the directory name, so **the repository must be checked out in a directory named `volery`** (GitHub Actions does this by default). User projects outside the repo reach it through `VMODULES` or `~/.vmodules/volery`.
- Inside Volery and in user code, `import math` means vlib and `import volery.math` means Volery. A file that needs both aliases the vlib one: `import math as stdmath`.
- V has no re-exports, so there is no prelude. Users import the modules they use. The root module `volery` (`volery.v`) holds only the plugin groups.

## Modules by phase

| Phase | Modules |
|---|---|
| 1 | `math`, `shape`, `curve`, `color`, `utils`, `platform`, `log`, `time` |
| 2 | `ecs`, `app`, `internal`; submodule `log.plugin` |
| 3 | `tasks`, `state`, `transform`, `diagnostic` |
| 4 | `reflect`, `asset`, `image`, `world_serialization`, `settings` |
| 5 | `window`, `sdl`, `input`, `extract`, `render`, `shader` (with `shader.build`, `shader.plugin`), `mesh`, `camera`, `material`, `pbr` (mesh pipeline, `Material`, `MaterialPlugin`), `dev_tools.ci_testing`; Bevy's `core_pipeline` parts (camera driver, upscaling, tonemapping) live in `render` |
| 6 | `sprite`, `sprite_render`, `gizmos`, `gizmos_render` |
| 7 | `pbr` (the rest), `light`, `gltf`, `post_process`, `anti_alias`, `camera_controller` |
| 8 | `text`, `ui`, `ui_render` |
| 9 | `picking`, `input_focus`, `ui_widgets`, `feathers`, `a11y`, `clipboard` |
| 10 | `animation`, `audio` |
| 12 | `android` |
| 13 | `dev_tools` (the rest; `ci_testing` is Phase 5), `remote` |
| 14 | `solari` |

`tasks/` holds both the `volery.tasks` module (V files) and the plan and todo files AGENTS.md puts there (Markdown); V ignores the Markdown. Bevy's `TaskPoolPlugin` lives in `volery.app` (`app/task_pool_plugin.v`), as in `bevy_app`: `ecs` imports `tasks` for the executor, so `tasks` cannot import `app`.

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
| `volery.math.libm` | f32 and f64 transcendentals, sqrt and fma (hardware instructions where measured faster, T5a) |
| `volery.math.ops` | Bevy's `ops` |
| `volery.math.camera` | glam's `camera` / `dcamera` |
| `volery.math.proj`, `volery.math.dproj` | Bevy's `proj` / `dproj` |
| `volery.color.palettes.basic`, `.css`, `.tailwind` | Bevy's named colours |

## Submodules (Phase 2)

| Module | Holds |
|---|---|
| `volery.log.plugin` | `LogPlugin`. `volery.log` cannot import `volery.app` (`app` imports `ecs`, which logs through `log`) |
| `volery.internal` | Bevy's `bevy_internal`: `MinimalPlugins` and `DefaultPlugins`, which the root module wraps |

`TimePlugin` stays in `volery.time`, as in Bevy: `time` imports `app` and `ecs`, and neither imports `time`. The plugin groups are built in `volery.internal`, not in the root's `volery.v`: V gives a dotted import such as `volery.time` the identity of its last part (`time`) when a plain `import time` made beside the importing file would find the same directory. From the repository root `time/` is beside `volery.v`, so there `volery.time` would collide with vlib's `time` and programs would fail to compile. **Rule:** files at the repository root never import `volery.time`, `volery.log` or `volery.math`.

Each Phase 1 module has a `README.md` with its parity notes and divergences: [`math`](../math/README.md) (and [`libm`](../math/libm/README.md)), [`shape`](../shape/README.md), [`curve`](../curve/README.md), [`color`](../color/README.md), [`log`](../log/README.md), [`time`](../time/README.md), [`platform`](../platform/README.md), [`utils`](../utils/README.md).

## C binding allowlist

Raw C bindings live in `volery.sys.<lib>` (or, for an adopted third-party V binding, under its own module name). Only the listed modules may import them (roadmap Principle 4). `tools/check.vsh` reads the table below and fails on any other importer; `spikes/` and `testdata/` directories are exempt. An importer listed as `render` also covers its submodules (`render.*`).

<!-- allowlist:start -->
| Import path | Allowed importers |
|---|---|
| `volery.sys.sokol_gfx` | `render` |
| `volery.sys.sdl3` | `sdl`, `audio` |
<!-- allowlist:end -->

## Submodules and notes (Phase 3)

| Module | Holds |
|---|---|
| `volery.tasks` | D12 task pools (`tasks/` also holds the plan files) |
| `volery.state` | `bevy_state` |
| `volery.transform` | `bevy_transform` |
| `volery.diagnostic` | `bevy_diagnostic` (`FrameCount` stays in `app`) |

Examples of Bevy's `examples/time/` are in `examples/timing/`: a directory named `time` under `examples/` shadows vlib's `time` for every program there.

`volery.image.codecs` wraps vlib's pure-V decoders: `volery.image` cannot import vlib's `image` modules (same module name).

## Phase 4 notes

| Module | Holds |
|---|---|
| `volery.reflect` | registry, `Value` (RON data model), conversion, paths |
| `volery.asset` | `Assets`, handles, `AssetServer`, loaders |
| `volery.image` (+ `image.codecs`) | `Image`, loader, decoders |
| `volery.world_serialization` | `DynamicWorld`, scene loader and spawner |
| `volery.settings` | settings groups in TOML |

`ecs` imports `reflect` (the bridge in `ecs/reflect_bridge.v`). Example assets live in `assets/` at the repository root (Bevy's layout); `AssetPlugin` resolves `assets` against the working directory or `VOLERY_ASSET_ROOT`.
