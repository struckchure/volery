# Phase 12 — Platform breadth

> **Status:** Done 2026-12-05 on macOS, web build included (WebGL2, verified in headless Chrome and by the user) ([report](../../tasks/05-12-26-phase-12-platform-breadth-report.md); plan and todo in [tasks/archive/](../../tasks/archive/05-12-26-phase-12-platform-breadth-todo.md)) · Mohammed. Builds on Phase 5 (window, input, render core; done on macOS 2026-11-13). Independent of Phase 11; runs beside Phases 11 and 13. Scope decisions in §8 answered 2026-12-05.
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
| Android | `-os android` | NDK 29 clang, API 26+ | built from `vendor/SDL` with the NDK (`.so`; Java from `android-project/`) | `SOKOL_GLES3` | `glsl300es` | pool |

`tools/deps.vsh` gains `--web`, `--ios`, `--android` to fetch or build SDL3, the SPIR-V libraries and the text and image libraries for each target into `vendor/bin/<lib>/<id>/<target>/`. `tools/platform.vsh` builds an example for a target, bundles `assets/` and launches it (browser, simulator, emulator) with a watchdog, then exits.

#### iOS

Build only: `tools/platform.vsh` makes the `.app`; installing and running it are printed for the user (no simulator or device is started by the tools).

```sh
v run tools/deps.vsh --ios                                  # once (macOS + Xcode; ~6 min, the SPIR-V libraries twice)
VJOBS=1 v run tools/platform.vsh ios examples/input/touch_input.v           # simulator: build/ios/touch_input/TouchInput.app
VJOBS=1 v run tools/platform.vsh ios examples/window/clear_color.v --device # device: build/ios/clear_color-device/ClearColor.app
xcrun simctl install booted build/ios/touch_input/TouchInput.app
xcrun simctl launch --console-pty booted org.volery.examples.touch-input
```

Options: `--device` (iphoneos arm64; default the arm64 simulator), `--debug` (`-O0 -g`), `--bundle-id <id>` (default `org.volery.examples.<name>` with `_` → `-`). The minimum iOS is 15.0.

How it works:

- **Libraries.** `deps.vsh --ios` unpacks the release dmg's `ios-arm64` and `ios-arm64_x86_64-simulator` xcframework slices into `vendor/bin/sdl3/3.4.20/ios/` and `.../ios-simulator/` (same dmg and sha256 as macOS), and cross-compiles the C glue (Wuffs, stb_vorbis, dr_wav), the text libraries and the SPIR-V libraries with their C++ glue with `xcrun -sdk iphoneos|iphonesimulator clang -arch arm64` (CMake's iOS toolchain for the SPIR-V libraries) into `vendor/bin/<lib>/<id>/ios/` and `.../ios-simulator/`, beside the host builds.
- **Bindings.** They keep naming the host builds; `platform.vsh` swaps every `vendor/bin/<lib>/<id>/<file>` in V's flags for `vendor/bin/<lib>/<id>/<target>/<file>`. Only what has no host counterpart is in the bindings: `internal/sdl3` links the device slice under `$if ios` (switched to the simulator slice for simulator builds), the C++ bindings add `#flag ios -lc++` and `internal/coretext` its frameworks (`#flag darwin` does not cover iOS), `internal/sokol_gfx` takes the Metal glue on iOS too (sokol picks `metal_ios`/`metal_simulator` itself), `pkg/sdl` creates the Metal view on iOS, and `volery_sdl_platform.c` keeps its AppKit code to `TARGET_OS_OSX` (iOS gets the stubs: no window drags or trackpad gestures).
- **Program.** `v -os ios -o app.c -dump-c-flags flags.txt` writes the C and its flags (V then fails building its helper objects for the host, after the dump; ignored). V's helper objects (Boehm GC helpers, segfault handler, threads, NSLog) are compiled again from their sources, `-lgc` becomes V's bundled `thirdparty/libgc/gc.c`, and `tools/ios/include/` stands in for the two headers V includes that the iOS SDK lacks or refuses (`sys/ptrace.h`, `mach/mach_vm.h`) and declares `WrappedNSLog` (`volery_ios_prelude.h`).
- **Entry point.** UIKit owns `main`: the program's `main` is renamed `volery_app_main` and `tools/ios/main.c` starts it with `SDL_RunApp`. The runner's polling loop is unchanged (SDL pumps the UIKit run loop in `SDL_PollEvent`). Before that it sets `VOLERY_ASSET_ROOT` to the bundle and changes to the app's writable `tmp/` (the bundle is read-only on a device; examples write `build/` relative to the working directory).
- **Bundle.** `<Name>.app/` holds the executable (rpath `@executable_path/Frameworks`), `Info.plist` (`UILaunchScreen`, iPhone and iPad, arm64), `Frameworks/SDL3.framework`, and the checkout's `assets/` and `shaders/` (without `gen/`) at the same relative places. Shader tables name checkout paths (`@FILE`), so on iOS `VariantTable.from_sources` maps them into the bundle and keeps the variant cache in `Library/Caches/volery/`; variants compile on first use on the device, as on desktop, with SPIRV-Cross's iOS MSL platform.
- **Signing.** Simulator builds are signed ad hoc. Device builds are signed when `VOLERY_IOS_SIGN_IDENTITY` names a code-signing identity (`security find-identity -v -p codesigning`); with `VOLERY_IOS_PROFILE` (a `.mobileprovision` for the bundle id, a wildcard one works) the profile is embedded and its entitlements used, a wildcard app id narrowed to the bundle id. Otherwise the app is left unsigned and the commands to sign it are printed. Install on a device with `xcrun devicectl device install app --device <id> <app>`.

