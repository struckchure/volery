# Plan: C libraries for the MVP, and the pkg / internal / vendor layout

Written 2026-11-15. Task list: [15-11-26-c-libraries-and-layout-todo.md](15-11-26-c-libraries-and-layout-todo.md).

## Why

Mohammed, 2026-11-15: use C libraries where they speed development up, to reach an MVP. Where a C library publishes benchmarks better than anything we have measured, use it instead of writing or keeping our own. Not one of Volery's decoder or loader benchmarks has run yet (`benchmark.md`), so any published numbers win.

## Layout (decided)

| Path | Holds | Import |
|---|---|---|
| `pkg/<module>` | The Bevy-like engine modules (`ecs`, `app`, `render`, `pbr`, `math`, `transform`, `utils`, `window`, `internal` = bevy_internal, …) | `volery.pkg.<module>` |
| `internal/<lib>` | Our V bindings to C libraries (`sdl3`, `sokol_gfx`, `wuffs`) | `volery.internal.<lib>` |
| `vendor/<lib>` | Upstream code as git submodules (`sokol`, `SDL`, `wuffs`), unmodified | — |
| `vendor/bin/` | Downloaded or built binaries, git-ignored, made by `tools/deps.vsh` | — |

Release binaries are downloaded where upstream publishes them; otherwise the source is built. Binaries are never committed. The plan and todo Markdown stays in the root `tasks/`; the `tasks` V module moved to `pkg/tasks`.

## Swaps

| Area | Before | After | Basis |
|---|---|---|---|
| PNG, JPEG, BMP | vlib pure-V decoders | Wuffs v0.4 (`internal/wuffs`) | Wuffs publishes benchmarks against libpng, libjpeg-turbo and stb_image; ours had none |
| TGA, QOI | our V decoders | Wuffs | same library, less code of ours |
| Radiance HDR | ours | unchanged | Wuffs has no HDR decoder |

The C glue (`internal/wuffs/volery_wuffs.c`) is compiled once by `tools/deps.vsh` at `-O2` into `vendor/bin/wuffs/`. Decoding is fast in debug builds, and programs don't recompile the 3.7 MB Wuffs source.

Kept, with reasons: glTF (cgltf publishes no benchmark and ours works), MikkTSpace (no benchmark), libm (results must match Bevy's `libm`), RON and reflection (no C equivalent).

Use C libraries when these areas come up, instead of writing them: KTX2 and Basis (libktx, basis_universal transcoder), EXR (tinyexr), DDS, audio (miniaudio with dr_libs/stb_vorbis), fonts (FreeType + HarfBuzz, or stb_truetype for the MVP).

## Risks

| Risk | Mitigation |
|---|---|
| Wuffs v0.4 is tagged alpha | Pinned commit; JPEG, TGA and QOI exist only in v0.4. PNG, BMP and GIF are also in the stable v0.3 if v0.4 misbehaves. |
| `volery_wuffs.o` is built by gcc/clang; MSVC can't link it | Volery's Windows path is mingw gcc (CI). MSVC would need a `.obj` build step. |
| The move to `pkg/` changes V's import-identity rules (`pkg/internal/internal.v` note) | First V build of the root `volery` module and the examples |
