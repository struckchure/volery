# Volery and Bevy benchmarks

Volery against Bevy 0.20.1 on the examples both engines have, at run time
and at build time. The short version is in the [README](../README.md#volery-and-bevy).

## Machine and versions

- Apple M4 (10 cores), 16 GB, macOS 26.5, 120 Hz display. The machine ran
  nothing else, and the example windows were visible (a covered window is
  held to 120 fps on efficiency cores, which skews every number).
- **Volery:** the pinned V (master `9b07bd5`) with the patches in
  [PATCHES.md](../PATCHES.md), Metal backend.
- **Bevy:** 0.20.1, the same examples, built with cargo
  (`CARGO_BUILD_JOBS=4`), with a small bench patch that adds the same
  bench mode Volery has (warm-up, measured window, an fps line, then exit).

Only macOS has been measured. Linux and Windows numbers do not exist yet.

## Run time

Measured on 2026-12-11, optimised builds on both sides: `v -prod` for
Volery and `cargo build --release` for Bevy. Each example ran three times,
5 s of warm-up then 8 s measured, without vsync; the table shows the
medians.

- **Frame ms:** the whole frame, waits included (1000 / fps).
- **Memory:** the peak footprint from `/usr/bin/time -l`. On macOS this
  includes GPU memory.
- **CPU s:** user plus system time of the whole 13 s run, all threads.

| Example | Volery frame ms | Bevy frame ms | Volery MB | Bevy MB | Volery CPU s | Bevy CPU s |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 3d/3d_scene | **2.58** | 4.08 | **312** | 458 | **6.2** | 22.2 |
| 3d/lighting | **1.62** | 6.78 | **305** | 711 | **10.2** | 26.1 |
| 3d/bloom_3d | **2.02** | 4.06 | **301** | 511 | **9.5** | 17.7 |
| 3d/atmosphere | **5.71** | 16.68 | **266** | 664 | **4.6** | 6.4 |
| 3d/scrolling_fog | **8.37** | 11.64 | **374** | 872 | **1.3** | 7.8 |
| 3d/volumetric_fog | 16.33 | **10.68** | **362** | 693 | **0.9** | 9.4 |
| 2d/2d_shapes | 3.80 | **3.29** | **187** | 282 | **3.9** | 16.0 |
| 2d/mesh2d | **1.39** | 3.49 | **186** | 274 | **6.8** | 14.3 |
| 2d/sprite | **2.52** | 3.34 | **374** | 411 | **5.7** | 14.8 |
| 2d/tilemap_chunk | 5.70 | **3.14** | 437 | **412** | **12.9** | 15.0 |

Bold marks the better figure. In short: Volery has the shorter frame in 7
of 10, uses less memory in 9 of 10 and less CPU time in all 10, usually 2
to 4 times less.

Solari (path tracing) was measured separately. Volery levels off at 817 MB
in bench mode (735 MB peak in its fixed-length run) against Bevy's 842 MB
peak. That is after a fix to a per-frame GPU memory leak; before it,
Volery grew past 1.5 GB.

### Where Volery is faster

- **Light and medium scenes.** `3d_scene`, `lighting`, `bloom_3d` and
  `mesh2d` take 1.4 to 2.6 ms against Bevy's 3.5 to 6.8 ms. The work is
  small and Volery spends little around it: about 1.3 ms of CPU work a
  frame for `3d_scene` (3.8 million instructions).
- **Atmosphere and scrolling fog.** 5.7 against 16.7 ms and 8.4 against
  11.6 ms.
- **CPU time.** Volery runs its schedules on one main thread with a render
  stage after it. Bevy keeps a multi-threaded executor and a separate
  render thread busy, so it burns more CPU for the same frame, even where
  its frame is shorter.
- **Memory.** 30 to 60 % less in most examples, in 2D and 3D (`sprite`:
  9 % less).

### Where Bevy is faster

- **`volumetric_fog`:** 16.3 against 10.7 ms. This is GPU time in the fog
  raymarch; Volery's was 24 ms before it was reworked to march a light once
  per ray.
- **`tilemap_chunk`:** 5.7 against 3.1 ms, and 437 against 412 MB. About
  3,300 tile sprites go through mesh-material queueing, the main pass,
  visibility checks and extraction each frame; Bevy batches this case
  better. (Syncing sprites only when they change took Volery from 52 to
  178 fps here; the remaining cost is per frame.)
- **`2d_shapes`:** 3.8 against 3.3 ms, which is within the run-to-run
  noise.

### How reliable these are

- Without vsync, a window's fps moves by up to 1.7 times between runs
  (`3d_scene` measured 387 and 666 fps). The medians of three runs smooth
  this, but a difference under about 20 % is not a result.
- Volery also reports `work_ms`, the CPU work per frame without the
  display wait (0.7 ms for `3d_scene`). It is much steadier, but Bevy has
  no equivalent, so the table uses whole frames.
- The examples are ports, not identical programs: a few use generated
  assets or keys instead of UI. The scenes and their render features match.

## Build time

### Development builds (what you wait for while working)

Volery: plain `v`, and `v -parallel-cc` (the default of the `volery`
CLI), on `3d_scene`, three runs each, measured 2026-12-11. Bevy: a
`cargo build` (debug) of the same example, measured 2026-12-10.

| | Volery | Bevy |
| --- | ---: | ---: |
| Rebuild after editing the example, `-parallel-cc` | **2.8 s** | 2.9 s |
| Rebuild after editing the example, plain `v` | 5.0 s | 2.9 s |
| First build, no cache | **4.2 s** | 1 min 48 s – 2 min |
| Largest build process | **1.2–1.8 GB** | 3.2 GB |

Volery compiles the whole engine every time: there is no module cache (it
was scoped and dropped, see the
[module cache report](../tasks/10-12-26-module-cache-scoping-report.md)).
That makes a first build fast and a rebuild no faster than a first build.
`-parallel-cc` splits the generated C into units, compiles them in
parallel and reuses the units that did not change. Cargo builds the engine
crates once, slowly, then only recompiles and relinks the example.

### Optimised builds

| | Volery `v -prod` | Bevy `cargo --release` |
| --- | ---: | ---: |
| Rebuild after editing the example | 16–20 s | **1.8–4.7 s** |
| First build | **16–20 s** | 354 s |
| Largest build process | ~1.7 GB | **~1.1 GB** |

An optimised Volery build compiles the whole program with clang `-O`
every time; the unit cache only covers development builds. Bevy reuses
its optimised engine crates, so after the first build it is 4 to 10
times faster to rebuild.

### Where each wins at build time

- **Volery:** first builds (seconds against minutes), development
  rebuilds with `-parallel-cc` (level with Bevy) and build memory in
  development builds.
- **Bevy:** optimised rebuilds, plain-`v` development rebuilds and memory
  in optimised builds.

## Measuring it yourself

The bench mode is built into every example: set `VOLERY_BENCH_SECS` (and
optionally `VOLERY_BENCH_WARMUP`), and the example prints a
`VOLERY_BENCH` line with fps, work time, peak memory and CPU time, then
exits. See [examples/README.md](../examples/README.md).

`tools/bench.vsh` builds and runs a set of examples and writes the results
to `build/bench/`:

```sh
v run tools/bench.vsh examples --prod --secs 8 --warmup 5 3d_scene 2d/mesh2d
v run tools/bench.vsh examples --prod --bevy <bevy-checkout> 3d_scene
```

`--bevy` also builds and runs the Bevy example of the same name. It needs
a Bevy 0.20.1 checkout carrying the bench patch (`BENCH_SECS`,
`BENCH_WARMUP`, `BENCH_WINDOW=WxH`, a `BENCH_FPS` line); that checkout is
not part of this repository. Keep the windows visible and the machine idle
while it runs.

The detailed reports behind these numbers are
[the optimised comparison](../tasks/10-12-26-optimised-comparison-report.md)
and [the frame cost report](../tasks/10-12-26-frame-cost-report.md).
