# Phase 0 — Spikes and project skeleton

> **Status:** approved 2026-11-09 · complete, signed off 2026-11-11 · Mohammed
> **Roadmap:** [Phase 0](../../roadmap.md#phase-0--spikes-and-project-skeleton) · **Decisions exercised:** D1, D2, D3, D4, D9, D10, D13 (all decided; this phase proves them)
> **Bevy reference:** `docs/bevy/01`, `02` (ECS), `05` (render core), `08` §9 and §15 (window, SDL3)

## 1. Goal

At the end of Phase 0 we know, with running code and numbers, that the decided designs work on our pinned V compiler:

- The ECS API from D1, D9, D10 and D13 compiles, behaves like Bevy, and iterates close to hand-written speed.
- sokol_gfx draws into an SDL3 window on Metal, D3D11 and GL through our own glue, and we can read rendered pixels back.
- The repository has its final layout, its commands, its checks and a CI definition, so Phase 1 and Phase 2 start on settled ground.

Nobody can write a game yet. Phase 0 produces prototypes, benchmarks, ADRs and the skeleton.

## 2. Scope

### In scope

| Area | What | Roadmap item |
|---|---|---|
| ECS prototype | `Query[D]` with data and filters in one struct, write access from `mut:`, `?&T`, system structs, `add_systems[T]`, access sets, three iteration tiers, benchmarks against a hand loop and against Bevy | D1 |
| Change detection | Plain `mut:` fields mark every yielded row; `Mut[T]` marks on explicit writes; port of `ecs/change_detection` logic; marking cost measured | D9 |
| Bundles | `@[Bundle]` structs flattened at compile time, duplicate detection, cached archetype transitions, merged `commands` chains, missing-`@[Bundle]` warning | D10 |
| Registration | First-use registration in generic entry points, `register[T]()`, dense component ids | D13 |
| V capability check | A test suite pinning every compiler feature the designs rely on | Struct attribute check |
| sokol | Vendored upstream sokol (`f3a4229`), pinned sokol-shdc, thin V bindings, symbol-clash check | D3 |
| SDL3 | Binding choice, SDL3 window + sokol_gfx on Metal, D3D11 and GL with our own glue | D2 |
| Readback | Reading rendered pixels to CPU through native handles, the core of the Phase 5 screenshot harness | D3, D14 |
| Skeleton | Module layout and map (D4), feature flags, `examples/`, `tools/`, checks, CI definition, V pin | Skeleton |
| ADRs | `docs/decisions/` entries for D1, D2, D3, D4, D9, D10, D13 with spike evidence | Decisions |

### Out of scope

| Item | Where it goes |
|---|---|
| The real `volery.ecs` and `volery.app` | Phase 2; it starts from the spike results, not from spike code |
| Sparse-set storage, observers, hooks, relationships, messages | Phases 2–3 |
| Multi-threaded executor, task pool (D12) | Phase 3 |
| GC mode measurement (D7) | Phase 2 |
| `math` and the other foundation modules | Phase 1, which can start once T0 and T1 land |
| The D5 shader preprocessor | Phase 5 (Phase 0 compiles plain sokol-annotated GLSL) |
| Vulkan, WebGPU and GLES3 glue | Vulkan: Phase 5 or 12; web and mobile: Phase 12 |
| Input beyond quit and resize | Phase 5 |

### Rules for this phase

- **Always:** pin every external input (V commit, sokol commit, sokol-shdc commit, SDL3 version) and write the pin down. Run `v run tools/check.vsh` before every commit. Record every surprise about V in the capability suite (T2), not just in prose.
- **Ask first:** creating a GitHub remote or pushing anything; installing system packages (SDL3 via Homebrew); changing a decided design when a spike fails (the exit rule in §6 applies).
- **Never:** edit files under `thirdparty/` or `.ref/` (Principle 5); patch or contribute upstream; let spike code become engine code by copying it into a module directory without review.

## 3. Design

### 3.1 Repository layout

```
volery/                       repo root; also the `volery` module root (no v.mod, see 3.2)
├── volery.v                  root module `volery`: DefaultPlugins / MinimalPlugins later (bevy_internal)
├── ecs/ app/ math/ …         one directory per engine module, created by the phase that needs it
├── sys/
│   ├── sokol_gfx/            volery.sys.sokol_gfx: thin C bindings + native glue (T10, T14)
│   └── sdl3/                 volery.sys.sdl3: only if T12 picks our own bindings
├── thirdparty/
│   └── sokol/                upstream sokol at f3a4229, unmodified: sokol_gfx.h, sokol_log.h, LICENSE, PIN
├── shaders/                  sokol-annotated GLSL used by spikes (engine shaders arrive in Phase 5)
├── examples/<category>/      ported Bevy examples, Bevy's category names (ecs/, app/, 2d/, …)
├── spikes/<name>/            Phase 0 prototypes; each has README.md with its results
│   ├── v_capabilities/       T2
│   ├── ecs/                  T3–T8
│   └── sdl3_sokol/           T12–T14
├── tools/                    .vsh scripts: check, deps, shaders, bench (linux.vsh and docker/linux-gl/ removed 2026-11-12; CI's Linux GL job replaces them)
├── docs/
│   ├── bevy/                 reference notes (exists)
│   ├── phases/               phase specs (this file)
│   ├── decisions/            ADRs (T16)
│   ├── modules.md            module map and import allowlist (T1)
│   └── features.md           Bevy Cargo features → -d flags (T1)
├── .github/workflows/ci.yml  T15
├── .v-version                pinned V commit
├── .cache/                   git-ignored: sokol-shdc binaries, fetched deps
└── .ref/                     git-ignored: read-only Bevy and sokol checkouts
```

### 3.2 No `v.mod` at the repository root

Checked on V 0.5.2 `fe88363` (2026-11-09): when a `v.mod` sits at the root, every plain `import` inside the repo resolves against the root first. Our `math` and `time` modules then shadow vlib's: `math.sqrt` and `time.now` became "unknown function" in both a module and an example. Without a root `v.mod`:

| Case | Result |
|---|---|
| Example inside the repo, `import volery.ecs`, where `ecs` imports vlib `time` and `math` | Works |
| `v test ecs` inside the repo | Works |
| User project outside the repo, repo reachable as `volery` through `VMODULES` | Works |

Five planned modules share a name with a vlib module: `math`, `time`, `log`, `image`, `clipboard`. Inside our code, `import math` means vlib and `import volery.math` means ours. A file that needs both aliases the vlib one (`import math as stdmath`), so engine and user code keep Bevy's short names (`math.Vec3`). T2 also checks that `volery.math` itself can import vlib `math`.

### 3.3 Module map (settles D4)

One V module per Bevy crate, named after the crate without `bevy_`. A module directory is created by the phase that first needs it.

| Phase | Modules |
|---|---|
| 1 | `math`, `shape`, `curve`, `color`, `utils`, `platform`, `log`, `time` |
| 2 | `ecs`, `app` |
| 3 | `tasks`, `state`, `transform`, `diagnostic` |
| 4 | `reflect`, `asset`, `image`, `world_serialization`, `settings` |
| 5 | `window`, `sdl`, `input`, `extract`, `render`, `shader`, `mesh`, `camera`, `material`, `core_pipeline` |
| 6 | `sprite`, `sprite_render`, `gizmos`, `gizmos_render` |
| 7 | `pbr`, `light`, `gltf`, `post_process`, `anti_alias`, `camera_controller` |
| 8 | `text`, `ui`, `ui_render` |
| 9 | `picking`, `input_focus`, `ui_widgets`, `feathers`, `a11y`, `clipboard` |
| 10 | `animation`, `audio` |
| 12 | `android` |
| 13 | `dev_tools`, `remote` |
| 14 | `solari` |

Bevy crates that do not map one to one:

| Bevy crate | Volery | Why |
|---|---|---|
| `bevy` / `bevy_internal` | root module `volery` (`volery.v`) | Holds the plugin groups only. V has no re-exports, so there is no prelude (§7) |
| `bevy_ptr` | inside `ecs` | Raw pointers are plain `voidptr` in V |
| `bevy_winit`, `bevy_gilrs` | `sdl` | One SDL3 backend for window, input, gamepad and clipboard (D2) |
| `bevy_derive`, `bevy_macro_utils`, `bevy_encase_derive` | none | Macros; comptime replaces them |
| `bevy_dylib` | none | Exists to cut Rust link times |
| `bevy_scene` (BSN) | none | Out of scope (roadmap) |
| `bevy_mikktspace` (external crate) | inside `mesh` | Tangent generation, Phase 7 |

**C bindings** live in `volery.sys.<lib>` and only listed modules may import them (Principle 4). `tools/check.vsh` enforces the list:

| Binding module | Allowed importers |
|---|---|
| `volery.sys.sokol_gfx` | `render` and its submodules |
| `volery.sys.sdl3` (or the vlang/sdl module, T12) | `sdl`, `audio` (D21 output stream) |

Spikes are exempt.

### 3.4 Feature flags

Bevy's Cargo features become V compile-time flags read with `$if volery_x ? {}`:

- An opt-in Bevy feature becomes `-d volery_<feature>` (`-d volery_mp3`).
- A default-on Bevy feature becomes an opt-out flag `-d volery_no_<feature>` (`-d volery_no_pbr`).
- A few build modes keep descriptive names: `volery_headless`, `volery_single_threaded`, `volery_scalar_math`, `volery_track_location`.
- The graphics backend is a compile-time choice in sokol (`SOKOL_METAL` and so on), not a runtime one as in wgpu. Default: Metal on macOS, D3D11 on Windows, GL on Linux. `-d volery_gl` forces GL.

T1 writes `docs/features.md`: all 177 entries of Bevy 0.20.1's `[features]` table, each mapped to a flag, to "always on", or to "n/a" with a reason. Only flags that Phases 0–2 read are implemented now.

### 3.5 Commands

```sh
# Dependencies (pinned; downloads go to .cache/, checked against sha256)
v run tools/deps.vsh                    # sokol-shdc binaries; vlang/sdl if T12 picks it

# Checks: run before every commit
v run tools/check.vsh                   # fmt -verify, vet, import allowlist, v -W test on modules and spikes
v fmt -w <files>

# Tests
v -W test spikes/v_capabilities
v -W test spikes/ecs

# Benchmarks (results land in spikes/ecs/README.md)
v -prod run tools/bench.vsh ecs
(cd .ref/bevy/benches && cargo bench --bench ecs -- iter_simple)   # Bevy reference, same machine

# Shaders
v run tools/shaders.vsh                 # pinned sokol-shdc over shaders/*.glsl

# SDL3 + sokol spike
v run spikes/sdl3_sokol -- --frames 120                        # Metal on macOS, D3D11 on Windows
v -d volery_gl run spikes/sdl3_sokol -- --frames 120           # GL
v run spikes/sdl3_sokol -- --frames 3 --readback out.png       # readback test pattern

# Linux GL: CI's "Graphics (Linux, GL)" job (Xvfb, Mesa llvmpipe); the local Docker container was removed 2026-11-12
```

### 3.6 Code style

`v fmt` output is the formatting rule; `v vet` and `v -W` (warnings are errors) are the lint rules. Names follow V: `snake_case` functions and modules, `PascalCase` types. Bevy's names are kept where they fit (Principle 0). Every `pub` item has a doc comment. `unsafe` blocks appear only in storage, binding and glue code, each with a comment that says why it is sound. Errors follow D8. Options structs use `@[params]`.

Target shape of user code, which the ECS spike must compile as written (from the D1 notes):

```v
import volery.ecs

struct Moving {
	id          ecs.Entity
	vel         &Velocity
	hp          ?&Health
	with_player ecs.With[Player]
	moved       ecs.Changed[Velocity]
mut:
	pos &Position
}

struct Movement {
mut:
	q     ecs.Query[Moving]
	time  ecs.Res[Time]
	count int // not a param: local state
}

fn (mut s Movement) run() ! {
	for mut m in s.q.iter_mut() {
		m.pos.x += m.vel.x * s.time.delta_secs()
	}
	s.count++
}
```

### 3.7 ECS prototype

The prototype answers six questions. It is deliberately small: table storage only, one world, a plain "run these systems in order" frame loop instead of `App`.

**Q1 — Query encoding (D1).** At init time, `Query[D]` walks `$for f in D.fields` and classifies each field by calling a method on the field value, not by `$if f.typ is With` (which does not match generic base types):

| Field type | Meaning | Access |
|---|---|---|
| `&T` (default section) | read `T` | read |
| `&T` (`mut:` section, `f.is_mut`) | write `T` | write |
| `?&T` | optional `T`, resolved per archetype, nil when absent | read or write |
| `ecs.Entity` | the entity id | none |
| `ecs.Has[T]` | whether `T` is present | none (archetypal) |
| `ecs.Ref[T]` / `ecs.Mut[T]` | tick-aware access (D9) | read / write |
| `ecs.With[T]`, `Without[T]`, `Added[T]`, `Changed[T]`, `Or[S]` | filters, zero-size | with/without, read ticks |

The component type is recovered by inference from the field value (`fn component_id[T](_ &T)` called with `d.$(f.name)`), because `foo[f.typ]()` does not compile. Per-query state mirrors Bevy's `QueryState`: component ids in field order, matched-archetype bitset, archetype generation, an `is_dense` flag, and a `FilteredAccess` (read, write, with, without sets).

**Q2 — Iteration tiers.** Three ways to iterate, all benchmarked:

```v
for mut m in q.iter_mut() { ... }              // cursor: next() ?D, pointer bump per row
q.each(fn (mut m Moving) { ... })              // closure per row, bulk tick fill at the end
for ch in q.chunks_mut() { ... }               // per-table columns; shape is a spike output
```

The cursor sets each `&T` field to the column base once per table and adds one per row (`@[direct_array_access]`). The chunk API shape is decided by the spike; candidates are raw `&T` columns with `unsafe` indexing, or V array views over column memory that the GC must not free.

**Q3 — Systems (D1).** A system is a struct with a `run() !` method. `add_systems[T](.update)` zero-initialises `T` (field defaults apply), then for each field:

- `$if f.typ is ecs.SystemParam` → a param: `init_param` records access; `fetch_param` runs before each `run()` and may return `ecs.Skipped`. (Since 2026-12-02 the interface declares only the marker `system_param()`, see D01; a param type needs all three.)
- a `&ecs.World` field → the system is exclusive.
- a struct field containing params → a param group, by recursion.
- anything else → local state.

`@[optional]` on a param field turns a missing resource into `none` instead of a skip. Two queries in one system with conflicting access are reported at init (Bevy's B0001 rule).

**Q4 — Change detection (D9).** Each column has `added` and `changed` tick arrays (`u32`, noscan). Plain `mut:` fields mark each row as it is yielded; `each` and chunk loops that complete mark the visited range with one fill per column. `Mut[T]` marks only on `get_mut()`, `set_if_neq()` and `set_changed()`; `bypass()` writes without marking. `Ref[T]` exposes `is_added()`, `is_changed()` and `last_changed()`.

**Q5 — Bundles (D10).** `world.spawn(b)` checks `$for a in T.attributes` for `Bundle`. A bundle is flattened by comptime recursion into an ordered component-id list, cached per bundle type with its archetype transition. A component that appears twice is a `$compile_error` (falls back to a registration-time panic in debug builds if `$compile_error` does not work in generic branches; T2 decides). `commands.spawn(a).insert(b)` is buffered and applied as one archetype move. In debug builds, spawning a non-bundle struct whose fields are all registered component types prints a warning. A debug-only move counter makes "one move" testable.

**Q6 — Registration (D13).** `World.component_id[T]()` maps `typeof[T]().idx` (a sparse, hash-like int) to a dense `ComponentId` through a per-world map, registering on first use. The descriptor comes from comptime: `T.name`, `sizeof(T)`, column kind from `isreftype(T)` (D7: `malloc_noscan` for plain values, scanned memory otherwise), storage and immutability from declared attribute schemas, hooks from `T.methods`. `app.register[T]()` is idempotent. Entry points that register: `spawn`, `insert`, `Query` init, `add_systems`, `init_resource`.

### 3.8 SDL3 + sokol_gfx glue

The spike keeps the split that Phase 5 needs: the window side (future `volery.sdl`) owns SDL3 and hands the render side (future `volery.render`) plain native handles. Only the window side calls SDL3; only the render side calls sokol.

```v
// window side → render side
pub type SurfaceHandles = MetalSurface | D3d11Surface | GlSurface

pub struct MetalSurface { layer voidptr }                 // CAMetalLayer from SDL_Metal_GetLayer
pub struct D3d11Surface { hwnd voidptr }                  // from the window's SDL properties
pub struct GlSurface { swap fn () }                       // context created by SDL; swap = SDL_GL_SwapWindow
```

| Backend | Render side builds | Presents |
|---|---|---|
| Metal | `MTLDevice`, sets it on the layer; per frame `nextDrawable` → `sg_swapchain.metal.current_drawable`; our depth texture, resized with the window | sokol, at the end of the swapchain pass |
| D3D11 | Device and flip-model DXGI swapchain on the HWND; render-target and depth views → `sg_swapchain.d3d11`; falls back to WARP when there is no hardware device (CI) | our glue, `IDXGISwapChain::Present` |
| GL | Nothing: framebuffer 0 → `sg_swapchain.gl.framebuffer`; GL 4.1 core on macOS, 4.3 core elsewhere | window side, `SDL_GL_SwapWindow` |

Resize comes from SDL's pixel-size-changed event. Metal glue is Objective-C, compiled through V the way vlib's sokol module does it (`#flag darwin -fobjc-arc`).

### 3.9 Readback

Bevy takes a screenshot by rendering the frame into a separate texture, copying that texture to the CPU, and drawing it to the window. Volery does the same: the spike renders into an offscreen sokol image, reads it back, then blits it to the swapchain.

| Backend | How we read an offscreen image |
|---|---|
| Metal | `sg_mtl_query_image_info` → `MTLTexture`; blit into a shared `MTLBuffer` on `sg_mtl_command_queue()`; wait for completion |
| D3D11 | `sg_d3d11_query_image_info` → texture; copy into a staging texture on `sg_d3d11_device_context()`; map |
| GL | `sg_gl_query_image_info` → texture name; attach to a temporary framebuffer; `glReadPixels`; flip rows |
| Vulkan | No route for offscreen images: upstream exposes no Vulkan handles and accepts no injected Vulkan images. Screenshots can still read the swapchain image, which our Vulkan glue will own. Recorded for Phase 5 |

Output is RGBA8, top-left origin, written to PNG with vlib's `stbi`. Readback is synchronous; that is fine for tests.

## 4. C dependencies

| Library | Version / pin | Binding approach | Licence |
|---|---|---|---|
| sokol (`sokol_gfx.h`, `sokol_log.h`) | `floooh/sokol` `f3a4229` (2026-11-08), vendored unmodified in `thirdparty/sokol/` | Hand-written `volery.sys.sokol_gfx`. V's `C.` struct declarations list only the fields we use; the real header supplies the layout, so a wrong field is a compile error, not an ABI bug. Enums are mirrored by hand and a test compares each value with the C constant | zlib |
| sokol-shdc | `floooh/sokol-tools-bin` commit matching the sokol pin, fetched by `tools/deps.vsh` with sha256 checks; never committed | Run as a build tool by `tools/shaders.vsh` | MIT (bundles glslang, SPIRV-Cross, SPIRV-Tools under their own licences; we only run the binary) |
| SDL3 | Latest 3.4.x at T12; Homebrew on macOS, built from source in the Linux container and Linux CI, official release archive on Windows | `vlang/sdl` branch `3.4.0`, pinned by commit and kept unmodified, if it passes T12 (agreed); otherwise our own thin `volery.sys.sdl3` | zlib (SDL); MIT (`vlang/sdl`) |
| stb_image_write | vlib `stbi` | Already bound by vlib | MIT / public domain |
| Platform APIs | Metal, QuartzCore, D3D11, DXGI, OpenGL | Direct calls from our C/Objective-C glue | — |

Linking Volery together with vlib's `sokol` or `gg` modules is unsupported, because both define `sg_*`. Our header include fails with a clear `#error` when `SOKOL_GFX_INCLUDED` is already defined; T10 checks what happens in the other include order and documents it.

## 5. Tasks

Ordered by dependency. Each task is one PR with its own test. T3–T8 depend on T2; T9–T14 depend on T0 only, so the ECS and graphics tracks can run in parallel.

- [x] **T0 — Pin V and create the skeleton**
  - Acceptance: `.v-version` holds the pinned commit (`fe883631f954aac0f078e527e6a33a57c40fb983`; the roadmap's `c300164` is stale); directories from §3.1 exist; no root `v.mod`; `.gitignore` covers `.cache/`; `tools/check.vsh` runs fmt-verify, vet and `v -W test` and passes on the empty tree; a placeholder module and example prove that `import volery.<mod>` and vlib `math`/`time` both resolve.
  - Verify: `v run tools/check.vsh`; `v run examples/app/skeleton.v`.
  - Files: `.v-version`, `.gitignore`, `volery.v`, `tools/check.vsh`, `examples/app/skeleton.v`.

- [x] **T1 — Module map, import allowlist and feature table**
  - Acceptance: `docs/modules.md` carries §3.3 plus the allowlist; `check.vsh` fails when a module imports a `volery.sys.*` module it is not listed for; `docs/features.md` maps all 177 Bevy 0.20.1 features.
  - Verify: a fixture module that imports `volery.sys.sokol_gfx` from outside `render` makes `check.vsh` fail.
  - Files: `docs/modules.md`, `docs/features.md`, `tools/check.vsh`.

- [x] **T2 — V capability suite**
  - Acceptance: one `_test.v` per feature the designs rely on, each passing on the pinned V or replaced by a documented workaround: `f.is_mut`, `f.is_option`, `f.attrs`, `T.attributes` with `@[attribute]` schemas and no warning under `-W`, `T.methods` and `t.$method()`, `isreftype`, `typeof[T]().idx`, type inference from `d.$(f.name)`, `$if f.typ is SomeInterface` on generic structs, `$compile_error` inside a generic `$if` branch, `$if volery_x ?`, `$for v in E.values`, `@[aligned: 16]`, `malloc_noscan`, partial `C.` struct declarations with nested fixed arrays, `volery.math` importing vlib `math`. Negative cases (writing a read-only field) are checked by compiling a snippet and matching the error text.
  - Verify: `v -W test spikes/v_capabilities`. Rerun on every V re-pin.
  - Files: `spikes/v_capabilities/*_test.v`, `spikes/v_capabilities/README.md`.

- [x] **T3 — ECS storage, registration and `Query[D]`** (Q1, Q6)
  - Acceptance: entities (index + generation), archetype tables with D7 column kinds, first-use registration with dense ids, `register[T]()`; `Query[D]` classifies every field kind in §3.7; `iter`, `iter_mut`, `get`, `single`; `?&T` resolved per archetype; access sets built at init.
  - Verify: unit tests for each field kind, for archetype matching after new archetypes appear, and that `isreftype` components land in scanned memory.
  - Files: `spikes/ecs/{world,storage,registry,query}.v` and tests.

- [x] **T4 — Systems as structs** (Q3)
  - Acceptance: the `Movement` system in §3.6 compiles unchanged and runs in the frame loop; local state persists across runs; param groups; `&World` makes a system exclusive; `@[optional]` param; `Single` returns `Skipped` on zero or many matches; a system with two conflicting queries is rejected at init.
  - Verify: unit tests; the read-only-write negative test from T2 applied to a query field.
  - Files: `spikes/ecs/{system,params}.v` and tests.

- [x] **T5 — Change detection** (Q4)
  - Acceptance: plain `mut:` marks every yielded row; `Mut[T]` marks only on explicit writes; `Ref[T]` reports ticks; `Added`/`Changed` filters; a headless port of `examples/ecs/change_detection.rs` logic reports only the rows it changed, not all rows.
  - Verify: unit tests plus the port's printed output compared against the Bevy example's behaviour.
  - Files: `spikes/ecs/{ticks,change}.v`, `spikes/ecs/change_detection.v`.

- [x] **T6 — Bundles and commands** (Q5)
  - Acceptance: flat and nested `@[Bundle]` spawns; field defaults apply; duplicate component rejected at compile time (or the T2 fallback); cached bundle → archetype transition; `commands.spawn(a).insert(b)` applied as one move (debug move counter); missing-`@[Bundle]` warning.
  - Verify: unit tests, including move counts.
  - Files: `spikes/ecs/{bundle,commands}.v` and tests.

- [x] **T7 — Iteration tiers**
  - Acceptance: cursor, `each` and chunk iteration produce identical results; chunk API shape chosen and written up.
  - Verify: one test runs the same update through all three tiers and compares the worlds.
  - Files: `spikes/ecs/{iter,chunks}.v` and tests.

- [x] **T8 — Benchmarks and compile cost**
  - Result: Done, except Bevy's own numbers: deferred at Checkpoint C (no Bevy benchmarks in Phase 0).
  - Acceptance: ports of Bevy's `iter_simple` (foreach, system, no_detection, contiguous), `iter_frag`, `spawn_many`, `add_remove` (table) and `change_detection` benches, same data shapes; a hand-written loop baseline; Bevy's own numbers from `.ref/bevy/benches` on the same machine; compile time and binary size of a generated-by-hand 100-system program in debug and `-prod`. Results and machine details in `spikes/ecs/README.md`.
  - Verify: `v -prod run tools/bench.vsh ecs`; numbers checked against the targets in §6.
  - Files: `spikes/ecs/bench/*.v`, `tools/bench.vsh`, `spikes/ecs/README.md`.

- [x] **T9 — Vendor sokol and pin sokol-shdc**
  - Acceptance: `thirdparty/sokol/` holds the upstream files, `LICENSE` and a `PIN` file (commit, date); `tools/deps.vsh` fetches the matching sokol-shdc for macOS, Linux and Windows with sha256 checks; a test calls `sg_setup` and `sg_shutdown` on sokol's dummy backend.
  - Verify: `v -W test sys/sokol_gfx` (dummy backend, no window).
  - Files: `thirdparty/sokol/*`, `tools/deps.vsh`, `sys/sokol_gfx/sokol_gfx.c.v`, test.

- [x] **T10 — sokol_gfx bindings**
  - Acceptance: the subset the spike needs (setup, buffers, images, views, samplers, shaders, pipelines, passes, `apply_*`, `draw`, `commit`, `query_*_info`, native queries for Metal, D3D11 and GL); enum mirrors with a test against the C constants; the symbol-clash check from §4.
  - Verify: dummy-backend test creates each resource kind and runs an empty pass.
  - Files: `sys/sokol_gfx/*.c.v`, `sys/sokol_gfx/volery_sokol.h`, tests.

- [x] **T11 — Shader build step**
  - Acceptance: `tools/shaders.vsh` runs the pinned sokol-shdc over `shaders/*.glsl` for `metal_macos`, `hlsl5`, `glsl410` and `glsl430`, skipping unchanged files; generated headers are git-ignored and rebuilt on demand.
  - Verify: the triangle and quad shaders compile into the T13 spike.
  - Files: `tools/shaders.vsh`, `shaders/{triangle,blit}.glsl`.

- [x] **T12 — SDL3 binding choice**
  - Result: Done: `vlang/sdl` does not compile on the pinned V, so we wrote `volery.sys.sdl3`.
  - Acceptance: `vlang/sdl` branch `3.4.0` tried at a pinned commit against the pinned V under `-W`. It is adopted if it builds cleanly, exposes window properties, Metal view, GL context, events, gamepad, clipboard and audio streams, and does not shadow a vlib name; otherwise we write `volery.sys.sdl3` with partial `C.` declarations. Decision and evidence in `spikes/sdl3_sokol/README.md`.
  - Verify: a window opens and closes on macOS with the chosen binding.
  - Files: `tools/deps.vsh` (if adopted) or `sys/sdl3/*.c.v`; README.
  - Prerequisite: SDL3 installed locally (`brew install sdl3`, ask first).

- [x] **T13 — SDL3 + sokol_gfx on Metal, D3D11 and GL**
  - Result: Done; D3D11 also runs in Windows CI (`windows-graphics`).
  - Acceptance: the spike draws a triangle through the §3.8 split on Metal and GL on macOS and on GL in the Linux container; survives resizing; exits cleanly after `--frames N`. The D3D11 glue is written and compiles in CI; running it waits for Windows CI (see §6, G5b).
  - Verify: `v run spikes/sdl3_sokol -- --frames 120` (Metal), with `-d volery_gl` (GL), and the same through `tools/linux.vsh`.
  - Files: `spikes/sdl3_sokol/{main,window_side,render_side}.v`, `sys/sokol_gfx/glue_{metal.m,d3d11.c,gl.c}`, `tools/linux.vsh`, `tools/docker/linux-gl/Dockerfile`.

- [x] **T14 — Readback**
  - Result: Done on Metal, macOS GL, Linux GL, Windows D3D11 and Windows GL; identical pixels everywhere.
  - Acceptance: §3.9 on Metal, D3D11 and GL: render a four-quadrant colour pattern offscreen, read it back, blit it to the window, write a PNG; pixel values at the quadrant centres match exactly; GL rows are flipped to top-left. The Vulkan limitation is written into the README.
  - Verify: `v run spikes/sdl3_sokol -- --frames 3 --readback out.png` exits 0 only when the pixels match.
  - Files: `sys/sokol_gfx/readback_{metal.m,d3d11.c,gl.c}`, `sys/sokol_gfx/readback.c.v`, spike code.

- [x] **T15 — CI definition**
  - Result: closed with a narrower scope, accepted at sign-off. Built: the Linux checks job (T15a, green) and the Windows job running T13 and T14 on D3D11 and GL (green). Not built: the macOS job (`check.vsh` and dummy-backend tests) and running T13 and T14 on Linux in CI; Linux GL is verified in the local Docker container (`tools/linux.vsh`). Since 2026-11-12 the container is removed and CI's "Graphics (Linux, GL)" job runs T13 and T14 on Linux.
  - Acceptance: `.github/workflows/ci.yml` for macOS, Linux and Windows: build V at `.v-version`, run `tools/check.vsh`, fetch deps, build SDL3 on Linux (cached), run T13 and T14 on Linux (Mesa llvmpipe under Xvfb) and Windows (WARP, GL). Metal runs in CI only if hosted macOS runners expose it; otherwise Metal is verified locally and the README says so.
  - Verify: the workflow runs on the private repo `struckchure/volery`. Windows jobs (D3D11 with WARP, GL) are the priority, since Windows has no local route. macOS and Linux jobs mirror the local runs. To save Actions minutes, the macOS job runs only `tools/check.vsh` and the dummy-backend tests.
  - Files: `.github/workflows/ci.yml`.

- [x] **T16 — ADRs and Phase 0 report**
  - Result: Done; reviewed at sign-off.
  - Acceptance: `docs/decisions/` has ADRs for D1, D2, D3, D4, D9, D10 and D13, each stating Bevy's mechanism, why Bevy built it that way, the V choice and the spike evidence; the roadmap is updated (V pin, root `v.mod` finding, Vulkan readback finding, any design changes); §6 gates are ticked with links to results.
  - Verify: review.
  - Files: `docs/decisions/D*.md`, `roadmap.md`, this file.

## 6. Acceptance

No Bevy examples are ported in Phase 0. Acceptance is a set of gates.

| Gate | Passes when | Blocks | Result (2026-11-11) |
|---|---|---|---|
| G1 — D1 query and systems | T3, T4 pass; the §3.6 code compiles unchanged; writing a read-only field is a compile error | Phase 2 | **Pass**, with two API changes: `Res.get()`, `ecs.WorldAccess` ([D01](../decisions/D01-query-and-system-encoding.md)) |
| G2 — D9 change detection | T5 passes; the `change_detection` port reports only changed rows | Phase 2 | **Pass** ([D09](../decisions/D09-change-detection.md)) |
| G3 — D10 bundles | T6 passes; one archetype move per spawn and per merged chain | Phase 2 | **Pass**; duplicate components are caught at first use, not compile time ([D10](../decisions/D10-named-bundle-structs.md)) |
| G4 — D13 registration | T3 registration tests pass; ids are dense | Phase 2 | **Pass** ([D13](../decisions/D13-type-registration.md)) |
| G5 — D2 and D3 graphics | T13 and T14 pass on Metal and GL (macOS) and GL (Linux container) | Phase 5 | **Pass**: identical readback pixels on all three ([D02](../decisions/D02-sdl3-window-backend.md), [D03](../decisions/D03-vendored-upstream-sokol.md), `spikes/sdl3_sokol/README.md`) |
| G5b — D3D11 | T13 and T14 pass on D3D11 in Windows CI | The D3D11 backend at Phase 5's exit, not the start of Phase 5 | **Pass**: D3D11 and GL (Mesa llvmpipe) draw 120 frames and read back the same pixels as macOS and Linux; the broken pattern fails (`windows-graphics`, run 42997698997) |
| G6 — Performance | Targets below are met, or each miss has an explanation and a plan in the README | Phase 2 | **Pass by explanation**: marking met; chunk tier 1.3×–2×, cursor 7.8× and compile time 15.8 s missed, accepted as tiers at Checkpoint C with Phase 2 plans; Bevy comparisons deferred (`spikes/ecs/README.md`) |
| G7 — Skeleton | `tools/check.vsh` green; T0 and T1 merged; T15 written | Phase 1 | **Pass** locally, in the Linux container and in CI (`Checks (Linux)`) |

**Performance targets** (`-prod`, same machine, data shapes from Bevy's benches):

| Measure | Target | Redesign trigger |
|---|---|---|
| Chunk tier vs hand-written loop, 1M entities, `pos += vel` | ≤ 1.1× | > 1.5× |
| Cursor and `each` tiers vs hand-written loop | ≤ 1.5× (the Bevy scan measured 1.0–1.3×) | > 2× |
| Best tier vs Bevy `iter_simple` | ≤ 1.5× | > 2× |
| Per-row change marking (plain `mut:`) vs `no_detection` | ≤ 1.3× | > 2× |
| `spawn_many` vs Bevy | ≤ 2× | > 4× |
| Compile time, 100-system program, debug build | ≤ 10 s | > 30 s |

**Exit rule.** If G1–G4 fail on the pinned V, stop and redesign the failing decision before Phase 2, as the roadmap says. A G5 failure reopens D2 or D3 but does not block Phases 1–4, since no rendering happens before Phase 5 (agreed 2026-11-09). A redesign trigger in G6 reopens the design it measures.

## 7. Rust-shaped designs replaced

Rows to add to the roadmap table:

| Bevy mechanism | Why Bevy has it | V approach |
|---|---|---|
| `bevy` facade crate and `prelude::*` re-exports | Rust can re-export a whole crate graph through one path | V has no re-exports. Users import the modules they use (`volery.ecs`, `volery.app`, …); the root module `volery` holds only the plugin groups |
| Cargo workspace of crates | Rust's compilation unit is the crate | One directory per module, found by directory name. No root `v.mod`, because it makes in-repo imports shadow vlib (§3.2) |
| `-sys` crates generated by bindgen | Rust needs full struct definitions to match C layout | Partial `C.` struct declarations; the C header supplies the layout, so hand-written bindings stay thin and safe |
| `criterion` benches | Rust's bench ecosystem | vlib `benchmark` plus `tools/bench.vsh`, results kept as markdown next to the spike |
| `bevy_dylib` | Dynamic linking to cut Rust link times | Not needed |

## 8. Risks and open questions

**Assumptions and confirmed answers**

1. **Confirmed:** only macOS is available. Linux runs locally in Docker (verified: Docker here runs `linux/aarch64` containers; GL through Mesa llvmpipe). Windows is reachable only through CI on the private repo `struckchure/volery` (created 2026-11-09).
2. SDL3 may be installed through Homebrew for local work.
3. Spike code stays in `spikes/` after Phase 0 as reference. Phase 2 rewrites the ECS from the results; it does not move spike files into `ecs/`.
4. The V pin moves from `c300164` to today's `fe88363` (27 commits later). The comptime features used here were re-checked on `fe88363`.

**Risks**

| Risk | Impact | Mitigation | Decisions |
|---|---|---|---|
| V changes fast: 27 commits between `c300164` and `fe88363`, and the compiler driver is being restructured | A re-pin breaks comptime behaviour the ECS depends on | Pin in `.v-version`; re-pin only deliberately; T2 suite runs on every re-pin | D1, D9, D10, D13 |
| Comptime expansion makes compile times grow with systems and queries | Slow iteration for users | Measured in T8 with a trigger; Bevy's answer (type-erased cores behind thin generic shims) is the fallback | D1 |
| `$compile_error` inside generic branches is unverified | Duplicate components or immutable-write misuse are caught at runtime, not compile time | T2 checks it; fallback is a debug-build registration panic | D10 |
| Root `v.mod` shadowing could change in a future V | Layout assumption breaks | T0's placeholder test catches it on re-pin | D4 |
| SDL3 packages are old or missing on Linux distributions | CI setup cost | Build SDL3 from source in CI, cached | D2 |
| D3D11 only verifiable on Windows, and no Windows machine exists | D3D11 glue verified only in Windows CI, so each fix costs a push and a CI round trip | Split into gate G5b; CI uses the WARP fallback; the D3D11 glue follows sokol_app's D3D11 code closely to keep the untested surface small | D2 |
| Private-repo Actions minutes are limited, and Windows minutes count 2×, macOS 10× | CI budget runs out | Keep heavy jobs on Windows only; run macOS and Linux work locally; trigger GPU jobs on pushes to `main` and manually, not on every branch push | — |
| Linux container is arm64 with software GL | x86-64 Linux and real GPU drivers untested | Acceptable for Phase 0; Linux CI on x86-64 once a remote exists | D2 |
| Metal on hosted macOS runners | Metal tests may not run in CI | Local verification, documented | D2 |
| Upstream sokol exposes no Vulkan handles or Vulkan image injection | No offscreen readback on Vulkan without a patch | Screenshots read the swapchain image we own; Bevy's `gpu_readback`-style features on Vulkan need a separate answer in Phase 5 | D3, D14 |
| Objective-C glue through V's build | Metal glue may need extra flags | Copy vlib sokol's approach (`-fobjc-arc`) | D3 |

**Resolved questions** (2026-11-09)

1. **Platforms:** macOS only. Linux through Docker locally; Windows through CI (gate G5b).
2. **SDL3 binding:** use `vlang/sdl` (`3.4.0`, pinned, unmodified) if it passes T12.
3. **Exit rule:** a graphics failure (G5) blocks Phase 5 only.
4. **GitHub remote:** private repo `struckchure/volery`, created 2026-11-09; `main` pushed.

**Open questions**

None.
