# 05 — Render core: Bevy 0.20.1 reference for Volery

> Scope: `bevy_render`, `bevy_extract` (render use only), `bevy_shader`, `bevy_material` (plus `Material` in `bevy_pbr` and `AsBindGroup` in `bevy_render`), `bevy_camera`, `bevy_core_pipeline`, `bevy_mesh`, `bevy_shape`.
> Source: `.ref/bevy` at tag `v0.20.1` (commit `a0577b5`, 2026-10-28). Paths are `crates/<crate>/src/...:line` unless they say otherwise.
> `_release-content/` notes cited below describe changes that are already in the v0.20.1 code (checked against the code). They are not post-0.20 changes.
> V checks ran in `/tmp/volery-vcheck-render/` with `V 0.5.2 c300164`. Claims marked **(unverified)** were not checked against code or docs.

## 0. Summary

1. **Rendering in 0.20 is retained and incremental, not rebuilt each frame.** Bins persist between frames (`render_phase/mod.rs:109`, `cached_entity_bin_keys`). Sorted phases have `add_retained` and `add_transient` (`render_phase/mod.rs:1923,1930`). Only entities listed in `DirtySpecializations` are re-specialised and re-queued (`bevy_render/src/camera.rs:838`). Volery's render core should be retained from the start. Adding it later would mean rewriting the core.
2. **The render graph is now a set of schedules.** `render_system` runs the `RenderGraph` schedule (`renderer/mod.rs:48,82`). Its `camera_driver` system runs each camera's schedule (`Core3d` or `Core2d`, from `CameraRenderGraph`) in `SortedCameras` order (`bevy_core_pipeline/src/schedule.rs:136`). Pass "nodes" are ordinary systems that take `ViewQuery` and `RenderContext` parameters. This maps directly onto a V ECS.
3. **All shaders are WESL.** naga_oil and GLSL are gone (`_release-content/migration-guides/shaders_use_wesl.md`). The tree has 163 `.wesl` files, 0 `.wgsl` files and about 1138 `@if`. Boolean defs become conditional-compilation flags. `Int`/`UInt` defs become constants in a virtual `constants` module (`bevy_shader/src/shader_cache.rs:256-279,485`). D5's plan of "GLSL 450 + WESL-style imports" therefore no longer mirrors Bevy's source language.
4. **V's bundled sokol is too old for Bevy's render core.** `vendor/sokol/sokol_gfx.h` was last synced to upstream `c0e0563` on 2024-08-01, then patched by V. It has no compute, no storage images, no views, no `sg_draw_ex` (base vertex and base instance) and no buffer-to-buffer copy. It still has `sg_attachments` and per-stage `vs`/`fs` bindings. See §8.1. Indirect draws are not in upstream either, as far as its CHANGELOG shows.
5. **The material encoding the spec proposes is verified in V 0.5.2.** V has typed attribute schemas (`@[attribute] struct Uniform { binding int }`, used as `@[Uniform(0)]`), readable per field with `$for a in f.attributes { $if a is Uniform {...} }`. Plain `@[uniform: 0]` now warns as "unvalidated, deprecated". Schemas cannot have default values, so every schema field must be passed (§8.3).

---

## 1. Frame flow across the crates

```
Main app (PostUpdate)                                            Render sub-app
  CalculateBounds → UpdateFrusta/VisibilityPropagate →            extract fn (set_extract): pre_extract → entity_sync_system → ExtractSchedule
  CheckVisibility → MarkNewlyHiddenEntitiesInvisible              update_schedule = RenderRecovery → run_render_schedule (if RenderState::Ready)
  (bevy_camera/src/visibility/mod.rs:493-534)                       RenderScheduleOrder = [First, Render]          (lib.rs:286)
                                                                    Render sets (chain_weak):                       (lib.rs:326-370)
                                                                      ExtractCommands → PrepareMeshes → CreateViews → Specialize →
                                                                      PrepareViews → Queue{QueueMeshes→QueueSweep} → PhaseSort →
                                                                      Prepare{PrepareResources→…BatchPhases→…WritePhaseBuffers→
                                                                              …CollectPhaseBuffers→PrepareResourcesFlush→PrepareBindGroups}
                                                                      → Render → Cleanup → PostCleanup
                                                                      (PrepareAssets is ordered ExtractCommands → PrepareAssets → PrepareMeshes → Prepare)
                                                                    Render set: PipelineCache::process_pipeline_queue_system → render_system  (lib.rs:467)
                                                                      render_system: run RenderGraph schedule {Begin, Render, Submit, Finish}
                                                                        Render:  camera_driver → per camera: world.run_schedule(Core3d|Core2d|custom)
                                                                        Submit:  submit_pending_command_buffers → handle_uncovered_swap_chains
                                                                      then screenshot / readback encoders, queue.submit, present  (renderer/mod.rs:82-130)
```

`chain_weak` keeps an ordering only between systems whose accesses conflict (`_release-content/release-notes/chain_weak.md`). This matters a lot for render-world parallelism, and Volery's scheduler (Phase 3) needs the same thing.

---

## 2. bevy_render

### 2.1 Purpose and public surface
- **Plugins:** `RenderPlugin` (`lib.rs:384`) adds `WindowRenderPlugin`, `CameraPlugin`, `ViewPlugin`, `MeshRenderAssetPlugin`, `GlobalsPlugin`, `TexturePlugin`, `BatchingPlugin`, `StoragePlugin`, `GpuReadbackPlugin`, `OcclusionCullingPlugin`, `SparseBufferPlugin` and `MaterialBindGroupPlugin` (`lib.rs:402-418`).
- **Schedules:** `ExtractSchedule`, `Render`, `RenderStartup` and the private `RenderRecovery`, plus `RenderGraph` (`lib.rs:246,321,275`; `renderer/mod.rs:48`). `RenderStartup` is single-threaded. It re-runs every time a device is acquired, which is how render recovery works (`lib.rs:241-270,456-460`). `init_gpu_resource::<R>()` registers a resource to be rebuilt on recovery.
- **Sets:** `RenderSystems` (`lib.rs:186`) and `RenderGraphSystems` (`renderer/mod.rs:68`).
- **Phases:** `PhaseItem`, `BinnedPhaseItem`, `SortedPhaseItem`, `CachedRenderPipelinePhaseItem`, `BinnedRenderPhase`, `SortedRenderPhase`, `ViewBinnedRenderPhases`, `ViewSortedRenderPhases`, `DrawFunctions`, `RenderCommand`, `TrackedRenderPass` (`render_phase/{mod,draw,draw_state}.rs`).
- **Resources and buffers:** `RawBufferVec`, `BufferVec`, `UninitBufferVec`, `PartialBufferVec`, `AtomicRawBufferVec` (`render_resource/buffer_vec.rs:40-825`), `GpuArrayBuffer` (`gpu_array_buffer.rs:38`), `UniformBuffer`, `DynamicUniformBuffer` (`uniform_buffer.rs:39,176`), `StorageBuffer`, `DynamicStorageBuffer`, `AtomicSparseBufferVec` (`sparse_buffer_vec.rs:425`), `SlabAllocator` (`slab_allocator.rs:56`), `MeshAllocator` (`mesh/allocator.rs:47`).
- **Pipelines:** `PipelineCache` (`render_resource/pipeline_cache.rs:219`), `SpecializedRenderPipelines`, `SpecializedComputePipelines`, `SpecializedMeshPipelines` (`pipeline_specializer.rs:51,106,153`), and the new `Specializer` API (`specializer.rs`).
- **Assets:** `RenderAsset`, `RenderAssetPlugin`, `prepare_assets`, `RenderAssetBytesPerFrame` (`render_asset.rs:47,118,393`), and `ErasedRenderAsset` (`erased_render_asset.rs`).
- **Views:** `ExtractedView`, `RetainedViewEntity`, `ViewTarget` (ping-pong main textures), `ViewUniform`, `Msaa`, `Tonemapping`, `DebandDither`, `ColorGrading`, `NoIndirectDrawing`, `ViewDepthStencilTexture` (`view/mod.rs:248-1151`). `Tonemapping` moved here from core_pipeline in 0.20 (`view/mod.rs:283`; migration note `tonemapping_moved_to_bevy_render.md`). There is also compositing-space resolution (`view/composition.rs`).
- **Errors:** `RenderErrorPolicy {Ignore, StopRendering, Recover(RenderCreation)}`, `RenderState {Initializing, Ready, Errored, Reinitializing}`, and the error types `DeviceLost`, `OutOfMemory` and `Validation` (`error_handler.rs:20-167`).
- **Other:** `GpuReadback` (`gpu_readback.rs:85`, emits a `ReadbackComplete` event), `Screenshot` (`view/window/screenshot.rs`), `TextureCache` (`texture/texture_cache.rs:31`), `FallbackImage` (1×1 white in every dimension, `texture/fallback_image.rs:23`), `GlobalsUniform` (`globals.rs:45`), `ShaderBuffer` (`storage.rs:60`), and render diagnostics (`diagnostic/`, using GPU timestamp spans).

### 2.2 Internals

**Sub-app and recovery.** The render sub-app's `update_schedule` is `RenderRecovery`. It runs `run_render_schedule` only when `RenderState::Ready`, then `send_time` (`lib.rs:461-466`). Time flows from the render world back to the main world through a channel (`lib.rs:420,524`). `PipelinedRenderingPlugin` moves the render app to another thread and sends the whole `SubApp` back and forth over channels (`pipelined_rendering.rs`).

