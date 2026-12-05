# Feature flags

Bevy turns parts of the engine on and off with Cargo features. Volery does the same with V compile-time flags (`-d name`), read with `$if name ? {}`. This file maps every entry of Bevy 0.20.1's `[features]` table (177 entries: 4 profiles, 15 collections, 158 features) to its Volery equivalent. Phase specs implement the flags as their modules land; Phases 0–2 read only the modes below.

## Rules

- **Default-on in Bevy → opt-out flag** `-d volery_no_<name>` (`bevy_pbr` → `-d volery_no_pbr`).
- **Opt-in in Bevy → opt-in flag** `-d volery_<name>` (`mp3` → `-d volery_mp3`).
- Crate features drop the `bevy_` prefix, and dashes become underscores.
- **Group flags** (`volery_no_2d`, `volery_no_3d`, `volery_no_ui`, `volery_no_audio`, `volery_no_scene`, `volery_no_picking`) switch off everything Bevy's matching profile or collection adds.
- **Modes** keep descriptive names where a negative name would read badly:

| Mode | Meaning | Bevy equivalent |
|---|---|---|
| `-d volery_headless` | No window, input or platform layer: the `sdl` backend, clipboard and default font are left out | building without `default_platform` / `bevy_winit` |
| `-d volery_single_threaded` | No worker threads; jobs run inline in spawn order (D12) | building without `multi_threaded` |
| `-d volery_scalar_math` | No inline assembly in `volery.pkg.math`: pure V everywhere (D20, Principle 7). Today that switches `libm`'s `sqrtf`, `sqrt` (arm64 `fsqrt`, amd64 `sqrtss`/`sqrtsd`) and `fmaf`, `fma` (arm64 `fmadd`) to their pure-V versions, which give the same bits apart from NaN payloads (`math/libm/README.md`). tcc and msvc builds always use pure V | glam's `scalar-math` |
| `-d volery_log_max_info` | `volery.pkg.log` drops debug and trace records at compile time: `debug`, `trace`, their `*_once` forms and `enabled(.debug)` / `enabled(.trace)` become constant no-ops, so code guarded by `if log.enabled(.debug) {}` is compiled out. Message arguments outside such a guard are still built, because V has no lazy formatting (`log/README.md`) | the `tracing` / `log` crates' `max_level_info` / `release_max_level_info` features |
| `-d volery_track_location` | Source locations for spawns and change detection | `track_location` |

## Release builds

Build release binaries with `v -prod -nocache`. By default V compiles each imported module once into a cached object file and links it. Calls into another module's non-generic functions then cross object files, and clang cannot inline them. Those functions include every method of `volery.pkg.math`'s SIMD-layout types (`Vec3A`, `Vec4`, `Quat`, `Mat4`, …) and the `libm` functions with assembly. Measured in T5b (math/README.md), the SIMD-layout operations ran 1.1–4.1× slower that way, and at parity with the generic code under `-nocache`. `tools/bench.vsh` builds every benchmark this way. Debug builds keep the cache, for faster rebuilds.

## Garbage collector mode

Volery builds with V's default collector, `-gc boehm_full_opt` (Boehm, full collections, with V's optimisations). Phase 2 (T14b) compared it with `-gc boehm_incr_opt` (incremental) on `ecs/bench/gc_stress.v`: 10,000 entities with plain and reference-holding components, 5% despawned and respawned each frame with fresh strings and arrays, 2,000 frames, Apple M4, three runs:

| Mode | Frame p50 | p99 | Max |
|---|---|---|---|
| `boehm_full_opt` (default) | 62 µs | 221–269 µs | 1.1–2.0 ms |
| `boehm_incr_opt` | 81 µs | 741–767 µs | 2.1–2.3 ms |

Full collection was faster at the median and had shorter pauses at p99 and max, so it stays the default; nothing needs to be passed. Plain-value components live in `malloc_noscan` memory (D7), so the collector only scans the reference-holding ones. Rerun with `v run tools/bench.vsh ecs-gc`.

