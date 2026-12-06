# Todo: verification owed on Linux and Windows

Written 2026-11-30. The user's direction: land work on a green macOS
`v run tools/check.vsh` (plus the Metal screenshot gate for rendering
changes); assume Linux works; Windows is tested later by someone else. Every
item below was skipped on purpose, not passed. Tick each with the machine,
command and result when someone runs it.

## Linux (GitHub CI `CI` workflow, or any x86-64 Ubuntu 24.04 machine)

- [ ] **CLI7 (Linux):** install `cmd/volery`, then run `volery deps --target linux`,
  `volery doctor --target linux`, `volery run hello_world --timeout 10`, and
  `volery run clear_color --timeout 30` on GL (X11, then Wayland with
  `SDL_VIDEO_DRIVER=wayland`). Confirm the game template also runs from a
  project created with `volery new`. Only command construction was checked on macOS.

Last CI evidence: run 46445722860 (branch `ci-fixes`, before the last fixes)
built V at `f4a0789`, compiled every shader variant and built and ran all 12
screenshot examples on GL; it failed only on screenshot size. Run 46467491765
(with the fixes below) was cancelled by the user at ~10 min.

- [ ] **Checks (Linux):** `v run tools/check.vsh` green, now that the job builds
  SDL3 from `vendor/SDL` and has a 240-minute limit. Watch the shader step time
  with the parallel `pkg/shader/build` (was 60 min sequential on CI).
- [ ] **Graphics (Linux, GL):** `xvfb-run … tools/screenshots.vsh --backend gl`
  green with `imgdiff` box-filtering the 2× Retina references to 1×. The 12
  captures from run 46445722860 pass locally at the GL tolerance (worst
  `custom_shader_instancing` 0.98 %, limit 2 %).
- [ ] **Phase 6–7 GL suite** (integration todo I6, "Metal/GL suite"): the
  acceptance slices were run on Metal only.
- [ ] **Phase 8 UI screenshots on GL (gate H3):** `ui/text`, `button`,
  `flex_layout`, `grid`, `borders`, `box_shadow`, `gradients`, `overflow`, `scroll`
  against their Metal references. `ui/generic_font_families` needs system fonts,
  so it is Metal only until fontconfig is bound.
- [ ] **Audio on Linux:** `v -W test pkg/audio internal/sdl3 internal/stb_vorbis`;
  the dummy-driver tests assume SDL3 was built with its dummy audio driver
  (on by default). Native playback needs a machine with a sound device.
- [ ] **Text libraries (Phase 8 T8a):** `v run tools/deps.vsh --text` and
  `v -W test internal/freetype internal/harfbuzz internal/sheenbidi internal/unibreak`
  (HarfBuzz links `-lstdc++`).
- [ ] **System fonts (Phase 8 T8l):** discovery is CoreText only, so Linux reports
  no installed fonts until fontconfig is bound (`internal/coretext` has stubs).
- [ ] **SPIR-V compiler libraries (S3):** `v run tools/deps.vsh --spirv` builds
  glslang, SPIRV-Tools and SPIRV-Cross (needs CMake, a C++ compiler and Python 3).
- [ ] **Shader parity (S4):** `v run tools/shader_parity.vsh` on Linux (opt-in
  since S6: it fetches sokol-shdc and builds the reference itself); the glue
  links with `-lstdc++`. Every render test and example now compiles its
  shaders at run time (S5), so the check and screenshot gates exercise the
  compiler on Linux too.
- [ ] **Phases 9–10 screenshots on GL:** `picking/mesh_picking`,
  `ui/standard_widgets`, `ui/feathers_gallery`, `animation/morph_targets`
  against their Metal references.
- [x] **Skinning and morph targets on GL 4.1 (Phase 10 T10n):** joints and morph
  deltas live in storage buffers, which GL 4.1 lacks; Bevy uses textures there.
  Done 2026-12-05 (Phase 11 T11i): data textures in views 17–19, sampler 3;
  `animation/morph_targets` and `animation/animated_mesh` animate on macOS GL 4.1
  and match Metal. GL 4.3 (Linux) and D3D11 keep the storage path.
