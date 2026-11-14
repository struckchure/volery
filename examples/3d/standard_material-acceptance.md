# I3 unlit StandardMaterial native acceptance

This is a first-slice probe, **not physical PBR acceptance**. It registers
`pbr.PbrPlugin`, renders a real cuboid through canonical mesh phases, mutates
the **same material asset** from opaque to mask to blend, and requests captures
with `render.Screenshot`. No alternate render context, pass or device is used.

## Status

Focused acceptance ran on 14 November 2026:

- Canonical focused generation: 176 engine + 34 example-material variants
  across Metal and GLSL 4.1. All baseline manifest roots remained included;
  only the new StandardMaterial root used cuboid × discard yes/no tuples.
- `VJOBS=2 V_MACOS_V3_NO_FALLBACK=1 v -nocache -W -cc cc test pbr material render`:
  **9/9 test files passed**, including generic materials and exposure contracts.
- Metal: **passed** MSAA off, MSAA4, HDR+MSAA4 with direct phase-count assertions
  and the CPU-reference patch checks.
- GLSL 4.1: the same three configurations **passed with immediate presentation**
  (`SDL_VIDEO_DRIVER=cocoa VOLERY_PROBE_NO_VSYNC=1`). Default-vsync execution
  remains blocked; see the limitation below.
- Existing Phase 5 Metal screenshot gate: **8/8 passed, pixel-identical** to
  the existing references (zero differing pixels, zero maximum channel delta).
  No references were updated.

This is focused I3 evidence, not full-manifest generation, physical PBR or the
repository-wide acceptance gate. Compiler jobs remain coordinator-owned.

## Preconditions and execution

Run from the repository root with native SDL/Sokol dependencies installed and
the pinned V version. Engine shader variants must include the new
`pbr::render::standard_material` module and canonical compositing modules.
Do not launch the full manifest generator casually: the new concrete module's
full matrix is 1280 variants per dialect. The integration coordinator may first
generate the focused tuples below into the canonical VariantTable.

The cuboid requests `VERTEX_POSITIONS`, `VERTEX_NORMALS`, and `VERTEX_UVS_A`;
verify the current cuboid layout before generating. Mask additionally requests
`MAY_DISCARD`. No in-shader tonemap/dither defs are requested because this probe
explicitly disables tonemapping. GLSL 4.1 additionally requests
`PER_OBJECT_BUFFER_BATCH_SIZE=64u`; other dialects use canonical storage.
HDR and MSAA change actual pipeline target descriptors, not shader defs.

After generation and compiler-slot approval:

```sh
mkdir -p build
v -W -o build/standard_material examples/3d/standard_material.v
VOLERY_INTERACTIVE=0 build/standard_material
VOLERY_INTERACTIVE=0 VOLERY_PROBE_MSAA=4 build/standard_material
VOLERY_INTERACTIVE=0 VOLERY_PROBE_HDR=1 VOLERY_PROBE_MSAA=4 build/standard_material
```

For an explicit GLSL 4.1 immediate-presentation diagnostic on macOS:

```sh
v -nocache -W -cc cc -d volery_gl -o build/standard_material_gl examples/3d/standard_material.v
SDL_VIDEO_DRIVER=cocoa VOLERY_INTERACTIVE=0 VOLERY_PROBE_NO_VSYNC=1 build/standard_material_gl
```

`VOLERY_PROBE_TRACE=1` prints plugin/runner/startup/update stages to stderr.
`VOLERY_PROBE_NO_VSYNC=1` changes this probe's window to immediate presentation;
it does not modify SDL, the renderer, or the engine's default window behavior.
The normal SDL runner exits through an AppExit message, not ScriptedInput
(which intentionally disables native surfaces).

Execute on each supported native backend using that backend's normal build
configuration. Do not call a Metal-only result GL or D3D11 evidence.
The runner exits after 28 frames. Each invocation overwrites only its three
captures under ignored `build/standard-material/`; retain copies per backend and
configuration if evidence must be compared later.

## CPU reference and failure conditions

The material has linear RGBA `(0.2, 0.6, 0.9, 0.25)` over linear black.
The camera is fixed orthographic, with no tonemapping or dither:

