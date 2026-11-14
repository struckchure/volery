# Native RTT and device-reopen probes

These are bounded source probes, **not yet compiled or run**. They are required
Phase 6/7 lifecycle/RTT QA, not a second renderer. Shader generation/build/native
runs must wait for the coordinator's compiler slot. Do not mark either backend
accepted until the corresponding commands and numeric assertions actually pass.

## Render to texture

`render_to_texture.v` runs 36 frames through the SDL runner and canonical
StandardMaterial pipeline. Its helpers live in `dev_tools/render_workflow/`.
One image camera sees only layer 1's red-top/blue-bottom geometry; one window
camera sees only layer 2's textured unlit quad. Both disable tone and dither.
The image asset is linear RGBA8; the expected PNG is sRGB-encoded exactly once.
Every capture uses 5x5 interior patches with a four-code tolerance.

Checkpoints:

1. Frame 8: image target 128x96, live prepared image aliases the target without
   owning it, and StandardMaterial retains `MaterialImageBinding.image_key`.
   Top RGB is linear `(0.25,0.02,0.04)`; bottom is `(0.02,0.04,0.5)`.
2. Frame 10 replaces CPU image data under the **same asset id** with 192x144
   data, without changing either camera or material handles. Top/bottom source
   material colors also change, preventing a stale capture from passing.
3. Frame 16 checks current prepared/attachment dimensions and replacement of
   the old target within the same device epoch, then captures the new colors.
4. The image camera is removed at frame 18. Frame 24 checks that the previous
   attachment remains valid and samples the same resized colors.
5. Image removal at frame 26 deliberately leaves the display material/quad
   alive. Frame 32 checks target-cache pruning, absence from prepared images,
   and preservation of the material's nonempty live image key. The fresh PNG
   must show black clear color where the quad used to draw, not stale pixels or
   the white fallback. Sokol validation is not disabled.

Fresh files are `build/render-workflow/rtt-{initial,resized,retained,removed}.png`.
All are deleted before starting; missing files fail the probe.

**GL RTT orientation remains an explicit Phase 5 investigation.** The probe
expects red at the top on both Metal and GL and deliberately contains no UV
backend workaround. If GL fails, preserve the actual files/assertion output and
fix the canonical orientation rule separately; do not invert this reference or
approve an upside-down capture.

## Same-App native owner-window reopen

`render_window_reopen.v` runs 28 frames. It retains one App, camera, mesh,
material and image asset across removal of the only native window. WindowPlugin
uses `dont_exit`; no headless/dummy initialization or scripted SDL surfaces are
used. At frame 14 it spawns a replacement primary window and explicitly retargets
the original camera.

A diagnostic cleanup hook is registered **before PbrPlugin**, so reverse-order
cleanup runs it after prepared-asset destruction and before core cleanup or
Sokol shutdown. It checks the current epoch's mesh buffers, uploaded texture and
owned custom sampler are invalid **while the device is still ready**. It also
checks the core fallback and shared default sampler remain valid at this edge.
This proves explicit resource destruction, not merely invalidity after shutdown.

Frame 12 checks the zero-window interval has no device or prepared asset stores.
Frames 8 and 22 check native surfaces, current-epoch resource validity and live
material keys, and save fresh `reopen-before.png` / `reopen-after.png`. Both
captures must contain the same CPU-referenced green patch and black border.
The final backend shutdown must also satisfy the destruction diagnostic.

Resource handles are never compared across device epochs: numeric ids can
recycle. `is_valid()` is a current-device query, not a cross-epoch identity API.

## Commands for the native runner

After generating current shader variants, using the repository's native
dependency/toolchain setup:

```sh
v -nocache -W -cc cc -o build/render_to_texture examples/3d/render_to_texture.v
VOLERY_INTERACTIVE=0 build/render_to_texture
v -nocache -W -cc cc -o build/render_window_reopen examples/3d/render_window_reopen.v
VOLERY_INTERACTIVE=0 build/render_window_reopen
```

Repeat both with the GL build, for example on macOS:

```sh
v -nocache -W -cc cc -d volery_gl -o build/render_to_texture_gl examples/3d/render_to_texture.v
SDL_VIDEO_DRIVER=cocoa VOLERY_INTERACTIVE=0 VOLERY_PROBE_NO_VSYNC=1 build/render_to_texture_gl
v -nocache -W -cc cc -d volery_gl -o build/render_window_reopen_gl examples/3d/render_window_reopen.v
SDL_VIDEO_DRIVER=cocoa VOLERY_INTERACTIVE=0 VOLERY_PROBE_NO_VSYNC=1 build/render_window_reopen_gl
```

`VOLERY_PROBE_NO_VSYNC=1` explicitly requests immediate presentation for **each**
probe window, including the reopened one. It is a diagnostic opt-in, not an
engine-policy change or acceptance of default-vsync GL.

Success markers: `RENDER_TO_TEXTURE_PASS` and `WINDOW_REOPEN_PASS`. Record actual
backend, compiler/shader frontier, commands and output before claiming native
acceptance.
