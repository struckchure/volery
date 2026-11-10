# SDL3 + sokol_gfx spike (T12–T14)

## T12: SDL3 binding choice

**Decision: our own thin binding, `volery.sys.sdl3` (`sys/sdl3/`). `vlang/sdl` is not used.**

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

### What volery.sys.sdl3 covers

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
| No name clash | Module `sdl3` (`volery.sys.sdl3`): no vlib module of that name, and distinct from `vlang/sdl`'s `sdl` | builds next to `~/.vmodules/sdl` on this machine |

`V_MACOS_V3_NO_FALLBACK=1 v -W test sys/sdl3` passes; window tests run on macOS only for now, hidden. **Verified: a window opens and closes on macOS** (Metal and GL).

### Notes

- **tcc cannot parse the macOS SDK headers SDL3 pulls in** (`TargetConditionals.h`), so V falls back to `cc` for every SDL3 build. This costs a few seconds per build; Phase 5 can pass `-cc clang` for SDL builds.
- **CI has no SDL3 yet.** `tools/check.vsh` skips test directories that use `volery.sys.sdl3` when `pkg-config` cannot find SDL3, and prints the skip. The Linux container and CI build SDL3 from source in T13b; Windows uses the release archive in T13c.
- **Linking SDL2 and SDL3 into one program is not supported** (both export `SDL_Init` and friends).