## How a flag removes a module

V accepts imports inside `$if` blocks, and a module imported only under a false condition is not compiled into the binary (verified on V 0.5.2 `fe88363`, including the negated form `$if !x ? {}`). The root module `volery` uses this for its plugin groups:

```v
module volery

$if !volery_no_pbr ? {
	import volery.pkg.pbr
}
```

A user who never imports `volery` and adds plugins one by one only compiles the modules they import, with no flags at all.

## Mapping

"n/a" means the feature exists only because of Rust, wgpu or a Rust crate choice; the note says what replaces it. "always on" means Volery has no switch for it. "target" means it follows from the platform being built for.

### Profiles

| Bevy feature | Bevy default | Volery | Notes |
|---|---|---|---|
| `default` | on | all default flags off | The full default Bevy experience; Every default-on feature below is included unless its `volery_no_*` flag is set |
| `2d` | on | `-d volery_no_2d` | The default 2D Bevy experience; Group flag: drops sprite, sprite_render |
| `3d` | on | `-d volery_no_3d` | The default 3D Bevy experience; Group flag: drops pbr, light, gltf, anti_alias, mikktspace and the 3D LUTs |
| `ui` | on | `-d volery_no_ui` | The default Bevy UI experience; Group flag: drops ui, ui_render, ui_widgets, input_focus |

### Collections

| Bevy feature | Bevy default | Volery | Notes |
|---|---|---|---|
| `dev` | off | `-d volery_dev` | Enable this feature during development to improve the development experience; Enables `debug`, `dev_tools`, `render_dev_tools`, `file_watcher` |
| `audio` | on | `-d volery_no_audio` | Features used to build audio Bevy apps; Group flag: drops audio and its decoders |
| `audio-all-formats` | off | `-d volery_audio_all_formats` | Enables audio features and all supported formats; Every decoder Volery has (D21); turns on `aac` and `mp4` (Phase 14), not yet the WAV decoder (a file-suffix gate) |
| `scene` | on | `-d volery_no_scene` | Features used to compose Bevy scenes; Drops world_serialization; BSN is out of scope |
| `picking` | on | `-d volery_no_picking` | Enables picking with all backends; Drops picking and all picking backends |
| `default_app` | on | always on | The core pieces that most apps need; The headless core: ecs, app, asset, log, state, tasks |
| `default_platform` | on | `-d volery_headless` | These are platform support features, such as OS support/features, windowing and input backends, etc; Headless drops the whole platform layer (`sdl` backend, clipboard, default font) |
| `common_api` | on | n/a | Default scene definition features; Bevy splits API crates from its renderer for custom renderers; Volery has one built-in renderer |
| `2d_api` | on | n/a | Features used to build 2D Bevy apps (does not include a render backend); See `common_api` |
| `2d_bevy_render` | on | n/a | Bevy's built-in 2D renderer, built on top of `bevy_render`; See `common_api` |
| `3d_api` | on | n/a | Features used to build 3D Bevy apps (does not include a render backend); See `common_api` |
| `3d_bevy_render` | on | n/a | Bevy's built-in 3D renderer, built on top of `bevy_render`; See `common_api` |
| `ui_api` | on | n/a | Features used to build UI Bevy apps (does not include a render backend); See `common_api` |
| `ui_bevy_render` | on | n/a | Bevy's built-in UI renderer, built on top of `bevy_render`; See `common_api` |
| `default_no_std` | off | `-freestanding` | Recommended defaults for `no_std` applications; V's `-freestanding` builds `ecs`, `math` and `app` without OS threads, environment, files or clock (Phase 14 T14c; `examples/no_std/library.v`) |

### Features

