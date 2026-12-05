# Todo: Phase 13 — Tooling and content pipeline

Written 2026-12-05. [Plan and decisions](05-12-26-phase-13-tooling-and-content-pipeline-plan.md).
Spec: [phase-13-tooling-and-content-pipeline.md](../../docs/phases/phase-13-tooling-and-content-pipeline.md).
Tick each item here, in the spec's task list (§5) and in the roadmap's Progress in the same commit.

## T1 — tracing and diagnostics

- [x] **T13a — Chrome trace and ECS spans.** `-d volery_trace` span events in `log`
  (no cost without it); `schedule`, `system`, `system_commands`, `extract`, render
  node and `frame` spans; `TRACE_CHROME` writer flushed on `AppExit`. Tests: event
  order and nesting per thread, JSON shape; a disabled build emits nothing.
  Done 2026-12-05: `pkg/log/trace.v` (`trace_span`, `start_chrome_trace`,
  `flush_trace`, `finish_trace`), log spans recorded too; `LogPlugin.chrome_trace`
  with a shutdown hook and `at_exit`. Flags as `docs/features.md` maps Bevy's
  (corrected in T13b): spans with `-d volery_trace`, the Chrome file started by
  `LogPlugin` with `-d volery_trace_chrome`. Spans: `frame`, `sub app`, `extract`,
  `schedule`, each system by name, `system_commands`, render `prepare_view`,
  `main_pass` and post-processing stages. `trace_test.v` passes with and without
  the flag (4 tests); `examples/app/headless.v` with `-d volery_trace` writes 44
  nested events that load as JSON.
- [x] **T13b — Tracy.** Vendor the Tracy client, `internal/tracy` C API binding,
  zones from spans, `FrameMark`, `-d volery_trace_tracy`. Test: build and a run
  with no profiler attached.
  Done 2026-12-05: `vendor/tracy` v0.15.0 (`f2a4f25`), `tools/deps.vsh --tracy`
  builds `libtracy.a` (about 4 s); `internal/tracy` (allowlisted for `log`) is
  inert without the flag. Spans and log spans open zones with their argument
  as zone text; `App.update` ends with `FrameMark`. `trace_test.v` passes in
  the plain, chrome, tracy and tracy+chrome builds; `examples/app/headless.v`
  built with Tracy runs and exits with no profiler attached (659 Tracy symbols
  linked). Viewing in the Tracy GUI is left to a person (non-macOS todo's
  "needs a person" list).
- [x] **T13c — diagnostics parity.** `DiagnosticPath`, `Diagnostics` param buffer
  (last write wins), `RegisterDiagnostic`, enable/disable, Bevy's EMA and
  history rules, `SystemInformationDiagnosticsPlugin` (macOS, Linux, Windows
  code), CPU render diagnostics; `custom_layer` sink. Examples
  `diagnostics/custom_diagnostic`, `diagnostics/enabling_disabling_diagnostic`,
  `app/log_layers`.
  Done 2026-12-05: `pkg/diagnostic` rewritten to Bevy's shape (timestamped
  measurements, time-based EMA, cached sum with Bevy's NaN/infinity rules,
  `Diagnostics` param over `Deferred[DiagnosticsBuffer]`, `register_diagnostic`,
  `DiagnosticsPlugin` in `DefaultPlugins`, `LogDiagnosticsState` filters and
  Bevy's line format); `SystemInfo` and `SystemInformationDiagnosticsPlugin`
  (sampler thread every 200 ms, stopped by a shutdown hook) on the new
  `internal/sysinfo` (macOS mach/sysctl, Linux `/proc`, Windows APIs; off with
  `-d volery_no_sysinfo_plugin`). `custom_layer` already existed. 14 tests pass
  in the default and `volery_no_sysinfo_plugin` builds; the three examples
  and `log_diagnostics` run and exit. CPU render diagnostics move to T13e,
  where the overlay presets read them.

## T2 — dev_tools

