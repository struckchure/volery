# Phase 12 — Platform breadth: report

Spec: [docs/phases/phase-12-platform-breadth.md](../docs/phases/phase-12-platform-breadth.md).
Plan and todo (archived): [plan](archive/05-12-26-phase-12-platform-breadth-plan.md),
[todo](archive/05-12-26-phase-12-platform-breadth-todo.md). Done 2026-12-05 on macOS
(Metal, and macOS GL 4.1 as the GLES3 / WebGL2 tier), with the web build: first closed
with the web parked, then reopened the same day once compiler patches F, G and H had
landed. The user ran iOS on the simulator, Android on the emulator and the web in
their browser; physical phones are still owed.

## What landed

Every todo entry lists its commits, divergences and evidence; this is the summary.

- **Runner and update modes (T12a)**: the SDL runner in SDL's main-callback shape
  (`init`, `event`, `iterate`, `quit`) with the desktop loop on top; Bevy 0.20's
  `UpdateMode` (three `react_to_*` flags, `reactive_low_power`), the `game`,
  `desktop_app`, `mobile` and `continuous` presets, `SdlSettings` as a run-time
  resource, `EventLoopProxy.wake_up`. `window/low_power`.
- **Monitors (T12b)**: `Monitor`, `PrimaryMonitor`, `VideoMode`, `OnMonitor` /
  `HasWindows`, hot-plug, Bevy's `MonitorSelection`, `VideoModeSelection` and
  `WindowMode` as sum types, fullscreen on a chosen monitor with Bevy's borderless
  fallback. Scale factor = content scale × pixel density (2.0 on Retina, as winit).
- **Multiple windows (T12c)**: per-window surfaces on one device (Metal layer
  objects, D3D11 swapchains per HWND, one GL context made current per window), all
  windows in one frame and one commit, vsync only on the last present,
  `Screenshot.window`. `window/multiple_windows`, `multi_window_text`, `monitor_info`.
- **Window extras (T12d)**: `start_drag_move` / `start_drag_resize` as winit does
  them per platform, `CompositeAlphaMode` and transparent windows, run-time
  scale-factor overrides (physical size kept, `WindowScaleFactorChanged`).
  `scale_factor_override`, `transparent_window`, `window_drag_move`,
  `persisting_window_settings`.
- **Gamepads (T12e, T12f)**: Bevy 0.20's `gamepad.rs` whole (25 tests) and an SDL3
  backend in place of gilrs (raw messages, rumble mixed onto SDL's two motors,
  virtual gamepads for scripts and tests; Bevy's two `rumble.rs` tests).
  `input/gamepad_input`, `gamepad_input_events`, `gamepad_rumble`.
- **Gestures (T12g)**: pinch from SDL; trackpad rotation and double tap on macOS
  through an NSEvent monitor, as winit; a platform gesture queue.
- **iOS (T12j)** and **Android (T12k)**, build only: `tools/deps.vsh --ios|--android`
  and `tools/platform.vsh ios|android <prog.v>` (V's C output with its dumped flags,
  host objects rebuilt for the target, Boehm compiled for the target). iOS: `.app`
  bundles for simulator and device, Metal, iOS MSL. Android: APKs without Gradle,
  GLES3 with the new `glsl300es` dialect, assets copied from the APK on first start.
  `input/touch_input`, `window/clear_color`, `3d/3d_scene` build for each.
- **Web (T12h, T12i)**: `tools/deps.vsh --web` and `tools/platform.vsh web <prog.v>`
  (V's C output, emcc, WebGL2, `assets/` and `shaders/` preloaded). The browser owns
  the loop (`emscripten_set_main_loop_arg`); Boehm collects only between frames, with
  the static data registered as a root (bdwgc's emscripten config scans none).
  Run-time shaders in `glsl300es`, or `--precompiled-shaders`: the shader compiler
  left out, the variants the program uses recorded on a GL 4.1 run
  (`VOLERY_SHADER_KEYS`) and shipped compiled (`3d_scene`: wasm 11 → 6.1 MB).
  `clear_color`, `touch_input`, `3d_scene`, `move_sprite` and `sprites` run in
  headless Chrome and in the user's browser.
- **Closures off desktop**: `ecs.ComponentClaim` and `ecs.Required` no longer make
  closures (an asset claim leaked one per insert, on desktop too). Web builds take
  1024 closures per function type for the systems' closures; the "Closure-free ECS
  systems (web pool 256)" thread, started by Root at the user's request, removes
  those and goes back to 256.
- **Lifecycle**: `AppLifecycle` from the SDL runner: startup as Bevy's winit runner,
  iOS / Android background events, the web page's visibility.
- **Wayland (T12l)**: a `linux-wayland` CI job (weston headless, SDL's Wayland
  driver), not yet dispatched.
- **D15 revisit (T12m)**: the GLES3 gap table, and fragment-shader ports of auto
  exposure, the atmosphere (with its environment light) and generated
  environment maps, each matching the Metal compute path on macOS GL 4.1 within one
  channel step.
- **Compiler patch E** (user-approved): V keeps the Boehm GC for emscripten, iOS
  and Android C output (PATCHES.md E).

## Gates

| Gate | Result |
|---|---|
| P1 — window and input parity | `gamepad.rs` 25 and `rumble.rs` 2 pass as V tests; the runner, monitor, window-extra, gamepad and gesture tests in `pkg/sdl` pass. |
| P2 — desktop examples | All eleven of spec §6's desktop examples run on macOS (Metal) scripted or with self-checking captures; `multiple_windows` also on GL 4.1. GL and D3D11 paths compile; their runs are in the non-macOS todo. |
| P3 — web | `clear_color` (colour matches macOS; Space turns it purple), `touch_input`, `3d_scene` (matches its Metal reference), `move_sprite` and `sprites` run in headless Chrome 158 on WebGL2; the user confirmed all five in their browser. |
| P4 — iOS | `touch_input`, `clear_color`, `3d_scene`, `touch_draw` run on the iOS 26 simulator (user); device builds signed, device runs owed. |
| P5 — Android | The same four run on the Android emulator (touch checked with adb and by the user); physical-device runs owed. |
| P6 — Linux Wayland, Windows | Implemented; runs listed in `tasks/30-11-26-non-macos-verification-todo.md`. |

## Found along the way

- `ui_render` + `sprite_render` in one build made the pinned V emit an undeclared
  `math__affine2_identity`; worked around in `pbr` (T12c).
- The settings TOML writer skips `Some` of a struct (T12d).
- A generic `get_resource[SdlSettings]` from the runner was not instantiated in one
  program; the runner reads it by id (T12d).
- `sprite_render`'s mesh materials pass no `PER_OBJECT_BUFFER_BATCH_SIZE` on dialects
  without storage, so 2D meshes fail on GL 4.1 and GLES3 (T12k; open).

- On the web, V's C output passes `&int` for a u8 enum pointer in a generic
  `World` instance (`Visibility` bundle info); emcc builds with
  `-Wno-incompatible-pointer-types` meanwhile. A V codegen bug to report.
- bdwgc under emscripten does not scan static data; `tools/web/main.c` adds it.

## Open

- Closure-free systems: the "Closure-free ECS systems (web pool 256)" thread.
- Web: canvas resize and device-pixel ratio beyond SDL's own handling; ANSI colour
  codes in the web log (the page strips them).
- Physical iPhone and Android phone runs (tasks/30-11-26-non-macos-verification-todo.md).
- Android: lifecycle, back button, safe area, AssetManager reads, bundled fonts.
- iOS: gesture recognizers for `recognize_*`, safe area.
- D15: SSAO in fragment shaders (listed as "later" in the gap table).
