# FPS demo on web, iOS and Android, and its memory

Task list: [05-12-26-fps-demo-platforms-todo.md](05-12-26-fps-demo-platforms-todo.md). Report: [06-12-26-fps-demo-platforms-report.md](../06-12-26-fps-demo-platforms-report.md).
Commits: `FD<n>: …`.

## Goal

`demos/fps` (zombie town) builds and runs on the web (WebGL2), iOS and Android
with touch controls, and uses much less memory everywhere.

## Measured first (2026-12-05, macOS, Apple silicon, 2560×1440, other threads busy)

Runtime numbers are from `FPS_AUTOPILOT=1` (33 s; frame times after the first
2 s). Footprint is `footprint -p` (GPU = IOAccelerator + IOSurface on unified
memory). Heap is Boehm's `gc_heap_usage()`, now printed on the autopilot's
status lines.

**Build** (`v -o build/fps demos/fps`, VJOBS=1): 142 s. V front end alone 113 s,
**5.5 GB peak footprint** (1.9 GB RSS); README says 1.9–3.7 GB. The C is
compiled at -O0 by default (no `-O` in V's flags); clang -O2 of the same C:
52 s.

**Frame times** (median / p95):

| | -O0 (README's build) | -O2 |
|---|---|---|
| Metal `high` | 20.9 / 29.1 ms | 9.4 / 17.7 ms |
| Metal `low` | 13.8 / 19.7 ms | 8.3 / 9.7 ms (120 Hz cap) |
| GL 4.1 `high` | — | 16.2 / 25.2 ms (60 Hz vsync) |
| GL 4.1 `low` | — | 15.6 / 24.8 ms |

**Memory** (Metal `high`, -O0): footprint 786 MB at 8 s → 985 → 1081 MB at
28 s, still climbing. All the growth is the GC heap (untagged VM 150 → 443 MB).
GPU: ~60 MB IOAccelerator + 57 MB IOSurface on Metal; **305 MB** IOAccelerator
on GL 4.1 `high` (115 MB on `low`). Heap peaks seen: 442 MB (Metal), 603 MB
(GL `low`).

**Allocation rate**: ~10 MB of GC allocation per frame (590 MB/s; 20 GB in
33 s; startup alone 3 GB). A sampling allocator profiler (one stack per 256 KB;
V's GC helpers swapped in the dumped C build) over t = 14–32 s, 7.5 GB:

| Share | Site | What it does every frame |
|---|---|---|
| 18 % | `render.RenderPipelineDescriptor.key` | builds a string key per draw for the pipeline cache |
| 12 % | `pbr.snapshot_auxiliary_meshes` | copies every mesh with its whole `StandardMaterial` into a fresh array |
| 10 % + 9 % | `pbr.PreparePrepasses.run`, `prepass_pipeline_descriptor` | rebuilds each draw's prepass descriptor (4 variants) |
| 6 % + 2 % | `pbr.pack_physical_lighting`, `PhysicalLightingState.prepare` | repacks the light buffers into new arrays |
| 5 % | `quads.append_quad` (UI) | rebuilds UI vertex arrays |
| 3 % + 1 % | `shader.canonical_defs`, `pbr.shadow_pipeline_descriptor` | per-draw shader-def maps for the key |
| 2 % each | `render.asset_key` (`u64.str()`), `mesh.bytes_of[f32]`, `light.ClusterGrid.assign_lights`, `ecs.ReferenceWrites.mark` | |

So the churn is the engine's render extraction and specialisation, not the
game. Bevy keeps these in caches (`SpecializedMeshPipelines`, retained
`RenderMeshInstances`, reused `RawBufferVec`s); Volery rebuilds them.

**Audio**: `ambience.ogg` (1.2 MB, 63 s stereo) is decoded whole to f32:
21 MB resident for the whole run. Bevy keeps the encoded bytes and decodes as
it plays (rodio).

**Assets and download**: `demos/fps/assets` is 3.0 MB (zombie.glb 0.8 MB,
ambience 1.2 MB, font 0.44 MB, two 10 KB colormap PNGs, 3 MB in total). Every
binary embeds the tonemapping/SMAA/LTC LUTs raw (3 MB, 2 MB of it Blender
Filmic). wasm and `.data` sizes: filled in at FD4.

## Decisions to take (proposed defaults in bold)

1. **Quality per platform**: web, iOS and Android default to `low` (forward,
   MSAA 4, fog) — the GLES3/WebGL2 tier has no compute anyway (no SSAO, no
   atmosphere). `high` stays selectable (`FPS_QUALITY`; on the web
   `?quality=high` in the URL). Desktop keeps `high`.
2. **Touch**: left half of the screen is a floating move stick (sprint past
   the rim), right half drags to look; buttons on the right for fire (hold),
   aim (toggle), reload, switch weapon, jump. Shown only once a touch arrives
   (so a desktop browser with a mouse never sees them). Tap anywhere starts /
   restarts. AppLifecycle suspend pauses the game.
3. **Web pointer**: click grabs with SDL relative mouse mode (browser pointer
   lock), Esc releases (the browser's own), the game pauses while released,
   as on desktop.
4. **Asset formats**: the two colormaps are 10 KB PNGs; KTX2/Basis would save
   bytes we can't see, so **they stay PNG**. The texture memory that matters
   is render targets, set by the quality tier and render size. Download size
   work goes to the LUTs (zstd, as Bevy embeds them) and audio instead.
5. **Audio**: **streaming Vorbis decode** for long clips (Bevy's shape: keep
   the encoded bytes, decode while playing), short effects stay decoded.

## Targets

| What | Now | Target |
|---|---|---|
| GC allocation per frame (steady, Metal high) | ~8–10 MB | ≤ 1 MB |
| GC heap after 30 s | 150–600 MB, growing | ≤ 160 MB, flat |
| Footprint after 30 s (Metal high) | ~1.1 GB, growing | ≤ 650 MB, flat |
| Audio resident | 21 MB | ≤ 2 MB |
| Web: heap and frame | — | runs at 256 closures, heap flat over 2 min |
| Web download (wasm + data, precompiled shaders) | FD4 | measured, then ≤ 75 % of first build |
| V front-end peak for the demo | 5.5 GB | ≤ 3.5 GB (if the hotspot is ours, not V's) |
| Frame time | as above | not worse; -O2 platform builds |

## Slices (agent wall-clock, build/test cycles)

Each demo build cycle is ~2.5 min and 5.5 GB; web/iOS/Android builds add the
cross-compile (~3–5 min each).

- **FD1 — Render-path allocation** (2–3 h, ~8 cycles). `pkg/render` and `pkg/pbr`:
  per-state specialisation caches for shadow and prepass pipelines (Bevy's
  `SpecializedMeshPipelines`: a small integer key → `CachedRenderPipelineId`, no
  descriptor or string per draw); `snapshot_auxiliary_meshes` into a reused
  buffer; light packing into reused buffers; `canonical_defs` and key strings
  only on a cache miss; then re-profile and take the next sites (UI quads,
  `asset_key`, clusters). Focused tests: `pkg/render`, `pkg/pbr`, `pkg/ui_render`.
- **FD2 — Streaming audio** (1–1.5 h, 3 cycles). `pkg/audio`: a streaming
  Vorbis source (stb_vorbis pull API on the mixer thread), chosen by length or
  a loader setting; the demo's ambience uses it.
- **FD3 — Platform plumbing** (1 h, 2 cycles). `platform.vsh` takes a directory
  program and ships the program's own `assets/` (the demo's 3 MB, not the
  checkout's 5.7 MB); the demo finds its assets through `VOLERY_ASSET_ROOT` /
  the bundle when `@FILE`'s directory is not there; quality default per
  platform.
- **FD4 — Web** (2–3 h, ~5 cycles). Build with precompiled shaders at the 256
  pool, pointer lock, recreate the headless-Chrome CDP harness (Chrome for
  Testing + SwiftShader) in the scratchpad, run the autopilot there (frames,
  heap, errors), measure wasm/data size; then the user tries it in their
  browser.
- **FD5 — Touch controls and lifecycle** (2 h, ~4 cycles). Virtual stick, look
  drag, buttons, HUD; checked with scripted touches (`ScriptTouch` / CDP touch
  events) and screenshots.
- **FD6 — iOS and Android** (2 h, ~4 cycles; `deps.vsh --ios|--android` first,
  ~20–40 min each in the background). Simulator `.app` and APK, run steps for
  the user.
- **FD7 — Download size** (1 h, 2 cycles). zstd-compressed embedded LUTs
  (decoded once at start), and whatever FD4's size breakdown shows next.
- **FD8 — Compiler memory** (1.5–2 h, ~4 cycles, uncertain). Attribute the
  5.5 GB with the lldb `mmap` method (memory note), fix what is in Volery
  (generic instances, interface names, chains); a V bug goes to a local vvm
  patch only after asking.
- **FD9 — Docs** (30 min). Demo README (platforms, controls, numbers, -prod),
  README platform table, report.

Order: FD1 → FD2 → FD3 → FD4 → FD5 → FD6 → FD7 → FD8 → FD9. Total about
14–18 h of agent time, ~40 build cycles.

## Rules

macOS first. One heavy job at a time, VJOBS=1, `memory_pressure` before heavy
builds, every run watchdogged (`runmeasure.sh` in the scratchpad: sampled
footprint, kill after a bound). No `bevy_` names, no symlinks, no Docker, no
vendored-library patches.
