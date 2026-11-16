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
