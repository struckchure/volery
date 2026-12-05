# Phase 13 — Tooling and content pipeline: report

Spec: [docs/phases/phase-13-tooling-and-content-pipeline.md](../docs/phases/phase-13-tooling-and-content-pipeline.md).
Plan and todo (archived): [plan](archive/05-12-26-phase-13-tooling-and-content-pipeline-plan.md),
[todo](archive/05-12-26-phase-13-tooling-and-content-pipeline-todo.md). Done 2026-12-05 on macOS
(Metal). Linux and Windows runs are listed in
[30-11-26-non-macos-verification-todo.md](30-11-26-non-macos-verification-todo.md); the reviewed
Metal references of the new pending screenshot recipes are owed (see Gates).

## What landed

Every todo entry lists its divergences and evidence; this is the summary.

- **Tracing and diagnostics (T13a–T13c)**: Chrome trace output and ECS, app and render spans
  (`-d volery_trace_chrome`); the Tracy client (`-d volery_trace_tracy`, vendor/tracy); Bevy's
  diagnostics store with time-based smoothing, `LogDiagnosticsPlugin`, frame time and entity count,
  `SystemInformationDiagnosticsPlugin` (macOS, Linux, Windows code paths).
- **dev_tools (T13d–T13f)**: FPS overlay with the frame-time graph, diagnostics overlay with
  presets, `log_transitions`, `picking_debug`, `easy_camera`, `easy_screenshot`, schedule data;
  render CPU diagnostics.
- **Remote (T13g–T13j)**: the Bevy Remote Protocol, wire-compatible with Bevy 0.20: JSON-RPC 2.0
  over our own HTTP/1.1 server, every `world.*` method, watching over SSE, `registry.schema`,
  `schedule.*`, `rpc.discover`, the render-world port.
- **Asset I/O and processor (T13k–T13n)**: readers, writers and named sources; Bevy's `.meta`
  format and blake3 hashes; savers, transformers, `load_with_settings`; the asset processor
  (processed mode, `LoadTransformAndSave`, default processors, transaction log and recovery, hash
  skips, `load_value` dependencies, watched reprocessing); `http`/`https` sources with the
  download cache.
- **Textures (T13o–T13r)**: mips, layers, view dimensions and every block format sokol samples;
  KTX2 (zstd, zlib, DFD, Basis UASTC/ETC1S) and DDS loaders; `.basis` files (Basis Universal
  transcoder) and EXR (tinyexr); `ImageArrayLayout` and `texture_format` settings;
  `CompressedImageSaver` (bc7enc_rdo, astc-encoder, Lanczos3 mips, KTX2 + zstd) registered as
  Bevy's image processor.
- **Shaders, reflection, hot patching (T13s–T13v)**: `.glsl` hot reload (recompile on import
  change, pipelines rebuilt in place, last good kept); `volery.pkg.reflect.func`
  (`DynamicFunction`, overloads, `FunctionRegistry`); doc-comment reflection
  (`tools/reflect_docs.vsh`, `-d volery_reflect_docs`); hot patching through `-live` and
  `-d volery_hot_reload`, one switch with asset and shader reload.
- **Fixed on the way**: re-parenting an only child in one batch (ecs), image textures reporting
  sRGB to `StandardMaterial`'s linear check, custom lit materials without the view's lighting
  bindings, `deps.vsh` after the `build_clib` target change.
- **Vendored (all on request through `tools/deps.vsh` except zstd)**: tracy, zstd, tinyexr,
  basis_universal, bc7enc_rdo, astc-encoder.

## Gates (spec §6)