| Bevy feature | Bevy default | Volery | Notes |
|---|---|---|---|
| `aac` | off | `-d volery_aac` | AAC audio format support (through `symphonia`); `volery.pkg.audio.aac` (AAC-LC, V; symphonia's tables under the MPL-2.0), `.aac` (ADTS) (Phase 14 T14d) |
| `accesskit_unix` | off | `-d volery_accesskit_unix` | Enable AccessKit on Unix backends (currently only works with experimental screen readers and forks.) |
| `android-game-activity` | off | n/a | Android GameActivity support; SDL3 owns the Android activity (Phase 12) |
| `android-native-activity` | off | n/a | Android NativeActivity support; See `android-game-activity` |
| `area_light_luts` | off | `-d volery_area_light_luts` | Include Look Up Tables that are required for area lights |
| `asset_processor` | off | `-d volery_asset_processor` | Enables the built-in asset processor for processed assets |
| `async-io` | off | n/a | Use async-io's implementation of block_on instead of futures-lite's implementation; No async in Volery; blocking jobs on the task pool (D12) |
| `async_executor` | on | n/a | Uses `async-executor` as a task execution backend; Task pool replaces async executors (D12) |
| `basis-universal` | off | `-d volery_basis_universal` | Basis Universal compressed texture support |
| `bevy_animation` | on | `-d volery_no_animation` | Provides animation functionality |
| `bevy_anti_alias` | on | `-d volery_no_anti_alias` | Provides various anti-aliasing solutions |
| `bevy_asset` | on | `-d volery_no_asset` | Provides asset functionality |
| `bevy_audio` | on | `-d volery_no_audio` | Provides audio functionality; Same flag as the `audio` collection |
| `bevy_camera` | on | `-d volery_no_camera` | Provides camera and visibility types, as well as culling primitives |
| `bevy_camera_controller` | off | `-d volery_camera_controller` | Provides a collection of prebuilt camera controllers |
| `bevy_ci_testing` | off | `-d volery_ci_testing` | Enable systems that allow for automated testing on CI; Screenshot and scripted-input harness (Phase 5) |
| `bevy_clipboard` | on | `-d volery_no_clipboard` | Clipboard resource and management |
| `bevy_color` | on | `-d volery_no_color` | Provides shared color types and operations |
| `bevy_core_pipeline` | on | `-d volery_no_core_pipeline` | Provides cameras and other basic render pipeline features |
| `bevy_curve` | on | `-d volery_no_curve` | Provides mathematical curve functionality |
| `bevy_debug_stepping` | off | `-d volery_debug_stepping` | Enable stepping-based debugging of Bevy systems |
| `bevy_dev_tools` | off | `-d volery_dev_tools` | Provides a collection of developer tools |
| `bevy_extract` | off | with `render` | Provides the ability to extract entities from an ECS main world to a sub world; Part of `volery.pkg.render`; Bevy gates it for custom renderers |
| `bevy_feathers` | off | `-d volery_feathers` | Feathers widget collection |
| `bevy_gilrs` | on | `-d volery_no_gamepad` | Adds gamepad support; SDL3 gamepads replace gilrs (D2) |
| `bevy_gizmos` | on | `-d volery_no_gizmos` | Adds support for gizmos |
| `bevy_gizmos_render` | on | `-d volery_no_gizmos_render` | Adds support for rendering gizmos |
| `bevy_gltf` | on | `-d volery_no_gltf` | [glTF](https://www.khronos.org/gltf/) |
| `bevy_image` | on | `-d volery_no_image` | Load and access image data |
| `bevy_input_focus` | on | `-d volery_no_input_focus` | Enable input focus subsystem |
| `bevy_light` | on | `-d volery_no_light` | Provides light types such as point lights, directional lights, spotlights |
| `bevy_log` | on | `-d volery_no_log` | Enable integration with `tracing` and `log` |
| `bevy_material` | on | `-d volery_no_material` | Provides materials |
| `bevy_mesh` | on | `-d volery_no_mesh` | Provides a mesh format and some primitive meshing routines |
| `bevy_mikktspace` | on | `-d volery_no_mikktspace` | Provides vertex tangent generation for use with bevy_mesh; Tangent generation lives inside `volery.pkg.mesh` |
| `bevy_pbr` | on | `-d volery_no_pbr` | Adds PBR rendering |
| `bevy_picking` | on | `-d volery_no_picking` | Provides picking functionality without any backend; Same flag as the `picking` collection |
| `bevy_post_process` | on | `-d volery_no_post_process` | Provides post process effects such as depth of field, bloom, chromatic aberration |
| `bevy_remote` | off | `-d volery_remote` | Enable the Bevy Remote Protocol |
| `bevy_render` | on | `-d volery_no_render` | Provides rendering functionality |
| `bevy_scene` | on | n/a | Provides scene functionality; BSN is out of scope (roadmap) |
| `bevy_settings` | off | `-d volery_settings` | Load and save settings |
| `bevy_shader` | on | `-d volery_no_shader` | Provides shaders usable through asset handles |
| `bevy_solari` | off | import `volery.pkg.solari` | Provides raytraced lighting (experimental); Phase 14 T14g: the raytracing scene and the reference pathtracer on Metal; the realtime lighting is deferred (T14h) |
| `bevy_sprite` | on | `-d volery_no_sprite` | Provides sprite functionality |
| `bevy_sprite_render` | on | `-d volery_no_sprite_render` | Provides sprite rendering functionality |
| `bevy_state` | on | `-d volery_no_state` | Enable built in global state machines |
| `bevy_text` | on | `-d volery_no_text` | Provides text functionality |
| `bevy_ui` | on | `-d volery_no_ui` | A custom ECS-driven UI framework; Same flag as the `ui` profile |
| `bevy_ui_debug` | off | `-d volery_ui_debug` | Provides a debug overlay for Bevy UI |
| `bevy_ui_render` | on | `-d volery_no_ui_render` | Provides rendering functionality for bevy_ui |
| `bevy_ui_widgets` | on | `-d volery_no_ui_widgets` | Headless widget collection for Bevy UI |
| `bevy_window` | on | `-d volery_no_window` | Windowing layer |
| `bevy_winit` | on | `-d volery_headless` | winit window and input backend; The SDL3 backend (`volery.pkg.sdl`) replaces winit (D2) |
| `bevy_world_serialization` | on | `-d volery_no_world_serialization` | Provides ECS serialization functionality |
| `bluenoise_texture` | off | `-d volery_bluenoise_texture` | Include spatio-temporal blue noise KTX2 file used by generated environment maps, Solari and atmosphere |
| `bmp` | off | `-d volery_bmp` | BMP image format support |
| `clipboard_image` | off | `-d volery_clipboard_image` | Enables image copy/paste via the system clipboard |
| `complex_script_segmentation` | off | `-d volery_complex_script_segmentation` | Enables dictionary-based segmentation for complex scripts (CJK, Thai, Khmer, Lao, Myanmar), at the cost of a larger binary |
| `compressed_image_saver` | off | `-d volery_compressed_image_saver` | Texture compression asset processor (BCn for desktop, ASTC for mobile via env var) |
| `compressed_image_saver_universal` | off | `-d volery_compressed_image_saver_universal` | Texture compression asset processor (cross-platform, transcodes to any GPU format at load time) |
| `critical-section` | off | n/a | `critical-section` provides the building blocks for synchronization primitives on all platforms, including `no_std`; V's `sync` serves `-freestanding` builds, which are single-threaded (Phase 14 T14c) |
| `custom_cursor` | on | always on | Enable winit custom cursor support; SDL3 supports custom cursors everywhere |
| `dds` | off | `-d volery_dds` | DDS compressed texture support |
| `debug` | off | `-d volery_debug` | Enable collecting debug information about systems and components to help with diagnostics |
| `debug_glam_assert` | off | `-d volery_math_assert` | Enable assertions in debug builds to check the validity of parameters passed to glam; Same flag; V debug builds keep the checks, `-prod` drops them |
| `default_font` | on | `-d volery_no_default_font` | Include a default font, containing only ASCII characters, at the cost of a 20kB binary size increase |
| `detailed_trace` | off | `-d volery_detailed_trace` | Enable detailed trace event logging |
| `dfg_lut` | off | `-d volery_dfg_lut` | Include a preintegrated BRDF Look Up Table for more accurate specular shading |
| `dlss` | off | n/a | NVIDIA Deep Learning Super Sampling; Needs the native-API escape hatch; Phase 14 gap register |
| `dynamic_linking` | off | n/a | Force dynamic linking, which improves iterative compile times; Exists to cut Rust link times |
| `embedded_watcher` | off | `-d volery_embedded_watcher` | Enables watching in memory asset providers for Bevy Asset hot-reloading |
| `experimental_pbr_pcss` | off | `-d volery_experimental_pbr_pcss` | Enable support for PCSS, at the risk of blowing past the global, per-shader sampler limit on older/lower-end GPUs |
| `exr` | off | `-d volery_exr` | EXR image format support |
| `ff` | off | `-d volery_ff` | Farbfeld image format support |
| `file_watcher` | off | `-d volery_file_watcher` | Enables watching the filesystem for Bevy Asset hot-reloading |
| `flac` | off | `-d volery_flac` | FLAC audio format support (through `claxon`) |
| `force_disable_dlss` | off | n/a | Forcibly disable DLSS so that `cargo build --all-features` works without the DLSS SDK being installed; Rust CI workaround |
| `free_camera` | off | `-d volery_free_camera` | Enables the free cam from bevy_camera_controller |
| `gamepad` | on | `-d volery_no_gamepad` | Gamepad support; Same flag as `bevy_gilrs` |
| `gestures` | off | always on | Gestures support; Part of the `sdl` backend (macOS and iOS only, as in Bevy) |
| `ghost_nodes` | off | `-d volery_ghost_nodes` | Experimental support for nodes that are ignored for UI layouting |
| `gif` | off | `-d volery_gif` | GIF image format support |
| `glam_assert` | off | `-d volery_math_assert` | Enable assertions to check the validity of parameters passed to glam; Parameter checks in `volery.pkg.math` |
| `gltf_animation` | on | `-d volery_no_gltf_animation` | Enable glTF animation loading |
| `hdr` | on | `-d volery_no_hdr` | HDR image format support |
| `hotpatching` | off | `-live -d volery_hot_reload` | Enable hotpatching of Bevy systems; V `-live` reloads the bodies of `@[live]` functions and methods in `module main` (systems, observers, plain functions; not struct layouts, new systems or other modules), and `-d volery_hot_reload` adds the asset watcher and `.glsl` shader reload; see `ecs/hotpatching_systems` |
| `http` | off | `-d volery_http` | Enables downloading assets from HTTP sources |
| `https` | off | `-d volery_https` | Enables downloading assets from HTTPS sources |
| `ico` | off | `-d volery_ico` | ICO image format support |
| `jpeg` | off | `-d volery_jpeg` | JPEG image format support |
| `keyboard` | off | always on | Keyboard support; Part of the `sdl` backend |
| `ktx2` | on | `-d volery_no_ktx2` | KTX2 compressed texture support |
| `libm` | off | always on | Uses the `libm` maths library instead of the one provided in `std` and `core`; Volery's transcendentals are always a pure-V port of musl's libm (Principle 7), so results match Bevy built with `libm` |
| `mesh_picking` | on | `-d volery_no_mesh_picking` | Provides an implementation for picking meshes |
| `meshlet` | off | `-d volery_meshlet` | Enables the meshlet renderer for dense high-poly scenes (experimental) |
| `meshlet_processor` | off | `-d volery_meshlet_processor` | Enables processing meshes into meshlet meshes for `bevy_pbr` |
| `morph` | on | `-d volery_no_morph` | Enables support for morph target weights in bevy_mesh |
| `morph_animation` | on | `-d volery_no_morph_animation` | Enables bevy_mesh and bevy_animation morph weight support |
| `mouse` | off | always on | Mouse support; Part of the `sdl` backend |
| `mp3` | off | `-d volery_mp3` | MP3 audio format support (through `symphonia`) |
| `mp4` | off | `-d volery_mp4` | MP4 audio format support (through `symphonia`); `.m4a` / `.mp4` AAC tracks, trimmed by the edit list or `iTunSMPB` (Phase 14 T14d) |
| `multi_threaded` | on | `-d volery_single_threaded` | Enables multithreaded parallelism in the engine; Single-threaded task pool (D12) |
| `pan_camera` | off | `-d volery_pan_camera` | Enables the pan camera from bevy_camera_controller |
| `pan_orbit_camera` | off | `-d volery_pan_orbit_camera` | Enables the pan orbit camera from bevy_camera_controller |
| `pan_orbit_gizmo` | off | `-d volery_pan_orbit_gizmo` | Enables the pan orbit camera anchor indicator gizmo |
| `pbr_anisotropy_texture` | off | `-d volery_pbr_anisotropy_texture` | Enable support for anisotropy texture in the `StandardMaterial`, at the risk of blowing past the global, per-shader texture limit on older/lower-end GPUs |
| `pbr_clustered_decals` | off | `-d volery_pbr_clustered_decals` | Enable support for Clustered Decals |
| `pbr_light_textures` | off | `-d volery_pbr_light_textures` | Enable support for Light Textures |
| `pbr_multi_layer_material_textures` | off | `-d volery_pbr_multi_layer_material_textures` | Enable support for multi-layer material textures in the `StandardMaterial`, at the risk of blowing past the global, per-shader texture limit on older/lower-end GPUs |
| `pbr_specular_textures` | off | `-d volery_pbr_specular_textures` | Enable support for specular textures in the `StandardMaterial`, at the risk of blowing past the global, per-shader texture limit on older/lower-end GPUs |
| `pbr_transmission_textures` | off | `-d volery_pbr_transmission_textures` | Enable support for transmission-related textures in the `StandardMaterial`, at the risk of blowing past the global, per-shader texture limit on older/lower-end GPUs |
| `png` | on | `-d volery_no_png` | PNG image format support |
| `pnm` | off | `-d volery_pnm` | PNM image format support, includes pam, pbm, pgm and ppm |
| `qoi` | off | `-d volery_qoi` | QOI image format support |
| `raw_vulkan_init` | off | n/a | Forces the wgpu instance to be initialized using the raw Vulkan HAL, enabling additional configuration; wgpu-specific |
| `reflect_auto_register` | on | n/a | Enable automatic reflect registration; Registration on first use plus `register[T]()` (D13) |
| `reflect_auto_register_static` | off | n/a | Enable automatic reflect registration without inventory; See `reflect_auto_register` |
| `reflect_documentation` | off | `-d volery_reflect_docs` | Enables `bevy_reflect` to access documentation comments of Rust code at runtime; V comptime has no doc comments, so `tools/reflect_docs.vsh` generates the table of the engine types' comments (`TypeInfo.docs`, field and variant docs, `registry.schema` descriptions) |
| `reflect_functions` | off | `-d volery_reflect_functions` | Enable function reflection; Phase 4 decides whether V comptime can describe function signatures |
| `render_dev_tools` | off | `-d volery_render_dev_tools` | Enable systems that allow for renderable dev tools |
| `schedule_data` | off | `-d volery_schedule_data` | Enable collecting schedule data from the app |
| `serialize` | off | always on | Enable serialization support through serde; Serialization goes through reflection; no serde split |
| `shader_format_spirv` | off | n/a | Enable support for shaders in SPIR-V; Shaders are compiled by sokol-shdc (D5) |
| `smaa_luts` | on | `-d volery_no_smaa_luts` | Include SMAA Look Up Tables KTX2 Files |
| `spirv_shader_passthrough` | off | n/a | Enable passthrough loading for SPIR-V shaders (Only supported on Vulkan, shader capabilities and extensions must agree with the platform implementation); See `shader_format_spirv` |
| `sprite_picking` | on | `-d volery_no_sprite_picking` | Provides an implementation for picking sprites |
| `statically-linked-dxc` | off | n/a | Statically linked DXC shader compiler for DirectX 12; wgpu DX12 shader compiler; sokol has no DX12 backend |
| `std` | on | n/a | Allows access to the `std` crate; Always hosted |
| `symphonia-flac` | off | n/a | FLAC audio format support (through `symphonia`); Rust decoder backend; Volery uses dr_flac (D21) |
| `symphonia-vorbis` | off | n/a | OGG/VORBIS audio format support (through `symphonia`); Rust decoder backend; Volery uses stb_vorbis (D21) |
| `symphonia-wav` | off | n/a | WAV audio format support (through `symphonia`); Rust decoder backend; Volery uses dr_wav (D21) |
| `sysinfo_plugin` | on | `-d volery_no_sysinfo_plugin` | Enables system information diagnostic plugin |
| `system_clipboard` | off | `-d volery_system_clipboard` | Enables system-level clipboard support |
| `system_font_discovery` | off | `-d volery_system_font_discovery` | Allows for discovery of preloaded system fonts |
| `tga` | off | `-d volery_tga` | TGA image format support |
| `tiff` | off | `-d volery_tiff` | TIFF image format support |
| `tonemapping_luts` | on | `-d volery_no_tonemapping_luts` | Include tonemapping Look Up Tables KTX2 files |
| `touch` | off | always on | Touch support; Part of the `sdl` backend |
| `trace` | off | `-d volery_trace` | Tracing support |
| `trace_chrome` | off | `-d volery_trace_chrome` | Tracing support, saving a file in Chrome Tracing format |
| `trace_tracy` | off | `-d volery_trace_tracy` | Tracing support, exposing a port for Tracy |
| `trace_tracy_memory` | off | `-d volery_trace_tracy_memory` | Tracing support, with memory profiling, exposing a port for Tracy |
| `track_location` | off | `-d volery_track_location` | Enables source location tracking for change detection and spawning/despawning, which can assist with debugging; Explicit `@FILE_LINE` parameters; V cannot capture the caller implicitly |
| `type_label_buffers` | off | `-d volery_type_label_buffers` | Pre-populate buffer labels with buffer types for debugging |
| `ui_picking` | on | `-d volery_no_ui_picking` | Provides an implementation for picking UI |
| `vorbis` | on | `-d volery_no_vorbis` | OGG/VORBIS audio format support (through `lewton`) |
| `wav` | off | `-d volery_wav` | WAV audio format support (through `hound`) |
| `wayland` | on | always on | Wayland display server support; SDL3 picks X11 or Wayland at runtime |
| `web` | off | target | Enables use of browser APIs; Chosen by building for the web target (Phase 12) |
| `web_asset_cache` | off | `-d volery_web_asset_cache` | Enable caching downloaded assets on the filesystem |
| `webgl2` | on | target | Enable some limitations to be able to use WebGL2; The web build uses sokol's GLES3 backend with Bevy's WebGL2 limits (D15, Phase 12) |
| `webgpu` | off | `-d volery_webgpu` | Enable support for WebGPU in Wasm; sokol WebGPU backend for web builds (Phase 12) |
| `webp` | off | `-d volery_webp` | WebP image format support |
| `x11` | on | always on | X11 display server support; SDL3 picks X11 or Wayland at runtime |
| `zlib` | off | `-d volery_zlib` | For KTX2 supercompression |
| `zstd_c` | off | n/a | For KTX2 Zstandard decompression using [zstd](https://crates.io/crates/zstd); Volery has one zstd decoder (C); see `zstd_rust` |
| `zstd_rust` | on | `-d volery_no_zstd` | For KTX2 Zstandard decompression using pure Rust [ruzstd](https://crates.io/crates/ruzstd); KTX2 Zstandard supercompression through the C zstd library |
