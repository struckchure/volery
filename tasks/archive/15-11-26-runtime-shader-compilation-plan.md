# Plan: run-time shader compilation (the way up to option C)

Written 2026-11-15. Task list: [15-11-26-runtime-shader-compilation-todo.md](15-11-26-runtime-shader-compilation-todo.md).

## Problem

`tools/shaders.vsh` compiles every combination in `shaders/variants.manifest` ahead of time with sokol-shdc, and `shaders/gen/variants.v` embeds them all. After the Phase 6–7 landing that is 23,840 variants: 1.6 GB of sources, a 61 MB V file, and builds of every render program passing V's 10 GiB memory limit.

## Goal (option C)

Do what Bevy does: compile a variant only when a pipeline first asks for it, at run time, and cache the result. The variant product then stops mattering and shader hot reload becomes possible. With C allowed, the compiler is **glslang** (GLSL to SPIR-V) plus **SPIRV-Cross** (SPIR-V to MSL, HLSL 5 and GLSL 410/430, with reflection), the same pair sokol-shdc is built on.

## What exists

- `pkg/shader` already preprocesses and composes GLSL at run time (`compose.v`: imports, `#ifdef`s, `DefSet`; `ShaderCache`).
- Every lookup goes through one function: `RenderContext.make_shader(module, defs)` → `VariantTable.get(module, dialect, defs)` → `shader_desc(variant)` (`pkg/render/shader_library.v`, `shader_desc.v`). Callers cache the result.
- `pkg/shader/reflection.v` reads sokol-shdc's YAML reflection into `ShaderVariant` (attributes, uniform blocks, views, samplers).

## Steps

| Step | What | Result |
|---|---|---|
| **S1. Variants on disk** | `shaders.vsh` stops writing the embedded table. It writes the variant files it already writes, plus a small per-dialect index (key → files, reflection). At run time a `VariantStore` behind `VariantTable.get` loads the device's dialect index, and reads a variant's sources the first time it is asked for. Assets resolve as today (`VOLERY_ASSET_ROOT`, else the current directory). | Builds no longer embed shaders: the 10 GiB problem goes away with no shader changes. Disk use and `shaders.vsh` time are unchanged. |
| **S2. The store becomes a cache** | Key each stored variant by module, defs, dialect, composed-source hash and compiler version; a stale or missing entry is reported as a miss, not an error. | The same files can be written by the build (S1) or at run time (S5). |
| **S3. Vendor the compiler** | `vendor/glslang` and `vendor/SPIRV-Cross` submodules. `tools/deps.vsh` takes glslang's release libraries where published and builds the rest with CMake into `vendor/bin/`. | Static libraries on macOS, Linux and Windows. |
| **S4. Bindings and `shader.compile`** | `internal/glslang`, `internal/spirv_cross` (their C APIs). `compile(composed, dialect) !ShaderVariant` reproduces sokol-shdc's conventions: binding slots per stage, flattening GL uniform blocks into `vec4` arrays, HLSL registers, MSL buffer indices, and reflection into `ShaderVariant`. | Checked against sokol-shdc's output for the Phase 5 variants: same reflection, and the same screenshots on every backend. |
| **S5. Compile on miss** | `make_shader` on a cache miss: compose (existing), compile (S4), store (S2). A pipeline that isn't ready yet is skipped for that frame, as Bevy does. | Only the variants actually used are ever compiled. |
| **S6. Shrink the build step** | The manifest becomes an optional warm-up list, and the full product goes. `shaders.vsh` compiles only the listed variants, or nothing. sokol-shdc stays until S4's parity holds on CI, then is retired. | Shader build time and disk use drop to what is used. Hot reload of `.glsl` files follows. |

S1 is valuable on its own and unblocks the 2D and 3D examples. S3 and S4 are the bulk of the work. S5 and S6 are small once S4 holds.

## Risks