| Gate | Result |
|---|---|
| Examples | All 18 acceptance examples run on Metal: `asset/processing/asset_processing`, `asset/compressed_image_saver`, `asset/asset_saving`, `asset/asset_settings`, `asset/extra_source`, `asset/custom_asset_reader`, `asset/web_asset`, `shader/array_texture`, the shader edited while running (`shader/array_texture` with `-d volery_hot_reload`), `remote/server`, `remote/client`, `dev_tools/fps_overlay`, `dev_tools/schedule_data`, `diagnostics/custom_diagnostic`, `diagnostics/enabling_disabling_diagnostic`, `app/log_layers`, `reflection/function_reflection`, `ecs/hotpatching_systems`. GL 4.1 runs were not repeated for this phase's examples (macOS-first rule); they are in the non-macOS todo with Linux and Windows. **Owed:** reviewed Metal references for the 8 recipes this phase added to `examples/ci/pending/` (`fps_overlay`, `extra_source`, `custom_asset_reader`, `asset_settings`, `asset_saving`, `web_asset`, `array_texture`, `compressed_image_saver`). |
| Exit criterion (M6) | Every Bevy 0.20 crate maps to a Volery module (`docs/modules.md` or `pkg/<name>`), checked against `.ref/bevy/crates`; the experimental ones wait for Phase 14. |
| Checks | Commits landed on `v fmt`, focused tests of the changed modules and the affected examples (the 2026-12-05 rule); no full `tools/check.vsh` was run on the final tree. |
| Hashes | `get_asset_hash` and `get_full_asset_hash` equal Bevy's blake3 construction (`meta_test.v`). |

## Bevy test inventory

What spec §6 names, and where Volery covers it.

| Bevy tests | Count | Volery |
|---|---|---|
| `bevy_asset/src/processor/tests.rs` | 16 | `processor_test.v` covers processing with a default processor, with a `.meta`, with a short-path `.meta`, loading the processed assets, nested `load_value` dependencies reprocessed on change, skipping unchanged hashes, and recovery from an unfinished log. Not covered: processor lookup by name and the ambiguous short-path error, a missing processor's error, processing non-default sources, clearing invalid processed data, writing default `.meta` files. |
| `bevy_asset/src/saver.rs` | 2 | Save then load back (`meta_test.v`, image `settings_ron_test.v`). |
| `bevy_asset/src/meta.rs` | 0 | Parse, serialise and round-trip tests in `meta_test.v`, with Bevy's own `.meta` files. |
| `bevy_image` KTX2 and DDS | 2 | `dds_skybox` ported byte for byte (`container_test.v`); `test_ktx_levels` replaced by generated KTX2 files (BC7 with mips and zstd, zlib arrays, RGB8 cubes, R8 sRGB, DFD UASTC/ETC1S); all 20 KTX2 files of Bevy's assets load with the expected sizes (checked once). |
| `bevy_remote` (`lib.rs`, `builtin_methods.rs`, `json_schema.rs`) | 17 | 19 test functions in `pkg/remote`: every method's request and response shape, the error codes, SSE watching, the schema of Bevy's types, the JSON float format. |
| `bevy_reflect/src/func` | 70 | `func_test.v` and `reflection/function_reflection` cover calling, argument checks, overloads, mutable closures, reference arguments and the registry; Bevy's tests of Rust-only shapes (`IntoFunction` for every closure kind, lifetimes) have no V counterpart. |
| `bevy_diagnostic` | 3 | `test_clear_history` ported, with 9 more diagnostic tests (smoothing, history, paths, plugins) and 3 system-information tests; the frame counter is covered in `app` (`main_schedule_test.v`, `shutdown_test.v`); `FrameCount` serialisation is not tested. |

## Gaps carried forward

- Textures: no BC6H or HDR-ASTC encoder (HDR stays uncompressed); ASTC only 4×4, and no sRGB
  BC1/BC2/ETC2 RGB8A1 (BC1/BC2 sRGB decode on the CPU); no cube arrays or 1D views (sokol).
- Hot patching: only `module main` bodies reload, and each edit rebuilds the program as a shared
  library (minutes for an engine-sized program).
- Doc reflection reads comment lines, not V's parser; the table must be regenerated
  (`tools/reflect_docs.vsh --check` reports a stale one).
- Processor items listed in the inventory above.
