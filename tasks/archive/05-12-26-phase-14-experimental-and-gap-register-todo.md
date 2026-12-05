# Todo: Phase 14 — Experimental and gap register

Written 2026-12-05. [Plan and decisions](05-12-26-phase-14-experimental-and-gap-register-plan.md) (archived with this todo).
Spec: [phase-14-experimental-and-gap-register.md](../../docs/phases/phase-14-experimental-and-gap-register.md).
Tick each item here, in the spec's task list (§5) and in the roadmap's Progress in the same commit.
Scope decided 2026-12-05 (plan decisions 1–4): T14h, T14i and T14k deferred, T14j dropped.

- [x] **T14a — Native-API escape hatch.** `render.native_*` over sokol's Metal getters;
  command buffers on sokol's queue, in-pass encoder access with state-cache reset, raw handles,
  MSL compilation with extensions. Tests: feature probe, handle round-trip, a native dispatch.
  Done 2026-12-05: `internal/sokol_gfx/native_metal.m` (+ `native_stub.c`, `native.c.v`),
  `pkg/shader/compile/native.v` (`native_msl`: glslang Vulkan 1.3 / SPIR-V 1.4 as a flag bit
  on the existing glue entry point, task and mesh stages; SPIRV-Cross MSL 3.1),
  `pkg/render/native.v`. `init_headless` passes the Metal device so offscreen Metal works.
  `native_test.v` (shader.compile): compute, `GL_EXT_ray_query` (→ `intersection_query`,
  `acceleration_structure<instancing>`) and `GL_EXT_mesh_shader` (→ `[[mesh]]`) reach MSL.
  `render/native_test.v`: dummy backend reports nothing; with `VOLERY_NATIVE_PROBE=1` it runs
  `testdata/native_probe.v` on Metal: features `[timestamps, ray_query, mesh_shader,
  atomic64, argument_buffers]` on the M4, a native compute dispatch, and a copy out of a
  sokol storage buffer through its native handle all pass. The ordering rule (sokol enqueues
  at the first pass) is from sokol's source; T14b exercises it.
- [x] **T14b — GPU timestamps.** Whole-frame on Metal (marker command buffers), per span on
  GL 4.3 and D3D11; `elapsed_gpu` diagnostics; Tracy GPU zones. Test: frame GPU time recorded.
  Done 2026-12-05: `pkg/render/gpu_timer.v`, `internal/sokol_gfx/timer.c.v`, `timer_gl.c`,
  `timer_d3d11.c`, `timer_stub.c`, Metal timer in `native_metal.m`; `RenderDiagnosticsPlugin`
  adds `BeginGpuFrame` (extract_commands) and ends the frame after `sg_commit`;
  `render/<stage>/elapsed_gpu`; Tracy GPU zones through `log.gpu_context` / `log.gpu_zone`.
  Metal marks are ordered by a read dependency and the start mark is held until the frame
  commits (spec §3.2, both found with probes). Checks: the Metal probe (`VOLERY_NATIVE_PROBE=1
  v -W test pkg/render/native_test.v`) times an 8–13 ms native dispatch at 8.8–12.7 ms inside
  its wall time; a copy of `3d/3d_scene` with `RenderDiagnosticsPlugin` logs
  `render/frame/elapsed_gpu` ≈ 1.3–4.5 ms on Metal, also built with `-d volery_trace_tracy`
  (no profiler attached); on macOS GL the timer is off (0 counter bits), CPU times only.
  `diagnostic_test`, `lifecycle_test`, `native_test`, `log/trace_test` (plain and Tracy) and
  `internal/sokol_gfx` pass. GL 4.3 and D3D11 runs listed in the non-macOS todo.
- [x] **T14c — Freestanding builds.** `ecs`, `math`, `app` with `-freestanding`;
  `examples/no_std/library`. Test: focused freestanding build script and host run.
  Done 2026-12-05: `$if freestanding` gates in `tasks` (no workers, parallelism 1), `app`
  (no Ctrl-C handler, no sleep in the run loop), `log` (no env, no colour), `platform`
  (`set_elapsed` clock getter, no preferences dir); `ecs`/`app` logger consts renamed to
  `logger` so `v fmt` stops importing vlib `log` (and `os`). Compiler patch I (PATCHES.md):
  a real `qsort` in V's bare runtimes and executable closure pages under `-freestanding`
  on macOS and Linux amd64/arm64, with a V regression test; local only. Checks:
  `VOLERY_FREESTANDING_TEST=1 v -W test pkg/app/freestanding_test.v` (5 checks),
  `v -freestanding run examples/no_std/library.v` (self-check), both on macOS; V's
  `freestanding_regressions_test.v` passes; `pkg/platform`, `pkg/tasks`, `pkg/log`,
  `pkg/app` and the log-capturing and observer `ecs` tests pass; `ecs/observers` and
  `app/headless` run. Linux (`linux_bare`, no libc) runs in the CI `checks` job, not
  dispatched yet.