| Risk | Mitigation |
|---|---|
| sokol-shdc's output conventions are undocumented in places | Diff our S4 output against sokol-shdc's on every Phase 5 variant before switching; keep sokol-shdc as the reference until then |
| glslang and SPIRV-Cross are large C++ builds | Release binaries where they exist; static libraries built once into `vendor/bin/`; their C APIs mean no C++ in our bindings |
| Run-time compilation stalls the first frame that uses a variant | Pipelines are skipped until ready (Bevy's behaviour); the S6 warm-up list covers known startup variants; compiling on worker threads comes later |
| D3D11 needs HLSL bytecode | sokol compiles HLSL source with d3dcompiler at run time, as it does today; we hand it source |

## S4 decisions — 2026-11-30

The oracle is sokol-shdc itself: our libraries are at the commits sokol-tools pins (S3), and our sokol-shdc binary was built from floooh/sokol-tools `8ddcfe3` (2026-11-05, the source of sokol-tools-bin `f32f75b`). S4 ports what that sokol-shdc does for our inputs, so every variant in `shaders/gen` should come out with the same `ShaderVariant` and byte-identical stage sources. Identical sources make identical screenshots on every backend follow, so the screenshot gates only confirm the switch-over.

| Part | Where | Why |
|---|---|---|
| GLSL → SPIR-V, glslang's reflection of the bindings, the optimizer passes | `internal/glslang/volery_glslang.cc` (C++ glue, our code; built by `deps.vsh --spirv`), bound by `internal/glslang` | sokol-shdc allocates backend slots from glslang's program reflection of the live resources, which glslang's C API does not expose. The glue repeats `spirv.cc` line for line with the C++ API (parse settings, `mapIO`, `buildReflection`, the pass list). |
| Depth-texture and comparison-sampler use | `internal/spirv_cross/volery_spirv_cross.cc` (C++ glue) | sokol-shdc reads SPIRV-Cross's protected `comparison_ids`; the glue does it through a subclass. |
| SPIR-V → MSL, HLSL 5, GLSL 430/410; reflection | `internal/spirv_cross` (V bindings to SPIRV-Cross's C API) and `pkg/shader/compile` (V) | The C API wraps the same C++ calls `spirvcross.cc` and `reflection.cc` make. |
| Annotations, slot allocation, `ShaderVariant` | `pkg/shader/compile` (`volery.pkg.shader.compile`) | Ports `input.cc` for the tags our composer emits (`@vs`, `@fs`, `@end`, `@program`, `@image_sample_type`, `@sampler_type`), `BindSlotMap`, and the YAML generator's mapping. A submodule, so only programs that compile shaders link the C++ libraries. |
| Parity | `tools/shader_parity.vsh` | Compiles every variant listed in `shaders/gen/<dialect>/index.tsv` and compares with sokol-shdc's reflection and sources. (S6: the reference is built in `.cache/shader-parity/`.) |

## S5–S6 decisions — 2026-12-01

- **Where the compile happens.** `shader.VariantTable.from_sources(dirs, cache_dir, compiler)` (`pkg/shader/source.v`): on a lookup it loads the source directories once, composes the variant (`shader.compose`, as the build did), keys it with S2's `VariantCacheKey` (composed-source hash and `compile.version`), returns the stored variant or compiles it, checks its slots and stores it. `make_shader`, `cached_shader` and `shader_variant` in `pkg/render` are unchanged: they ask the table. `shader` cannot import `shader.compile` (which imports `shader`), so the compiler is passed in as a `shader.VariantCompiler`; the generated `gen` module (`build.write_source_table`) wires `compile.variant_compiler()`, with source paths relative to itself.
- **Not ready yet = compiled now.** Compiles are synchronous: about 13 ms per variant per dialect, then read from `gen/cache/` on later runs. Bevy skips a pipeline until its shader is ready; ours is always ready on the frame it is asked for, so there is nothing to skip. Compiling on worker threads (and skipping meanwhile) can come later if first-frame stalls show up; `--warm` covers known startup variants.
- **S6.** `tools/shaders.vsh` writes the tables (`--warm` compiles the manifest's variants into the store, in parallel); the 23,840-variant product, its `index.tsv` files and the sokol-shdc run are gone from the build and from `tools/check.vsh`. sokol-shdc stays fetchable (`deps.vsh --sokol-shdc`/`--path`) for two uses: `tools/shader_parity.vsh`, now opt-in, which builds its reference in `.cache/shader-parity/`, and `--spike-headers` (the Phase 0 spike's C headers; CI runs it before building the spike). Parity on Linux and Windows is owed in `30-11-26-non-macos-verification-todo.md`; the user asked for S6 now rather than after CI parity (macOS-first verification).
- **`build_test`'s every-variant sokol-shdc build** (about 20 minutes) is opt-in with `VOLERY_SHDC_TESTS=1`; `tools/shader_parity.vsh` covers the same build.
- **Tests that listed the prebuilt table** (`load_all`, `load_module`) now ask for manifest-driven def sets with `get`; `VariantTable.on_disk` remains for `build.build`'s output (the parity reference).
