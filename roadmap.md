# Volery — Roadmap

> **Status:** draft · 2026-11-08 · Mohammed
> Derived from [spec.md](spec.md) (Bevy 0.20 parity spec). The spec defines *what* parity means; this file defines the *order* in which to build it. Each phase gets its own implementation spec under `docs/phases/` (see [Phase spec template](#phase-spec-template)).

## Principles

0. **Bevy's design, V's idioms.** We copy Bevy's architecture and concepts (ECS, schedules, render world, assets, plugins) and keep its names where they still fit. We do *not* copy mechanisms that only exist because of Rust: derive macros, trait gymnastics, borrow-checker workarounds, `Drop`-based lifetimes, async/await. Where Bevy's shape comes from Rust, we pick the best V design instead and record it in [Rust-shaped designs and their V replacements](#rust-shaped-designs-and-their-v-replacements). This overrides the spec where they conflict.
1. **Kill the biggest risk first.** The spec's gap register names typed queries and system params as the one problem that blocks everything. Phase 0 settles it before anything else depends on it.
2. **Headless before pixels.** ECS, app, reflection and assets are built and tested without a window. Rendering starts on a foundation that already works.
3. **Bevy examples are the tests.** Every phase ends with a list of Bevy `examples/` ported to V and behaving like the originals. A phase is done when its examples pass, not when its checklist is ticked.
4. **One owner per external dependency.** `render` alone imports sokol_gfx; `window` alone imports the windowing backend; each C library sits behind one module.
5. **Third-party libraries stay unmodified.** The project is experimental, so we neither patch vendored libraries (sokol, SDL3, HarfBuzz, …) nor contribute changes upstream for now. Missing features are worked around in our own code, usually the way Bevy does on weaker backends. Calling native GPU APIs through handles a library exposes is allowed; editing the library is not.
6. **Low-risk crates fill gaps.** Pure-V, low-risk crates (math, color, time) run alongside high-risk work so no one waits on a spike.
7. **Pure V, assembly where measured.** Volery's own libraries are written in V and call no C: no `math.h`, no C intrinsic headers. Where performance truly matters, V's inline assembly is used, and only after a benchmark shows it beats plain V (which the C compiler already vectorises). Only bindings to the external C libraries we depend on (`volery.pkg.*`) call C. Decided 2026-11-11, Phase 1.

## Phase overview

Status labels: **Pending** (not started), **In progress** (being built or closing out), **Done** (finished and verified on macOS; Linux and Windows checks are tracked in [tasks/30-11-26-non-macos-verification-todo.md](tasks/30-11-26-non-macos-verification-todo.md)). Each phase section opens its status line with the same label. **Progress** is the share of the phase's todo items that are ticked (100% once Done, 0% while Pending); update it with the status. Overall progress counts each phase equally.

| # | Phase | Status | Progress | Bevy crates covered | Depends on | Risk | Milestone |
|---|---|---|---|---|---|---|---|
| 0 | Spikes and project skeleton | **Done** | 100% | — (feasibility) | — | High | — |
| 1 | Foundation libraries | **Done** | 100% | math, shape, curve, color, utils, platform, log, time | 0 (layout only) | Low | — |
| 2 | ECS core and headless App | **Done** | 100% | ecs (core), app | 0, 1 | High | **M1 Headless ECS** |
| 3 | ECS parity and scheduling | **Done** | 100% | ecs (full), tasks, state, transform, diagnostic (core) | 2 | High | — |
| 4 | Reflection, assets, scenes, settings | **Done** | 100% | reflect, asset, image (decode), world_serialization, settings | 3 | High | **M2 Headless engine** |
| 5 | Window, input, render core | **Done** | 100% | window, input, extract, render, shader (build-time), mesh, camera, material (base), core_pipeline (base) | 4 | High | **M3 First pixels** |
| 6 | 2D and gizmos | **Done** | 100% | sprite, sprite_render, gizmos | 5 | Low | — |
| 7 | 3D PBR core and glTF | **Done** | 100% | pbr, light, mikktspace, gltf, post_process (base), anti_alias (MSAA/FXAA), camera_controller | 5 | High | **M4 3D scene** |
| 8 | Text and UI | **Done** | 100% | text, ui, ui_render | 5 (6 for Text2d) | High | **M5 2D game-capable** (with 6) |
| 9 | Interaction and widgets | **Done** | 100% | picking, input_focus, ui_widgets, feathers, a11y, clipboard | 6, 7, 8 | Medium | — |
| 10 | Animation and audio | **Done** | 100% | animation, audio | 4 (audio), 7 (skinning) | Medium | — |
| 11 | Advanced rendering | **Done** | 100% | pbr/post_process/anti_alias (rest), GPU-driven rendering | 7 | High | — |
| 12 | Platform breadth | **Done** | 100% | multi-window, monitors, gilrs, gestures, web, iOS, Android, Wayland | 5 | Medium | — |
| 13 | Tooling and content pipeline | **Done** | 100% | asset processor, shader (runtime), dev_tools, diagnostic (overlay), remote | 4, 8 | Medium | **M6 Parity minus experimental** |
| 14 | Experimental and gap register | **Done** | 100% | solari, meshlets, mesh shaders, DLSS, timestamp queries, `no_std` | 11 | High | — |

**Overall: 100%** (15 of 15 phases done; 2026-12-05).

### Dependency graph

```mermaid
graph LR
  P0[0 Spikes] --> P1[1 Foundations]
  P0 --> P2[2 ECS core]
  P1 --> P2
  P2 --> P3[3 ECS parity]
  P3 --> P4[4 Reflect + assets]
  P4 --> P5[5 Window + render core]
  P5 --> P6[6 2D + gizmos]
  P5 --> P7[7 3D PBR + glTF]
  P5 --> P8[8 Text + UI]
  P6 --> P8
  P6 --> P9[9 Interaction]
  P7 --> P9
  P8 --> P9
  P4 --> P10[10 Anim + audio]
  P7 --> P10
  P7 --> P11[11 Advanced render]
  P5 --> P12[12 Platforms]
  P4 --> P13[13 Tooling]
  P8 --> P13
  P11 --> P14[14 Experimental]
```

### Parallel tracks

After M3 (end of Phase 5) the work splits into tracks that can run at the same time:

- **Render track:** 6 → 7 → 11 → 14
- **UI track:** 8 → 9 (text C-library bindings can start during Phase 5)
- **Media track:** audio from 10 can start right after Phase 4; animation joins once Phase 7 lands skinning
- **Platform track:** 12, any time after 5
- **Tooling track:** BRP and the asset processor after 4; overlays after 8

---

## Phase 0 — Spikes and project skeleton

**Goal:** find the most natural V design for Bevy's ECS API, and fix the project layout, toolchain and C-library strategy before real code depends on them.

**Scope**
- **ECS API prototype (gate, D1 decided):** `Query[D]` where `D` is one plain struct holding both data fields and filter marker fields, read with `$for field in T.fields`; write access from the `mut:` section (`field.is_mut`); `?&T` for optional components; a system struct whose fields are params, registered with `app.add_systems[T](.update)`; access sets built at init. Benchmark against a hand-written loop and the per-table chunk API.
- **Change detection prototype (D9 decided):** plain `mut:` query fields mark each yielded row; `Mut[T]` fields mark only on `get_mut()` / `set_if_neq()` / `set_changed()`. Port `ecs/change_detection` against it and measure the per-row marking cost.
- **Bundles prototype (D10 decided):** `@[ecs.Bundle]` structs flattened at compile time (nested bundles; a duplicate component is an error at the bundle type's first use, since V cannot compare field types at compile time), cached bundle → archetype transitions, and `commands` chains merged into one archetype move. Include the missing-`@[ecs.Bundle]` check (see D10 notes).
- **Registration prototype (D13 decided):** register on first use in generic entry points, plus explicit `app.register[T]()` for types that only appear in data. No codegen.
- **Struct attribute check:** confirm which comptime data V 0.5.2 exposes (`T.fields`, field `attrs`, `is_mut`, struct-level attributes) and record the limits.
- **SDL3 spike (D2):** pick the binding approach (existing V bindings vs our own thin C bindings, verified on V 0.5.2) and get sokol_gfx drawing into an SDL3 window on Metal, D3D11 and GL with our own environment/swapchain glue. *Phase 0 result:* `vlang/sdl` does not compile on the pinned V (64-bit `int` in C callbacks), so Volery has its own thin `volery.internal.sdl3`; Metal, GL (macOS, Linux, Windows) and D3D11 (Windows CI) all draw and read back identical pixels ([D2 ADR](docs/decisions/D02-sdl3-window-backend.md)).
- **Vendor upstream sokol (D3):** pin an upstream `floooh/sokol` commit under `vendor/sokol` together with the matching `sokol-tools-bin` (sokol-shdc) release; write thin V bindings for `sokol_gfx.h` inside `volery.pkg.render` (vlib's `sokol` bindings target the 2024 API and are not used); add readback of render targets through the native handles sokol exposes (Metal, D3D11, GL; *Phase 0 finding:* upstream exposes no Vulkan handles, so Vulkan can read back only the swapchain image our own glue owns) for the screenshot harness; confirm that indirect draws are absent upstream (not in the header as of `f3a4229`, 2026-11-08), which fixes the D14 workarounds.
- **Skeleton:** module layout under `volery.*` (D4), Cargo-feature equivalents as compile-time flags (`-d volery_pbr`, `$if volery_pbr ?`), `examples/` directory for ported Bevy examples, `v test` setup, CI (macOS, Linux, Windows), pinned V version (`V 0.5.2 fe88363`, in `.v-version`; the earlier `c300164` is stale), formatting and lint rules. *Phase 0 finding:* no `v.mod` at the repository root, because with one, plain imports inside the repo resolve to Volery's `math`, `time`, `log`, `image` and `clipboard` instead of vlib's; the checkout directory must be named `volery` ([D4 ADR](docs/decisions/D04-module-layout.md)). Set `V_MACOS_V3_NO_FALLBACK=1` so V never retries a failed build with its older fallback compiler.

**Exit criteria**
- Prototypes confirming the decided designs for D1, D2, D9, D10 and D13 (see [Decisions](#decisions)). **If any of them fails on V 0.5.2, stop and redesign before Phase 2.**

**Acceptance examples:** none from Bevy; spike benchmarks only.

**Status: Done** (2026-11-11). Spikes, decisions D1, D2, D9, D10 and D13, and the skeleton; plan and todo in [tasks/archive/](tasks/archive/09-11-26-phase-00-spikes-and-skeleton-plan.md).

## Phase 1 — Foundation libraries

**Goal:** the pure-V libraries everything else uses. Low risk, so it can start during Phase 0 once the module layout is fixed.

**Scope**
- `math` per D20 (mirrors glam 0.33 as Bevy configures it): f32 vectors and matrices, f64 types (`DVec2`–`DVec4`, `DMat2`–`DMat4`, `DQuat`, `DAffine2/3`), `i32` and `u32` vectors (`IVec*`, `UVec*`; the only integer widths Bevy enables), bool vectors, plus Bevy's `Dir2/3`, `Rot2`, `Isometry2d/3d`, `Rect`, `FloatOrd`. SIMD for the same eight types as glam. V's `math.vec` and `math.easing` differ from glam and Bevy, so they are not reused.
- `shape` (Bevy 0.20 split this out of `bevy_math`): 2D and 3D primitives, bounding volumes, ray casts, shape sampling.
- `curve` (also split out in 0.20): the `Curve` interface and adaptors, Bezier, B-spline, Hermite, Catmull-Rom, cardinal, NURBS, rational and linear splines, resampling, derivatives, the 39 easing functions. Can land late in the phase or move to Phase 10.
- `color`: the 13 colour spaces of 0.20 (sRGB, linear, HSL, HSV, HWB, Lab, LCH, Oklab, Oklch, Okhsl, Okhsv, Okhwb, XYZ), the `primaries` module, conversions, mixing, alpha, named palettes.
- `utils`, `platform`: hashing, collections and time sources Bevy uses.
- `log`: levels, spans, filter by module.
- `time`: `Time`, `Real`, `Virtual`, `Fixed` clocks, `Timer`, `Stopwatch` (types only; the ECS wiring comes in Phase 2).

**Design note:** V operator overloading only accepts two operands of the same type, so `Vec3 + Vec3` works but `Vec3 * f32` and `Mat4 * Vec4` become methods (`mul_scalar`, `mul_vec4`). Unary minus cannot be overloaded, so negation is `neg()`. V lets an operator return a different type (`Vec3 * Vec3 -> f32` compiles); ban that by convention. Rust enums with data become V sum types.

**Exit criteria:** unit tests against glam and `bevy_color` reference values, run with and without inline assembly (`-d volery_scalar_math`); benchmarks showing each assembly path beats its pure-V fallback (Principle 7).

**Acceptance examples:** `math/` examples that do not render (render-dependent ones are re-run in Phase 6).

**Status: Done** (2026-11-12). All five gates pass, CI included. Spec, plan and results: [docs/phases/phase-01-foundation-libraries.md](docs/phases/phase-01-foundation-libraries.md) (gates in §6). In short:
- `math`: glam 0.33's f32, f64, i32, u32 and bool types as V generics with glam's names as aliases; the eight SIMD-layout types as 16-byte-aligned structs forwarding to them; a pure-V port of musl's libm (bit-identical on arm64 and amd64 except NaN signs); hardware sqrt and arm64 fma in inline assembly, each faster than its pure-V fallback; glam's tests and all 82 of `bevy_math`'s pass with and without assembly.
- `shape` (152 Bevy tests), `curve` (50), `color` (54 and the fixture): every in-scope Bevy test passes.
- `log`, `time`, `platform`, `utils`: what Phase 2 needs; 27 of `bevy_time`'s 28 tests (the 28th checks a panic) and one test per `Time` behaviour row.
- Carried forward: release builds need `-prod -nocache` (V's module cache blocks cross-module inlining); tcc cannot compile methods of `@[aligned]` structs, so programs using the SIMD-layout types build with cc; seven V compiler bugs found in Phase 1 are pinned in `spikes/v_capabilities`, and an eighth (a module-cache link failure that only reproduces in this tree) is recorded in `math/README.md`.

## Phase 2 — ECS core and headless App · M1

**Goal:** a working single-threaded ECS and `App` that runs headless, using the encoding Phase 0 settled.

**Scope**
- Entities: index + generation, spawn, despawn, `despawn_all[F]` (takes a filter). Parity details: freed indices are reused only after 128 frees accumulate, last in first out; entities sort by generation, then by descending index.
- Storage: archetype tables plus opt-in sparse sets. Column memory per D7: `malloc_noscan` for plain-value components, scanned memory for components that hold references, chosen at registration by `isreftype(T)`. Entity records, ticks and sparse arrays are noscan.
- Command queue in one scanned buffer (D7); a separate noscan buffer for plain-value commands only if profiling shows it matters.
- GC mode measurement (D7): frame-time spikes under `-gc boehm_full_opt` vs `-gc boehm_incr_opt` on an ECS stress test; pick the default from the numbers.
- Components and resources. Resources are singleton entities (0.19): they appear in unfiltered queries such as `Query[Entity]`, and a new `World` already holds one.
- `Disabled` entities and the default query filter mechanism (needed this early because resource entities depend on it).
- Queries: one struct per query holding data and filter fields (D1), `get`, `single`, `iter`, `iter_mut`, `iter_many` (yields results), change ticks, `Added`, `Changed`, `Ref`, `Mut` (D9), `Has`, `Or`, and the per-table chunk API for the fastest iteration. Phase 0 results to act on (D1 ADR): try a two-level cursor (archetypes, then rows in locals) to bring the cursor from 7.8× towards V's iterator floor of about 1.8× a hand loop; keep generic code to thin shims over non-generic code to cut compile time (15.8 s for 100 systems, target 10 s).
- System params: `Query`, `Single`, `Populated`, `Res`, `ResMut`, `Commands`, `MessageReader` / `MessageWriter`; non-param fields as local state; `@[optional]` params (D1). An `ecs.WorldAccess` field in `mut:` makes a system exclusive; 0.20 has no separate exclusive-system type.
- Commands: deferred spawn, insert, remove, despawn; entity commands. Spawning several components uses the D10 design (`@[ecs.Bundle]` structs, struct field defaults instead of `..default()`); a deferred `spawn(..).insert(..)` chain is applied as one archetype move.
- Messages (double-buffered): swapped in `First`; unread messages are dropped silently after two updates. With `TimePlugin`, swaps wait until a `FixedUpdate` has run.
- `App`, `Plugin` (a V interface, satisfied implicitly by any type with `build(mut app App)`), `PluginGroup`, `Main` schedule order (`StateTransition` also runs once before `PreStartup`; `Main` and `FixedMain` orders are editable resources), single-threaded executor, schedule runner for headless apps and tests, `Time` wired in.

**Exit criteria:** ECS test suite modelled on `bevy_ecs` unit tests; benchmark baseline recorded.

**Status: Done** on macOS (2026-11-12); CI and review pending. Gates B1–B4 pass; B5 is green locally and waits for CI on the next push. Spec, plan and results: [docs/phases/phase-02-ecs-core-and-headless-app.md](docs/phases/phase-02-ecs-core-and-headless-app.md) (gates in §6). In short:
- `ecs`: all 267 Phase 2 tests of `bevy_ecs`; cursor 2.75× a hand loop, chunks 1.14×, compile cost 8.38 s for 100 systems; 15 Bevy benchmarks recorded as the baseline.
- `app`, `time` (`TimePlugin`), `log.plugin` (`LogPlugin`), `internal` (`DefaultPlugins`, `MinimalPlugins`): all 27 Phase 2 tests of `bevy_app` and the 3 `bevy_time` App tests; the nine acceptance examples run and are checked against `.out` files.
- GC default stays `boehm_full_opt`, measured against `boehm_incr_opt`.
- Carried forward: the pinned V compiler is fragile with generics across modules in `module main` programs (seven more compiler bugs found in T11–T13, recorded in `spikes/v_capabilities/README.md`); the ECS works around each, and a few limits reach user code: system structs a program declares but never adds can fail to compile, a user type named like an ECS type clashes inside `ecs.system`, and the bundle attribute's spelling (`@[volery.ecs.Bundle]` or `@[ecs.Bundle]`) depends on where the program lives.

**Spec (approved 2026-11-12):** [docs/phases/phase-02-ecs-core-and-headless-app.md](docs/phases/phase-02-ecs-core-and-headless-app.md). It moves part of Phase 3's scheduling forward (`before` / `after`, `chain`, system sets, automatic sync points on the single-threaded executor) and the fixed-main loop, because the acceptance examples need them; systems are structs only.

**Acceptance examples (indicative):** `hello_world`, `app/headless`, `app/plugin`, `app/plugin_group`, `ecs/ecs_guide`, `ecs/change_detection`, `ecs/message`, `ecs/startup_system`, `ecs/system_param`.

## Phase 3 — ECS parity and scheduling

**Goal:** the rest of `bevy_ecs`, the multi-threaded executor, and the crates built directly on ECS.

**Scope**
- `tasks` per D12: persistent worker pools (compute, async-compute, IO), blocking `scope` that helps run jobs while it waits, `par_iter` with atomic batch claiming, a worker index on every job, a main-thread queue, pollable long-running tasks; single-threaded mode for web and `-d volery_single_threaded`.
- Multi-threaded executor driven by access sets: conflicts precomputed as bitsets, dependency counters, no dispatcher thread (whichever worker finishes runs the next scheduling step). `par_iter`; ambiguity detection; build-time schedule randomisation behind a debug flag.
- Scheduling: system sets, `before` / `after`, `before_weak` / `after_weak`, `chain`, `chain_weak`, `chain_ignore_deferred`, run conditions with combinators and `distributive_run_if`, automatic sync points, `ScheduleBuilt` event, build passes, piped systems and `In` inputs, `run_system_cached`, fixed timestep (`RunFixedMainLoop`).
- Required components, immutable components, component hooks (`on_add`, `on_insert`, `on_discard` — renamed from `on_replace` in 0.20 — `on_remove`, `on_despawn`; hooks run before observers on add and insert, after them on removal), remote entity reservation.
- More query features: `AnyOf`, `Spawned`, `Allow`, `EntityRef` / `EntityMut`, nested queries, combinations, sort, transmute and join.
- Relationships: `ChildOf` / `Children`, custom relationships, linked despawn.
- Observers: `Event`, `EntityEvent`, triggers, propagation, observer run conditions. 0.20 spells lifecycle observers `On[Add[A]]`.
- `Deferred`, param groups (struct fields), one-shot systems, custom commands, `SystemParamBuilder`. Delayed commands live in `volery.pkg.time`, as in Bevy. Main-thread work replaces `NonSend`: a per-system main-thread flag plus the D12 main-thread queue. `ParamSet` is left out (Rust needs it for aliasing; V does not); an init-time check rejects an `ecs.WorldAccess` field next to other params. Overlapping queries in one system: the Phase 0 prototype rejects them at init with both field names, as Bevy does (B0001); keep Bevy's rule unless Phase 3 finds a reason to diverge.
- Errors per D8: systems, run conditions, observers and commands return `!`; `EcsError` with context, `Skipped` for params that cannot be fetched (`Single`, `Populated`); `FallbackErrorHandler` resource; panics fatal.
- `state`: `States`, `SubStates`, `ComputedStates`, `OnEnter` / `OnExit` / `OnTransition`, `in_state`, despawn-on-exit.
- `transform`: `Transform`, `GlobalTransform`, propagation (including Bevy's static-scene optimisation).
- `diagnostic` core: frame time, FPS, entity count, log output. Logging is process-global, as in Bevy.
- System stepping (it lives in `bevy_ecs`).
- Memory diagnostic (D7): a debug-build report listing components that hold references and how often queries touch them, to steer hot data toward plain values.

**Exit criteria:** executor runs non-conflicting systems in parallel with no data races (stress test under `-prod` and a sanitizer build).

**Status: Done** on macOS (2026-11-13); stress test and deferred tests pending CI. Spec and results: [docs/phases/phase-03-ecs-parity-and-scheduling.md](docs/phases/phase-03-ecs-parity-and-scheduling.md). All modules of the capability map are implemented with core tests; the 24 acceptance examples run against `.out` files; the data-race stress test, benchmarks and the remaining Bevy tests are listed in [benchmark.md](benchmark.md) for CI. The sanitizer build is replaced by a `-d volery_access_check` ownership checker (Boehm GC and ThreadSanitizer do not mix).

**Acceptance examples (indicative):** `ecs/observers`, `ecs/component_hooks`, `ecs/relationships`, `ecs/hierarchy`, `ecs/one_shot_systems`, `ecs/run_conditions`, `ecs/fixed_timestep`, `ecs/parallel_query`, `ecs/error_handling`, `ecs/fallible_params`, `ecs/removal_detection`, `ecs/entity_disabling`, `ecs/immutable_components`, `ecs/delayed_commands`, `ecs/system_stepping`, `state/states`, `state/sub_states`, `state/computed_states`, `state/custom_transitions`, `time/time`, `time/timers`, `time/virtual_time`, `async_tasks/async_compute`, `diagnostics/log_diagnostics`.

## Phase 4 — Reflection, assets, scenes, settings · M2

**Goal:** type-erased access to data, and loading it from disk. Completes the headless engine.

**Scope**
- `reflect`: `TypeRegistration` generated by comptime reflection, registered on first use or by `app.register[T]()` (D13); per-type function tables (component, resource, asset); field access by name and index; dynamic structs, lists, maps; `Default` and serialisation hooks. Every reflected type has a Volery type path derived from its V name (`transform::Transform`), or one set with `@[volery.reflect.TypePath('…')]`. Scene files, BRP requests and `.meta` files use these paths. They are not Bevy's Rust paths, so Bevy's own scene files need their type names changed to load (decided 2026-11-13). Function and doc-comment reflection deferred to Phase 13.
- `asset`: `AssetServer`, `Assets[T]`, `Handle[T]` as a plain id (`Strong` index + generation, or `Uuid`; 0.20 has no weak handles) with D11 hybrid reference counting for lifetime, `AssetId`, load states and dependency tracking, labelled sub-assets, file and embedded sources, hot reload (efsw or dmon), `AssetSaver`, handles that serialise as paths. Loaders are blocking functions run on the IO pool; nested immediate loads run inline on the same thread (D12). HTTP sources and the asset processor deferred to Phase 13.
- `image` decode: PNG, JPEG, BMP, TGA, HDR, QOI via stb_image; EXR via tinyexr. KTX2, Basis, DDS deferred to Phase 13.
- `world_serialization`: in 0.20, `bevy_scene` is entirely BSN (out of scope); the pre-BSN model moved to `bevy_world_serialization`, which we port: `DynamicWorld`, `WorldAsset`, `WorldAssetRoot` / `DynamicWorldRoot`, `WorldInstanceReady`, entity mapping. Output rules for byte-compatible files: entities sorted by id, components by type path, two-space indent. Plus code-first spawn helpers.
- `settings` (opt-in): settings groups loaded at plugin build (so they need explicit `register[T]()`), saved explicitly through a debounced or synchronous save command, never on change; TOML at a per-platform config path.

**Exit criteria:** round-trip test (world → scene file → world) for every registered type in the engine.

**Status: Done** on macOS (2026-11-13); deferred items pending CI. Spec and results: [docs/phases/phase-04-reflection-assets-scenes-settings.md](docs/phases/phase-04-reflection-assets-scenes-settings.md). Reflection, assets, images, scenes and settings work with their core tests; the round trip passes for every registered engine type; ten examples run. Deferred (in [benchmark.md](benchmark.md)): D11 asset lifetime (now hybrid reference counting, built at the start of Phase 6), dependency load states, `AssetSaver`, EXR, most remaining Bevy tests and all benchmarks.

**Acceptance examples (indicative):** `reflection/reflection`, `reflection/dynamic_types`, `reflection/type_data`, `reflection/custom_attributes`, `reflection/serialization`, `reflection/reflection_types`, `reflection/generic_reflection`, `asset/custom_asset`, `asset/hot_asset_reloading` (headless variant). `scene/world_serialization` renders, so it moves to Phase 7.

## Phase 5 — Window, input, render core · M3

**Goal:** a window, input, and the render architecture every later visual phase builds on. Draw unlit meshes from multiple cameras.

**Scope**
- `window` on SDL3 (D2): `Window` entity with the full single-window field set (modes, present modes, position, resizable, decorations, visibility, window level, theme), cursor grab, visibility and custom images, drag-and-drop, IME. Only `volery.pkg.window` imports SDL3.
- sokol_gfx glue: create the GPU environment and swapchain ourselves from SDL3's native handles (Metal layer, D3D11 device and swapchain, GL context), replacing what sokol_app's `sapp_get_environment` / `sapp_get_swapchain` did. Start from the Phase 0 spike glue (`internal/sokol_gfx/glue_*`, `spikes/sdl3_sokol/`), which keeps one surface per process; key it by window here.
- `input`: `ButtonInput` for keys and mouse (incl. back/forward buttons), logical (layout-aware) and physical keys, mouse motion and wheel with units, touch.
- `extract` (Bevy 0.20 crate the spec missed): sync entities from the main world into any sub-app world and extract components and resources, generic over the sub-app label. `render` builds on it.
- `render`: render sub-app with its own `World`; `ExtractSchedule`; the render graph is schedules in 0.19+ (a camera driver runs each camera's `Core3d` / `Core2d` schedule, passes are ordinary systems); render sets in Bevy's order, including `Specialize`; phases (opaque, alpha-mask, transparent, 2D, UI; transmissive belongs to PBR). Phases are **retained**: bins, sorted items and pipeline choices persist between frames and only changed entities are redone. `PipelineCache` with specialisation keys; an item whose pipeline is still compiling is skipped that frame (Bevy has no fallback pipeline). Render recovery policies. Only module that imports sokol_gfx.
- sokol mapping work (`docs/bevy/05-render-core.md`): pack Bevy's bind groups into upstream sokol's limits (32 view slots and 12 sampler slots per stage; Bevy's view group alone has about 48 bindings); follow sokol's resource-update model (transient writes, staging buffers, `sg_copy_*`); batch with `sg_draw_ex` base vertex / base instance (base instance needs GL 4.2 and is unsupported on GLES3, so GLES3 keeps per-draw offsets); remap clip-space depth and handle the y-flip on GL, plus `glClipControl` where available (D18); detect device loss where sokol cannot.
- Shared render infrastructure Phase 7 relies on: a fullscreen blit pass (colour and depth), the compile-time binding-slot map and std140 packer, permutation enumeration for the mesh pipeline key. CPU batching and CPU frustum culling are the baseline on every backend.
- `shader` per D5, build-time path only: GLSL 450 shader assets with sokol annotations; a V preprocessor for module imports, `@if`-style conditional declarations and the generated `constants` module; fixed binding-slot ranges per group (view, mesh, material); reachable variants enumerated and compiled by sokol-shdc in the build step, skipping unchanged ones. Runtime compilation is Phase 13.
- Shader translation: port each Bevy WESL shader to GLSL when the phase that needs it starts (Phase 5 needs the view, mesh and unlit shaders). naga or Tint may be used once as an offline helper; they are not build dependencies.
- `mesh`: `Mesh` assets with arbitrary attributes, primitive meshing from `shape`.
- `camera`: `Camera`, order, viewport, render targets (window and image), HDR, MSAA, `RenderLayers`, `Visibility` / `InheritedVisibility` / `ViewVisibility`, frustum culling, projections.
- `material` base: `Material` / `AsBindGroup` via declared field attributes (`Uniform`, `Texture`, `Sampler`) read at compile time; the material bind group is index 3, as in Bevy. An unlit custom material proves the path.
- CI harness: Bevy's RON `CI_TESTING_CONFIG` format (scripted frames, screenshots, exit after N frames), image diff against reference screenshots. Screenshots use our native-handle readback (D3). Every later render phase depends on it.

**Exit criteria:** screenshot tests pass on Metal, D3D11 and GL; render module is the only importer of sokol_gfx (checked in CI).

**Status: Done** on macOS (2026-11-13); D3D11 and GL screenshots pending CI. Spec and results: [docs/phases/phase-05-window-input-render-core.md](docs/phases/phase-05-window-input-render-core.md). Window and input on SDL3, sub-apps and extract, mesh, camera, the shader preprocessor and build, the render core (pipelines, retained phases, batching, views, MSAA, HDR, tonemapping, output modes, image targets, screenshots), `material` and the `pbr` mesh pipeline work with their core tests. 20 examples run: the ten input and drag-and-drop examples against `.out` files, the window and shader examples through the screenshot gate (`tools/screenshots.vsh`) against reviewed Metal references. The gate is wired into the Linux GL and Windows D3D11 / GL jobs; their first run, the benchmarks, the remaining Bevy tests and the open items (worker panic hang, GL image-target orientation) are in [benchmark.md](benchmark.md).

**Acceptance examples (indicative):** `window/window_settings`, `window/clear_color`, `window/window_resizing`, `window/screenshot`, `window/custom_cursor_image`, `input/keyboard_input`, `input/mouse_input`, `shader/shader_material`, `shader/shader_defs`, `shader/animate_shader`. (`3d/3d_shapes`, `3d/render_to_texture` and `3d/split_screen` need `StandardMaterial` and lights, so they move to Phase 7.)

## Phase 6 — 2D and gizmos

**Goal:** 2D rendering on the shared 3D path (as in Bevy 0.20), and debug drawing.

**Scope**
- `sprite`: `Sprite` (image, atlas index, rect, flip, anchor, tint, custom size, image modes incl. 9-slice and tiled), `TextureAtlasLayout` and builder, `Mesh2d`, `ColorMaterial`, `Material2d`, sprite materials, 2D extended materials, tilemap chunks, 2D cameras. In 0.20 sprites render as `Mesh2d` + `Material2d`: identical sprites share one material from a cache (its lifetime follows D11), and 9-slice / tiling run in the fragment shader.
- The older instanced sprite pipeline: 0.20 still renders `Text2d` through it, so it is built here for Phase 8.
- Barycentric wireframe debug view (sokol has no line polygon mode).
- `gizmos`: immediate-mode lines, shapes, arrows, grids, AABBs; retained gizmos; drawn through the render core (depth, HDR, MSAA). Bevy's gizmo builders draw when dropped; in V a builder draws on an explicit final call, or the shape is drawn immediately from a `@[params]` struct.

**Acceptance examples (indicative):** `2d/sprite`, `2d/sprite_sheet`, `2d/texture_atlas`, `2d/2d_shapes`, `2d/mesh2d`, `2d/sprite_slice`, `2d/sprite_tile`, `gizmos/2d_gizmos`, `gizmos/3d_gizmos`, `math/` render examples.

**Status: Done** on macOS (2026-12-03). Landed with Phase 7 as an integration checkpoint ([tasks/archive/14-11-26-phase-06-07-main-integration-todo.md](tasks/archive/14-11-26-phase-06-07-main-integration-todo.md)) and closed out in [tasks/archive/01-12-26-phase-06-07-close-out-todo.md](tasks/archive/01-12-26-phase-06-07-close-out-todo.md): sprites, atlases, 9-slice, tiling, Mesh2d/ColorMaterial, instanced sprites, tilemaps, gizmos and 2D wireframe pass their native checks; `2d_shapes`, `mesh2d`, `sprites`, `instanced_gizmos`, `move_sprite`, `sprite_sheet`, `2d_gizmos`, `3d_gizmos` and `render_primitives` have approved Metal references, and the macOS GL runs match them. 2D extended materials moved to Phase 11. Linux GL and D3D11 runs are owed with the non-macOS todo.

## Phase 7 — 3D PBR core and glTF · M4

**Goal:** lit 3D scenes loaded from glTF that pass the white furnace test.

**Scope**
- `StandardMaterial`: metallic-roughness, emissive, normal maps, all alpha modes including alpha-to-coverage, lightmaps (UV1); anisotropy, clearcoat, specular and parallax gated by permutation here or in Phase 11. BRDF uses Bevy's polynomial `F_AB` by default (the DFG LUT is off by default).
- `light`: directional, point, spot and spherical area lights; physical units. Clustered forward shading with **CPU cluster assignment** and a uniform light list as the baseline on every backend (Bevy's own GLES3/WebGL2 path; GPU clustering is Phase 11). Shadows: cascades, cube maps and spot maps in a 2D-array atlas (point-light cubes stored as 6 layers each, since sokol has no cube-map arrays; D14), directional-shadow depth clamping emulated by writing depth in the shader as Bevy does without depth-clip control (D14), PCF, `ShadowFilteringMethod` (Hardware2x2, Gaussian), `NotShadowCaster` / `NotShadowReceiver`, light gizmos.
- Single environment map, skybox, `DistanceFog`; depth prepass with depth copy, normal prepass.
- Bevy's default look, needed for screenshot parity: `Exposure` (EV100 9.7), `Tonemapping::TonyMcMapface` with its 48³ LUT and the other operators, `DebandDither` on by default for `Camera3d`, tonemapping inside the PBR shader for LDR cameras, `Msaa::Sample4` default. `Camera2d` defaults to `Linear`.
- `post_process` base: bloom. `anti_alias` base: MSAA, FXAA.
- `mesh`: MikkTSpace tangents.
- `gltf` via cgltf: meshes, materials (as a renderer-neutral `GltfMaterial` converted by PBR through the extension-handler API), textures, cameras, lights, scenes as `WorldAsset` (skins and animations wired up in Phase 10).
- `camera_controller`: free, pan and pan-orbit cameras (makes every later 3D test easier).

**Exit criteria:** the acceptance examples match Volery's reviewed Metal references (and later GL and D3D11 within tolerance), the two white-furnace scenes of `testbed/3d` pass their exact radiance check, and glTF sample models load and render. (Changed 2026-12-01: matching Bevy's own `testbed/3d` screenshots, with its Light, Bloom, Gltf, Gizmos and RenderLayers scenes, moved to Phase 11.)

**Acceptance examples (indicative):** `testbed/3d`, `3d/3d_scene`, `3d/3d_shapes`, `3d/pbr`, `3d/lighting`, `3d/shadow_biases`, `3d/render_to_texture`, `3d/split_screen`, `gltf/load_gltf`, `scene/world_serialization`, `3d/tonemapping`, `3d/bloom_3d`, `3d/skybox`, `3d/anti_aliasing` (MSAA and FXAA modes only), `camera/free_camera_controller`, `camera/pan_orbit_camera_cad`, `3d/wireframe`.

**Status: Done** on macOS (2026-12-03). Close-out: [tasks/archive/01-12-26-phase-06-07-close-out-todo.md](tasks/archive/01-12-26-phase-06-07-close-out-todo.md). StandardMaterial (textures, all alpha modes), CPU-clustered lights, shadows (cascades, cube layers, spot maps, filters), environment map, skybox, fog, prepasses, tonemapping with LUTs, bloom, MSAA, FXAA, MikkTSpace, glTF (Khronos Triangle and SimpleTexture, plus the `gltf_materials` fixture) and the camera controllers pass their native checks; both white furnaces pass. `3d_scene`, `3d_shapes`, `lighting` and `split_screen` have approved Metal references; `world_serialization` and `screenshot` pass. GL image targets now store the top row first like Metal (C7, naga's y flip per D18), so `render_to_texture` passes on macOS GL too. `ExtendedMaterial` moved to Phase 11 (2026-12-01); the camera controllers were checked by hand (2026-12-01). Linux GL and D3D11 runs are owed with the non-macOS todo.

## Phase 8 — Text and UI · M5 (with Phase 6)

**Goal:** text rendering and Bevy's `Node` layout model.

**Scope**
- `text`: FreeType loading (incl. variable fonts), shaping with HarfBuzz (D6), SheenBidi + libunibreak, font fallback, rich text spans, glyph atlases, `Text2d`, `InlineBox` / `InlineImage`. System font discovery (CoreText, DirectWrite, fontconfig) is opt-in, as in Bevy. Bevy 0.20 uses Parley, not cosmic-text, and has no subpixel glyph binning (`docs/bevy/07-2d-ui-text.md`).
- `ui` layout: V port of the part of Taffy 0.14 that Bevy uses (about 11k of its 17k lines): flexbox, grid with numeric lines only, block with margin collapse, leaf measure, cache and rounding. Not needed: `calc`, float layout, grid areas and named lines. Units are resolved to physical pixels before layout. Verified against Taffy's fixture tests; `Val` incl. `Em` / `Rem`, `FixedNode`, overflow, clipping, scrolling, z-index, UI scaling, UI transforms, ghost nodes, multiple UI cameras.
- `ui` visuals: backgrounds, borders, per-corner and elliptical radius, box shadows, gradients, outlines, `ImageNode` with slicing and `NodeImageMode::Tiled`, debug overlay. Rendering: one sorted phase keyed by stack index; clipping on the CPU with rotation support (no scissor, MSAA or depth buffer); rounded corners, borders and anti-aliasing in the shader; batches break only on image change.
- `Hovered` and `Pressed` components (0.20 deprecates `Interaction` and `bevy_ui::Button`; we do not build the deprecated API).

**Exit criteria:** all Taffy fixtures pass; text shaping tested on Latin, Arabic, Devanagari and CJK samples.

**Acceptance examples (indicative):** `ui/text/text`, `ui/layout/flex_layout`, `ui/layout/grid`, `ui/widgets/button`, `ui/styling/borders`, `ui/styling/box_shadow`, `ui/styling/gradients`, `ui/scroll_and_overflow/overflow`, `ui/scroll_and_overflow/scroll`, `2d/text2d`.

**Status: Done** on macOS (2026-12-02). Spec, todo and report: [docs/phases/phase-08-text-and-ui.md](docs/phases/phase-08-text-and-ui.md), [tasks/01-12-26-phase-08-text-and-ui-todo.md](tasks/01-12-26-phase-08-text-and-ui-todo.md), [tasks/02-12-26-phase-08-text-and-ui-report.md](tasks/02-12-26-phase-08-text-and-ui-report.md). Text on FreeType, HarfBuzz, SheenBidi and libunibreak; opt-in system fonts through CoreText; the Taffy 0.14 port passes all 5,764 converted fixtures; UI layout, `Text`, `Hovered` / `Pressed` and rendering (backgrounds, borders, radius, outlines, box shadows, gradients, images) work, with Metal references for ten UI examples. Not done: the `2d/text2d` reference (its build hit the 10 GB limit before the compiler memory cuts; unverified since), and `testbed/ui`, `window/window_resizing` and `window/custom_cursor_image`, which moved to Phase 9. GL and D3D11 screenshots and Linux/Windows system fonts are owed with the non-macOS todo. Examples are not test cases: `tools/check.vsh` now builds only those related to a change and runs none ([examples/EXAMPLES.md](examples/EXAMPLES.md)).

## Phase 9 — Interaction and widgets

**Goal:** pointer and focus interaction across 2D, 3D and UI, and Bevy's widget sets.

**Scope**
- `picking`: pointer abstraction (mouse, touch, custom); mesh, sprite and UI backends; observer-based pointer events (flat structs such as `PointerPress`) with bubbling. Bevy 0.20 bubbles `PointerEnter` to parents even though its code comments say it should not; match the behaviour and record it.
- `input_focus`: tab and directional navigation.
- `EditableText` text input.
- `ui.widgets`: button, checkbox, radio, slider, scrollbar, menu, tabs.
- `feathers`: styled widgets, colour input, list view, dropdown, lazy menu, scrubbable number input, semantic-token theming. Bevy writes every Feathers widget in BSN (out of scope), so each one is re-expressed as a V constructor function taking a `@[params]` struct.
- `a11y`: AccessKit C bindings, `AccessibleLabel`.
- `clipboard`: text and image clipboard through SDL3.
- Interactive transform gizmo (renders with `StandardMaterial`, so it needs Phase 7) and the infinite grid (lives in `dev_tools` in Bevy).

**Acceptance examples (indicative):** `picking/mesh_picking`, `picking/sprite_picking`, `picking/simple_picking`, `ui/navigation/directional_navigation`, `ui/widgets/tab_navigation`, `ui/widgets/standard_widgets`, `ui/widgets/feathers_gallery`, `ui/widgets/feathers_counter`, `ui/widgets/feathers_number_input`.

**Status: Done** on macOS (2026-12-03). Spec and report: [docs/phases/phase-09-interaction-and-widgets.md](docs/phases/phase-09-interaction-and-widgets.md), [tasks/03-12-26-phase-09-interaction-and-widgets-report.md](tasks/03-12-26-phase-09-interaction-and-widgets-report.md); todo: [tasks/02-12-26-phase-09-10-interaction-animation-audio-todo.md](tasks/02-12-26-phase-09-10-interaction-animation-audio-todo.md). Picking (UI, sprite and mesh backends, 17 observer events), input focus with tab and directional navigation, every headless widget, `EditableText`, Feathers, clipboard, accessibility tree data, the infinite grid and the transform gizmo work; `testbed/ui`, `window/window_resizing` and `window/custom_cursor_image` moved here from Phase 8. Metal references for `mesh_picking`, `standard_widgets` and `feathers_gallery`. Not done: the AccessKit platform adapter, Feathers `virtual_keyboard`, HSL hue gradients. GL and D3D11 screenshots are owed with the non-macOS todo.

## Phase 10 — Animation and audio

**Goal:** animated characters and sound. Audio needs only Phase 4, so it can start early on a separate track.

**Scope**
- `audio` (design in D21): Bevy is a thin layer over rodio, so we rebuild rodio's behaviour: per-sink source chains, linear-interpolation resampling, `speed` as pitch-changing resampling, control changes applied every 5 ms, and a two-ear inverse-square spatial model (no HRTF, no Doppler). Mixer on the audio thread with a fixed voice pool and an SPSC ring from the main thread; decoded PCM outside GC-scanned memory (D7). Output through SDL3 audio. Decoders: stb_vorbis on by default (Bevy's only default format); dr_wav, dr_flac, dr_mp3 behind `-d` flags.
- `animation` (design in D19): `AnimationClip` with curves targeting any animatable field, `AnimationGraph` (blend, additive, masks) evaluated as a stack machine over a cached post-order graph, `AnimationPlayer` with transitions and events, skinning, morph targets, skinned-mesh culling.
- `gltf`: skins, animations, morph targets.
- `curve`: anything not done in Phase 1.

**Acceptance examples (indicative):** `audio/audio`, `audio/audio_control`, `audio/spatial_audio_3d`, `animation/animated_mesh`, `animation/animation_graph`, `animation/morph_targets`, `animation/animated_transform`, `animation/animation_events`.

**Status: Done** on macOS (2026-12-03). Spec and report: [docs/phases/phase-10-animation-and-audio.md](docs/phases/phase-10-animation-and-audio.md), [tasks/03-12-26-phase-10-animation-and-audio-report.md](tasks/03-12-26-phase-10-animation-and-audio-report.md); todos: [audio first slice](tasks/16-11-26-phase-10-audio-first-slice-todo.md), [Phases 9–10](tasks/02-12-26-phase-09-10-interaction-animation-audio-todo.md). Audio follows rodio (live sink controls, the playback modes, `GlobalVolume`, two-ear spatial audio, gain steps at its 5 and 10 ms polls), with Ogg Vorbis and WAV behind `-d volery_wav`; animation has clips, curves, the player, graphs with blends and masks, transitions, events, skinning, morph targets and glTF animations. Not done: skinning and morphs in prepass and shadows (Phase 11) and on GL 4.1, `AnimationPlugin` in `DefaultPlugins`, streaming, FLAC and MP3. GL and D3D11 screenshots and audio off macOS are owed with the non-macOS todo.

## Phase 11 — Advanced rendering

**Goal:** the rest of Bevy's 3D feature table that sokol can support.

**Scope**
- Deferred path (integer G-buffer targets) and motion-vector prepass.
- SSAO (Bevy uses VBAO, visibility bitmask, not GTAO), SSR (deferred only), contact shadows (an inline raymarch in the forward PBR shader).
- Rectangular area lights (LTC, needs the area-light LUTs), PCSS (pulled in from Phase 14: shader code and one sampler, not a sokol gap).
- Clustered decals and light textures in one array texture; multi-probe blending through probe atlases; forward decals (D16).
- Light probes: irradiance volumes, reflection probes with parallax correction, generated environment maps.
- Volumetric fog (raster per fog volume, 3D textures), procedural atmosphere (planet entity + scattering medium; compute, 3D storage textures; sky blended with ordinary alpha and grey transmittance, Bevy's own fallback for missing dual-source blending, D14).
- Transparency: OIT with per-pixel linked lists (D17), off on GLES3 / WebGL2 (D15). First task: confirm fragment-shader atomics come through sokol-shdc on every backend.
- Remaining `StandardMaterial` features: anisotropy, clearcoat, specular, transmission (blit-based), parallax.
- `ExtendedMaterial` (3D and 2D), moved from Phase 7 on 2026-12-01: split the standard shader into callable functions, pack extension data into the free uniform space, and let the shadow and prepass extractors accept extended materials.
- GLES3 / WebGL2 tier per D15: compute-based effects (SSAO, atmosphere, generated environment maps, auto exposure, OIT linked lists) and the effects Bevy disables on WebGL2 (SSR, contact shadows, volumetric fog, decals, multi-probe blending, depth of field) are switched off there, matching Bevy's WebGL2 behaviour.
- Remaining post-processing: depth of field, motion blur, auto exposure, chromatic aberration, vignette, lens distortion, colour grading LUTs.
- Remaining AA: SMAA, TAA, CAS.
- GPU-driven rendering within D14: compute updates per-instance data on the GPU (Bevy's `PreprocessingOnly` mode) while the CPU culls and issues draws; visibility ranges; partial bindless through D16. Without indirect draws, GPU occlusion culling and GPU light clustering are not planned: CPU frustum culling and CPU clustering remain the path on every backend, a documented divergence from Bevy's desktop default.
- Debug views: normals, cascade and cluster visualisers.

**Acceptance examples (indicative):** `3d/deferred_rendering`, `3d/ssao`, `3d/ssr`, `3d/fog`, `3d/volumetric_fog`, `3d/atmosphere`, `3d/order_independent_transparency`, `3d/transmission`, `3d/depth_of_field`, `3d/motion_blur`, `3d/irradiance_volumes`, `3d/decal`, `3d/contact_shadows`, `3d/rect_light`, `3d/pcss`. Several need Bevy feature flags (`bluenoise_texture` for SSR and contact shadows, `area_light_luts`, `experimental_pbr_pcss`); clustered decals and light textures need binding arrays.

**Status: Done** on macOS (2026-12-05); reviewed Metal references owed. Report: [tasks/05-12-26-phase-11-advanced-rendering-report.md](tasks/05-12-26-phase-11-advanced-rendering-report.md); spec [docs/phases/phase-11-advanced-rendering.md](docs/phases/phase-11-advanced-rendering.md); plan and todo in [tasks/archive/](tasks/archive/03-12-26-phase-11-advanced-rendering-todo.md). Every scope item above landed except GPU occlusion culling and GPU light clustering (no indirect draws, D14): deferred, SSAO, SSR, contact shadows, rect lights, PCSS, light textures, transmission and the remaining StandardMaterial features, reflection probes, irradiance volumes, generated environment maps, decals, volumetric fog, the atmosphere, OIT, the remaining post-processing and AA, visibility ranges, GPU mesh preprocessing, debug views, `ExtendedMaterial` in 3D and 2D, and skinning and morphs in every pass and on GL 4.1. All 36 acceptance examples and the eight `testbed/3d` scenes pass their own checks on Metal, and on macOS GL 4.1 where Bevy's WebGL2 rule keeps the feature on. Closed with the 38 screenshot recipes in `examples/ci/pending/` unreviewed (user, 2026-12-05); GL 4.3 and D3D11 runs are owed with the non-macOS todo.

## Phase 12 — Platform breadth

**Goal:** every Bevy 0.20 platform, plus the windowing and input features beyond a single window, keyboard, mouse and touch.

**Scope**
- On SDL3 (D2): multiple windows (one sokol_gfx swapchain per window), monitor queries and video modes, gestures (pinch from SDL3, the rest in the engine), reactive and low-power update modes.
- `gamepad`: buttons, axes, dead zones, rumble.
- Web: emscripten build, WebGL2 and WebGPU, single-threaded task pool.
- iOS (Metal), Android (GLES3), Linux Wayland verification.
- D15 revisit: measure the Android (GLES3) feature gap against Bevy on Android (Vulkan) and port the cheap, valuable compute effects to fragment shaders.

**Acceptance examples (indicative):** `window/multiple_windows`, `window/monitor_info`, `input/gamepad_input`, `input/gamepad_rumble`, `input/touch_input`, plus the Phase 5–7 examples on each new platform.

**Status: Done** on macOS (2026-12-05), web build included. Report: [tasks/05-12-26-phase-12-platform-breadth-report.md](tasks/05-12-26-phase-12-platform-breadth-report.md); spec [docs/phases/phase-12-platform-breadth.md](docs/phases/phase-12-platform-breadth.md); plan and todo in [tasks/archive/](tasks/archive/05-12-26-phase-12-platform-breadth-todo.md). Runner in SDL's main-callback shape and Bevy 0.20's update modes; monitors as entities; multiple windows; window extras; gamepads on SDL3 (Bevy's 25 gamepad tests); gestures; `AppLifecycle`; iOS `.app`s and Android APKs built with `tools/platform.vsh` (run by the user on the iOS simulator and the Android emulator; physical devices owed); the web on WebGL2 through emscripten (`tools/platform.vsh web`, Boehm between frames, run-time or `--precompiled-shaders`; five examples verified in headless Chrome and by the user); a Wayland CI job (not yet dispatched); D15 ports of auto exposure, the atmosphere and generated environment maps to fragment shaders; compiler patches E (Boehm off desktop), with F, G and H from their own threads. Web builds use V's default 256 closures per function type: systems, conditions, plugins and executor jobs hold no closures (CF1, 2026-12-05). Follow-up 2026-12-06 ([FPS demo platforms report](tasks/06-12-26-fps-demo-platforms-report.md)): `demos/fps` runs on an iPad and an Android phone (the user) and on the web at 256 closures, with touch controls; compiler patches K (`$embed_file` on iOS and the web) and L (closures as trampoline pools on iOS devices). Decided 2026-12-05: WebGL2 only (WebGPU to the gap register); iOS and Android build only, tested by the user; SDL3 gamepads; D15 revisit after Phase 11; web assets in emscripten's preloaded file system; shaders compiled at run time or precompiled.

## Phase 13 — Tooling and content pipeline · M6

**Goal:** the developer-facing crates and the full asset pipeline.

**Scope**
- Asset processor: `.meta` files, loader and saver settings, processed output, BCn/ASTC compression with mipmaps written as KTX2 + zstd (Bevy's compressor is a Rust crate, so we need C encoders), KTX2 / Basis / DDS loading, HTTP asset sources with cache.
- Runtime shader compilation: embedded glslang + SPIRV-Cross (the stack sokol-shdc uses) for hot reload and user materials. Tint only if the WebGPU backend needs WGSL output at runtime. **Done early (2026-12-01):** variants compile on first use, equal to sokol-shdc's output, and sokol-shdc is out of the build ([tasks/archive/15-11-26-runtime-shader-compilation-todo.md](tasks/archive/15-11-26-runtime-shader-compilation-todo.md)); hot reload of `.glsl` files is left.
- `remote` (BRP): JSON-RPC over HTTP, wire-compatible with Bevy 0.20: 23 namespaced `world.*` methods plus `rpc.discover`, `registry.schema` and `schedule.*`; vectors serialise as arrays, floats widen to f64; a separate render-world port (15703). Can be pulled forward to right after Phase 4.
- `dev_tools`: FPS overlay, diagnostics overlay with presets, `RenderDebugOverlay` (F1/F2; done early in Phase 11 T11aj as the normals debug view, without `DepthPyramid`), `schedule_data`, render diagnostics.
- `log`: Chrome trace and Tracy output.
- `reflect`: function and doc-comment reflection.
- Hot patching via V `-live` (`@[live]`) for system bodies.

**Acceptance examples (indicative):** `asset/processing/asset_processing`, `shader/` examples with hot reload, `remote/server`, `remote/client`, `dev_tools/fps_overlay`, `ecs/system_stepping`.

**Status: Done** (on macOS, 2026-12-05; reviewed Metal references for the new screenshot recipes owed). Spec: [docs/phases/phase-13-tooling-and-content-pipeline.md](docs/phases/phase-13-tooling-and-content-pipeline.md); report: [tasks/05-12-26-phase-13-tooling-and-content-pipeline-report.md](tasks/05-12-26-phase-13-tooling-and-content-pipeline-report.md); plan and todo (archived): [plan](tasks/archive/05-12-26-phase-13-tooling-and-content-pipeline-plan.md), [todo](tasks/archive/05-12-26-phase-13-tooling-and-content-pipeline-todo.md). Run-time shader compilation landed early (2026-12-01; [plan](tasks/archive/15-11-26-runtime-shader-compilation-plan.md)); `@[live]` system reload landed in Phase 4 and `system_stepping` in Phase 3.

## Phase 14 — Experimental and gap register

**Goal:** the features Bevy itself marks experimental, plus the hard gaps. Each item is its own small spec; any can be dropped.

**Scope**
- GPU timestamp queries through native-handle glue in our own code (sokol has none and stays unpatched, D14).
- Meshlets (need indirect draws and 64-bit atomics, so only through the native-API escape hatch).
- Native-API escape hatch (Vulkan, Metal) for ray tracing → Solari, DLSS / DLSS-RR, mesh shaders.
- `no_std`-style builds of `ecs`, `math`, `app` with V `-freestanding`.
- AAC/MP4 decoder plugin.
- WebGPU on the web (from Phase 12, 2026-12-05): Phase 12 ships WebGL2 only. WebGPU needs WGSL, which SPIRV-Cross cannot write, so it means vendoring Tint (Dawn's WGSL writer, C++) as a shader dialect beside sokol's WebGPU backend. Brings back on the web what Bevy's WebGPU build has over WebGL2: compute effects, storage buffers, the full D15 tier.

**Status: Done** on macOS (2026-12-05). Spec: [docs/phases/phase-14-experimental-and-gap-register.md](docs/phases/phase-14-experimental-and-gap-register.md); report: [tasks/05-12-26-phase-14-experimental-and-gap-register-report.md](tasks/05-12-26-phase-14-experimental-and-gap-register-report.md); plan and todo: [tasks/archive/05-12-26-phase-14-experimental-and-gap-register-plan.md](tasks/archive/05-12-26-phase-14-experimental-and-gap-register-plan.md), [tasks/archive/05-12-26-phase-14-experimental-and-gap-register-todo.md](tasks/archive/05-12-26-phase-14-experimental-and-gap-register-todo.md). Decided 2026-12-05: keep timestamps, the Metal escape hatch, freestanding builds, AAC/MP4, mesh shaders, ray tracing and Solari's pathtracer; defer realtime Solari, meshlets and WebGPU; drop DLSS. Built: the native-API escape hatch on Metal (`render.native_*`), GPU timestamps (whole frame on Metal, per stage on GL/D3D11), freestanding `ecs`/`math`/`app` (compiler patch I), AAC/MP4 (`volery.pkg.audio.aac`), mesh shaders (`mesh_shader_intro`), hardware ray queries, `volery.pkg.solari` with the reference pathtracer (`3d/solari`).

**Gap register (open after Phase 14).** Solari realtime lighting (T14h, deferred); meshlets (T14i, deferred); WebGPU on the web with Tint (T14k, deferred; Phase 12's web build has landed); DLSS / DLSS-RR (T14j, dropped: NVIDIA, proprietary SDK); per-pass GPU times on Metal (needs sokol's pass descriptors, D14); ray queries, mesh shaders and 64-bit atomics off Metal (no GL/D3D11 path; a Vulkan hatch needs sokol's Vulkan backend); Solari's environment map light and previous-frame data; AAC beyond AAC-LC; freestanding builds on Windows (no `windows_bare` in V); compiler patch I upstream (user's go); a program's own capturing closures (to `queue`, `Scope.spawn`, `par_for`) are never freed, which can run a web closure pool out (engine commands are closure-free, CF2). Details in the report.

---

## Rust-shaped designs and their V replacements

Bevy mechanisms that exist because of Rust, and what replaces them. "Decided" rows are settled; the rest are settled by the listed decision. Each phase spec adds rows as it finds more.

| Bevy mechanism | Why Bevy has it | V approach | Status |
|---|---|---|---|
| `#[derive(Component)]`, `Resource`, `Event`, `Message` | Trait bounds need an impl | Any struct can be a component, resource, event or message. Per-type options (sparse-set storage, hooks, required components, immutability) come from struct attributes or comptime-checked methods | D1 |
| Query tuples `Query<(&mut A, &B), (With<C>, Changed<D>)>` | Variadic tuples and trait impls | One struct per query: component fields for data, write access from the `mut:` section, filters as named zero-size marker fields in the same struct | D1 decided |
| Function systems `fn(Query<..>, Res<..>)` | `IntoSystem` impls over every function arity | System = struct with param fields and a `run()` method; comptime reads the fields | Decided (spec) |
| Lifetimes on `SystemParam` (`'w`, `'s`) | Borrow checker | Dropped | Decided |
| `ParamSet` | Two `&mut` aliases are illegal in Rust | Not needed for memory safety in V; the scheduler uses the union of a system's accesses | Decided, revisit in Phase 3 |
| `Mut<T>` auto change detection via `DerefMut` | Deref overloading | V has no deref hooks. Plain `mut:` fields mark every row they visit; `Mut[T]` fields mark only on explicit writes | D9 decided |
| `Bundle` tuples, `children![]`, `related!`, `..default()` | Variadic tuples, macros, `Default` trait | Named `@[ecs.Bundle]` structs flattened at comptime; V struct field defaults; `@[params]` structs for optional arguments; children spawned through a closure | D10 decided |
| Strong / weak `Handle<T>` via `Arc` + `Drop` | RAII reference counting | V has no deterministic destructors. Handles are plain ids, counted automatically by component hooks and asset dependencies, and by hand through `StrongHandle` elsewhere. Unused assets are freed at the point in the frame where Bevy frees them | D11 decided |
| async/await, `Task<T>`, async asset loaders | Rust async ecosystem | Persistent thread pools with blocking scopes and a worker index per job; long work is a pollable `Task[T]`; loaders are blocking functions on the IO pool | D12 decided |
| `Send` / `Sync`, `NonSend` | Compiler thread-safety traits | No compiler check in V; the scheduler enforces access. A per-system main-thread flag plus the D12 main-thread queue replace `NonSend` | Decided |
| `thread_local!`, `Parallel<T>` | Thread-local storage | A worker index passed to every job (V 0.5.2 ignores `@[thread_local]` on globals) | D12 decided |
| `#[derive(Reflect)]` + `inventory` auto-registration | No runtime reflection, no life-before-main | Comptime reflection generates registrations inside generic functions; types register on first use; `app.register[T]()` for the rest; no codegen | D13 decided |
| `Result<(), BevyError>`, `?`, `catch_unwind` | Rust error model | V results (`!`, `or {}`), error structs embedding `Error`, matched with `is`; panics fatal | D8 decided |
| `impl Plugin for X` | Nominal traits | V interfaces are satisfied implicitly | Decided |
| Enums with data (`Val::Px(5.0)`) | Algebraic enums | V sum types and plain enums | Decided |
| Operator traits (`Vec3 * f32`, `Neg`) | Mixed-type operator impls | V allows only same-type operators; mixed operations are methods; unary minus is `neg()`; operators return `Self` by convention | Decided |
| Cargo features | Rust build system | V compile-time flags (`-d`, `$if x ?`); default-on features become opt-out flags (`-d volery_single_threaded`, `-d volery_headless`) | Decided |
| `#[derive(AsBindGroup)]`, `ShaderType` / encase | Derive macros | Declared attribute schemas (`Uniform`, `Texture`, `Sampler`) read at compile time, plus a generated std140 packer | Decided (D5) |
| `TypeId`, `Any` downcasting, `TypePath` | Type erasure without runtime type info | `typeof[T]().idx` mapped to dense ids; Bevy-compatible names from a declared `@[TypePath]` attribute | Decided |
| glam's `Deref` to an `XYZ` struct so SIMD types expose `.x` | Rust can't put named fields on a SIMD register type | Plain `f32` fields in a 16-byte-aligned struct; intrinsics load and store them | D20 decided |
| glam's source generated from templates (one template per type family) | Avoid duplicating each type for f32, f64, i32, u32 | V generics where they compile to the same code; concrete types where they don't. No template codegen | D20 decided |
| Plugin tuples, `StateSet` tuples | Variadic tuples | Arrays of interface values, or repeated calls | Decided |
| Gizmo builders that draw on `Drop` | RAII | An explicit final call, or immediate drawing from a `@[params]` struct | Decided |
| BSN (`bsn!`, scene patches), `children![]` | Macros | Out of scope. Code-first constructors with `@[params]` structs; children through closures (D10). Feathers widgets are rewritten this way | Decided |
| `Box<dyn AnimationCurve>`, `TypeId`-keyed evaluators | Trait objects | A sum type of built-in keyframe containers plus a `CustomCurve` interface; one `Evaluator[T]` per value type keyed by integers | D19 decided |
| `subsecond` hot patching | Rust toolchain | V `-live` / `@[live]` | Decided |

## Spec errata found by the Bevy scan

`spec.md` has not been edited. Where it disagrees with this roadmap or with Bevy 0.20.1, the roadmap and the notes in `docs/bevy/` win. Known errors:

| Spec says | Bevy 0.20.1 actually | Source |
|---|---|---|
| Crate map has no `extract`, `shape`, `curve` | All three are separate crates | `03-app-runtime.md` §14, `08-math-media-platform.md` §18 |
| Scenes: `DynamicScene`, `SceneRoot` in `bevy_scene` | `bevy_scene` is all BSN; the old model is `bevy_world_serialization` (`DynamicWorld`, `WorldAsset`, `WorldAssetRoot`) | `04-reflect-assets-scenes.md` §10 |
| Strong and weak handles | `Handle` is `Strong` or `Uuid`; weak references are `AssetId` | `04` §10 |
| Panics in systems turned into errors | Bevy does this, but V cannot; panics are fatal (D8) | `03` §14, `02` §8 |
| Exclusive systems take `&mut World` | `&World` is an ordinary param; exclusivity comes from access | `02` §8 |
| `on_replace` hook | Renamed `on_discard` | `01` §8, `02` §8 |
| Task pool is work-stealing | Bevy uses smol's async-executor | `03` §14 |
| Settings saved on change | Saved by explicit commands, TOML, opt-in, loaded at plugin build | `04` §10, `03` §14 |
| BRP methods `get`, `query`, `insert`, … | 23 namespaced `world.*` methods plus `rpc.*`, `registry.*`, `schedule.*` | `04` §10 |
| Pipeline cache serves a fallback until ready | Items with an uncompiled pipeline are skipped that frame | `05-render-core.md` |
| Shaders: GLSL with WESL-style imports | Bevy is WESL only; we chose GLSL with WESL's semantics (D5) | `05` §10.2 |
| Text uses cosmic-text; system fonts by default; subpixel positioning | Parley + HarfRust; system fonts opt-in; no subpixel binning | `07-2d-ui-text.md` |
| `Interaction` for UI | Deprecated in 0.20 in favour of `Hovered` / `Pressed` | `07` |
| Lights need storage buffers and compute | Baseline is CPU clustering with a uniform light list; compute is the fast path | `06-pbr-lighting-effects.md` §20 |
| SSAO is GTAO-style | VBAO (visibility bitmask) | `06` §20 |
| Volumetric fog uses compute | Raster per fog volume; only the atmosphere uses compute | `06` §20 |
| Contact shadows: compute or fullscreen pass | Inline raymarch in the forward PBR shader | `06` §20 |
| Decals and light textures need storage buffers | They need binding arrays | `06` §20 |
| PCSS is a sokol gap | Shader code and one sampler; not a gap | `06` §20 |
| White furnace test is a unit test | Bevy's `testbed/3d` scenes; depends on the DFG LUT, which is off by default | `06` §20 |
| Maths: f32, integer and bool types; 10 colour spaces; 5 curve kinds | Also f64 types; 13 colour spaces; NURBS, rational and linear splines, 39 easings | `08` §18 |
| Audio `speed` | Pitch-changing resampling; default formats are vorbis only | `08` §18 |
| Gestures: pinch, rotate, double tap | Also pan; macOS and iOS only | `08` §18 |
| Infinite grid under gizmos; stepping under dev tools | Infinite grid is in `dev_tools`; stepping is in `bevy_ecs` | `08` §18 |
| `@[mut]`, `@[uniform: 0]`, `@[reflect]` attributes | V 0.5.2 warns on undeclared attributes; each needs an `@[attribute]` schema. `@[mut]` is replaced by `mut:` (D1) | `01` §8, `04` §10 |
| Query filters as repeated `_` fields | Does not compile; filters are named fields (D1) | `01` §8 |
| Reflection needs a `build.vsh` scan | Registration on first use plus `register[T]()`; no codegen (D13) | D13 |

## Decisions

Each decision gets a short ADR in `docs/decisions/` before the phase that needs it. An ADR that replaces a Bevy mechanism states why Bevy built it that way (Rust constraint or real design reason) and why the V choice is better.

| ID | Decision | Needed by | Notes |
|---|---|---|---|
| D1 | Query, system-param and component-options encoding | **Decided: struct fields** | Query = `Query[D]` with data and filters in one struct; write access from `mut:`; system = struct whose fields are params. Verified on V 0.5.2 (`docs/bevy/01-ecs-data-model.md` §7.1, `02-ecs-systems-scheduling.md` §7.1). See [D1 notes](#d1-field-sections-instead-of-mut). Optional params use a field attribute: `@[optional] time ecs.Res[Time]`. ADR: [D01](docs/decisions/D01-query-and-system-encoding.md) |
| D2 | Window and input backend | **Decided: SDL3**, keep sokol_gfx | sokol_app fully covers 22 of 62 Bevy window/input features and has no gamepads, IME, monitors or multiple windows (`docs/bevy/08-math-media-platform.md` §15). SDL3 covers window, input, gamepad and clipboard. Cost: we write the sokol_gfx environment/swapchain glue ourselves. `volery.pkg.window` sits behind a narrow backend interface so a sokol_app path can stay as a fallback for tiny or web builds. Binding: our own `volery.internal.sdl3` (`vlang/sdl` fails on the pinned V). ADR: [D02](docs/decisions/D02-sdl3-window-backend.md) |
| D3 | sokol source | **Decided: vendor upstream sokol** | See [D3 notes](#d3-vendored-upstream-sokol). Replaces the earlier `vlib/sokol` choice. ADR: [D03](docs/decisions/D03-vendored-upstream-sokol.md) |
| D4 | Module layout and import path | **Decided: `volery.*`** (`volery.pkg.ecs`, `volery.pkg.render`, …) | The spec's `engine.*` is shorthand for `volery.*`. Module map in `docs/modules.md`; no root `v.mod`, checkout directory named `volery`. ADR: [D04](docs/decisions/D04-module-layout.md) |
| D5 | Shader source language and import model | **Decided: GLSL with WESL's semantics** | See [D5 notes](#d5-shader-language) |
| D6 | Text shaping | **Decided: HarfBuzz** | Bevy 0.20 shapes through Parley with HarfRust, a Rust port of HarfBuzz, so HarfBuzz gives the closest output. Text stack: HarfBuzz, FreeType, SheenBidi, libunibreak, platform font APIs (opt-in). No kb_text_shape benchmark needed. Reconfirmed 2026-12-01 for Phase 8 (the 2026-11-13 pure-V choice reversed; [plan](tasks/01-12-26-phase-08-text-and-ui-plan.md)) |
| D7 | Memory model | **Decided: GC on, three kinds of memory** | See [D7 notes](#d7-memory-model) |
| D8 | Error and panic model | **Decided: the V way** | See [D8 notes](#d8-errors-and-panics) |
| D9 | Change detection without `DerefMut` | **Decided: combined** | Plain `mut:` fields mark every row they yield (for systems that write everything, e.g. physics). `Mut[T]` fields mark only on `get_mut()`, `set_if_neq()`, `set_changed()`; `bypass()` writes without marking. `Ref[T]` reads ticks. `ResMut[T]` follows the same split. Coarse marking alone was rejected because it breaks `ecs/change_detection`. Phase 0: per-row marking costs 1.06×; ADR: [D09](docs/decisions/D09-change-detection.md) |
| D10 | Bundles and spawn API without tuples or macros | **Decided: named bundle structs** | See [D10 notes](#d10-named-bundle-structs). ADR: [D10](docs/decisions/D10-named-bundle-structs.md) |
| D11 | Asset handle lifetime without `Drop` | **Decided: hybrid reference counting** (revised 2026-11-13) | See [D11 notes](#d11-asset-handle-lifetime) |
| D12 | Tasks without async/await | **Decided: persistent task pool** | See [D12 notes](#d12-task-pool) |
| D13 | Type registration without derives or `inventory` | **Decided: first use + manual** | Types register when a generic entry point first sees them (`spawn`, `insert`, `Query`, `add_systems`, `init_resource`, `init_asset`, `add_message`). Types that only appear in data (scene files, BRP requests, settings groups) are registered with `app.register[T]()`. No codegen step; debug builds warn when data names an unregistered type. ADR: [D13](docs/decisions/D13-type-registration.md) |
| D14 | sokol features upstream lacks | **Decided: work around, no patches** | See [D14 notes](#d14-working-around-sokols-gaps) |
| D15 | GLES3 / WebGL2 tier policy | **Decided: switch off now, port selectively later** | Compute-based effects are disabled on GLES3 / WebGL2, exactly as Bevy does on WebGL2. When Android becomes a target (Phase 12), port the effects that are cheap and worth it (e.g. atmosphere LUTs) to fragment shaders. Revisit if sokol's Vulkan backend reaches Android. Known gap meanwhile: Bevy on Android runs on Vulkan with near-desktop features; Volery on Android runs on GLES3 |
| D16 | Substitute for binding arrays (bindless) | **Decided: array textures and atlases** | See [D16 notes](#d16-substitute-for-binding-arrays) |
| D17 | Order-independent transparency algorithm | **Decided: per-pixel linked lists, as Bevy** | See [D17 notes](#d17-order-independent-transparency) |
| D18 | Reverse-Z and clip space on GL | **Decided: shader remap, plus clip control where available** | See [D18 notes](#d18-reverse-z-and-clip-space-on-gl) |
| D19 | Animation curve and evaluator representation | **Decided: closed curve set + interface** | See [D19 notes](#d19-animation-curves-and-evaluation) |
| D20 | Maths types and SIMD | **Decided: mirror glam** | See [D20 notes](#d20-maths-types-and-simd) |
| D21 | Audio mixer design and output backend | **Decided: SDL3 output, our own mixer** | See [D21 notes](#d21-audio-mixer-and-output). Both parity details follow rodio, decided by the user: the stereo downmix (2026-12-02) and gain steps at rodio's polls (2026-12-03) |

### D1: field sections instead of `@[mut]`

V groups struct fields into sections with labels. A field's section decides whether code can change it:

```v
struct Example {
	a int // default section: private and read-only
mut:
	b int // private, writable
pub:
	c int // public, read-only
pub mut:
	d int // public, writable
}
```

A query's data struct can use this to say which components a system writes:

```v
// Spec draft: a custom attribute marks the writable field
struct Moving {
	pos &Transform @[mut]
	vel &Velocity
}

// V-native: the field's section says it
struct Moving {
	vel &Velocity // read access
mut:
	pos &Transform // write access
}
```

Why the section form is better:

- **The compiler enforces it.** Writing `m.vel.x = 1` fails to compile ("field `vel` is immutable"). With `@[mut]`, nothing stops a system from writing a component it declared as read-only, and the scheduler would then run it in parallel with another system that writes the same data.
- **The access set reads the same declaration.** At compile time, `$for f in T.fields` gives `f.is_mut`, so the scheduler's read/write set cannot drift from what the code is allowed to do.
- **No attribute schema.** V 0.5.2 warns on undeclared attributes, so `@[mut]` would need an `@[attribute]` declaration. Sections are built into the language.

**Filters live in the same struct as the data** (option A). V has no default generic parameters (`Query[D, F = NoFilter]` is a parse error, checked on V 0.5.2), so one `Query[D]` type with filters inside `D` keeps unfiltered and filtered queries equally short:

```v
struct Moving {
	id          ecs.Entity
	vel         &Velocity
	hp          ?&Health
	with_player ecs.With[Player]    // filter: zero-size marker
	moved       ecs.Changed[Velocity]
mut:
	pos &Position
}

struct Movement {
mut:
	q     ecs.Query[Moving]
	time  ecs.Res[Time]
	count int                       // not a param: local state
}

fn (mut s Movement) run() ! {
	for mut m in s.q.iter_mut() {
		m.pos.x += m.vel.x * s.time.get().delta_secs() // V has no deref: wrappers expose get()
	}
}
```

Filter fields take no memory. Reusing the same data with a different filter means declaring a second struct. Filter fields need real names; the spec's repeated `_` names do not compile. Other system-struct rules: a field that is not a param is local state (replaces `Local`); a field whose type is a struct of params is a param group (replaces `#[derive(SystemParam)]`); an `ecs.WorldAccess` field in `mut:` makes the system exclusive (a `&World` field cannot be default-initialised; Phase 0). Component options (sparse storage, immutability) use declared attributes; hooks are methods on the component. All of this was tested on V 0.5.2 during the Bevy scan; see `docs/bevy/01-ecs-data-model.md` §4 and §7. The Phase 0 prototype confirmed it; changes and measurements are in the [D1 ADR](docs/decisions/D01-query-and-system-encoding.md).

### D3: vendored upstream sokol

We vendor upstream `floooh/sokol` instead of using V's bundled copy. V's copy is upstream from 2024-08-01; checked against upstream `f3a4229` (2026-11-08), upstream adds what our core problems need:

| Needed for | Upstream sokol_gfx | V's bundled copy |
|---|---|---|
| GPU culling, clustering, SSAO, auto exposure, atmosphere, generated env maps | Compute shaders, storage buffers, storage images | No |
| Bevy-style binding layout | Resource views; 32 view slots and 12 samplers per stage | No views; 12 images per stage |
| Batching | `sg_draw_ex` with base vertex and base instance (base instance: GL 4.2+, not GLES3) | No |
| Depth copies, transmission, mip generation | `sg_copy_buffer_to_buffer`, `sg_copy_buffer_to_image`, `sg_copy_image_to_image` | No |
| Order-independent transparency (linked lists) | Read-write storage buffers in fragment shaders | No |
| Backends | Metal, D3D11, GL, GLES3, WebGPU, Vulkan | No Vulkan |

**What we take on**
- **Pinning:** one upstream commit plus the matching sokol-shdc release, updated deliberately (for example at phase boundaries), never floating.
- **Bindings:** our own thin V bindings to `sokol_gfx.h`, used only inside `volery.pkg.render`. We don't need sokol_app (SDL3, D2), so V's sokol_app patches don't matter.
- **Shader compiler:** our build step runs the pinned sokol-shdc. V's `v shader` tool pins an older shdc and is not used.
- **Readback:** V added a synchronous image-readback patch to its copy; upstream has no CPU readback API. We read render targets back through the native handles sokol exposes, in our own C glue, and keep upstream unpatched. Phase 0 verified this on Metal and GL (identical pixels); D3D11 runs in Windows CI. **Vulkan has no route for offscreen images:** upstream exposes no Vulkan handles and accepts no injected images, so Vulkan screenshots read the swapchain image our Vulkan glue owns.
- **Symbol clash:** a program cannot link both Volery and V's `gg` / `sokol` modules, because both define `sg_*`. Documented as unsupported; a compile-time check reports it.
- **Still missing upstream:** indirect draws and dispatch, cube-map arrays, dual-source blending, depth clamp, timestamp queries, binding arrays, ray tracing, mesh shaders. Vendored sokol stays unpatched; D14 lists the workarounds.

### D5: shader language

Bevy 0.20 writes all 163 of its shaders in WESL (WGSL plus module imports and `@if`); GLSL was removed. Volery writes shaders in **GLSL 450 with sokol annotations**, compiled by sokol-shdc, and keeps WESL's *semantics* through a preprocessor written in V:

| WESL feature (Bevy) | Volery |
|---|---|
| Module-path imports (`import bevy_pbr::lighting`) | Module-path imports resolved by the V preprocessor |
| `@if` / `@elif` / `@else` on declarations, struct members, parameters and statements | Conditional declarations driven by defs, evaluated by the preprocessor |
| Boolean shader defs | Flags, global (device), per pipeline key and per library |
| `Int` / `UInt` defs as `constants::NAME` | A generated `constants` module of `const int NAME = v;` |
| Binding numbers from constants (`@group(constants::MATERIAL_BIND_GROUP)`) | Fixed slot ranges per group (view, mesh, material), because sokol-shdc assigns slots per resource kind |
| One compiled module per (shader, def set) | Build step enumerates reachable variants from pipeline keys and compiles only those, skipping unchanged ones |

- **Why not WESL itself:** consuming WESL needs a WESL linker (Rust or JS only), WGSL → SPIR-V (Tint or naga), SPIRV-Cross, and our own sokol shader descriptors, all in languages V cannot easily call. sokol-shdc accepts GLSL, not WGSL.
- **Porting Bevy's shaders:** translate each WESL file to GLSL when the phase that needs it starts. naga or Tint may help as a one-time offline tool, never as a build dependency. Upstream shader changes are ported by diffing Bevy's WESL.
- **Runtime compilation (Phase 13):** glslang + SPIRV-Cross, the same stack sokol-shdc uses.
- **Door left open:** switch to WESL if a WESL compiler callable from C appears.
- **Material layouts:** uniform blocks are packed by a compile-time generated std140 packer (verified on V 0.5.2). `@[aligned: 16]` gives C layout, not std140, so it is not used for this.

### D7: memory model

V's Boehm GC stays on. Memory comes in three kinds:

| Kind | What goes there | Allocation | GC cost |
|---|---|---|---|
| Plain-value storage | Components made only of numbers, enums, `Entity` and handle ids (`Transform`, `Velocity`, timers) | `malloc_noscan` | None: freed when unreachable, never scanned |
| Scanned storage | Components holding `string`, arrays, maps or `&T` (`Name`, `Children`, `Text`); the command queue | Normal GC allocation | Scanned on every collection; keep it small |
| Engine-owned buffers | Entity records, change ticks, sparse arrays, render-world draw lists and bins, image pixels, mesh data, decoded audio | `malloc_noscan`, plain structs, flat arrays | None |

- **The engine picks the kind**, using `isreftype(T)` when a component type is registered. Users never choose.
- **Never store a GC reference in noscan memory.** The GC cannot see it and frees the target (verified: strings stored in a `[]u8` buffer were corrupted). This is automatic for components and a review rule for engine code.
- **Keep hot components plain values:** handles are ids, text lives in assets, timers are plain structs.
- **Real-time threads (audio callback) never allocate.**
- **Explicit `free` is an optimisation, not a requirement**, because noscan blocks are still collected when unreachable.
- **GC mode:** default chosen in Phase 2 by measuring frame-time spikes under `boehm_full_opt` and `boehm_incr_opt`. Running without a GC (`-gc none`, `-autofree`) is not supported.
- **Command queue:** one scanned buffer; a separate noscan buffer for plain-value commands only if profiling shows a need.
- **Diagnostic:** Phase 3 adds a debug-build report of components that hold references and how often queries touch them.

### D8: errors and panics

Errors are values, as everywhere in V. Panics end the process.

```v
// Error types embed V's Error and are matched with `is`
pub struct EcsError {
	Error
pub:
	message string   // not `msg`: a field named msg next to msg() printed empty in testing
	context []string
	severity Severity
	cause   ?IError
}

pub struct Skipped {   // a param could not be fetched; the run is skipped, not failed
	Error
pub:
	param  string
	reason string
}

fn (mut s Movement) run() ! {
	player := s.players.single()!          // propagate with !
	cfg := s.load_config() or {            // or handle locally
		return ecs.error_with_context(err, 'loading movement config')
	}
	...
}
```

- **What returns `!`:** systems, run conditions, observers and commands.
- **Where errors go:** a `FallbackErrorHandler` resource holding `fn (err IError, ctx ErrorContext)`. `ErrorContext` is a sum type, `System | RunCondition | Command | Observer`. Bevy's built-in handlers are offered: panic, error, warn, info, debug, trace, ignore. The default logs the error, and panics if its severity is `.panic`. The handler is cached per schedule run, as in Bevy.
- **`Skipped`** replaces Bevy's param validation. `Single` and `Populated` return it when no entity matches; the default handler ignores it.
- **Panics are fatal.** V cannot catch a panic, and a panic on any thread exits the process (verified). This matches Bevy's default handler, which re-panics. The divergence is in the opt-in case: a Bevy user with a `warn` handler survives a panicking system, and a Volery user does not. To narrow that gap, places where Bevy panics on a *user* mistake return errors instead (a command on a missing entity, an empty `Single`).
- **Task pool:** fallible jobs store the error in their result slot; a scope reports the first error, in spawn order, to the fallback handler.

### D10: named bundle structs

```v
@[ecs.Bundle] // attribute schemas are module-qualified in user code
struct PlayerBundle {
	Mover                       // embedded bundle, flattened at compile time
	hp     Health = Health{100} // field defaults replace ..default()
	sprite Sprite
}

world.spawn(PlayerBundle{ sprite: Sprite{ image: img } })
commands.spawn(Player{}).insert(Health{}) // deferred chain, applied as one move
```

**Gains**
- One archetype move per spawn, with the bundle → archetype transition cached per bundle type.
- Flattening happens at compile time. A component that appears twice is an error at the bundle type's first use, not a compile error: V cannot compare two field types at compile time (Phase 0).
- A bundle names a concept ("what makes a player") and is reused across spawn sites. Adding a field with a default does not break existing call sites.
- First spawn registers every component in the bundle (D13).

**Costs**
- **One-off combinations need a declared struct**, where Bevy users write an inline tuple. Required components (spawning `Sprite` adds `Transform` and `Visibility`) and merged `commands` chains keep this rare.
- **A missing `@[ecs.Bundle]` fails silently.** Without the attribute, the whole struct is inserted as *one* component. Mitigation: a debug-build check that warns when a spawned component's fields are all registered component types.
- **Bundles exist only at compile time.** Scenes, BRP and reflection insert sets of components chosen at runtime, so they need a separate dynamic path (a list of component id + pointer pairs), as in Bevy.
- **Immediate `world.spawn(..).insert(..)` chains move once per call.** Only deferred `commands` chains are merged.
- **Children need a closure** (`ecs.SpawnWith(fn (mut s ecs.RelatedSpawner) { ... })`), because V has no inline list of mixed types.
- **`spawn` is a V keyword.** It works as a method (`world.spawn`, `commands.spawn`) but not as a free function.

### D11: asset handle lifetime

**Revised 2026-11-13: hybrid reference counting, no sweep.** The original decision was a mark-and-sweep pass. It was dropped because it is a second garbage collector that scans every frame where something changed. Counting does work only when a handle is stored or released.

`Handle[T]` stays a plain id: `Strong` (index + generation) or `Uuid`. Copying a `Handle` is free and is not counted. V has no copy hooks or destructors, so counts change only at the points below.

**Where counts change**
- **Components (automatic):** the add, replace and remove hooks of every component with handle fields add or release those handles. The fields are found at compile time, and this needs nothing from users. Despawning releases them too.
- **Assets holding assets (automatic):** each asset's dependency handles, such as a material's images or a scene's meshes, are added when the asset is inserted and released when it is freed. The release cascades.
- **Everywhere else (explicit):** handles kept in resources, system locals, globals or closures use `StrongHandle[T]`, with `retain()` and `release()`. `server.pin(id)` and `server.unpin(id)` are the same thing for raw ids.
- **New handles:** a handle from `load`, `add` or `reserve` gets a one-frame grace period. If nothing has retained it by the asset-tracking step, it is freed and its load is cancelled. This matches Bevy's rule that a handle not stored anywhere by the end of the frame cancels its load.

**Threads:** systems queue their count changes on a lock-free queue. The queue is applied once a frame in the asset-tracking step at the start of the frame (`PreUpdate`), where Bevy notices dropped handles. Assets whose count is zero then emit `Unused` and `Removed`, and the render world frees their GPU data. Freeing never happens mid-frame, so the timing seen by users is the same as Bevy's.

**Safety net:** debug builds verify the counts against a one-off reachability walk in tests, and on demand with `VOLERY_ASSET_AUDIT=1`. That walk is never part of the frame loop.

**Escape hatches:** `Assets.remove(id)` frees immediately, as in Bevy.

**Known limits:** cycles between assets are never freed (Bevy's `Arc` handles share this). Handles inside optional `?Handle` fields need the compile-time workaround found in Phase 4.

**Tests to port** from `crates/bevy_asset/src/lib.rs`:
- `dropping_handle_while_loading_cancels_load`
- `dropping_subasset_handle_while_loading_cancels_load`
- `get_strong_handle_prevents_reload_when_asset_still_alive`
- `keep_gotten_strong_handles`
- `insert_dropped_handle_returns_error`
- `manual_asset_management`
- `living_labeled_assets`

### D12: task pool

No async. Bevy's uses of async are all either fork-join work where the caller helps, or long jobs polled once a frame; threads cover both.

1. **`TaskPool`:** N persistent worker threads created once (V's `spawn` creates one OS thread per call, so never spawn per system or per job). Workers sleep on a semaphore and pull jobs from a ring buffer. Thread counts follow Bevy's `TaskPoolOptions` rules. `shutdown()` is called on app exit.
2. **`scope`:** `pool.scope(fn (mut s Scope) { s.spawn(job) })` blocks until all jobs finish and returns results in spawn order. While waiting, the calling thread runs queued jobs itself, which prevents deadlock in nested scopes.
3. **`par_iter`:** workers claim batches from an atomic counter. Batch sizes follow Bevy's rules; it runs sequentially when there is one thread.
4. **Worker index:** every job receives its worker number. This replaces thread-local storage, which V 0.5.2 silently ignores on globals (verified).
5. **Main-thread queue:** for work that must run on the main thread (replaces Bevy's `NonSend` dispatch). The executor drains it while waiting; `Last` drains up to 100 jobs per frame.
6. **Long work:** `pool.spawn[T](f)` returns a `Task[T]` checked each frame with `task.poll() ?T`. Used for async-compute work, asset loading and settings saves. Blocking IO only on IO-pool threads. Endless producers get their own thread and a channel.
7. **Single-threaded mode** (web, `-d volery_single_threaded`): no workers; `scope` runs jobs inline in spawn order.
8. **Errors:** fallible jobs store their error in the result slot; a scope reports the first error, in spawn order, to the D8 fallback handler.

### D14: working around sokol's gaps

Vendored sokol stays unpatched and nothing is sent upstream (Principle 5). Each missing feature gets a workaround in our code:

| Missing in sokol | What Bevy uses it for | Workaround | Cost |
|---|---|---|---|
| Indirect draw and dispatch | Default desktop path: GPU culling, two-phase occlusion culling, GPU light clustering; meshlets | CPU frustum culling, CPU batching and CPU clustering on every backend (Bevy's own GL path). Compute may still update per-instance data on the GPU (`PreprocessingOnly`) | No GPU occlusion culling; slower with very many objects. Meshlets only through the native-API escape hatch (Phase 14) |
| Timestamp queries | GPU pass timings in diagnostics and Tracy | Native-handle glue (Phase 14 T14b): GL and D3D11 queries per stage; on Metal one frame-wide time (stage-boundary sampling needs sokol's pass descriptors) | No per-pass GPU timings on Metal |
| Cube-map arrays | Point-light shadows, reflection probes | 2D texture array with 6 layers per cube; the shader selects the face | A few lines of shader code |
| Dual-source blending | Procedural sky over the scene | Ordinary alpha blending with grey transmittance (Bevy's fallback) | Slightly different sky colour at the horizon |
| Depth clamp | Shadow casters behind a cascade's near plane | Write depth from the shader (Bevy's emulation without depth-clip control) | Loses early depth testing for shadow casters |
| Line polygon mode | Wireframe | Barycentric wireframe shader (Phase 6) | None noticeable |

Covered elsewhere: binding arrays (D16); 64-bit atomics, subgroups, ray tracing and mesh shaders (Phase 14, native-API escape hatch). Still to verify, not patch: per-draw blend constants (bloom; otherwise baked into pipelines). Atomics in fragment shaders (OIT, D17) were verified in Phase 11 T11z (2026-12-05): through glslang and SPIRV-Cross they run on Metal and compile for D3D11 and GL 4.3.

### D16: substitute for binding arrays

sokol has no binding arrays (a shader-side array of independent textures). It has array textures (many same-size, same-format layers) and 3D textures, so:

| Bevy use of binding arrays | Volery | Compared with Bevy without binding arrays |
|---|---|---|
| Clustered decals and light cookies (up to 1024 images) | One fixed-size 2D array texture per map kind (base colour, normal, metallic-roughness, emissive; cookies use R); images resized to the array's size on load; each decal record stores its layer | Bevy disables them on WebGL2 and WebGPU; Volery has them on every backend (positive divergence) |
| Blending up to 8 reflection probes | Reflection probes in one 2D array (6 layers per cube, which also covers D14's missing cube-map arrays); irradiance volumes in one 3D atlas with a per-probe offset and scale | Bevy uses only the closest probe and disables irradiance volumes on wasm; Volery blends all 8 everywhere (positive divergence) |
| Bindless materials (different materials batch together) | Per-material binding, one draw per material: Bevy's own non-bindless path. Array-texture bucketing by size and format only if profiling shows draw calls are the bottleneck | Same as Bevy |
| Lightmap slabs (4 per draw) | One lightmap atlas per scene, so lightmapped meshes still batch | Better than Bevy's one-per-draw fallback |

Costs: decal images share one resolution and format, and array and atlas memory is reserved up front (sizes are settings).

### D17: order-independent transparency

Bevy's algorithm, unchanged, on every backend with writable storage in fragment shaders (Metal, D3D11, GL 4.3+, Vulkan, WebGPU; available in upstream sokol, D3):

- **Store:** the transparent pass writes each fragment (rgb9e5 colour, 24-bit depth + 8-bit alpha, next index) into a shared node buffer, claiming a slot with `atomicAdd` on a counter and linking it with `atomicExchange` on the pixel's head (one u32 per pixel in a buffer, 1-based).
- **Resolve:** a fullscreen fragment pass insertion-sorts up to `sorted_fragment_max_count` fragments (default 8), blends the tail approximately, and resets heads and counter.
- **Settings and defaults as Bevy:** `sorted_fragment_max_count: 8`, `fragments_per_pixel_average: 4.0` (buffer capacity = viewport × average), `alpha_threshold: 0.0`; opt-in per material with premultiplied input.
- **GLES3 / WebGL2:** OIT is off, as in Bevy on WebGL2 (D15).
- **MSAA:** Bevy panics when OIT is combined with MSAA. Volery reports an error through the D8 fallback handler and renders that camera without OIT.
- **Check first:** fragment-shader atomics through sokol-shdc on every backend. Where they fail, that backend falls back to weighted blended OIT as a documented divergence.

### D18: reverse-Z and clip space on GL

Bevy uses reverse-Z everywhere: `perspective_infinite_reverse` projections, `GreaterEqual` depth tests, depth cleared to 0, sky at depth 0. Metal, D3D11, Vulkan and WebGPU have a [0, 1] clip-space depth range, so this works as intended. OpenGL's default range is [-1, 1], and neither sokol copy switches it.

- **Every GL backend (GL, GLES3, WebGL2):** GL shader builds remap depth in the vertex shader, `gl_Position.z = gl_Position.z * 2.0 - gl_Position.w`. Matrices, depth test and clear value stay identical to Bevy's. This is what Bevy itself gets on GL, because wgpu's shader translator (naga) applies the same remap.
- **Where available (GL 4.5 or `ARB_clip_control`, in practice Linux desktop):** also call `glClipControl(GL_LOWER_LEFT, GL_ZERO_TO_ONE)` after creating the context, through the native GL API (allowed by Principle 5), and skip the remap. This recovers reverse-Z's full precision.
- **Y-flip:** GL's framebuffer origin is bottom-left, so render targets sample upside down. Handle it with one convention in the GL shader builds, invisible to the rest of the engine, as naga does for Bevy.
- **Phase 5 check:** whether sokol-shdc already applies SPIRV-Cross's `fixup_clipspace` (which performs this remap) for GL targets, so we don't apply it twice.

### D19: animation curves and evaluation

Bevy's evaluation model is kept: per frame in `PostUpdate` before transform propagation, advance players and transitions, then for each target (in parallel) walk only the pruned subgraph that touches it, push clip samples onto per-value-type stacks, fold Blend nodes into a running weighted average and Add nodes additively, and write the result into the component field.

| Bevy | Volery |
|---|---|
| `Box<dyn AnimationCurve>` | Sum type of built-in keyframe containers (constant; keyframes with step, linear or cubic interpolation; wide keyframes for morph weights) over the value types Bevy animates (f32, vectors, `Quat`, colours, bool). A `CustomCurve` interface for user curve types, which take the slower interface path |
| `animated_field!` macro | `animated_field[C, V]('name')` generates a field setter at compile time (verified); components keyed by `typeof[C]().idx` (verified) |
| `TypeId`-keyed evaluators with downcasting | One `Evaluator[T]` per value type, keyed by (component, field) integers, dispatched with `match` |
| `Animatable` trait | Generic `interpolate` / `blend` choosing slerp (`Quat`), step (bool) or lerp at compile time |
| Event closures in `Arc<dyn Fn>` + derive | Plain V closures in the clip, or event structs through observers |
| `ThreadLocal<RefCell<..>>` evaluator state | Per-worker arrays indexed by the D12 worker index |
| `EntityMutExcept` borrow type | `animate_targets` declares write access to all components |
| petgraph | Flat arrays for nodes, children and the cached post-order |

**Copied exactly:** running weighted average in ascending node order, additive semantics, bool takes the highest-weight value, `Quat` uses slerp; clip wrap and completion rules, event windows, greedy transition weights; at most 64 mask groups (u64); target ids derived with blake3 exactly as Bevy does (`crypto.blake3`), so Bevy's `.animgraph.ron` files load. Tests to port are listed in `docs/bevy/08-math-media-platform.md` §5.6.

### D20: maths types and SIMD

Bevy builds glam 0.33 with the `f64`, `i32` and `u32` features. Volery's `math` mirrors that configuration and glam's SIMD choices exactly.

**Types**

| Family | Types | Storage |
|---|---|---|
| f32, SIMD | `Vec3A`, `Vec4`, `Quat`, `Mat2`, `Mat3A`, `Mat4`, `Affine2`, `Affine3A` | 16-byte aligned; `Vec3A`, `Mat3A`, `Affine2` and `Affine3A` carry padding, as in glam |
| f32, scalar | `Vec2`, `Vec3`, `Mat3`, `Affine3` | Packed (`Vec3` is 12 bytes) |
| f64, scalar | `DVec2`–`DVec4`, `DMat2`–`DMat4`, `DQuat`, `DAffine2`, `DAffine3` | glam has no f64 SIMD |
| Integer, scalar | `IVec2`–`IVec4`, `UVec2`–`UVec4` | Only i32 and u32, the widths Bevy enables |
| Bool | `BVec2`–`BVec4`, plus mask types for the SIMD comparisons | As in glam |

**No hand-written SIMD backends; pure V, assembly where measured** (revised 2026-11-11, Phase 1; Principle 7). The eight SIMD types keep glam's 16-byte layout, so data and GPU uploads match, but are implemented in plain V written glam-style (unrolled, columns as vectors), which clang vectorises under `-prod`. Measured on an Apple M4: per-operation inline assembly on a `Vec4` was *slower* than plain V (each `asm` block is an optimisation barrier through memory), and a glam-style plain-V `Mat4` product matched hand-written NEON. Inline assembly (`asm arm64 raw`, `asm amd64 raw`) is used for single register instructions (hardware square root, arm64 fused multiply-add) and for batch kernels a benchmark shows are faster, each with a pure-V fallback. `-d volery_scalar_math` turns all assembly off. Behaviour therefore matches glam's `scalar-math` build on every platform (for example NaN handling in `min`/`max`). Transcendentals are a pure-V port of musl's libm (via Rust's `libm` crate, the one Bevy's `libm` feature uses), so results are identical on every platform and match Bevy built with `libm`.

**Where V differs from glam**
- **Fields:** glam stores a SIMD type as a register type and uses `Deref` to fake `.x`, `.y`, `.z`. Volery stores plain `f32` fields in a 16-byte-aligned struct (`@[aligned: 16]`, verified) and loads them into registers inside each operation. `v.x` is an ordinary field.
- **No template codegen:** glam generates its source from templates. Volery uses V generics where they compile to the same code and writes concrete types where they don't. The Phase 1 spec decides per family after a benchmark.
- **Operators:** same-type operators are overloaded; scalar and mixed-type operations are methods (`scale`, `mul_vec4`); negation is `neg()`.
- **Swizzles:** glam generates every swizzle (`xyz()`, `zyx()`, …). The Phase 1 spec picks the set Bevy and its examples actually use.

### D21: audio mixer and output

Bevy's audio is a thin layer over rodio, which does decoding, resampling, mixing and spatialisation on the audio thread. Volery has no rodio, so it rebuilds that behaviour on a raw output stream.

- **Output:** SDL3 audio (already a dependency, D2), used only as a raw stream: a callback that fills N frames. Device list and hot-plug come with it. Request 512–1024 frames per callback (the 2048 default is about 43 ms at 48 kHz).
- **Voices:** a fixed pool owned by the audio thread. The callback never allocates, locks or touches GC memory (D7).
- **Communication:** main → audio through a lock-free single-producer ring (`Play`, `SetGain`, `SetSpeed`, `Pause`, `Seek`, `Stop`); audio → main through per-voice atomics (position, finished), which back `position()`, `empty()` and despawn-when-done. Removing a sink component stops its voice through an `on_remove` hook (no `Drop` in V).
- **Mixing:** per voice, linear-interpolation resampling as rodio does, with `speed` changing pitch; gain; accumulate into the output; clamp at the end. A plain loop that `-prod` vectorises.
- **Spatial:** ear gains computed on the main thread with rodio's exact formula (inverse-square falloff clamped at 1, up to ±25 % level difference between ears; no HRTF or Doppler). Only the first `SpatialListener` is used. `GlobalVolume` applies only when a sound starts, as in Bevy.
- **Decoding:** short clips decoded fully on the IO pool (D12); music streamed by a decoder thread into per-voice buffers.
- **Decoders:** stb_vorbis by default; dr_wav, dr_flac, dr_mp3 behind `-d` flags, mirroring Bevy's format features.
- **Decided by the user:** (1) 2026-12-03: gain changes step as rodio's do (Bevy's behaviour): a new volume at the voice's next 5 ms poll and new spatial ear gains at its next 10 ms poll, counted in source samples, instead of 5 ms ramps; (2) 2026-12-02: spatial playback sums stereo channels as rodio does, not averaging them.

## Phase spec template

Each phase spec lives at `docs/phases/phase-NN-<slug>.md` and has these sections:

1. **Goal** — one paragraph; what a user can do at the end.
2. **Scope / out of scope** — copied from this roadmap, then refined.
3. **Design** — module layout, key types with V signatures, data flow, how it maps to the Bevy crate.
4. **C dependencies** — library, version, binding approach, licence.
5. **Tasks** — ordered, each small enough to land in one PR, each with its own test.
6. **Acceptance** — the verified list of Bevy 0.20 examples to port, plus unit and benchmark targets.
7. **Rust-shaped designs replaced** — any Bevy mechanism in this phase that exists because of Rust, and the V design used instead (added to the table above).
8. **Risks and open questions** — with the decision IDs they touch.

The example lists in this roadmap are indicative. The spec notes that some 0.17–0.18 features were described from memory, so each phase spec checks its example names against Bevy 0.20's `examples/` directory.