- [x] **T13d — FPS overlay.** `FpsOverlayPlugin`, `FpsOverlayConfig`,
  frame-time graph UI material (GLSL port). Example `dev_tools/fps_overlay`.
  Done 2026-12-05: `dev_tools.fps_overlay` (Bevy's systems, sets and run
  conditions) and `dev_tools.frame_time_graph` (`shaders/dev_tools/frame_time_graph.glsl`).
  UI materials gained one optional image per node (`MaterialNode.image`, Bevy's
  `#[texture]` field); the frame times live in a 120×1 rgba32_float image instead
  of Bevy's storage buffer, so the graph also draws on GL 4.1. Tests: graph config,
  value layout, both programs on every dialect; overlay text `50.00` at 50 fps,
  restyling, hiding and resizing; material image extraction. The example runs
  with its pending CI recipe on Metal (screenshot reviewed by eye: green
  `FPS: 60.00`, equal yellow bars at 60% height, as Bevy's shader gives for
  constant frame times). Pinned-V pitfall found: a system field named `labels`
  breaks `RunMain`'s `.labels.clone()` in the C output (renamed).
- [x] **T13e — diagnostics overlay and small tools.** `DiagnosticsOverlayPlugin`
  with presets and statistics; CPU render diagnostics (`RenderDiagnosticsPlugin`,
  render-world values copied into the main store; moved from T13c); `states::log_transitions`, `picking_debug`,
  `easy_camera`, `easy_screenshot`.
  Done 2026-12-05: `dev_tools.diagnostics_overlay` (plane, panels built on
  `Add[DiagnosticsOverlay]`, rebuilt every second, drag, collapse and
  bring-to-front observers; `fps()` preset; `mesh_and_standard_material()` lists
  render asset counts and the main pass's CPU time, since Volery has no slab
  allocators); `render.RenderDiagnosticsPlugin` (CPU time per stage as
  `render/<stage>/elapsed_cpu`, no GPU timings: D14) and
  `render.RenderAssetDiagnosticPlugin[G]`; `dev_tools.states.log_transitions[S]`,
  `dev_tools.easy_camera`, `dev_tools.easy_screenshot` (PNG only, no screen
  recording), `dev_tools.picking_debug`. Found and fixed an ECS bug: removing
  an only child's `ChildOf` and re-inserting it in one batch detached it (stale
  sources in the emptied `Children`'s removal hook). Tests pass for every new
  module, `pkg/render/diagnostic_test.v` and the hierarchy-related ECS tests.