- [ ] **Clipboard and cursors on Linux (Phase 9):** `v -W test pkg/clipboard`
  under X11 and Wayland (the tests use SDL's dummy video driver; a real
  session checks the system clipboard), and `window/custom_cursor_image`.
- [ ] **WAV on Linux:** `v -d volery_wav test pkg/audio/wav_test.v` and
  `v -W test internal/dr_wav`.
- [ ] **Phase 11 so far on Linux GL (T11d–T11j):** `shader/extended_material`,
  `2d/extended_material_2d`, `shader/shader_prepass` (Rg16Float motion vectors)
  and `3d/deferred_rendering` (Rgba32Uint and R8Uint attachments, `usampler2D`
  reads; the example compares deferred with forward itself) pass. Deferred
  lighting with SSAO, contact shadows, rect lights, PCSS and light textures
  (T11j follow-up): a deferred camera in each of those examples matches its
  forward capture.
- [ ] **Wayland CI lane** (prepared in a Delta side thread, not merged).
- [ ] **Contact shadows on GL 4.3 (Phase 11 T11k):** `3d/contact_shadows`
  self-check (contact shadows darken the contacts, scene lit) and its pending
  recipe against the Metal reference once reviewed; `v -W test
  pkg/pbr/contact_shadows_test.v` (compiles the `glsl430` variant).
- [ ] **SSAO and compute on GL 4.3 (Phase 11 T11l):** the first compute
  passes run on GL: `3d/ssao` self-check and its pending recipe;
  `pkg/pbr/ssao_test.v` compiles the `glsl430` programs but they have not run.
- [ ] **Volumetric fog on GL 4.3 (Phase 11 T11w):** `3d/fog_volumes`,
  `3d/volumetric_fog` (MSAA 4: multisampled depth binds on GL 4.3, unlike
  GL 4.1) and `3d/scrolling_fog` self-checks and recipes; the `glsl430`
  variants compile in `pkg/pbr/volumetric_fog_test.v` but have not run.
- [ ] **Atmosphere on GL 4.3 (Phase 11 T11x, T11y):** `3d/atmosphere` self-check, with the environment light,
  and recipe: the first workgroup-shared-memory compute shader
  (multiscattering LUT) and the main-pass split for the sky; the `glsl430`
  programs compile in `pkg/pbr/atmosphere_test.v` but have not run.
- [ ] **Phase 11 effect stack on GL 4.3 (T11aa):** `3d/post_processing` and
  `3d/color_grading` pass their own checks (Metal and macOS GL 4.1 do, 0 pixels
  differ between them).
- [ ] **Phase 11 motion blur on GL 4.3 (T11ac):** `3d/motion_blur` with its
  default MSAA.
- [ ] **Phase 11 depth of field on GL 4.3 (T11ab):** `3d/depth_of_field` with
  its default MSAA (GL 4.3 binds multisampled textures; macOS GL 4.1 passes
  only with `VOLERY_PROBE_MSAA=off`).
- [ ] **Phase 11 anti-aliasing on GL 4.3 (T11ae–T11ag):** `3d/anti_aliasing`
  self-check (Metal and macOS GL 4.1 pass, every capture within 162 pixels)
  and its pending recipe once reviewed.