#### Android

Build only: `tools/platform.vsh` makes a signed debug APK for arm64-v8a; installing and running it are printed for the user (no emulator or device is started by the tools). Needs the Android SDK at `$ANDROID_HOME` (NDK `29.0.14206865` unless `$ANDROID_NDK_HOME` names one, build-tools `36.0.0`, platform `android-36`), JDK 17 (`javac`, `keytool`) and the `vendor/SDL` submodule checked out (`git submodule update --init --checkout vendor/SDL`; it has `update = none`). No Gradle.

```sh
v run tools/deps.vsh --android                                     # once (~10 min: SDL3 and the SPIR-V libraries with CMake)
VJOBS=1 v run tools/platform.vsh android examples/input/touch_input.v  # build/android/touch_input/touch_input.apk
adb install -r build/android/touch_input/touch_input.apk
adb shell am start -n org.volery.examples.touch_input/.VoleryActivity
adb logcat | grep -E "SDL|volery"
```

Options: `--debug` (`-O0 -g`, libraries not stripped), `--package <name>` (default `org.volery.examples.<name>`, with an `x` in front of a name that starts with a digit: `3d_scene` → `org.volery.examples.x3d_scene`). minSdk 26, targetSdk 36.

How it works:

- **Libraries.** `deps.vsh --android` builds `libSDL3.so` from `vendor/SDL` with CMake and the NDK's `android.toolchain.cmake` (`arm64-v8a`, API 26, no `SDL3.jar`) into `vendor/bin/sdl3/3.4.20/android-arm64/` (`include/`, `lib/`), and cross-compiles the C glue, the text libraries and the SPIR-V libraries with their C++ glue with `aarch64-linux-android26-clang` (the toolchain file, `ANDROID_STL=c++_static`, for the SPIR-V libraries) into `vendor/bin/<lib>/<id>/android-arm64/`.
- **Bindings.** `internal/sdl3` links `android-arm64/` under `$if android`; `internal/sokol_gfx` takes sokol's `SOKOL_GLES3` backend with the GL readback (`-lGLESv3 -lEGL`); `pkg/sdl` asks SDL for an OpenGL ES 3.0 context (`SDL_GL_CONTEXT_PROFILE_ES`); `volery_sdl_platform.c` gives Android (which defines `__linux__` too) the stubs, not the X11 code; `internal/coretext` compiles to its non-Apple stub (no system fonts). V's `$if linux` is false on Android.
- **Shaders.** `pkg/render` maps sokol's `gles3` backend to the `glsl300es` dialect; `volery.pkg.shader.compile` emits GLSL ES 3.00 (SPIRV-Cross version 300, `es`, highp defaults as sokol-shdc) and refuses compute programs, storage buffers and storage images, which ES 3.0 lacks, and more than 16 fragment images. `glsl300es` is compiled at run time only (not in `all_dialects`). `RenderCapabilities` reports no compute or storage on `gles3`, even where the device runs ES 3.1+ and sokol reports `compute`; instances take the uniform-batch path. `Dialect.has_storage()` is false for `glsl410` and `glsl300es`: modules that choose the storage path by dialect must use it (as on GL 4.1: `PER_OBJECT_BUFFER_BATCH_SIZE`, `SKINS_USE_UNIFORM_BUFFERS`).
- **Program.** As on iOS: `v -os android -dump-c-flags`, V's helper objects (`android_print.c` with logcat tag `volery`, GC helpers, segfault handler, threads) compiled again for the target, `-lgc` as V's `gc.c`, `-lpthread` dropped (bionic), `tools/android/include/volery_android_prelude.h` declaring `android_print`. Everything is linked with the NDK's clang++ into `libmain.so` (`-shared`, libc++ static, `-Wl,--no-undefined`, 16 KiB pages).
- **Entry point.** SDL's `SDLActivity` loads `libSDL3.so` and `libmain.so` and calls `SDL_main` on its own thread: `tools/android/main.c` defines it and calls the program's `main`, renamed `volery_app_main`.
- **Assets.** The engine reads `assets/` and `shaders/` with file APIs, which cannot see inside the APK. The APK carries both (without `shaders/gen/`) as APK assets with `volery_assets.txt` (a sha256 of the files, then their paths). On start, `main.c` copies them with `SDL_LoadFile` (SDL reads APK assets for relative paths) into the app's internal storage (`SDL_GetAndroidInternalStoragePath()`), skipped when `.volery_stamp` there holds the same hash; then `VOLERY_ASSET_ROOT`, `HOME` and the working directory are that directory and `XDG_CACHE_HOME` the app's cache directory. `VariantTable.from_sources` maps the checkout's shader directories under `VOLERY_ASSET_ROOT` and keeps compiled variants in `$XDG_CACHE_HOME/volery/`.
- **APK.** SDL's Java classes (`vendor/SDL/android-project/.../org/libsdl/app`) and a generated `<package>.VoleryActivity extends SDLActivity` are compiled with `javac --release 17` against `android.jar` and dexed with `d8`; `aapt2 link` writes the manifest (GLES 3.0 `uses-feature`, `hasCode`, debuggable, any orientation, `VIBRATE`) and the assets (`-A`); `classes.dex` and `lib/arm64-v8a/{libmain.so,libSDL3.so}` (stripped) are added with `zip`; then `zipalign -P 16 4` and `apksigner sign` (v2 and v3).
- **Signing.** With the debug key `build/android/debug.keystore` (alias `androiddebugkey`, password `android`), made once with `keytool`, or `VOLERY_ANDROID_KEYSTORE` with `VOLERY_ANDROID_KEYSTORE_PASS`, `VOLERY_ANDROID_KEY_ALIAS` and `VOLERY_ANDROID_KEY_PASS`.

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

