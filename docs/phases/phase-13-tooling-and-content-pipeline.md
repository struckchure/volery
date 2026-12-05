# Phase 13 — Tooling and content pipeline

> **Status:** done on macOS 2026-12-05 (reviewed Metal references owed; [report](../../tasks/05-12-26-phase-13-tooling-and-content-pipeline-report.md)) · approved 2026-12-05 · Mohammed. The four scope decisions in §8 were taken as recommended (plan decisions 1–4).
> **Roadmap:** [Phase 13](../../roadmap.md#phase-13--tooling-and-content-pipeline--m6) · **Milestone:** M6 Parity minus experimental · **Decisions exercised:** D7 (memory), D8 (errors), D11 (handle lifetime), D12 (task pool), D13 (registration), D14 (sokol gaps)
> **Bevy reference:** `docs/bevy/04-reflect-assets-scenes.md` (§3.4 meta and processor, §6 BRP), `03-app-runtime.md` (§8 diagnostic, §9 log), `08-math-media-platform.md` (§13 dev_tools)
> **Upstream sources:** Bevy 0.20.1 at `.ref/bevy` (`crates/bevy_asset/src/{io,processor,meta.rs,saver.rs,transformer.rs}`, `crates/bevy_image/src/{ktx2.rs,dds.rs,basis.rs,compressed_image_saver}`, `crates/bevy_remote`, `crates/bevy_dev_tools`, `crates/bevy_diagnostic`, `crates/bevy_log`, `crates/bevy_reflect/src/func`, `examples/{asset,remote,dev_tools,diagnostics,reflection,ecs}`)

## 1. Goal

At the end of Phase 13 a Volery developer has Bevy 0.20's tooling: assets are processed ahead of time (`.meta` `Process` entries, `imported_assets/`, transformers and savers, textures compressed to KTX2 with mipmaps), KTX2, DDS and Basis textures load, assets can come from HTTP; a running app can be inspected and edited over the Bevy Remote Protocol; the FPS and diagnostics overlays, schedule export and system-information diagnostics work; schedules and systems show up in a Chrome trace (and Tracy); reflected types expose functions and doc comments; `.glsl` shaders and `@[live]` systems reload while the app runs.

```v
// asset/processing/asset_processing, the shape of Bevy's example
a.add_plugins(volery.DefaultPlugins{
	asset: asset.AssetPlugin{ mode: .processed, watch_for_changes: true }
})
asset.register_loader[TextLoader, Text, TextSettings](mut a, TextLoader{})
asset.register_processor[asset.LoadTransformAndSave[CoolTextLoader, CoolTextTransformer, CoolTextSaver]](mut a, ...)
asset.set_default_processor[...](mut a, 'cool.ron')

// remote/server
a.add_plugins(remote.RemotePlugin{}, remote.RemoteHttpPlugin{}) // 127.0.0.1:15702

// dev_tools/fps_overlay
a.add_plugins(dev_tools.FpsOverlayPlugin{ config: dev_tools.FpsOverlayConfig{ text_color: color.lime } })
```

## 2. Scope

| Area | What | Bevy source |
|---|---|---|
| Asset I/O | `AssetReader` / `AssetWriter` (blocking, D12), `AssetSource` and `AssetSourceBuilder`s, file, memory and embedded sources as readers, extra named sources, custom readers; `AssetMode` (`Unprocessed`, `Processed`); processor-gated reads | `io/` |
| `.meta` | Full `AssetMeta` (`Load`, `Process`, `Ignore`, `processed_info`), `AssetMetaMinimal` first pass, `AssetHash` / full hash (blake3), `META_FORMAT_VERSION` | `meta.rs` |
| Savers and transformers | `AssetSaver`, `SavedAsset`, `ErasedAssetSaver`; `AssetTransformer`, `TransformedAsset`; `save_using_saver` (deferred from Phase 4) | `saver.rs`, `transformer.rs` |
| Processor | `AssetProcessor` (`Initializing → Processing → Finished`), `Process`, `LoadTransformAndSave[L, T, S]`, default processors per extension, `imported_assets/Default`, transaction log and recovery, dependency-aware reprocessing, reprocessing on source change | `processor/` |
| HTTP sources | `http://` and `https://` sources (`WebAssetPlugin`), optional on-disk cache (Bevy's `web_asset_cache`) | `io/web.rs` |
| Images | `Image` gains mip levels, array layers and view dimension (cube, 2D array); compressed `TextureFormat`s (BC1–BC7, ETC2/EAC, ASTC) with block sizes; `CompressedImageFormats` from the device; KTX2 (zstd and zlib supercompression), DDS, Basis loaders; `CompressedImageSaver` (BCn on desktop, ASTC by env var, mipmaps, KTX2 + zstd); EXR (deferred from Phase 4) | `bevy_image` |
| Shader hot reload | `.glsl` modules and imports watched as assets; a change recompiles the affected variants and rebuilds their pipelines | `bevy_shader` (asset reload) |
| Remote (BRP) | `RemotePlugin`, `RemoteHttpPlugin` (127.0.0.1:15702, headers), JSON-RPC 2.0 with batches, the `RemoteLast` schedule, every built-in method: `world.*` (components, resources, query, spawn, despawn, reparent, mutate, list, `trigger_event`, `write_message`), the `+watch` variants over SSE, `world.observe+watch`, `registry.schema`, `schedule.list`, `schedule.graph`, `rpc.discover`; Bevy's error codes; render-world server on 15703 | `bevy_remote` |
| dev_tools | `FpsOverlayPlugin` with the frame-time graph, `DiagnosticsOverlayPlugin` with presets and statistics, `schedule_data` (`SerializeSchedulesPlugin`), `states::log_transitions`, `picking_debug`, `easy_camera`, `easy_screenshot` (no screen recording) | `bevy_dev_tools` |
| Diagnostics | `DiagnosticPath`, `Diagnostics` param with its per-system buffer, `RegisterDiagnostic`, enabling and disabling, `SystemInformationDiagnosticsPlugin` (per-OS through `internal/sysinfo`, no `sysinfo` crate), render diagnostics on the CPU side | `bevy_diagnostic` |
| Log | Chrome trace output (`TRACE_CHROME`), Tracy, spans on schedules, systems, extraction and render passes; `custom_layer` as a user `LogSink` | `bevy_log` |
| Reflect | Function reflection (`DynamicFunction`, `FunctionRegistry`, calling with reflected arguments), doc-comment reflection (`TypeInfo.docs`, field and variant docs) | `bevy_reflect/src/func`, `documentation` feature |
| Hot patching | `@[live]` system bodies (built in Phase 4) checked against Bevy's `ecs/hotpatching_systems`; asset, shader and code reload under the one `-d volery_hot_reload` switch | `bevy_app` hotpatching |

**Already done, not repeated here:** run-time shader compilation (2026-12-01), `RenderDebugOverlay` (Phase 11 T11aj), `infinite_grid` and `ci_testing` (Phases 5–7), `system_stepping` (Phase 3), `@[live]` reload in `module main` (Phase 4 T9).

**Out of scope:** GPU timestamp queries and GPU timings in render diagnostics (Phase 14: sokol has none, D14); screen recording (`easy_screenshot`'s x264 path); `bevy_remote`'s Rust-only client crates; BSN; `inspection` (built on BSN in 0.20); WebGPU/WGSL runtime output (Phase 12 if the web backend needs it).

## 3. Design

### 3.1 Layout

| Module | Adds |
|---|---|
| `volery.pkg.asset` | `io.v` (readers, writers, sources), `meta.v`, `saver.v`, `transformer.v`, `processor/` submodule (`volery.pkg.asset.processor`), `web.v` |
| `volery.pkg.image` | mips, layers, views, compressed formats; `ktx2.v`, `dds.v`, `basis.v`, `exr.v`, `compressed_saver.v` |
| `volery.pkg.remote` | new: `remote.v` (plugin, schedule, registry of methods), `http.v` (server), `json.v` (reflect ⇄ JSON), `builtin.v`, `schema.v`, `open_rpc.v` |
| `volery.pkg.dev_tools` | `fps_overlay/`, `frame_time_graph/`, `diagnostics_overlay/`, `schedule_data/`, `states/`, `picking_debug/`, `easy_camera/`, `easy_screenshot/` |
| `volery.pkg.diagnostic` | paths, param, `system_information.v`, `render.v` |
| `volery.pkg.log` | `trace.v` (span events), `chrome.v`, `tracy.v` |
| `volery.pkg.reflect` | `func/` (`volery.pkg.reflect.func`), docs table |
| `internal/` | bindings per §4 (encoders, zstd, Basis transcoder, Tracy) |

### 3.2 Asset I/O and `.meta`

- **Readers are blocking** (D12): `interface AssetReader { read(path string) ![]u8; read_meta(path string) ![]u8; read_directory(path string) ![]string; is_directory(path string) !bool }`, and `AssetWriter` with `write`, `write_meta`, `remove`, `rename`, `create_directory`. Loaders keep taking bytes (Phase 4); a streaming `io.Reader` is added only if a loader needs it (Basis and KTX2 do not).
- `AssetSources` maps a source name to `{ reader, writer?, processed_reader?, processed_writer?, watcher? }`. `file`, `embedded` and `memory` become ordinary sources; `register_asset_source(mut a, name, builder)` adds extra ones (`asset/extra_source`, `asset/custom_asset_reader`).
- `AssetMeta` is parsed twice as in Bevy: the minimal form to pick the loader or processor, then fully with the chosen settings type. Bytes written match Bevy's RON (`meta_format_version: "1.0"`, `processed_info` skipped when none). `AssetHash` is blake3 over meta bytes then asset bytes; full hash adds dependency hashes, exactly Bevy's order so hashes match.

### 3.3 Processor

- `AssetProcessor` is a resource with its own IO-pool jobs. At start it reads `imported_assets/log`; an unfinished transaction from a crash marks those assets for reprocessing (Bevy's recovery). Then it walks every source, and per asset: reads `.meta` (or the default processor for the extension, or `Load` with the default loader), computes the hash, skips when `processed_info` matches (`SkippedNotChanged`), else runs `Process.process` and writes the output plus the processed `.meta` (`Load` of the output loader, with `processed_info`).
- `Process` is a V interface with an associated settings type erased behind a `ProcessorEntry` table, as loaders are (Phase 4 T8). `LoadTransformAndSave[L, T, S]` is a generic struct: load with `L`, run `T.transform`, save with `S`. Processor type names in `.meta` are Bevy's short generic paths (`LoadTransformAndSave<CoolTextLoader, CoolTextTransformer, CoolTextSaver>`), built from `reflect.type_path`.
- In `AssetMode.processed` the server reads `imported_assets/Default` through a gated reader: a read of an asset still in flight waits on its per-path condition (Bevy's `ProcessorGatedReader` lock). Dependants are reprocessed when a dependency's full hash changes; the watcher re-runs processing on source edits.

### 3.4 Images and compression

- `Image` gains `mip_level_count`, `array_layer_count` and `view: ?TextureViewDescriptor` (dimension `d2`, `d2_array`, `cube`, `cube_array`, `d3`), data ordered as Bevy's (`TextureDataOrder::LayerMajor` by default). The render upload passes every mip of every layer (sokol takes `sg_image_data` per mip; cube faces as layers). Existing call sites keep one mip and one layer by default.
- `TextureFormat` gets the block-compressed formats sokol has (BC1, BC2, BC3, BC4 and BC5 unorm/snorm, BC6H ufloat/sfloat, BC7, ETC2, EAC, ASTC 4x4) with `block_dimensions()` and `block_size()`. `CompressedImageFormats` is filled from `sg_query_pixelformat` at device creation; a loader asked for a format the device lacks fails with Bevy's error (macOS GL 4.1 lacks BPTC (BC6H/BC7) and ASTC: those load on Metal only there).
- KTX2 and DDS parsing is pure V (headers, level index, DFD; DDS with DX10 header). Supercompression: zstd through the vendored C library, zlib through vlib. Basis and UASTC go through the vendored transcoder to the best format the device has, as Bevy's `basis` / KTX2-UASTC path.
- `CompressedImageSaver` follows Bevy's format table (BC4/BC5 for one and two channels, BC6H for HDR, BC7 for LDR, BC7 sRGB), `VOLERY_COMPRESSED_IMAGE_SAVER_ASTC=<block>` switches to ASTC (Bevy's env var renamed: no `bevy_` names), generates mipmaps (box filter in linear space, like ctt's default), writes KTX2 with zstd. Output loads back through the KTX2 loader with `ImageLoaderSettings` returned from the saver.

### 3.5 Remote (BRP)

- **Transport.** A small HTTP/1.1 server on `net.TcpListener` on its own thread (vlib's `net.http.Server` cannot stream SSE). It parses requests, answers `POST /` with JSON-RPC 2.0 (single and batch), keeps `+watch` connections open with `Content-Type: text/event-stream` frames `data: {json}\n\n`, and adds the configured headers (`RemoteHttpPlugin.with_header`, CORS for the browser clients Bevy users run). Requests go to the world over a `chan BrpMessage` with a reply channel per request; responses are written by the server thread.
- **Schedule.** `RemoteLast` runs after `Last`; `process_remote_requests` (exclusive) drains the channel with `try_pop` and calls the handler registered for the method. Handlers are plain functions `fn (params ?json2.Any, mut world ecs.World) !json2.Any` in a method table (Bevy registers systems; V needs no system wrapper for an exclusive call). Watching handlers re-run each frame and send only on change.
- **JSON.** One converter between `reflect.Value` and JSON: struct fields as objects, tuple structs as arrays, unit structs as `null`, enums externally tagged, vectors as arrays (Bevy's glam serde), f32 widened to f64 and printed in shortest round-trip form, entities as `to_bits()` u64. Component and resource keys are Volery type paths (Phase 4 decision 2026-11-13), so clients see Volery's names with Bevy's wire shapes.
- **Methods** follow `builtin_methods.rs` one for one, with Bevy's params, results and error codes (−23401 … −23502, JSON-RPC −32700 … −32603). `registry.schema` builds Bevy's JSON-schema shape from `TypeRegistry` (with doc comments once T13s lands). `schedule.graph` reuses `schedule_data`. The render sub-app gets its own server on 15703.

### 3.6 Tracing

- Spans already exist in `log` (path only). With `-d volery_trace`, `-d volery_trace_chrome` or `-d volery_trace_tracy` (Bevy's `trace`, `trace_chrome`, `trace_tracy`, as `docs/features.md` maps them), each entered span also records `(thread, name, args, start, end)`; without it, span calls compile to nothing (`$if volery_trace ?`). The ECS emits Bevy's spans: `schedule{name}`, `system{name}` and `system_commands`, plus `frame`, `sub app` and `extract`; render records `prepare_view`, `main_pass` and each post-processing stage (its hooks are anonymous functions, so stages stand in for Bevy's render-graph nodes). As built (T13a), `defer` inside `$if` runs at the end of the `$if` block on the pinned V, so call sites call `trace_span` unconditionally; its body is empty without the flag.
- **Chrome** (`-d volery_trace_chrome`): `TRACE_CHROME=<path>` (default `trace-<unix ms>.json`) writes Trace Event Format `B`/`E` events per thread through a buffered writer, flushed on `AppExit`; opens in Perfetto and `chrome://tracing`.
- **Tracy:** `-d volery_trace_tracy` links the Tracy C client; spans become zones, `FrameMark` ends each frame. The disabled path costs nothing. As built (T13b): Tracy v0.15.0, `internal/tracy` with its `#flag`/`#include` inside `$if volery_trace_tracy ?`, the client built on request by `tools/deps.vsh --tracy`; C++ runtime, so `-cc cc`.

### 3.7 dev_tools

- `FpsOverlayPlugin` spawns a UI text node (`FPS_OVERLAY_ZINDEX`) updated from `DiagnosticsStore` every `refresh_interval`, and the frame-time graph: a UI material whose fragment shader plots the last frame times (Bevy's `frame_time_graph.wesl` ported to GLSL), sized by `FrameTimeGraphConfig`.
- `DiagnosticsOverlay { title, diagnostics []DiagnosticsOverlayItem }` with the `fps()` and `mesh_and_standard_material()` presets and `DiagnosticsOverlayStatistic` (value, average, smoothed). The plane is a draggable UI panel as in Bevy.
- `SerializeSchedulesPlugin` writes Bevy's schedule data (systems, sets, edges, filtered accesses) from our schedule graph; BRP's `schedule.graph` uses the same builder.

### 3.8 Reflect functions and docs

- **Functions.** `DynamicFunction { name, info FunctionInfo, call fn (args []reflect.Value) !reflect.Value }`. Methods come from comptime (`$for m in T.methods`, arguments through `m.args`); free functions through arity helpers `reflect.func.function2[A, B, R](f)` (V cannot list a function value's parameters at comptime). `FunctionRegistry` holds them by name, `app.register_function`.
- **Docs.** V's comptime has no doc comments, so `tools/reflect_docs.vsh` parses the registered types' sources with `v.parser` and writes `docs_generated.v` tables keyed by type path; `-d volery_reflect_docs` compiles them in (Bevy's `documentation` feature). `TypeInfo.docs`, `FieldInfo.docs` are empty otherwise.

### 3.9 Hot reload

`-d volery_hot_reload` (set by `-live`) turns on the asset watcher, shader-source watching and `@[live]`. Shader modules become `Shader` assets: the cache in `pkg/shader` keys compiled variants by the content hash of every imported module, so a change invalidates exactly the variants that import it, and `render` rebuilds their pipelines on the next prepare. A compile error keeps the last good pipeline and logs once (D8).

## 4. Dependencies

From earlier phases: `asset` loading and watcher (4), `reflect` registry and RON (4), `ecs` schedules and stepping (3), `ui` and `text` (8) for overlays, `shader` run-time compiler (5/early 13), `render` capabilities (11 T11b).

C libraries (vendored as submodules, unmodified, bound in `internal/`, built by `tools/deps.vsh`), subject to §8 decision 1:

| Library | Use | Licence |
|---|---|---|
| zstd (facebook/zstd) | KTX2 supercompression, encode and decode | BSD-3 |
| bc7enc_rdo (richgel999) | BC1, BC3, BC4, BC5, BC7 encoding | MIT / public domain |
| astc-encoder (ARM) | ASTC encoding | Apache-2.0 |
| Basis Universal transcoder (BinomialLLC) | `.basis` and KTX2 UASTC/ETC1S loading | Apache-2.0 |
| tinyexr | EXR loading (Phase 4 deferral) | BSD-3 |
| Tracy client (wolfpld/tracy) | Tracy output | BSD-3 |

vlib: `net` (TCP server), `net.http` (client for HTTP sources and `remote/client`), `x.json2`, `crypto.blake3`, `compress.zlib`, `v.parser` (docs tool only).

## 5. Tasks

Ordered; ids are the todo's. Each slice lands with its focused tests and, where named, its example.

- [x] **T1 — tracing and diagnostics** [T13a–T13c]: Chrome trace and ECS spans; Tracy; diagnostics parity and system information; `diagnostics/custom_diagnostic`, `diagnostics/enabling_disabling_diagnostic`, `app/log_layers`. Done 2026-12-05; CPU render diagnostics moved to T13e.
- [x] **T2 — dev_tools** [T13d–T13f]: FPS overlay and frame-time graph; diagnostics overlay, `log_transitions`, `picking_debug`, `easy_camera`, `easy_screenshot`; schedule data; `dev_tools/fps_overlay`, `dev_tools/schedule_data`. Done 2026-12-05.
- [x] **T3 — remote** [T13g–T13j]: transport and JSON-RPC; world and resource methods; watching over SSE; schema, schedules, discovery, render port; `remote/server`, `remote/client`. Done 2026-12-05.
- [x] **T4 — asset I/O and processor** [T13k–T13n]: readers, writers and sources; full `.meta` and hashes; savers and transformers; processor; HTTP sources; `asset/processing/asset_processing`, `asset/asset_saving`, `asset/extra_source`, `asset/custom_asset_reader`, `asset/asset_settings`, `asset/web_asset`.
- [x] **T5 — textures** [T13o–T13r]: mips, layers, views and compressed formats; KTX2 and DDS; Basis and EXR; `CompressedImageSaver`; `asset/compressed_image_saver`, `shader/array_texture`.
- [x] **T6 — shaders, reflection, hot patching** [T13s–T13v]: `.glsl` hot reload; function reflection; doc reflection; hotpatching check; `reflection/function_reflection`, `ecs/hotpatching_systems`.
- [x] **T7 — close-out** [T13w]: Bevy test inventory for the new code, report, roadmap status.

## 6. Acceptance

Bevy 0.20 examples ported (names checked against `.ref/bevy/examples`): `asset/processing/asset_processing`, `asset/compressed_image_saver`, `asset/asset_saving`, `asset/asset_settings`, `asset/extra_source`, `asset/custom_asset_reader`, `asset/web_asset`, `shader/array_texture` (KTX2), a shader example with its `.glsl` edited while running, `remote/server`, `remote/client`, `dev_tools/fps_overlay`, `dev_tools/schedule_data`, `diagnostics/custom_diagnostic`, `diagnostics/enabling_disabling_diagnostic`, `app/log_layers`, `reflection/function_reflection`, `ecs/hotpatching_systems`.

Tests: Bevy's processor tests (`processor/tests.rs`) that do not need async-only behaviour, `meta.rs`, `saver.rs`, the KTX2/DDS tests in `bevy_image`, `bevy_remote`'s unit tests and the method shapes in `lib.rs` docs, `bevy_reflect/src/func` tests, `bevy_diagnostic` tests. BRP wire checks: responses compared byte for byte against strings from Bevy's docs and tests. Hashes: `AssetHash` of a fixture equals Bevy's.

Exit criterion (M6): the acceptance examples run on macOS (Metal and GL 4.1 where the feature exists there) and every Bevy 0.20 crate except the experimental ones (Phase 14) has a Volery module.

## 7. Rust-shaped designs replaced

| Bevy | Why Rust needs it | Volery |
|---|---|---|
| async `AssetReader`/`AssetWriter`, `Reader` futures | async I/O | blocking readers on the IO pool (D12) |
| `Process` trait with associated `Settings`/`OutputLoader` | trait associated types | V interface plus a type-erased `ProcessorEntry` table built by a generic `register_processor[P]` |
| hyper server, `async_channel`, SSE via streams | Rust async ecosystem | own HTTP/1.1 server on `net.TcpListener` thread, `chan` to the world, raw writes for SSE |
| BRP handlers as `IntoSystem` | systems are how Rust gets world access | plain functions taking `mut ecs.World` in `RemoteLast` |
| `serde_json` + `TypedReflectSerializer` | serde | one `reflect.Value ⇄ json2.Any` converter |
| tracing `Layer` stack, `tracing-chrome` `FlushGuard` | type-level composition, RAII flush | `$if volery_trace ?` span events, sinks; explicit flush on `AppExit` |
| `IntoFunction` blanket impls over arities | trait impls per arity | comptime methods; arity helpers for free functions |
| `documentation` feature (`#[doc]` captured by derive) | derive sees attributes | generator tool over V sources |
| subsecond hotpatching | no Rust code reload | V `-live` / `@[live]` |

## 8. Risks and open questions

**Scope decisions (user, 2026-12-05: the bold option in each):**

1. **Texture encoders to vendor.** **bc7enc_rdo + astc-encoder + zstd, Basis transcoder for loading, tinyexr**; BC6H is the gap (bc7enc_rdo has none): HDR images stay `Rgba16Float` until a BC6H encoder is chosen. Alternatives: Basis Universal only (one library, Bevy's `compressed_image_saver_universal` path, not ctt-identical output); AMD Compressonator (has BC6H, large); loaders only, no saver.
2. **BRP depth.** **Full wire compatibility**: every built-in method, batches, `+watch` SSE, `registry.schema`, `schedule.*`, `rpc.discover`, render port. Alternative: core `world.*` methods first, the rest later.
3. **Trace output order.** **Chrome first** (pure V, no dependency), Tracy second behind `-d volery_trace_tracy`. Alternative: Tracy first, or Chrome only.
4. **Hot patching.** **Keep V `-live` as built in Phase 4**: port `ecs/hotpatching_systems`, add shader reload to the same switch, document that only `module main` `@[live]` bodies reload. Alternative: reload systems from other modules through shared-library plugins (large, new mechanism).

**Risks:**

| Risk | Impact | Mitigation |
|---|---|---|
| C++ encoders (astc-encoder, bc7enc_rdo, Basis, Tracy) raise build time and memory on a 16 GB Mac | Medium | prebuilt into `vendor/bin` by `tools/deps.vsh`, linked only by builds that use them (`-d volery_texture_compression`, `-d volery_trace_tracy`) |
| macOS GL 4.1 lacks BPTC and ASTC | Medium | `CompressedImageFormats` checks; Metal is the macOS reference; GL 4.3/D3D11 paths written, runs in the non-macOS todo |
| V `-live` limits (main module only, no struct layout changes) | Low | documented; Bevy's hotpatching has similar limits |
| f64 shortest printing differs from Rust's ryu | Medium | reuse `reflect.float_text`; byte tests against Bevy strings |
| Processor recovery and gating races | Medium | port Bevy's processor tests first; one lock per path |
| SSE over own HTTP server: proxies, keep-alive | Low | localhost only by default, like Bevy |