- [x] **T14d — AAC/MP4.** `pkg/audio` MP4 demuxer and AAC-LC decoder. Test: `afconvert`
  fixtures against `afconvert` decodes; malformed input.
  Done 2026-12-05: `volery.pkg.audio.aac` (V; tables from symphonia under the MPL-2.0 in
  `tables.v` only, user decision 2026-12-05), `pkg/audio/aac_formats.v` (`-d volery_aac`,
  `-d volery_mp4`, `-d volery_audio_all_formats`; `aac`, `m4a`, `mp4`). MP4 trimmed by `elst`
  or `iTunSMPB` (afconvert writes the latter). Fixed on the way: the DCT-IV post-twiddle
  (`exp(-i pi k / m)`, found by checking against the definition). `aac_test.v`: DCT-IV vs
  definition, ASC parsing (LC, HE-AAC core, rejected types), M4A 89.6 dB and ADTS 90.2 dB SNR
  against afconvert (FFmpeg agrees with afconvert), truncated and corrupted streams fail with
  `aac:` errors. `aac_formats_test.v` with and without the flags; `pkg/audio` (11 files)
  passes; `audio/audio` builds. 60 s stereo decodes in 0.57 s (`-prod`).
- [x] **T14e — Mesh shaders.** Task/mesh GLSL → MSL, mesh pipelines, `mesh_shader_intro`.
  Done 2026-12-05: `render.NativeMeshPipeline`, `render.native_draw_mesh_tasks` (Metal mesh
  pipeline glue in `native_metal.m`), `examples/shader_advanced/mesh_shader_intro.v` with
  `assets/shaders/mesh_shader_intro/{task,mesh,fragment}.glsl`. `compile/native_test.v`: the
  three stages reach MSL `[[object]]`, `[[mesh]]` and fragment functions; the Metal probe builds
  the pipeline and refuses a draw outside a pass; the example's bounded run draws the cubes and
  checks the red and green ones (`MESH_SHADER_INTRO_PASS`); recipe in
  `examples/ci/pending/mesh_shader_intro.ron`. `glslang.compile_native` now names the fix
  (`tools/deps.vsh`) when an old glue object ignores the native target (found by Phase 12).
- [x] **T14f — Ray-tracing scene.** BLAS/TLAS, ray queries in GLSL → MSL. Test: ray-query hits.
  Done 2026-12-05: `pkg/render/raytracing.v` (`NativeBlas`, `NativeTlas`,
  `NativeTlasInstance`, `native_dispatch_with_tlas`), Metal acceleration-structure glue.
  Metal probe: a quad BLAS instanced twice, four rays from GLSL `GL_EXT_ray_query`: hits at
  t = 5 (user id 7, instance 0) and t = 10 (id 9, instance 1), a miss, a second hit on the
  first quad. Dummy backend: `NativeBlas.build` reports no `ray_query`. The ECS scene layer
  (`RaytracingMesh3d`, BLAS per mesh, TLAS per frame) moves to T14g with the pathtracer that
  defines its bindings.
- [x] **T14g — Solari pathtracer.** `solari/pathtracer`, `3d/solari` in pathtracer mode.
  Done 2026-12-05: `volery.pkg.solari` (`RaytracingMesh3d`, `RaytracingScenePlugin`,
  `SolariPlugins`, `PathtracingPlugin`, `Pathtracer`; spec §3.6), `pathtracer.glsl` (Bevy's
  pathtracer, bindings, BRDF and sampling in GLSL), `render.native_dispatch_in_compute_pass`
  (native dispatch on sokol's compute encoder, in frame order), `NativeBuffer.write`.
  `examples/3d/solari.v`: the many-lights scene pathtraced, 48 frames, self-check passes
  (`SOLARI_PASS`); recipe in `examples/ci/pending/solari.ron`. `pkg/solari/scene_test.v`: mesh
  packing, rejected topologies, texture layers, byte packing. Found on the way: the scene
  build must wait for the device (the first frames run before `PresentWindows` sets it up).
- [x] **T14h — Solari realtime** (deferred, decision 1). Recorded in the gap register (report, roadmap).
- [x] **T14i — Meshlets** (deferred, decision 1). Recorded in the gap register (report, roadmap).
- [x] **T14j — DLSS / DLSS-RR** (dropped, decision 1). Recorded in the gap register (report, roadmap).
- [x] **T14k — WebGPU on the web** (deferred until Phase 12's web build lands, decision 1). Phase 12 finished 2026-12-05; still deferred, in the gap register.
- [x] **T14z — Report.** Phase report, gap register and roadmap updated; plan and todo archived.
  Done 2026-12-05: [report](../05-12-26-phase-14-experimental-and-gap-register-report.md).
