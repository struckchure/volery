# Deferred benchmarks and tests

Development speed comes first (2026-11-13). Benchmarks, stress tests, cross-backend screenshot runs and tests that don't block implementation are not run locally mid-phase. They are listed here and run in CI (or locally, batched) when the phase is done. Tick a row when it has run, with the result or a link.

Commands: `v run tools/bench.vsh <suite>` for benchmarks; `v -W test <path>` for tests.

## Phase 2

| Item | Kind | Where | Status |
|---|---|---|---|
| Gate B5: `tools/check.vsh` green in CI (Linux, Windows) | CI | all | waiting for push |

## Phase 3

| Item | Kind | Target | Status |
|---|---|---|---|
| Executor data-race stress test under `-prod` (exit criterion) | stress | no race, 10k frames | — |
| Ownership-checker build of the stress test (sanitizer substitute) | stress | no overlap reported | — |
| `par_iter` vs `iter`, 100k rows, 8 workers | bench | ≥ 4× | — |
| Multi-threaded executor overhead, 100 empty systems | bench | recorded | — |
| Task pool scope latency | bench | recorded | — |
| Transform propagation, 100k entities, static scene | bench | recorded | — |
| Compile cost with Phase 3 features (100 systems) | bench | ≤ 10 s debug | — |

## Phase 4

| Item | Kind | Target | Status |
|---|---|---|---|
| Field read by name vs direct | bench | ≤ 20× | — |
| Field read through cached `ParsedPath` vs direct | bench | ≤ 5× | — |
| Scene round trip, 10k entities × 5 components | bench | recorded | — |
| PNG decode 2048², Wuffs (since 2026-11-15) vs vlib's pure-V decoder it replaced | bench | recorded | — |
| JPEG decode 2048², Wuffs vs vlib's pure-V decoder | bench | recorded | — |
| D11 sweep, 100k handle-holding rows | bench | ≤ 1 ms | — |
| Polling watcher idle cost, 10k files | bench | ≤ 2 % core | — |
| Compile cost with reflection on | bench | ≤ 10 s | — |
| Decoder parity fixtures (PNG suite, JPEG ±1, EXR) | test | pass | — |

## Phase 5

