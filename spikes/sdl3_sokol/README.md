# SDL3 + sokol_gfx spike (T12–T14)

## T12: SDL3 binding choice

**Decision: our own thin binding, `volery.internal.sdl3` (`internal/sdl3/`). `vlang/sdl` is not used.**

SDL3 3.4.20 from Homebrew (`pkg-config --modversion sdl3`), Apple M4, V 0.5.2 `fe88363`, 2026-11-10.

### Why not vlang/sdl

`vlang/sdl` branch `3.4.0` at `d4f889880f3c81b2e9ac67502bc71fc906a165a8` (2026-11-03, the branch head) **does not compile on the pinned V**, even without `-W`. A program that only calls `sdl.version()` fails:

```
.cache/vmodules/sdl/audio.c.v:1557:64: error: cannot pass a forwarded function value with an `int`
parameter/return to the C callback of `C.SDL_PutAudioStreamDataNoCopy`: a C callback receives a
32-bit `int` but the V function expects 64-bit, and a function-pointer cast cannot adapt that;
pass a named function directly, or declare the callback with `i32`
```

- **5 errors** of this kind in `audio.c.v` (lines 1557, 1982, 2034, 2123, 2217). The pinned V's `int` is 64-bit; the binding declares C `int` parameters as `int`.
- **179 more errors under `-W`**: `usize` is deprecated.
- Fixing either means patching the library, which we do not do. The audio-stream callbacks are also on the T12 checklist.

A second finding: `~/.vmodules/sdl` on this machine is the SDL2 binding (`2.30.0`). V found it before a repo-local copy unless the local path came first. A pinned dependency must sit first on the module path, or under a name nothing else uses.

### What volery.internal.sdl3 covers

Thin `C.` declarations plus one-line wrappers, every C `int` declared as `i32`. Linked through `#pkgconfig sdl3`.

| T12 item | Binding | Test |
|---|---|---|
| Window properties | `create_window`, `get_window_properties`, `get_pointer_property` (Cocoa / HWND / Wayland / X11 handles), `get_window_size_in_pixels` | `window_test.v` `test_metal_window_properties_and_view` |
| Metal view | `metal_create_view`, `metal_get_layer`, `metal_destroy_view` | same test: the view's `CAMetalLayer` is non-nil |
| GL context | `gl_set_attribute`, `gl_create_context`, `gl_make_current`, `gl_get_proc_address`, `gl_swap_window`, `gl_set_swap_interval` | `test_gl_41_core_context` (GL 4.1 core, as macOS allows) |
| Events | `Event` (C union, partial), `poll_event`, `push_event`, event-type constants | `headless_test.v` `test_events_round_trip` |
| Gamepad | `get_gamepads`, `open_gamepad`, axis and button reads | `test_gamepad_enumeration` (no pad attached here: enumeration only) |
| Clipboard | `set_clipboard_text`, `get_clipboard_text`, `has_clipboard_text` | `test_clipboard_round_trip_restores_the_original` |
| Audio streams | `create_audio_stream`, `open_audio_device_stream`, put / get / flush / queued | `test_audio_stream_converts_s16_to_f32` (no device needed) |
| No name clash | Module `sdl3` (`volery.internal.sdl3`): no vlib module of that name, and distinct from `vlang/sdl`'s `sdl` | builds next to `~/.vmodules/sdl` on this machine |

`V_MACOS_V3_NO_FALLBACK=1 v -W test internal/sdl3` passes; window tests run on macOS only for now, hidden. **Verified: a window opens and closes on macOS** (Metal and GL).

### Notes

- **tcc cannot parse the macOS SDK headers SDL3 pulls in** (`TargetConditionals.h`), so V falls back to `cc` for every SDL3 build. This costs a few seconds per build; Phase 5 can pass `-cc clang` for SDL builds.
- **CI has no SDL3 yet.** `tools/check.vsh` skips test directories that use `volery.internal.sdl3` when `pkg-config` cannot find SDL3, and prints the skip. The Linux container and CI build SDL3 from source in T13b; Windows uses the release archive in T13c.
- **Linking SDL2 and SDL3 into one program is not supported** (both export `SDL_Init` and friends).

## T13a: Metal triangle through the window/render split

```sh
v run tools/shaders.vsh                                  # once
v run spikes/sdl3_sokol -- --frames 120                  # draws 120 frames, exits 0
v run spikes/sdl3_sokol -- --frames 80 --resize-test     # resizes at frames 20 and 40
```

