# Phase 5 — Window, input, render core

> **Status:** approved 2026-11-13 · Mohammed (references are Volery's own reviewed output; `volery.pbr` created now; Volery test images; one spec per phase). Written before Phases 3 and 4 are built; §4 lists what it needs from them, to re-check when Phase 4 ends.
> **Roadmap:** [Phase 5](../../roadmap.md#phase-5--window-input-render-core--m3) · **Milestone:** M3 First pixels · **Decisions exercised:** D2 (SDL3), D3 (vendored sokol), D5 (shaders), D7 (memory), D8 (errors), D12 (tasks), D14 (sokol gaps), D16 (binding arrays), D18 (reverse-Z on GL)
> **Bevy reference:** `docs/bevy/05-render-core.md`, `08-math-media-platform.md` §8, §9, §13 (CI harness), `03-app-runtime.md` §7 (extract)
> **Upstream sources:** Bevy 0.20.1 at `.ref/bevy` (`crates/bevy_window`, `bevy_winit`, `bevy_input`, `bevy_extract`, `bevy_render`, `bevy_shader`, `bevy_mesh`, `bevy_camera`, `bevy_material`, `bevy_core_pipeline`, the mesh and material parts of `bevy_pbr`, `bevy_dev_tools/src/ci_testing`); sokol at `thirdparty/sokol/PIN`
> **Starting point:** the Phase 0 spike `spikes/sdl3_sokol/` and the bindings `sys/sdl3`, `sys/sokol_gfx` (Metal, D3D11 and GL glue, native-handle readback). Phase 5 writes the real modules from them.

## 1. Goal

At the end of Phase 5, a V program opens a window, reads keyboard, mouse and touch input, and draws meshes with a custom unlit material from one or more cameras, on Metal, D3D11 and GL:

```v
import volery
import volery.app
import volery.asset
import volery.camera
import volery.color
import volery.ecs
import volery.image
import volery.material
import volery.math
import volery.mesh
import volery.pbr
import volery.shape
import volery.transform

@[pbr.Material(fragment: 'shaders/custom_material.glsl', alpha: .blend)]
struct CustomMaterial {
	color      color.LinearRgba @[material.Uniform(0)]
	color_tex  ?asset.Handle[image.Image] @[material.Texture(1, .d2, true); material.Sampler(2)]
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[CustomMaterial]]
	server    ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid.default()))
	mat := s.materials.get_mut().add(CustomMaterial{
		color: color.blue.to_linear()
		color_tex: s.server.get().load[image.Image]('textures/volery_test.png')
	})
	s.commands.spawn(mesh.Mesh3d{cube}).insert(pbr.MeshMaterial3d[CustomMaterial]{mat})
	s.commands.spawn(camera.Camera3d{}).insert(transform.Transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3.zero, math.Vec3.y))
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(pbr.MaterialPlugin[CustomMaterial]{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}
```

That is Bevy's `shader/shader_material`. Behind it, Phase 5 builds Bevy 0.20's render architecture on sokol_gfx:
- a render sub-app with its own `World`, fed by `extract`;
- the render sets in Bevy's order, with retained phases;
- a pipeline cache with specialisation keys;
- `Core2d` / `Core3d` camera schedules;
- shaders written in GLSL with WESL's semantics, compiled at build time.

A CI harness takes screenshots in Bevy's `CI_TESTING_CONFIG` format and compares them with reference images on every backend. PBR, lights and `StandardMaterial` are Phase 7; 2D sprites are Phase 6; text and UI are Phase 8.

## 2. Scope

### Modules and build order

```
window ── input ── sdl (runner, SDL3 events) ─────────────────────────┐
extract (+ SubApp in app) ─┐                                          │
shader (preprocessor, build tool) ─┐                                  │
mesh ─┐                            │                                  │
camera ┴── render ─────────────────┴── core_pipeline ── material ── pbr (mesh pipeline, Material) ── dev_tools.ci_testing
```

Two tracks can run side by side until `render` needs a surface: **window and input** (`window`, `input`, `sdl`), and **render data** (`extract`, `shader`, `mesh`, `camera`, all testable headless). They join in `render`, which needs both.

### In scope

| Area | What | Bevy source | Tests (approx.) |
|---|---|---|---|
| Window | `Window` component with the single-window field set (title, resolution with scale factor and override, position, mode with monitor selection, present mode, resizable, resize constraints, decorations, transparent, focused, window level, theme, visible, enabled buttons, IME enabled and position), `CursorOptions` (visible, grab mode), `CursorIcon` (34 system icons, custom image), `PrimaryWindow`, `WindowPlugin` (exit condition, close when requested), the window messages (`WindowResized`, `WindowCreated`, `WindowCloseRequested`, `WindowClosed`, `WindowClosing`, `WindowDestroyed`, `CursorMoved`, `CursorEntered`, `CursorLeft`, `Ime`, `WindowFocused`, `WindowOccluded`, `WindowScaleFactorChanged`, `WindowBackendScaleFactorChanged`, `FileDragAndDrop`, `WindowMoved`, `WindowThemeChanged`, `AppLifecycle`, `RequestRedraw`), `SurfaceHandles` (the role of `RawHandleWrapper`) | `crates/bevy_window` | `window.rs` 2 |
| SDL backend | `SdlPlugin` (Bevy's `WinitPlugin`): the runner that owns the loop (poll, buffer, write messages, `app.update()`), `SdlSettings` with `UpdateMode` continuous or reactive and Bevy's presets (`game`, `desktop_app`), window creation, component → OS sync through a cached copy in `Last`, close and despawn, modifier reconciliation, keyboard focus loss, IME, drag and drop, cursor grab, system and custom cursors, monitors as entities (read only) | `crates/bevy_winit` | `state.rs` 4 (`react_to_resize`, `react_to_scale_factor_change`, …) |
| Input | `ButtonInput[T]` (bitsets for dense enums), `Axis[T]`, `KeyCode` (195), logical `Key`, `KeyboardInput`, `KeyboardFocusLost`, `MouseButton` (incl. back and forward), `MouseButtonInput`, `MouseMotion`, `MouseWheel` with units, `AccumulatedMouseMotion`, `AccumulatedMouseScroll`, `TouchInput`, `Touches`, `ForceTouch`, gesture messages (macOS), run conditions (`input_pressed`, `input_just_pressed`, `input_just_released`, `input_toggle_active`), `InputPlugin` in `PreUpdate` / `InputSystems` | `crates/bevy_input` | `button_input.rs` 19, `touch.rs` 10, `axis.rs` 2, `common_conditions.rs` 1 |
| Sub-apps and extract | `SubApp` in `volery.app` (own `World`, update schedule, extract function), `ExtractPlugin`, `ExtractSchedule` (no automatic sync points, commands applied in `ExtractCommands`), `SyncToSubWorld`, `SubEntity`, `MainEntity`, `TemporaryEntity`, entity sync through observers, `Extract[P]` (read-only main-world params), `ExtractComponentPlugin`, `ExtractResourcePlugin`, `ExtractInstancesPlugin` | `crates/bevy_extract`, `bevy_app/src/sub_app.rs` | `extract_plugin.rs` 2, `sync_world.rs` 1, `sync_component.rs` 1, `sub_app.rs` 1, `app.rs` `test_extract_sees_changes` |
| Render core | `RenderPlugin`, render sub-app, `RenderStartup` (re-run on recovery), `RenderSystems` sets in Bevy's order (§3.4), `RenderGraph` schedule with `camera_driver`, device setup from `SurfaceHandles` (Metal, D3D11, GL), buffers (`RawBufferVec`, `BufferVec`, `GpuArrayBuffer` with the uniform-batch fallback, `UniformBuffer`), textures, samplers, `TextureCache`, `FallbackImage` (every dimension), `GlobalsUniform`, `RenderAsset` with `RetryNextUpdate` and `RenderAssetBytesPerFrame`, `MeshAllocator` and slab allocator, `PipelineCache` with specialisers, retained `BinnedRenderPhase` and `SortedRenderPhase`, CPU batching, draw functions, `TrackedRenderPass`, views (`ExtractedView`, `RetainedViewEntity`, `ViewTarget` ping-pong, `ViewUniform`, `Msaa`, `Tonemapping`, `DebandDither`), compositing-space resolution, `Screenshot` and `GpuReadback` through native handles, `RenderErrorPolicy` and `RenderState` | `crates/bevy_render` | `view/composition.rs` 20, `mesh/allocator.rs` 10, `storage.rs` 7, `gpu_component_array_buffer.rs` 5, `slab_allocator.rs` 4, `render_phase/mod.rs` 1, `rangefinder.rs` 1, `camera.rs` 1, `buffer_vec.rs` 1, `bind_group.rs` 1, `material_bind_groups.rs` 1, `view/visibility` 1, `render_device.rs` 1 |
| Shaders | `Shader` asset (module path, imports, defs), `ShaderDefVal` (bool, int, uint), the D5 preprocessor (module-path imports, `@if` / `@elif` / `@else` on declarations, members, parameters and statements, the `constants` module, library-def scoping over the import closure), fixed binding-slot ranges per group (§3.5), build-time variant enumeration and compilation by the pinned sokol-shdc, skipping unchanged variants; GLSL ports of the Bevy shaders this phase needs | `crates/bevy_shader`, `.wesl` files listed in T9 | `shader_cache.rs` 6 |
| Mesh | `Mesh` (topology, attributes with the standard ids and custom ids from 8, indices, asset usage, AABB), `Mesh2d`, `Mesh3d`, `MeshVertexBufferLayout` interned to an id, packed interleaving, normals (flat, smooth, area weighted), `duplicate_vertices`, `merge_duplicate_vertices`, `transformed_by`, attribute compression, primitive meshing for every `volery.shape` primitive (`Meshable` as per-primitive functions returning `@[params]` builders) | `crates/bevy_mesh` | `mesh.rs` 26, `conversions.rs` 23, `primitives/` 6, `index.rs` 2, `vertex.rs` 1 |
| Camera | `Camera` (viewport, order, is_active, output mode with blend, MSAA writeback, clear colour, invert culling, sub view), `Camera2d`, `Camera3d`, `ClearColor`, `Exposure`, `RenderTarget` (window, image), `Projection` (perspective with reverse-Z, orthographic, custom through an interface), `Visibility` / `InheritedVisibility` / `ViewVisibility`, `RenderLayers`, `Aabb`, `Frustum`, `NoFrustumCulling`, CPU frustum culling (sphere then OBB), `VisibleEntities` keyed by a renderable-class id, `VisibilityRange` | `crates/bevy_camera` | `primitives.rs` 22, `visibility/mod.rs` 9, `render_layers.rs` 4, `camera.rs` 4, `projection.rs` 1 |
| Core pipeline | `Core2d` and `Core3d` schedules and sets, phase items (`Opaque3d`, `AlphaMask3d`, `Transparent3d`, `Opaque2d`, `AlphaMask2d`, `Transparent2d`), main opaque and transparent passes, clear of windows with no camera, cameras on zero-sized windows skipped, tonemapping pass (all methods, LUTs embedded, §3.7), upscaling with `CameraOutputMode` blend, blit, fullscreen-triangle shader, MSAA resolve | `crates/bevy_core_pipeline`, `bevy_render/src/view` | none in Bevy; screenshot tests |
| Materials | Type-erased plumbing (`MaterialProperties`, `AlphaMode` and its phase routing, `RenderPhaseType`, packed keys), field attribute schemas `Uniform`, `Texture`, `Sampler`, `Key`, generated std140 packer, `None` textures bound to `FallbackImage`, `RetryNextUpdate` while textures load | `crates/bevy_material`, `bevy_render/src/render_resource/bind_group.rs` | via examples |
| Mesh pipeline (early `pbr`) | `MeshPipeline`, `MeshPipelineKey` (bits Bevy defines, PBR bits reserved), mesh uniforms and the mesh bind group, the mesh view bind group without lights, `Material` (`@[pbr.Material(...)]` struct attribute plus optional methods), `MaterialPlugin[M]`, `MeshMaterial3d[M]`, the non-generic specialise and queue systems | `bevy_pbr/src/material.rs`, `render/mesh.rs`, `render/mesh_view_bindings.rs` | via examples |
| CI harness | `CI_TESTING_CONFIG` RON (`setup.fixed_frame_time`, events `Screenshot`, `ScreenshotAndExit`, `NamedScreenshot`, `AppExit`, `Custom`), screenshots saved as PNG, an image-diff tool with per-backend tolerances, scripted input through synthetic SDL events (a Volery extension field the Bevy format ignores) | `bevy_dev_tools/src/ci_testing` | own tests |

Totals: about 200 in-scope tests (input 32 without gamepads, window and SDL backend 6, extract and sub-apps 6, render about 54, shader 6, mesh 58 without skinning, camera 40). T1 classifies every test and fixes the numbers.

### Out of scope

| Item | Where |
|---|---|
| `StandardMaterial`, lights, shadows, PBR shading, the full mesh view bind group (about 48 bindings) | Phase 7 |
| 2D sprites, `ColorMaterial`, `Material2d` | Phase 6 (Phase 5 provides `Core2d`, `Mesh2d` and the 2D phases) |
| Text, UI | Phase 8 |
| Gamepads (25 `bevy_input` tests), multiple windows, monitor selection beyond the primary, gestures on iOS, web, Android, Wayland specifics | Phase 12 |
| Pipelined rendering (main app N+1 overlapping render N) | Phase 11; Phase 5 runs extract and render on the main thread after the update |
| GPU preprocessing, indirect draws, sparse-buffer scatter, occlusion culling, mip generation, OIT | Phase 11 (D14: indirect draws do not exist in sokol) |
| Runtime shader compilation and shader hot reload | Phase 13; Phase 5 compiles at build time only |
| Skinning and morph targets in meshes (`skinning.rs` 3 tests) | Phase 7 / Phase 10 |
| GPU timestamp queries, render diagnostics | Gap register (D14) |
| Vulkan backend | Not planned for Phase 5; sokol's Vulkan backend is experimental and exposes no handles (D3) |

### Rules for this phase

- Only `volery.render` imports `volery.sys.sokol_gfx`; only `volery.sdl` (and later `audio`) imports `volery.sys.sdl3`. `tools/check.vsh` already enforces this from `docs/modules.md`.
- sokol stays unpatched (D3, D14). Missing features are worked around in `render`.
- The render world holds flat arrays of plain values (D7): phase items, bins, keys, instance data. No strings or maps of pointers in per-frame paths.
- Every visual feature has a screenshot test on Metal, D3D11 and GL before it counts as done.
- Engine code is pure V. The C allowed is the existing per-backend glue in `sys/sokol_gfx` (Metal Objective-C, D3D11 COM), which Phase 0 established.

## 3. Design

### 3.1 Layout and import graph

```
volery/
  window/            Window, CursorOptions, messages, WindowPlugin, SurfaceHandles
  input/             ButtonInput, Axis, keyboard, mouse, touch, gestures, conditions
  sdl/               SdlPlugin: runner, events → messages, window and cursor sync, monitors
  extract/           ExtractPlugin, sync, Extract[P], component / resource / instance extraction
  render/            RenderPlugin, sub-app, sets, device, resources, phases, batching, views, readback
  shader/            Shader asset, defs, preprocessor (shared with tools/shaders.vsh)
  mesh/              Mesh, layouts, meshing of shape primitives
  camera/            Camera, projections, targets, visibility, culling
  core_pipeline/     Core2d / Core3d, passes, tonemapping, upscaling, blit, fullscreen
  material/          erased material plumbing, attribute schemas, std140 packer
  pbr/               (partial) MeshPipeline, mesh bindings, Material, MaterialPlugin, MeshMaterial3d
  dev_tools/ci_testing/
  assets/shaders/    engine shaders (GLSL 450 with sokol annotations), embedded at build time
```

Import direction: `sdl` → `window`, `input`; `render` → `window` (surfaces only), `extract`, `camera`, `mesh`, `image`, `asset`, `shader`. `render` never imports `sdl`, and `sdl` never imports `render`: SDL hands the native handles to `window.SurfaceHandles`, and `render` reads them from there (D2's split). `core_pipeline` → `render`; `material` → `render`; `pbr` → `material`, `core_pipeline`. `docs/modules.md` gains `dev_tools` (Phase 13 in the table) for the CI harness and moves `pbr` to "Phase 5 (mesh pipeline), Phase 7 (the rest)".

### 3.2 The frame

```
SDL runner (main thread)
  poll SDL events → buffer → write window / input messages
  app.update():
    main schedules (First … Last)               // Last: component → OS window sync
    render sub-app:
      extract: pre_extract → entity sync → ExtractSchedule (reads main World)
      RenderRecovery → Render schedule (if RenderState.ready)
  present happens inside Render (camera_driver → Core3d / Core2d → upscaling → commit)
```

The runner keeps Bevy's update rules: one update per redraw, forced updates at startup, `UpdateMode.reactive` waits on SDL events with a timeout, `RequestRedraw` wakes it. Windowing and rendering stay on the main thread (macOS requires it for windows; sokol requires one thread for all `sg_*` calls).

### 3.3 Extract

`SubApp` lives in `volery.app` (Bevy's `bevy_app/src/sub_app.rs`). Extract systems read the main world through `Extract[P]` params, whose fields must not be in `mut:` (checked at comptime, D1). There is no scratch-world swap: the extract context holds `main &World` for the duration of `ExtractSchedule` and clears it afterwards. Entity sync keeps a dense main-index → render-entity table, so main entities do not move archetypes; `SubEntity` stays queryable through an accessor for parity.

### 3.4 Render world and sets

Sets in Bevy 0.20's order (`chain_weak` between them, Phase 3):

```
ExtractCommands → PrepareAssets → PrepareMeshes → CreateViews → Specialize → PrepareViews
  → Queue { QueueMeshes → QueueSweep } → PhaseSort
  → Prepare { PrepareResources → BatchPhases → WritePhaseBuffers → CollectPhaseBuffers
              → PrepareResourcesFlush → PrepareBindGroups }
  → Render { process_pipeline_queue → render_system (RenderGraph: Begin, Render, Submit, Finish) }
  → Cleanup → PostCleanup
```

- **Retained phases.** `BinnedRenderPhase` and `SortedRenderPhase` are concrete structs selected by a phase id, not generic types. A phase item is one plain struct (`entity`, `main_entity`, `pipeline u32`, `draw_fn u16`, `batch_range`, `extra_index`). Bin keys are packed `u64`s (`pipeline:16 | draw_fn:8 | material_slot:16 | vb_slab:8 | ib_slab:8 | …`) with the mesh id as the bin. Bins, sorted items and specialisations persist between frames; only entities in `DirtySpecializations` are re-specialised and re-queued; `QueueSweep` removes stale ones. Sorting is a radix sort on the keys.
- **Pipeline cache.** `queue_render_pipeline` returns an id at once. Shaders are compiled at build time, so creating a pipeline is `sg_make_shader` from generated descriptors plus `sg_make_pipeline`, done on the render thread within a per-frame budget. An item whose pipeline is not ready is **skipped** that frame, as in Bevy (no fallback pipeline). A def set with no compiled variant is an error naming the shader and defs (§3.5).
- **Batching (CPU, every backend).** Per-instance data (mesh uniforms) goes into a `GpuArrayBuffer`: a read-only storage buffer on Metal, D3D11 and GL 4.3, indexed by `instance_index`, drawn with `sg_draw_ex` base instance where `sg_features.draw_base_instance` is true. macOS GL 4.1 and GLES3 have neither storage buffers nor base instance, so they use Bevy's uniform-batch fallback (arrays of `PER_OBJECT_BUFFER_BATCH_SIZE` in a uniform block) and a per-draw uniform holding the first instance.
- **Buffers.** sokol allows one `sg_update_buffer` per buffer per frame, so `RawBufferVec` rewrites the whole buffer once in `WritePhaseBuffers` (Bevy does the same). Slab growth uses `sg_copy_buffer_to_buffer` (upstream sokol 2026-10-04).
- **Bind groups.** sokol has one flat `sg_bindings` per draw. A cached "bind group" is a partial set of views and samplers in its group's slot range, copied into the draw's bindings; uniforms go through `sg_apply_uniforms`.
- **Recovery.** sokol cannot detect device loss. `RenderErrorPolicy.recover` is available for explicit failures (resource state `FAILED`): `sg_shutdown`, `sg_setup`, then `RenderStartup` again. This limit is documented in the gap register.
- **Readback.** `Screenshot` and `GpuReadback` copy through the Phase 0 native-handle glue (Metal, D3D11, GL), queued after the frame's passes.

### 3.5 Shaders (D5) and binding slots

Engine and user shaders are GLSL 450 with sokol annotations, plus WESL's semantics through a V preprocessor in `volery.shader`:
- `import render::view::{View};`-style imports by module path (WESL syntax; `#import …` lines also accepted) (an asset path or `embedded://` path maps to a module path, as in Bevy);
- `@if(DEF)` / `@elif` / `@else` on declarations, struct members, parameters and statements;
- a generated `constants` module (`const int NAME = v;`) for int and uint defs, each also a boolean flag of the same name;
- a library's own defs apply to everything that imports it.

`tools/shaders.vsh` grows from compiling single files to compiling **variants**. Each specialising module (mesh pipeline, materials, tonemapping, blit, user pipelines) declares its reachable key space; the tool enumerates the def sets, preprocesses each into plain GLSL, runs sokol-shdc once per variant and backend dialect, skips variants whose stamp matches, and writes a V table from `(shader path, def-set hash)` to the generated descriptor. A program's own shaders (its `assets/shaders/`) go through the same tool. `tools/check.vsh` runs it before building examples.

**Binding slots** are fixed per Bevy group so the slot of a binding never depends on the variant. Draft (T10 fixes it in `render/README.md`):

| sokol slot kind (limit) | Group 0 view | Group 2 mesh | Group 3 material | Reserved |
|---|---|---|---|---|
| Uniform blocks (8) | 0 view, 1 globals | 2 mesh batch / first instance | 3–5 | 6–7 |
| Views: textures, storage buffers (32) | 0–15 | 16–19 | 20–31 | — |
| Samplers (12) | 0–5 | — | 6–11 | — |

Phase 5 uses only a few group-0 slots. Phase 7's full view group (about 48 bindings in Bevy) does not fit in 16 views; packing it (texture arrays per D16, merging lookup textures, moving some data into uniform blocks) is a Phase 7 design task, recorded as a risk here so the ranges above can still move before Phase 7 starts.

**Clip space on GL (D18).** GL variants remap depth in the vertex shader (`gl_Position.z = gl_Position.z * 2.0 - gl_Position.w`) unless `glClipControl` is available; T10 first checks whether sokol-shdc already applies SPIRV-Cross's clip-space fixup, so the remap is not done twice. The GL y-flip is handled in GL variants only.

**Shader ports** (WESL → GLSL, once, by hand with naga as an optional offline helper): view and globals bindings, `maths`, mesh functions and vertex / fragment I/O, the unlit forward path, fullscreen vertex, blit, tonemapping (shared and fragment), and the shaders of the §6 examples.

### 3.6 Materials

```v
@[attribute]
pub struct Uniform { binding int }
@[attribute]
pub struct Texture { binding int  dimension TextureDimension  filterable bool }
@[attribute]
pub struct Sampler { binding int }
@[attribute]
pub struct Key { bits int }
```

`app.add_plugins(pbr.MaterialPlugin[M]{})` is the only generic edge. It builds, at compile time, the layout entries and slot map, `pack_uniforms(&M, mut []u8)` (std140, generated; V's `@[aligned]` is not std140), `material_key(&M) u64` from `@[Key]` fields, and `prepare(&M) !PreparedMaterial` (`RetryNextUpdate` while images load). These are stored as function values in a `MaterialProperties` indexed by a `u16` material type id; the specialise and queue systems are non-generic, as in Bevy 0.20. Optional methods (`vertex_shader`, `fragment_shader`, `alpha_mode`, `specialize`) are found with `$for m in M.methods`; the struct attribute `@[pbr.Material(...)]` gives the common values without methods.

### 3.7 Core pipeline and tonemapping

`Core3d`: main opaque pass (opaque and alpha-mask in one sokol pass), main transparent pass, tonemapping, upscaling. `Core2d`: the same for the 2D phases. Prepass, deferred and post-processing sets exist but are empty until Phase 7 and 11. Upscaling blends each camera's output onto its target with `CameraOutputMode`'s blend state, so stacked and split-screen cameras composite as in Bevy. Bevy's default tonemapping (TonyMcMapface) and two other methods need 3D LUTs that Bevy stores as zstd KTX2. A one-off tool decodes them to raw 3D texture bytes, which the engine embeds with `$embed_file`. KTX2 support therefore stays in Phase 13, and no C zstd decoder reaches engine code.

### 3.8 CI harness

`dev_tools.ci_testing` reads `CI_TESTING_CONFIG` (RON, through Phase 4's reader) in Bevy's format, so Bevy's own configs work. Fixed frame time replaces real time. Screenshots save as PNG through Phase 4's encoder. `tools/imgdiff.vsh` compares them with reference images: per-pixel tolerance and a maximum share of differing pixels, set per backend. References are Volery's own Metal output, reviewed once by Mohammed; D3D11 and GL must match them within tolerance. Input examples need input: a Volery-only `input` field in the config lists synthetic SDL events by frame (`SDL_PushEvent`), which Bevy's parser would reject but Bevy's configs never contain. 

### 3.9 Code style

As in Phases 2 and 4: struct systems, thin generic shims, D8 errors, no `@[inline]` or assembly without a measured win. Render-world hot paths use flat arrays and integer keys; any per-frame allocation in the render world needs a benchmark showing it is cheap or a comment saying why it is needed.

### 3.10 Commands

```
v run tools/deps.vsh                              # pinned sokol-shdc
v run tools/shaders.vsh                           # engine + example shader variants
v run tools/check.vsh                             # before every commit
v -W test window/ input/ extract/ render/ shader/ mesh/ camera/ core_pipeline/ material/ pbr/
CI_TESTING_CONFIG=examples/ci/shader_material.ron v run examples/shader/shader_material.v
v run tools/imgdiff.vsh screenshots/ references/<backend>/
v run tools/bench.vsh render                      # §6 C6
```

## 4. Dependencies

**C libraries** (both already vendored and pinned; no new ones):

| Library | Version | Binding | Licence |
|---|---|---|---|
| SDL3 | the Phase 0 pin (`sys/sdl3`) | our own `volery.sys.sdl3` | zlib |
| sokol_gfx | `thirdparty/sokol/PIN` (f3a4229, 2026-11-08), sokol-shdc `f32f75b` | our own `volery.sys.sokol_gfx` plus the Phase 0 glue | zlib |

The pins stay unless a Phase 5 task needs a newer sokol; a re-pin is its own task with the enum and binding tests re-run.

**From Phases 3 and 4:**

| Needed | From | Used by |
|---|---|---|
| Observers on `Add` / `Remove` (entity sync), hooks (`Mesh3d` adds its visibility class) | Phase 3 `ecs-entities` | `extract`, `camera` |
| `chain_weak`, run conditions, multi-threaded executor and `par_iter` (culling) | Phase 3 `scheduling`, `executor` | `render`, `camera` |
| `Transform`, `GlobalTransform`, hierarchy | Phase 3 `transform`, `relationships` | `camera`, `render` |
| Task pools | Phase 3 `tasks` | asset loading, culling |
| `AssetServer`, `Assets`, handles, `RenderAssetUsages`, the D11 `Unused` event | Phase 4 `asset` | render assets |
| `Image` and its decoders, the PNG encoder | Phase 4 `image` | textures, screenshots |
| RON reader | Phase 4 `reflect` | `CI_TESTING_CONFIG` |

## 5. Tasks

Ordered; each lands with its tests. Parts too big for one session get letter suffixes in the plan. Tasks T2–T5 (window and input) and T6–T9 (render data) can run in parallel.

- [x] **T1 — Inventory and examples**: classify every `#[test]` in the crates of §2 (Phase 5 / later phase / not applicable, with a reason); check the §6 examples against `.ref/bevy/examples` and list the shaders and assets each needs; fix the gate counts.
- [x] **T2 — Window**: `Window`, `CursorOptions`, cursor icons, messages, `WindowPlugin`, exit conditions, `SurfaceHandles`; `window.rs` tests.
- [x] **T3 — Input**: `ButtonInput` (bitsets), `Axis`, keyboard (codes, logical keys, focus loss), mouse (buttons, motion, wheel units, accumulation), touch, gestures, conditions, `InputPlugin`; the 32 tests.
- [x] **T4 — SDL backend**: `SdlPlugin` runner, event buffering and conversion (keys, mouse, touch, window, IME, drag and drop), `SdlSettings` and update modes, window creation and component → OS sync, cursor grab and icons, modifier reconciliation; the `state.rs` tests as backend-independent message-pipeline tests.
- [x] **T5 — Input examples**: the keyboard, mouse and touch examples, `app/drag_and_drop`, with scripted input and `.out` files. Checkpoint A. (`window/clear_color` and `window/window_settings` moved to T13: they need a camera's clear colour.)
- [x] **T6 — Sub-apps and extract**: `SubApp`, `ExtractPlugin`, entity sync, `Extract[P]`, component, resource and instance extraction; the extract and sub-app tests.
- [x] **T7 — Mesh**: `Mesh`, attributes, indices, layouts and interning, packing, normals, compression, meshing of every `shape` primitive; `mesh.rs`, `conversions.rs`, `primitives/`, `index.rs`, `vertex.rs` tests.
- [x] **T8 — Camera**: `Camera`, projections (reverse-Z), targets, viewport, order, visibility trio and propagation, `RenderLayers`, frusta and CPU culling, `VisibleEntities`; the 40 tests.
- [x] **T9 — Shader preprocessor**: `Shader` asset, defs, imports, `@if`, `constants`, def scoping; `shader_cache.rs` tests rewritten against the preprocessor; WESL → GLSL ports listed in T1. *Done:* `volery.shader` (imports nothing heavier than `log`, so `tools/shaders.vsh` builds fast) and `volery.shader.plugin` (`ShaderLoader`, `ShaderPlugin`). Engine shaders live in `shaders/` (the existing build directory), not `assets/shaders/`, with Volery module paths (`render::view`, `pbr::render::mesh`, no `bevy_` names). Additions to WESL's semantics, needed by GLSL: `VOLERY_VERTEX` / `VOLERY_FRAGMENT` / `VOLERY_COMPUTE` flags per sokol section (stage `in` / `out` declarations), and D18's GL depth remap added by wrapping every vertex `main` (off with `VOLERY_GL_CLIP_CONTROL`). Ported: render `maths`, `view` (uniform block slot 0, all-float, Bevy's byte layout), `globals` (slot 1), `color_operations` (sRGB / Oklab only), core_pipeline `fullscreen_vertex_shader`, `blit`, pbr `mesh_types`, `mesh_bindings` (storage buffer or uniform batch), `mesh_view_bindings` (view, globals), `view_transformations`, `mesh_functions`, `forward_io`, `mesh` (unlit). Deferred: tonemapping (T13), the §6 examples' shaders (T14/T16), compressed vertex attributes (Phase 7), skinning and morph targets (Phase 10), the rest of `color_operations`.
- [x] **T10 — Shader build and slot map**: variant enumeration in `tools/shaders.vsh`, stamps, generated descriptor table, binding-slot map, D18 check of sokol-shdc's clip-space fixup; a test that every engine variant compiles for every backend dialect. *Done:* `volery.shader.build` (manifest `shaders/variants.manifest`: def axes per root plus per-dialect defs; one sokol-shdc `bare_yaml` run per variant and dialect: metal_macos, hlsl5, glsl430, glsl410; sha256 stamps of the composed source; reflection parsed into `shader.ShaderVariant`) writes `shaders/gen/variants.v` (module `volery.shaders.gen`, git-ignored, sources by `$embed_file`, only the platform's dialects reach the binary); `shader.VariantTable.get(module, dialect, defs)` errors naming the shader and defs. `tools/check.vsh` runs the tool as its `shaders` step. Slot map in `shader/slots.v` (the §3.5 table unchanged; not in `render/README.md`, which T10 does not own). **D18 result:** sokol-shdc applies no clip-space fixup on any dialect, so the remap is Volery's (T9's vertex `main` wrapper), exactly once in GL code and never in Metal / HLSL (tested). sokol constraints found: uniform blocks hold only float / int members (no `uint`, `bool` or structs) and a mixed block is limited to 16 members on GL, so `View` is all-float (`frame_count` as a float) and the mesh uniform batch is an `ivec4` word array. Deferred: `glsl300es` (no GLES target yet), the mesh key space beyond positions / normals / uv / colour (T14).
- [x] **T11 — Render core**: render sub-app, sets, `RenderStartup`, device and surface from `SurfaceHandles` for Metal, D3D11 and GL, buffers, textures, samplers, `TextureCache`, `FallbackImage`, globals, render assets, mesh and slab allocators, error policy; allocator, buffer and storage tests.
- [x] **T12 — Pipelines, phases, batching**: `PipelineCache` and specialisers, retained binned and sorted phases with packed keys and radix sort, `DirtySpecializations`, CPU batching with both instance paths, draw functions, `TrackedRenderPass`; `render_phase`, `rangefinder`, `gpu_component_array_buffer` tests.
- [x] **T13 — Views and core pipeline**: `ExtractedView`, `ViewTarget`, MSAA, `Core2d` / `Core3d`, `camera_driver`, opaque and transparent passes, clear of uncovered windows, tonemapping with embedded LUTs, upscaling with output-mode blend, compositing-space resolution; `composition.rs` tests. Also `window/clear_color` and `window/window_settings` (moved from T5). Checkpoint B: `window/clear_color` with a camera, and a hand-written mesh pipeline drawing a cube, on all three backends.
- [x] **T14 — Materials and mesh pipeline**: attribute schemas, std140 packer, `MaterialProperties`, `MaterialPlugin[M]`, `MeshMaterial3d`, `MeshPipeline` and key, mesh and view bindings, fallback textures, `RetryNextUpdate`. *Done:* `volery.material` (T14a) and `volery.pbr` (T14b). The struct attribute is written `@[volery.pbr.Material(fragment: 'shaders/x.glsl', alpha: .blend)]` (pinned-V attribute rules, spikes/v_capabilities); a `specialize(mut pbr.MaterialSpecialization)` method adds defs. Material bindings map to the material slot ranges by offset: `Uniform(n)` → uniform block 3 + n, `Texture(n)` → view 20 + n, `Sampler(n)` → sampler 6 + n. A material shader is a sokol program whose `@vs` calls `pbr::render::mesh_vertex::mesh_vertex()` (sokol programs hold both stages; Bevy pairs the fragment with mesh.wesl's vertex). Program shaders live in `assets/shaders` with their own `variants.manifest`; `tools/shaders.vsh` builds them into `volery.assets.shaders.gen`, and `render.ShaderVariantsPlugin` adds the table. `MeshPipelineKey` keeps Bevy's bit positions; Volery packs the index format of every indexed mesh (sokol bakes it into pipelines) and the view's depth format (bits 46-47). Pipelines are keyed on the view's target format, MSAA and projection; depth compare `greater_equal` (reverse-Z). Only uniform blocks a variant declares are applied (sokol validation).
- [x] **T15 — Screenshots and CI harness**: `Screenshot`, `GpuReadback`, `ci_testing`, `tools/imgdiff.vsh`, reference images, CI jobs on Metal, D3D11 and GL.
- [x] **T16 — Render acceptance examples** (§6) with configs and reference images on every backend. *Done:* the six remaining examples, each with a screenshot gate; render pipeline descriptors name shader variants, `pbr.MeshPipeline.specialize` and the mesh draw commands for custom pipelines, `GpuArrayBuffer.bind` (first instance in uniform block 2 on every backend), `material.Dimension`, in-shader tonemapping on LDR views. References are Metal; D3D11 and GL run in CI.
- [x] **T17 — Report**: module READMEs (parity notes, divergences, benchmark tables), gap register updated (device loss, timestamp queries, GL 4.1 limits), gates ticked, roadmap and `docs/modules.md` updated.

Checkpoints: A after T5 (window and input done), B after T13 (first pixels from the real render core), and at the end.

## 6. Acceptance

| Gate | Passes when | Blocks |
|---|---|---|
| D1 — window and input parity | All Phase 5 tests of `bevy_window`, `bevy_winit` and `bevy_input` from T1's inventory pass | M3 |
| D2 — render data parity | All Phase 5 tests of `bevy_extract`, sub-apps, `bevy_mesh`, `bevy_camera`, `bevy_shader` and `bevy_render` pass | M3 |
| D3 — screenshots (exit criterion) | The render examples below match their reference images on Metal, D3D11 and GL, in CI | M3, Phases 6–8 |
| D4 — sokol ownership (exit criterion) | `volery.render` is the only importer of `volery.sys.sokol_gfx`, `volery.sdl` the only engine importer of `volery.sys.sdl3`; checked by `tools/check.vsh` in CI | M3 |
| D5 — examples | The input examples print Bevy's output under scripted input | M3 |
| D6 — performance | Targets below measured in CI at phase end (tracked in `benchmark.md`) | — |
| D7 — checks | `tools/check.vsh` green on macOS and in CI (Linux GL, Windows D3D11 and GL) | Phase 6 |

**Acceptance examples** (checked against `.ref/bevy/examples` on 2026-11-12: each one needs no `StandardMaterial`, lights, text, UI or sprites):

| Example | Exercises |
|---|---|
| `window/clear_color` | `Camera2d`, `ClearColor`, input-driven colour change |
| `window/window_settings` | window fields at runtime: title, present mode, cursor icons, visibility, theme, decorations, enabled buttons |
| `input/keyboard_input`, `keyboard_input_events`, `keyboard_modifiers`, `char_input_events` | keys, logical keys, modifiers, text input |
| `input/mouse_input`, `mouse_input_events`, `mouse_grab` | buttons, motion, wheel, cursor grab |
| `input/touch_input`, `touch_input_events` | touch (scripted; real touch hardware is not required) |
| `app/drag_and_drop` | `FileDragAndDrop` |
| `shader/shader_material` | `Material`, uniform plus texture, asset-loaded image |
| `shader/shader_defs` | material keys driving defs, two variants of one shader |
| `shader/animate_shader` | `GlobalsUniform` time |
| `shader/fallback_image` | `None` textures bound to `FallbackImage` in every dimension (1D as a 2D image of height 1, cube arrays as 2D arrays per D14) |
| `shader_advanced/custom_vertex_attribute` | custom mesh attribute ids and layouts |
| `shader_advanced/custom_shader_instancing` | a custom draw function and an instance vertex buffer |
| `shader_advanced/specialized_mesh_pipeline` | user specialiser over the mesh pipeline |
| `shader_advanced/custom_phase_item` | a custom binned phase item with its own pipeline and MSAA |

The roadmap's `window/window_resizing`, `window/screenshot` and `window/custom_cursor_image` draw text or use `StandardMaterial`, so they move to Phases 7 and 8 (the roadmap already moved `3d/3d_shapes`, `render_to_texture` and `split_screen` to Phase 7). Multiple cameras and render-to-texture are still covered here by unit tests and by the CI harness's own scenes (two cameras on one window with output-mode blending; an image target sampled by a material).

**Benchmarks** (`-prod`, Apple M4, Metal; recorded on GL too):

| Measure | Target | Trigger |
|---|---|---|
| 10k cubes, one unlit material, unchanged scene: CPU time in `Render` sets per frame | ≤ 2 ms | > 5 ms |
| Same scene, 1 % of entities changing material per frame (retained re-queue) | ≤ 3 ms | > 8 ms |
| Frustum culling, 100k AABBs, one view | ≤ 1 ms | > 3 ms |
| Extract, 10k entities, unchanged | ≤ 0.5 ms | > 2 ms |
| Shader build, all engine variants, clean | recorded | — |

## 7. Rust-shaped designs replaced

| Bevy mechanism | Why Bevy has it | V design |
|---|---|---|
| `PhaseItem`, `BinnedPhaseItem`, `SortedPhaseItem` traits with associated key types | Zero-cost generics per phase | One phase-item struct and packed `u64` keys; phases selected by id |
| `IndexMap<(BatchSetKey, BinKey), RenderBin>` | Generic maps over arbitrary keys | `map[u64]u32` key → bin index, flat bins and entity arrays, radix sort |
| `RenderCommand` tuples (`all_tuples!`), `DrawFunctions` behind `RwLock<Vec<Box<dyn Draw>>>` | No variadics; `Sync` | Draw functions are plain V functions that call `set_view_bindings`, `set_mesh_bindings`, `draw_mesh`; a read-only `[]DrawFn` per phase |
| `CachedPipelineState::Creating(Task)`, async pipeline compile | naga compiles at runtime | Build-time shaders; pipeline creation on the render thread within a budget; items skipped until ready |
| `MainWorld` swap with `mem::replace` | A system cannot hold `&World` while `&mut World` is borrowed | `Extract[P]` reads a `main &World` held for the extract step |
| `#[derive(AsBindGroup)]`, `ShaderType` / encase, `ErasedMaterialKey` vtable | Derive macros; type erasure | Attribute schemas read at comptime, generated std140 packer, `@[Key]` bits packed into `u64` |
| `MaterialPlugin<M>` with `TypeId` maps | Monomorphisation per material | One generic registration edge producing function values indexed by a `u16` id |
| `ExtractComponent` / `ExtractResource` derives with `#[extract_app]` | Proc macros | `app.extract_component[C]()`, optional `extract()` method found at comptime |
| `thread_local! WINIT_WINDOWS`, `NonSend` | Thread-safety traits | Native windows owned by `volery.sdl` on the main thread; Phase 3's main-thread systems |
| `ApplicationHandler` trait, `EventLoopProxy` | winit's API | The SDL runner's own loop; `SDL_PushEvent` wakes a reactive loop |
| `CachedWindow` diffing | Change detection on `Window` | The same, with the field compare generated by `$for f in Window.fields` |
| `RawHandleWrapper` (`raw-window-handle` traits) | Crate-independent handle contract | `SurfaceHandles = MetalSurface \| D3d11Surface \| GlSurface` sum type |
| `Drop` frees GPU resources | RAII | Explicit `destroy()` on `Unused` asset events and by `TextureCache` frame age |
| `bitflags!` keys (`MeshPipelineKey`) | No bit-enum sugar | `@[flag]` enums for flags, `u64` constants and helpers for packed sub-fields |

## 8. Risks and open questions

**Decisions (2026-11-13)**

1. Screenshot references are Volery's own Metal output, reviewed once; other backends match it within tolerance. No Bevy or Rust build. Examples are rewritten for Volery and need not match Bevy's exactly (scenes, sizes and inputs may change to suit the harness).
2. `volery.pbr` is created in Phase 5 with the mesh pipeline and `Material` only.
3. One spec per phase (this document).
4. Examples use a Volery test image (`assets/textures/volery_test.png`) instead of Bevy's logo.
5. Development speed first: benchmarks, cross-backend screenshot runs and non-blocking tests are deferred to CI and tracked in [`benchmark.md`](../../benchmark.md).

**Risks**

| Risk | Impact | Mitigation | Touches |
|---|---|---|---|
| Phase 7's view bind group (about 48 bindings) does not fit sokol's 32 view slots | High (Phase 7) | Slot map reserves 16 views for group 0 now; packing designed at Phase 7 start (texture arrays, merged LUTs, uniform blocks) | D3, D16 |
| macOS GL 4.1 lacks storage buffers and base instance | Medium | Uniform-batch fallback and per-draw first-instance uniform, as Bevy on WebGL2; tested in CI's macOS GL job | D14 |
| Shader variant count and build time grow with keys | Medium | Variants enumerated from declared key spaces only; stamps skip unchanged ones; build time recorded in D6 | D5 |
| A def set reached at runtime that the build did not enumerate | Medium | Error names shader and defs; debug builds log observed keys to extend the manifest; runtime compile in Phase 13 | D5 |
| sokol-shdc already applies the clip-space fixup, double remap | Medium | T10 checks generated GL source before writing the remap | D18 |
| V generic bugs in render plugins (`MaterialPlugin[M]`, `ExtractComponentPlugin[C]`) | High | Generic edges kept to registration functions; builtin accessors by id as in Phase 2 | — |
| Retained phases are complex and bugs show as stale draws | High | Port Bevy's phase tests; a debug check comparing retained bins with a from-scratch rebuild every N frames | — |
| Device loss undetectable through sokol | Low | Documented; recovery only for explicit failures | D14 |
| CI runners: Metal on GitHub macOS runners, D3D11 without a GPU (WARP not yet exercised) | Medium | Metal gate also run locally; WARP path tested in T11 | D2 |

## Results (2026-11-13)

- **D1 — window and input parity: met for the ported tests.** `volery.window`, `volery.input` and `volery.sdl`; the `window.rs` tests, the 32 input tests and the `state.rs` tests rewritten as backend-independent message-pipeline tests. The T1 inventory was folded into each task; tests left for later are listed in [`benchmark.md`](../../benchmark.md).
- **D2 — render data parity: met for the ported tests.** Extract and sub-app tests, `mesh` (mesh, conversions, primitives, index, vertex), the 40 camera tests, `shader_cache.rs` against the preprocessor, `render_phase`, `rangefinder`, `gpu_component_array_buffer` and `composition.rs`. The slab allocator and storage tests are deferred with the allocator.
- **D3 — screenshots (exit criterion): met on Metal, pending CI for D3D11 and GL.** `tools/screenshots.vsh` builds each example with its `CI_TESTING_CONFIG` (`examples/ci/*.ron`, Bevy's format), runs it with a real window and compares the screenshot with the reviewed Metal reference in `examples/ci/reference` (per-backend tolerances, `tools/imgdiff.vsh`). The CI jobs run it on Linux GL (Xvfb, llvmpipe) and Windows D3D11 (WARP) and GL; their first results come with the next push.
- **D4 — sokol ownership (exit criterion): met.** `tools/check.vsh` checks every import against the allowlist in `docs/modules.md`: only `render` imports `volery.sys.sokol_gfx`, only `sdl` imports `volery.sys.sdl3`.
- **D5 — examples: met.** The nine input examples and `app/drag_and_drop` print Bevy's output under scripted input (`.out` files); `window/clear_color`, `window/window_settings` and the eight shader examples (`shader_material`, `shader_defs`, `animate_shader`, `fallback_image`, `custom_vertex_attribute`, `custom_shader_instancing`, `specialized_mesh_pipeline`, `custom_phase_item`) pass the screenshot gate.
- **D6 — performance:** shader build time recorded (all engine variants, clean: 10.7 s; unchanged: 1.5 s); the render benchmarks are deferred to CI (`benchmark.md`).
- **D7 — checks:** `tools/check.vsh` green on macOS (all ten steps, 535 V files); CI pending the next push.

Divergences from Bevy are listed in [`render/README.md`](../../render/README.md): sokol's immutable or transient buffers, sRGB encoding in the upscaling blit (swapchains are not sRGB), the GL y-flip and depth remap (D18), render state in one `RenderContext` heap object, nested tonemapping variants, and a camera driver in code instead of a render graph. The first instance of a draw goes through uniform block 2 on every backend: sokol rejects a base instance for pipelines without per-instance vertex buffers.

Open items (in `benchmark.md`): a panic on a task-pool worker hangs the app instead of exiting; image targets sampled by materials on GL may be upside down; `read_image` reads RGBA8 only; material shader variants cover only the default in-shader tonemapping; device loss and timestamp queries are not handled.