- [x] **T13f — schedule data.** `SerializeSchedulesPlugin` with Bevy's output
  shape. Example `dev_tools/schedule_data`.
  Done 2026-12-05: `ecs.Schedule.snapshot` / `World.schedule_snapshot` /
  `World.schedule_labels` (read-only graph view: systems with accesses and
  conditions, sets, hierarchy and dependency edges, ambiguities with their
  components; BRP's `schedule.graph` will reuse it); `dev_tools.schedule_data`
  writes Bevy's `AppData` RON with ron's default four-space indent
  (`reflect.Value.to_ron_with`). Tests: snapshot, Bevy's
  `collects_all_schedules`, the plugin writing once; the example writes 558
  lines for `DefaultPlugins`.

## T3 — remote (BRP)

- [x] **T13g — transport.** `pkg/remote`: HTTP/1.1 server thread, JSON-RPC 2.0
  (single, batch, errors), `RemotePlugin`, `RemoteHttpPlugin`, `RemoteLast`,
  method table, `reflect.Value ⇄ JSON`, `rpc.discover`.
  Done 2026-12-05: `remote.v` (error codes, `BrpError`, method table with
  instant and watching handlers, mailbox channel, `RemoteLast` after `Last`,
  Bevy's three request systems), `http.v` (accept thread with a 200 ms stop
  check, keep-alive connections, batches, `+watch` as chunked SSE, extra
  headers, `HostAddress`/`HostPort`), `json.v` (own reader keeping integers
  exact, since vlib's turns them into f64; writer with serde_json's float
  format; Bevy's value shapes), `rpc.discover` (OpenRPC 1.3.2). `reflect`
  gained `Value.is_f32` (to widen f32 as Bevy does), enum variants from strings
  and `null` for unit structs. 7 tests incl. an HTTP round trip on a real socket.
- [x] **T13h — world methods.** Components, resources, query, spawn, despawn,
  reparent, mutate, list, `trigger_event`, `write_message`, error codes.
  Done 2026-12-05: `pkg/remote/world_methods.v`, the 16 `world.*` instant
  methods with Bevy's parameters, result shapes (lenient/strict
  `get_components`, query rows with `has`, `option: "all"`), error codes and
  messages; `register_event[E]` / `register_message[M]` add Bevy's
  `ReflectEvent` / `ReflectMessage` type data. `ecs/reflect_access.v` adds
  id-based helpers (resource entity, mark changed, an entity's component ids,
  component id by type index). Tests: spawn, get (lenient and strict),
  mutate, list, remove, insert, despawn, query (has, with, option all,
  strict), reparent, resources, events.
- [x] **T13i — watching.** `+watch` methods and `world.observe+watch` over SSE.
  Done 2026-12-05: `pkg/remote/watch_methods.v`: `world.get_components+watch`
  (changed since the previous run, `removed`, lenient errors),
  `world.list_components+watch` (`added`, `removed`), `world.observe+watch`
  (an observer per `event[@entity]` key recording into a buffer drained each
  frame); watching handlers get a `WatchState` (last-run tick, removal
  cursors: Bevy's system `Local`s). New ECS id helpers: component ticks,
  removal cursors. Tests: each watcher frame by frame, and SSE over a socket.
- [x] **T13j — schema and schedules.** `registry.schema`, `schedule.list`,
  `schedule.graph`, render-world server on 15703. Examples `remote/server`,
  `remote/client`.
  Done 2026-12-05: `pkg/remote/schema.v` (Bevy's `JsonSchemaBevyType` keys and
  filters, reflect types Component/Resource/Event/Default/Serialize/Deserialize),
  `schedule.list`, `schedule.graph` (the `schedule_data` shape as JSON, newtype
  indices unwrapped); the render sub-app gets methods, mailbox and request
  systems, `RemoteHttpPlugin` a second server on 15703; `AppExit` writable
  from JSON (`"Success"`, `{"Error": n}`); `encode_pretty`. Derived type paths
  now drop V's `volery.pkg.` prefix: V named engine types `volery.pkg.app.AppExit`
  in apps but `app.AppExit` in module tests, so scene files and BRP paths
  differed between the two (`reflect.v_name_to_path`). The examples run
  together on Metal: the client's queries answer on both ports and its
  `AppExit` ends the server with exit code 0.

## T4 — asset I/O and processor

- [x] **T13k — readers, writers and sources.** `AssetReader`, `AssetWriter`,
  sources and builders, extra sources, custom readers. Examples
  `asset/extra_source`, `asset/custom_asset_reader`.
  Done 2026-12-05: `pkg/asset/io.v` (blocking reader/writer interfaces; file,
  memory and embedded implementations; `AssetSource` with processed
  reader/writer slots; `AssetSourceBuilder.platform_default`,
  `default_reader`; `register_asset_source` before or after `AssetPlugin`);
  the server reads assets and `.meta` files through the path's source.
  4 io tests and every `pkg/asset` test pass; both examples run on Metal with
  pending screenshot recipes.
- [x] **T13l — meta, hashes, savers, transformers.** Full `AssetMeta`, two-pass
  parse, blake3 hashes as Bevy's, `AssetSaver`, `AssetTransformer`,
  `save_using_saver`. Examples `asset/asset_saving`, `asset/asset_settings`.
  Done 2026-12-05: `pkg/asset/meta.v` (`AssetMeta` with Load/Process/Ignore and
  `processed_info`, Bevy's four-space RON, `get_asset_hash` and
  `get_full_asset_hash` as Bevy's blake3), `saver.v` (`SaveOutput`,
  `save_using_saver` writing the asset and a `.meta` that loads it back),
  `transformer.v` (`TransformedAsset`), `AssetServer.load_with_settings`;
  `image`: `ImageSaver` (PNG), Bevy's `.meta` form of `ImageLoaderSettings`
  (reads Bevy's own `bevy_pixel_dark_with_meta.png.meta`), `Image.set_color_at`;
  `camera.Camera.viewport_to_world_2d`. Pinned-V pitfall: an array literal of
  `AssetHash` values (`[h]`) arrives as garbage; built with `<<`. Tests: meta,
  hashes, Bevy's meta file, settings round trip, save then load back; both
  examples run on Metal (asset_settings shows the three samplings as Bevy's).
- [x] **T13m — processor.** `AssetProcessor`, `Process`,
  `LoadTransformAndSave`, default processors, `imported_assets`, transaction
  log and recovery, gated reads, reprocessing on change. Example
  `asset/processing/asset_processing`.
  Done 2026-12-05: `pkg/asset/processor.v` (`AssetMode.processed` on
  `AssetPlugin` with `processed_file_path`; `register_load_transform_and_save`
  named `LoadTransformAndSave<L, T, S>` with short type names as Bevy's;
  `set_default_processor` by extension; a startup system runs the processor
  on a thread; the `log` file's Begin/End lines and recovery of unfinished
  assets; hashes skip unchanged assets and dependencies; processed `.meta`
  with `processed_info`; reads from the default source wait for processing;
  `LoadContext.load_value` / `load_value_with_settings`, which process
  dependencies first and record them; watching reprocesses edited sources
  and, transitively, the assets that read them). Test ports Bevy's example
  (outputs `aX`, `b`, `caXb`, `dcaXbeE`), skips, edits, recovery, loading and
  watching; the example prints Bevy's values, skips on the second run and
  reprocesses with `--watch`.
- [x] **T13n — HTTP sources.** `http://` / `https://` with optional cache.
  Example `asset/web_asset`.
  Done 2026-12-05: `pkg/asset/web` (`volery.pkg.asset.web`, its own module so
  only users build `net.http`): `WebAssetPlugin` with Bevy's warning,
  `WebAssetReader` for both the reader and the processed reader, 404 as not
  found and other statuses as HTTP errors, `.meta` fetched next to the asset;
  sources compiled in with `-d volery_http` / `-d volery_https`, and
  `-d volery_web_asset_cache` keeps downloads in `.web-asset-cache/`
  (FNV-1a names; Bevy uses Rust's `DefaultHasher`). Tests use a local HTTP
  server (reader, statuses, a load whose served `.meta` sets the settings,
  the cache). `asset/web_asset` shows Bevy's bird downloaded over HTTPS on
  Metal; built without the flag it says how to run it.

## T5 — textures

- [x] **T13o — image layout and compressed formats.** Mips, layers, views,
  block-compressed `TextureFormat`s, `CompressedImageFormats`, GPU upload of
  every mip and layer.
  Done 2026-12-05: `pkg/image/texture_format.v` (wgpu's formats that sokol
  samples: the uncompressed ones, BC1–BC7, ETC2/EAC, ASTC 4×4; block sizes,
  `surface_size`, `CompressedImageFormats`, `TextureDataOrder`,
  `TextureViewDimension`); `Image.mip_level_count`, `data_order`,
  `texture_view_descriptor`, mip sizes, layer-major to mip-major reordering,
  `reinterpret_stacked_2d_as_array`; `render`: `image_pixel_format`,
  `image_texture_descriptor` (2D, array, cube, 3D), `TextureDescriptor.image_format`,
  a clear error for formats the device cannot sample, and
  `RenderCapabilities.compressed_image_formats`. Gaps (sokol has none):
  sRGB BC1/BC2/ETC2 RGB8A1, ASTC sizes other than 4×4 and HDR ASTC, cube
  arrays, 1D views. Tests: sizes, families, reordering, stacking, uploads on
  the dummy device; a hand-built 64×64 BC1 image with 7 mips draws on Metal.
- [x] **T13p — KTX2 and DDS.** Pure-V containers, zstd and zlib
  supercompression. Example `shader/array_texture`.
  Done 2026-12-05: `pkg/image/ktx2.v` (header, level index, Zstandard via
  `volery.internal.zstd` (vendor/zstd v1.5.7, built by `tools/deps.vsh`) and
  zlib via vlib, Bevy's Vulkan format table and its R8/RG8 sRGB and RGB8
  transcodes, layers, cube faces and 3D), `pkg/image/dds.v` (legacy D3D and
  DX10 DXGI headers, cube maps and arrays, RGB8 expansion), sRGB BC1/BC2
  decoded to sRGB RGBA8 on the CPU (`bc_decode.v`; sokol has no format),
  Bevy's "Format not supported by this GPU" check against the device's
  formats (set by `render` once the device is up); `ImageFormat` and
  `ImageFormatSetting` `ktx2`/`dds`; `ImageLoaderSettings.array_layout`
  (`ImageArrayLayout`: row count/height, grid count/size) with Bevy's `.meta`
  form. `pbr`: custom materials whose shader reads the view's lighting get
  the lights, shadows and environment bound (Bevy's mesh view bind group).
  Tests: KTX2 (BC7 mips with zstd, zlib array, RGB8 cube, R8 sRGB, Basis
  rejected), Bevy's `dds_skybox`, DX10 array, DXT1 sRGB decode, BC2 alpha,
  layouts. `shader/array_texture` draws the four layers lit on Metal; the
  tag is read in the vertex stage (sokol binds the mesh buffer to one
  stage). Pinned-V pitfall: an anonymous fn in the example's `Setup` made
  its `Mesh3d` spawns vanish; it uses a named settings function.
- [x] **T13q — Basis and EXR.** Transcoder and tinyexr bindings, loaders.
  Done 2026-12-05: vendor/basis_universal (v1_60, transcoder only, its KTX2
  off) and vendor/tinyexr (3.4.0, with stb's zlib) built on request by
  `tools/deps.vsh --basis` / `--exr`; `internal/basisu` (C glue over the C++
  transcoder) and `internal/tinyexr`, both behind Bevy's feature flags
  (`-d volery_basis_universal`, `-d volery_exr`) and failing clearly
  without them. `image`: `basis_buffer_to_image` and the `basis` format with
  Bevy's target choice (ASTC 4×4, BC7, ETC2, RGBA8), KTX2 without a Vulkan
  format read through its DFD (UASTC transcoded per slice, ETC1S as ETC2
  RGB8; BasisLZ rejected as in Bevy), `ExrTextureLoader` (`rgba32_float`) and
  `encode_exr`. Tests in both builds: the transcoder on Basis's own
  `kodim01_mipmapped.basis` at each target, UASTC/ETC1S DFD files, EXR round
  trip and tinyexr's sample. All 20 KTX2 files in Bevy's assets load with
  the expected sizes (checked once, not a committed test).
- [x] **T13r — CompressedImageSaver.** Encoders per decision 1, mipmaps, KTX2 +
  zstd output. Example `asset/compressed_image_saver`.
  Done 2026-12-05: vendor/bc7enc_rdo and vendor/astc-encoder 5.7.1 (no
  SIMD) built on request by `tools/deps.vsh --texcomp`, bound in
  `internal/texcomp` behind `-d volery_compressed_image_saver`.
  `image`: `CompressedImageSaver` with Bevy's settings (normal map, alpha
  modes, mipmaps) and format choice (BC7, BC4, BC5 for normal maps; ASTC
  4×4 with `VOLERY_COMPRESSED_IMAGE_SAVER_ASTC`), Lanczos3/triangle mips in
  linear space (`mipmaps.v`), a KTX2 writer with zstd and a DFD
  (`ktx2_write.v`), `ImageLoaderSettings.texture_format` (wgpu names) and
  `ImagePlugin` registering Bevy's `LoadTransformAndSave<ImageLoader,
  IdentityAssetTransformer<Image>, CompressedImageSaver>` processor
  (`asset.IdentityAssetTransformer`, `asset.has_processor`; short type
  paths now shorten generic arguments). Gaps: BC6H and HDR ASTC (HDR is
  written uncompressed), ASTC sizes other than 4×4, signed 8-bit formats.
  Fixed on the way: image textures reported sRGB to StandardMaterial's
  linear check (`TextureDescriptor.is_srgb`). `asset/compressed_image_saver`
  downloads Bevy's GroundSand005 textures and `.meta` files, processes them
  in 21 s and draws the parallax-mapped sphere on Metal.

## T6 — shaders, reflection, hot patching

- [x] **T13s — `.glsl` hot reload.** Shader modules as assets, variant
  invalidation by import hash, pipeline rebuild, last good pipeline on error.
  Done 2026-12-05: with `-d volery_hot_reload`, `render` looks at the shader
  sources every 300 ms (`poll_shader_reload` before the pipeline queue);
  `VariantTable.reload_changed` reloads the `.glsl` files of a source table
  and recompiles each variant made so far whose composed source changed (an
  edited module or one it imports), keeping the last good variant when the
  new one does not compose or compile; `PipelineCache.rebuild_shader_pipelines`
  recreates the render and compute pipelines of each recompiled variant in
  place (ids kept, the old pipeline kept on failure); errors log once.
  Not Bevy's shader assets: Volery's shaders are compiled from source
  tables, so the tables are what reload. Test: an import edit recompiles
  only its importer, a broken edit keeps the last good variant. On Metal,
  `shader/array_texture` built with the flag logged one error for a broken
  edit, then turned magenta on the next edit (one pipeline rebuilt).
- [x] **T13t — function reflection.** `DynamicFunction`, `FunctionRegistry`,
  methods by comptime, arity helpers. Example `reflection/function_reflection`.
  Done 2026-12-05: `volery.pkg.reflect.func` (`ArgList` of owned values,
  references and mutable references with their types; `Return`;
  `SignatureInfo`; `DynamicFunction` with overloads picked by argument count
  and types; `DynamicFunctionMut`; arity helpers `function0`–`function3`,
  `action1`, `method_mut1`, `method_ref0`; `FunctionRegistry` and
  `AppFunctionRegistry` with `register_function`). Not comptime methods:
  V cannot call a method with arguments taken from a list at compile time,
  so methods are wrapped as closures (the arity helpers). Test and the
  example port every call of Bevy's example.
- [x] **T13u — doc reflection.** `tools/reflect_docs.vsh`, `-d
  volery_reflect_docs`, docs in `TypeInfo` and `registry.schema`.
  Done 2026-12-05: `tools/reflect_docs.vsh` reads the `//` comments right
  above each struct, enum, sum type and interface in pkg/ and above their
  fields and variants, and writes the formatted
  `pkg/reflect/docs_generated_d_volery_reflect_docs.v` (2537 types; a
  `match` keyed by type path, 262 MB and 8 s to build a test with it);
  `--check` reports a stale table. `reflect`: `TypeDocs`, `docs_of`,
  `TypeInfo.docs`, `TypeInfo.variant_docs`, `FieldInfo.docs` (empty without
  the flag). `registry.schema` adds JSON Schema's `description` when a type
  has docs (only with the flag; Bevy's schema has none). Not by
  `v.parser`: a line reader of the comment lines is enough for V's
  one-declaration-per-line layout. Test in both builds.
- [x] **T13v — hot patching.** `ecs/hotpatching_systems`, one switch for asset,
  shader and code reload, documented limits.
  Done 2026-12-05: `examples/ecs/hotpatching_systems.v` ports Bevy's example
  with `@[live]` on the text system, the click observer and the worker
  thread's `task_duration` (Bevy's `hotpatch::call`). Built with
  `-live -d volery_hot_reload`, one build reloads code, assets and `.glsl`
  shaders (V has no comptime define for `-live`, so the reload switch is
  named alongside it). On Metal, changing the system's string from
  `before` to `after` while it ran showed `after`; V rebuilds the whole
  program as a shared library for each edit, which takes minutes for an
  engine-sized program. Limits documented in the example and
  docs/features.md: only `module main` bodies reload; struct layouts, new
  systems and other modules need a restart.

## T7 — close-out

- [x] **T13w — report.** Bevy test inventory for the new code, report in
  `tasks/`, roadmap status, spec ticked, plan and todo archived.
  Done 2026-12-05: [report](../05-12-26-phase-13-tooling-and-content-pipeline-report.md)
  (what landed, the §6 gates, the Bevy test inventory, gaps carried
  forward); roadmap Done; plan and todo in `tasks/archive/`.
