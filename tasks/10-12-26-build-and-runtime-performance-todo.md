# Build and runtime performance: tasks

Plan: [10-12-26-build-and-runtime-performance-plan.md](10-12-26-build-and-runtime-performance-plan.md)

## A: measuring

- [x] PF1: Metal no-vsync fix, also on run-time present-mode changes
- [x] PF2: bench mode for every example (fps, work time, memory, exit)
- [x] PF3: `tools/bench.vsh` with an optional Bevy side
- [x] PF4: optimised comparison, three runs, report ([report](10-12-26-optimised-comparison-report.md))

## B: build, compiler side

- [x] PF5: C shims as separate objects
- [x] PF6: generated C split into units, compiled in parallel (`-parallel-cc`, patch U; opt-in)
- [x] PF7: per-unit content cache (patch W; `-parallel-cc` is the CLI default)
- [x] PF8: generics-stage memory (patch V: peak 2.7 GB -> 2.0 GB on 3d_scene)
- [x] PF9: module cache scoping (go/no-go): no-go, see [the report](10-12-26-module-cache-scoping-report.md)
- [x] PF10: module cache fixes: not done (PF9 no-go). Probe of the function-level incremental cache: no-go, see [the report](10-12-26-module-cache-scoping-report.md#pf10-the-function-level-incremental-cache-probe-11-12-26)

## C: build, engine side

- [x] PF11: rank the remaining specialisation families ([plan](archive/10-12-26-specialisation-cuts-round-3-plan.md))
- [x] PF12: two rounds of cuts (round 3: 7,844 → 7,387 C functions; round 4, a non-generic asset store core: 7,425 → 7,157, compiler instructions -8%; see the plan's "Round 4")

## D: run time

- [x] PF13: base frame cost explained ([report](10-12-26-frame-cost-report.md))
- [x] PF14: macOS presentation wait ([report](10-12-26-frame-cost-report.md))
- [x] PF15: slow effects (`volumetric_fog`, `atmosphere`, `scrolling_fog`, `solari`)
- [x] PF16: `solari` memory
- [x] PF17: multi-threading scoping (go/no-go): no-go ([report](10-12-26-multithreading-scoping-report.md))
- [x] PF18: on PF17's advice, a single-threaded fix instead of threads: sprite sync by change detection (2d/tilemap_chunk -prod 52 -> 178 fps)

## E: example coverage

- [x] PF19: triage the 48 missing examples
- [x] PF20: plain ports, in batches of five: every plain port in the
  [triage](10-12-26-missing-examples-triage-report.md) is in, except `lightmaps`, blocked on
  assets (the Cornell box and its `.zstd.ktx2` lightmaps are not in the repo)
- [ ] PF21: examples that need engine features (planned after PF19): done are
  `texture_atlas` (`AssetServer.load_folder`) and `mirror` (`Camera.invert_culling`, oblique
  near planes in light clustering). Open: `meshlet`, `solari_reflections` and
  `dynamic_mip_generation` need large missing features; `occlusion_culling` and
  `mesh2d_manual` are not portable as written
