# Phase 12 — Platform breadth

> **Status:** draft · 2026-12-05 · Mohammed. Builds on Phase 5 (window, input, render core; done on macOS 2026-11-13). Independent of Phase 11; runs beside Phases 11 and 13. Scope decisions in §8 are open until the user answers them.
> **Roadmap:** [Phase 12](../../roadmap.md#phase-12--platform-breadth) · **Decisions exercised:** D2 (SDL3), D3 (vendored sokol), D5 (shaders), D7 (memory), D12 (task pool, single-threaded mode), D14 (sokol gaps), D15 (GLES3 / WebGL2 tier)
> **Bevy reference:** `docs/bevy/08-math-media-platform.md` §8, §9, §15; `05-render-core.md` (surfaces)
> **Upstream sources:** Bevy 0.20.1 at `.ref/bevy` (`crates/bevy_window` (`monitor.rs`, `window.rs`), `bevy_winit` (`state.rs`, `winit_config.rs`, `winit_monitors.rs`, `system.rs`), `bevy_input/src/gamepad.rs`, `bevy_input/src/gestures.rs`, `bevy_gilrs`, `bevy_android`, `bevy_asset/src/io/{wasm,android}.rs`, `examples/window`, `examples/input`, `examples/mobile`); SDL 3.4.20 (`vendor/bin/sdl3`, `vendor/SDL`); sokol `f3a4229` (`vendor/sokol`)
> **Starting point:** `pkg/window`, `pkg/input`, `pkg/sdl` (runner, events, native windows), `internal/sdl3` (video, input, events, a first gamepad binding), `pkg/render/render.v` (`RenderDevice`: one surface per process), `internal/sokol_gfx/glue_*` (one Metal layer, one D3D11 swapchain, one GL context)

## 1. Goal

At the end of Phase 12 a Volery app runs with several windows on several monitors, reads gamepads (with dead zones and rumble) and touchpad gestures, saves power when idle, and builds unchanged for the web, iOS and Android as well as macOS, Linux (X11 and Wayland) and Windows:

```v
fn spawn_second_window(mut c ecs.Commands) {
	second := c.spawn(window.Window{
		title: 'Second window'
		position: window.WindowPositionCentered{window.MonitorSelection.index(1)}
	}).id()
	c.spawn(camera.Camera3d{}, camera.render_target_window(second),
		transform.Transform.from_xyz(6, 0, 0).looking_at(math.Vec3.zero, math.Vec3.y))
}

struct GamepadView {
	id      ecs.Entity
	gamepad &input.Gamepad
}

struct RumbleOnSouth {
	gamepads ecs.Query[GamepadView]
mut:
	rumble ecs.MessageWriter[input.GamepadRumbleRequest]
}

fn (mut s RumbleOnSouth) run() ! {
	for g in s.gamepads.iter() {
		if g.gamepad.just_pressed(.south) {
			s.rumble.write(input.GamepadRumbleRequest.add(g.id, 300 * time.millisecond,
				input.GamepadRumbleIntensity.strong_motor(0.5)))
		}
	}
}
```

(Sketch: exact names follow the existing `volery.ecs` message API when T12e lands.)

That is Bevy's `window/multiple_windows` and `input/gamepad_rumble` in V. The same program builds with `v run tools/platform.vsh web|ios|android <example>`.

## 2. Scope

### Modules and build order

```
runner split (sdl) ── update modes ─┬── monitors ── window extras ──┐
                                    ├── multiple windows (render) ───┤
gamepad core (input) ── gamepad SDL backend (sdl) ── gestures ───────┤
                                                                      ├── web (WebGL2) ── iOS ── Android ── Wayland (CI) ── D15 revisit
```

Desktop slices land first on macOS (with their Linux GL and Windows D3D11 code in the same slice). The mobile and web targets build on the runner split, which turns the SDL loop into SDL's main-callback shape (init / iterate / event / quit): the browser and iOS do not let a program own its main loop.

### In scope

| Area | What | Bevy source | Tests |
|---|---|---|---|
| Runner shape | `pkg/sdl` runner split into `app_init`, `app_iterate`, `app_event`, `app_quit` (SDL's `SDL_MAIN_USE_CALLBACKS` shape, the role of winit's `ApplicationHandler`). Desktop keeps a plain loop over them; web registers `iterate` with `emscripten_set_main_loop`; iOS and Android enter through SDL's main callbacks. No behaviour change on desktop. | `bevy_winit/src/state.rs` | existing `runner_test.v`, `events_test.v` |
| Update modes | `UpdateMode.reactive` with Bevy 0.20's `react_to_device_events`, `react_to_user_events`, `react_to_window_events`; `UpdateMode.reactive_low_power`; `SdlSettings.desktop_app` / `game` / `mobile` presets as Bevy's; `RequestRedraw`; `low_power` example | `bevy_winit/src/winit_config.rs` | `state.rs` reactive tests |
| Monitors | `Monitor` entities (name, physical size and position, refresh rate in mHz, scale factor, `video_modes`), `PrimaryMonitor`, `VideoMode`; the `OnMonitor` / `HasWindows` relationship; hot-plug through `SDL_EVENT_DISPLAY_*` (spawn / update / despawn); `MonitorSelection` gains `index(n)` and `entity(e)`; `WindowMode.fullscreen` with `VideoModeSelection` (current or a specific mode); `monitor_info` | `bevy_window/src/monitor.rs`, `bevy_winit/src/winit_monitors.rs` | message-pipeline tests on SDL's dummy driver |
| Multiple windows | `RenderDevice` split from surfaces: one device, one `WindowSurfaceState` per window entity. Metal: one `CAMetalLayer` per window, drawable and depth texture per layer. D3D11: one device, one DXGI swapchain per `HWND`. GL: one context shared by all windows, `SDL_GL_MakeCurrent` per window before its passes, `swap` per window (`GlSurface` carries the window pointer). Present mode per window (vsync on the last present only for GL). `ExtractedWindows` keyed by entity; cameras with `RenderTarget` window entities draw into their window; windows without a camera are cleared; windows created and closed at run time; `multiple_windows`, `multi_window_text` | `bevy_render/src/view/window/mod.rs`, `bevy_winit/src/system.rs` | surface lifecycle tests, two-window screenshot |
| Window extras | `scale_factor_override` (runtime change), `transparent_window` (Metal `opaque = NO`, D3D11 `DXGI_ALPHA_MODE_PREMULTIPLIED` through DirectComposition only where SDL allows, GL alpha), `window_drag_move` (`start_drag_move` / `start_drag_resize` through `SDL_SetWindowHitTest`, SDL3 has no begin-drag call), `persisting_window_settings` (Phase 4 `settings`), `WindowResizeConstraints` per window | `bevy_window/src/window.rs` | `window.rs` 2 (done), example `.out` / screenshots |
| Gamepad core | `volery.input` gamepads as Bevy 0.20: `Gamepad` component on a gamepad entity (`ButtonInput[GamepadButton]`, `Axis[GamepadInput]`, vendor and product ids, name), `GamepadSettings` with `ButtonSettings`, `AxisSettings` (dead zones, live zones, threshold), `ButtonAxisSettings`; messages `RawGamepadEvent`, `RawGamepadButtonChangedEvent`, `RawGamepadAxisChangedEvent`, `GamepadConnectionEvent`, `GamepadButtonStateChangedEvent`, `GamepadButtonChangedEvent`, `GamepadAxisChangedEvent`, `GamepadEvent`; `gamepad_connection_system`, `gamepad_event_processing_system`; `GamepadRumbleRequest` and `GamepadRumbleIntensity` | `bevy_input/src/gamepad.rs` | `gamepad.rs` 25 |
| Gamepad backend | In `pkg/sdl` (Bevy's `bevy_gilrs`): SDL3 gamepad events → raw gamepad messages in `PreUpdate` before `InputSystems`; gamepads spawned on `SDL_EVENT_GAMEPAD_ADDED`, despawned on removal; rumble (`SDL_RumbleGamepad`, strong → low-frequency motor, weak → high-frequency motor; durations and `stop`) in `PostUpdate` / `RumbleSystems`; scripted gamepads through SDL virtual joysticks, so examples and tests run headless; `gamepad_input`, `gamepad_input_events`, `gamepad_rumble` | `bevy_gilrs` | `rumble.rs` 2, backend tests on virtual joysticks |
| Gestures | `PinchGesture` from `SDL_EVENT_PINCH_*`; `RotationGesture`, `DoubleTapGesture`, `PanGesture` recognised in the engine from touches and trackpad where SDL has no event (Bevy gets them from winit on macOS / iOS only) | `bevy_input/src/gestures.rs` | recogniser tests |
| Web (WebGL2) | `tools/platform.vsh web <example>`: V with `-os wasm32_emscripten`, the single-threaded task pool (D12 `-d volery_single_threaded`), SDL3 built with emcmake from `vendor/SDL`, sokol's `SOKOL_GLES3` backend on WebGL2, the `glsl300es` dialect in `pkg/shader` (glslang and SPIRV-Cross built with emcc; variants compiled at startup or precompiled into the bundle, §8), text and image C libraries built with emcc, assets through the emscripten file system (§8), D15's GLES3 tier, canvas resize and device-pixel ratio, browser lifecycle → `AppLifecycle`. A screenshot run in headless Chrome. | `bevy_asset/src/io/wasm.rs`, `bevy_render` WebGL2 limits | build test, headless-browser screenshot |
| iOS | `tools/platform.vsh ios <example>`: V `-os ios`, Metal, the iOS slice of SDL's xcframework from the release, an `.app` bundle with assets, `Info.plist`, simulator install and launch through `xcrun simctl`; safe area, orientation and `AppLifecycle` (suspended / resumed / will-suspend), touch; screenshot from the simulator | `examples/mobile` | simulator screenshot |
| Android | `tools/platform.vsh android <example>`: V `-os android` with the NDK's clang, GLES3 (sokol `SOKOL_GLES3`), SDL3's Android libraries and Java glue from the release `.aar`, an APK assembled without Gradle (`aapt2`, `javac`, `d8`, `zipalign`, `apksigner` from `~/android-home/build-tools`), assets from the APK (`SDL_IOFromFile` reads the `AssetManager`), `AppLifecycle`, touch, back button | `bevy_android`, `bevy_asset/src/io/android.rs`, `examples/mobile` | emulator smoke run (§8) |
| Wayland | SDL's Wayland driver with EGL for GL; `SDL_VIDEO_DRIVER=wayland` in a Linux CI job (weston headless); scale factors and decorations as SDL gives them | `bevy_winit` (wayland feature) | CI only |
| D15 revisit | Table of the GLES3 (Android, WebGL2) feature gap against Bevy on Android (Vulkan) and WebGPU; ports of cheap, valuable compute effects to fragment shaders (§8) | — | per port |

### Out of scope

| Item | Where |
|---|---|
| WebGPU, unless §8 decides otherwise: SPIRV-Cross emits no WGSL, so the web on WebGPU needs Tint (a large C++ dependency) or WGSL ports of every shader | §8 question 1 |
| App store packaging, code signing for devices, Play / App Store submission | not planned |
| tvOS, visionOS, Android TV | not planned |
| Vulkan on Android (sokol's Vulkan backend exposes no handles, D3) | D15 revisit, gap register |
| HTTP asset sources with cache | Phase 13 (the web reader here reads the bundled file system or plain `fetch`, §8) |
| Accessibility on mobile (AccessKit on Android / iOS) | Phase 9 owns `a11y`; noted |

### Rules for this phase

- Only `pkg/sdl` (and `audio`, `clipboard` as today) imports `volery.internal.sdl3`; only `pkg/render` imports `volery.internal.sokol_gfx`. New native glue (per-window Metal layers, per-HWND D3D11 swapchains) stays in `internal/sokol_gfx`; vendored SDL and sokol stay unpatched.
- Every slice writes its Linux GL and Windows D3D11 paths in the same commit; running them goes to [`tasks/30-11-26-non-macos-verification-todo.md`](../../tasks/30-11-26-non-macos-verification-todo.md).
- Changes to `pkg/render` are limited to the device, surface, extract-windows and present code; Phase 11 threads own the rest of the render module. Rebase, don't overwrite.
- Web, iOS and Android build tools live in `tools/platform.vsh` and write only under `vendor/bin/<target>/` and `build/<target>/` (git-ignored).

## 3. Design

### 3.1 Runner as callbacks

```v
// pkg/sdl/runner.v
struct Runner {
mut:
	app      &app.App
	st       &SdlState
	settings SdlSettings
	script   ScriptedInput
	frame    int
	redraw   bool
}

fn (mut r Runner) init() !               // SDL_AppInit: SDL up, plugins finished
fn (mut r Runner) event(ev &sdl3.Event)  // SDL_AppEvent: translate + apply
fn (mut r Runner) iterate() ?app.AppExit // SDL_AppIterate: create windows, update, sync
fn (mut r Runner) quit()                 // SDL_AppQuit: shutdown hooks, destroy windows
```

Desktop: `run()` calls `init`, then loops `poll → event`, `iterate` (reactive modes wait in between), then `quit`; today's behaviour, tests unchanged. Web: `emscripten_set_main_loop_arg(iterate_cb, &r, 0, false)`; events are polled inside `iterate`. iOS and Android: V's `main` is replaced by SDL's `SDL_EnterAppMainCallbacks` with C trampolines into the `Runner`. Reactive waiting on web and mobile follows the platform: the browser's `requestAnimationFrame` (continuous) or pausing the main loop until an event (reactive); on mobile, SDL's `SDL_HINT_MAIN_CALLBACK_RATE`.

### 3.2 Multiple windows in render

```v
// pkg/render/render.v
pub struct RenderDevice {
pub mut:
	ready    bool
	backend  sg.Backend
	surfaces map[u64]WindowSurfaceState // by window entity bits
}

pub struct WindowSurfaceState {
	handles window.SurfaceHandles
	native  voidptr // Metal layer state, D3D11 swapchain state; nil on GL
	width   int
	height  int
}
```

The device is created from the first surface (sokol needs a device at setup; GL needs a current context). Each later window gets its own native state from `internal/sokol_gfx` glue (`volery_mtl_surface_create(layer)`, `volery_d3d11_surface_create(hwnd)`); GL shares the one context. Per frame, for each window in camera order: begin (make current, next drawable), the views targeting it, the composite to its swapchain, present. Destruction runs through the existing `prepare_surface_destruction` hook, now per surface. Screenshots target a window entity (already in Bevy's `Screenshot::window`).

### 3.3 Gamepads

Bevy's 0.20 design is kept: a gamepad is an entity; `Gamepad` holds digital and analog state; raw messages from the backend are filtered by `GamepadSettings` in `gamepad_event_processing_system` into the processed messages, which also update `Gamepad`. Dense enums (`GamepadButton` 19 + `other(u8)`, `GamepadAxis` 6 + `other(u8)`) use the Phase 5 `ButtonInput` bitsets; `other` falls back to a small map. `GamepadInput` is a sum type `GamepadAxis | GamepadButton`. SDL's `SDL_GamepadButton` and `SDL_GamepadAxis` map one-to-one to Bevy's names (`south`, `east`, `left_trigger2` from the analog triggers, which SDL reports as axes and Bevy as button axes).

### 3.4 Targets

| Target | V | C toolchain | SDL3 | sokol backend | Shader dialect | Threads |
|---|---|---|---|---|---|---|
| web | `-os wasm32_emscripten` | emcc 6.0 (Homebrew) | built from `vendor/SDL` with emcmake | `SOKOL_GLES3` (WebGL2) | `glsl300es` | single (D12) |
| iOS | `-os ios` | `xcrun -sdk iphoneos/iphonesimulator clang` | release xcframework, iOS slices | Metal | MSL (iOS) | pool |
| Android | `-os android` | NDK 29 clang, API 26+ | release `.aar` (`.so` + Java) | `SOKOL_GLES3` | `glsl300es` | pool |

`tools/deps.vsh` gains `--web`, `--ios`, `--android` to fetch or build SDL3, the SPIR-V libraries and the text and image libraries for each target into `vendor/bin/<lib>/<id>/<target>/`. `tools/platform.vsh` builds an example for a target, bundles `assets/` and launches it (browser, simulator, emulator) with a watchdog, then exits.

## 4. Dependencies

| Library | Version | Binding | Licence |
|---|---|---|---|
| SDL3 | 3.4.20 (pinned) — macOS framework, iOS xcframework slices, Android `.aar` from the release; web built from `vendor/SDL` | `volery.internal.sdl3` (gamepad, joystick, display, hit-test, pinch, main-callback additions) | zlib |
| sokol_gfx | `f3a4229` (pinned) with `SOKOL_GLES3` for web and Android | `volery.internal.sokol_gfx` plus new per-surface glue | zlib |
| emscripten | 6.0.13 (Homebrew; recorded, not vendored) | toolchain | MIT / LLVM |
| Android NDK / build tools | NDK 29.0.14206865, build-tools 36 (local `~/android-home`; recorded) | toolchain | Apache 2.0 |

No new vendored libraries unless §8 question 1 picks WebGPU (Tint).

## 5. Tasks

Ordered; each lands with its tests and its Linux GL / Windows D3D11 code. Letter ids follow Phase 11's (`T12a`, …); commit messages start with them.

- [ ] **T12a — Runner split and update modes**: §3.1 callbacks with the desktop loop on top; Bevy 0.20 `UpdateMode` flags, `reactive_low_power`, the `mobile` preset; `window/low_power`.
- [ ] **T12b — Monitors**: `Monitor`, `PrimaryMonitor`, `VideoMode`, `OnMonitor` / `HasWindows`, hot-plug, `MonitorSelection.index` / `entity`, `VideoModeSelection`; `window/monitor_info`.
- [ ] **T12c — Multiple windows**: §3.2 in `pkg/render` and `internal/sokol_gfx` (Metal, D3D11, GL), per-window present and resize, run-time create and close; `window/multiple_windows`, `window/multi_window_text`.
- [ ] **T12d — Window extras**: `scale_factor_override`, `transparent_window`, `window_drag_move`, `persisting_window_settings`.
- [ ] **T12e — Gamepad core**: §3.3 in `pkg/input`; the 25 `gamepad.rs` tests.
- [ ] **T12f — Gamepad backend**: SDL3 gamepads, rumble, virtual joysticks for scripts; `input/gamepad_input`, `gamepad_input_events`, `gamepad_rumble`; `rumble.rs` tests.
- [ ] **T12g — Gestures**: pinch from SDL, rotation / double tap / pan recognisers; scripted test.
- [ ] **T12h — Web spike**: `hello_world` and a headless app under `-os wasm32_emscripten` (GC, single-threaded pool), then SDL3 + sokol GLES3 clearing a canvas. Go / no-go recorded before T12i.
- [ ] **T12i — Web build**: `tools/deps.vsh --web`, `tools/platform.vsh web`, `glsl300es`, D15 tier on WebGL2, assets, lifecycle; Phase 5–7 examples in headless Chrome.
- [ ] **T12j — iOS**: `tools/deps.vsh --ios`, `tools/platform.vsh ios`, main callbacks, bundle, safe area, lifecycle; Phase 5–7 examples in the simulator.
- [ ] **T12k — Android**: `tools/deps.vsh --android`, `tools/platform.vsh android`, APK without Gradle, AssetManager reads, lifecycle, back button; emulator smoke run.
- [ ] **T12l — Wayland**: Linux CI job on weston headless with `SDL_VIDEO_DRIVER=wayland` (workflow change pushed; first run needs the user's go-ahead).
- [ ] **T12m — D15 revisit**: gap table; ports per §8 question 4.
- [ ] **T12n — Report**: module READMEs, `docs/modules.md`, examples README, gates ticked, roadmap status, plan and todo archived.

## 6. Acceptance

| Gate | Passes when |
|---|---|
| P1 — window and input parity | `gamepad.rs` 25, `rumble.rs` 2 and the Phase 12 `state.rs` tests pass as V tests |
| P2 — desktop examples | the desktop examples below run on macOS (Metal) under scripted input or a screenshot recipe; their GL and D3D11 paths compile |
| P3 — web | the Phase 5–7 example set below builds for the web and its screenshots match the Metal references within the GL tolerance in headless Chrome |
| P4 — iOS | the same set runs in the iOS simulator; screenshots match within tolerance |
| P5 — Android | the same set builds as APKs; the smoke run (§8) passes |
| P6 — Linux Wayland, Windows | listed in the non-macOS todo (untested, implemented) |

**Desktop examples** (checked against `.ref/bevy/examples` on 2026-12-05): `window/multiple_windows`, `window/multi_window_text`, `window/monitor_info`, `window/low_power`, `window/scale_factor_override`, `window/transparent_window`, `window/window_drag_move`, `window/persisting_window_settings`, `input/gamepad_input`, `input/gamepad_input_events`, `input/gamepad_rumble`. (`input/touch_input` and `touch_input_events` were done in Phase 5; they re-run on iOS and Android.)

**Cross-platform set** (web, iOS, Android): `window/clear_color`, `shader/shader_material`, `2d/2d_shapes`, `2d/sprite`, `3d/3d_scene`, `3d/3d_shapes`, `ui/button`, `input/touch_input`; `examples/mobile`'s scene as `mobile/mobile`.

## 7. Rust-shaped designs replaced

| Bevy mechanism | Why Bevy has it | V design |
|---|---|---|
| winit `ApplicationHandler` trait and `EventLoop::run_app` | winit's callback API, Rust ownership of the loop | `Runner` struct with four methods matching SDL's main callbacks; C trampolines for the platforms that call back |
| `gilrs` and its `Gilrs` instance behind `NonSend` | gilrs is not `Send` on some platforms | SDL gamepads owned by `pkg/sdl` on the main thread, as windows are |
| `RawHandleWrapper` per window with `raw-window-handle` traits | crate-independent handles | `SurfaceHandles` sum type per window (Phase 5), now with the SDL window pointer on GL |
| `#[cfg(target_arch = "wasm32")]` / `target_os` module gates | Rust conditional compilation | V `$if emscripten ?`, `$if ios`, `$if android` and `_web.v` / `_ios.v` / `_android.v` file suffixes |
| `wasm-bindgen`, `web-sys` | Rust to JS | emscripten's C APIs (`emscripten.h`, `html5.h`) called from V |
| `android-activity` crate, `AndroidApp` | Rust NativeActivity glue | SDL3's `SDLActivity` Java glue from the release |

## 8. Risks and open questions

**Open decisions for the user** (recommendations first):

1. **Web graphics API.** WebGL2 only in this phase (sokol GLES3, SPIRV-Cross → GLSL ES 3.0, D15 tier), WebGPU recorded as a gap, *recommended*; or WebGL2 then WebGPU in this phase, vendoring Tint (Dawn's WGSL writer, C++, large) for the WGSL dialect; or WebGPU first.
2. **iOS and Android without devices.** iOS runs in the simulator with screenshot checks; Android builds APKs and runs a memory-gated smoke test on the emulator (it takes 2–4 GB), *recommended*; or both build only; or prepare device signing and store packaging too.
3. **Gamepad backend.** SDL3's gamepad API (already linked; covers web, iOS and Android; rumble; virtual joysticks make scripted tests possible), *recommended*. gilrs is Rust and not an option; a hand-written per-OS backend has no advantage.
4. **D15 revisit.** Measure the GLES3 gap now, port effects to fragment shaders after Phase 11 lands (its shaders are still moving), *recommended*; or port the cheap ones (atmosphere LUTs, auto exposure) inside this phase.
5. **Web assets.** Bundle `assets/` into emscripten's preloaded file system (fast to land), *recommended*, with Bevy's HTTP `fetch` reader moving to Phase 13's HTTP asset sources; or a `fetch`-based reader now, as Bevy's `WasmAssetReader`.
6. **Shaders on web and mobile.** Compile variants at run time as on desktop (glslang and SPIRV-Cross built for each target, ~4 MB of wasm), *recommended* for parity; or precompile reachable variants into the bundle at build time.

**Risks**

| Risk | Impact | Mitigation | Touches |
|---|---|---|---|
| V's runtime or Boehm GC under emscripten fails on the pinned V | High (web) | T12h spike first; `-gc none` with arenas is not acceptable (D7), so a failing GC is a recorded no-go and the web moves to the gap register | D7 |
| Multi-window changes collide with Phase 11 work in `pkg/render` | Medium | Touch only device / surface / present code; small commits; rebase | — |
| sokol GL shares one context across windows; vsync per window stalls | Medium | Swap interval 0 on all but the last presented window, as many SDL apps do | D14 |
| SDL3 release has no prebuilt web build | Low | Build from `vendor/SDL` with emcmake on demand | D2 |
| Android emulator memory on a 16 GB Mac | Medium | Smoke run only when `memory_pressure` shows > 50 % free, nothing else heavy running, watchdog kills it | — |
| Headless Chrome WebGL2 uses SwiftShader; results differ from Metal | Low | GL tolerance; references stay Metal | — |
| Transparent windows on D3D11 need a composition swapchain | Low | Implemented, untested; noted in the non-macOS todo | — |
