# FPS demo on web, iOS and Android, and its memory: report

Plan and todo (archived): [plan](archive/05-12-26-fps-demo-platforms-plan.md),
[todo](archive/05-12-26-fps-demo-platforms-todo.md). Done 2026-12-06. Every todo
entry lists its commits, measurements and tests; this is the summary.

## Result

`demos/fps` runs on the web (WebGL2; headless Chrome and the user's browser),
on an iPad (the user) and on an Android phone (the user; slow on a low-end
device), with touch controls, landscape on phones, a page-filling canvas on
the web, and `low` quality by default off the desktop. Build and run steps are
in [demos/fps/README.md](../demos/fps/README.md).

| Metal `high`, autopilot | Before | After |
|---|---|---|
| GC allocation per frame | ~10 MB | ~3 MB |
| GC heap after 30 s | 440 MB and growing | 100 MB, flat |
| Live GC memory | ~300 MB | 35 MB |
| Process footprint | 1.1 GB, growing | ~700 MB |
| GPU (IOAccelerator) | ~60 MB | ~30 MB |
| Frame time, `-O2` (median / p95) | 9.4 / 17.7 ms | 8.3 / 8.8 ms (120 Hz cap) |
| Frame time, GL 4.1 `high`, `-O2` | 16.2 / 25.2 ms | 8.5 / 14.1 ms |
| Web download | — | `fps.wasm` 11 MB + `fps.data` 4 MB, ~5.7 MB gzipped |
| Web heap (headless Chrome) | — | 179 MB flat, 90 MB live |

## What landed

- **FD1, per-frame allocation**: pipeline specialisation caches for shadow and
  prepass draws (Bevy's `SpecializedMeshPipelines`); reused mesh snapshots,
  light buffers and a transient light texture; cached cluster grid and flat
  cluster assignment; UI mesh into reused arrays and transient GPU buffers;
  closure-free text measure; list-based ECS reference writes; no per-curve
  heap copies in animation.
- **FD1b, shared glTF images**: colour textures in files beside a glTF load as
  shared assets with the glTF sampler (`LoadContext.load_with_settings_value`),
  so the town's 21 models share one colour map.
- **FD2, streaming audio**: Ogg Vorbis clips over 10 s decode while they play
  (`stb_vorbis.Stream`, read by the mixer without allocating); the ambience is
  1.2 MB instead of 21 MB.
- **FD3, platform plumbing**: `platform.vsh` takes program directories with
  their own `assets/`; URL parameters become environment variables on the web;
  web C libraries use wasm setjmp/longjmp; `window.Window.fit_canvas_to_parent`.
- **FD4, web**: compiler patch K (`$embed_file` data on iOS and the web); no
  closures per frame in UI layout, the UI stack and the atmosphere sky; with
  the closure-free thread's CF2 the demo runs at the default 256 closures.
- **FD5, touch and lifecycle**: stick, look drag and buttons; pause on
  `AppLifecycle` suspend; the browser's pointer-lock release.
- **FD6, iOS and Android**: `--landscape`; compiler patch L (closures as
  trampoline pools on iOS devices, which kill run-time executable memory);
  Boehm `LARGE_CONFIG` on iOS (too many root sets at startup).
- **FD7, download size**: LUTs embedded zlib-compressed (3.05 → 0.9 MB).

## FD8, compiler memory: local V patch

Before patch M, the demo's V front end peaked at 5.7 GB of physical footprint;
`examples/3d/3d_scene.v` alone peaked at 4.85 GB. Sampled every 2 s, the demo's
footprint climbed through monomorphize
(62 of 87 s) and spikes from 2.6 to 5.3 GB in its last ~18 s, then falls to
2 GB when cgen starts. The sampled time there is in the compiler's worker-state
forking (`fork_program_view`), specialisation binding clones and interface
index refreshes. `V3_MONOMORPH_JOBS=1` does not change it. Per-function
counts of cloned nodes (temporary instrumentation, reverted) put ECS component
registration first (`component_descriptor` 219k nodes over 674 component
types, `component_hooks` 131k); cutting `component_hooks` to 53k left the peak
at 5.745 GB, so that change was reverted.

A follow-up `malloc_history` sample late in monomorphization identified
repeated name splitting during generic operator lookup and repeated string
interpolation during interface dispatch lookup. [Patch M](../PATCHES.md#m-avoid-repeated-name-work-in-the-monomorphizer)
indexes the operator declarations by receiver and builds dispatch suffixes
once per lookup. It leaves changes to checker state and arena lifetimes out
of scope.

On the same Mac with `VJOBS=1`, `v -o build/fps.c demos/fps` went from
5.74 GB to 4.84 GB peak physical footprint (16% lower), as measured by
`/usr/bin/time -l`. Generated C was byte-identical. This is an improvement,
but not the original 3.5 GB goal.

## Found along the way

- `image.encode_png` goes through vlib's deflate, which allocates 8 bytes per
  input byte (~118 MB per 2560×1440 screenshot); the block tends to stay
  pinned under the conservative scan. It made the autopilot's heap grow; the
  autopilot skips screenshots with `FPS_SHOTS=0` and on the web (FD1c, open).
- V's dead-code pass drops a function used only as a struct field default
  (`layout.default_measure`); worked around by referencing it in code.
- V's `.sort(expr)` takes only single comparisons; compound orderings use
  `sort_with_compare` with a plain function.

## Open

- FD1c: a PNG encoder with bounded memory (stb_image_write or a streaming
  deflate).
- The OS safe area on phones (the HUD keeps a fixed 44 px inset); iOS
  gesture recognisers; physical-device performance on low-end Android.
- Upstream: patches K, L and M are local (need the user's go).