| File | Talks to | Does |
|---|---|---|
| `main.v` | neither | `SurfaceHandles` (`MetalSurface`, `D3d11Surface`, `GlSurface`), options, frame loop |
| `window_side.v` | SDL3 only (`volery.internal.sdl3`) | Window, Metal view, events, drawable size |
| `render_side.v` | sokol only (`volery.internal.sokol_gfx`) | Device, swapchain, depth texture, triangle pipeline, frames |
| `internal/sokol_gfx/glue_metal.m` | Metal, QuartzCore | `MTLDevice` on the layer, `nextDrawable` per frame, depth texture resized with the window, one autorelease pool per frame |

**Result (2026-11-10, Apple M4):** `--frames 120` runs on `metal_macos` at 1280×960 drawable pixels (640×480 window, 2× display) and exits 0. `--resize-test` sees the pixel-size events and resizes the depth texture: 1600×1000 and 800×600, exit 0. sokol logs no validation errors. Pixel output is checked by readback in T14a.

- **Objective-C through V:** including `glue_metal.m` makes V compile the generated C as Objective-C, which sokol's Metal backend also needs; `#flag -fobjc-arc` as vlib's sokol does.
- **ARC forbids object pointers in C structs**, so the glue keeps the device, layer, drawable and depth texture in file statics: one surface per process. Phase 5 keys them by window.
- **Autorelease pools:** `objc_autoreleasePoolPush` / `Pop` (exported by libobjc, not in public headers) wrap each frame, because there is no `NSApplication` run loop draining them.

## T13b: GL on macOS and Linux

```sh
v -d volery_gl run spikes/sdl3_sokol -- --frames 120                          # GL 4.1 core, macOS
```

- **Backend choice:** `-d volery_gl` selects `SOKOL_GLCORE` anywhere, and GL is the default on Linux. The window side sets the GL attributes before creating the window (4.1 core on macOS, the newest it offers; 4.3 core elsewhere), creates the context and hands the render side `GlSurface{ swap }`, a closure over `SDL_GL_SwapWindow`. The render side renders to framebuffer 0 and calls `swap` after `commit`.
- **Shaders:** macOS GL includes `shaders/gen/triangle.glsl410.h`; everything else includes `triangle.h` (Metal, HLSL 5, GLSL 4.30).
- **Metal stubs:** the render side handles every surface kind in one `match`, so GL and dummy builds link `glue_metal_stub.c`, whose functions abort with a message if ever reached.

**macOS GL result (2026-11-10):** `--frames 120` runs on `glcore` at 1280×960 and exits 0; `--resize-test` sees 1600×1000 and 800×600, exit 0.

**Linux in CI (from 2026-11-12):** the "Graphics (Linux, GL)" job in `.github/workflows/ci.yml` builds SDL3 `release-3.4.20` from source (X11 only) and runs `v -W test internal/sdl3` and the spike (`--frames 120`, `--resize-test`, readback and the broken pattern) under `xvfb-run` with Mesa llvmpipe. It replaces the local Docker container below, which was removed.

**Linux container (2026-11-10 to 2026-11-12, removed):** `tools/docker/linux-gl/Dockerfile` (Ubuntu 24.04, arm64 on this Mac): SDL3 `release-3.4.20` built from source (X11 only), V built at `.v-version`, Mesa llvmpipe (`LIBGL_ALWAYS_SOFTWARE=1`) and Xvfb. `tools/linux.vsh` builds the image on first use (tagged by a hash of the Dockerfile and the V pin) and runs the command under `xvfb-run` with the repo mounted at `/src/volery`.

**Linux container result (2026-11-10):** Mesa 25.2.8 llvmpipe (LLVM 20.1.2), GL up to 4.5 core. `--frames 120` runs on `glcore` with a 4.3 core context at 640×480 and exits 0; `--resize-test` sees 800×500 and 400×300, exit 0. `v run tools/linux.vsh -- v run tools/check.vsh` passes every step, including the SDL3 headless tests.

- **`docker run --init` is required.** Without an init process as PID 1, `xvfb-run` never receives Xvfb's ready signal and hangs (it ran for 30 minutes before it was stopped).
- **The first image build** takes several minutes (SDL3 and V from source); later runs reuse it.

## T14a: readback on Metal and GL

```sh
v run spikes/sdl3_sokol -- --frames 3 --readback out.png                    # exits 0
v run spikes/sdl3_sokol -- --frames 3 --readback out.png --break-pattern    # must exit 1
```