**Views.** One main-world entity can extract to several views: a camera, each shadow cascade, each cube face. A view is keyed by `RetainedViewEntity { main_entity, auxiliary_entity, subview_index }` (`view/mod.rs:367`). All per-view phase maps are `HashMap<RetainedViewEntity, Phase>` so they survive from frame to frame. `ViewTarget` holds two main textures, `a` and `b`. `post_process_write()` flips an atomic index and hands back the source and destination (`view/mod.rs:1034`). Cameras that share a target also share main textures, and the compositing space is resolved across the whole stack (`view/composition.rs`).

**Cameras in the render world.** `extract_cameras` builds `ExtractedCamera { target, viewport, schedule, order, output_mode, msaa_writeback, clear_color, sorted_camera_index_for_target, exposure, hdr }` (`camera.rs:458-473`). `sort_cameras` runs in `CreateViews` and sorts by `(order, target)`. It warns when two cameras have the same order and target (`camera.rs:730-790`). Test: `sort_cameras_assigns_sequential_indices_for_mixed_hdr_shared_target`.

**Specialisation.** `RenderSystems::Specialize` turns `(mesh layout, mesh key, material key)` into a `CachedRenderPipelineId` for each visible entity. `DirtySpecializations { changed_renderables, removed_renderables, views }` lists only what changed. A view in `views` forces every entity it renders to be re-specialised (`camera.rs:838-990`, with `iter_to_specialize`, `iter_to_dequeue` and `iter_to_queue`).

**Pipeline cache.** `PipelineCache` (`pipeline_cache.rs:219`) works as follows:
- `queue_render_pipeline` pushes the descriptor to `new_pipelines` under a mutex and returns an id equal to its index (`:432-446`).
- `process_queue` runs in `RenderSystems::Render`. It drains new pipelines and advances each waiting one through `Queued → Creating(Task) → Ok | Err` (`:48-56,863-930`). Errors of type `ShaderNotLoaded` and `ShaderImportNotYetAvailable` go back to `Queued` for a retry (`:911-916`).
- Creation spawns on `AsyncComputeTaskPool`, except on wasm, **macOS**, or builds without `multi_threaded`, where it blocks (`:1063-1090`). Setting `synchronous_pipeline_compilation` forces blocking everywhere.
- It keeps three caches: bind group layouts, pipeline layouts keyed by `(bind group layouts, immediate_size)` (`:89-110`), and `ShaderCache` modules keyed by `(shader id, defs)`.
- Global shader defs are added at startup: `AVAILABLE_STORAGE_BUFFER_BINDINGS` plus pre-computed boolean comparisons (`…__GE_3`, `…__GE_6`), because WESL flags are booleans only. WebGL adds `NO_ARRAY_TEXTURES_SUPPORT` and `SIXTEEN_BYTE_ALIGNMENT` (`:247-275`).
- `extract_shaders` copies `Assets<Shader>` changes into the cache and puts the global defs first (`:947-1000`).
- **There is no fallback pipeline.** If `get_render_pipeline` returns `None`, `SetItemPipeline` returns `RenderCommandResult::Skip` and the item is not drawn that frame (`render_phase/mod.rs:2256-2280`).

**Specialisers.** `SpecializedMeshPipelines<S>` caches `HashMap<(MeshVertexBufferLayoutRef, S::Key), CachedRenderPipelineId>` (`pipeline_specializer.rs:153-160`). For materials, the key is `ErasedMaterialPipelineKey { mesh_key, material_key, type_id }` (`bevy_material/src/key.rs:73`).

**How the pipeline key is built (3D mesh).** `MeshPipelineKey` is a `u64` bitflag (`bevy_pbr/src/render/mesh.rs:3095-3160`):
- PBR feature bits count up from bit 0: tonemap-in-shader, deband, depth/normal/deferred/motion prepass, `MAY_DISCARD`, env map, SSAO, `TEMPORAL_JITTER`, lightmaps, `OIT_ENABLED`, fog, `INVERT_CULLING`, …, up to `CONTACT_SHADOWS = 1<<24`.
- Packed sub-fields: MSAA sample count, blend mode (3 bits: opaque, premultiplied, multiply, alpha, alpha-to-coverage), tonemap method (3 bits), view projection and so on.
- `BaseMeshPipelineKey` (topology, strip index format, `MORPH_TARGETS`) counts **down** from bit 63, so both sets share one field without shifting (`bevy_mesh/src/lib.rs:41-60`).
- The material adds its precomputed `mesh_pipeline_key_bits` and its own `material_key` (`bevy_material/src/lib.rs:53`).

**Phases and bins.**
- `BinnedRenderPhase<BPI>` (`render_phase/mod.rs:109`) holds four `IndexMap`s: `multidrawable_meshes: BatchSetKey → RenderMultidrawableBatchSet` (CPU bins plus GPU buffers that map instance → bin → indirect-args offset, diagram at `:410-475`), `batchable_meshes`, `unbatchable_meshes` and `non_mesh_items`, each keyed by `(BatchSetKey, BinKey)`.
- `cached_entity_bin_keys` lets `remove(main_entity)` find an entity's bin in O(1) (`:1430`).
- `add()` places the item according to `BinnedRenderPhaseType`. It downgrades multidrawable items to batchable when the view uses `PreprocessingOnly` (`:1063-1155`).
- `prepare_for_new_frame` clears only the batch sets, not the bins (`:1419`).
- **Keys (3D opaque).** `Opaque3dBatchSetKey { pipeline, draw_function, material_bind_group_index, slabs: MeshSlabs, lightmap_slab }` and `Opaque3dBinKey { asset_id }` (`bevy_core_pipeline/src/core_3d/mod.rs:197-238`). One batch set is one multi-draw. One bin is one mesh, and its entities are instances.
- **Keys (2D).** `Opaque2dBinKey` additionally carries pipeline, draw function and material bind group index (`core_2d/mod.rs:115-126`).
- `SortedRenderPhase<I>` is an `IndexMap<(Entity, MainEntity), I>` plus `transient_items` (`:1893`). `sort_phase_system` calls `recalculate_sort_keys(view)` and then `sort` (`:2284`).
- `Transparent3d` sorts by `FloatOrd(distance)` ascending, where the distance comes from `ViewRangefinder3d` (`core_3d/mod.rs:431-455`). `Transparent2d` uses a precomputed key (`core_2d/mod.rs:360-380`).
- `sort_binned_render_phase` sorts only the keys of the four maps (`batching/mod.rs:199`).

**Batching.**
- CPU path (`no_gpu_preprocessing.rs:77,108`): for each item, `GetBatchData::get_batch_data` pushes per-instance data (for example a `MeshUniform`) into a `GpuArrayBuffer`. Neighbouring sorted items merge into one draw when `BatchSetMeta { pipeline_id, draw_function_id, dynamic_offset, user_data }` matches (`batching/mod.rs:219-245`).
- GPU path (`gpu_preprocessing.rs`): the CPU writes compact `MeshInputUniform`s into a retained `InstanceInputUniformBuffer` with a free list (`:315`, backed by `AtomicSparseBufferVec`). A compute pass expands `PreprocessWorkItem { input_index, output_or_indirect_parameters_index }` (`:786`) into `MeshUniform`s, frustum-culls on the GPU, and writes `IndirectParametersIndexed { index_count, instance_count, first_index, base_vertex, first_instance }` (`:807`).
- `GpuPreprocessingMode` is `None` (no compute), `PreprocessingOnly` (camera has `NoIndirectDrawing`) or `Culling` (the default) (`:150-166`).
- `PhaseItemExtraIndex` is `None`, `DynamicOffset(u32)` (uniform fallback) or `IndirectParametersIndex { range, batch_set_index }` (`render_phase/mod.rs:2086`).

**Drawing.**
- `DrawFunctions<P>` is a `RwLock<Vec<Box<dyn Draw<P>>>>` (`draw.rs:57-140`). A `RenderCommand<P>` has associated `Param`, `ViewQuery` and `ItemQuery`, and tuples of commands are generated by `all_tuples!` (`draw.rs:181-290`).
- For example, `DrawMaterial = (SetItemPipeline, SetMeshViewBindGroup<0>, SetMeshViewBindingArrayBindGroup<1>, SetMeshBindGroup<2>, SetMaterialBindGroup<3>, DrawMesh)` (`bevy_pbr/src/material.rs:588`).
- `TrackedRenderPass` drops redundant pipeline, bind group, vertex buffer and index buffer sets (`draw_state.rs:38-132`).
- `DrawMesh` binds the slab's vertex and index buffers, then calls `draw_indexed(first_index_in_slab.., base_vertex = slab offset, instances = batch_range)` or `multi_draw_indexed_indirect[_count]` (`bevy_pbr/src/render/mesh.rs:4700-4806`).
- **The instance index is the batch offset.** Shaders read `mesh[instance_index]` (`bevy_pbr/src/render/mesh_functions.wesl:15`), so a correct `first_instance` is required.