- [x] **T12a — Runner split and update modes**: §3.1 callbacks with the desktop loop on top; Bevy 0.20 `UpdateMode` flags, `reactive_low_power`, the `mobile` preset; `window/low_power`.
- [x] **T12b — Monitors**: `Monitor`, `PrimaryMonitor`, `VideoMode`, `OnMonitor` / `HasWindows`, hot-plug, `MonitorIndex` / `MonitorEntity`, `VideoModeSelection` (sum types); `window/monitor_info` moved to T12c.
- [x] **T12c — Multiple windows**: §3.2 in `pkg/render` and `internal/sokol_gfx` (Metal, D3D11, GL), per-window present and resize, run-time create and close; `window/multiple_windows`, `window/multi_window_text`, `window/monitor_info`.
- [x] **T12d — Window extras**: `scale_factor_override`, `transparent_window`, `window_drag_move`, `persisting_window_settings`.
- [x] **T12e — Gamepad core**: §3.3 in `pkg/input`; the 25 `gamepad.rs` tests.
- [x] **T12f — Gamepad backend**: SDL3 gamepads, rumble, virtual joysticks for scripts; `input/gamepad_input`, `gamepad_input_events`, `gamepad_rumble`; `rumble.rs` tests.
- [x] **T12g — Gestures**: pinch from SDL, rotation / double tap / pan recognisers; scripted test.
- [x] **T12h — Web spike** (go after compiler patches F, G and H): `hello_world` and a headless app under `-os wasm32_emscripten` (GC, single-threaded pool), then SDL3 + sokol GLES3 clearing a canvas. Go / no-go recorded before T12i.
- [x] **T12i — Web build**: `tools/deps.vsh --web`, `tools/platform.vsh web`, `glsl300es`, `-d volery_precompiled_shaders` (decision 6), D15 tier on WebGL2, assets, lifecycle; Phase 5–7 examples in headless Chrome.
- [x] **T12j — iOS**: `tools/deps.vsh --ios`, `tools/platform.vsh ios`, main callbacks, bundle, safe area, lifecycle; Phase 5–7 examples build for simulator and device.
- [x] **T12k — Android**: `tools/deps.vsh --android`, `tools/platform.vsh android`, APK without Gradle, AssetManager reads, lifecycle, back button; APKs build.
- [x] **T12l — Wayland**: Linux CI job on weston headless with `SDL_VIDEO_DRIVER=wayland` (workflow change pushed; first run needs the user's go-ahead).
- [x] **T12m — D15 revisit** (after Phase 11 is Done): gap table, then ports.
- **Moved — closure-free systems moved out of Phase 12 (user, 2026-12-05): Root started the thread "Closure-free ECS systems (web pool 256)", which tracks it in its own plan and the roadmap gap register and puts `platform.vsh web` back to 256 closures per type when done.** Done 2026-12-05 (CF1, [tasks/archive/05-12-26-closure-free-systems-todo.md](../../tasks/archive/05-12-26-closure-free-systems-todo.md)): the web is back to 256.
- [x] **T12n — Report**: module READMEs, `docs/modules.md`, examples README, gates ticked, roadmap status, plan and todo archived.

## 6. Acceptance

| Gate | Passes when |
|---|---|
| P1 — window and input parity | `gamepad.rs` 25, `rumble.rs` 2 and the Phase 12 `state.rs` tests pass as V tests |
| P2 — desktop examples | the desktop examples below run on macOS (Metal) under scripted input or a screenshot recipe; their GL and D3D11 paths compile |
| P3 — web | the Phase 5–7 example set below builds for the web and its screenshots match the Metal references within the GL tolerance in headless Chrome |
| P4 — iOS | the same set builds as simulator and device `.app` bundles; runs are the user's (decision 2) |
| P5 — Android | the same set builds as APKs; runs are the user's (decision 2) |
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

**Decisions (2026-12-05)**

1. **Web graphics API:** WebGL2 only (sokol GLES3, SPIRV-Cross to GLSL ES 3.0, D15 tier); WebGPU goes to the gap register (roadmap Phase 14) because it needs Tint for WGSL. Confirmed by the user.
2. **iOS and Android:** build only. The tools produce a simulator / device `.app` and an APK with run instructions; the user tests them. P4 and P5 become "builds"; runs are listed for the user.
3. **Gamepad backend:** SDL3.
4. **D15 revisit:** waits for Phase 11 to be Done; T12m runs last.
5. **Web assets:** emscripten's preloaded file system; the file asset reader works unchanged. Bevy's HTTP `fetch` reader stays with Phase 13's HTTP asset sources.
6. **Shaders off desktop:** both modes. Run-time compilation is the default everywhere. `-d volery_precompiled_shaders` makes the build compile the reachable variants (from `variants.manifest` plus keys recorded at run time) and embed them, so glslang and SPIRV-Cross can be left out; a variant missing from a precompiled-only build is an error naming the shader and defs, and falls back to run-time compilation when the compiler is linked.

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
