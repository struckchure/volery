# Multi-threading scoping report (PF17)

Plan: [build and runtime performance](10-12-26-build-and-runtime-performance-plan.md), group D.
Machine: Apple M4, 10 cores, 16 GB, macOS 26.5. All numbers are from `-prod`
builds in bench mode (`VOLERY_BENCH_SECS=4 VOLERY_BENCH_WARMUP=3
VOLERY_BENCH_SYSTEMS=12`), each run through `tools/slot --exclusive`, windows
visible (`hidden=0.00`). Three rounds for move_sprite, blend_modes,
tilemap_chunk and 3d_scene, one for lighting. "MT" is the default, "ST" is
`VOLERY_SINGLE_THREADED=1`.

**Decision: no-go for PF18.** Neither option reaches a 20 % gain on any
example measured. The only CPU-bound example (2d/tilemap_chunk) spends most
of its frame in a few exclusive sprite systems, and threads do not fix that.

## Correction to the starting point

Volery does not run everything on one thread. The main world already uses
a parallel executor (`pkg/ecs/executor.v`, modelled on Bevy's
`MultiThreadedExecutor`), and it is the default:

- `Schedule.executor` defaults to `.multi_threaded`. At build time each
  system gets a bitset of the systems it conflicts with, computed from its
  `SystemAccess` / `FilteredAccess` (Bevy's `FilteredAccessSet`). Systems
  start once their predecessors are done and nothing conflicting is running.
  Change ticks are taken on the scheduling thread. Exclusive systems
  (`mut world ecs.WorldAccess`), `MainThread` systems and sync points run
  alone on the calling thread.
- Jobs run on `pkg/tasks`'s compute pool: V threads with `sync.Semaphore`
  and `sync.Mutex`, one worker per hardware thread. Idle workers block on a
  semaphore and do not spin. `VOLERY_SINGLE_THREADED=1` or
  `-d volery_single_threaded` creates pools with no workers, which makes
  every schedule use the single-threaded executor.
- `par_iter` (`pkg/ecs/par_iter.v`) splits a query's items into batches on
  the same pool.
- The render schedule is set to `.single_threaded` (`pkg/render/render.v`,
  "sokol is single-threaded"). Rendering is not pipelined: extract, render
  and present run on the main thread after the main world each frame.

The 8 s against Bevy's 29 s of CPU time is therefore not a sign of missing
threads. Volery's frames do less work, and its idle workers sleep.

## Measurements

Per-frame milliseconds. `render CPU` is `sub_app.RenderApp` minus
`extract.RenderApp`, `drawable_wait` and `frame_wait`. Ranges cover the
rounds.

| example | fps | work_ms | main schedules | extract | render CPU | GPU | bound by |
|---|---|---|---|---|---|---|---|
| 2d/tilemap_chunk | 51-54 | 18.4-19.6 | 15.4-16.5 | 0.40-0.44 | 2.5-2.7 | 1.3-2.3 | CPU (main world) |
| 3d/blend_modes | 160-495 | 1.1-2.2 | 0.32-0.84 | 0.15-0.33 | 0.3-0.6 | 1.9-3.2 | GPU / drawable |
| 3d/lighting | 389-683 | 0.83-0.93 | 0.07-0.14 | 0.20-0.22 | ~0.4 | 1.1-1.4 | GPU / drawable |
| 3d/3d_scene | 441-699 | 0.60-0.80 | 0.06-0.13 | 0.11-0.17 | ~0.4 | 0.86-1.1 | GPU / drawable |
| 2d/move_sprite | 160-730 | 0.32-0.77 | 0.09-0.29 | 0.01-0.03 | ~0.1 | 0.6-0.7 | drawable wait |

The fps ranges on the light scenes come from `nextDrawable` waits and the
core the OS picks (`ghz` 1.2-3.1, `pcore` 0.00-0.51). Their CPU work is far
below their GPU time. The "~8 fps" for blend_modes and "~10 fps" for
tilemap_chunk in the porting notes were unoptimised builds. With `-prod`,
blend_modes is GPU-bound and tilemap_chunk runs at about 53 fps.

### tilemap_chunk, the only CPU-bound example

Main world 15.4-16.5 ms of an 18.5-19.6 ms frame:

| system | ms | access |
|---|---|---|
| `sprite_render.SyncSprites` (PostUpdate) | 8.2-8.7 | exclusive |
| `asset.HandleInternalAssetEvents` (PreUpdate) | 2.7 | exclusive |
| `sprite_render.SyncSpriteInstances` (PostUpdate) | 2.3-2.4 | exclusive |
| `transform.PropagateTransforms` | 1.37 | exclusive |
| `camera.CheckVisibility` | 0.73 | exclusive |
| `sprite.CalculateSpriteBounds` | 0.18 | exclusive |
| `camera.VisibilityPropagate` | 0.14 | exclusive |

These seven systems add up to about 15.7 ms, so at least 95 % of the
main-world time is in exclusive systems. The executor has to run them
alone, and they are also ordered against each other
(`SyncSpriteInstances` before `SyncSprites` before `CalculateSpriteBounds`).
The cost comes from the algorithm: the chunk's ~3,300 child sprite entities
are re-inserted every frame, and `SyncSprites` rebuilds its material and
mesh maps for each one. That also produces the asset events that
`HandleInternalAssetEvents` then processes.

### The parallel executor today: MT against ST

| example | schedule.Main MT | ST | minstr MT | ST |
|---|---|---|---|---|
| tilemap_chunk | 15.4 / 15.4 / 16.0 | 15.6 / 15.7 / 16.5 | 326-327 | 328 |
| blend_modes | 0.68 / 0.71 / 0.77 | 0.32 / 0.74 / 0.84 | 8.18-8.19 | 7.77-7.80 |
| 3d_scene | 0.09 / 0.11 / 0.13 | 0.06 / 0.07 / 0.07 | 3.54-3.57 | 3.21-3.22 |
| move_sprite | 0.17 / 0.26 / 0.29 | 0.09 / 0.12 / 0.16 | 1.67-1.71 | 1.37-1.39 |
| lighting | 0.14 | 0.07 | 3.62 | 3.27 |

- On tilemap_chunk the executor saves 1-3 % of the main world (0.2-0.5 ms),
  because almost nothing in it can run in parallel.
- On the light scenes it costs about 0.3-0.4 M instructions per frame
  (locking, ready-list sorting, pool hand-off) and roughly doubles
  `schedule.Main`. The schedules are only 0.06-0.3 ms long, so the extra
  cost is at most 0.15 ms and changes no fps beyond noise.

## Options and expected gain (`-prod`)

### A. More parallelism in the main-world executor

The executor is already there, so this option means making the heavy
systems non-exclusive: rewriting them from `mut world ecs.WorldAccess` to
`Query` / `Res` / `ResMut` params with declared access. About 99 engine
systems in 59 files hold a mutable `WorldAccess`.

- Gain on tilemap_chunk: small. The hot systems form an ordered chain and
  write the same data (sprites, materials, meshes, transforms), so most of
  them would still conflict after a rewrite. Best case is overlapping
  `PropagateTransforms` / `CheckVisibility` (~2 ms, ~10 %) with unrelated
  work, and there is little unrelated work.
- Gain on the other examples: none in fps. Their main world takes 0.1-0.8 ms
  and they are GPU- or drawable-bound.
- Data parallelism inside `SyncSprites` (`par_iter`) does not fit: it
  creates assets and writes shared maps.
- Size: 20-40 agent hours for the systems that matter, with medium risk
  (behaviour changes in visibility and transforms; every rewrite needs its
  ordering checked).

### B. Pipelined rendering (render N on a render thread while main runs N+1)

Frame time becomes about max(main + extract, render CPU, GPU) instead of
main + extract + render CPU.

- tilemap_chunk: 18.5 -> ~16.0 ms (render CPU 2.5-2.7 ms hidden), **13-15 %**.
- blend_modes, lighting, 3d_scene, move_sprite: **0 % fps**. Their CPU work
  is already below the GPU or present time. `work_ms` would fall by the
  render share, but the frame would not get shorter.
- What blocks it:
  - sokol_gfx is single-threaded. All of it, render-asset preparation
    included, would have to move to the render thread and stay there.
    Metal allows `nextDrawable` and command submission from a non-main
    thread. SDL event pumping and window changes must stay on the macOS
    main thread, so surface resize and recreation become a cross-thread
    hand-off.
  - pkg/render keeps module-level state: `render_asset_stores`, the
    `RenderContext` pointer captured in extract closures, and
    `__global`s in `pkg/tasks` and `pkg/window`. Each needs an owner thread
    or a lock.
  - Extraction copies are fine: they run at the sync point with both
    worlds stopped. But `Assets` and handle refcounts, the asset server's
    event channels and screenshot readbacks now cross threads during the
    frame.
  - Time would need Bevy's `TimeSender` / `TimeReceiver`, which do not
    exist yet (`pkg/time/README.md`), plus one frame of input latency.
  - The V GC with threads that hold pointers into both worlds, and
    deterministic output for `tools/check.vsh`, which needs a switch that
    turns pipelining off.
- Size: 12-20 agent hours. Risk high: most of the cost is auditing shared
  state, and races found late would show up as rare crashes.

## Recommendation

1. **Do not build PF18 now.** Option A buys about 10 % at best on one
   example for a large rewrite. Option B buys 13-15 % on that same example
   and nothing on the GPU-bound ones. Both are below the 20 % bar, and B
   carries high risk.
2. **Fix tilemap_chunk's sprite sync first** (a single-threaded change,
   not part of this lane). `SyncSprites`, `SyncSpriteInstances` and the
   asset events they cause take about 13 ms of 18.5. Updating chunk
   children in place, instead of re-inserting them and minting materials
   every frame, should bring the frame to roughly 5-6 ms. Expected gain:
   about 3x fps, against 13-15 % from either threading option.
3. **Revisit pipelined rendering after that** if a CPU-bound example
   remains whose render CPU is 20 % or more of the frame. A post-fix
   tilemap_chunk (~3 ms main, ~2.7 ms render CPU) might qualify. Measure
   it then, with the same bench lines.
4. Optional small item: when a built plan has no two systems that could
   overlap (every system is main-only or conflicts with the rest), the
   executor could pick the single-threaded path. That saves 0.03-0.15 ms
   per frame on light scenes. It is not worth doing on its own.

## Untested

- Linux and Windows: not measured. The pool and executor are platform-neutral
  V code, but the GPU / present balance differs per backend.
- Pipelined rendering was not prototyped. Its gain is the arithmetic above,
  not a measurement.
- Unoptimised builds were not compared MT against ST.