- [ ] **Auto exposure on GL 4.3 (Phase 11 T11ad):** the first fragment
  storage-buffer read (tonemapping's AUTO_EXPOSURE) and the histogram
  compute passes run on GL: `3d/auto_exposure` self-check; the `glsl430`
  programs compile in `pkg/post_process/auto_exposure_test.v`.
- [ ] **Phase 11 lights on GL 4.3 (T11n–T11p):** `3d/rect_light`, `3d/pcss` and
  `3d/light_textures` (once their references are reviewed) against the Metal
  references; `pkg/pbr/rect_light_test.v`, `pcss_test.v`, `light_texture_test.v`
  (the `AREA_LIGHT_LUTS`, `PCSS_SAMPLERS_AVAILABLE` and `LIGHT_TEXTURES`
  variants compile for every dialect on macOS already).
- [ ] **Transmission on GL 4.3 (Phase 11 T11q):** `3d/transmission` self-check
  and its pending recipe (the main pass split and resumed around the copy,
  MSAA 4); `pkg/pbr/transmission_test.v` compiles the `glsl430` variants but
  they have not run.
- [ ] **Clustered decals on GL 4.3 (Phase 11 T11v):** `3d/clustered_decals`,
  `3d/clustered_decal_maps` self-checks and recipes (decal array at view 12, records in the light
  texture's last row); the `glsl430` variant compiles in
  `clustered_decal_test.v` but has not run.
- [ ] **Forward decals on GL 4.3 (Phase 11 T11v):** `3d/decal` self-check
  and its pending recipe (prepass depth in view 3, always-passing depth
  test); the `glsl430` variant compiles in `forward_decal_test.v` but has not
  run.
- [ ] **Generated environment maps on GL 4.3 (Phase 11 T11u):**
  `3d/reflection_probes` generated-probe capture (the two `glsl430` filter
  programs compile in `generate_test.v` but have not run).
- [ ] **Irradiance volumes on GL 4.3 (Phase 11 T11t):** `3d/irradiance_volumes`,
  `3d/light_probe_blending`, `3d/mixed_lighting` self-checks and recipes (the
  3D atlas at view 11; `glsl430` variant compiles in `irradiance_volume_test.v`).
- [ ] **Reflection probes on GL 4.3 (Phase 11 T11s):** `3d/reflection_probes`,
  `3d/pccm`, `3d/rotate_environment_map` self-checks and recipes (the probe
  array copy draws into array layers and mips).
- [ ] **Material examples on GL 4.3 (Phase 11 T11r):** `3d/parallax_mapping`,
  `3d/clearcoat`, `3d/specular_tint`, `3d/anisotropy` self-checks and their
  pending recipes.
- [ ] **Order-independent transparency on GL 4.3 (Phase 11 T11z):**
  `3d/order_independent_transparency` self-check (depth-ordered colours at
  the check points) and its pending recipe: fragment `atomicAdd` /
  `atomicExchange` on the std430 word buffer at binding 7, early fragment
  tests, and sokol's barrier before the resolve pass; the `glsl430` material
  and resolve variants compile in `oit_test.v` but have not run.
- [ ] **Render debug overlay on GL 4.3 (Phase 11 T11aj):**
  `3d/deferred_rendering` self-check (G-buffer normals through the overlay;
  Metal and macOS GL 4.1 pass, 0 pixels differ); every overlay mode's
  `glsl430` program compiles in `render_debug_test.v`.
- [ ] **Cascade and cluster debug views on GL 4.3 (Phase 11 T11aj):** the
  forward program with `DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES` and the
  `CLUSTERED_FORWARD_DEBUG_*` defs compiles in `pbr/debug_views_test.v`; no
  example (Bevy has none), so a run needs a material extension that sets them.

- [ ] **testbed/3d scenes on GL 4.3 (Phase 11 T11ak):** `testbed/3d`
  bounded run (every scene's self-check) and the per-scene comparison of
  `examples/ci/pending/3d.ron` once its references are reviewed
  (`tools/screenshots.vsh` compares each `screenshot-<Scene>.png` with
  `reference/3d/<Scene>.png`).

- [ ] **Phase 12 T12l (Linux Wayland):** first run of the `linux-wayland` CI job (manual dispatch, needs the user's go-ahead); fix weston or package names if the runner image differs.
- [ ] **Phase 12 T12f (Linux):** `v -W test pkg/sdl/gamepad_test.v` (virtual gamepads); a real gamepad with `input/gamepad_input` and `gamepad_rumble` (`VOLERY_INTERACTIVE=1`).
- [ ] **Phase 12 T12d (Linux):** `window/window_drag_move` interactively under X11 (move and resize through `_NET_WM_MOVERESIZE`) and Wayland (logs unsupported); `window/transparent_window` on a compositing desktop.
- [ ] **Phase 12 T12c (Linux GL):** `window/multiple_windows`, `window/multi_window_text` and `window/monitor_info` bounded runs (shared GL context, make-current per window, vsync on the last present only); `3d/render_window_reopen`.
- [ ] **Phase 12 T12b (Linux, X11 and Wayland):** `v -W test pkg/sdl/monitors_test.v`; monitor sizes, scale factors and `OnMonitor` with two displays; `WindowMode` fullscreen on a chosen monitor (exclusive and borderless).
- [ ] **Phase 12 T12a (Linux):** `v -W test pkg/sdl` (the runner split and update modes; `update_mode_test.v` waits on a real SDL event queue) and `window/low_power` scripted and interactive (reactive modes stop updating when idle under X11 and Wayland).
- [ ] **Phase 14 T14c (Linux, `linux_bare`):** the CI `checks` job's "Freestanding build" step: `VOLERY_FREESTANDING_TEST=1 v -W test pkg/app/freestanding_test.v` and `v -freestanding run examples/no_std/library.v` (raw syscalls, no libc; exercises compiler patch I's Linux closure pages, never run).
- [ ] **Phase 14 T14b (Linux GL 4.3):** GPU timestamps (`internal/sokol_gfx/timer_gl.c`): add `render.RenderDiagnosticsPlugin{}` and `diagnostic.LogDiagnosticsPlugin{}` after `RenderPlugin` in a copy of `examples/3d/3d_scene.v`, run it past 100 frames and check that `render/frame/elapsed_gpu` and per-stage `render/<stage>/elapsed_gpu` (main_pass, bloom, ...) are logged with non-zero values below the frame time. On macOS GL the driver reports no timestamp bits, so this path is untested there. Also once with `-d volery_trace_tracy` and Tracy attached: a `gpu` timeline with the same zones.

## Windows (someone with a Windows machine, or the CI Windows job)

- [ ] **CLI Windows watchdog:** run a desktop fixture that starts a child
  process, both with `--timeout` and with Ctrl-C. Check that the Job Object
  also stops the descendant and that captured command output still works.
  Windows-host Android builds are rejected until the SDK and NDK launcher
  path is supported; use macOS or Linux in the meantime.

- [ ] **CLI7 (Windows):** install `cmd/volery` with `-cc gcc`, then run
  `volery deps --target windows`, `volery doctor --target windows`,
  `volery run hello_world --timeout 10`, and
  `volery run clear_color --timeout 30` on D3D11 and with `--gl`.
  Check that `SDL3.dll` is staged beside the `.exe` and that the starter
  game runs from a `volery new` project. Only command construction was checked on macOS.

- [ ] **SSR on GL 4.3 (Phase 11 T11m):** `3d/ssr` self-check (the floor
  reflects the cube) and its pending recipe; `pkg/pbr/ssr_test.v` compiles
  the `glsl430` program but it has not run.
- [ ] **V bootstrap:** `vvm install` (`makev.bat --local` with vlang/vc pinned
  at `99533a7` by the `vc windows` line in `.v-version`; the latest vc needs
  `thirdparty/stdatomic/win/atomic.h`, absent at the pin).
- [ ] **`v run tools/check.vsh`** green.
- [ ] **D3D11 and GL screenshot gates** (`tools/screenshots.vsh --backend d3d11`
  and `--backend gl`), with scaled references where the display is 1×. Phase 8
  adds the nine UI references (gate H3); `ui/generic_font_families` is Metal only
  until DirectWrite is bound.
- [ ] **Text libraries (Phase 8 T8a):** `v run tools/deps.vsh --text` with
  mingw gcc/g++ and the four binding tests.
- [ ] **System fonts (Phase 8 T8l):** discovery is CoreText only, so Windows
  reports no installed fonts until DirectWrite is bound.
- [ ] **SPIR-V compiler libraries (S3):** `v run tools/deps.vsh --spirv` with
  the same compiler V uses (mingw gcc): MSVC-built static libraries won't link.
- [ ] **Shader parity (S4):** `v run tools/shader_parity.vsh` on Windows
  (opt-in; renders compile shaders at run time since S5).
- [ ] **Phases 9–10 on Windows:** the D3D11 references for `picking/mesh_picking`,
  `ui/standard_widgets`, `ui/feathers_gallery` and `animation/morph_targets`
  (skinning and morphs need storage buffers, which D3D11 has);
  `v -W test pkg/clipboard`; `internal/dr_wav` and `pkg/audio/wav_test.v`
  with `-d volery_wav`; IME preedit in `EditableText` with a Windows IME.
- [ ] **Phase 11 so far on D3D11 (T11d–T11j):** the same four examples as the
  Linux item; `3d/deferred_rendering` is the one that exercises integer
  render targets and `SV_Depth` on HLSL. Plus the deferred lighting inputs
  of the T11j follow-up (SSAO, contact shadows, rect lights, PCSS, light
  textures), as on Linux.
- [ ] **Phase 11 effect stack on D3D11 (T11aa):** `3d/post_processing` and
  `3d/color_grading` pass their own checks.
- [ ] **Phase 11 motion blur on D3D11 (T11ac):** `3d/motion_blur` (MSAA 4
  and `VOLERY_PROBE_MSAA=off`).
- [ ] **Phase 11 depth of field on D3D11 (T11ab):** `3d/depth_of_field`
  (MSAA 4 and `VOLERY_PROBE_MSAA=off`).
- [ ] **Phase 11 anti-aliasing on D3D11 (T11ae–T11ag):** `3d/anti_aliasing`
  self-check; the `hlsl5` SMAA, TAA and CAS programs compile in
  `pkg/anti_alias` tests but have not run (TAA: two render targets, the
  jittered prepass).
- [ ] **Auto exposure on D3D11 (Phase 11 T11ad):** `3d/auto_exposure`
  self-check; the `hlsl5` programs compile but have not run.
- [ ] **Clustered decals on D3D11 (Phase 11 T11v):** `3d/clustered_decals`,
  `3d/clustered_decal_maps` self-checks and recipes; the `hlsl5` variant (Texture2DArray at t12)
  compiles in `clustered_decal_test.v` but has not run.
- [ ] **Forward decals on D3D11 (Phase 11 T11v):** `3d/decal` self-check and
  recipe; the `hlsl5` variant compiles in `forward_decal_test.v` but has not
  run.
- [ ] **Order-independent transparency on D3D11 (Phase 11 T11z):**
  `3d/order_independent_transparency` self-check and recipe: the fragment
  stage's `RWByteAddressBuffer` UAV at `u1` (after the one colour target)
  with `InterlockedAdd` / `InterlockedExchange` and `[earlydepthstencil]`;
  the `hlsl5` variants compile in `oit_test.v` but have not run.
- [ ] **Render debug overlay on D3D11 (Phase 11 T11aj):**
  `3d/deferred_rendering` self-check (the G-buffer read as a `uint4`
  texture); every overlay mode's `hlsl5` program compiles in
  `render_debug_test.v` but has not run.
- [ ] **Cascade and cluster debug views on D3D11 (Phase 11 T11aj):** the
  `hlsl5` forward variants compile in `pbr/debug_views_test.v` but have not
  run (no example; Bevy has none).
- [ ] **Generated environment maps on D3D11 (Phase 11 T11u):**
  `3d/reflection_probes` generated-probe capture (`hlsl5` filters compile).
- [ ] **Irradiance volumes on D3D11 (Phase 11 T11t):** the same three
  examples; the `hlsl5` variant (Texture3D at t11) compiles but has not run.
- [ ] **Reflection probes on D3D11 (Phase 11 T11s):** `3d/reflection_probes`,
  `3d/pccm`, `3d/rotate_environment_map` self-checks and recipes.
- [ ] **Material examples on D3D11 (Phase 11 T11r):** `3d/parallax_mapping`,
  `3d/clearcoat`, `3d/specular_tint`, `3d/anisotropy` self-checks and recipes.
- [ ] **Transmission on D3D11 (Phase 11 T11q):** `3d/transmission` self-check
  and recipe (HLSL 5: view transmission texture in t10, the mesh transform in
  three flat interpolants); the `hlsl5` variants compile but have not run.
- [ ] **Phase 11 lights on D3D11 (T11n–T11p):** `3d/rect_light`, `3d/pcss` and
  `3d/light_textures` against the Metal references (HLSL 5: LTC tables in view 8 as a
  `Texture2DArray`; PCSS reads the depth array through a point sampler).
- [ ] **Audio on Windows:** focused tests and one audible run of
  `VOLERY_AUDIO_DEVICE=1` on `examples/audio/audio.v`.
- [ ] **Contact shadows on D3D11 (Phase 11 T11k):** `3d/contact_shadows`
  self-check and recipe; the HLSL variant compiles in
  `pkg/pbr/contact_shadows_test.v`, but the raymarch has not run on D3D11.
- [ ] **SSAO and compute on D3D11 (Phase 11 T11l):** `3d/ssao` self-check
  and recipe; the `cs_5_0` programs compile but have not run.
- [ ] **Volumetric fog on D3D11 (Phase 11 T11w):** `3d/fog_volumes`,
  `3d/volumetric_fog`, `3d/scrolling_fog` self-checks and recipes (HLSL 5:
  the density `Texture3D` in t20, multisampled depth in t3); the `hlsl5`
  variants compile but have not run.
- [ ] **Atmosphere on D3D11 (Phase 11 T11x, T11y):** `3d/atmosphere` self-check, with the environment light,
  and recipe (HLSL 5: groupshared reduction in the multiscattering LUT, the
  transmittance LUT in t13 of the forward shader); compiles, not run.
- [ ] **GPU mesh preprocessing on GL 4.3 and D3D11 (Phase 11 T11ai):**
  `shader/automatic_instancing` self-check with and without
  `--cpu-instancing`, the two captures compared (Metal: identical); the
  `glsl430` and `hlsl5` compute programs compile in
  `pkg/pbr/mesh_preprocess_test.v` but have not run.
- [ ] **Visibility ranges on GL 4.3 and D3D11 (Phase 11 T11ah):**
  `3d/visibility_range` self-check and recipe (the range as halves in the
  mesh storage buffer, decoded by `half_to_float`); the `glsl430` and
  `hlsl5` dithered variants compile in `pkg/pbr/visibility_range_test.v`
  but have not run.
- [ ] **SSR on D3D11 (Phase 11 T11m):** `3d/ssr` self-check and recipe; the
  HLSL program compiles in `pkg/pbr/ssr_test.v` but has not run.

- [ ] **testbed/3d scenes on D3D11 (Phase 11 T11ak):** `testbed/3d`
  bounded run and per-scene comparison, as on GL 4.3.

- [ ] **FPS overlay on GL 4.3 and D3D11 (Phase 13 T13d):** `dev_tools/fps_overlay`
  with `examples/ci/pending/fps_overlay.ron` once its Metal reference is reviewed;
  the graph program compiles for `glsl410`, `glsl430` and `hlsl5` in
  `pkg/dev_tools/frame_time_graph` tests but has not run there.
- [ ] **Remote protocol on Linux and Windows (Phase 13 T13g–T13j):**
  `v -W test pkg/remote` (real sockets on a per-process port), then
  `examples/remote/server.v` with `examples/remote/client.v` against it.
- [ ] **Asset processor on Linux and Windows (Phase 13 T13m):**
  `v -W test pkg/asset/processor_test.v` (path separators in processed paths
  and the transaction log) and a bounded run of
  `examples/asset/processing/asset_processing.v`, twice.
- [ ] **Web asset sources on Linux and Windows (Phase 13 T13n):**
  `v -W test pkg/asset/web` (local server) and
  `v -d volery_https run examples/asset/web_asset.v` (HTTPS through V's
  `net.http` TLS on each platform).
- [ ] **Compressed images on GL and D3D11 (Phase 13 T13o):**
  `v -W test pkg/render/image_format_test.v` on a real device, and a BC7 or
  BC1 image with mips drawn (D3D11 samples BC; GL needs S3TC/BPTC; ETC2 and
  ASTC are expected to be missing on desktop GL and D3D11).
- [ ] **KTX2, DDS and zstd on Linux and Windows (Phase 13 T13p):**
  `v run tools/deps.vsh --zstd`, then `v -W test internal/zstd` and
  `v -W test pkg/image/container_test.v`; `shader/array_texture` on GL 4.1/4.3
  and D3D11 (custom lit material: the view lighting inputs are bound for it).
- [ ] **Basis and EXR on Linux and Windows (Phase 13 T13q):**
  `v run tools/deps.vsh --basis --exr`, then
  `v -d volery_basis_universal -W test internal/basisu`,
  `v -d volery_exr -W test internal/tinyexr` and the same flags on
  `pkg/image/basis_test.v`, `pkg/image/exr_test.v`, `pkg/image/container_test.v`.
- [ ] **Compressed image saver on Linux and Windows (Phase 13 T13r):**
  `v run tools/deps.vsh --texcomp`, then
  `v -d volery_compressed_image_saver -W test internal/texcomp` and
  `pkg/image/compressed_image_saver_test.v`; a processed run of
  `examples/asset/compressed_image_saver.v` (BC textures on D3D11 and GL with
  S3TC/BPTC).
- [ ] **Shader hot reload on GL and D3D11 (Phase 13 T13s):** `v -W test
  pkg/shader/reload_test.v`, then `shader/array_texture` built with
  `-d volery_hot_reload` and its `.glsl` edited while it runs (GL 4.1/4.3,
  D3D11).
- [ ] **Hot patching on Linux and Windows (Phase 13 T13v):**
  `v -live -d volery_hot_reload run examples/ecs/hotpatching_systems.v`,
  edit `UpdateText.run`, and see the new text (V's live reload loads a
  `.so` / `.dll`).
- [ ] **System information on Linux and Windows (Phase 13 T13c):**
  `v -W test pkg/diagnostic` (`/proc/stat`, `/proc/cpuinfo`, `/etc/os-release`;
  `GetSystemTimes`, `GetProcessTimes`, the registry, `-ladvapi32`) and a run of
  `examples/diagnostics/custom_diagnostic.v` showing a filled `SystemInfo`.
- [ ] **Tracy on Linux and Windows (Phase 13 T13b):** `v run tools/deps.vsh --tracy`,
  then `v -cc cc -d volery_trace_tracy test pkg/log/trace_test.v` and a bounded run
  of `examples/app/headless.v` built with the flag (`-lstdc++ -lpthread -ldl`;
  Windows `-lws2_32 -ldbghelp -ladvapi32 -luser32`).

- [ ] **Phase 12 T12f (Windows):** `v -W test pkg/sdl/gamepad_test.v`; an XInput gamepad with `input/gamepad_input` and `gamepad_rumble`.
- [ ] **Phase 12 T12d (Windows):** `window/window_drag_move` interactively (move and all eight resize edges through `WM_NCLBUTTONDOWN`); `window/transparent_window` stays opaque on D3D11 (expected).
- [ ] **Phase 12 T12c (Windows D3D11):** the rewritten per-surface glue (`glue_d3d11.c`: device once, swapchain and views per HWND, `Present` with or without vsync) has never been compiled; build and run `window/multiple_windows`, `window/multi_window_text`, `3d/render_window_reopen` and the screenshot gate; also `spikes/sdl3_sokol`.
- [ ] **Phase 12 T12b (Windows):** `v -W test pkg/sdl/monitors_test.v`; two displays with different scale factors; exclusive and borderless fullscreen on a chosen monitor.
- [ ] **Phase 12 T12a (Windows):** `v -W test pkg/sdl` and `window/low_power` scripted and interactive on D3D11.
- [ ] **Phase 14 T14b (Windows D3D11):** GPU timestamps (`internal/sokol_gfx/timer_d3d11.c`, never compiled): the same check as the Linux T14b item; the disjoint query must give a non-zero frequency.

## Still owed on macOS (needs a person, not another OS)

- [ ] **CLI5/CLI6 (interactive mobile):** with a simulator and emulator already
  booted, run `volery run touch_input --target ios --timeout 45` and
  `volery run touch_input --target android --timeout 45`. Check touch and the
  app's lifecycle. Also try the CLI's physical-device install/launch path
  with `--device --udid <id>` on iOS and `--serial <id>` on Android.
- [x] Phase 12 T12k (Android emulator, 2026-12-05): `touch_input`, `clear_color`, `3d_scene` and `touch_draw` run on the user's Android 16 emulator; `3d_scene` draws the lit cube with its shadow; injected taps and swipes reach `Touches` with matching press and release in logical pixels, and `touch_draw` rings follow the finger. The user confirmed `touch_draw` works.
- [ ] Phase 12 T12k (user, Android device): the same four APKs on a physical phone: GLES driver limits, rotation, background and resume.
- [x] Phase 12 T12j (iOS simulator, 2026-12-05): `touch_input`, `clear_color`, `3d_scene` and `touch_draw` run on the user's iPhone 17 Pro Max simulator (iOS 26); `3d_scene` draws the lit cube; the user tested `touch_draw` and confirmed touch input works.
- [ ] Phase 12 T12j (user, iOS device): the signed device `.app`s in `~/Downloads/volery-builds/ios-device` on a physical iPhone (`xcrun devicectl device install app --device <id> <app>`).
- [ ] Phase 12 T12g: trackpad pinch, rotate and double tap reach `PinchGesture`, `RotationGesture` and `DoubleTapGesture` (a small logging app with `VOLERY_INTERACTIVE=1`).
- [ ] Phase 12 T12f: a real gamepad (Bluetooth or USB) with `input/gamepad_input`, `gamepad_input_events` and `gamepad_rumble` under `VOLERY_INTERACTIVE=1`; rumble felt on both motors.
- [ ] Phase 12 T12d: `window/window_drag_move` with `VOLERY_INTERACTIVE=1`: left-drag moves the undecorated window (`performWindowDragWithEvent:`); `window/transparent_window` shows the desktop through the window.
- [ ] Camera controllers driven by real mouse and keyboard
  (`free_camera_controller`, `pan_orbit_camera_cad` with `VOLERY_INTERACTIVE=1`).
- [ ] Wuffs vs vlib decoder benchmarks (c-libraries todo W5).
- [ ] **Phase 11 Metal references (gates K2, K3):** review the 38 recipes in
  `examples/ci/pending/` (the 36 acceptance examples, `testbed/3d` per scene,
  `extended_material_2d`), move them to `examples/ci/` and write the references
  with `tools/screenshots.vsh --update`. Phase 11 closed without them (user,
  2026-12-05).
- [ ] Tracy GUI attached to a `-d volery_trace_tracy` build (Phase 13 T13b):
  zones for frames, schedules and systems, frame marks.
