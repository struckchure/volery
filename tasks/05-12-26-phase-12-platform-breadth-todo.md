# Todo: Phase 12 — Platform breadth

Written 2026-12-05. [Plan and decisions](05-12-26-phase-12-platform-breadth-plan.md).
Spec: [phase-12-platform-breadth.md](../docs/phases/phase-12-platform-breadth.md).
Tick each item here, in the spec's task list (§5) and in the roadmap's Progress column in the same commit.

## Desktop (macOS first, GL and D3D11 paths in the same slice)

- [ ] **T12a — runner split and update modes.** `pkg/sdl` `Runner` with `init`, `event`, `iterate`, `quit`; desktop loop on top. `UpdateMode` reactive flags (device, user, window events), `reactive_low_power`, `SdlSettings.mobile`. Example `window/low_power`. Tests: existing runner and event tests unchanged; reactive-flag tests.
- [ ] **T12b — monitors.** `window.Monitor`, `PrimaryMonitor`, `VideoMode`, `OnMonitor` / `HasWindows`; `internal/sdl3` display bindings; spawn / update / despawn on `SDL_EVENT_DISPLAY_*`; `MonitorSelection.index` / `entity`; `WindowMode.fullscreen` with `VideoModeSelection`. Example `window/monitor_info`.
- [ ] **T12c — multiple windows.** `RenderDevice` with per-window surfaces (spec §3.2); per-layer Metal glue, per-HWND D3D11 swapchains, shared GL context with make-current per window; per-window present, resize, create and close at run time. Examples `window/multiple_windows`, `window/multi_window_text`.
- [ ] **T12d — window extras.** `scale_factor_override`, `transparent_window`, `window_drag_move` (hit test), `persisting_window_settings`.
- [ ] **T12e — gamepad core.** `pkg/input/gamepad.v`: `Gamepad`, settings, messages, connection and processing systems, rumble request types. The 25 `gamepad.rs` tests.
- [ ] **T12f — gamepad backend.** `pkg/sdl` gamepads (events, spawn / despawn, rumble), `internal/sdl3` gamepad, joystick and virtual-joystick bindings, scripted gamepads. Examples `input/gamepad_input`, `gamepad_input_events`, `gamepad_rumble`; `rumble.rs` tests.
- [ ] **T12g — gestures.** Pinch from SDL; rotation, double tap, pan recognisers. Scripted test.

## New targets

- [ ] **T12h — web spike.** `-os wasm32_emscripten`: hello world, headless app with the single-threaded pool, then SDL3 + sokol GLES3 clearing a canvas. Go / no-go recorded.
- [ ] **T12i — web build.** `tools/deps.vsh --web`, `tools/platform.vsh web`, `glsl300es`, D15 tier, assets, lifecycle; cross-platform set in headless Chrome.
- [ ] **T12j — iOS.** `tools/deps.vsh --ios`, `tools/platform.vsh ios`, main callbacks, bundle, safe area, lifecycle; cross-platform set in the simulator.
- [ ] **T12k — Android.** `tools/deps.vsh --android`, `tools/platform.vsh android`, APK without Gradle, AssetManager, lifecycle, back button; emulator smoke run.
- [ ] **T12l — Wayland.** Linux CI job with weston headless and `SDL_VIDEO_DRIVER=wayland`; first run with the user's go-ahead.
- [ ] **T12m — D15 revisit.** GLES3 gap table; ports per decision 4.

## Close

- [ ] **T12n — report.** Module READMEs, `docs/modules.md`, `examples/README.md`, gates, roadmap status; plan and todo to `tasks/archive/`.
