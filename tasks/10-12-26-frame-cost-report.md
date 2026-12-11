# Frame cost report (PF13, PF14)

Plan: [build and runtime performance](10-12-26-build-and-runtime-performance-plan.md), group D.
Machine: Apple M4, 10 cores, 16 GB, macOS 26.5, 120 Hz display. Bench runs:
`VOLERY_BENCH_SECS=4 VOLERY_BENCH_WARMUP=3` (some older ones 3/2), each through
`tools/slot --exclusive`, 3 runs, median shown.

## What the bench mode prints now

Next to the `VOLERY_BENCH` line, bench mode prints
`VOLERY_BENCH_STAGES frames=<n> <key>=<ms> ...`: the mean milliseconds per
frame of every main-world schedule (`schedule.<label>`), of extraction
(`extract.RenderApp`), of the render stages (`prepare_view`, `main_pass`, one
key per post-processing stage, `render_views`, `swapchain_pass`, `commit`),
of the waits (`drawable_wait` in `[CAMetalLayer nextDrawable]`, `frame_wait`
on sokol's in-flight semaphore) and of the GPU (`gpu`, Metal only, from each
command buffer's GPU start and end times). After those come `hidden` and
`unfocused` (share of frames with an occluded or unfocused window) and the
process's CPU counters per frame: `cpu_ms`, `minstr` (millions of
instructions), `mcycles`, `ghz` and `pcore` (share of cycles on performance
cores). `VOLERY_BENCH_SYSTEMS=<n>` adds a line with the n slowest systems.

The spans live in `volery.log` (bench_spans.v). With bench mode off they cost
one load of a global per span site (`tracing()` used to be a constant
`false` in builds without tracing). The `VOLERY_BENCH` line is unchanged.

## PF13: why 3d_scene measured 4 ms

It is CPU work, not GPU wait. `frame_wait` is 0.000 ms in every run and the
drawable wait is already kept out of `work_ms`. The GPU (0.9-1.6 ms per frame
for 3d_scene) runs next to the CPU, not inside `work_ms`.

The 4 ms came from three things together:

1. **Unoptimised build.** A plain `v` build of 3d_scene retires 12.3 M
   instructions per frame; a `-prod` build 3.8 M.
2. **The window was not shown.** In those runs the window was on another
   Space or covered (probe: `visible=0.00`, 0 of 600 drawables presented).
   macOS then holds the app to 120 fps and runs it mostly on efficiency
   cores at 1.5-1.9 GHz (`pcore` 0.00-0.20). The same 12.3 M instructions
   take 2.9-4.0 ms there and 1.47 ms in a visible run (3.2 GHz, `pcore`
   0.86). `minstr` is the figure to compare across runs, not `work_ms`.
3. **Light-to-cluster assignment.** `pbr.ExtractPhysicalLighting` tests every
   light against all 3,456 cluster cells each frame. In an unoptimised build
   that was 1.3 ms, the largest single system.

The busier scenes that measured 1.5-2 ms were visible, or `-prod`, runs.
`-prod` 3d_scene and lighting both do about 1.3 ms of work (3.8 M
instructions), and move_sprite about 0.8 ms (1.6 M).

### Top costs (unoptimised build, window not shown, after the fix below)

| example | work_ms | minstr | top three |
|---|---|---|---|
| 3d_scene | 2.65 | 10.24 | extract 1.16 (ExtractPhysicalLighting 0.95); render_views 0.63 (prepare_view 0.36, main_pass 0.09); main schedules 0.60 (PostUpdate 0.30, PreUpdate 0.15) |
| lighting | 3.04 | 11.96 | extract 1.32 (ExtractPhysicalLighting 1.11); main schedules 0.60; render_views 0.60 (prepare_view 0.35) |
| 2d/move_sprite | 1.47 | 4.40 | main schedules 0.81 (PostUpdate 0.39, PreUpdate 0.17); render_views 0.15; extract 0.10 (swapchain_pass 0.09) |

`-prod` builds, same runs' shape: 3d_scene work 1.32 ms, extract 0.24-0.30,
main schedules 0.22, render_views 0.39-0.46, GPU 0.95 ms.

