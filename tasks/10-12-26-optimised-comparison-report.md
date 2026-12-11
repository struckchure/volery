# PF4: optimised Volery against optimised Bevy

Plan: [10-12-26-build-and-runtime-performance-plan.md](10-12-26-build-and-runtime-performance-plan.md), task PF4.

Run on 2026-12-11 on `build-iteration` (after PF7, PF13–PF16, PF18, SC1–SC9), Apple M4, 16 GB, macOS 26.5. The machine ran nothing else, and the windows were visible.

- **Volery:** `v -prod`, on the pinned V with patches through W.
- **Bevy:** 0.20.1 `cargo build --release` (`.ref/bevy-bench`, bench patch), `CARGO_BUILD_JOBS=4`.
- **Runs:** each runs through `tools/bench.vsh examples --prod --bevy .ref/bevy-bench`, 5 s warm-up then 8 s measured, no vsync. Three runs per example; the medians are below.
- **Raw results:** `build/bench/2026-12-11-11{3530,4516,4957,5413}.*` and `2026-12-11-120{500,521,551,618}.*` (mesh2d, after the fix below).

## Runtime

Frame ms is the whole frame, wait included. Memory is the peak footprint (`/usr/bin/time -l`), which on macOS includes GPU memory. CPU s is the user and system time of the whole 13 s run.

| Example | Volery frame ms | Bevy frame ms | Volery MB | Bevy MB | Volery CPU s | Bevy CPU s |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 3d/3d_scene | 2.58 | 4.08 | 312 | 458 | 6.2 | 22.2 |
| 3d/lighting | 1.62 | 6.78 | 305 | 711 | 10.2 | 26.1 |
| 3d/bloom_3d | 2.02 | 4.06 | 301 | 511 | 9.5 | 17.7 |
| 3d/atmosphere | 5.71 | 16.68 | 266 | 664 | 4.6 | 6.4 |
| 3d/scrolling_fog | 8.37 | 11.64 | 374 | 872 | 1.3 | 7.8 |
| 3d/volumetric_fog | **16.33** | 10.68 | 362 | 693 | 0.9 | 9.4 |
| 2d/2d_shapes | **3.80** | 3.29 | 187 | 282 | 3.9 | 16.0 |
| 2d/mesh2d | 1.39 | 3.49 | 186 | 274 | 6.8 | 14.3 |
| 2d/sprite | 2.52 | 3.34 | 374 | 411 | 5.7 | 14.8 |
| 2d/tilemap_chunk | **5.70** | 3.14 | **437** | 412 | 12.9 | 15.0 |

- **Overall:** Volery is faster in 7 of 10 and uses less memory in 9 of 10. It uses less CPU in all 10, usually 2–4 times less, because Bevy keeps a multi-threaded executor and its render thread busy.
- **Behind Bevy:**
  - `volumetric_fog`, 16.3 against 10.7 ms. This is GPU time, the raymarch (PF15 took it from 24 ms).
  - `tilemap_chunk`, 5.7 against 3.1 ms. Mostly `QueueMeshMaterials`, `main_pass`, `CheckVisibility` and `ExtractMeshMaterials` over ~3,300 sprites (see PF18).
  - `2d_shapes`, 3.8 against 3.3 ms. Too close to call with fps this noisy.
- **fps is noisy:** with no vsync, the window's fps moves by up to 1.7 times between runs, for example 3d_scene at 387 and 666. Medians of three are used. Volery's `work_ms` (0.7 ms for 3d_scene, 0.5 ms for 2d_shapes) is the steadier figure, but Bevy has no equivalent.

## Build time

| | Volery `-prod` | Bevy `--release` |
| --- | ---: | ---: |
| Edit and rebuild one example | 16–20 s | 1.8–4.7 s |
| First build of the first example | 16–20 s | 354 s |
| Build peak memory | ~1.7 GB | ~1.1 GB |

An optimised Volery build always compiles the whole program with clang `-O`, because there is no unit cache for `-prod` (PF7's cache is for dev builds). Cargo reuses the optimised engine crates and relinks only the example. For day-to-day work, the dev build (3.4–3.8 s after PF7) is the one that matters.

## Bug found

On the merged tree, `2d/mesh2d` segfaulted in every run, and so did `shader/shader_material`. Any material type defined in `main` was affected.

- **Cause:** SC8 made the store untyped, so `AssetEvent[A]` was first named by render's `MessageReader[asset.AssetEvent[A]]`. When `A` is a `main` type, V 9b07bd5 then makes a second, differently named copy of the type. The reader looks up `Messages` of the copy, finds a nil pointer and crashes.
- **Fix:** commit d11d066 names `AssetEvent[A]` in `Assets[A]` again. mesh2d, shader_material, extended_material(_2d), sprites, custom_asset, wireframe, clustered_decals and animate_shader all run.
- **Compiler fix not done:** the proper fix is in the compiler's generic type naming (a possible patch X).