**Buffers.**
- `RawBufferVec<T>` (`buffer_vec.rs:40`) keeps a CPU `Vec<T>`. `reserve(cap)` recreates the GPU buffer when it grows (`:156`), and `write_buffer` queues one `queue.write_buffer` call (`:175`).
- `GpuArrayBuffer` is a storage buffer, or a batched dynamic-offset uniform buffer when storage buffers are unavailable (`gpu_array_buffer.rs:20-38`; WGSL then uses `array<T, constants::PER_OBJECT_BUFFER_BATCH_SIZE>`, see `bevy_sprite_render/src/mesh2d/bindings.wesl:5`).
- Sparse updates go through a compute scatter shader (`sparse_buffer_vec.rs`, `sparse_buffer_update.wesl`).
- The mesh and slab allocators pack many meshes into each vertex and index buffer using the `offset_allocator` crate (a port of Sebastian Aaltonen's OffsetAllocator). Defaults: slabs of 1 MiB to 512 MiB, data above 256 MiB gets its own slab, growth factor 1.5 (`slab_allocator.rs:47,150-200`). Growing a slab copies it on the GPU.

**Render assets.** `RenderAsset::prepare_asset` can return `RetryNextUpdate` (`render_asset.rs:20,431`). `RenderAssetUsages::RENDER_WORLD` without `MAIN_WORLD` moves the data out of the main world with `take_gpu_data`, so no CPU copy is kept (`:349-360`). `RenderAssetBytesPerFrame` limits upload volume per frame (`:492-500`).

**Materials (bind groups).** `MaterialBindGroupAllocator` is either `Bindless(slabs)` or `NonBindless` (`material_bind_groups.rs:85-224`). In bindless mode each material gets a slot in a slab-wide bind group made of binding arrays, plus an index table.

### 2.3 Hot paths and how Bevy keeps them fast
- **Retained bins and queues.** Unchanged entities cost nothing in Specialize, Queue or Sort. Only dirty entities are re-binned (`QueueSweep` removes stale ones).
- **Visibility.** `par_iter_mut` with thread-local `Parallel` queues. Each entity does a render-layer mask test, then a visibility-range test, then a sphere test, then an OBB test (`bevy_camera/src/visibility/mod.rs:748-850`). `ViewVisibility` keeps the current and previous bits so change detection fires only on real changes (`:226-258`).
- **Key-level sorts.** Binned phases sort map keys, not items. Batching is a linear `reduce` over adjacent items.
- **Interned layouts.** `MeshVertexBufferLayoutRef` is an interned `Arc`, so equality and hashing are pointer operations (`bevy_mesh/src/vertex.rs:1115-1129`).
- **Shared slabs.** Many meshes in one VB/IB means binding once and multi-drawing. GPU preprocessing sends small input records across the bus instead of full matrices.
- **Caches.** Shader modules per def-set, layouts, specialised pipelines, and transient textures (`TextureCache` keeps textures unused for fewer than 3 frames, `texture_cache.rs:99`).
- **Parallel CPU work.** `chain_weak` lets non-conflicting render systems overlap. Command encoders finish in parallel on `ComputeTaskPool` (`renderer/render_context.rs:114`). Pipelined rendering overlaps simulation of frame N+1 with rendering of frame N.
- **Pipeline compilation** is moved off the render thread (except on macOS).

### 2.4 Rust-shaped mechanisms → V replacement

| Bevy mechanism | Why Bevy has it | V design |
|---|---|---|
| `PhaseItem` / `BinnedPhaseItem` / `SortedPhaseItem` traits with associated `BinKey`/`BatchSetKey`/`SortKey` types | Zero-cost generics per phase; Rust needs trait bounds to call methods on `BPI` | One concrete `PhaseItem` struct (`entity`, `main_entity`, `pipeline u32`, `draw_fn u16`, `batch_range`, `extra_index`) and a `u64` **packed key** per phase (`pipeline:16 \| draw_fn:8 \| material_slot:16 \| vb_slab:8 \| ib_slab:8 \| …`) plus `bin u32` (mesh id). Phases are `BinnedRenderPhase` and `SortedRenderPhase` structs that take a phase id, not a type parameter |
| `IndexMap<(BatchSetKey, BinKey), RenderBin>` with `Ord + Hash` derives | Generic hash maps over arbitrary key types | `map[u64]u32` from key to bin index, bins in a flat `[]Bin`, entities in flat `[]u32` arrays (no pointers, outside the GC scan, D7). Sort with a radix sort on the `u64` keys |
| `RenderCommand` tuples via `all_tuples!` and `SystemParam` / `ViewQuery` / `ItemQuery` associated types | No variadics; trait-driven composition | A draw function is `fn (mut pass TrackedRenderPass, view &ViewData, item &PhaseItem, w &RenderWorld) DrawResult`. Composition is a plain function that calls `set_view_bindings`, `set_mesh_bindings`, `draw_mesh` |
| `DrawFunctions<P>` behind `RwLock<Vec<Box<dyn Draw>>>` | `Sync` plus the borrow checker during the render pass | `[]DrawFn` per phase, filled at startup and read-only afterwards. Draw-time state lives in a per-view scratch struct |
| `CachedPipelineState::Creating(Task<…>)` + `AsyncComputeTaskPool` + `check_ready` | Rust async futures | `sg_alloc_pipeline()` returns the handle immediately (sokol supports `alloc`/`init`/`fail`, `sokol_gfx.h:1369-1424`). Worker threads (`spawn`) do the CPU-side shader work and push results to a channel. The render thread calls `sg_init_shader`/`sg_init_pipeline` within a per-frame budget. On failure, `sg_fail_pipeline` gives `SG_RESOURCESTATE_FAILED` (= `Err`) |
| `ErasedMaterialKey { Box<dyn Any>, vtable{clone, eq} }`, `ErasedMeshPipelineKey { bits, TypeId }` | Type-erase generic material keys so one non-generic `specialize_material_meshes` serves every material (cuts monomorphisation) | `MaterialKey u64`, packed at comptime from the material's `@[Key]` fields, plus `material_type u16`. The pipeline key is the struct `{mesh_key u64, material_key u64, layout_id u32, material_type u16}`, hashed once |
| Bitflags macros (`bitflags!`) | Rust has no bit-enum sugar | `@[flag] enum` for flags; plain `u64` consts and helpers for packed sub-fields such as MSAA and blend |
| `Arc<Mutex<ShaderCache>>`, `Mutex<Vec<CachedPipeline>>` for `new_pipelines` | Shared mutation across async tasks | Single-owner cache on the render thread, plus an MPSC channel from compile workers |
| Pipelined rendering by shipping the `SubApp` across a channel | Ownership transfer of `World` between threads | V can share pointers. Keep the extract barrier, but invert the threads (§2.6) |
| `MainWorld` swap via `mem::replace` in `extract` (`bevy_extract/src/extract_plugin.rs:136-147`) | A system needs `&World` (main) while holding `&mut World` (render). The borrow checker forces the "world as a resource" trick | Extract systems get `main &World` as a parameter directly. No swap and no scratch world. The scheduler makes main-world access read-only for the duration of extract |
| `Deref`/`DerefMut` newtypes over `wgpu::*` | Ergonomic wrappers | Opaque handle structs over `sg_*` ids (`u32`), owned only by `volery.pkg.render` |
| `Drop` frees GPU resources (`wgpu` RAII) | RAII | Explicit `destroy()` in `unload_asset` and resource cleanup systems. `TextureCache` already sweeps by frame age, so keep that pattern for transient resources |

### 2.5 wgpu → sokol_gfx mapping

"vlib" means V 0.5.2's `vendor/sokol/sokol_gfx.h`. "upstream" means floooh/sokol `master`, based on its `CHANGELOG.md` as fetched on 2026-11-08.

| wgpu / Bevy concept | sokol equivalent | Gap / workaround |
|---|---|---|
| `Device`/`Queue`, `RenderDevice`/`RenderQueue` | Global `sg_setup`/`sg_commit` | sokol is single-threaded (all `sg_*` calls on one thread) **(unverified: documented convention, not checked in header)**. No queue object |
| `CommandEncoder`, `PendingCommandBuffers`, parallel `finish` | Implicit immediate command stream | No parallel encoding. Optionally, camera schedules record a V-side op list in parallel and the render thread replays it |
| `RenderPass` with color/depth attachments and load/store ops | `sg_begin_pass(&sg_pass{action, attachments \| swapchain})` | vlib: `sg_attachments` object, created per target and cached. Upstream (2025-08-23): attachments are transient `sg_view` arrays and `sg_attachments` is removed |
| `ComputePass`, `dispatch_workgroups` | upstream: compute pass and `sg_dispatch` (2025-03-08) | **vlib: none.** Blocks GPU preprocessing, sparse scatter, mip generation, OIT resolve and occlusion culling |
| `RenderPipeline` (immutable, includes layout) | `sg_pipeline` (immutable: shader, vertex layout, primitive, index type, depth/stencil, blend, cull, `sample_count`, color/depth formats) | Good fit. Pipelines must match the pass's formats and sample count, as in wgpu. No pipeline-layout object: the shader's reflection plays that role |
| `ShaderModule` (WGSL, compiled by naga) | `sg_shader` from per-backend source or bytecode, normally generated by sokol-shdc | Offline only. See D5 (§8.2) |
| `BindGroupLayout` + `BindGroup` (4 groups: view 0, view arrays 1, mesh 2, material 3; `MATERIAL_BIND_GROUP_INDEX = 3`, `bevy_pbr/src/material.rs:75`) | One flat `sg_bindings` per draw. vlib: `vertex_buffers[8]`, `index_buffer`, `vs`/`fs.{images[12], samplers[8], storage_buffers[8]}` (`sokol_gfx.h:2730-2745,1645-1655`). Upstream: `views[]` + `samplers[]`, no stage split (2024-11-07, 2025-08-23) | Give each Bevy group a fixed slot range. A cached "bind group" is a partial `sg_bindings` slice that is copied into the draw's `sg_bindings`. **Slot limits:** Bevy's view group alone declares ~48 bindings (`bevy_pbr/src/render/mesh_view_bindings.wesl`, group 0), far above vlib's 12 images per stage. Upstream raised limits on 2025-09-29 **(new values unverified)** |
| Dynamic uniform offsets, `DynamicUniformBuffer`, immediates (push constants) | `sg_apply_uniforms(ub_slot, data)` copies into sokol's per-frame uniform ring (`sg_desc.uniform_buffer_size`) | A natural fit, and cheaper than managing offsets. vlib: 4 UBs per stage. Uniform data must follow sokol-shdc's std140 rules |
| Storage buffers (read-only) | vlib: `SG_BUFFERTYPE_STORAGEBUFFER`, read-only, VS/FS (2024-05) | GL needs 4.3. macOS GL 4.1 and GLES3/WebGL2 have none, so use the uniform-batch fallback, as Bevy's `GpuArrayBuffer` does |
| Read-write storage buffers and storage textures | upstream only (2025-03 to 2025-08; fragment-stage writes 2026-10-12) | vlib: none |
| `TextureView` (mip/layer/aspect subsets) | upstream `sg_view` (2025-08-23) | vlib binds whole `sg_image`s only: no per-mip render targets (bloom, mip generation, depth pyramid) and no depth-only view of depth-stencil |
| `Sampler` incl. comparison | `sg_sampler` with `compare` | Fine |
| `draw_indexed(indices, base_vertex, instances)` | vlib `sg_draw(base_element, num, instances)` (`sokol_gfx.h:4115`). Upstream `sg_draw_ex(…, base_vertex, base_instance)` + `sg_features.draw_base_vertex/_instance` (2025-10-04, GL/GLES restricted) | vlib: emulate `base_vertex` with `sg_bindings.vertex_buffer_offsets` (a byte offset, one rebind per mesh). Emulate `first_instance` with a tiny per-draw uniform `{first_instance}` (Bevy's old WebGL2 workaround) |
| `draw_indirect`, `multi_draw_indexed_indirect[_count]` | **None found** in upstream CHANGELOG (read fully) **(unverified against header)** | `GpuPreprocessingMode::Culling` is impossible. At best `PreprocessingOnly` (upstream compute) with CPU-issued draws |
| `queue.write_buffer(buf, offset, data)` (any number of calls, any range) | `sg_update_buffer` (**one per buffer per frame, whole range**) or `sg_append_buffer` (many per frame, returns offset) (`sokol_gfx.h:230-266,9585`) | Ring-buffer usage. Rewrite whole `RawBufferVec`s (Bevy does that anyway). Sparse updates use compute scatter (upstream) or full rewrite (vlib) |
| `copy_buffer_to_buffer` (slab growth) | upstream `sg_copy_buffer_to_buffer` (2026-10-04, outside passes) | vlib: keep a CPU shadow and re-upload on growth, or use fixed-size slabs |
| `map_async` readback (`GpuReadback`, `Screenshot`) | vlib V patch `sg_v_read_image` / `sg_v_flush` (synchronous, `sokol_gfx.h:3992-4015`) | Upstream has no readback in the CHANGELOG **(unverified)**. Vendoring upstream means porting V's patch, which the CI screenshot harness needs |
| Timestamp queries (`diagnostic/`, `tracy_gpu.rs`) | None (upstream has `sg_query_stats` counters only) | Phase 14 T14b: native glue (`gpu_timer.v`); whole frame on Metal, per stage on GL 4.3 and D3D11 |
| Device lost / OOM / validation errors | None. `sg_query_*_state` gives FAILED per resource | `RenderErrorPolicy::Recover` = `sg_shutdown`+`sg_setup`, then re-run `RenderStartup` (Bevy's design already supports this) |
| `Depth32Float`, reverse-Z (`GreaterEqual`, clear 0) | `SG_PIXELFORMAT_DEPTH`, `SG_COMPAREFUNC_GREATER_EQUAL` | vlib sokol never calls `glClipControl` (grep: no match). On GL the [0,1] clip-z of Bevy's projections maps into [0.5,1] window depth, which loses precision. Needs a shader-side remap or a sokol patch **(effect on precision unverified)** |
| `VertexFormat::Uint16x4` (joint indices, `bevy_mesh/src/mesh.rs:402`) | vlib has `SHORT4`/`USHORT4N`/`UBYTE4` and V-patched `UINT4` | Widen to `UINT4` or `UBYTE4` at upload |
| Multiview, mesh shaders, ray tracing | None | Phase 14: mesh shaders through the native-API escape hatch on Metal (T14e), ray tracing next (T14f); multiview not planned |

### 2.6 V-way optimisation opportunities
- **Flat render world.** Phase items, bins and instance data in `[]T` of plain structs (no strings, no maps of pointers). The GC never scans them (D7). Keys are `u64` and sorting is radix.
- **Inverted pipelining.** With sokol_app, frames run on the main thread, and Metal/GL contexts are thread-bound **(unverified for Metal-without-sokol_app)**. So run the *main app update* for frame N+1 on a worker thread while the main thread extracts and renders frame N. Same overlap as Bevy, with the threads swapped. With SDL3 (D2) either arrangement works.
- **Uniform upload.** `sg_apply_uniforms` replaces most of `DynamicUniformBuffer`. When a uniform struct's V layout already equals std140 (checked at comptime), write it with one `vmemcpy`. Otherwise use a comptime-generated packer (§8.3). Do not trust `@[aligned: 16]`: checked, `struct{a Vec3A; b f32}` puts `b` at offset 16, but std140/WGSL puts it at 12.
- **Batching without base_instance** (vlib): sort draws by pipeline, then mesh, then material slot. For each run, apply one 16-byte uniform `{first_instance, …}`. sokol's ring-buffer `apply_uniforms` costs about a memcpy.
- **Pipeline specialisation** stays in V code (`$if` on key bits building `sg_pipeline_desc`). Use `-prod` and avoid hashing descriptors: hash the 128-bit key only.
- **Build-time shader permutations** let the render thread do `sg_make_shader` from bytecode where backends allow it (Metal `.metallib`, D3D11 DXBC). This makes "async compile" mostly unnecessary in shipped builds.

### 2.7 Parity-critical behaviour and tests to port
- Item skipped (not drawn with a fallback) while its pipeline is pending, and retried on import errors (`pipeline_cache.rs:911`).
- Camera order and target sort, ambiguity warning, and `sorted_camera_index_for_target` (test in `camera.rs:1202`).
- Windows with no camera are cleared to `ClearColor` (`bevy_core_pipeline/src/schedule.rs:286-340`).
- Cameras on a zero-sized window are skipped (`schedule.rs:200-215`).
- Retained phases: entity removal empties and deletes bins. Transient sorted items disappear after one frame. Test: `render_multidrawable_batch_set` (`render_phase/mod.rs:2357`).
- Compositing-space resolution: 13 tests in `view/composition.rs`.
- Slab allocator: `reallocating_a_live_key_frees_the_old_allocation` and 3 siblings (`slab_allocator.rs`).
- `ViewTarget` ping-pong correctness across post passes.
- `RenderAssetUsages` semantics (CPU data dropped after upload).

---

## 3. bevy_extract (render use)

1. **Purpose.** A generic main-world → sub-world mirror, split out of `bevy_render` in 0.20 (`extract-extract.md`). It provides `ExtractPlugin<L>`, `ExtractSchedule`, `MainWorld`, `Extract<P>`, `SyncToSubWorld<L>` (`RenderEntity` / `SyncToRenderWorld` aliases in `bevy_render/src/lib.rs:83-90`), `MainEntity`, `TemporaryEntity`, `ExtractComponentPlugin`, `ExtractResourcePlugin`, `SyncComponentPlugin` and `ExtractInstance`.
2. **Internals.**
   - `set_extract` runs `pre_extract` (the render-error state update), then `entity_sync_system`, then `extract` (`extract_plugin.rs:83-94`).
   - Entity sync: observers on `Add`/`Remove<SyncToSubWorld>` push `EntityRecord`s, which are applied by spawning or despawning the matching sub entity (`sync_world.rs:89-260`). This keeps a 1:1 `MainEntity` ↔ render `Entity` mapping that persists across frames, which retained rendering depends on.
   - `ExtractSchedule` has `auto_insert_apply_deferred: false` and `apply_final_deferred: false`. Its commands are applied later, in `RenderSystems::ExtractCommands`, so that pipelined rendering can overlap them with the main app (`extract_plugin.rs:59-80,112-121`).
   - Temporary entities are despawned in `PostCleanup`.
3. **Hot paths.** Extraction is serial and blocks the main world, so it is kept minimal. `ExtractInstance` copies into a flat `EntityHashMap` for speed.
4. **Rust-shaped.** The `MainWorld` swap (§2.4). The `L: AppLabel` type parameter on every trait exists so extraction can target any sub-app. In V, pass a sub-app id value instead of a type parameter.
5. **sokol.** Not involved.
6. **V-way.** Extract systems take `main &World` and write flat render-world arrays. The commands buffer is applied in `ExtractCommands`.
7. **Tests.** `sync_world` test (`sync_world.rs`). Check: despawning a main entity despawns its render entity on the next sync, and removing `SyncToSubWorld` does the same.

---

## 4. bevy_shader

1. **Purpose and surface.**
   - `Shader { path, import_path: ShaderImport, imports, shader_defs, source: Source::{Wesl, Wgsl, SpirV}, validate }` (`shader.rs:113-223`).
   - `ShaderLoader` handles the extensions `spv`, `wgsl`, `wesl` (`shader.rs:341`). Shader defs from loader settings are allowed for `.wesl` only (`:288`).
   - `ShaderDefVal::{Bool, Int, UInt}` (`shader_cache.rs:115`), `ShaderRef`, and `load_shader_library!`, which embeds a shader and leaks a strong handle (`lib.rs:24-38`).
   - `ShaderCache<ShaderModule, RenderDevice>` is generic over the backend (`shader_cache.rs:96`).
2. **Internals.**
   - **Imports.** At load time, `scan_wesl_imports` parses the WESL `TranslationUnit` and records each import as a `ShaderImport::AssetPath` or a `Custom` package path (`shader.rs:8-82`).
   - **Module paths.** An `embedded://bevy_foo/bar.wesl` shader is importable as `bevy_foo::bar`. Any other shader is importable at its asset path (`shaders_use_wesl.md`).
   - **Waiting on imports.** `set_shader` registers the import path and wakes any shaders in `waiting_on_import`. It returns the pipelines to recompile (`shader_cache.rs:378-430`).
   - **Compile (`get`, `:178-350`).** For each `(shader id, defs)` it computes the **transitive closure** of imported shaders and gathers their own `shader_defs` (`:226-248`). It then merges the defs:
     - a `Bool` def becomes a WESL feature flag;
     - an `Int` or `UInt` def turns on a flag of the same name **and** becomes `const NAME = v;` in the virtual `constants` module that `ShaderResolver` serves (`:250-288,485`).
   - The cache then calls `wesl::compile(module_path, {imports, condcomp}, resolver)` and passes the WGSL to wgpu/naga. Results are cached in `processed_shaders: HashMap<Box<[ShaderDefVal]>, Arc<ShaderModule>>` (`:73`).
   - When a shader changes, `clear` invalidates every importer and their pipelines (`:356`).
   - **Syntax.** Imports such as `import bevy_render::{view::View, maths::powsafe};` and `import package::…;` must come first. Conditionals are `@if(DEF)` / `@elif` / `@else` on declarations, struct members, parameters, imports and statements. Example: `bevy_core_pipeline/src/tonemapping/tonemapping_frag.wesl:1-30`.
   - **Def scoping.** A library's own `shader_defs` apply to everything that imports it (test `library_def_scoping`).
3. **Hot paths.** The module cache per def-set. Permutation explosion is bounded because pipeline keys select defs.
4. **Rust-shaped.** The generic `ShaderCache<M, D>` with a `load_module` fn pointer exists so the cache is testable without wgpu. Keep the idea, but make it a struct holding a function value. `Cow<'static, str>` sources become V `string`. `load_shader_library!` with `mem::forget` is a workaround for missing dependency tracking (comment `lib.rs:21-23`). In V, keep library shaders permanently in a registry.
5. **sokol.** sokol has no runtime shader compiler. sokol-shdc takes GLSL 450 with `@vs`/`@fs`/`@program` and outputs per-backend sources and reflection. `v shader` pins shdc `0d91b038` (`/Users/mohammed/v/cmd/tools/vshader.v:21`). That shdc version matches the old vlib API, so vendoring upstream also needs a newer shdc pin. Bevy's `(group, binding)` must map onto sokol's `layout(binding=N)` slots.
6. **V-way.** A V-side import resolver and `@if` evaluator over GLSL (D5). Build-time enumeration of the def-sets that pipeline keys can reach. Per-permutation content hashing so unchanged permutations are not recompiled.
7. **Tests to port** (`shader_cache.rs:551-700`): `import_resolution`, `constants_module`, `compile_error_display_names`, `import_retry`, `library_def_scoping`, `cyclic_import_invalidation`.

---

## 5. bevy_material (+ `Material` in bevy_pbr, `AsBindGroup` in bevy_render)

1. **Purpose and surface.**
   - `bevy_material` holds the **type-erased** material plumbing (`lib.rs:53-129`): `MaterialProperties { render_method, alpha_mode, mesh_pipeline_key_bits, depth_bias, reads_view_transmission_texture, render_phase_type, material_layout, draw_functions: SmallVec<[(label, id); 11]>, shaders: SmallVec<[(label, handle); 6]>, bindless, base_specialize, prepass_specialize, user_specialize, material_key, shadows_enabled, prepass_enabled, oit_enabled }`.
   - Also: `AlphaMode::{Opaque, Mask(f32), Blend, Premultiplied, AlphaToCoverage, Add, Multiply}` (`alpha.rs:9`), `RenderPhaseType::{Opaque, AlphaMask, Transmissive, Transparent}` (`phase.rs`), `OpaqueRendererMethod`, the erased keys (`key.rs`), the specialise fn-pointer types (`specialize.rs`), and the descriptor types `RenderPipelineDescriptor`, `BindGroupLayoutDescriptor`, `CachedRenderPipelineId` (`descriptor.rs`).
   - The user-facing `Material: Asset + AsBindGroup + Clone` lives in `bevy_pbr/src/material.rs:147`. It has `vertex/fragment/prepass/deferred/meshlet_*_shader() -> ShaderRef`, `alpha_mode`, `opaque_render_method`, `depth_bias`, `reads_view_transmission_texture`, `enable_prepass/shadows/oit`, and `specialize(…)`.
   - `AsBindGroup` (`bevy_render/src/render_resource/bind_group.rs:510`) has `Data` (pipeline key), `Param`, `label`, `as_bind_group` (may return `RetryNextUpdate` while textures load, `:645`), `bind_group_data`, `bind_group_layout_entries`, `bindless_slot_count` and `bindless_descriptor`.
   - Derive attributes (`macros/src/as_bind_group.rs:16-28`):
     - field level: `uniform(N)` (fields with the same N merge into one struct), `texture(N, dimension, sample_type, filterable, multisampled, visibility)`, `storage_texture`, `sampler(N, sampler_type)`, `storage(N, read_only, buffer, binding_array)`;
     - struct level: `uniform(N, Converted)`, `data(N, Converted, binding_array(M))`, `bind_group_data(KeyType)`, `bindless(limit(n), index_table(range, binding))`.
   - An `Option<Handle<Image>>` that is `None` falls back to `FallbackImage`.
2. **Flow.**
   - `MaterialPlugin<M>` (`material.rs:427-470`): `init_asset::<M>`, then `ErasedRenderAssetPlugin<MeshMaterial3d<M>>` prepares `PreparedMaterial` (`:1540`) using `MaterialBindGroupAllocator`.
   - Main world, PostUpdate: `mark_meshes_as_changed_if_their_materials_changed` and `check_entities_needing_specialization`.
   - Render world: `extract_mesh_materials`, early and late sweeps of material instances, then dirty-specialisation extraction.
   - From then on the systems are **non-generic**: `specialize_material_meshes` (Specialize) and `queue_material_meshes` (QueueMeshes) in `MaterialsPlugin` (`material.rs:396-405`) call `MaterialProperties.base_specialize` and similar through fn pointers.
   - The material bind group is group 3. In WESL it is written `@group(constants::MATERIAL_BIND_GROUP)` (`bevy_sprite_render/src/mesh2d/color_material.wesl:31-37`). The rustdoc still says `#{MATERIAL_BIND_GROUP}`, which is stale (`material.rs:136-140`).
3. **Hot paths.**
   - Bindless slabs reduce bind-group switches: many materials share one bind group, and each draw gets its index from `mesh[i].material_and_lightmap_bind_group_slot & 0xffff` (`bind_group.rs:385-395`).
   - `mesh_pipeline_key_bits` is precomputed so queueing just ORs it in.
   - Retained specialisation means a material change re-specialises only its users.
4. **Rust-shaped → V.**

| Bevy | Why | V |
|---|---|---|
| `#[derive(AsBindGroup)]` proc macro, `ShaderType`/`encase` std140 writer, `AsBindGroupShaderType` | No reflection, so a macro has to generate layout and upload code | Typed attribute schemas plus `$for f in T.fields`. One generic `prepare_material[T]()` builds the layout entries and the std140 packer at comptime (§8.3). This runs in V and is verified |
| `type Data` + `From<&M> for Key` + `ErasedMaterialKey` vtable | Keys of arbitrary type must be hashed and compared through erasure | Fields tagged `@[Key(bits: n)]` are packed at comptime into a `u64` |
| `MaterialPlugin<M>` generic registration with `TypeId` maps | Monomorphisation per material | `app.add_material[M]()` creates a `MaterialProperties` value holding fn values (`specialize`, `prepare`), indexed by a `u16` material type id. Generics only at the registration edge |
| `SmallVec<[(InternedLabel, Id); 11]>` label lookups | Interned label types | Fixed arrays indexed by enums `ShaderSlot` / `DrawSlot` |
| `Material` trait default methods | Trait defaults | Struct-level schema attributes (`@[Material(fragment: 'shaders/x.glsl', alpha: .blend)]`). Methods are optional and detected with `$if T has method` **(unverified V feature; alternative: interface with embedded defaults)** |

5. **sokol.** There are no bind groups. A `PreparedMaterial` holds the partial bindings for its slot range (images, samplers, storage buffers) plus a uniform blob that goes to `sg_apply_uniforms`. "Bindless" maps only to texture arrays (`SG_IMAGETYPE_ARRAY`, ≤128 layers in vlib, `SG_MAX_TEXTUREARRAY_LAYERS`, `sokol_gfx.h:1655`). That gives the "partial bindless" route the spec mentions.
6. **V-way.**
   - Materials of one type live in a flat `[]T` with a parallel `[]u8` std140 blob. Changed materials are re-packed only when they change.
   - Uniform-only materials need no bind state change at all: just `sg_apply_uniforms` per draw.
   - Group draws by material slot (part of the packed key) so the same images stay bound.
7. **Parity / tests.**
   - Examples: `shader_material`, `shader_material_2d`, `shader_defs`, `extended_material`, `fallback_image`, `manual_material`.
   - Behaviour: `AlphaMode` routes the item to the right phase.
   - Behaviour: `RetryNextUpdate` while textures load.
   - Behaviour: a `None` texture binds the fallback image.

---

## 6. bevy_camera

1. **Purpose and surface.**
   - `Camera { viewport, order, is_active, computed, output_mode, msaa_writeback, clear_color, invert_culling, sub_camera_view }` (`camera.rs:385-413`). `Camera2d`/`Camera3d` (`components.rs:16,25`), `ClearColor`/`ClearColorConfig`, `Exposure`, `PhysicalCameraParameters`, `MainPassResolutionOverride`, `SubCameraView`.
   - `RenderTarget::{Window, Image(ImageRenderTarget{handle, scale_factor}), TextureView(ManualTextureViewHandle), None}` and `NormalizedRenderTarget` (`camera.rs:893-990`).
   - `Projection::{Perspective, Orthographic, Custom}` with the `CameraProjection` trait (`projection.rs:44-282`).
   - Visibility: `Visibility::{Inherited, Hidden, Visible}`, `InheritedVisibility`, `ViewVisibility`, `VisibilityClass`, `VisibleEntities`, `NoFrustumCulling`, `NoCpuCulling`, `NoAutoAabb`, `RenderLayers` (a SmallVec of `u64` blocks, layer 0 default, `render_layers.rs:5-20`), `VisibilityRange` (HLOD), `Aabb`, `Frustum` (`primitives.rs:247`, wrapping `bevy_shape::ViewFrustum`).
2. **Internals.**
   - Projections are **reverse-Z**: `perspective_infinite_reverse` (`projection.rs:337`), and orthographic swaps near and far (`:636-648`). Depth tests use `GreaterEqual` (`bevy_pbr/src/render/mesh.rs:3784`) and depth clears to 0.
   - Visibility pipeline in PostUpdate (`visibility/mod.rs:493-534`):
     1. `calculate_bounds` and skinned bounds (`CalculateBounds`);
     2. `visibility_propagate_system` and `reset_view_visibility` (`VisibilityPropagate`);
     3. `check_visibility_cpu_culling` and `check_visibility_gpu_culling` (`CheckVisibility`);
     4. `mark_newly_hidden_entities_invisible`.
   - `VisibleEntities` is keyed by the `TypeId` in `VisibilityClass`. `Mesh3d` and `Mesh2d` add their class through an `on_add` hook (`:541-547`).
3. **Hot paths.** Parallel culling with thread-local output vectors. A cheap sphere test runs before the OBB test. Render-layer masks are bitwise. `ViewVisibility` keeps two bits so writes happen only on change.
4. **Rust-shaped → V.** `VisibilityClass(SmallVec<[TypeId; 1]>)` with `TypeId`-keyed `VisibleEntities` → a `u16` renderable-class id from the V type registry (D13). `CameraProjection` trait objects (`Custom`) → a V interface. `Deref` on `Projection` → a method.
5. **sokol.** Not involved, except that the `Viewport` maps to `sg_apply_viewport`/`sg_apply_scissor_rect` (`origin_top_left` true), and reverse-Z needs care on GL (§2.5).
6. **V-way.** SoA culling (`[]Aabb`, `[]Affine3`, `[]u64 layer mask`) over contiguous component columns, SIMD via C intrinsics (spec math plan). Output is a `[]u32` of visible indices per view.
7. **Tests to port.**
   - `visibility/mod.rs` (9 tests: propagation, parent change/removal, invalid parent, `view_visibility_lifecycle`, class hook).
   - `render_layers.rs` (4).
   - `primitives.rs` frustum sphere/OBB/AABB tests (~20).
   - `projection.rs::custom_near_plane_is_respected`.

---

## 7. bevy_core_pipeline

1. **Purpose and surface.**
   - `Core3d`/`Core2d` schedules with sets `{Prepass, MainPass, EarlyPostProcess, PostProcess}` (`schedule.rs:38-110`, `auto_insert_apply_deferred: false`). `camera_driver`, `RootNonCameraView` (point and spot shadow views run their own schedules), `CameraRenderGraph(ScheduleLabel)`.
   - Phase items: `Opaque3d`, `AlphaMask3d`, `Transparent3d`, `Opaque3dPrepass`, `AlphaMask3dPrepass`, `Opaque3dDeferred`, `AlphaMask3dDeferred` (`core_3d/mod.rs:116-129`), `Opaque2d`, `AlphaMask2d`, `Transparent2d` (`core_2d/mod.rs:66-68`).
   - Plugins: `Tonemapping`, `Upscaling`, `Blit`, `FullscreenShader`, `FullscreenMaterial`, `Skybox`, `Prepass`, `Deferred`, `OrderIndependentTransparency`, `MipGeneration` (`lib.rs:46-60`).
   - Depth format `Depth32Float` (`core_3d/mod.rs:5`). `Transmissive3d` moved to `bevy_pbr/src/transmission/phase.rs` and is opt-in (`transmission_opt_in.md`).
2. **Internals.**
   - Core3d systems: `early_prepass → early_deferred_prepass → late_prepass → late_deferred_prepass` (Prepass), then `copy_deferred_lighting_id`, then `main_opaque_pass_3d → main_transparent_pass_3d` (MainPass), then `tonemapping` (PostProcess), then `upscaling` (`core_3d/mod.rs:145-168`).
   - Each pass system takes `ViewQuery<(…)>`, the phase resources, `PipelineCache` and `RenderContext` (`core_3d/main_opaque_pass_3d_node.rs`).
   - Tonemapping: a fullscreen pass from the HDR main texture to the other ping-pong texture. `TonemappingPipelineKey` controls the defs `DEBAND_DITHER`, `HUE_ROTATE`, `WHITE_BALANCE`, `SECTIONAL_COLOR_GRADING` and the method. With `tonemapping_luts` it uses three 3D LUTs (`Blender_-11_12`, `AgX-default_contrast`, `tony_mc_mapface`) stored as zstd KTX2 (`tonemapping/mod.rs:55-83,173-215`).
   - Upscaling: a blit from the main texture to the output with `BlitPipelineKey { format, blend_state, samples: 1 }`. The blend comes from `CameraOutputMode::Write { blend_state }`, so cameras stacked on one window composite correctly (`upscaling/mod.rs:60-100`).
   - `check_msaa` turns MSAA off when the deferred prepass is on (`core_3d/mod.rs:755`).
   - OIT and mip generation (depth pyramid for two-phase occlusion culling) are compute or storage based.
3. **Hot paths.** One render pass covers opaque and alpha-mask together. Post passes ping-pong instead of allocating. Transient textures go through `TextureCache`.
4. **Rust-shaped.** Pass systems with `ViewQuery` lifetimes → plain V systems that read `CurrentView`. `ExtractComponentPlugin::<Camera3d>` derive → an extract function.
5. **sokol.**
   - A fullscreen triangle with no vertex buffer works (`sg_draw(0, 3, 1)` with an empty vertex layout).
   - MSAA resolve uses resolve attachments in the pass.
   - Blit to the swapchain is a pass with `swapchain` from the window backend.
   - `msaa_writeback` (copying the previous camera's output into a new MSAA target) needs a draw, because sokol has no texture copy in vlib.
   - Mip generation and OIT need upstream compute and views.
6. **V-way.** Merge tonemapping and upscaling into a single pass when there are no post effects and the target format allows it. This saves one fullscreen pass. Bevy does not do this, so it is optional.
7. **Parity / tests.** Uncovered-window clear. Camera stacking with `CameraOutputMode` blend. Deband dither in sRGB output. HDR vs LDR main texture formats. Tonemapping operator outputs (compare against the `tonemapping` example screenshots).

---

## 8. bevy_mesh

1. **Purpose and surface.**
   - `Mesh` (`mesh.rs:230`): `primitive_topology`, `attributes: BTreeMap<MeshVertexAttributeId, MeshAttributeData>` (a BTreeMap so the order is stable), `indices`, `morph_targets`, `morph_target_names`, `asset_usage`, `enable_raytracing`, `attribute_compression`, `final_aabb`, `final_uv_ranges`, `skinned_mesh_bounds`.
   - Standard attributes `POSITION(0)`, `NORMAL(1)`, `UV_0(2)`, `UV_1(3)`, `TANGENT(4)`, `COLOR(5)`, `JOINT_WEIGHT(6)`, `JOINT_INDEX(7, Uint16x4)`. Custom attribute ids start at 8 (`:339-405`).
   - Operations: `insert_attribute`/`try_*`, `with_inserted_indices`, `duplicate_vertices`, `merge_duplicate_vertices`, `compute_{flat,smooth,area_weighted}_normals`, `generate_tangents` (MikkTSpace through `bevy_mikktspace`, `mikktspace.rs`), `transformed_by`, `create_packed_vertex_buffer_data` (interleaved, `:1358`), and attribute compression `COMPRESS_{POSITION,NORMAL,TANGENT,UV0,UV1}` (`:326-330`).
   - Also: `Mesh2d`/`Mesh3d` components, `Indices::{U16, U32}`, `MeshVertexBufferLayout` with interned `MeshVertexBufferLayoutRef` (`vertex.rs:88,1125-1129`), `Meshable`/`MeshBuilder` (`primitives/mod.rs:34-45`) for every `bevy_shape` primitive, `morph.rs`, `skinning.rs`.
2. **Internals.** One interleaved vertex buffer per mesh, sub-allocated into slabs by `MeshAllocator`. The vertex layout and topology feed `BaseMeshPipelineKey`. Compressed attributes are decompressed in the shader using `final_aabb` and the UV ranges.
3. **Hot paths.** Layout interning. The packed write goes straight into a mapped slice (`write_packed_vertex_buffer_data`, `:1375`). CPU data is dropped after upload when `RENDER_WORLD`-only.
4. **Rust-shaped.** `MeshExtractableData<T>` (data, extracted or taken) exists because of `take_gpu_data` ownership moves. In V, use a plain enum state with an explicit `release()`. `Meshable` with an associated `Output` builder type → per-primitive `mesh()` functions that return builder structs with `@[params]`.
5. **sokol.** `sg_vertex_layout_state` from the interned layout (one buffer slot, stride, attribute offsets, formats). Bevy's `VertexFormat` maps onto `sg_vertex_format` except `Uint16x4` (§2.5). `PrimitiveTopology` → `sg_primitive_type`. Strip index formats → sokol primitive restart: always on, with `0xFFFF`/`0xFFFFFFFF` **(unverified)**.
6. **V-way.**
   - Attributes stored as `[]f32` or `[]u8` columns with a small fixed table instead of a BTreeMap (ids are small integers).
   - The packed interleave is generated with comptime specialisations per common layout.
   - MikkTSpace through the C reference library (spec crate map).
7. **Tests to port.** `mesh.rs` has about 25 tests: winding inversion per topology, normals (area/angle-weighted), triangle iteration, `take_gpu_data_calculates_aabb`, `merge_duplicate_vertices`, the compression and quantisation tests, and serialisation. Also the primitive meshing tests under `primitives/`.

---

## 9. bevy_shape (new crate, not in spec)

1. **Purpose.** Geometric primitives and the traits around them, split out of `bevy_math` (`_release-content/migration-guides/bevy_shape.md`, PR 25302).
   - 3D primitives: `Sphere`, `Plane3d`, `InfinitePlane3d`, `Line3d`, `Segment3d`, `Polyline3d`, `Cuboid`, `Cylinder`, `Capsule3d`, `Cone`, `ConicalFrustum`, `Torus`, `Triangle3d`, `Tetrahedron`, `Extrusion`.
   - 2D primitives: `Circle`, `Arc2d`, `CircularSector`, `CircularSegment`, `Ellipse`, `Annulus`, `Rhombus`, `Plane2d`, `Line2d`, `Segment2d`, `Polyline2d`, `Triangle2d`, `Rectangle`, `Polygon`, `ConvexPolygon`, `RegularPolygon`, `Capsule2d`, `Ring`.
   - Traits: `Primitive2d/3d`, `Measured2d/3d`, `Bounded2d/3d`, `BoundingVolume`, `IntersectsVolume`, `Inset`, `ShapeSample`, `ToRing`, `WindingOrder`.
   - Other: `HalfSpace`, `ViewFrustum`, `Ray2d/3d` and ray casts, `polygon` utilities (`src/lib.rs`, `src/dim3.rs`, `src/dim2.rs`).
   - It depends only on `bevy_math` (+ optional reflect).
2. **Internals.** Pure math. `bevy_mesh` implements `Meshable` for these primitives. `bevy_camera::Frustum` wraps `ViewFrustum`.
3. **Hot paths.** `ViewFrustum` half-space tests, used by culling.
4. **Rust-shaped.** Trait-per-capability (`Bounded3d`, `Measured3d`) over each primitive → V interfaces satisfied implicitly, or plain functions per type. Sum type `Primitive3d` for dynamic use.
5. **sokol.** None.
6. **V-way.** Keep it in `volery.pkg.math` or a separate `volery.pkg.shape` (D4). Plain structs, no heap.
7. **Tests.** `bounding/*`, `raycast2d/3d`, `polygon`, `sampling` tests. Run `math/render_primitives` and `math/custom_primitives` as visual checks.

---

## 10. Input for decisions

### 10.1 D3 — vlib sokol vs vendored upstream

**Evidence (vlib).**
- `vendor/sokol/sokol_gfx.h` has 19 931 lines. `git log` in `/Users/mohammed/v` shows the last upstream sync as `ef0457d6e3 2024-08-01 "sokol: update to match upstream at c0e0563"`. Later commits are V-local: GL error printing (2025-06), multiwindow (2026-08-25), and Skia/gg work (2026-11-06).
- API generation markers:
  - `SG_NUM_SHADER_STAGES = 2` with `SG_SHADERSTAGE_VS/FS` (`:1643,2070`);
  - `sg_bindings { vertex_buffers[8], vertex_buffer_offsets[8], index_buffer, vs, fs }` (`:2736-2745`);
  - `sg_shader_desc { attrs, vs, fs }` (`:3040-3046`);
  - `sg_attachments` object (`:1613`);
  - storage buffers read-only (`:5204-5212`, validation message `:3683`);
  - `sg_draw(base_element, num_elements, num_instances)` only (`:4115`);
  - backends GLCORE, GLES3, D3D11, METAL_*, WGPU, DUMMY. **No Vulkan.**
  - No compute stage, `sg_dispatch`, `sg_view`, storage images, `sg_draw_ex` or `sg_copy_buffer_to_buffer`.
- **V patches:** 32-bit int vertex formats (`:1160,2185`); `sg_v_flush`, `sg_v_read_image`, `sg_v_write_image` (synchronous readback/upload, `:3992-4015`); `sg_v_mtl_set_shader_compile_options` (`:4006`).
- `v shader` pins sokol-shdc `0d91b038` (`cmd/tools/vshader.v:21`). `vlib/sokol/gfx/gfx.c.v` wraps that old API (e.g. `make_attachments`, `apply_uniforms(stage, …)`).

**Upstream** (CHANGELOG.md, fetched 2026-11-08):

| Date | Change |
|---|---|
| 2024-11-07 | Bindings cleanup, stage split removed |
| 2025-03-08 | Compute |
| 2025-05-24 | Storage images |
| 2025-08-23 | `sg_view`; `sg_attachments` removed |
| 2025-09-29 | Higher binding limits |
| 2025-10-04 | `sg_draw_ex` with `base_vertex`/`base_instance` |
| 2025-12-02 | Experimental Vulkan |
| 2026-10-04 | `sg_copy_buffer_to_buffer`, staging buffers, `sg_copy_buffer_to_image` |
| 2026-10-12 | Fragment-stage storage-buffer writes |

No indirect-draw entry was found anywhere in the CHANGELOG **(unverified against the header itself)**.

**Implication.** Every Phase 11 item (GPU preprocessing, mip generation, OIT, occlusion culling, bloom mips) and much of Phase 7 (mip-chain render targets, depth-only views) need upstream. Even Phase 5 benefits: `sg_draw_ex` lets batching match Bevy's `first_instance` model, and the cleaned-up bindings fit a flat slot model.

**Recommendation.** **Vendor upstream** sokol_gfx under `volery/render/thirdparty`. Write Volery's own thin C bindings (`fn C.sg_*`) inside `volery.pkg.render` only. Pin a matching sokol-shdc. Port the V readback patch (`sg_v_read_image`/`sg_v_flush`, about 100 lines per backend) for the screenshot CI harness.

**Risks.**
- A program that imports both `gg`/`vlib/sokol` and Volery will link two `sg_*` symbol sets. Prefix the vendored copy through `SOKOL_API_DECL` macro renaming, or forbid importing `gg` **(unverified: symbol clash not tested)**.
- Indirect draws still need an upstream contribution or a local patch. Until then, cap `GpuPreprocessingMode` at `PreprocessingOnly`.

### 10.2 D5 — shader language and import model

**What Bevy 0.20 does.**
- WESL only (GLSL removed, SPIR-V passthrough kept).
- Imports are module paths derived from asset or embedded paths.
- `@if`/`@elif`/`@else` attach to declarations, struct members, parameters, imports and statements.
- Defs come from three places: global (device-derived), per pipeline key (`descriptor.vertex.shader_defs`), and per-shader library defs over the import closure.
- `Int`/`UInt` defs become `constants::NAME` **and** a same-named boolean flag (`shader_cache.rs:226-288`).
- Binding numbers are often constants (`@group(constants::MATERIAL_BIND_GROUP)`).
- One compiled module per `(shader, def-set)`.
- Bevy's own shaders total 163 `.wesl` files with about 1138 `@if`.

**Consequences for Volery.**
1. Porting Bevy's shaders is either a one-time translation of 163 WESL files to the chosen source language, or the adoption of WESL itself. WESL → WGSL → (Tint/naga) → SPIR-V → SPIRV-Cross (as sokol-shdc does) works in principle. Note that sokol-shdc's input is GLSL, so a WGSL front end means a custom pipeline **(unverified whether current shdc accepts WGSL)**.
2. If D5 keeps "GLSL 450 + sokol annotations", mirror WESL's **semantics**, not its syntax. That means module-path imports, an `@if`-like conditional over *declarations* (a V-side preprocessor that understands GLSL top-level declarations, or plain `#if` blocks generated from defs), a virtual `constants` module emitted as `const int NAME = v;`, and library-def scoping over the import closure.
3. Binding numbers: sokol-shdc assigns `layout(binding=N)` slots per resource kind. Volery fixes slot ranges per Bevy group (view, view arrays, mesh, material) and passes them through `constants`-style defines.
4. **Build-time permutation set.** The pipeline-key → def mapping is ordinary V code (`specialize`). Run it at build time over a key manifest (keys observed in a recorded run, plus declared keys per material) to enumerate permutations for sokol-shdc. This is the "asset processor compiles reachable permutations" layer in the spec.

**Recommendation.** Settle D5 together with D3. Upstream shdc and the upstream API must match.

### 10.3 Material encoding via V attributes (verified)

Checked in V 0.5.2 (`/tmp/volery-vcheck-render/schema.v`, `attrs.v`, `misc.v`):
- `@[attribute] struct Uniform { binding int }`, `struct Texture { binding int; dimension TexDim; filterable bool }`, `struct Sampler { binding int }`, and a struct-level `@[Material(bind_group_data: 'CoolKey')]` all work.
- `$for f in T.fields { $for a in f.attributes { $if a is Texture { a.binding, a.dimension } } }` prints `tex: texture @binding(1) dim=cube filterable=true`, and the struct-level schema reads through `$for a in T.attributes`.
- **Limits:**
  - schema fields cannot have defaults (`error: attribute schema field Texture.filterable cannot have a default value`), and every field must be passed (`missing field dimension`);
  - the legacy `@[uniform: 0]` still works through `f.attrs []string` but warns "Unvalidated attributes are deprecated" (see `/Users/mohammed/v/doc/custom_attributes.md`).
- Comptime layout: `$if f.typ is f32 / Vec4` with offset arithmetic plus `vmemcpy(&buf[off], &m.$(f.name), n)` produced a correct std140 blob (color at 0, roughness at 16, size 32).
- `@[aligned: 16]` gives C layout, **not** std140 (`Vec3A`+`f32` puts the `f32` at offset 16, while std140/WGSL puts it at 12). So a generated packer, or a comptime check that the layouts are equal, is required.

**Proposed encoding.**
```v
@[Material(fragment: 'shaders/custom.glsl', alpha: .opaque)]
struct CustomMaterial {
    color      LinearRgba    @[Uniform(0)]
    roughness  f32           @[Uniform(0)]          // same binding → merged block
    color_tex  ?ImageHandle  @[Texture(1, .d2, true); Sampler(2)]   // none → FallbackImage
    is_shaded  bool          @[Key(1)]              // packed into material_key bits
}
```
- A generic `register_material[T]()` creates: the layout-entry list, the slot map, `pack_uniforms(&T, mut []u8)`, `material_key(&T) u64`, and `prepare(&T, images) !PreparedMaterial` (returns a `RetryNextUpdate` error while images load).
- Separate small schemas (`Texture`, `TextureDim`, `Sampler`, `Storage`, `Key`) keep the required-fields rule tolerable.
- Struct-level `Uniform(n)`/`Data(n)` conversion attributes (Bevy's `uniform(N, Converted)`) become an optional method `to_uniform() U`.

---

## 11. Spec and roadmap divergences

| Spec / roadmap says | Bevy 0.20.1 code says | Action |
|---|---|---|
| "`PipelineCache` that compiles asynchronously and **serves a fallback until ready**" (spec, Rendering core) | No fallback. Items with pending pipelines are skipped (`render_phase/mod.rs:2270-2278`). Compile is synchronous on macOS (`pipeline_cache.rs:1077-1090`) | Fix spec wording |
| "Phases: opaque, alpha-mask, **transmissive** and transparent for 3D" (core) | `Transmissive3d` lives in `bevy_pbr/src/transmission/phase.rs` and is opt-in via `ScreenSpaceTransmission` | Move to Phase 7/11 (pbr) |
| Render schedule "prepare, queue, sort, render" (spec, roadmap Phase 5) | Actual order: ExtractCommands → PrepareAssets/PrepareMeshes → CreateViews → **Specialize** → PrepareViews → Queue (QueueMeshes, QueueSweep) → PhaseSort → **Prepare** (after sort: batching writes buffers in sorted order) → Render → Cleanup → PostCleanup (`lib.rs:186-370`) | Phase 5 spec should copy the real sets, including Specialize and Prepare-after-sort |
| Spec implies a per-frame queue | 0.20 is retained: bins, sorted items and specialisations persist, driven by `DirtySpecializations` | Make retention a Phase 5 design requirement |
| D5 "GLSL 450 + sokol annotations with WESL-style imports"; spec "written in WESL since 0.20" | WESL only, GLSL **removed**, `constants::` module, `@if` on declarations | D5 must say whether Bevy shaders are translated once or WESL is consumed |
| Foundation table: compute, storage images, views "Use directly" | True upstream only. vlib lacks all three (§10.1) | D3 → vendor upstream |
| Indirect draws "Not confirmed" | Upstream CHANGELOG has none (unverified in header). Bevy's default `GpuPreprocessingMode::Culling` needs them | Keep in gap register. Plan for `PreprocessingOnly` |
| "Multiple cameras per window" | Also needs `CameraOutputMode::Write{blend_state}`, a shared main texture per target, and compositing-space resolution (`view/composition.rs`) | Add to Phase 5 camera scope |
| Crate map has no `bevy_shape` | New crate split from `bevy_math` | Add a row (`volery.pkg.shape` or inside `volery.pkg.math`, D4) |
| Crate map has no `bevy_extract` | Generic extraction crate (`extract-extract.md`) | Add a row (pure V, Low risk) |
| Roadmap Phase 5 acceptance "`3d/3d_shapes` with an unlit material" | `3d_shapes` uses `StandardMaterial` + `PointLight` | Use `shader/shader_material` or `3d/vertex_colors`-style unlit for Phase 5. Run `3d_shapes` in Phase 7 |
| Roadmap "`camera/` multi-camera and render-to-texture examples" | Those live in `3d/` (`split_screen`, `render_to_texture`, `camera_sub_view`, `two_passes`); `camera/` holds controllers and projections | Fix names |
| `Tonemapping` under core_pipeline | Moved to `bevy_render::view` (`view/mod.rs:283`) | Module placement |
| Spec "Typed GPU errors with recover, stop or ignore" | Matches (`error_handler.rs:20`), but sokol cannot detect device loss | Recovery is only possible for explicit failures. Note in gap register |
| Material bind group "2" (Bevy docs, `bind_group.rs:153`) | `MATERIAL_BIND_GROUP_INDEX = 3` (`bevy_pbr/src/material.rs:75`) | Use 3 / `constants::MATERIAL_BIND_GROUP` |

---

## 12. Examples (from `Cargo.toml` `[[example]]`)

- **3d basics (Phase 5/7):** `3d_scene`, `3d_shapes`, `3d_viewport_to_world`, `generate_custom_mesh`, `vertex_colors`, `texture`, `parenting`, `orthographic`, `transparency_3d`, `two_passes`, `render_to_texture`, `split_screen`, `camera_sub_view`, `visibility_range`, `wireframe`, `lines`, `anti_aliasing`, `tonemapping`, `color_grading`, `post_processing`, `occlusion_culling`, `order_independent_transparency`, `mesh_ray_cast`. There are 68 `3d/` examples in total.
- **camera (12):** `2d_on_ui`, `2d_screen_shake`, `2d_top_down_camera`, `camera_orbit`, `custom_projection`, `first_person_view_model`, `free_camera_controller`, `pan_camera_controller`, `pan_orbit_camera_cad`, `pan_orbit_camera_minimal`, `pan_orbit_camera_ortho`, `projection_zoom`.
- **shader (19):** `animate_shader`, `array_texture`, `automatic_instancing`, `compute_shader_game_of_life`, `extended_material`, `extended_material_bindless`, `fallback_image`, `gpu_component_array_buffer`, `gpu_readback`, `pipeline_constants`, `shader_defs`, `shader_material`, `shader_material_2d`, `shader_material_2d_bindless`, `shader_material_bindless`, `shader_material_screenspace_texture`, `shader_prepass`, `sprite_material`, `storage_buffer`.
- **shader_advanced (13):** `compute_mesh`, `custom_phase_item`, `custom_post_processing`, `custom_render_phase`, `custom_shader_instancing`, `custom_vertex_attribute`, `deferred_raymarch`, `fullscreen_material`, `manual_material`, `mesh_shader_intro`, `render_depth_to_texture`, `specialized_mesh_pipeline`, `texture_binding_array`.
- **2d shapes and meshes:** `2d/2d_shapes`, `2d/mesh2d`, `2d/mesh2d_arcs`, `2d/mesh2d_manual`, `2d/mesh2d_vertex_color_texture`, `2d/mesh2d_alpha_mode`, `2d/mesh2d_repeated_texture`, `2d/wireframe_2d`, `math/render_primitives`, `math/custom_primitives`.
- **Window/CI harness:** `window/clear_color`, `window/window_settings`, `window/screenshot`, `window/multiple_windows`, `app/headless_renderer`.

**Suggested Phase 5 acceptance set** (works on vlib-or-upstream sokol without compute):
- `window/clear_color`
- `3d/vertex_colors`, or `shader/shader_material` with an unlit material
- `3d/generate_custom_mesh`
- `3d/orthographic`
- `3d/two_passes`
- `3d/render_to_texture`
- `3d/split_screen`
- `camera/custom_projection`
- `shader/shader_defs`
- `shader/animate_shader`
- `shader/fallback_image`
- `shader_advanced/specialized_mesh_pipeline`
- `shader_advanced/custom_phase_item`
- `window/screenshot`

**Need compute (upstream sokol only):** `compute_shader_game_of_life`, `gpu_readback`, `storage_buffer` (read-write), `compute_mesh`, `occlusion_culling`.

**Need features sokol lacks:** `texture_binding_array` (binding arrays), `mesh_shader_intro`, and `occlusion_culling` (indirect).