### What changed

Two small fixes on the light-assignment path, both hot only because they
run once per cell and light every frame:

- `light.ClusterGrid.assign_lights_flat` converts the lights to f64 once
  instead of once per cell, writes out the sphere-box test without vector
  temporaries, and reserves the index list for one light per cell instead
  of growing it by doubling.
- `pbr.pack_physical_lighting_into` reads a flat assignment through its
  offsets instead of taking a slice per cell.

Effect, unoptimised build, medians of 3 (window not shown in both):

| example | minstr before | after | extract.RenderApp before | after |
|---|---|---|---|---|
| 3d_scene | 12.26 | 10.24 | 1.87-2.00 ms | 1.01-1.23 ms |
| lighting | 14.50 | 11.96 | 2.44-2.63 ms | 1.32-1.66 ms |

In `-prod` builds the change is within noise (3d_scene 3.83 -> 3.81 M
instructions, 1.32 -> 1.36 ms work): the C compiler already removes that
overhead. Captures and PASS checks of 3d_scene and lighting are unchanged.

### What remains

- ExtractPhysicalLighting still re-assigns every light to every cell each
  frame although nothing moved. Caching the assignment when lights and
  the view do not change would remove most of it; not small, not done.
- move_sprite's PostUpdate (0.39 ms unoptimised) is the next thing to look
  at for 2D; not examined.

## PF14: blocking in nextDrawable

Two separate effects.

**Locked at 120 fps: the OS.** Every run whose window is not on screen
(another Space, covered, display off) is held to the refresh rate. Evidence
from a probe build (NSApplication / NSWindow state and the drawables'
presented handlers, kept out of the commit): runs locked at 120 fps had
`visible=0.00`, `key=0.00` and 0 of ~600 drawables presented; every visible
run went above 120. `nextDrawable` simply does not return faster than the
window server takes frames from a window it is not showing. Neither
`NSProcessInfo beginActivity` (latency-critical) nor a user-interactive QoS
on the main thread changed it (3.3-3.6 ms work, 120 fps in all four
variants). The bench mode now flags this through `hidden`/`unfocused` and
`ghz`/`pcore`; a window that was never shown gets no occlusion event, so
`hidden` can read 0.00 while the window is not visible. The fresh
runs of this session (10:2x) were all of this kind: 120 fps in all nine.

**Without display sync, ~134 fps instead of 400: three drawables.** With
the default `maximumDrawableCount` of 3, a finished frame queues behind
another; the window server takes queued frames one per refresh and drops
10-20 % of them, and `nextDrawable` waits (5.6 ms per frame; the `gpu`
figure, 6.4 ms, includes the frame's wait for its drawable). With two
drawables, one on screen and one being drawn, nothing queues.

3d_scene, unoptimised, window visible and focused, display sync off:

| layer setting | fps (median) | work_ms | presented / rendered |
|---|---|---|---|
| maximumDrawableCount 3 (default) | 134 (5 runs) | 1.96 | 87-97 % |
| maximumDrawableCount 2 | 412 (5 runs) | 1.11 | 99.9 % |

Kept: `volery_sdl_set_layer_display_sync` sets the layer's
`maximumDrawableCount` to 2 when display sync is off and back to 3 when it
is on. Normal runs use display sync (FIFO), so they keep 3 drawables and
behave as before.

Tried and not kept:

- Releasing the drawable right after presenting (shorter drawable
  lifetime): mixed, 1,979 -> 3,363, 4,436 -> 4,053 and 3,102 -> 3,078
  frames in paired runs with two drawables; no help with three.
- Acquiring the drawable late: already the case. The drawable is taken
  after `render_views`, right before the swapchain pass.

Untested: `allowsNextDrawableTimeout = NO` (the switch existed in the probe
build but no clean visible run was taken).

## Untested

- macOS only. The Metal probes have stubs for other backends
  (glue_metal_stub.c); D3D11, GL and Vulkan builds were not compiled here.
- The fresh measurements of this session (10:2x) all had the window out of
  sight; the visible-window figures are from the previous evening's runs
  (21:46-22:09) with the probe build.
