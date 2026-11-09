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
| 2 | `ecs`, `app` |
| 3 | `tasks`, `state`, `transform`, `diagnostic` |
| 4 | `reflect`, `asset`, `image`, `world_serialization`, `settings` |
| 5 | `window`, `sdl`, `input`, `extract`, `render`, `shader`, `mesh`, `camera`, `material`, `core_pipeline` |
| 6 | `sprite`, `sprite_render`, `gizmos`, `gizmos_render` |
| 7 | `pbr`, `light`, `gltf`, `post_process`, `anti_alias`, `camera_controller` |
| 8 | `text`, `ui`, `ui_render` |
| 9 | `picking`, `input_focus`, `ui_widgets`, `feathers`, `a11y`, `clipboard` |
| 10 | `animation`, `audio` |
| 12 | `android` |
| 13 | `dev_tools`, `remote` |
| 14 | `solari` |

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

If T12 adopts `vlang/sdl`, whose module is also named `sdl`, T12 checks that our backend module can import it under that name; if not, the backend module is renamed and this table updated.

## C binding allowlist

Raw C bindings live in `volery.sys.<lib>` (or, for an adopted third-party V binding, under its own module name). Only the listed modules may import them (roadmap Principle 4). `tools/check.vsh` reads the table below and fails on any other importer; `spikes/` and `testdata/` directories are exempt. An importer listed as `render` also covers its submodules (`render.*`).

<!-- allowlist:start -->
| Import path | Allowed importers |
|---|---|
| `volery.sys.sokol_gfx` | `render` |
| `volery.sys.sdl3` | `sdl`, `audio` |
<!-- allowlist:end -->
