# D3: vendored upstream sokol_gfx, unpatched, with thin V bindings

**Status:** accepted, Phase 0 (2026-11-11). Vendored files: the `vendor/sokol` git submodule at the pin ([vendor/README.md](../../vendor/README.md); until 2026-11-15 a copy in `thirdparty/sokol`). Binding: `internal/sokol_gfx/`. Roadmap: [D3 notes](../../roadmap.md#d3-vendored-upstream-sokol).

## Bevy's mechanism

Bevy renders through wgpu, a Rust crate that implements the WebGPU API over Vulkan, Metal, D3D12 and GL. Shaders are WGSL (naga translates them per backend). Screenshots render to a texture, copy it to a mapped buffer and read it on the CPU (`bevy_render::view::window::screenshot`).

## Why Bevy built it that way

wgpu is the Rust ecosystem's portable GPU layer, with runtime backend selection and validation built in. For Volery, sokol_gfx plays that role: a small C library with compile-time backend selection that V can include directly.

## V design

- **Upstream sokol, pinned, unmodified.** `floooh/sokol` `f3a4229` (2026-11-08): `sokol_gfx.h`, `sokol_log.h`, `LICENSE` and a `PIN` file with sha256 sums. V's bundled copy is from 2024-08 and lacks compute, storage buffers and images, resource views, `sg_draw_ex`, copies and Vulkan. Nothing is patched or sent upstream (D14 lists the workarounds).
- **sokol-shdc pinned with it:** `floooh/sokol-tools-bin` `f32f75b`, the last build before the sokol pin, fetched for five platforms by `tools/deps.vsh` with sha256 checks (also checked against the git blobs). `tools/shaders.vsh` compiles `shaders/*.glsl` into C headers, skipping unchanged sources. sokol-shdc emits one GL dialect per run, so each shader gets two headers: Metal + HLSL 5 + GLSL 4.30, and GLSL 4.10 for GL on macOS.
- **Thin hand-written bindings:** partial `C.` struct declarations (the header supplies the layout), enum mirrors checked against the C constants, wrappers named without `sg_`. Only `volery.pkg.render` may import them.
- **The backend is a compile-time choice:** dummy for tests, Metal on macOS, D3D11 on Windows, GL on Linux, GL anywhere with `-d volery_gl`. Each build links one backend's glue and aborting stubs for the others.
- **Readback through native handles, in our glue** (spec §3.9), since upstream has no CPU readback API: Metal blits into a shared buffer on sokol's command queue; GL reads a temporary framebuffer with `glReadPixels` and flips rows; D3D11 copies to a staging texture. Output is RGBA8, top row first.

## Spike evidence

| Claim | Evidence |
|---|---|
| Vendored files match the pin; sokol-shdc binaries match their sha256 and git blobs | `vendor/README.md`, `tools/deps.vsh` |
| Every binding compiles against the header; all 259 enum values equal their C constants; one of each resource kind and an offscreen pass work on the dummy backend | `internal/sokol_gfx/bindings_test.v`, `enums_test.v`, `setup_test.v` |
| Linking with vlib's `sokol` or `gg` fails in every include order | `internal/sokol_gfx/clash_test.v`; table in `internal/sokol_gfx/README.md` |
| Shader build skips unchanged sources | `tools/shaders.vsh`, `spikes/sdl3_sokol/README.md` § T11 |
| Triangle and readback on Metal, macOS GL and Linux GL; identical pixels on all three; a wrong pattern fails | `spikes/sdl3_sokol/README.md` § T13a, T13b, T14a |
| Indirect draws are absent upstream (no `indirect` anywhere in `sokol_gfx.h` at the pin), confirming the D14 workarounds | `grep -ci indirect vendor/sokol/sokol_gfx.h` → 0 |
| D3D11 readback matches Metal and GL pixel for pixel | `windows-graphics` CI job, run 42997698997 |

## Consequences

- **Vulkan has no route for offscreen readback:** upstream exposes no Vulkan handles and accepts no injected Vulkan images. Screenshots on Vulkan can read only the swapchain image, which our Vulkan glue will own. Recorded for Phase 5.
- **sokol's Windows GL loader lacks some GL 1.1 names** (`glReadPixels`, `GL_PACK_ALIGNMENT`); our GL glue declares them on Windows. Found by cross-compiling.
- **GL state:** glue that changes GL bindings behind sokol's back calls `sg_reset_state_cache()`.
- **Re-pinning** sokol means re-pinning sokol-shdc, re-running the binding and enum tests, and fixing what they report; `enums.c.v` was generated once from the header and is maintained by hand after that.
