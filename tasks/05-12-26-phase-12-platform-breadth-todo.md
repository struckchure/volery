# Todo: Phase 12 — Platform breadth

Written 2026-12-05. [Plan and decisions](05-12-26-phase-12-platform-breadth-plan.md).
Spec: [phase-12-platform-breadth.md](../docs/phases/phase-12-platform-breadth.md).
Tick each item here, in the spec's task list (§5) and in the roadmap's Progress column in the same commit.

## Desktop (macOS first, GL and D3D11 paths in the same slice)

- [x] **T12a — runner split and update modes.** `pkg/sdl` `Runner` with `init`, `event`, `iterate`, `quit`; desktop loop on top. `UpdateMode` reactive flags (device, user, window events), `reactive_low_power`, `SdlSettings.mobile`. Example `window/low_power`. Tests: existing runner and event tests unchanged; reactive-flag tests.
  Done 2026-12-05: `pkg/sdl/runner.v` (`Runner.new`, `init`, `event`, `iterate`, `quit`, `wait_ms`; `run` is the desktop loop over them; Bevy's `should_update`, scheduled tick start and mode-change reset). `UpdateReactive` gains Bevy's three `react_to_*` flags; `reactive`, `reactive_low_power`; presets `game` (unfocused now low power at 60 Hz, as Bevy), `desktop_app`, `mobile`, `continuous`. `SdlSettings` is a resource read every turn (`pub mut` fields). `EventLoopProxy.wake_up` (Bevy's `EventLoopProxyWrapper`) pushes `SDL_EVENT_USER`. SDL events are classed window / device / user (`event_class`): winit's raw device events have no SDL equivalent, so displays, device hot-plug, joysticks, gamepads, audio, sensors, cameras and render events count as device events. `pkg/sdl` tests pass (5 files, new `update_mode_test.v`: classes, presets, low power, waits, run-time mode change, wake-up). `window/low_power` scripted run cycles all four modes; 6 s Metal smoke run clean.
- [x] **T12b — monitors.** `window.Monitor`, `PrimaryMonitor`, `VideoMode`, `OnMonitor` / `HasWindows`; `internal/sdl3` display bindings; spawn / update / despawn on `SDL_EVENT_DISPLAY_*`; `MonitorSelection.index` / `entity`; `WindowMode.fullscreen` with `VideoModeSelection`. Example `window/monitor_info` (moved to T12c: it opens a window per monitor).
  Done 2026-12-05: `pkg/window/monitor.v` (`Monitor`, `PrimaryMonitor`, `VideoMode`, the `OnMonitor` / `HasWindows` relationship with `linked_spawn`); `MonitorSelection` (`MonitorCurrent | MonitorEntity | MonitorIndex | MonitorPrimary`), `VideoModeSelection` (`VideoMode | VideoModeCurrent`) and `WindowMode` (`BorderlessFullscreen | Fullscreen | Windowed`) are now sum types as Bevy's enums with data. `internal/sdl3/display.c.v`; `pkg/sdl/monitors.v`: monitors spawned at start and rescanned after display events (removed ones lose `HasWindows`, then despawn, as Bevy), `OnMonitor` kept current per frame, Bevy's `select_monitor` and `get_selected_videomode`, fullscreen on a chosen monitor with Bevy's borderless fallback, centring on a chosen monitor. Physical sizes from SDL's pixel density; scale factor = content scale × density (2.0 on this Retina display, as winit). Tests: `monitors_test.v` (dummy driver: entities, primary, `OnMonitor` / `HasWindows`, selections, removal; video-mode conversion); `pkg/sdl` and `pkg/window` pass. Real display probed: Built-in Retina 3600×2338, 120 Hz, 132 modes. Fullscreen switching not exercised on screen.
- [ ] **T12c — multiple windows.** `RenderDevice` with per-window surfaces (spec §3.2); per-layer Metal glue, per-HWND D3D11 swapchains, shared GL context with make-current per window; per-window present, resize, create and close at run time. Examples `window/multiple_windows`, `window/multi_window_text`, `window/monitor_info`.
- [ ] **T12d — window extras.** `scale_factor_override`, `transparent_window`, `window_drag_move` (hit test), `persisting_window_settings`.
- [ ] **T12e — gamepad core.** `pkg/input/gamepad.v`: `Gamepad`, settings, messages, connection and processing systems, rumble request types. The 25 `gamepad.rs` tests.
- [ ] **T12f — gamepad backend.** `pkg/sdl` gamepads (events, spawn / despawn, rumble), `internal/sdl3` gamepad, joystick and virtual-joystick bindings, scripted gamepads. Examples `input/gamepad_input`, `gamepad_input_events`, `gamepad_rumble`; `rumble.rs` tests.
- [ ] **T12g — gestures.** Pinch from SDL; rotation, double tap, pan recognisers. Scripted test.

## New targets

- [ ] **T12h — web spike.** `-os wasm32_emscripten`: hello world, headless app with the single-threaded pool, then SDL3 + sokol GLES3 clearing a canvas. Go / no-go recorded.
- [ ] **T12i — web build.** `tools/deps.vsh --web`, `tools/platform.vsh web`, `glsl300es`, D15 tier, preloaded assets, `-d volery_precompiled_shaders`, lifecycle; cross-platform set in headless Chrome.
- [ ] **T12j — iOS.** `tools/deps.vsh --ios`, `tools/platform.vsh ios`, main callbacks, bundle, safe area, lifecycle; cross-platform set builds for simulator and device; run steps for the user.
- [ ] **T12k — Android.** `tools/deps.vsh --android`, `tools/platform.vsh android`, APK without Gradle, AssetManager, lifecycle, back button; APKs build; run steps for the user.
- [ ] **T12l — Wayland.** Linux CI job with weston headless and `SDL_VIDEO_DRIVER=wayland`; first run with the user's go-ahead.
- [ ] **T12m — D15 revisit.** After Phase 11 is Done: GLES3 gap table, then fragment-shader ports.

## Close

- [ ] **T12n — report.** Module READMEs, `docs/modules.md`, `examples/README.md`, gates, roadmap status; plan and todo to `tasks/archive/`.