| Capture | Expected center RGB, linear | Reason |
| --- | --- | --- |
| `opaque.png` | `(0.2, 0.6, 0.9)` | opaque forces alpha 1 |
| `mask.png` | `(0, 0, 0)` | alpha 0.25 is below cutoff 0.5 |
| `blend.png` | `(0.05, 0.15, 0.225)` | source × 0.25 over black |

The probe decodes the composited PNG using canonical image decoding and
converts this CPU linear reference to sRGB. Every channel in a center 5×5
patch must match within four 8-bit levels; a separate background patch must
remain black. This allows ordinary sRGB/HDR/resolve quantization, not a
self-approved golden screenshot. Missing images or an undrawn opaque/blended
mesh fail. The mask image proves that the low-alpha mesh discards. In addition,
the probe checks the preceding completed frame's actual canonical phase entity
counts at each stable capture point: `(opaque, mask, transparent)` must be
`(1,0,0)`, `(0,1,0)`, then `(0,0,1)`. This verifies removal from retained phases
directly; the material is stable for four frames before each check. No
alpha-channel comparison is claimed.

Success prints `STANDARD_MATERIAL_I3_PASS`. Require zero Sokol validation
errors and no missing shader variant or pipeline errors in the run log in
addition to this pixel check. A pixel pass alone is not complete acceptance.

### Open macOS GL vsync limitation

Default-vsync GL runs stalled on update0 and were bounded at 25 seconds.
The unchanged Phase 5 `examples/window/clear_color.v` GL baseline also timed
out. A process sample localized the probe's main thread to:

`PresentWindows.run -> RenderContext.draw_window -> RenderDevice.present ->
sdl3.gl_swap_window -> Cocoa_GL_SwapWindow -> SDL_WaitConditionTimeoutNS ->
pthread_cond_wait`.

Immediate presentation bypassed that wait and passed every probe configuration.
This is evidence for the material shader, ub3 packing, GL uniform mesh batches,
phase transition and readback under that presentation mode, **not** a fix or
acceptance of default-vsync GL. No production workaround was added.
The binary's LC_RPATH points at the cached SDL 3.4.0 prefix used for compilation.
A repeat with explicit `DYLD_LIBRARY_PATH` and `DYLD_PRINT_LIBRARIES=1` confirmed
that exact cached runtime was loaded (not Homebrew SDL 3.4.20) and still stalled
on update0. A final controlled repeat after the Metal regression gate exited,
with no other active native windows or compilation job, also timed out after
25 seconds at update0. Competing test windows therefore do not explain the
observed stall.

## Existing Phase 5 regressions

After merging this adapter, preserve the established shader screenshot gate
and references rather than regenerating reference images to accept a failure.
At minimum exercise:

- `examples/shader/shader_material.v`: generic uniform + texture + blend.
- `examples/shader/shader_defs.v`: generic key/specialize variants.
- `examples/shader/animate_shader.v`: globals binding.
- `examples/shader/fallback_image.v`: generic fallback texture dimensions.
- `examples/shader_advanced/custom_vertex_attribute.v`: vertex-layout override.
- The existing custom-phase/instancing/specialized-mesh-pipeline examples.

Use `tools/screenshots.vsh` with the matching existing `examples/ci/*.ron`
configs and approved references; report actual backend/check results. Their
capture workflow is separate from this probe's CPU-reference check. Finish
with the coordinator's exact `v run tools/check.vsh` gate before any commit.

The focused Metal regression command actually run was:

```sh
V_MACOS_V3_NO_FALLBACK=1 VJOBS=2 v -nocache -cc cc run tools/screenshots.vsh --backend metal --vflags '-nocache -cc cc' shader_material shader_defs animate_shader fallback_image custom_vertex_attribute custom_shader_instancing specialized_mesh_pipeline custom_phase_item
```

The tool uses its established `VOLERY_SINGLE_THREADED=1` capture policy. This
is not evidence for default-executor screenshot determinism or GL/D3D11
regression acceptance.

Physical lighting, textures, alpha-to-coverage, material culling/depth bias and
full Phase 6–7 acceptance remain pending in
[`tasks/14-11-26-i3-standard-material-render-todo.md`](../../tasks/14-11-26-i3-standard-material-render-todo.md).
