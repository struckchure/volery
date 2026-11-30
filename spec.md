# Volery — Bevy 0.20 Mirror in V, Parity Spec

> **Status:** draft · 2026-11-08 · Mohammed  
> Source of truth: [Bevy-style Engine in V — Spec Draft](https://claude.ai/artifact/AnjNXb12XuB3ADVou6u3x5). Edit there first, then sync this file.

**Volery** (/ˈvɒləri/, *VOL-uh-ree*): an aviary, or a flock of birds. The name nods to Bevy, which is itself a word for a flock.

The target is feature parity with Bevy 0.20, the latest release (8 October 2026): every Bevy crate gets a V counterpart with the same concepts and, where V allows, the same names. Roadmaps and MVPs are cut from this spec later.

## Scope and method

Parity means a Bevy 0.20 user can find every concept they rely on, under a recognisable name, with equivalent behaviour. It does not mean source compatibility with Rust or an identical API surface.

- **Baseline:** Bevy 0.20.0 crates and the 0.17–0.20 release notes. Features marked experimental in Bevy (Solari, meshlets, PCSS, mesh shaders) are in scope but tracked separately in the gap register.
- **Naming:** keep Bevy's type and concept names (`Transform`, `Query`, `Commands`, `StandardMaterial`, `Observer`) and convert to V style only where V requires it (`snake_case` functions, no `::`).
- **Acceptance:** Bevy's official `examples/` directory is the test suite. A feature is at parity when the V port of the matching example behaves the same.
- **Engine stack:** pure V for engine logic; sokol (`sapp`, `gfx`, `audio`, `shdc`) for platform and GPU; vetted C libraries where V has nothing equivalent (listed per crate).
- **Out of scope here:** ordering, staffing and MVP cuts. This doc is the reference those are derived from.

## Crate map

One V module per Bevy crate, under the `volery` module root (written `engine.` below for short). Risk rates how hard parity is with V and sokol as they stand today.

| Bevy crate | V module | Backed by | Risk |
|---|---|---|---|
| bevy_ecs | `engine.ecs` | pure V | High |
| bevy_app | `engine.app` | pure V | Low |
| bevy_reflect | `engine.reflect` | V comptime reflection | High |
| bevy_tasks | `engine.tasks` | V threads + channels, work-stealing pool | Medium |
| bevy_platform, bevy_utils | `engine.platform`, `engine.utils` | V stdlib | Low |
| bevy_state | `engine.state` | on ecs | Low |
| bevy_time | `engine.time` | pure V | Low |
| bevy_transform | `engine.transform` | on ecs | Low |
| bevy_math | `engine.math` | pure V (glam-equivalent, SIMD via C intrinsics) | Medium |
| bevy_color | `engine.color` | pure V | Low |
| bevy_log, bevy_diagnostic | `engine.log`, `engine.diagnostic` | V log; Tracy via C client | Low |
| bevy_asset | `engine.asset` | pure V; fs watcher via C (efsw or dmon) | Medium |
| bevy_image | `engine.image` | stb_image, tinyexr, libktx, basisu | Medium |
| bevy_scene, bevy_world_serialization | `engine.scene` | reflection-based scene format in V | High |
| bevy_settings | `engine.settings` | on reflect + serialisation | Low |
| bevy_window, bevy_winit | `engine.window` | sokol_app | High |
| bevy_input, bevy_input_focus | `engine.input` | sokol_app events | Low |
| bevy_gilrs | `engine.gamepad` | SDL3 gamepad subsystem or libgamepad | Medium |
| bevy_clipboard | `engine.clipboard` | sokol_app clipboard (text only) | Medium |
| bevy_a11y | `engine.a11y` | AccessKit C bindings | High |
| bevy_render | `engine.render` | sokol_gfx | High |
| bevy_shader | `engine.shader` | runtime WESL/GLSL compiler (see gap register) | High |
| bevy_mesh, bevy_mikktspace | `engine.mesh` | pure V; mikktspace C | Low |
| bevy_camera, bevy_camera_controller | `engine.camera` | on render | Low |
| bevy_material | `engine.material` | on render + shader | High |
| bevy_core_pipeline | `engine.core_pipeline` | on render | Medium |
| bevy_pbr, bevy_light | `engine.pbr`, `engine.light` | on render | High |
| bevy_post_process, bevy_anti_alias | `engine.post_process`, `engine.anti_alias` | on render | Medium |
| bevy_solari | `engine.solari` | needs ray-tracing API sokol lacks | High |
| bevy_sprite, bevy_sprite_render | `engine.sprite` | on render (shares 3D infrastructure, as in 0.20) | Low |
| bevy_text | `engine.text` | HarfBuzz + FreeType (or kb_text_shape) | High |
| bevy_ui, bevy_ui_render | `engine.ui` | Taffy-equivalent layout in V | High |
| bevy_ui_widgets, bevy_feathers | `engine.ui.widgets`, `engine.feathers` | on ui | Medium |
| bevy_gltf | `engine.gltf` | cgltf | Low |
| bevy_animation | `engine.animation` | pure V | Medium |
| bevy_audio | `engine.audio` | sokol_audio + mixer in V + decoders (stb_vorbis, dr_libs, minimp3) | Medium |
| bevy_picking | `engine.picking` | on ecs, render, ui | Low |
| bevy_gizmos | `engine.gizmos` | on render | Low |
| bevy_remote | `engine.remote` | V `net.http` + JSON-RPC | Low |
| bevy_dev_tools | `engine.dev_tools` | on ui + diagnostic | Low |

## Foundation: platform and GPU

Bevy sits on wgpu and winit. The mirror sits on sokol_gfx and sokol_app. sokol now covers the core of what Bevy's renderer needs, but not its advanced end.

| Capability Bevy 0.20 uses | wgpu (Bevy) | sokol today | Plan |
|---|---|---|---|
| Backends | Vulkan, Metal, DX12, GL, WebGL2, WebGPU | Metal, D3D11, GL, GLES3/WebGL2, WebGPU, Vulkan (experimental, desktop-only, Vulkan 1.3) | Use sokol as is; no DX12 (D3D11 on Windows) |
| Compute shaders, storage buffers | Yes | Yes, since March 2025 ([source](https://floooh.github.io/2025/03/03/sokol-gfx-compute-update.html)) | Use directly |
| Storage images (compute writes) | Yes | Yes, since May 2025 ([source](https://floooh.github.io/2025/05/19/sokol-gfx-compute-ms2.html)) | Use directly |
| Resource views, buffer offsets | Yes | Yes, since August 2025 ([source](https://floooh.github.io/2025/08/17/sokol-gfx-view-update.html)) | Use directly |
| Indirect and multi-draw indirect (GPU-driven rendering) | Yes | Not confirmed | Verify; else patch sokol_gfx upstream or fork |
| Bindless / texture arrays | Partial | Texture arrays only | Partial-bindless path, as Bevy 0.19 does on Metal |
| Mesh shaders | Initial (0.20) | No | Gap register |
| Ray tracing (Solari) | Yes | No | Gap register |
| Timestamp queries (GPU profiling) | Yes | No | Gap register |
| Runtime shader compilation | naga / naga_oil / WESL | Offline only (sokol-shdc) | Gap register |
| Multiple windows | winit, yes | One window per process | Gap register |
| Gamepads | gilrs | None | Separate library (crate map) |

The Vulkan backend is experimental, needs Vulkan 1.3 with descriptor buffers, and excludes most mobile GPUs ([source](https://floooh.github.io/2025/12/01/sokol-vulkan-backend-1.html)). Android therefore stays on GLES3 for now.

**`engine.render` owns all sokol calls.** Nothing above it imports `sokol.gfx`, so a later move to a different GPU layer (a WebGPU-native C library, or direct Vulkan/Metal) touches one module.

## ECS (bevy_ecs)

The ECS is the whole engine's foundation and the largest translation problem. Bevy relies on traits and macros for typed queries and system parameters; the mirror gets the same results from V generics plus compile-time reflection over struct fields.

**Storage.** Archetype tables (dense columns per component, one table per component set) as the default, plus opt-in sparse-set storage per component, matching Bevy's `#[component(storage = "SparseSet")]`. Includes contiguous column access (0.19) and opt-in per-column change ticks (0.20).

**Entities.** Index + generation, remote reservation from any thread without a `World` (0.19), `Disabled` entities hidden by a default query filter, bulk `despawn_all` (0.20).

**Components.** Required components, immutable components, component hooks (`on_add`, `on_insert`, `on_replace`, `on_remove`, `on_despawn`), and resources stored as components on singleton entities (0.19).

**Relationships.** `ChildOf` / `Children` plus user-defined relationships with linked despawn, including opt-in self-referential ones (0.19).

**Queries.** Data and filter are V structs read at compile time, standing in for Rust tuples:

```v
struct Moving {
	pos &Transform @[mut]
	vel &Velocity
}
struct Moving_F {
	_ ecs.With[Player]
	_ ecs.Changed[Velocity]
}
// Query[Moving, Moving_F]
```

The query covers `Option`, `Entity`, `Ref` (with change info), `Has`, the filters `With`, `Without`, `Added`, `Changed` and `Or`, plus `get(entity)`, `single()`, `iter_many` and parallel iteration.

**Systems and parameters.** A system is a struct whose fields are its parameters, with a `run` method. `app.add_systems[Movement](.update)` reflects over the fields at compile time to build the param state and the read/write access set the parallel executor needs.

```v
struct Movement {
mut:
	q    ecs.Query[Moving, Moving_F]
	time ecs.Res[Time]
}

fn (mut s Movement) run() {
	for mut m in s.q.iter_mut() {
		m.pos.translation += m.vel.v * s.time.delta_secs()
	}
}
```

The parameter set mirrors Bevy's: `Query`, `Single`, `Populated`, `Res`, `ResMut`, `Commands`, `Local`, `MessageReader` / `MessageWriter`, `ParamSet`, `Deferred`, `NonSend`, and user `SystemParam` structs. Exclusive systems take `&mut World`; one-shot systems run by `SystemId`.

**Messages, events and observers.** Buffered `Message`s (Bevy's former `Events`). Observer-based `Event` / `EntityEvent` with triggers, propagation along relationships, and observer run conditions (0.19).

**Commands.** Deferred world mutation, entity commands, delayed commands (0.19), custom commands.

**Scheduling.** System sets, `before`/`after`, `chain` and `chain_weak` (0.20), run conditions, ambiguity detection, a multi-threaded executor on `engine.tasks`, and debug-only schedule randomisation (0.20).

**Errors.** Fallible systems returning `!`, a `BevyError` equivalent with `context` / `with_context` (0.20), a configurable fallback error handler, and panics in systems, commands and observers caught and turned into errors (0.20). V has no unwinding `catch_unwind`, so panic catching needs per-thread recovery in the task pool; see the gap register.

## App, schedules, reflection, scenes, settings

**App and plugins.** `App` with sub-apps (a main app plus a render sub-app with its own World), `Plugin` and `PluginGroup` with builder-style enable/disable/replace, and pluggable runners: a sokol_app-driven loop for windowed apps and a schedule runner for headless apps and tests.

**Schedules.** Bevy's `Main` order, by name:

1. `PreStartup`, `Startup`, `PostStartup` (once)
2. `First`
3. `PreUpdate`
4. `StateTransition`
5. `RunFixedMainLoop`, which runs `FixedFirst`, `FixedPreUpdate`, `FixedUpdate`, `FixedPostUpdate`, `FixedLast` zero or more times
6. `Update`
7. `SpawnScene`
8. `PostUpdate`
9. `Last`

Then `ExtractSchedule` moves data into the render sub-app, whose own schedule replaced the render graph in 0.19.

**States (bevy_state).** `States`, `SubStates`, `ComputedStates`, `NextState`, the `OnEnter` / `OnExit` / `OnTransition` schedules, `in_state` run conditions and despawn-on-exit markers.

**Reflection (bevy_reflect).** Scenes, settings, the remote protocol and the editor widgets all need it. V's compile-time reflection (`$for field in T.fields`, attributes) generates a `TypeRegistration` per registered type, covering field access by name and index, dynamic structs, lists and maps, `Default` and serialisation hooks. Function reflection and doc-comment reflection come last. Auto-registration needs a build step that scans for `@[reflect]`, because V has no inventory/linker tricks.

**Scenes (bevy_scene, bevy_world_serialization).** BSN is deliberately out of scope, so none of `bsn!`, `.bsn` files, scene patches or `@` references. Scenes come from two simpler sources instead:

- **Code-first spawning:** required components plus typed builder helpers, for scenes written in V.
- **Serialised world snapshots:** reflection-based dynamic scenes (Bevy's pre-BSN `DynamicScene` model), saved and loaded as assets, spawned through a `SceneRoot` component, with a ready event once the instance has spawned.

**Settings (bevy_settings, 0.19).** Settings groups are ECS resources, loaded at startup and saved on change to a per-platform config path, serialised through reflection.

## Rendering core (bevy_render, bevy_shader, bevy_material, bevy_camera, bevy_core_pipeline)

The architecture copies Bevy's: a separate render World in a sub-app, filled each frame by `ExtractSchedule`, then driven by a render schedule of ordinary systems (the render graph became systems in 0.19). 2D, 3D and UI all share this core; in 0.20 the sprite renderer moved onto the 3D infrastructure too.

**Render world flow.** Extract, then prepare (upload buffers and bind groups), queue (specialise pipelines, add phase items), sort, and render. Phases match Bevy's: opaque, alpha-mask, transmissive and transparent for 3D, plus 2D and UI phases.

**Pipelines.** Specialised pipelines keyed by mesh layout, material key and view key, cached in a `PipelineCache` that compiles asynchronously and serves a fallback until ready.

**GPU-driven rendering.** GPU preprocessing compute passes for transforms and frustum culling, two-phase occlusion culling, indirect draws batched per material, visibility ranges (HLOD), and partial bindless (0.19). This depends on sokol supporting indirect draws (foundation table).

**Materials.** The `Material` / `AsBindGroup` pattern becomes a material struct whose fields carry attributes (`@[uniform: 0]`, `@[texture: 1]`, `@[sampler: 2]`). Compile-time reflection generates the bind group layout and upload code. Includes `ExtendedMaterial`, its 2D counterpart (0.20) and `SpriteMaterial` / `MaterialExtension2d` (0.20).

**Shaders.** Shaders are assets with imports and shader defs, written in WESL since 0.20. This is the hardest part of the render core, because sokol compiles shaders offline with sokol-shdc. Two layers:

1. **Build-time permutations:** the asset processor compiles every reachable shader permutation through sokol-shdc and ships the bytecode. This covers shipped games.
2. **Runtime compilation:** embed the compiler stack (sokol-shdc uses glslang and SPIRV-Cross, plus Tint for WGSL) as a library for hot reload, user materials and the editor.

Shader language: mirror WESL's module and import model on top of GLSL 450 with sokol annotations. Accept WESL source later if a C-callable WESL compiler appears.

**Cameras and views.** `Camera` with order, viewport, render target (window or image), HDR, MSAA, `RenderLayers`, frustum culling, `Visibility` / `InheritedVisibility` / `ViewVisibility`, and multiple cameras per window.

**Render recovery (0.19).** Typed GPU errors (device lost, out of memory, validation) with recover, stop or ignore policies.

**Meshes.** `Mesh` assets with arbitrary attributes, primitive shape meshing from `engine.math` primitives, morph target data and MikkTSpace tangents.

## 3D: PBR, lighting, effects (bevy_pbr, bevy_light, bevy_post_process, bevy_anti_alias, bevy_solari)

Most of Bevy's 3D feature set maps onto sokol's raster and compute features. Only Solari, DLSS and mesh shaders need GPU features sokol does not have. Shading must pass the white furnace test that Bevy passes since 0.19.

| Feature | Bevy 0.20 scope | Needs from sokol |
|---|---|---|
| `StandardMaterial` | glTF metallic-roughness plus anisotropy, clearcoat, specular, transmission/IOR/thickness, parallax, emissive, lightmaps, all alpha modes incl. alpha-to-coverage | Raster |
| Clustered decals, light textures | Projected decals and light cookies | Storage buffers |
| Directional, point, spot lights | Clustered forward shading | Storage buffers, compute |
| Rectangular area lights | Linearly Transformed Cosines with LUTs (0.19) | Raster |
| Shadows | Cascaded directional, point cubemap, spot; PCF; PCSS (experimental) | Raster, depth textures |
| Contact shadows | Short-range screen-space shadows (0.19) | Compute or fullscreen pass |
| Light probes | Environment maps, irradiance volumes, reflection probes with parallax correction (0.19), generated environment maps | Cubemaps, compute |
| Deferred and prepass | Optional G-buffer path; depth, normal, motion-vector prepasses | Multiple render targets |
| SSAO, SSR | GTAO-style AO; physically based SSR (0.19) | Compute |
| Volumetrics and sky | Volumetric fog and lights, distance fog, procedural atmosphere with atmospheric occlusion (0.18), skybox | Compute, 3D textures |
| Order-independent transparency | Per-pixel linked lists | Storage buffers, atomics |
| Post-processing | Tonemapping (multiple operators, LUTs), bloom, depth of field, motion blur, auto exposure, chromatic aberration, vignette and lens distortion (0.19), colour grading | Raster, compute |
| Anti-aliasing | MSAA, FXAA, SMAA, TAA, CAS sharpening | Raster |
| DLSS, DLSS-RR 4.5 (0.20) | NVIDIA upscaling and ray-reconstruction denoising | Vulkan/DX12 interop: gap |
| Meshlets | Virtual geometry (experimental) | Compute, indirect draws, 64-bit atomics |
| Mesh shaders | Initial pipeline-cache support (0.20) | Gap |
| Solari | Realtime path tracing with ReSTIR (experimental) | Ray-tracing API: gap |
| Debug views | Wireframe, normals, cascade and cluster visualisers | Raster |

## 2D, UI and text (bevy_sprite, bevy_ui, bevy_ui_widgets, bevy_feathers, bevy_text)

**2D.** `Sprite` with image, atlas index, rect, flip, anchor, tint, custom size and image modes (auto, scale, 9-slice, tiled). Also `TextureAtlasLayout` and its builder, `Mesh2d` with `ColorMaterial`, custom `Material2d`, sprite materials and 2D extended materials (0.20), `Text2d`, tilemap chunks, 2D cameras and projections, sprite picking. Since 0.20 sprites render through the shared 3D infrastructure, so the mirror builds one batching path, not two.

**UI layout.** `Node` with CSS flexbox and grid, the same as Bevy's Taffy-backed layout. V has no Taffy, and the C options fall short: Yoga does flexbox only, Clay is its own model. The plan is a V port of Taffy's flexbox, grid and block algorithms, checked against Taffy's own fixture tests. Covers `Val` units including `Em` / `Rem` (0.20), `FixedNode` (0.20), overflow, clipping and scrolling, z-index and global z, UI scaling, UI transforms, ghost nodes, and multiple UI cameras and targets.

**UI visuals.** Background, borders, per-corner and elliptical border radius (0.20), box shadows, linear/radial/conic gradients, outlines, `ImageNode` with slicing, and a debug overlay.

**Interaction.** `Interaction`, input focus (`bevy_input_focus`) with tab and directional navigation, UI picking, `EditableText` text input (0.19), and accessibility through `AccessibleLabel` (0.19) and AccessKit.

**Widgets.** Headless widgets from `bevy_ui_widgets`: button, checkbox, radio, slider, scrollbar, menu, and tabs (0.20). The styled Feathers set adds colour input, list view, dropdown, lazy menu and scrubbable number input (0.20), plus contextual theming with semantic tokens (0.20). Feathers widgets use the same code-first spawn API as the rest of the UI.

**Text.** Bevy uses cosmic-text. The mirror needs the same pipeline from C parts:

| Stage | Bevy 0.20 feature | Mirror library |
|---|---|---|
| Font loading | TTF/OTF, variable fonts and axes, font features | FreeType |
| Discovery and fallback | Font families, generic families, system font discovery, default font | Platform APIs (CoreText, DirectWrite, fontconfig) |
| Shaping | Complex scripts, ligatures, letter spacing | HarfBuzz |
| Bidi and line breaking | Mixed-direction text, wrap modes, justify | SheenBidi + libunibreak |
| Layout | Rich text spans, responsive font sizes, `InlineBox` / `InlineImage` (0.20) | V |
| Rendering | Glyph atlases, subpixel positioning | V on `engine.render` |

kb_text_shape is a lighter single-header alternative for shaping and segmentation, worth benchmarking against HarfBuzz before committing.

## Assets, animation, audio, input, windowing, picking, gizmos, cameras

**Assets (bevy_asset, bevy_image, bevy_gltf).**

- `AssetServer`, `Assets[T]`, strong and weak `Handle[T]`, `AssetId`, and load states with recursive dependency tracking.
- Labelled sub-assets (`scene.gltf#Mesh0`) and asset sources: files, embedded, and HTTP/HTTPS with a web cache.
- Hot reload through file and embedded watchers.
- The asset processor, with `.meta` files, loader/saver settings and processed-asset output. Since 0.20 it includes a BCn/ASTC texture compression backend with automatic mipmaps.
- Runtime saving through `AssetSaver` (0.19), and handles that serialise as paths (0.19).
- Image formats: PNG, JPEG, BMP, TGA, GIF, HDR, EXR, QOI, TIFF, WebP, PNM, ICO, farbfeld, DDS, KTX2 with zstd/zlib, Basis Universal.
- glTF: meshes, materials (including KHR extensions behind the PBR features), skins, animations, morph targets, cameras and lights.

**Animation (bevy_animation).** `AnimationClip` with curves that can target any animatable field, not just transforms. `AnimationGraph` with blend and additive nodes and masks. `AnimationPlayer` with transitions, animation events, morph targets, skinning, and skinned-mesh culling from animated joint bounds (0.19). Curves and easing functions come from `engine.math`.

**Audio (bevy_audio).** `AudioPlayer`, playback settings, sinks with volume, speed and pause, global volume, and spatial audio with listener and emitters. Output uses SDL3 raw audio streams (D21), with the mixer, resampler and spatialiser written in V. C decoders: stb_vorbis by default; dr_wav, dr_flac and dr_mp3 behind flags. The 2026-11-16 approved first slice is short Ogg play-once with completion, sink removal and safe shutdown; spatial and streaming follow later. AAC/MP4 needs an extra decoder (gap register).

**Input (bevy_input, bevy_gilrs).** `ButtonInput` for keys, mouse buttons and gamepad buttons, logical and physical key codes, mouse motion and wheel, touch, gestures (pinch, rotate, double tap), and gamepads with axes, dead zones and rumble. sokol_app supplies keyboard, mouse and touch; gamepads and gestures need separate code.

**Windowing (bevy_window, bevy_winit, bevy_clipboard).** `Window` entities with modes (windowed, borderless, fullscreen), present modes, cursor grab/visibility, custom cursor images, IME, file drag-and-drop, monitor queries, and text plus image clipboard. sokol_app has one window, text clipboard, drag-and-drop and IME basics. Multiple windows and monitor queries are gaps.

**Picking (bevy_picking).** Pointer abstraction over mouse, touch and custom pointers. Hit backends for meshes (ray casts), sprites and UI. Pointer events delivered as observers (`Over`, `Out`, `Press`, `Click`, `Drag`, `DragDrop`, and the rest) with bubbling up the hierarchy.

**Gizmos (bevy_gizmos).** Immediate-mode lines, shapes, arrows, grids, AABBs and light gizmos, retained gizmos, text gizmos (0.19), the interactive transform gizmo (0.19) and the infinite grid (0.19). These are drawn through the render core, not sokol_gl, so they pick up depth, HDR and MSAA.

**Camera controllers (bevy_camera_controller).** Free camera, pan camera and pan-orbit (CAD-style) camera (0.20).

## Diagnostics, dev tools, remote, tasks, math, colour, platforms

**Diagnostics and dev tools (bevy_diagnostic, bevy_log, bevy_dev_tools).** Frame time, FPS, entity count, system info and render diagnostics; the built-in diagnostics overlay with presets (0.19) and the FPS overlay; logging with tracing spans and Chrome/Tracy trace output; system stepping; a CI harness (scripted frames, screenshots, exit after N frames); screenshot capture. Bevy's system hotpatching maps partly onto V's `-live` reload of `@[live]` functions, which is enough for system bodies but not for changing component layouts.

**Remote protocol (bevy_remote).** BRP is JSON-RPC over HTTP for querying, inspecting and mutating a running app (get, query, insert, remove, spawn, despawn, list, watch). It uses `engine.reflect` for type-erased access, and its wire format matches Bevy's so existing BRP tools work unchanged.

**Tasks (bevy_tasks).** Compute, async-compute and IO task pools; scoped parallel iteration for the executor and `par_iter`; cancellable tasks on web (0.19).

**Maths (bevy_math).** glam-equivalent vector, matrix, quaternion and affine types (`Vec2`–`Vec4`, integer and bool vectors, `Mat2`–`Mat4`, `Quat`, `Affine2/3`), plus `Dir2/3`, `Rot2`, `Isometry2d/3d` and `Rect`. Also 2D and 3D primitive shapes with meshing, bounding volumes and ray casts, curves (Bezier, B-spline, Hermite, Catmull-Rom, cardinal), easing functions, and shape sampling. Layout and alignment match glam's, so GPU uploads are plain copies.

**Colour (bevy_color).** sRGB, linear RGB, HSL, HSV, HWB, Lab, LCH, Oklab, Oklch and XYZ, with conversions, mixing, alpha ops and named palettes.

**Platforms.**

| Platform | Bevy 0.20 | Mirror via |
|---|---|---|
| Windows | Yes | sokol_app + D3D11 |
| macOS | Yes | sokol_app + Metal |
| Linux | X11 and Wayland | sokol_app + GL or Vulkan (Wayland support to verify) |
| Web | WebGL2 and WebGPU | V via emscripten, sokol WebGL2 or WebGPU |
| iOS | Yes | sokol_app + Metal |
| Android | Yes | sokol_app + GLES3 |
| `no_std` (core crates) | Yes | V `-freestanding` for `ecs`, `math`, `app` (to verify) |

## Gap register

Every place where V or sokol cannot express a Bevy 0.20 feature directly. The biggest single lever: replacing sokol_app with SDL3 for windowing and input, while keeping sokol_gfx, closes the multi-window, gamepad, gesture, monitor and image-clipboard gaps in one move. sokol_gfx does not depend on sokol_app, so this split is supported.

| Gap | Blocks | Proposal |
|---|---|---|
| Typed queries and system params rely on Rust traits | All of `engine.ecs` | Struct-field compile-time reflection (ECS section). Prototype first: if V generics cannot carry it, everything else waits |
| No macros (derives) | Scenes, reflection, materials | Attribute-driven reflection and a `build.vsh` codegen step |
| Panics cannot be caught | Bevy 0.20 panic-to-error handling | Treat panics as fatal; route `!` errors to the fallback handler; document the divergence |
| Runtime shader compilation, WESL | Materials, hot reload, editor | Build-time permutations via sokol-shdc, plus the embedded glslang + SPIRV-Cross + Tint stack at runtime |
| Indirect / multi-draw indirect not confirmed in sokol | GPU-driven rendering, meshlets | Verify; otherwise contribute upstream or keep a patched sokol_gfx |
| Timestamp queries | GPU diagnostics | Patch sokol_gfx per backend |
| Ray tracing, DLSS, mesh shaders | Solari, DLSS-RR, mesh-shader paths | Native-API escape hatch using the device handles sokol exposes (Vulkan, Metal); Vulkan first |
| No DX12 backend | Windows-only paths of the above | D3D11 for everything else; RT on Windows goes through Vulkan |
| Vulkan backend experimental, desktop-only | Android on Vulkan | Android stays on GLES3 |
| Multiple windows, monitors, gestures, image clipboard | `engine.window`, `engine.input` | SDL3 for windowing and input |
| Gamepads | `engine.gamepad` | SDL3 gamepad API |
| Text shaping and layout | `engine.text`, UI | HarfBuzz, FreeType, SheenBidi, libunibreak (text table) |
| UI layout engine | `engine.ui` | V port of Taffy, verified with Taffy's fixtures |
| Accessibility | `engine.a11y` | AccessKit C bindings |
| AAC/MP4 audio | `engine.audio` formats | Optional decoder plugin |
| V toolchain maturity (generics depth, autofree, compile times) | Whole project | Pin a V version; GC on by default; component storage kept free of GC-scanned pointers |

## Sources

- [Bevy news index](https://bevy.org/news/): confirms 0.20 (8 October 2026) as the latest release
- [Bevy 0.20 release notes](https://bevy.org/news/bevy-0-20/)
- [Bevy 0.19 release notes](https://bevy.org/news/bevy-0-19/)
- [Bevy cargo features (0.19)](https://docs.rs/crate/bevy/0.19.0-rc.2/source/docs/cargo_features.md): crate and feature list
- [sokol-gfx compute shader update](https://floooh.github.io/2025/03/03/sokol-gfx-compute-update.html)
- [sokol-gfx compute milestone 2](https://floooh.github.io/2025/05/19/sokol-gfx-compute-ms2.html)
- [sokol-gfx resource view update](https://floooh.github.io/2025/08/17/sokol-gfx-view-update.html)
- [Experimental sokol Vulkan backend](https://floooh.github.io/2025/12/01/sokol-vulkan-backend-1.html)
- [V gg module docs](https://modules.vlang.io/gg.html)

Bevy features from 0.17–0.18 that are not listed in the 0.19/0.20 notes are described from memory. Check them against Bevy's `examples/` before using this spec to plan work.
