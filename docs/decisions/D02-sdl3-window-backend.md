# D2: SDL3 for windows and input, with our own sokol_gfx glue

**Status:** accepted, Phase 0 (2026-11-11). Verified on Metal, GL (macOS, Linux, Windows) and D3D11 (Windows CI, gate G5b). Spike: `spikes/sdl3_sokol/`. Binding: `internal/sdl3/`. Roadmap: [D2](../../roadmap.md#decisions).

## Bevy's mechanism

`bevy_winit` wraps winit for windows, events, monitors, IME and the event loop; `bevy_gilrs` wraps gilrs for gamepads. `bevy_window` holds the backend-independent `Window` component. The renderer (`bevy_render`) creates a wgpu surface from the window's raw handles (`raw-window-handle`) and owns the swapchain.

## Why Bevy built it that way

winit and gilrs are the Rust ecosystem's window and gamepad crates; raw-window-handle is the shared contract that lets any renderer present to any window crate. The split between the window crate and the renderer is a real design reason, not a Rust constraint: the window side should not know about the GPU API, and the renderer should not know about the windowing library.

## V design

- **SDL3 replaces winit and gilrs.** sokol_app covers 22 of Bevy's 62 window and input features and has no gamepads, IME, monitors or multiple windows (`docs/bevy/08-math-media-platform.md` §15). SDL3 covers windows, input, gamepads, clipboard and audio output (D21).
- **The split stays.** The window side (future `volery.pkg.sdl`) owns SDL3 and hands the render side (future `volery.pkg.render`) plain native handles, `SurfaceHandles = MetalSurface | D3d11Surface | GlSurface`, the role raw-window-handle plays in Bevy. Only the window side calls SDL3; only the render side calls sokol.
- **We write the glue sokol_app would have provided.** Metal: the render side creates the `MTLDevice` on SDL's `CAMetalLayer`, takes a drawable per frame and owns the depth texture. D3D11: a device (WARP when there is no hardware device), a flip-model swapchain on the HWND, render-target and depth views. GL: SDL creates the context (4.1 core on macOS, 4.3 core elsewhere); the render side draws to framebuffer 0 and calls the window side's `swap`.
- **Binding: our own `volery.internal.sdl3`.** It is thin, and every C `int` is declared as `i32`. Only `volery.pkg.sdl` and `volery.audio` may import it.

## Spike evidence

| Claim | Evidence |
|---|---|
| `vlang/sdl` (branch `3.4.0`, `d4f8898`) does not compile on the pinned V: 5 errors from 64-bit `int` in C callbacks (`audio.c.v`), 179 more under `-W` (`usize`) | `spikes/sdl3_sokol/README.md` § T12 |
| Our binding covers window properties and native handles, Metal view, GL context, events, gamepads, clipboard and audio streams | `internal/sdl3/window_test.v`, `headless_test.v` |
| Metal triangle through the split: `--frames 120` exits 0; resizing works | README § T13a |
| GL 4.1 core on macOS and GL 4.3 core in the Linux container (Mesa llvmpipe) draw, resize and exit 0 | README § T13b (the Docker container used then was replaced by CI's Linux GL job, 2026-11-12) |
| Readback through native handles gives identical pixels on Metal, macOS GL and Linux GL; a wrong pattern fails | README § T14a |
| D3D11 and Windows GL builds cross-compile and link with mingw-w64 | README § T13c and T14b |
| D3D11 draws, resizes its swapchain and reads back the same pixels as Metal; Windows GL on Mesa llvmpipe too | `windows-graphics` CI job, run 42997698997 (2026-11-11). The runner provided a D3D11 device directly, so the WARP fallback has not run yet |

## Consequences

- **Glue per backend is ours to maintain:** Metal (Objective-C, ARC), D3D11 (C COM calls), GL (none beyond SDL's context). Vulkan glue comes later; sokol exposes no Vulkan handles, which limits readback to the swapchain image there (D3).
- **One surface per process for now.** ARC forbids object pointers in C structs, so the Metal glue keeps its objects in file statics; D3D11 follows suit. Multiple windows (Phase 5) key them by window.
- **Event loop:** SDL is polled once per frame by the window side; there is no SDL main callback. Pixel-size-change events drive swapchain resizes.
- **Toolchain notes:** tcc cannot parse the macOS SDK headers SDL3 pulls in, so SDL builds fall back to `cc`. On Windows, mingw-w64 gcc with SDL3's mingw archive is the verified path. Linking SDL2 and SDL3 into one program is not supported.
- **A sokol_app fallback** for tiny or web builds stays possible behind `volery.pkg.window`'s backend interface; nothing in Phase 0 needs it.