| Item | Kind | Target | Status |
|---|---|---|---|
| Screenshot gate on Metal, D3D11, GL (references reviewed once) | CI | match within tolerance | wired (T15c): `tools/screenshots.vsh` in the Linux GL and Windows D3D11 / GL jobs; Metal references; first CI results pending |
| 10k cubes unchanged: CPU time in render sets | bench | ≤ 2 ms | — |
| 10k cubes, 1 % changing material | bench | ≤ 3 ms | — |
| Frustum culling, 100k AABBs | bench | ≤ 1 ms | — |
| Extract, 10k entities unchanged | bench | ≤ 0.5 ms | — |
| Shader build time, all engine variants | bench | recorded | 44 variants × dialects, clean: 10.7 s (M4, incl. building the tool); unchanged: 1.5 s |
| `shader/build` test (all engine variants for every dialect, D18 check, generated table compiles; ~15 s, needs sokol-shdc) on Linux and Windows | CI | pass | — |
| `glsl300es` dialect (GLES3 / WebGL2) in the shader build | feature | when a GLES target exists | deferred (T10) |
| Mesh slab allocator (Bevy's `MeshAllocator`): one buffer per mesh until batching needs shared buffers; sokol buffers are immutable, so a slab is rebuilt to grow | perf | before Phase 6 batching benchmarks | deferred (T11) |
| Bevy `allocator` and storage-buffer tests | test | port with the slab allocator | deferred (T11) |
| `gpu_component_array_buffer` tests | test | ported (T12, data structure); `GpuComponentArrayBufferPlugin` main-world sync needs `ShaderBuffer` and `MeshTag` | done (T12) |
| Phase batching, 10k binned entities: batch + render CPU time, uniform-batch vs storage path | bench | recorded | deferred (T12) |
| Storage-buffer instance path (`GpuArrayBuffer.write`, base-instance draws) on Metal, D3D11, GL 4.3: dummy backend has neither | CI | draws match | deferred (T12) |
| GPU preprocessing and multidraw (`RenderMultidrawableBatchSet`, indirect draws): sokol has no indirect draws; multidrawable meshes are drawn as batchable | feature | when sokol gains indirect draws | deferred (T12) |
| Render-asset bytes-per-frame budget (`RenderAssetBytesPerFrame`) | feature | when asset streaming matters | deferred (T11) |
| A panic in a system on a task-pool worker printed its backtrace and then hung the app instead of exiting (seen in a T13c probe) | bug | panics end the process | open |
| Image render targets sampled by materials on GL: main textures are flipped in the blit (D18), but an image target sampled directly by a material is stored bottom row first | bug | GL draws match Metal | fixed 2026-12-03 (C7): GL vertex shaders flip clip-space y as naga does, so targets are stored top row first; `3d/render_to_texture` passes on GL |
| `read_image` handles RGBA8 only (not sRGB or float formats), so screenshots go through an RGBA8 copy | feature | read back any format | deferred (T15) |
| D3D11 and GL renders of the Phase 5 examples (only Metal ran locally) | CI | screenshot gate passes | pending first CI run |
| Material shader variants cover only the default in-shader tonemapping (TonyMcMapface with deband) and none: variant lookup matches def sets exactly, so an LDR camera with another method finds no compiled variant. Either more manifest axes or a lookup that drops defs a root never reads | feature | any tonemapping method draws materials | open |

## Deferred tests

Tests skipped locally because they don't block implementation. Each row names the Bevy test (or file) and why it was deferred.

| Test | Phase | Reason | Status |
|---|---|---|---|
| `bevy_tasks` executor-internal tests (`leaked_executor_*`, `drop_*_task`, `two_queues`, `test_ticker`, `shared_queue_slot`, `test_thread_callbacks`, thread-locality tests) | 3 | Test async-executor internals Volery doesn't have; locality is covered by the worker-index test | n/a, recorded |
| `bevy_tasks` slice tests (`test_par_chunks_map*`) | 3 | `par_for` covers batching; slice helpers come with `par_iter` in T2 | deferred |
| `-d volery_access_check` ownership checker (per-column writer recording) | 3 | Part of the exit-criterion stress run; the executor's conflict bitsets already enforce access | deferred to T14 |
| `schedule/executor/*` Bevy tests beyond the ported parallelism, ordering, exclusive, main-thread and ambiguity tests (`multi_threaded.rs` internals, `check_spawn_exclusive_system_task_miri`) | 3 | Executor behaviour is covered by own tests; the rest exercise Bevy internals | deferred |
| `ambiguity_detection` Bevy tests (`schedule/mod.rs` ambiguity module, ~30) | 3 | Basic detection ported; `ambiguous_with` sets and ignore lists come with T3 | deferred |
| Bevy condition tests beyond the ported ones (`schedule/condition.rs` combinator-name tests, `system_conditions_and_change_detection` variants, `mixed_conditions_and_change_detection`) | 3 | Core semantics ported (gating, set evaluated once, collective vs distributive, change detection, combinators) | deferred |
| `ScheduleBuilt` event | 3 | Needs events (T6) | moved to T6 |
| `SystemParamBuilder` / `QueryBuilder`-built params (`system/builder.rs`, 20 tests) | 3 | Struct systems declare params as fields; dynamic params come with `QueryBuilder` in T9 if a later phase needs them | deferred |
| `system_registry.rs` tests for outputs (`run_system` returning values), `local_variables`, `nested_systems_with_inputs` | 3 | One-shot outputs not implemented (systems return `!`); inputs and registration ported | deferred |
| Bevy stepping tests beyond the ported sequence (`stepping.rs`, ~30: multi-schedule cursor, `clear_schedule`, `remove_schedule` mid-frame) | 3 | Core step / continue / always / never / breakpoint semantics ported | deferred |
| Compile cost after T2–T4 (system_test.v went from ~8 s to ~9.8 s compile) | 3 | `input_fn` and conditions add generic code per system; measure in the compile-cost benchmark | deferred to T14 |
| `component/required.rs` (30): inheritance-depth priority, runtime `register_required_components`, `required_by` queries, ordering of hooks between explicit and required components | 3 | Missing-only insertion, transitivity and explicit-wins ported; required components are inserted with their own archetype move (Bevy: one move) | deferred |
| Hook tests in `lib.rs` / `world/mod.rs` beyond order, deferred commands and closures (`hooks_on_world_spawn_batch`, `component_hook_order_*` variants) | 3 | Core semantics ported | deferred |
| `observer/mod.rs` (50), `observer/runner.rs` (3), `event/mod.rs` (25) beyond the ported core (order, global/entity, despawn, propagation, commands, run_if): untyped lifecycle observers (`On<Add>` for any component), multiple-event observers, `observer_dynamic_*`, `observer_on_remove_during_despawn_*`, trigger ids, `EventKey` | 3 | Core semantics ported; the rest are edge cases or dynamic APIs | deferred |
| `ScheduleBuilt` event | 3 | Event plumbing exists now; add when a consumer needs it | deferred |
| `world/entity_access` (44): `EntityMut` / `FilteredEntityRef` / `EntityRefExcept` as query data, `get_components`, `into_mut` variants | 3 | `EntityWorldMut` and `EntityRef` ported; query-data forms come with T9 | deferred |
| `entity/clone_entities.rs` (31): per-component clone behaviours (`ComponentCloneBehavior`), reflect cloning, recursive (linked) cloning, `move_components` | 3 | Bitwise clone with allow / deny ported; linked cloning needs T8 | deferred |
| `entity/remote_allocator.rs` (5): reserving entities from other threads | 3 | Commands reserve on the system's thread; cross-thread reservation not needed yet | deferred |
| `hierarchy.rs` (25) and `relationship/*` (31) beyond the ported core: ordered insertion (`insert_children` at index), `replace_children`, `RelationshipSourceCollection` kinds (`SmallVec`, single-entity targets), `allow_self_referential`, `despawn_related` for custom targets, linked cloning | 3 | Core semantics ported (sync both ways, empty target removed, linked despawn, self and dead targets rejected, custom pairs) | deferred |
| `bevy_app::propagate` (`HierarchyPropagatePlugin`, 17 tests) | 3 | Not needed by the Phase 3 examples | deferred |
| `query/*` (~80): `AnyOf` (use `?&A` fields plus an `Or` filter), `Spawned` (needs per-entity spawn ticks), `EntityRef` / `EntityMut` as query data, nested queries, `transmute_lens` / `join`, `QueryBuilder`, `sort` by component key, k > 2 combinations | 3 | Combinations (k = 2), `sort_by` and `Allow` ported; the rest are not used by the Phase 3–5 examples | deferred |
| `bevy_state` (22): message clearing on enter/exit (`clear_message_on_*`), same-state propagation to sub and computed states, multi-source computed and sub states, exact cross-type transition order (`check_transition_orders`), reflect test | 3 | Enter/exit/transition, same-state re-entry, sub and computed states, conditions and despawn-on-exit ported | deferred |
| `bevy_transform` (12): `correct_parent_removed`, `did_propagate_command_buffer`, `correct_transforms_when_no_children`, `panic_when_hierarchy_cycle`, static-scene marker tests, parallel propagation | 3 | Propagation, detaching, static scene and helpers ported; propagation is sequential (Bevy: parallel over roots) | deferred |
| `@[TypePath]` on `Transform` / `GlobalTransform` | 4 | Attribute schema comes with `volery.pkg.reflect` | Phase 4 |
| Delayed commands: deadline counted from the `PreUpdate` after the commands apply (Bevy: from the apply itself, usually one frame earlier) | 3 | V bug workaround (see `spikes/v_capabilities`) | divergence, recorded |
| `bevy_diagnostic` (3), D7 memory diagnostic, system-info diagnostics, `FrameCount` move to `diagnostic` | 3 | Store, frame-time, entity-count and log plugins ported; `FrameCount` stays in `app` (no re-exports in V); memory diagnostic not yet written | deferred |

## Phase 4 deferred tests

| Test | Phase | Reason | Status |
|---|---|---|---|
| `bevy_reflect` lib.rs / display / serde / enums / path tests beyond the ported core (~280) | 4 | Registry, type paths, RON round trip, missing/unknown fields, paths and `.meta` parsing ported | deferred |
| Sum types (Bevy enums with data) through comptime reflection | 4 | Comptime iteration over sum-type variants miscompiles on the pinned V; such types implement `to_ron` / `from_ron` | divergence |
| `?T` fields of struct type | 4 | Option fields of primitive types and strings supported | deferred |
| f32 / f64 shortest formatting against Rust's | 4 | V's `f32.str()` used; check against Bevy fixtures | deferred |
| Components register for reflection explicitly (`app.register_type[T]()`), not on first spawn | 4 | First-use registration would compile reflection for engine-internal components holding pointers and closures; also keeps compile time down | divergence |
| Compile cost: `ecs` now imports `reflect` (and `math`); ecs test compiles rose to ~22 s | 4 | Measure in the compile-cost benchmark; consider moving the bridge to a submodule | deferred |
| D11 reachability sweep (unused assets freed when no component holds their handle) and the seven D11 `bevy_asset` tests | 4 | Assets live until `Assets.remove`; the sweep needs a per-component handle visitor in `ecs` | deferred (functional gap) |
| Dependency and recursive-dependency load states; `LoadedWithDependencies` waits for dependencies | 4 | Emitted right after `Added` for now | deferred |
| `AssetSaver` / `save_using_saver`, handle serialisation as `Path("…")` | 4 | Not needed by the Phase 4 examples yet | deferred |
| Hot reload test (polling watcher, 300 ms) and `-live` code reload | 4 | Implemented, not covered by a test | deferred |
| `bevy_asset` tests (95) beyond paths, storage, events, loading, `.meta`, labels, failures, embedded | 4 | Core ported | deferred |
| EXR decoder | 4 | Large format; deferred until a scene needs it | deferred |
| Decoder parity fixtures (PNG suite, JPEG ±1 vs Bevy) | 4 | PNG, JPEG, BMP, TGA, QOI decoded by Wuffs (C) since 2026-11-15; BMP and TGA checked equal to PNG on a 1280×720 reference, the TGA and QOI test vectors pass in C | deferred |
| `DynamicTextureAtlasBuilder`, `TextureAtlasBuilder`, image conversion tests | 4 | Grid layouts ported | deferred |
| `bevy_world_serialization` (39) beyond layout, round trip, mapping and unregistered-type errors: `WorldAsset` (whole-world copy), spawner despawn / hot-respawn / parent-despawned cases, two-frame debounce, `WorldAssetRoot` | 4 | `DynamicWorld` + `DynamicWorldRoot` spawner ported | deferred |
| One archetype move per scene entity (spec §3.5) | 4 | Components inserted one by one for now | deferred |
| `bevy_settings` (10) beyond save / partial load / `None` as `{}`: `if_changed` detection, deferred-save debounce while paused, wasm localStorage | 4 | Core ported | deferred |
