# Phase 12 — Platform breadth: report

Spec: [docs/phases/phase-12-platform-breadth.md](../docs/phases/phase-12-platform-breadth.md).
Plan and todo (archived): [plan](archive/05-12-26-phase-12-platform-breadth-plan.md),
[todo](archive/05-12-26-phase-12-platform-breadth-todo.md). Done 2026-12-05 on macOS
(Metal, and macOS GL 4.1 as the GLES3 / WebGL2 tier). iOS and Android are built, not
run (decision 2: the user tests them). The web build (T12h, T12i) is parked, waiting
on upstream V (see the gap register in the roadmap), and does not block closing.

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
| P3 — web | **Parked**: V closures have no wasm32 thunk and V's `vmemcpy` treats low addresses as nil (patch F, by another thread, fixes the latter). Waiting on upstream V; recorded in the gap register. |
| P4 — iOS | Built for simulator and device; runs owed by the user. |
| P5 — Android | Built (signed, aligned APKs); runs owed by the user. |
| P6 — Linux Wayland, Windows | Implemented; runs listed in `tasks/30-11-26-non-macos-verification-todo.md`. |

## Found along the way

- `ui_render` + `sprite_render` in one build made the pinned V emit an undeclared
  `math__affine2_identity`; worked around in `pbr` (T12c).
- The settings TOML writer skips `Some` of a struct (T12d).
- A generic `get_resource[SdlSettings]` from the runner was not instantiated in one
  program; the runner reads it by id (T12d).
- `sprite_render`'s mesh materials pass no `PER_OBJECT_BUFFER_BATCH_SIZE` on dialects
  without storage, so 2D meshes fail on GL 4.1 and GLES3 (T12k; open).

## Open

- Web (T12h, T12i): parked, see P3.
- Android: lifecycle, back button, safe area, AssetManager reads, bundled fonts.
- iOS: gesture recognizers for `recognize_*`, safe area.
- D15: SSAO in fragment shaders (listed as "later" in the gap table).
