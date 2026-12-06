# Phase 14 — Experimental and gap register

> **Status:** done on macOS 2026-12-05 ([report](../../tasks/05-12-26-phase-14-experimental-and-gap-register-report.md); Metal references of two pending recipes owed) · approved 2026-12-05 · Mohammed. The four decisions in §8 were taken as recommended (plan decisions 1–4).
> **Roadmap:** [Phase 14](../../roadmap.md#phase-14--experimental-and-gap-register) · **Decisions exercised:** D14 (sokol gaps), D15 (GLES3/compute tiers), D16 (binding arrays), D21 (audio)
> **Bevy reference:** `docs/bevy/05-render-core.md` (§ sokol gaps, timestamp queries, mesh shaders, ray tracing), `06-pbr-lighting-effects.md` (meshlets, Solari), `08-math-media-platform.md` (audio decoders)
> **Upstream sources:** Bevy 0.20.1 at `.ref/bevy` (`crates/bevy_render/src/diagnostic/{internal.rs,tracy_gpu.rs}`, `crates/bevy_solari`, `crates/bevy_pbr/src/meshlet`, `crates/bevy_anti_alias/src/dlss`, `examples/{3d/solari.rs,3d/meshlet.rs,shader_advanced/mesh_shader_intro.rs,no_std/library}`, `crates/bevy_audio/Cargo.toml` (`aac`, `mp4` through symphonia))

## 1. Goal

The features Bevy itself marks experimental, plus the hard gaps the earlier phases
recorded. Every item is its own small spec (§5) and can be dropped or deferred on its
own; the phase is done when each item is built, dropped or deferred with a reason. At
the end a Volery developer gets GPU times in render diagnostics, Metal-only features
(ray queries, mesh shaders) through a documented native-API escape hatch, a
`-freestanding` build of `ecs`, `math` and `app`, and AAC/MP4 audio. WebGPU on the web
waits for Phase 12's web build.

## 2. Scope

| Item | What | Bevy source | Proposed |
|---|---|---|---|
| Native-API escape hatch | Metal glue in our own code: device, queue, the open encoder, raw resource handles (`sg_mtl_query_*`), a pre-frame command buffer on sokol's queue, `sg_reset_state_cache` after native calls; MSL from our GLSL through glslang → SPIRV-Cross with the extension flags | wgpu `as_hal` | Keep (foundation) |
| GPU timestamp queries | GPU times in `RenderDiagnosticsPlugin` (`render/<span>/elapsed_gpu`) and Tracy GPU zones | `diagnostic/internal.rs`, `tracy_gpu.rs` | Keep |
| Freestanding builds | `ecs`, `math`, `app` built with V `-freestanding`; Bevy's `no_std/library` example | `examples/no_std` | Keep |
| AAC/MP4 | MP4 (ISO BMFF) demuxer and AAC-LC decoder as an audio source | `bevy_audio` `aac`, `mp4` (symphonia: LC only) | Keep |
| Mesh shaders | Task (object) and mesh shaders on Metal 3; `shader_advanced/mesh_shader_intro` | `MeshPipelineDescriptor`, `TaskState` | Keep |
| Ray tracing | Metal acceleration structures (BLAS per mesh, TLAS per frame) and GLSL `GL_EXT_ray_query` → MSL | `solari/scene` | Keep |
| Solari pathtracer | Solari's reference pathtracer (`PathtracingPlugin`) | `solari/pathtracer` | Keep |
| Solari realtime | ReSTIR DI/GI, world cache, specular, denoising (~2.5k lines WESL + ~1.3k lines Rust) | `solari/realtime` | Defer |
| Meshlets | Virtual geometry: meshoptimizer + METIS build, software raster with 64-bit atomics, visibility buffer, two-pass occlusion culling, indirect dispatch (~5.9k lines Rust + shaders) | `pbr/meshlet` | Defer |
| DLSS / DLSS-RR | NVIDIA SDK on Vulkan/D3D12 | `anti_alias/dlss` | Drop |
| WebGPU on the web | sokol's WebGPU backend, WGSL from Tint (vendored C++) | wgpu WebGPU | Defer until Phase 12's web build lands |

**Out of scope:** pipeline-statistics queries (no Metal counter set on Apple GPUs);
patching sokol for any of the above (D14).

## 3. Design

### 3.1 Native-API escape hatch (`render.native_*`)

Bevy reaches the backend through wgpu's `as_hal`. sokol exposes the same handles:
`sg_mtl_device`, `sg_mtl_command_queue`, `sg_mtl_render_command_encoder`,
`sg_mtl_compute_command_encoder`, `sg_mtl_query_{buffer,image}_info` and
`sg_reset_state_cache` (and `sg_d3d11_*`, `sg_wgpu_*`, GL ids). Built in T14a:

| Layer | File | What |
|---|---|---|
| Objective-C glue | `internal/sokol_gfx/native_metal.m` (`native_stub.c` elsewhere) | feature probe, command buffers on sokol's queue, raw handles, MSL libraries, compute pipelines, shared buffers, dispatch and copy |
| V binding | `internal/sokol_gfx/native.c.v` | `native_*` wrappers |
| Shaders | `pkg/shader/compile/native_notd_volery_precompiled_shaders.v` (types in `native_types.v`; a stub under `-d volery_precompiled_shaders`, Phase 12) | `native_msl(source, stage, name)`: GLSL (`#version 460`, Vulkan rules) → glslang with Vulkan 1.3 / SPIR-V 1.4 (`glslang.compile_native`; task and mesh stages added) → SPIRV-Cross MSL 3.1, bindings kept |
| Engine API | `pkg/render/native.v` | `NativeFeature`, `native_supports`, `native_submit`, `native_render_encoder`, `native_compute_encoder`, `native_reset_state`, `GpuBuffer.native_handle`, `Texture.native_handle`, `NativeLibrary`, `NativeComputePipeline`, `NativeBuffer`, `native_dispatch`, `native_copy_buffer` |

It lives in `render` rather than a submodule because `render`'s own diagnostics
(timestamps) use it, and only `render` may import `internal.sokol_gfx`.

```v
lib := render.NativeLibrary.compile(src, .compute, 'trace')!   // GLSL with GL_EXT_ray_query
pipeline := render.NativeComputePipeline.new(&lib)!
render.native_submit(fn (cmd voidptr, user voidptr) {
	j := unsafe { &Job(user) }
	render.native_dispatch(cmd, &j.pipeline, [j.out.handle], [1, 1, 1]!, [64, 1, 1]!)
}, job, true)!
```

Ordering rule (from sokol's source): sokol creates and **enqueues** the frame's command
buffer at the frame's first pass (`_sg_mtl_acquire_cmd_buffer`). A `native_submit` before
that runs before the frame (acceleration-structure builds, a start timestamp); one after it
runs after the whole frame. Work inside a sokol pass uses sokol's open encoder and ends with
`native_reset_state`. sokol's frame buffer holds unretained references, so native objects
must outlive the frame that uses them. Other backends report no features (D3D11 and GL
timestamps come in T14b).

The glslang glue takes the native target as a flag bit on the existing entry point, so
checkouts whose `volery_glslang.o` predates T14a still link; native compiles then fail
with glslang's message until `v run tools/deps.vsh` rebuilds the object.

### 3.2 GPU timestamps

Bevy writes timestamps at pass and encoder boundaries (`TIMESTAMP_QUERY_INSIDE_*`) and
records `render/<span>/elapsed_gpu`. Built in T14b (`pkg/render/gpu_timer.v`,
`internal/sokol_gfx/timer*.{c,c.v}`, Metal part in `native_metal.m`): a `GpuTimer` with
mark slots read back a few frames later; `RenderDiagnosticsPlugin` creates it on the first
frame with a device and logs what it measures.

| Backend | How | What is recorded |
|---|---|---|
| Metal (Apple GPUs) | Counter sampling only `AtStageBoundary` (probed on the M4), and sokol owns the pass descriptors, so each mark is its own command buffer with a one-word blit whose encoder start is sampled | `render/frame/elapsed_gpu` |
| GL 4.3 | `glQueryCounter(GL_TIMESTAMP)` at frame start and end and around each `time_span` | frame and every stage (untested: Linux) |
| GL 4.1 on macOS | The driver (layered on Metal) reports 0 timestamp bits and returns 0s; the timer is not created | CPU times only |
| D3D11 | `D3D11_QUERY_TIMESTAMP` per mark, `TIMESTAMP_DISJOINT` per frame | frame and every stage (untested: Windows) |
| GLES3, dummy | no queries | CPU times only |

Two Metal findings shape the frame marks, each measured with a probe:
- Metal overlaps command buffers that share no resources: marks around 9 ms of compute read
  0.15 ms. A mark that copies a few bytes from what the preceding work wrote is ordered after
  it by hazard tracking (marks then read 8.46 ms against the compute buffer's own 8.45 ms).
  The end mark reads the last window's depth texture (written by the swapchain pass, the
  frame's last); the start mark reads the same texture of the previous frame.
- A start mark committed when the render schedule starts runs at once, while the CPU is still
  encoding the frame, so the GPU time included CPU time. The start mark is enqueued before
  sokol's frame and committed after `sg_commit`; anything that waits for the GPU mid-frame
  (`native_submit` with wait, Metal readback) commits held marks first.

Tracy (`-d volery_trace_tracy`): finished spans go to a Tracy GPU context (`log.gpu_context`,
`log.gpu_zone` over `internal/tracy`), Bevy's `tracy_gpu.rs`. Bevy skips Metal there because
of a wgpu freeze; ours works on Metal. D3D11 has no GPU clock outside queries, so it gets no
Tracy context.

### 3.3 Freestanding builds

Bevy's `no_std` means no OS (no threads, file system, environment or clock) but with
`alloc`. The V equivalent is `-freestanding`: on the C backend V swaps libc for a bare
runtime (`macos_bare` keeps libSystem's process start; `linux_bare` is raw syscalls, no
libc at all). Built in T14c:

| Bevy (`no_std`) | Volery (`-freestanding`) |
|---|---|
| `#![no_std]` + an `std` feature per crate | `$if freestanding` / `$if !freestanding` around the OS calls |
| Task pools without threads | `TaskPool.new` has no workers (as `-d volery_single_threaded`); `available_parallelism` is 1 |
| `Instant::set_elapsed(getter)` (`bevy_platform` fallback) | `platform.set_elapsed(getter)`; `instant_now` panics with Bevy's message without one |
| No `TerminalCtrlCHandlerPlugin` | The plugin installs no signal handler |
| No env filter, no ANSI | `log` reads no `RUST_LOG`/`VOLERY_LOG`, prints plain text through V's bare `eprint` |
| No settings files | `platform.preferences_dir()` is none |
| `bevy::platform::*` collections and sync | V's own maps, arrays and `sync` (no change) |

Found on the way:
- `ecs` and `app` imported vlib's `log` through `v fmt`'s auto-import (their logger const
  was named `log`), which pulls in `os`; `os` declares libc's `write`, which clashes with
  `macos_bare`'s own `write`. The consts are now `logger` (the memory note on this `fmt` trap
  already recommended it).
- V's bare runtimes had a panicking `qsort` and put closure thunks in non-executable
  `malloc` memory. Both fixed in compiler patch I (PATCHES.md), local only.
- The runner loop does not sleep under `-freestanding` (no OS to sleep on).

Checks: `pkg/app/testdata/freestanding_app.v` (built and run by `freestanding_test.v` with
`VOLERY_FREESTANDING_TEST=1`: clock, single-threaded pools, `math`, an observer, queries and
sorting) and `examples/no_std/library.v` (Bevy's example: delayed components through a
timer, an entity event and a generic entity observer) pass on macOS; the CI `checks` job
runs both on Linux (`linux_bare`).

### 3.4 AAC/MP4

Built in T14d as `volery.pkg.audio.aac` (V), wired into `AudioLoader` by
`pkg/audio/aac_formats.v`:

| File | What |
|---|---|
| `bits.v`, `huffman.v` | MSB-first bit reader; binary Huffman trees from the ISO code tables; spectral values with signs and escapes |
| `config.v` | AudioSpecificConfig (HE-AAC signalling falls back to the AAC-LC core), ADTS frames (one raw block per frame, ID3v2 skipped), band tables, TNS band limits |
| `ics.v` | ics_info and grouping, sections, scalefactors (intensity positions, noise energies), pulses, TNS data, spectral data, dequantization, PNS, TNS filtering |
| `filterbank.v` | IMDCT as a DCT-IV through a quarter-size complex FFT; sine and KBD windows; the four window sequences and overlap-add |
| `decoder.v` | raw data blocks (SCE, CPE, LFE, DSE, FIL, END), M/S and intensity stereo, `decode_adts`, `decode_mp4` |
| `mp4.v` | ISO BMFF boxes: the first `soun` track's `mp4a`/`esds`, `stsz`/`stsc`/`stco`/`co64` sample table, `elst` edit list, Apple's `iTunSMPB` gapless tag |
| `tables.v` | Huffman codebooks and scalefactor band offsets copied from symphonia (commit 512451e5b6bd), the only MPL-2.0 file (decision 2026-12-05) |

Loader flags as Bevy's features: `-d volery_aac` (`.aac`), `-d volery_mp4` (`.m4a`, `.mp4`),
both with `-d volery_audio_all_formats`. Bevy's loader registers no extension for these
features; Volery does and probes the bytes. Not supported (errors): AAC Main, SSR and LTP
object types, 960-sample frames, coupling channel elements, program config elements, more
than two channels, fragmented MP4. Correlated PNS noise between paired channels is not
reproduced (rare).

Checks: Apple's encoder (`afconvert`) fixtures with clicks, so short windows and order-7
TNS occur, against afconvert's decodes: M4A 89.6 dB, ADTS 90.2 dB SNR (16-bit rounding).
FFmpeg's decode of the same file matches afconvert's to 1e-9 relative, which settled the
one apparent mismatch: the 16-bit references clip the click peaks. 60 s of stereo decodes
in 0.57 s (`-prod`).

### 3.5 Mesh shaders

Built in T14e. GLSL task and mesh stages (`GL_EXT_mesh_shader`, `taskPayloadSharedEXT`,
`perprimitiveEXT`, `gl_CullPrimitiveEXT`) go through `native_msl` to MSL object, mesh and
fragment functions (the vendored SPIRV-Cross handles all three). `render.NativeMeshPipeline`
(Bevy's `MeshPipelineDescriptor`: optional task, mesh, fragment; colour and depth formats and
sample count of the pass; reverse-Z greater-equal; back-face culling) is a Metal
`MTLMeshRenderPipelineDescriptor`; sokol pixel formats map through sokol's own
`_sg_mtl_pixel_format`, which is in the same C translation unit (sokol unpatched).
`render.native_draw_mesh_tasks` (Bevy's `draw_mesh_tasks`) draws from a view draw hook through
sokol's open render encoder, with the uniforms set by `set{Object,Mesh,Fragment}Bytes` at
buffer 0, then resets sokol's state cache.

`examples/shader_advanced/mesh_shader_intro.v` ports Bevy's example; shaders in
`assets/shaders/mesh_shader_intro/*.glsl`. Divergence: Bevy lets the workgroup count grow past
the GPU limit, where every cube vanishes; Metal rejects mesh grids over 1024 workgroups, so the
task shader launches none past 10³, which looks the same. Without Metal mesh shaders the
example logs a warning and shows the scene.

### 3.6 Ray tracing and Solari's pathtracer

Native layer, built in T14f (`pkg/render/raytracing.v`, Metal glue in `native_metal.m`):

| Volery | Bevy | Metal |
|---|---|---|
| `NativeBlas.build(positions, indices)` | `Blas` (BlasManager) | primitive acceleration structure over indexed float3 triangles, opaque, built on its own command buffer (waits) |
| `NativeTlas.build([NativeTlasInstance{blas, transform, user_id, mask}])` | `Tlas` | instance structure with `UserID` descriptors; `math.Affine3` is `MTLPackedFloat4x3` as is |
| `native_dispatch_with_tlas(cmd, pipeline, buffers, tlas, index, ...)` | ray-query compute passes | `setAccelerationStructure` plus `useResource` for every instanced BLAS |
| GLSL `GL_EXT_ray_query` through `NativeLibrary.compile` | WESL `ray_query` | MSL `raytracing::intersection_query` (SPIRV-Cross) |

Ray-query results map as Bevy's shaders expect: `rayQueryGetIntersectionInstanceCustomIndexEXT`
is the instance's `user_id`, `...InstanceIdEXT` its index in the TLAS.

Scene layer and pathtracer, built in T14g as `volery.pkg.solari` (Bevy's `bevy_solari`):

| Volery | Bevy |
|---|---|
| `RaytracingMesh3d{mesh}` | `RaytracingMesh3d` |
| `RaytracingScenePlugin{texture_size}`, `SolariPlugins` (scene only; realtime lighting deferred, T14h) | `RaytracingScenePlugin`, `SolariPlugins` |
| `PathtracingPlugin`, `Pathtracer{reset}` | the same |
| `SnapshotScene` (main world, `Last`): instances, meshes packed once, materials, material images resized to layers, directional lights, pathtracer cameras | Solari's extract systems |
| `BuildRaytracingScene` (render schedule, `extract_commands`): BLAS per mesh, TLAS per frame (user id = instance), vertex/index buffers, materials, transforms, instance geometry, light sources, directional lights, the texture array | `BlasManager`, TLAS build, `RaytracingSceneBindings` |
| `pkg/solari/shaders/pathtracer.glsl`: Bevy's pathtracer with its scene bindings, BRDF and light sampling, self-contained GLSL | `pathtracer.wesl`, `scene/{bindings,brdf,sampling}.wesl` |
| A batch hook at the first pre-tonemapping stage dispatches inside a sokol compute pass and returns its rgba16f output | `pathtracer` node after the main pass, before tonemapping |

Ordering: the scene build waits for its acceleration-structure builds, so it runs at the start of
the render schedule (before the frame's first pass is enqueued), and only once the device is
set up. The pathtracer dispatches on sokol's own compute encoder, so it is ordered with the frame.

Divergences: no binding arrays (D16: one vertex buffer, one index buffer, one rgba8 2D array
texture of all material textures at `texture_size`², sRGB decoded in the shader, nearest
resampling); BLAS/TLAS built and waited for on the CPU's request; F_AB is Bevy's polynomial
approximation (no DFG LUT); no environment map light (misses are black); the sun's angular size
is Bevy's default (Volery's `DirectionalLight` has no `sun_disk_angular_size`); the accumulation
also restarts when the camera moves; emissive meshes over 65535 triangles are skipped with a
warning (Bevy panics).

## 4. C dependencies

None new for the items proposed to keep. Metal, QuartzCore and Foundation are already linked.
Deferred items would add meshoptimizer (MIT) and METIS (Apache-2.0) for meshlets, Tint
(Apache-2.0, part of Dawn) for WebGPU; DLSS needs NVIDIA's proprietary SDK.

## 5. Tasks

| Id | Task | Test | Estimate (agent) |
|---|---|---|---|
| T14a ✓ | Native-API escape hatch (§3.1) | Unit tests: probe features, raw handles round-trip, a pre-frame command buffer runs before the frame (readback) | ~1 h, 6–10 build/test cycles |
| T14b ✓ | GPU timestamps (§3.2), Tracy GPU zones | `render/frame/elapsed_gpu` > 0 and < CPU frame in a headless-window test; GL/D3D11 compiled only | ~1–1.5 h, 8–12 cycles |
| T14c ✓ | Freestanding `ecs`/`math`/`app` (§3.3), `no_std/library` example | `-freestanding` builds of the three modules in a focused test script; the example's host runs | ~1–2 h, 10–20 cycles (V `-freestanding` is thin, may need a compiler patch) |
| T14d ✓ | AAC/MP4 (§3.4) | Files encoded by macOS `afconvert`, compared with `afconvert`'s own decode (SNR bound); malformed-input tests | ~2.5–4 h, 20–30 cycles |
| T14e ✓ | Mesh shaders (§3.5), `mesh_shader_intro` | MSL compiles; the example renders (screenshot recipe pending) | ~1.5–2.5 h, 12–20 cycles |
| T14f ✓ | Ray tracing scene (§3.6) | BLAS/TLAS built; a ray-query compute test hits known geometry | ~2–3 h, 15–25 cycles |
| T14g ✓ | Solari pathtracer, `3d/solari` (pathtracer mode) | Accumulates without NaNs; screenshot recipe pending | ~2–3 h, 15–25 cycles |
| T14h | Solari realtime | — | Deferred (decision 1): ~6–10 h, 50–80 cycles |
| T14i | Meshlets | — | Deferred: ~8–14 h, 80–120 cycles |
| T14j | DLSS / DLSS-RR | — | Dropped |
| T14k | WebGPU on the web | — | Deferred: ~4–8 h, 20–40 cycles after Phase 12 web |
| T14z ✓ | Phase report, roadmap and gap register updated | — | ~20 min |

Proposed order: T14a → T14b → T14c → T14d → T14e → T14f → T14g → T14z. The hatch
first because timestamps, mesh shaders and ray tracing all sit on it; timestamps
first after it because it is the smallest real user of the hatch; then the two items with
no GPU risk; then the GPU-heavy ones in increasing size.

## 6. Acceptance

- Bevy examples: `shader_advanced/mesh_shader_intro`, `3d/solari` (pathtracer only),
  `no_std/library`, `diagnostics/log_diagnostics` with GPU times. Not ported:
  `3d/meshlet`, `stress_tests/many_meshlet_materials`, `3d/solari_reflections`
  (realtime Solari), DLSS paths in `anti_alias`.
- Unit tests per task (§5), all on macOS; GL 4.3 and D3D11 timestamp code is compiled
  and its runs go to `tasks/30-11-26-non-macos-verification-todo.md`.

## 7. Rust-shaped designs replaced

| Bevy | Why Rust | Volery |
|---|---|---|
| `#![no_std]` + `std` feature on every crate | Rust's crate-level `core`/`alloc`/`std` split | V `-freestanding` and `$if freestanding` gates in the three modules |
| wgpu `as_hal` closures with backend generics | Type-safe access to the HAL behind one API | Plain functions over sokol's native getters; backend picked at compile time as everywhere else |

## 8. Decisions

| # | Question | Decision (2026-12-05, as recommended) |
|---|---|---|
| 1 | Keep, defer or drop each item | Keep T14a–T14g; defer realtime Solari, meshlets, WebGPU; drop DLSS |
| 2 | Order | §5 order |
| 3 | Timestamps on Metal: whole-frame only, or patch sokol for per-pass | Whole-frame (D14 stays); per-pass on GL and D3D11 |
| 4 | Hardware/OS this Mac lacks | DLSS (NVIDIA, Windows/Linux); the Vulkan side of the hatch (Linux/Windows; sokol's Vulkan backend is not one we ship); GL/D3D11 timestamp runs. Everything kept runs on the M4 |

## 9. Risks and open questions

- V `-freestanding` needed compiler patch I (qsort, closure pages); upstream only with the user's go.
- Web closure pools (patch G, 256 per function type): long-lived engine records (CF1) and the engine's commands and asset loads (CF2) make no closures, but a program's own capturing closures (passed to `queue`, `Scope.spawn`, `par_for`) are never destroyed, so one that makes many per frame runs a pool out; `queue_command` records avoid it, or `--closure-pool` grows.
- SPIRV-Cross's MSL output for ray queries and mesh shaders is less used than its
  other paths; a shader-compiler bug would be worked around in GLSL, not patched.
- Raw Metal work inside sokol's encoder depends on `sg_reset_state_cache` covering
  every binding we touch (D14).
- Solari's scene bindings on argument buffers (D16) are the largest unknown in T14g.