Each frame draws a four-quadrant pattern (red, green / blue, white) into a 64×64 RGBA8 offscreen image, then blits it to the window, as Bevy's screenshot path does. After the last frame, `sg.read_image` (`internal/sokol_gfx/readback.c.v`) copies the image to the CPU, top row first. `main.v` writes the PNG with vlib's `stbi` and compares each quadrant's centre pixel exactly.

| Backend | How | Result (2026-11-11) |
|---|---|---|
| Metal | `sg_mtl_query_image_info` → `MTLTexture`; blit into a shared `MTLBuffer` on `sg_mtl_command_queue()`; wait (`readback_metal.m`) | ok; `--break-pattern` exits 1 |
| GL, macOS 4.1 | `sg_gl_query_image_info` → texture; temporary framebuffer; `glReadPixels`; rows flipped; `sg_reset_state_cache()` after (`readback_gl.c`) | ok; `--break-pattern` exits 1 |
| GL, Linux container 4.3 (llvmpipe) | same | ok; `--break-pattern` exits 1 |
| D3D11 | staging texture on `sg_d3d11_device_context()` (`readback_d3d11.c`) | ok in Windows CI; `--break-pattern` exits 1 |
| Vulkan | **no route for offscreen images:** upstream sokol exposes no Vulkan handles and accepts no injected Vulkan images. Screenshots can still read the swapchain image, which our Vulkan glue will own. Recorded for Phase 5 | — |

All three PNGs have identical pixels (the Linux and macOS GL files are byte-identical), with red at the top left.

- **Orientation:** the pattern is drawn in clip space (+y up on every backend). Metal stores the top row first; GL stores the bottom row first, so the GL glue flips rows. The blit shader gets `bottom_left` from `sg_features.origin_top_left` so the window shows the image the same way up everywhere. The window image is checked by eye only: the swapchain is not read back.
- **Ordering:** Metal readback runs after `sg_commit` on sokol's own command queue, so the copy follows the frame's work without extra synchronisation.

## T13c and T14b: D3D11 and Windows GL (Windows CI)

| File | Does |
|---|---|
| `internal/sokol_gfx/glue_d3d11.c` | Following sokol_app's D3D11 code: hardware device, **WARP when there is none** (CI); flip-model swapchain (`FLIP_DISCARD`, 2 buffers, BGRA8) on the window's HWND from SDL's properties; back-buffer render-target view; D24S8 depth texture; `ResizeBuffers` on resize; `Present(1, 0)` |
| `internal/sokol_gfx/readback_d3d11.c` | `sg_d3d11_query_image_info` → texture; staging copy on `sg_d3d11_device_context()`; map; copy rows honouring `RowPitch` |
| `glue_d3d11_stub.c`, `glue_metal_stub.c` | Every build links one backend's glue and aborting stubs for the others, so render code handles every surface kind in one `match` |

**Windows CI result (2026-11-11, run 42997698997):** D3D11 and Windows GL (Mesa llvmpipe) each run `--frames 120` and exit 0, pass the readback check, and fail with `--break-pattern`. Both PNGs are byte-identical to the macOS GL readback. The runner provided a D3D11 device of the hardware driver type, so the WARP fallback in the glue has not been exercised yet.

**Before the first run:** both Windows builds of the spike (D3D11 and `-d volery_gl`) cross-compile and link with mingw-w64 in the Linux container, against SDL3 3.4.20's mingw release archive. Cross-compiling found one real bug: sokol's Windows GL loader declares neither `glReadPixels` nor `GL_PACK_ALIGNMENT` (both GL 1.1), so `readback_gl.c` declares them on Windows. The `windows-graphics` job in `.github/workflows/ci.yml` builds V at the pin, fetches SDL3's mingw archive and Mesa 26.2.6 for Windows (both sha256-pinned), builds with mingw-w64 gcc, and runs `--frames 120`, the readback check and the `--break-pattern` failure check on D3D11 (WARP) and on GL (Mesa llvmpipe). The readback PNGs are uploaded as an artifact. It runs on `main` pushes and manual dispatch only.

- **Toolchain:** MSYS2's UCRT64 gcc (as V's own Windows CI uses for D3D11 headers) with SDL3's mingw archive. V is built with `makev.bat`, the script's name at the pinned commit. `internal/sdl3` also accepts the VC archive layout (`lib/x64`) for MSVC users.
- **Mesa for Windows:** only the mingw build of mesa-dist-win 26.2.6 ships `opengl32.dll` and `libgallium_wgl.dll`; the msvc build has no GL DLLs.
- **Console subsystem:** the GL build links as a GUI program by default, which would hide its output in CI; the job passes `-subsystem console`.
