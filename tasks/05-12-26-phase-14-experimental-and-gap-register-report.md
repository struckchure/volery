# Phase 14 — Experimental and gap register: report

Spec: [docs/phases/phase-14-experimental-and-gap-register.md](../docs/phases/phase-14-experimental-and-gap-register.md).
Plan and todo (archived): [plan](archive/05-12-26-phase-14-experimental-and-gap-register-plan.md),
[todo](archive/05-12-26-phase-14-experimental-and-gap-register-todo.md). Done 2026-12-05 on macOS
(Metal, Apple M4). Linux and Windows runs are listed in
[30-11-26-non-macos-verification-todo.md](30-11-26-non-macos-verification-todo.md); the reviewed
Metal references of the two new pending screenshot recipes are owed.

## Scope decisions (user, 2026-12-05)

Kept: the native-API escape hatch, GPU timestamps, freestanding builds, AAC/MP4, mesh shaders,
ray tracing and Solari's pathtracer. Deferred: realtime Solari, meshlets, WebGPU on the web.
Dropped: DLSS / DLSS-RR. Metal timestamps whole-frame only (no sokol patch). AAC tables from
symphonia under the MPL-2.0 (one file).

## What landed

| Task | What | Commit |
|---|---|---|
| T14a | Native-API escape hatch: `render.native_*` over sokol's Metal getters (command buffers on sokol's queue, open encoders, raw handles, MSL 3.1 from GLSL through glslang's Vulkan 1.3 / SPIR-V 1.4 target and SPIRV-Cross) | bfa3da4 |
| T14b | GPU timestamps: `render/frame/elapsed_gpu` on Metal (dependency-ordered marker command buffers, the start mark held until the frame commits), per-stage times on GL 4.3 and D3D11, Tracy GPU zones | 45515d4 |
| T14c | Freestanding `ecs`, `math`, `app` (`$if freestanding` gates, `platform.set_elapsed`), `examples/no_std/library.v`; compiler patch I (bare `qsort`, executable closure pages) | dda39d8 |
| T14d | AAC/MP4: `volery.pkg.audio.aac` (AAC-LC, ADTS, MP4 with edit list and `iTunSMPB`), `-d volery_aac` / `-d volery_mp4`; 89.6 and 90.2 dB SNR against Apple's decoder | f64dd15 |
| T14e | Mesh shaders on Metal: `render.NativeMeshPipeline`, `native_draw_mesh_tasks`, `shader_advanced/mesh_shader_intro` | 7e48370 |
| T14f | Hardware ray tracing on Metal: `NativeBlas`, `NativeTlas`, ray-query compute dispatch, GLSL `GL_EXT_ray_query` | 0bf9dcd |
| T14g | `volery.pkg.solari`: `RaytracingMesh3d`, the scene build, `Pathtracer`; Bevy's pathtracer in GLSL; `3d/solari` | cd46fa0 |

## Gates

| Gate | Result |
|---|---|
| Focused tests | `pkg/render/native_test.v` (dummy backend, plus the Metal probe with `VOLERY_NATIVE_PROBE=1`: features, handles, dispatch, sokol buffer copy, GPU timer, mesh pipeline, ray queries), `pkg/shader/compile/native_test.v`, `internal/glslang`, `internal/sokol_gfx`, `pkg/render/{diagnostic,lifecycle}_test.v`, `pkg/log` (plain and Tracy), `pkg/app` (with `VOLERY_FREESTANDING_TEST=1`), `pkg/platform`, `pkg/tasks`, `pkg/audio` (11 files), `pkg/audio/aac`, `pkg/solari` |
| Examples (self-checks) | `no_std/library` (normal and `-freestanding`), `shader_advanced/mesh_shader_intro` (`MESH_SHADER_INTRO_PASS`), `3d/solari` (`SOLARI_PASS`); a copy of `3d/3d_scene` with render diagnostics logs GPU frame times on Metal and with Tracy |
| V's own tests | `vlib/v/tests/freestanding_regressions_test.v` with patch I's new test |
| Screenshots | `examples/ci/pending/mesh_shader_intro.ron`, `examples/ci/pending/solari.ron`: Metal references owed (user review) |
| Linux / Windows | GL 4.3 and D3D11 timestamps, Linux `-freestanding` (CI `checks` job step, not dispatched): non-macOS todo |

## Found along the way

- sokol enqueues its frame command buffer at the frame's first pass, so native work submitted
  before it runs before the frame and after it runs after the whole frame; anything that waits
  for the GPU mid-frame would deadlock behind the uncommitted frame (builds happen at the start
  of the render schedule).
- Metal overlaps command buffers that share no resources: timestamp marks need a read
  dependency on what the frame wrote (probed: 0.15 ms of marks around 9 ms of work).
- Apple GPUs sample counters only at encoder boundaries, and Apple's GL reports no timestamp bits.
- `v fmt` had imported vlib `log` into `ecs` and `app` (a const named `log`), which pulled `os`
  into every freestanding build; the consts are `logger` now.
- V's bare runtimes had a panicking `qsort` and non-executable closure pages (patch I).
- The AAC DCT-IV needed the post-twiddle `exp(-iπk/M)`, and the only "mismatch" against Apple
  and FFmpeg was 16-bit clipping in the references.
- A stale `volery_glslang.o` ignores the native target; `glslang.compile_native` now says to run
  `tools/deps.vsh` (reported by the Phase 12 thread).

## Gap register (open after Phase 14)

| Gap | Why | Where |
|---|---|---|
| Solari realtime lighting (ReSTIR DI/GI, world cache, specular) | Deferred by decision 1: about 2.5k lines of shaders on top of the pathtracer | T14h, deferred |
| Meshlets (virtual geometry) | Deferred by decision 1: meshoptimizer and METIS, about 5.9k lines of Rust and shaders; the hatch has the pieces (64-bit atomics on Apple9, compute dispatch) | T14i, deferred |
| WebGPU on the web | Deferred by decision 1 until Phase 12's web build landed (it has now): Tint as a build-time WGSL writer beside sokol's WebGPU backend | T14k, deferred |
| DLSS / DLSS-RR | Dropped: NVIDIA GPU, Vulkan or D3D12, proprietary SDK | T14j, dropped |
| Per-pass GPU times on Metal | Needs sample buffers on sokol's pass descriptors (D14: sokol stays unpatched) | Divergence |
| Escape hatch off Metal | Ray queries, mesh shaders and 64-bit atomics have no GL/D3D11 path; a Vulkan hatch would need sokol's Vulkan backend | Divergence |
| Solari scene limits | No environment map light, no previous-frame data, nearest-resampled texture layers, sun angular size fixed | Spec §3.6 |
| AAC | AAC Main/SSR/LTP, 960-sample frames, coupling and program config elements, more than two channels, fragmented MP4 | Spec §3.4 |
| Freestanding on Windows | V has no `windows_bare` runtime | V upstream |
| Compiler patch I upstream | Local only; an upstream PR needs the user's go-ahead | PATCHES.md |
| Program closures on the web | Engine records (CF1), commands and asset loads (CF2) make no closures, but a program's own capturing closures (to `queue`, `Scope.spawn`, `par_for`) are never freed, each holding a slot of a 256-slot wasm pool (patch G); `queue_command` records or `--closure-pool` | PATCHES.md G |
